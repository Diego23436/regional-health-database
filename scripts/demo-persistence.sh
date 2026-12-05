#!/usr/bin/env bash
# Proof of persistence: add a patient, kill the Pod, check that the patient is still there.
set -e
NS=health-db
SQL() { kubectl exec -n "$NS" deploy/postgres -- psql -U health_admin -d healthdb -c "$1"; }

echo "=== 1. Add a new patient"
SQL "INSERT INTO patients (patient_code, full_name, sex, date_of_birth, phone, region)
     VALUES ('LT-0099', 'Demo Patient Persistence', 'F', '2000-01-01', '+237600000099', 'Littoral')
     ON CONFLICT (patient_code) DO NOTHING;"
SQL "SELECT patient_code, full_name, region FROM patients ORDER BY id;"

OLD=$(kubectl get pod -n "$NS" -l app=postgres -o jsonpath='{.items[0].metadata.name}')
echo "=== 2. Delete the database Pod: $OLD (simulates a crash)"
kubectl delete pod -n "$NS" "$OLD"

echo "=== 3. Kubernetes creates a new Pod"
sleep 3
kubectl rollout status deployment/postgres -n "$NS" --timeout=180s
kubectl wait --for=condition=Ready pod -l app=postgres -n "$NS" --timeout=180s
NEW=$(kubectl get pod -n "$NS" -l app=postgres -o jsonpath='{.items[0].metadata.name}')
echo "Old Pod: $OLD"
echo "New Pod: $NEW"

echo "=== 4. The patient is still there (same PVC, same data)"
SQL "SELECT patient_code, full_name, region FROM patients WHERE patient_code = 'LT-0099';"
SQL "SELECT * FROM regional_summary;"

echo "=== 5. The files are on the node's disk (hostPath of the PV)"
minikube ssh -- sudo ls /data/health-db/pgdata
