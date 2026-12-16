#!/bin/sh
set -eu

config_dir=$HOME/flashcard-kubernetes
: "${FLASHCARD_ANSIBLE_HOST:?Missing existing controller host}"
PILOT_SERVER=$(cat "$config_dir/pilot_server")
printf '%s\n' "$PILOT_SERVER" | grep -Eq '^172\.31\.[0-9]{1,3}\.[0-9]{1,3}$'

controller=ec2-user@$FLASHCARD_ANSIBLE_HOST
control_dir=$(mktemp -d)
socket=$control_dir/ssh
cleanup() {
    if [ -S "$socket" ]; then
        ssh -F /dev/null -S "$socket" -O exit "$controller" >/dev/null 2>&1 || true
    fi
    rmdir "$control_dir" || true
}
trap cleanup EXIT

# Fork only after the SSH handshake and local listener succeed.
ssh -F /dev/null -S "$socket" -M -fNT -o StrictHostKeyChecking=yes \
    -o "UserKnownHostsFile=$config_dir/controller_known_hosts" \
    -o BatchMode=yes -o ExitOnForwardFailure=yes -o ConnectTimeout=8 \
    -o ServerAliveInterval=10 -o ServerAliveCountMax=2 \
    -L "127.0.0.1:16443:$PILOT_SERVER:6443" "$controller"
sh deploy/kubernetes-promote/deploy.sh aws
