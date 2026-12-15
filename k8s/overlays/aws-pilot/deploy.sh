#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
cluster_nodes=$(k3s kubectl get nodes -o name | sort)
if [ "$cluster_nodes" != "$(printf '%s\n' node/pilot-server node/pilot-worker1 node/pilot-worker2)" ]; then
  echo 'Expected the three named pilot nodes' >&2
  exit 1
fi

k3s kubectl get namespace flashcard-aws >/dev/null 2>&1 ||
  k3s kubectl create namespace flashcard-aws
k3s kubectl apply --dry-run=server -k .
if [ -z "$(k3s kubectl -n flashcard-aws get secret flashcardapp-db-secret --ignore-not-found -o name)" ]; then
  if [ -n "$(k3s kubectl -n flashcard-aws get pvc -o name)" ]; then
    echo 'Recover the existing database credentials before proceeding' >&2
    exit 1
  fi
  admin_password=$(openssl rand -hex 32)
  app_password=$(openssl rand -hex 32)
  printf '%s\n' 'apiVersion: v1' 'kind: Secret' 'metadata:' '  name: flashcardapp-db-secret' 'stringData:' \
    "  admin-password: $admin_password" "  app-password: $app_password" \
    "  connection-string: Host=postgres;Database=flashcards;Username=flashcard_api;Password=$app_password;Timeout=2;Command Timeout=2" |
    k3s kubectl -n flashcard-aws create -f - -o name
  unset admin_password app_password
fi
k3s kubectl apply -k .
k3s kubectl -n flashcard-aws rollout status statefulset/postgres --timeout=360s
k3s kubectl -n flashcard-aws rollout status deployment/flashcardapp-api --timeout=240s
k3s kubectl -n flashcard-aws get deployments,statefulsets,pods,services,pvc -o wide
