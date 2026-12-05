#!/usr/bin/env bash
# Bonus demos: 1) manual backup with the CronJob, 2) Retain policy keeps the data after the PVC is deleted.
set -e
cd "$(dirname "$0")/.."
NS=health-db

echo "=== 1. Run the backup job now"
JOB=manual-backup-$(date +%H%M%S)
kubectl create job --from=cronjob/postgres-backup "$JOB" -n "$NS"
kubectl wait --for=condition=complete "job/$JOB" -n "$NS" --timeout=180s
kubectl get jobs -n "$NS"
kubectl logs -n "$NS" "job/$JOB"
minikube ssh -- sudo ls -lh /data/health-backup

echo "=== 2. Retain policy: delete the app and the PVC"
kubectl delete deployment postgres -n "$NS"
kubectl delete pvc health-db-pvc -n "$NS"
kubectl get pv health-db-pv
echo ">>> The PV is 'Released', not deleted. The files are still on the disk:"
minikube ssh -- sudo ls /data/health-db/pgdata

echo "=== 3. Make the PV available again and redeploy"
kubectl patch pv health-db-pv --type json -p '[{"op":"remove","path":"/spec/claimRef"}]'
kubectl apply -f k8s/05-persistent-volume-claims.yaml -f k8s/06-postgres-deployment.yaml
kubectl rollout status deployment/postgres -n "$NS" --timeout=180s
kubectl wait --for=condition=Ready pod -l app=postgres -n "$NS" --timeout=180s
kubectl exec -n "$NS" deploy/postgres -- psql -U health_admin -d healthdb -c "SELECT patient_code, full_name FROM patients ORDER BY id;"
echo ">>> Same patients as before: the data survived even the deletion of the PVC."
