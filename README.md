# Group 4: Regional Health Database on Kubernetes

**Key concept:** Persistence. Patient data must not be lost when a Pod restarts.
**Kubernetes solution:** PersistentVolume (PV) and PersistentVolumeClaim (PVC) on local storage.

## 1. Problem

A regional health service keeps patient records (identity, region, consultations) in a PostgreSQL database
running in a Kubernetes Pod. Pods are temporary: a crash, an update or a node restart deletes the Pod and
creates a new one. By default the container's files are deleted with it, so **every patient record is lost**.

## 2. Solution

Store the database files outside the Pod, in a PersistentVolume.

| Object | Role in the project |
|---|---|
| StorageClass `local-health` | Defines local storage (folder on the node), static provisioning, `WaitForFirstConsumer` |
| PersistentVolume `health-db-pv` | 2 Gi on the node at `/data/health-db`, `ReadWriteOnce`, reclaim policy `Retain` |
| PersistentVolumeClaim `health-db-pvc` | The database's request for 2 Gi, bound to the PV |
| Deployment `postgres` | PostgreSQL 17, data folder mounted from the PVC, strategy `Recreate` |
| Secret `postgres-secret` | Database name, user and password |
| ConfigMap `postgres-init` | Tables (facilities, patients, consultations) and sample data, run only on first start |
| Service `postgres` | Stable internal name for the database |
| Deployment + NodePort `adminer` | Web page to view the data (port 30080) |
| CronJob `postgres-backup` + PV/PVC | Bonus: daily `pg_dump` to a second volume |

## 3. Architecture

```
                         Kubernetes cluster (minikube)  ·  namespace health-db
  Browser ──:30080──▶ Service adminer ──▶ Pod adminer
                                              │
                                              ▼
                                       Service postgres:5432
                                              │
                                              ▼
           Secret ──▶  Pod postgres  ◀── ConfigMap (schema + seed, first start only)
                          │  /var/lib/postgresql/data
                          ▼
                    PVC health-db-pvc  ──bound──▶  PV health-db-pv (Retain)
                                                        │
                                                        ▼
                                         Node disk: /data/health-db   ◀── survives Pod restarts

  CronJob postgres-backup ──pg_dump──▶ PVC health-backup-pvc ──▶ PV ──▶ /data/health-backup
```

## 4. Files

```
k8s/00-namespace.yaml               namespace health-db
k8s/01-secret.yaml                  database credentials
k8s/02-configmap-init.yaml          schema + sample patients
k8s/03-storageclass.yaml            local storage class
k8s/04-persistent-volumes.yaml      PV for data + PV for backups
k8s/05-persistent-volume-claims.yaml PVC for data + PVC for backups
k8s/06-postgres-deployment.yaml     PostgreSQL using the PVC
k8s/07-postgres-service.yaml        internal Service
k8s/08-adminer.yaml                 web UI + NodePort 30080
k8s/09-backup-cronjob.yaml          daily backup
demo/no-persistence.yaml            same database with emptyDir (the problem)
scripts/deploy.sh                   deploy and show all objects
scripts/demo-no-persistence.sh      proof that data is lost without PV
scripts/demo-persistence.sh         proof that data survives with PV/PVC
scripts/demo-backup-and-retain.sh   backup job + Retain policy demo
scripts/cleanup.sh                  remove everything (--wipe-data to delete files)
```

## 5. Run it (Ubuntu + minikube)

```bash
# Install kubectl and minikube (skip if already installed)
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" && \
sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl && \
curl -LO https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64 && \
sudo install minikube-linux-amd64 /usr/local/bin/minikube

# Start the cluster and deploy
minikube start --driver=docker && \
chmod +x scripts/*.sh && \
./scripts/deploy.sh
```

Adminer login (open the URL printed by the script): System **PostgreSQL**, Server **postgres**,
Username **health_admin**, Password **Health@2026**, Database **healthdb**.

## 6. Demo order for the presentation

1. `./scripts/demo-no-persistence.sh`: the patient is lost after the Pod restarts (**the problem**).
2. `./scripts/deploy.sh`: PV and PVC are `Bound`, sample data is loaded.
3. `./scripts/demo-persistence.sh`: add a patient, delete the Pod, the new Pod still has the patient (**the solution**).
4. Show the same data in Adminer in the browser.
5. Bonus: `./scripts/demo-backup-and-retain.sh`: backup file created; PVC deleted but data kept thanks to `Retain`.

## 7. Team split (3 members)

| Member | Part | Presents |
|---|---|---|
| Member 1 | Storage layer: StorageClass, PV, PVC, Retain policy, backup volume | Problem + PV/PVC concepts, persistence demo |
| Member 2 | Database layer: Secret, ConfigMap (schema + data), Deployment, Service, probes | Architecture, how the Pod uses the PVC |
| Member 3 | Access and operations: Adminer, NodePort, CronJob, scripts | No-persistence demo, Adminer, backup, conclusion |

## 8. Limits and improvements

- `hostPath` storage is tied to one node: fine for a lab, not for a multi-node cluster.
  In production use network or cloud storage (NFS, Ceph, AWS EBS, Azure Disk) with **dynamic provisioning**.
- For several database replicas, use a **StatefulSet** with `volumeClaimTemplates` (one PVC per replica).
- Secrets are only base64-encoded: use a secret manager and encryption at rest for health data.
- Keep backups on a different disk or site (3-2-1 rule).
