#!/bin/sh
set -eu

dir=$HOME/flashcard-kubernetes
case "$1" in
    staging) namespace=flashcard-local ;;
    aws) namespace=flashcard-aws ;;
    *) echo 'Unsupported promotion target' >&2; exit 2 ;;
esac
target=$1
wanted=goldmour/flashcardapp-api@$IMAGE_DIGEST
started=$(date +%s)

k() {
    "$dir/kubectl" --kubeconfig "$dir/$target" -n "$namespace" --request-timeout=10s "$@"
}

image_of() {
    k get deployment flashcardapp-api -o 'jsonpath={.spec.template.spec.containers[?(@.name=="api")].image}'
}

change_image() {
    # The tested Deployment has one API container. The test operations protect against concurrent changes.
    payload=$(printf '[{"op":"test","path":"/spec/template/spec/containers/0/name","value":"api"},{"op":"test","path":"/spec/template/spec/containers/0/image","value":"%s"},{"op":"replace","path":"/spec/template/spec/containers/0/image","value":"%s"}]' "$1" "$2")
    k patch deployment flashcardapp-api --type=json -p "$payload"
}

wait_available() {
    attempt=0
    while [ "$attempt" -lt 45 ]; do
        state=$(k get deployment flashcardapp-api -o 'jsonpath={.metadata.generation}{" "}{.status.observedGeneration}{" "}{.spec.replicas}{" "}{.status.updatedReplicas}{" "}{.status.availableReplicas}{" "}{.status.replicas}{" "}{.spec.template.spec.containers[0].image}')
        # Report point-in-time readiness while old and new Pods may coexist.
        response=$(k get --raw "/api/v1/namespaces/$namespace/services/flashcardapp-api/proxy/health/ready" 2>/dev/null) || response=''
        sample=fail
        if [ "$response" = '{"status":"ready"}' ]; then sample=pass; fi
        printf 'Rollout sample %s %s readiness=%s generation/observed/desired/updated/available/total/image: %s\n' \
            "$(date -u +%H:%M:%SZ)" "$target" "$sample" "$state"
        # Kubernetes supplies only integers and a single image reference in this query.
        set -- $state
        if [ "$#" -eq 7 ] && [ "$1" = "$2" ] && [ "$3" -gt 0 ] &&
           [ "$3" = "$4" ] && [ "$3" = "$5" ] && [ "$3" = "$6" ] && [ "$7" = "$expected" ]; then
            printf '%s revision observed and %s/%s replicas available\n' "$target" "$5" "$3"
            return
        fi
        attempt=$((attempt + 1))
        sleep 3
    done
    echo "Rollout did not become ready on $target" >&2
    return 1
}

verify_endpoint() {
    body=$(k get --raw "/api/v1/namespaces/$namespace/services/flashcardapp-api/proxy$1") || return 1
    if [ "$body" != "$2" ]; then
        printf '%s %s returned an unexpected response\n' "$target" "$1" >&2
        return 1
    fi
    printf '%s %s passed\n' "$target" "$1"
}

smoke() {
    verify_endpoint / 'Flashcard API is running' &&
        verify_endpoint /health/live '{"status":"alive"}' &&
        verify_endpoint /health/ready '{"status":"ready"}' || return 1
    version=$(awk -v digest="${expected#*@}" '$2 == digest { print $5; exit }' deploy/kubernetes-promote/tested-releases.txt)
    if [ -n "$version" ]; then
        printf '%s\n' "$version" | grep -Eq '^[a-z0-9-]+$' || return 1
        verify_endpoint /version "$(printf '{"release":"%s"}' "$version")"
    fi
}

previous=$(image_of)
if ! printf '%s\n' "$previous" | grep -Eq '^goldmour/flashcardapp-api@sha256:[a-f0-9]{64}$'; then
    echo 'The active image is not a recognised rollback digest.' >&2
    exit 1
fi
expected=$wanted
if [ "$previous" != "$wanted" ]; then
    change_image "$previous" "$wanted"
else
    printf '%s already runs %s. Checking availability without replacing Pods.\n' "$target" "$wanted"
fi
if wait_available && smoke; then
    printf '%s verified %s in %ss\n' "$target" "$wanted" "$(( $(date +%s) - started ))"
else
    if [ "$previous" != "$wanted" ]; then
        echo "Restoring the previous digest on $target." >&2
        expected=$previous
        change_image "$wanted" "$previous" && wait_available && smoke ||
            echo "Automatic rollback could not be verified on $target." >&2
    fi
    exit 1
fi
