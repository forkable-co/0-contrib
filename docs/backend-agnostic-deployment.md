# Backend-agnostic deployment — run the suite on any cloud, store data in any object store

**Status:** proposed · **Date:** 2027-01-02 · **Scope:** suite-wide deployment portability (compute/cloud)
and user-data storage portability (object-storage products) · **Related:**
[`content-plane-phasing.md`](content-plane-phasing.md) (file0 is the single byte writer),
[`app-upgrade-workflow.md`](app-upgrade-workflow.md) (the umbrella release + updater),
[`platform-content-and-capabilities.md`](platform-content-and-capabilities.md) §11 (adopt OpenDAL, build the
thin model), [`../standards/core.md`](../standards/core.md) §5 (self-hostability / no lock-in).

## 1. The goal

The suite must deploy **on any compute/cloud** (Kubernetes via Helm, from a managed cluster to a single
node) and keep **user data in any object-storage product** (AWS S3, GCS, Azure Blob, DigitalOcean Spaces,
Cloudflare R2, MinIO, Backblaze B2, a WebDAV box, or none — bytes in Postgres for a demo). No part of the
product may assume a particular cloud, a particular object store, or a credential style only one vendor
offers. This is `core.md` §5 ("no lock-in") made operational for the operator who *runs* the suite, not just
the one who reads its source.

## 2. Why this is mostly an exercise in *finishing*, not inventing

The architecture already points the right way, because of two earlier decisions:

- **One byte writer.** Per `content-plane-phasing.md`, **file0 is the suite's single document-store
  service**; every other app is a client over file0's API and **never touches blobs directly**. So the
  entire suite's object-storage choice is configured in **exactly one place** — file0 — and the "backends
  must match across apps" risk is already gone. This is the single most important enabler: we make *one*
  service backend-agnostic, not eight.
- **A standards-based seam.** `zero-docstore` (`0-libs`) stores rendition *bytes* through a `BlobStore`
  trait whose object-store implementation is a thin wrapper over an **Apache OpenDAL `Operator`**
  (`OpenDalBlobStore`). The crate is already fully backend-neutral — it takes a prebuilt `Operator` and never
  names a backend. OpenDAL ships 50+ services (S3, GCS, Azure Blob, WebDAV, fs, …). **Backend selection,
  credentials and the one compiled-in `services-*` feature live in the consuming app (file0), by design.**

So the work is to (a) widen file0's backend selection to the object stores operators actually ask for,
(b) make every one of them configurable from the Helm chart **with credentials in a Secret, not plaintext
values**, and (c) close the remaining compute-portability gaps in the umbrella chart. Very little new
invention; mostly wiring the seam through to the operator's values file.

## 3. Current state (verified against `origin/main`, 2027-01-02)

### 3a. Object storage — what's wired vs. what's available

| Backend | In OpenDAL | Wired in file0 (`BlobConfig` + `services-*` feature) | Configurable from the chart |
|---|---|---|---|
| `fs` (local disk) | ✅ | ✅ | ✅ (`blob.backend: fs`) — needs a writable volume |
| `pg` (bytes in Postgres) | n/a (native) | ✅ — the chart **default** | ✅ (`blob.backend: pg`) |
| `s3` (AWS **& all S3-compatible**) | ✅ | ✅ — `endpoint`+`region` configurable, creds via env/instance-role chain | ⚠️ **only via the generic `env:` map — credentials end up in plaintext values** |
| `webdav` | ✅ | ✅ | ⚠️ same plaintext-env caveat |
| `gcs` (Google Cloud Storage) | ✅ | ❌ **not wired** | ❌ |
| `azblob` (Azure Blob) | ✅ | ❌ **not wired** | ❌ |

**Consequences that follow from the table:**

- **S3-compatible stores already work at the code level.** Because `BLOB_S3_ENDPOINT` + `BLOB_S3_REGION` are
  configurable and credentials fall back to OpenDAL's env/instance-role chain, **DigitalOcean Spaces,
  Cloudflare R2, MinIO, Backblaze B2 and on-prem S3 all run on the existing `s3` backend** — they are S3 API
  endpoints, not separate backends. AWS **IRSA** (pod-assumed IAM role) works with no static keys. This is a
  documentation + chart job, not new code — *with one exception* (§4, item 2: path-style addressing).
- **GCP and Azure — the two clouds an NGO operator is as likely to be on as AWS — are the real code gap.**
  GCS has an S3-compatible XML API but it is second-class (no IAM-condition parity, awkward HMAC keys) and
  Azure has no S3 surface at all, so both deserve their native OpenDAL backend rather than an S3 shim.
- **The chart cannot configure object storage safely.** file0's chart templates only `BLOB_BACKEND` (from
  `blob.backend`) and a generic `env:` map; the umbrella `file0:` block exposes **no `blob:` section at
  all**, so the suite default is `blob.backend: pg` (bytes in Postgres). To use S3 today an operator must
  hand-stuff `BLOB_S3_ACCESS_KEY_ID` / `BLOB_S3_SECRET_ACCESS_KEY` into `env:` — i.e. **secret keys in
  plaintext `values.yaml`**. That is the load-bearing gap for "configure any object store."

### 3b. Compute/cloud — what's portable vs. what assumes too much

**Already portable (file0 chart, and the per-app charts follow the same shape):**

- Ingress is neutral: `ingress.className` + free-form `annotations` (no hardcoded cloud load-balancer
  annotations), TLS block present.
- Database is a toggle: bundled Postgres **or** `externalDatabase.url` (a managed/cloud DB), pointed at a
  `NOSUPERUSER` role so RLS holds.
- `storageClassName: ""` (use the cluster's default class — portable across clouds).
- Hardened pod: `readOnlyRootFilesystem: true`, non-root, `drop: ["ALL"]`, `fsGroup`. `resources` set.
- The umbrella wires file0 + every app as cosign-signed OCI subcharts, each toggled by `.enabled`, upgraded
  by the TrueNAS-style updater (`app-upgrade-workflow.md`).

**Gaps:**

- **Keycloak is bundled-Postgres-only in the umbrella** — no `externalDatabase` passthrough like the apps
  have, so an operator who wants all databases on one managed cloud instance can't move Keycloak's.
- **Secrets are plaintext in umbrella values** (every `*Password`, and any blob credential per §3a). There is
  no `existingSecret` pattern, so the suite doesn't compose with sealed-secrets / external-secrets / a cloud
  secret manager — a real constraint for regulated or multi-cloud operators.
- **No non-Kubernetes path.** "Any compute" for a small NGO often means *one VM*, not a cluster. There is no
  single-node story. See the decision in §5.

## 4. Required work — object storage (Axis A)

1. **Wire GCS and Azure Blob as first-class backends in file0.**
   - `opendal` features: add `services-gcs`, `services-azblob`.
   - `BlobConfig`: add `Gcs { bucket, root, credential/credential_path, endpoint }` and
     `Azblob { container, root, endpoint, account_name, account_key/sas_token }` variants, selected by
     `BLOB_BACKEND=gcs|azblob`; build the operator in `main.rs`.
   - **Ambient credentials are mandatory, not optional.** Leave credentials unset → rely on OpenDAL's
     provider chain so **GCP Workload Identity** and **Azure Managed Identity / Workload Identity** work with
     no static secret, exactly as S3 already does for IRSA. Static keys are the fallback, via Secret only.
2. **Add an S3 path-style / virtual-host toggle** (`BLOB_S3_ENABLE_VIRTUAL_HOST_STYLE`, default path-style
   off = path-style on? — pick the default that makes **MinIO and on-prem S3 work out of the box**, since
   AWS/R2/Spaces accept virtual-host). Without this, MinIO and many on-prem S3 endpoints fail. Cheap unblock.
3. **Make every object backend configurable from the Helm chart, with credentials in a Secret.**
   - file0 chart `values.yaml`: a structured `blob:` block —
     `blob.backend` + `blob.s3.{bucket,region,endpoint,root,pathStyle}`,
     `blob.gcs.{bucket,root}`, `blob.azblob.{container,root,accountName}`, and for each a
     `blob.<b>.existingSecret` (+ key names) **or** inline `…secret` values rendered into the chart's own
     Secret (never into a plaintext env var). Template the `BLOB_*` env from the structured block and pull
     every credential via `secretKeyRef`.
   - Surface the whole block up through the umbrella `file0:` value (§ Axis B item, below), so an admin
     selects object storage from the one umbrella values file.
4. **Fail fast on a misconfigured backend (honest state, `core.md` §6).** On boot, after building the
   `Operator`, do a cheap reachability probe (e.g. `op.check()` / a stat of the root prefix) and refuse to
   start with a clear error if the bucket/container is unreachable or the credentials are wrong — rather than
   returning a 500 on the user's first upload.

## 5. Required work — compute/cloud (Axis B)

5. **Keycloak `externalDatabase` passthrough in the umbrella.** Let the bundled Keycloak Postgres be
   replaced by a managed DB DSN, the same toggle the apps already expose, so "all databases on one managed
   instance" is possible.
6. **An `existingSecret` pattern across the umbrella.** Every required password (and every blob credential)
   may be supplied by referencing a pre-existing Kubernetes Secret instead of a plaintext value, so the suite
   composes with sealed-secrets / external-secrets / cloud secret managers. Keep plaintext values as the
   turnkey default; add the reference as the production path.
7. **Non-Kubernetes "any compute" — decision, then (optionally) work.**
   **Recommendation: answer "any compute" with single-node Kubernetes (k3s/k0s), not a parallel
   docker-compose stack.** The suite is already a Helm composition with signed charts and a working updater;
   a compose stack would be a second, unversioned deployment artifact to maintain, test and secure in
   parallel — exactly the drift the umbrella exists to prevent. k3s gives a one-VM NGO the same chart, the
   same updater, the same upgrade guarantees. Work: document a k3s single-node install path (local-path
   storage class + `blob.backend: fs` or a bundled MinIO for S3 parity) in the suite README. Build a compose
   stack only if a concrete deployment needs it.

## 6. Sequencing

Load-bearing first:

- **file0 code** (items 1, 2, 4) — GCS + Azure backends, S3 path-style, boot reachability probe. One PR.
- **file0 chart** (item 3) — structured `blob:` block + Secret-backed credentials. One PR (depends on the
  code PR's env-var contract).
- **suite umbrella** (items 5, 6, and surfacing item 3) — Keycloak external DB, `existingSecret` pattern,
  `file0.blob.*` passthrough. One PR.
- **item 7** — documented here as a decision; README work follows only if adopted.

Every new value/env/migration still rides the standards gate (RLS unchanged — this is the byte plane only;
`releases.md` signing + annotations; honest-state on misconfig).

## 7. What this does not change

- **Tenancy and authz.** Bytes stay addressed by the tenant-namespaced, RLS-gated key
  (`zero-docstore::blob_key`); the object store never sees a document it isn't told the key for, and the
  metadata plane remains the boundary. Changing the backend changes *where bytes sit*, nothing about who may
  read them.
- **The single-writer topology.** file0 stays the one byte writer; clients never learn the backend.
- **Self-hostability.** Every backend is an open standard an operator already runs or can run; renditions
  stay open, exportable formats (`platform-content-and-capabilities.md` §8).
</content>
