#!/usr/bin/env bash
# The problem: same database with emptyDir (no PV). After a Pod restart the data is LOST.
set -e
cd "$(dirname "$0")/.."
NS=health-demo
SQL() { kubectl exec -n "$NS" deploy/postgres-temp -- psql -U health_admin -d healthdb -c "$1"; }

kubectl apply -f demo/no-persistence.yaml
kubectl rollout status deployment/postgres-temp -n "$NS" --timeout=180s
kubectl wait --for=condition=Ready pod -l app=postgres-temp -n "$NS" --timeout=180s

echo "=== 1. Create a table and add a patient"
SQL "CREATE TABLE IF NOT EXISTS patients (id SERIAL PRIMARY KEY, full_name TEXT);"
SQL "INSERT INTO patients (full_name) VALUES ('Patient Without PV');"
SQL "SELECT * FROM patients;"

echo "=== 2. Delete the Pod"
kubectl delete pod -n "$NS" -l app=postgres-temp
sleep 3
kubectl rollout status deployment/postgres-temp -n "$NS" --timeout=180s
kubectl wait --for=condition=Ready pod -l app=postgres-temp -n "$NS" --timeout=180s

echo "=== 3. Try to read the patient again: the table no longer exists"
SQL "SELECT * FROM patients;" || echo ">>> DATA LOST: emptyDir was deleted with the Pod."
