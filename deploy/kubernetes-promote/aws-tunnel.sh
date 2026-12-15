#!/bin/sh
set -eu

config_dir=$HOME/flashcard-kubernetes
: "${FLASHCARD_ANSIBLE_HOST:?Missing existing controller host}"
PILOT_SERVER=$(cat "$config_dir/pilot_server")
printf '%s\n' "$PILOT_SERVER" | grep -Eq '^172\.31\.[0-9]{1,3}\.[0-9]{1,3}$'
ssh -F /dev/null -o StrictHostKeyChecking=yes -o "UserKnownHostsFile=$config_dir/controller_known_hosts" \
    -o BatchMode=yes -o ExitOnForwardFailure=yes -o ConnectTimeout=8 -o ServerAliveInterval=10 \
    -o ServerAliveCountMax=2 -N -L "127.0.0.1:16443:$PILOT_SERVER:6443" \
    "ec2-user@$FLASHCARD_ANSIBLE_HOST" &
tunnel=$!
trap 'kill "$tunnel" 2>/dev/null || true; wait "$tunnel" 2>/dev/null || true' EXIT
attempt=0
until "$config_dir/kubectl" --kubeconfig "$config_dir/aws" --request-timeout=4s get deployment flashcardapp-api -o name; do
    kill -0 "$tunnel" || exit 1
    attempt=$((attempt + 1))
    [ "$attempt" -lt 6 ] || exit 1
    sleep 1
done

sh deploy/kubernetes-promote/deploy.sh aws
