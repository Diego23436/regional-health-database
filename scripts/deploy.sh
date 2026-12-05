#!/usr/bin/env bash
# Deploy the Regional Health Database on Kubernetes (minikube) and show every object.
set -e
cd "$(dirname "$0")/.."

echo "=== 1. Apply all manifests"
kubectl apply -f k8s/

echo "=== 2. Wait for the database Pod to be ready"
kubectl rollout status deployment/postgres -n health-db --timeout=180s
kubectl rollout status deployment/adminer -n health-db --timeout=180s

echo "=== 3. Storage: StorageClass, PV and PVC (PVC must be Bound)"
kubectl get storageclass local-health
kubectl get pv
kubectl get pvc -n health-db

echo "=== 4. Pods and Services"
kubectl get pods,svc -n health-db -o wide

echo "=== 5. Data loaded by the init script"
kubectl exec -n health-db deploy/postgres -- psql -U health_admin -d healthdb -c "SELECT * FROM regional_summary;"

echo "=== Adminer web page:"
minikube service adminer -n health-db --url
