# Platform bootstrap (once per cluster)

Everything here is cluster-scoped infrastructure: install it **once** on the k3s cluster,
before deploying any Gardenia environment with `k8s/charts/gardenia`. None of it is
per-namespace/per-environment.

## Prerequisites

- A working k3s cluster (`kubectl` pointed at it, `helm` installed locally)
- Traefik enabled (k3s ships it by default — nothing to install for ingress itself)
- NFS already exported on the QNAP NAS, reachable from every cluster node

## 1. csi-driver-nfs

Lets the cluster dynamically provision PersistentVolumes as folders on the NAS over NFS.

```bash
helm repo add csi-driver-nfs https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/master/charts
helm repo update
helm install csi-driver-nfs csi-driver-nfs/csi-driver-nfs \
  --namespace kube-system
```

Then edit `storage/storageclass-nfs.yaml` — set `share` to the real QNAP NFS export path
(Control Panel > Shared Folders > *share* > NFS Permissions), and confirm `server` matches
the NAS IP (`192.168.0.111`) — and apply it:

```bash
kubectl apply -f storage/storageclass-nfs.yaml
```

Verify:

```bash
kubectl get storageclass nfs-csi
```

## 2. cert-manager

Issues and renews TLS certs automatically for every Ingress.

```bash
helm repo add jetstack https://charts.jetstack.io
helm repo update
helm install cert-manager jetstack/cert-manager \
  --namespace cert-manager --create-namespace \
  --set crds.enabled=true
```

Edit `cert-manager/clusterissuer-letsencrypt.yaml` (set your real email), then:

```bash
kubectl apply -f cert-manager/clusterissuer-letsencrypt.yaml
```

Start with `letsencrypt-staging` in every environment's `values-*.yaml` until certs issue
cleanly (Let's Encrypt's production rate limits are easy to hit while iterating), then
switch `ingress.clusterIssuer` to `letsencrypt-prod`.

## 3. CloudNativePG operator

Manages the `Cluster` custom resource the chart creates per environment (primary/replica
Postgres, failover, backups).

```bash
helm repo add cnpg https://cloudnative-pg.github.io/charts
helm repo update
helm install cnpg cnpg/cloudnative-pg \
  --namespace cnpg-system --create-namespace
```

Verify:

```bash
kubectl -n cnpg-system get deployment cnpg-controller-manager
```

## Done — next step

With all three installed, deploy an environment: see `../charts/gardenia/README.md`.
