#requires -Version 7.2
# Run with PowerShell 7. No credential files or command-line secret values.
$ErrorActionPreference = 'Stop'
$namespace = 'flashcard-local'
$server = kubectl config view -o 'jsonpath={.clusters[?(@.name=="docker-desktop")].cluster.server}'
if ($LASTEXITCODE -ne 0 -or $server -notmatch '^https://(kubernetes\.docker\.internal|localhost|127\.0\.0\.1):[0-9]+$') {
    throw 'Expected the local docker-desktop context.'
}
function Invoke-FlashcardKubectl {
    kubectl --context docker-desktop -n $namespace @args
    if ($LASTEXITCODE -ne 0) { throw 'Local kubectl operation failed.' }
}
function New-DatabasePassword {
    $bytes = [byte[]]::new(32)
    [Security.Cryptography.RandomNumberGenerator]::Fill($bytes)
    [Convert]::ToHexString($bytes)
}
if (!(Invoke-FlashcardKubectl get namespace $namespace --ignore-not-found -o name)) {
    Invoke-FlashcardKubectl create namespace $namespace
}
Invoke-FlashcardKubectl apply --dry-run=server -k $PSScriptRoot
if (!(Invoke-FlashcardKubectl get secret flashcardapp-db-secret --ignore-not-found -o name)) {
    if (Invoke-FlashcardKubectl get pvc -o name) {
        throw 'Existing storage without its Secret. Recover the original credentials before continuing.'
    }
    $appPassword = New-DatabasePassword
    $secret = @{
        apiVersion = 'v1'
        kind = 'Secret'
        metadata = @{name = 'flashcardapp-db-secret'; namespace = $namespace}
        stringData = @{
            'admin-password' = New-DatabasePassword
            'app-password' = $appPassword
            'connection-string' = "Host=postgres;Database=flashcards;Username=flashcard_api;Password=$appPassword;Timeout=2;Command Timeout=2"
        }
    }
    $secret | ConvertTo-Json -Depth 5 | kubectl --context docker-desktop -n $namespace create -f - -o name
    if ($LASTEXITCODE -ne 0) { throw 'Secret creation failed.' }
}
Invoke-FlashcardKubectl apply -k $PSScriptRoot
Invoke-FlashcardKubectl rollout status statefulset/postgres --timeout=360s
Invoke-FlashcardKubectl rollout status deployment/flashcardapp-api --timeout=240s
Invoke-FlashcardKubectl get 'deployment,statefulset,pods,svc,pvc' -o wide
