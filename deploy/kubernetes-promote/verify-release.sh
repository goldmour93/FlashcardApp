#!/bin/sh
set -eu

repo=goldmour/flashcardapp-api
if [ -z "${IMAGE_TAG:-}" ] || [ -z "${IMAGE_DIGEST:-}" ]; then
    echo 'Use Build with Parameters and provide both the tested tag and digest.' >&2
    exit 2
fi
printf '%s\n' "$IMAGE_TAG" | grep -Eq '^[a-f0-9]{12}$'
printf '%s\n' "$IMAGE_DIGEST" | grep -Eq '^sha256:[a-f0-9]{64}$'

evidence=$(awk -v tag="$IMAGE_TAG" -v digest="$IMAGE_DIGEST" '
  $1 == tag && $2 == digest { print $3 "/" $4 }
' deploy/kubernetes-promote/tested-releases.txt)
if [ -z "$evidence" ]; then
    echo 'Image is missing from the reviewed successful CI release records.' >&2
    exit 1
fi
manifest=$(docker buildx imagetools inspect "$repo:$IMAGE_TAG")
published=$(printf '%s\n' "$manifest" | awk '$1 == "Digest:" { print $2; exit }')
if [ "$published" != "$IMAGE_DIGEST" ]; then
    echo 'The current registry tag digest differs from the tested release.' >&2
    exit 1
fi
printf 'Verified %s:%s -> %s from %s\n' "$repo" "$IMAGE_TAG" "$published" "$evidence"
