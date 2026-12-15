#requires -Version 7.2
# Windows smoke test. Only the port-forward started here is stopped.
$ErrorActionPreference = 'Stop'
$server = kubectl config view -o 'jsonpath={.clusters[?(@.name=="docker-desktop")].cluster.server}'
if ($LASTEXITCODE -ne 0 -or $server -notmatch '^https://(kubernetes\.docker\.internal|localhost|127\.0\.0\.1):[0-9]+$') {
    throw 'Expected the local docker-desktop context.'
}
if (Get-NetTCPConnection -LocalPort 8081 -State Listen -ErrorAction SilentlyContinue) {
    throw 'Port 8081 is already in use.'
}
$forward = Start-Process -FilePath (Get-Command kubectl.exe).Source -WindowStyle Hidden -PassThru -ArgumentList @(
    '--context', 'docker-desktop', '-n', 'flashcard-local', 'port-forward',
    '--address', '127.0.0.1', 'service/flashcardapp-api', '8081:8080'
)
try {
    $deadline = (Get-Date).AddSeconds(30)
    while (!(Get-NetTCPConnection -OwningProcess $forward.Id -LocalPort 8081 -State Listen -ErrorAction SilentlyContinue)) {
        if ($forward.HasExited -or (Get-Date) -gt $deadline) { throw 'Port forwarding failed.' }
        Start-Sleep -Milliseconds 500
    }
    $checks = [ordered]@{
        '/' = 'Flashcard API is running'
        '/health/live' = '{"status":"alive"}'
        '/health/ready' = '{"status":"ready"}'
    }
    foreach ($path in $checks.Keys) {
        $response = Invoke-WebRequest "http://127.0.0.1:8081$path" -TimeoutSec 10 -NoProxy
        $body = [string]$response.Content
        if ($response.StatusCode -ne 200 -or $body -cne $checks[$path]) { throw "Unexpected response at $path" }
        "$path HTTP $($response.StatusCode) $body"
    }
} finally {
    if (!$forward.HasExited) { Stop-Process -InputObject $forward }
}
