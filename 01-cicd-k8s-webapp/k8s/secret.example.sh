#!/usr/bin/env bash
# Creates the database secret in the cluster. The password is never written to git.
set -euo pipefail
read -r -s -p "Database password: " DB_PASSWORD
echo
kubectl create namespace deploylog --dry-run=client -o yaml | kubectl apply -f -
kubectl -n deploylog create secret generic deploylog-db \
  --from-literal=username=deploylog \
  --from-literal=password="$DB_PASSWORD" \
  --dry-run=client -o yaml | kubectl apply -f -
