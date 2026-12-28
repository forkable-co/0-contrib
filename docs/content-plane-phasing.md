# Content plane — Phase 1 & 2 phasing

**Status:** proposed · **Date:** 2026-12-28 · **Scope:** a buildable plan for cross-app documents + capabilities

The design is [`platform-content-and-capabilities.md`](platform-content-and-capabilities.md) (the content
plane + capability bus) over the identity model in [`identity-architecture.md`](identity-architecture.md)
(Keycloak as IdP, id0 as a thin identity-api, per-org entitlements, the gateway/shell). **This note is the
implementation phasing**, not new design — it records the slices, the load-bearing decision, concrete
touch-points, and the risks, so the work can start without re-scoping.

## Where it stands (Phase 0 — done)

`zero-docstore` (0-libs) is built and both **pdf0** and **file0** consume it — but as **per-app instances**:
each app has its own Postgres, its own `relationships` (authz) table, and its own identity. A document in one
app is invisible to another. (Blob backends were made uniformly configurable — fs/pg/s3/webdav — across pdf0
and file0 in Dec 2026.)

### The three gaps that make it siloed today

1. **Separate databases** — each app dials its own `DATABASE_URL`; same schema, different data.
2. **file0 is not on suite identity** — it uses password auth with locally-generated `tenant_id`s and has **no
   `id0.rs`**. pdf0 already reuses the Keycloak `org` uuid as its `tenant_id`
   (`pdf0/crates/server/src/id0.rs`).
3. **Authz is per-app** — each app loads tuples from its own `relationships` table into an in-memory
   `MemStore` per request (`load_engine`); a grant made in file0 is invisible to pdf0.

## The load-bearing decision (settle first)

**1a topology — one shared content-plane Postgres (recommended: the design's minimum, far less work) vs a
standalone docstore service.** Everything downstream depends on it; nothing in Phase 1 should start before it.

## Phase 1 — slices

### 1a · shared substrate (no UX change)

- One shared content-plane Postgres that both apps' `DocStore` dial (the idempotent `MIGRATION_SQL`
  converges the schema).
- **Port `pdf0/src/id0.rs` into file0** (additive, as grid0/pdf0 did) so `org → tenant_id` is the *same* uuid
  in both apps.
- One shared `relationships` table in that DB; point both apps' `load_engine` at it. Object types
  (`document`/`folder`) and perms (`view`/`edit`/`manage`) already match; pdf0 adds `sign`/`signer`.
- Caller identity is the Keycloak token (org = tenant, entitlements); the gateway gates routing and each app
  re-gates on its product key. No `X-Tenant-Id` anywhere.
- **Acceptance:** an integration test — grant a document in file0, read it (RLS + ReBAC) in pdf0.

> ⚠️ file0's identity adoption is a real cut-over for *existing* password users (their `tenant_id` ≠ org);
> needs a backfill plan. Greenfield/demo it is moot. pdf0 avoided this by reusing the uuids from the start.

### 1b · first cross-app capability, in-process

A file0-authored document is opened and **rendered to PDF by pdf0**; the `pdf` rendition appears back on the
*same* document — no download/upload, tenancy (RLS) + per-doc authz (ReBAC) honoured across both apps.

- Relax pdf0's PDF-only assumption (`pdf0/store/docstore.rs`, `const PDF`).
- Add a **`doc.render`** capability (a `zero-command` in `pdf0/commands.rs`, or a route in
  `routes/documents.rs`): read the source rendition via `DocStore::read_rendition`, run `pdf0-doc::format`
  to produce PDF bytes, `DocStore::put_rendition` with `Provenance::derived("doc.render", source_id)` and
  `format:"pdf"` (`unique(document_id, format)` → added once, then versioned).
- The shell deep-links into pdf0's entitled iframe: `{pdf0}/enter?token=…#doc=<D>` (`gateway/portal.rs`).
- The file0 owner grant now lives in the shared `relationships` table, so pdf0's `require view/edit` on `D`
  passes with no re-grant — the cross-app grant working.
- **Crates/endpoints:** `zero-docstore` (`read_rendition`/`put_rendition`/`list_documents_with`),
  `pdf0-doc::format`, `pdf0/{store/docstore.rs,commands.rs,routes/documents.rs,id0.rs,authz.rs}`,
  `file0/{id0.rs(new),authz.rs,routes/documents.rs,main.rs}`, `gateway/portal.rs`, `id0`. **Not** in this
  slice: the cross-service bus, `zero-secrets`.

### 1c · the remote capability bus (only when needed)

Expose `POST /v1/mcp` per app (the registry already exists: `zero-command` + its `mcp.rs` JSON-RPC,
transport-agnostic) and teach the gateway to route `capability → service`. This is the groundwork for Phase 2;
the 1b slice deliberately side-steps it by having pdf0 act in-process.

## Phase 2 — shell composition + the cross-app journey (design §5/§7)

- **Capability routing matured** (1c): a capability (e.g. `pdf.sign`) invoked *remotely* on a shared document;
  the gateway resolves capability→service; both ends read/write the shared plane so bytes never round-trip
  the user.
- **Worked example end-to-end:** word0 `docx` → `doc.render(pdf)` adds a `pdf` rendition → the signing
  capability reads it, writes `pdf/signed` — all renditions of one document `D`.
- **Prerequisite:** **word0 adopts `zero-docstore` + id0 identity** — it is not on the content plane today
  (its own storage), so this mirrors the pdf0 Phase-0 adoption (pdf0 #18).
- **Signing** is the capability here; it is blocked on the separate org-seal vs request-signatures decision,
  and its crypto/custody lives in `zero-secrets`.

## Open design decisions (from the design doc §10)

1. Shared DB vs docstore service (the load-bearing call above).
2. **Shared tuple store vs federated** — the design recommends one shared store: a single `relationships`
   table, or a `zero-authz` Postgres `TupleStore`. Decide per-request `MemStore`-load (simplest; both apps
   already do it) vs a persistent Postgres `TupleStore`.
3. **Capability routing** — gateway-resolved registry vs app-advertised.
4. **Rendition-format vocabulary** — pdf0 assumes exactly one `pdf` rendition; the plane allows many. Settle
   `pdf` / `pdf-signed` / `docx` / `ORIGINAL`, and whether a document's "source" format is a first-class field
   (today it is just the oldest rendition).

## Risks to hold

- **Tenancy under a shared DB** rests on every app mapping `org → the same tenant_id` under forced RLS; one
  app writing a wrong `tenant_id` punctures isolation. The id0 projection must be identical and reviewed in
  every app.
- **Blob backend must match** across apps sharing the plane (same backend/bucket) or a rendition written by
  one is unreadable by another.
- **Entitlement honesty** — a cross-app action only works if the org is entitled to the target product; show
  a disabled capability with the reason otherwise (honest state).
- Every new table/migration/route follows the standards gate (RLS policy shipped per table, tenant-scoped
  transactions, naming).
