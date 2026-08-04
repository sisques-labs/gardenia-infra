# gardenia (Helm chart)

Deploys `gardenia-api` + `gardenia-web`, a CloudNativePG-managed Postgres cluster, and a
standalone RustFS instance — one Helm release per environment/namespace
(`develop`/`staging`/`production`), all data-bearing volumes backed by NFS on the NAS.

Run `../../platform` first — this chart assumes csi-driver-nfs, cert-manager and the
CloudNativePG operator are already installed cluster-wide.

## Deploy an environment

```bash
NS=develop   # or staging / production
kubectl create namespace $NS

# 1. Manual secrets — copy the .example files, fill in real values, apply them.
cp secrets/api-secret.example.yaml /tmp/api-secret.yaml
cp secrets/rustfs-secret.example.yaml /tmp/rustfs-secret.yaml
# edit /tmp/*.yaml with real values, then:
kubectl apply -n $NS -f /tmp/api-secret.yaml -f /tmp/rustfs-secret.yaml

# 2. Install/upgrade the release
helm upgrade --install gardenia . \
  -n $NS \
  -f values.yaml -f values-$NS.yaml
```

`helm upgrade --install` is idempotent — re-run it any time (new image tag, config change,
scaling) and it applies the diff.

## First deploy in a namespace — RustFS bucket

RustFS starts empty. Before the api's file uploads will work, create the bucket named in
`api.env.FILES_S3_BUCKET` (default `gardenia-files`) once via the console:

```bash
kubectl -n $NS port-forward svc/gardenia-rustfs 9001:9001
# open http://localhost:9001, log in with the access-key/secret-key from
# secrets/rustfs-secret.example.yaml, create the bucket
```

## Migrations

`gardenia-api` runs TypeORM migrations automatically on boot unless
`DATABASE_MIGRATIONS_RUN=false` (see `src/core/config/postgres.config.ts` in the api repo).
This chart deliberately leaves that on the Deployment itself rather than a separate Job:

- The api image ships **without** `npm`/`npx`/`pnpm` and without `src/` (stripped in the
  production Dockerfile stage) — the repo's `migration:run` CLI script needs both, so it
  cannot run inside the production image as a standalone Job/hook without changes to
  `gardenia-api` itself (out of scope for this repo).
- The Deployment's rolling-update strategy is `maxSurge: 1, maxUnavailable: 0` specifically
  so a new pod must pass its readiness probe (which only comes up after migrations
  complete) before the old pod is torn down — new code and its migrations land together,
  one pod at a time.
- For `production` with `replicaCount > 1`: if you roll out a change with a new migration
  while multiple replicas restart close together, more than one pod may attempt to run
  migrations concurrently. Recommended when shipping a migration-bearing release to
  production: temporarily set `api.replicaCount: 1` for that rollout, then scale back up.

## Scaling

- **api / web**: stateless — bump `replicaCount`, or set `hpa.enabled: true` (already on by
  default in `values-production.yaml`).
- **Postgres**: bump `postgres.instances` (CloudNativePG adds streaming replicas
  automatically — needs that many schedulable nodes). Read-heavy workloads can point at the
  `<release>-postgres-ro` Service CloudNativePG creates automatically once there's more
  than one instance; the api currently only uses `-rw`.
- **RustFS**: this chart deploys **standalone mode** (1 pod, 1 PVC) deliberately — see the
  root `k8s/README.md` for why, and what moving to distributed mode would involve.

## Known caveats (from the app repos, not fixable from here)

- `gardenia-api`'s `GET /api/health` is liveness-only (no DB check) — both probes point at
  it for now. A real readiness probe needs a DB-connectivity check added to `gardenia-api`.
- `gardenia-web` has no dedicated health endpoint — probes hit `/`, which 307-redirects to
  a locale-prefixed page; Kubernetes treats any 2xx/3xx as a passing probe, so this works,
  but a purpose-built `/api/health` route would be more precise.
- GraphQL Playground (`/graphql`) is enabled unconditionally in `gardenia-api`, including in
  `production` — there's no env-gated toggle to disable it from this chart alone.

## Files

| Path | Purpose |
|---|---|
| `values.yaml` | Environment-agnostic defaults |
| `values-{develop,staging,production}.yaml` | Per-environment overrides (image tag, hosts, replica counts, sizing) |
| `templates/api/` | api Deployment, Service, Ingress, HPA |
| `templates/web/` | web Deployment, Service, Ingress, HPA |
| `templates/postgres/cluster.yaml` | CloudNativePG `Cluster` CR |
| `templates/rustfs/` | RustFS StatefulSet + Service |
| `secrets/*.example.yaml` | Reference for the Secrets you must create manually per namespace |
