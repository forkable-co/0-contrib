# Content plane — Phase 1 & 2 phasing

**Status:** proposed · **Date:** 2026-12-28 (rev 2026-12-30: +1d pdf0 store retirement; s2s-auth settled) · **Scope:** a buildable plan for cross-app documents + capabilities

The design is [`platform-content-and-capabilities.md`](platform-content-and-capabilities.md) (the content
plane + capability bus) over the identity model in [`identity-architecture.md`](identity-architecture.md)
(Keycloak as IdP, id0 as a thin identity-api, per-org entitlements, the gateway/shell). **This note is the
implementation phasing**, not new design — it records the slices, the load-bearing decision, concrete
touch-points, and the risks, so the work can start without re-scoping.

## The topology — settled: file0 is the docstore service

`file0` is **chartered as the suite's standalone document-store service** — its own spec is explicit
(`file0/AGENTS.md`): *"the shared file layer of the suite … exposed through a documented integration
surface … a standalone app that other apps integrate with; they do not embed it."* The content plane is
therefore **one service (file0) that owns the documents, renditions, bytes and per-document authz**, and the
other apps (pdf0, word0, grid0) are **clients** of it over its API. There is **one content-plane database —
file0's** — not a shared Postgres that every app dials.

> This supersedes the earlier "shared content-plane Postgres both apps dial" phrasing. That alternative
> spreads docstore writes (and the `tenant_id` projection that enforces tenancy) across every app, which is
> exactly what file0's charter avoids by making file0 the single writer. One service, one store, one authz
> tuple home.

## Where it stands (Phase 0 — done, but not yet used as a service)

`zero-docstore` (the **library** crate, `0-libs/crates/zero-docstore`) is built: document identity +
renditions + lineage over an OpenDAL blob seam (fs/pg/s3/webdav). **file0 embeds it** and adds folders,
listing, permissions and version history, with its own Postgres under RLS. **pdf0 also embeds its _own_
instance** of `zero-docstore` against its _own_ Postgres. So the library is done, file0 is the intended
service — but **no app uses file0 as its store yet**; each is a silo and a document in one is invisible to
another. (Blob backends were made uniformly configurable — fs/pg/s3/webdav — across pdf0 and file0 in
Dec 2026.)

### The three gaps that make it siloed today

1. **No app is a client of file0.** pdf0 (and word0/grid0) embed their own docstore + Postgres instead of
   reading/writing documents through file0's integration surface. The surface for cross-app callers does not
   exist yet.
2. **file0 is not on suite identity.** It uses password auth with locally-generated `tenant_id`s and has
   **no `id0.rs`** and no `/enter` — so the gateway shell can't open it and a suite token can't address it.
   pdf0 already reuses the Keycloak `org` uuid as its `tenant_id` and has the `/enter` handler
   (`pdf0/crates/server/src/id0.rs`).
3. **Authz is per-app.** Each app loads ReBAC tuples from its _own_ `relationships` table into an in-memory
   `MemStore` per request (`load_engine`); a grant made in one app is invisible to another. With file0 as the
   service, the per-document tuples belong to **file0** (it owns the documents), checked by clients via the
   service.

## Phase 1 — slices

### 1a · file0 becomes a usable service (no UX change to its own library)

Make file0 addressable by the suite, not just by its own SPA session.

- **Port `pdf0/crates/server/src/id0.rs` into file0** (additive, as grid0/pdf0 did) so a Keycloak token's
  `org` maps to the **same** `tenant_id` file0 already stores under RLS, and add the `GET /enter?token=…`
  handler so the gateway shell can open file0's library.
- **Expose the documents + renditions surface to cross-app callers** authenticated by a suite token (not just
  the browser session): list/read/create documents and `read_rendition` / `put_rendition`, each gated by
  file0's existing `zero-authz` ReBAC (`view` to read, `edit` to add a rendition). This is file0's existing
  `/v1/documents` + `zero-docstore` calls, promoted from "my SPA's session" to "any entitled suite caller."
- **file0 owns the content-plane authz.** Its `relationships` table is the one home for per-document tuples
  on shared documents; clients never keep their own copy — they ask file0 (directly, or the capability runs
  inside file0).
- Caller identity is the Keycloak token (org = tenant, entitlements). No `X-Tenant-Id` anywhere.
- **Acceptance:** with a suite token, create a document in file0 over the API, grant `view` to another user,
  and read it back as that user (RLS + ReBAC) — all through file0's service surface, no SPA session.

> ⚠️ file0's identity adoption is a real cut-over for *existing* password users (their `tenant_id` ≠ org);
> needs a backfill plan. Greenfield/demo it is moot. pdf0 avoided this by reusing the uuids from the start.

### 1b · first cross-app capability — pdf0 renders a file0 document

A file0-authored document is **rendered to PDF by pdf0**, and the `pdf` rendition is written **back onto the
same file0 document** — no download/upload, tenancy (RLS) + per-doc authz (ReBAC) honoured, because file0 is
the one store and the one authz home.

- **pdf0 becomes a client of file0** for shared documents: add a file0 client (read the source rendition,
  put the result rendition) and stop requiring its own embedded docstore for these. Relax pdf0's PDF-only
  assumption (`pdf0/store/docstore.rs`, `const PDF`) so a non-PDF source can be read and rendered.
- Add a **`doc.render`** capability (a `zero-command` / route): read the source rendition from file0 via the
  service, run `pdf0-doc::format` to produce PDF bytes, and `put_rendition` back to file0 with
  `Provenance::derived("doc.render", source_id)` and `format:"pdf"` (`unique(document_id, format)` → added
  once, then versioned).
- The shell deep-links into pdf0's entitled iframe to drive the render; the result appears in file0's
  library (and pdf0's view of the same document) as a `pdf` rendition.
- The file0 owner grant already lives in file0's `relationships` table, so pdf0's `require view/edit` check —
  made **against file0** — passes with no re-grant. That is the cross-app grant working.
- **Crates/endpoints:** `zero-docstore` (`read_rendition`/`put_rendition`/`list_documents_with`),
  `pdf0-doc::format`, a new **file0 client** in pdf0, `file0/{id0.rs(new),authz.rs,routes/documents.rs,
  main.rs}`, `pdf0/{store→file0-client, commands.rs, routes/documents.rs}`, `gateway/portal.rs`, `id0`.
  **Not** in this slice: the remote capability bus, `zero-secrets`.

> Placement note: in 1b the render may run **inside file0** (file0 invokes pdf0's render engine as a
> capability) **or inside pdf0** (pdf0 reads from / writes to file0 as a client). Either keeps file0 the one
> store; start with whichever is less code against today's shape and record the choice in the PRs.

### 1c · the remote capability bus (only when needed)

Expose `POST /v1/mcp` per app (the registry already exists: `zero-command` + its `mcp.rs` JSON-RPC,
transport-agnostic) and teach the gateway to route `capability → service`. This is the groundwork for Phase 2;
the 1b slice deliberately side-steps a general bus by having the two services talk directly.

### 1d · pdf0 edits a file0 document in place — and retires its own suite store

1b proved the write path (a derived `pdf` rendition goes back onto the file0 document). But today, when the
shell deep-links a file0 PDF into pdf0 (`/app/?open=<file0-doc-id>`), pdf0 lands it in a **read-only
`FileViewer`** — a column of page images from `/v1/file0/documents/{id}/pages`, with none of the product: no
ribbon, no annotate, no edit, no OCR. The full `Editor` only runs on pdf0's **own** documents (`openId` → its
embedded docstore). So a suite document is a second-class citizen in the very app meant to edit it, and pdf0
still keeps a parallel document store. This slice closes both.

- **Open a file0 document in the full `Editor`, not the viewer.** Opening a file0 doc offers **View** or
  **Edit / annotate** (the workflow should reflect intent, not force a dead reader). Edit loads the file0
  document into the same `Editor` the native path uses — every capability available — reading its source /
  `pdf` rendition through the file0 client (the bytes never round-trip the browser, as in 1b).
- **Saves persist back to file0.** An annotate / redact / page-op / OCR result is written back as a **new
  version of the `pdf` rendition** (`PUT /v1/documents/{id}/renditions/pdf`, `Provenance::derived(…, source)`);
  file0's version history (`/versions`) keeps the edit chain. One file0 document, versioned renditions — not a
  divergent pdf0 copy.
- **Retire pdf0's own store for suite documents.** When pdf0 is **embedded** (`EMBEDDED` / `FILE0_URL` set),
  **file0 is the authoritative document store**; pdf0 no longer creates or lists documents in its own
  `/v1/documents` + `pdf0-postgresql` for suite content. pdf0's `/v1/documents` library view becomes a view
  **over file0** (it already proxies `/v1/file0/documents`). The document store is what retires — pdf0 may keep
  Postgres for non-document state (render cache, live-session bookkeeping) if that is simpler than going
  stateless.
- **Standalone pdf0 is unchanged.** pdf0 is also a standalone self-hostable product (its own login, no shell,
  `FILE0_URL` unset); standalone it keeps its embedded `zero-docstore`. "Retirement" removes the *parallel
  suite* store, not pdf0's ability to stand alone — the split is the existing `EMBEDDED` seam, not a new one.
- **Authz unchanged.** pdf0 acts on file0 as the **end user** (their Keycloak token, stashed at `/enter`);
  file0's ReBAC authorizes `view` to read and `edit` to write a rendition. No new grants, no service account.
- **Crates/endpoints:** `pdf0/{web/src/App.tsx (FileViewer→Editor on a file0 doc), file0.rs (rendition
  write/version), routes/documents.rs (library→file0), commands.rs (save path→file0)}`, file0 `renditions`/
  `versions` (already present). **Not** in this slice: word0/grid0 (Phase 2), the remote bus (1c).

## Phase 2 — shell composition + the cross-app journey (design §5/§7)

- **Capability routing matured** (1c): a capability (e.g. `pdf.sign`) invoked *remotely* on a shared document;
  the gateway resolves capability→service; the capability reads/writes **file0** so bytes never round-trip
  the user.
- **Worked example end-to-end:** word0 `docx` (stored in file0) → `doc.render(pdf)` adds a `pdf` rendition →
  the signing capability reads it, writes `pdf/signed` — all renditions of one file0 document `D`.
- **Prerequisite:** **word0 becomes a file0 client + adopts id0 identity** — it is not on the content plane
  today (its own storage), so this mirrors file0's Phase-1a adoption.
- **Signing** is the capability here; it is blocked on the separate org-seal vs request-signatures decision,
  and its crypto/custody lives in `zero-secrets`.

## Open design decisions (from the design doc §10)

1. ~~Shared DB vs docstore service~~ — **settled: file0 is the docstore service** (see the topology section;
   its charter decides it). One content-plane DB (file0's); clients use file0's API, not its DB.
2. **Where the render runs in 1b** — capability inside file0 (file0 calls pdf0's engine) vs pdf0 as a file0
   client (pdf0 reads/writes file0). Both keep file0 the one store; pick the smaller diff first (1b note).
3. **Capability routing** (1c/Phase 2) — gateway-resolved registry vs app-advertised.
4. **Rendition-format vocabulary** — pdf0 assumes exactly one `pdf` rendition; the plane allows many. Settle
   `pdf` / `pdf-signed` / `docx` / `ORIGINAL`, and whether a document's "source" format is a first-class field
   (today it is just the oldest rendition).
5. **Existing pdf0-native suite documents (1d cut-over)** — on retiring pdf0's embedded suite store, what
   happens to documents already created there? Options: (a) one-shot migrate them into file0 as documents
   with a `pdf` rendition; (b) treat the embedded store as dev/demo-only and drop it (greenfield). Mirrors
   file0's own 1a password-user backfill caveat. **Decision needed before 1d ships.**
6. **Does embedded pdf0 keep any Postgres (1d)?** The *document* store retires to file0; pdf0 may still want
   Postgres for non-document state (render cache, live-session bookkeeping) or could go stateless when
   embedded. Lower-stakes — settle during 1d, record in the PR.
7. **Edit-save granularity (1d)** — persist every in-editor edit as a new `pdf` rendition version
   (full history, chattier), vs. debounce / save-on-close (fewer versions). Recommended: version on explicit
   save / close, not per keystroke.

## Risks to hold

- **Tenancy rests on file0's `org → tenant_id` projection being correct and under forced RLS.** As the single
  writer, file0 is the one place this must be right (a narrower surface than every app mapping it) — the id0
  projection ported from pdf0 must be reviewed.
- **One blob backend, file0's.** Because only file0 touches bytes, the "backends must match across apps" risk
  from the shared-DB model goes away; clients never read blobs directly.
- ~~**Service-to-service auth.**~~ **Settled in 1b's implementation: the end-user's token is forwarded.**
  pdf0 stashes the caller's Keycloak token at `/enter` (`S_TOKEN = "id0_token"`) and calls file0 with it
  (`bearer_auth`); file0 authorizes exactly as for its own UI (`view` to read a rendition, `edit` to write).
  No service account, no on-behalf-of. Consequence to hold: a client can only act on file0 while the user's
  token is valid — a background/async capability (not in 1b/1d) would still need a service-account story.
- **Entitlement honesty** — a cross-app action only works if the org is entitled to the target product; show
  a disabled capability with the reason otherwise (honest state).
- Every new table/migration/route follows the standards gate (RLS policy shipped per table, tenant-scoped
  transactions, naming).
