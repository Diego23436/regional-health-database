# Report Notes: Regional Health Database (run of 2026-12-05)

Environment: Ubuntu (x86_64), Docker (no sudo), kubectl v1.37.3, minikube v1.39.0,
Kubernetes v1.37.0 (docker driver).

## 0. Setup

| Command | Purpose |
|---|---|
| `which kubectl minikube docker` | Check tools. Result: Docker OK, kubectl and minikube missing. |
| `sudo install ... kubectl` / `sudo install ... minikube` | Install the two tools (run by a team member, needs sudo). |
| `minikube start --driver=docker` | Create the one-node cluster. |
| `kubectl get nodes` | Check the cluster. |

Key output:

```
minikube   Ready    control-plane   70s   v1.37.0
host: Running   kubelet: Running   apiserver: Running
```

## 1. `./scripts/demo-no-persistence.sh` (the problem)

Postgres with `emptyDir`. Add a patient, delete the Pod, read again.

```
  1 | Patient Without PV
pod "postgres-temp-5f4d8649f7-krssp" deleted from health-demo namespace
pod/postgres-temp-5f4d8649f7-7j65j condition met
ERROR:  relation "patients" does not exist
>>> DATA LOST: emptyDir was deleted with the Pod.
```

Result: the new Pod starts with an empty database. All data is lost.

## 2. `./scripts/deploy.sh` (the solution)

```
local-health   kubernetes.io/no-provisioner   Retain   WaitForFirstConsumer
health-db-pv       2Gi   RWO   Retain   Bound       health-db/health-db-pvc
health-backup-pv   1Gi   RWO   Retain   Available
health-backup-pvc  Pending
health-db-pvc      Bound     health-db-pv   2Gi
pod/adminer-786f494c76-b8bzv   1/1   Running
pod/postgres-99458494d-k9gm2   1/1   Running
service/adminer    NodePort    8080:30080/TCP
 Centre   | 1 | 1
 Littoral | 2 | 2
 West     | 2 | 2
Adminer web page: http://192.168.49.2:30080
```

Note: `health-backup-pvc` is `Pending` at this point. This is expected: with
`WaitForFirstConsumer` a PVC binds only when a Pod uses it. It becomes `Bound` when the
first backup job runs (step 4).

## 3. `./scripts/demo-persistence.sh` (proof of persistence)

```
INSERT 0 1
 LT-0099 | Demo Patient Persistence | Littoral      (6 rows)
Old Pod: postgres-99458494d-k9gm2
New Pod: postgres-99458494d-6qhw4
 LT-0099 | Demo Patient Persistence | Littoral      (found in the new Pod)
 Littoral | 3 | 2
PG_VERSION  base  global  pg_wal ...                (files in /data/health-db/pgdata on the node)
```

Result: the Pod was replaced, but the patient is still there because the data folder is on
the PV.

## 4. `./scripts/demo-backup-and-retain.sh` (bonus: backup + Retain)

```
job.batch/manual-backup-053411 created
job.batch/manual-backup-053411 condition met
manual-backup-053411   Complete   1/1   7s
-rw-r--r-- 1 root root 7.5K Dec  5 04:34 healthdb-20261205-0434.sql
deployment.apps "postgres" deleted
persistentvolumeclaim "health-db-pvc" deleted
health-db-pv   2Gi   RWO   Retain   Released   health-db/health-db-pvc
PG_VERSION  base  global  pg_wal ...                (files still on disk)
persistentvolume/health-db-pv patched
persistentvolumeclaim/health-db-pvc created
pod/postgres-99458494d-bjgkc condition met
 LT-0001 ... LT-0099                                (6 rows: same patients)
```

Result: deleting the PVC did not delete the data. With `Retain` the PV becomes `Released`
and keeps its files. After removing the old `claimRef`, a new PVC binds to the same PV and
Postgres finds all patients. (The backup file time is UTC.)

Final state: `health-db-pv` and `health-backup-pv` are both `Bound`. Adminer answers
HTTP 200 at `http://192.168.49.2:30080`.

## 5. Adminer

URL: `http://192.168.49.2:30080` (or `minikube service adminer -n health-db --url`).
Login: System **PostgreSQL**, Server **postgres**, Username **health_admin**,
Password **Health@2026**, Database **healthdb**.
Tables shown: `patients`, `consultations`, `facilities`, view `regional_summary`.

## 6. Problems and fixes

| Problem | Fix |
|---|---|
| kubectl and minikube were not installed. | Installed them with the official binaries (`sudo install` into `/usr/local/bin`). |
| The first `minikube start` took more than 10 minutes, because it downloaded the base image (~530 MB) and the Kubernetes images (~360 MB). | Waited. Later starts use the cache and take about 1 minute. |
| `demo-backup-and-retain.sh` used `sleep 15` to wait for the backup job. This is too short if the image must be downloaded, and it wastes time otherwise. | The job name is stored in `JOB`, and the script uses `kubectl wait --for=condition=complete job/$JOB --timeout=180s`. It also prints `kubectl logs job/$JOB`. |
| `health-backup-pvc` showed `Pending` after deploy. | Not a bug: this is how `WaitForFirstConsumer` works. It binds when the backup job runs. |

No other errors: all YAML files and the other scripts worked without changes.
