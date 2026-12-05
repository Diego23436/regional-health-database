#!/usr/bin/env bash
# Remove everything. Add --wipe-data to also delete the files on the node.
cd "$(dirname "$0")/.."
kubectl delete -f demo/no-persistence.yaml --ignore-not-found
kubectl delete -f k8s/ --ignore-not-found
if [ "${1:-}" = "--wipe-data" ]; then
  minikube ssh -- sudo rm -rf /data/health-db /data/health-backup
  echo "Data folders deleted."
fi
