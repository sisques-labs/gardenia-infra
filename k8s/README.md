# Gardenia on Kubernetes (self-hosted k3s)

Replaces the old EC2/Terraform stack. API + web run in a self-hosted, multi-node k3s
cluster; Postgres and object storage also run in-cluster but persist their data on a QNAP
NAS over NFS, decoupled from any single cluster node.

```
                    ┌─────────────────────────── k3s cluster ───────────────────────────┐
                    │                                                                    │
  Traefik Ingress ──┼──► web (Deployment) ──► api (Deployment) ──► Postgres (CloudNativePG)
  (cert-manager)    │         │                                          │
                    │         └──────────────────► RustFS (StatefulSet) ─┘
                    │                                    │
                    └────────────────────────────────────┼────────────────────────────────┘
                                                           │  NFS (csi-driver-nfs)
                                                           ▼
                                                    QNAP NAS (192.168.0.111)
```

- **api / web**: stateless, scale by adding replicas across nodes — this is the easy kind
  of scalability.
- **Postgres (CloudNativePG)** and **RustFS**: the pods can be rescheduled to any node
  because their data isn't tied to a node's local disk — it lives on the NAS. That's what
  makes them safe to run in a multi-node cluster at all. True read-scaling for Postgres
  (streaming replicas) is one `postgres.instances` bump away once you have the nodes for it;
  see `charts/gardenia/README.md`.

## Layout

| Path | Purpose |
|---|---|
| `platform/` | Cluster-wide prerequisites — install **once**: csi-driver-nfs + NFS StorageClass, cert-manager + ClusterIssuer, CloudNativePG operator |
| `charts/gardenia/` | The Helm chart — one release per environment (`develop`/`staging`/`production`) |

Start with `platform/README.md`, then `charts/gardenia/README.md`.

## Why RustFS instead of MinIO

RustFS was the explicit choice for this deployment. Worth knowing going in: the project
itself currently ships as **alpha** and its publisher does not recommend it for production
yet. It's deployed here in standalone mode (1 pod, 1 PVC) to keep the blast radius small.
MinIO is the mature, battle-tested alternative with an almost identical deployment shape
(StatefulSet + PVC + S3-compatible API) if RustFS turns out not to be stable enough —
swapping later means changing `templates/rustfs/` and the `FILES_S3_*` env vars, nothing
else in the chart.

## Why NFS instead of iSCSI for Postgres

NFS was the deliberate choice here too, for simplicity (one CSI driver for everything).
Postgres is more sensitive to storage semantics than most workloads — NFS's file-level
locking/caching behavior is a known rough edge for databases, whereas iSCSI (block storage)
avoids it entirely. This works fine at the scale described, but if you ever see odd
Postgres I/O behavior, moving *just* the Postgres volume to an iSCSI-backed StorageClass
(via `democratic-csi` or similar, if the QNAP supports iSCSI) is the standard fix — nothing
else in this chart would need to change, since `postgres.storage` in `values.yaml` already
takes a `storageClass` independently of RustFS's.
