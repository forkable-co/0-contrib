# Platform content & capabilities — the suite as one product, not a set of silos

**Status:** proposed · **Date:** 2026-12-27 · **Scope:** suite-wide content model and cross-app capability composition

Companion to [`platform-identity-and-shell.md`](platform-identity-and-shell.md). That doc unifies
**identity, tenancy and navigation** — one sign-in, one org, a shell to move between apps — but it was
written before pdf0, and it deliberately stops at resources: §10 keeps "**products own resources … no
app's documents change.**" So today the shell lets a person *walk* between apps, but a **document cannot
flow** between them, and a capability is bound to whichever app's store the bytes happen to sit in.

pdf0 made that gap concrete. The obvious workflow — *author a document in word0, turn it into a PDF, send
it for signature* — currently means: export from word0, **download**, **upload** to pdf0, sign. That is
exactly the silo the suite is meant to abolish. This doc records the plan to close it.

## 1. The goal

> I make a document in word0, turn it into a PDF, and send it for signing — **without ever downloading a
> file and uploading it to another app.**

More generally: the suite should behave as **one product with areas of specialisation**, where a document
is a single shared thing and the specialisations (authoring, spreadsheets, PDF work, signing) are **tools
that apply to it wherever it is** — not destinations you ferry files between.

## 2. The principle

`platform-identity-and-shell.md` §3 established *"products own resources, not identity."* This doc refines
the second half for the content/tooling layer:

> **Apps own *specialisation*, not *content* or *capabilities*.** There is one **content plane** (documents
> and their renditions) and one **capability bus** (named commands over that content). An "app" is a
> deployable **area of specialisation** — a focused UX plus the deep engine for one content type — that
> *contributes* capabilities and *presents* content. It does not imprison either.

This is not a new runtime from scratch: most of the substrate already exists (§3).

## 3. What already exists (the substrate to build on)

- **Capabilities are already a first-class unit.** `zero-command` is a registry **+ MCP surface**
  (`POST /v1/mcp`): every app already exposes its write-capabilities as named commands, with write-scope
  derived from the caller's token. That is the capability bus — it just needs to span apps and address
  shared content.
- **The store is already a seam.** Each app operates on bytes through a `DocumentStore`/`WorkbookStore`
  trait (pdf0 ADR 0001; grid0/word0 equivalents). ADR 0001 already names the next step: *"a candidate to
  move to `0-libs` (`zero-docstore`) so the whole suite shares it."*
- **Shared code has homes.** `0-libs` (plumbing + persistence helpers), `0-core` (pure domain/horizontal
  capabilities, core/adapter split), `0-ui` (tokens + the coming shell).
- **The shell + gateway** (identity doc) are the natural composition surface and the cross-service router.

So the work is **connecting** these, not inventing them.

## 4. Target architecture

Two structural additions: a shared **content plane**, and capabilities that are **shared and content-
addressed** rather than app-bound.

```
                     shell (0-ui) — one surface; shows the capabilities available for a document
                                   regardless of which specialisation "edits" it
                                     │
        ┌──────────────┬─────────────┴───────────────┬───────────────────┐
   word0 surface     grid0 surface              pdf0 surface         (future apps)
   (authoring)       (spreadsheets)             (PDF editor)
        │                 │                          │
        └─────────────────┴─────── capability bus (zero-command / MCP) ──┘
                                     │  content-addressed: "run cap C on document D's rendition R"
                     ┌───────────────▼────────────────┐
                     │  shared content plane            │   zero-docstore (0-libs)
                     │  document identity + renditions  │   · RLS per org · zero-authz per document
                     └──────────────────────────────────┘
```

### 4a. The content plane — `zero-docstore`

Promote the store seam into `0-libs` as **`zero-docstore`**, with:

- **Suite-level document identity.** A document is one logical object with a stable id, owned by an **org**
  (the suite-wide tenant from the identity doc), not by an app.
- **Renditions.** One document holds one or more **renditions** — format-tagged bodies with lineage:
  a word0 document has a `docx` **source** rendition; `doc.render(pdf)` adds a `pdf` rendition derived from
  it; signing adds a `pdf/signed` rendition derived from that. Renditions carry provenance (which capability
  produced them, from which parent) so the chain is auditable — and so "the signed PDF of this contract" is
  addressable, not a stray download.
- **Tenancy unchanged.** Every row stays under RLS keyed on the org/tenant (`core.md` §4); only the *store*
  is shared code, not the data across tenants.
- **Authorization unchanged in kind.** `zero-authz` ReBAC tuples attach to the **document** object, so
  view/edit/sign grants work the same whether the caller is in word0's surface or pdf0's. (pdf0's signing
  role — ADR 0004 — becomes a capability permission on the document/org, not a pdf0-local concept.) The full
  three-layer model and how a grant crosses apps are in **§4d**.
- **Pluggable backends** as ADR 0001 intended (Postgres today; object store / BYO drive later), now once
  for the suite — implemented by **vendoring a standards-based storage engine** (Apache OpenDAL) behind the
  seam rather than hand-writing adapters (§11), so the only new code is the thin content model.

### 4b. Capabilities — shared commands over content

A **capability** is a `zero-command` that takes a content reference (`document D`, optionally `rendition R`)
plus parameters, and produces a result or a new rendition. Capabilities live where their rules live
(core/adapter split): pure ones in `0-core`, persistence-touching plumbing in `0-libs`, engine-specific
ones in a crate the specialising app owns but **exposes on the bus**.

- An **app = a deployable bundle of capabilities + a specialised surface.** pdf0 contributes
  `pdf.render`, `pdf.redact`, `pdf.sign`, `ocr.recognize`, … ; word0 contributes authoring/`doc.render`.
- Capabilities are **content-addressed and invocable across the product.** The caller names the document and
  the capability; the **gateway routes** the call to the service that provides it. The bytes never round-trip
  through the user — both ends read/write the shared content plane.
- **Two physical shapes, by nature of the capability** (not a rule, a guideline):
  - *Portable* capabilities (pure, light) can be **shared crates embedded** in any app that needs them.
  - *Heavy/engine-bound* capabilities (the PdfCraft engine; OCR models) stay in their **specialising service**
    and are **called over the bus** on the shared document — so you get the capability without co-locating the
    engine in every app.

### 4c. Composition — the shell

The shell presents, for a given document, **the capabilities the org is entitled to and the user is
authorized for** — regardless of which specialisation authored it. Invoking one may transparently trigger a
prerequisite (render a PDF rendition before signing). This is what makes "areas of specialisation" feel like
one product.

### 4d. Permissioning across apps — three layers, one document

The question "how do documents fit into authz / RBAC / RLS" has **three distinct layers**. Keeping them
distinct is precisely what makes one shared content plane safe; collapsing them is what would make it
dangerous.

| Layer | Answers | Scope | Where it lives | Change in the shared plane |
|---|---|---|---|---|
| **RLS — tenancy** | Is this document in my org *at all*? | structural, org-wide | Postgres policy on every row, `app.tenant_id = org_id` | unchanged in kind — content-plane rows carry `org_id` and the same policy; org = the suite tenant (identity doc §6) |
| **ReBAC — `zero-authz`** | May *I* view / edit / manage this *specific* document? | per-document, within an org | tuples on the `document`/`folder` object | **moves to one shared tuple store** so a grant is honoured in every surface — today each app has its *own* `relationships` table, which is what siloes sharing |
| **Roles — RBAC** | May I invoke capability *C* (e.g. sign)? | per-capability, within an org | org membership role (id0: owner/admin/member) **+** functional capability grants (e.g. `signer`) | functional roles become **capability grants on the org or document**, not app-local — pdf0 PR #17's `signing-admin`/`signer` is the first |

An action passes only when **every applicable layer says yes**, checked cheap-to-expensive:

1. **Org entitlement** (id0) — the org must hold the capability's product entitlement, or the capability is
   not offered at all (identity doc §3).
2. **RLS** — the document row must be in the caller's org; a wrong-org id simply does not exist to the query.
3. **Document permission** (ReBAC) — the caller must hold what the capability touches: `view` to read a
   rendition, `edit` to add one.
4. **Capability role**, where a capability gates on one — signing additionally needs the `signer` role;
   managing signing identities needs `signing-admin`. **This is the "gate/separate role"**: a *capability
   grant* (org-wide or per-document), deliberately distinct from document `edit`.

**Why this forces authz out of the app.** `pdf.sign` invoked from **word0's** "send for signature" and from
**pdf0's** own UI must authorize *identically*. So the ReBAC tuples and the capability grants cannot live
inside pdf0 — they move to the shared plane (one `zero-authz` store), and the capability checks them wherever
it runs. pdf0's existing schema is the starting point: objects `document`/`folder`, perms
`view`/`edit`/`manage`, inheritance via a `parent` folder; signing adds a `sign` perm gated on `signer`.

**Renditions inherit — they don't multiply authz.** A rendition is part of its document, not a separate
authz object: "may I view the *signed* PDF of D?" is exactly "may I view D?". Sharing, grants and RLS attach
to the **document**; every rendition rides along with its lineage. Producing a sensitive rendition (a signed
one) is the capability-role gate above — not a new shareable object. The sharing model stays one object deep.

### 4e. The single document surface (how they're exposed + UI)

"Exposed to different apps in a single interface" is the shell's **document surface** — one library the user
sees regardless of which app authored each document:

- **One listing, ReBAC-filtered inside the org.** It lists documents the user holds `view` on, within their
  org (RLS). Each row shows its **source specialisation** (word0 / grid0 / pdf0) and its **renditions**
  (`docx`, `pdf`, `pdf/signed`). This is the query pdf0's `/v1/documents` already runs (list filtered by
  `view`), promoted to span the org's content plane.
- **Opening = choosing a specialisation, not a store.** Opening D in pdf0 vs word0 picks the surface best
  suited to a rendition; the object is one and the same. An app surface may *filter* the library to what it
  can meaningfully open (by rendition type) but never to a different *set* of objects.
- **Capabilities presented per document.** The detail view shows D's capability menu — **only those the org
  is entitled to and the user is authorized for**. Honest state (`core.md` §6): a capability the org lacks is
  absent; one the user lacks the role for is shown disabled *with the reason* ("needs the signer role"),
  never silently missing and never a fake success.
- **Sharing is one object, suite-wide.** The share dialog grants viewer/editor/owner (and `signer`) on the
  **document**; because the tuples live in the shared store, it takes effect in every surface at once (pdf0
  already invalidates its authz cache on a grant change — that invalidation becomes suite-wide).
- **Accessibility** (`accessibility.md`): library and capability menu are keyboard-navigable with visible
  focus and native semantics; capability state (enabled/disabled + reason) is text, not colour alone.

## 5. The worked example (end to end, no file ferrying)

1. In the **word0** surface, the user finishes a contract (a `docx` source rendition of document `D`).
2. They pick **Send for signature**. The shell invokes **`doc.render(D, pdf)`** → a `pdf` rendition of `D`
   appears in the content plane (produced by word0's render capability; no download).
3. The shell invokes the **signing** capability on `D`'s pdf rendition — the DocuSign-style
   request-signatures workflow (suite issue: pdf0 #16), or a direct org seal (ADR 0004). This runs in the
   specialising signing service, reads the rendition from the shared store, writes a `pdf/signed` rendition.
4. The signed PDF is a **rendition of the same document `D`** — findable in word0, pdf0, or the shell,
   with its full lineage. Nothing was exported, downloaded, or re-uploaded.

## 6. Implications for work in flight

- **Signing (pdf0 ADR 0004) is being built as a silo** — enrolment + sign bound to pdf0's own store. The
  *mechanism* is right and reusable, but it must become a **shared capability over a PDF content object**:
  custody → `0-libs`/`zero-secrets`; the sign operation a **command over a rendition**, callable from pdf0's
  UI, a word0 "send for signature," and the #16 workflow alike. **Hold the siloed signing PR** (its crypto is
  the core to relocate) until this boundary lands.
- **`doc.render(pdf)`** is itself a shared capability (word0 and pdf0 both already have a format gateway that
  can emit PDF) — the first obvious capability to express on the bus.
- **ADR 0001 → `zero-docstore`** is the concrete first step and unblocks everything else.

## 7. Phasing

> **Implementation plan:** the buildable slices, touch-points and decisions for Phases 1 & 2 are in
> [`content-plane-phasing.md`](content-plane-phasing.md).

- **Phase 0 — shared content plane.** Extract `zero-docstore` (0-libs): document identity + renditions +
  provenance, RLS + zero-authz preserved. Bytes go through a vendored **Apache OpenDAL** backend (§11), so
  only the thin content model is new code. Migrate one app's store onto it behind the existing seam (no UX
  change) as the reference.
- **Phase 1 — content-addressed capabilities.** Let a capability take `(document, rendition)` and the gateway
  route cross-service. Express `doc.render(pdf)` and `pdf.sign` on the bus; relocate ADR 0004 custody to
  `zero-secrets`.
- **Phase 2 — shell composition.** The shell shows a document's available capabilities across specialisations;
  wire the word0→pdf→sign flow (§5) as the first cross-app journey.

Aligns with the identity doc's own phasing (shell + gateway land there; this rides on them).

## 8. What this does not change

- **RLS tenant isolation** and **in-product `zero-authz`** — both preserved; they move onto the shared
  document object, not away from it.
- **Self-hostability / no lock-in** (`core.md` §5) — one content plane, still the operator's own
  Postgres/object store; renditions are open formats, exportable.
- **Specialisation** — word0 is still the best place to author, pdf0 the best place to do PDF work. The deep
  engines stay; only the walls between them come down.

## 9. Relationship to `platform-identity-and-shell.md`

This **supersedes that doc's §10 "resources stay per-app"** stance: resources become **suite-level content
objects** under the shared plane, with tenancy and authorization preserved exactly as that doc requires.
Everything else there (id0, gateway, entitlements, the shell) stands and is the foundation this builds on.

## 10. Decisions to make

1. **Content identity granularity** — one document with many renditions (recommended), vs. linked per-format
   documents. Renditions keep lineage and the "same contract" identity; favour them.
2. **Capability placement default** — embed portable capabilities as shared crates vs. always call the
   specialising service. Recommended: pure in shared crates, engine-bound as a service on the bus.
3. **Routing** — does the gateway resolve "which service provides capability C" from entitlements + a
   capability registry, or does each app advertise its capabilities to the shell? (Lean on the existing
   `zero-command`/MCP registry.)
4. **First reference** — which store to migrate onto `zero-docstore` first (pdf0 is smallest/newest), and
   which cross-app flow to ship first (word0→pdf→sign is the highest-value).
5. **One shared `zero-authz` tuple store, or federated per-app tuples?** Recommended: **one shared store** on
   the content plane, so a grant is honoured in every surface and a cross-app capability check is
   single-sourced. Per-app `relationships` tables are exactly what silo sharing today (§4d).
6. **Rendition authorization** — **inherit from the document** (recommended, one object deep) vs. per-rendition
   grants. Inheritance keeps "the signed PDF of this contract" sharable exactly like the contract; gate the
   *production* of a sensitive rendition with a capability role instead of a new object (§4d).

## 11. Prior art & build-vs-adopt

The model in §4 is a **content services platform (CSP)** — the modern ECM shape SharePoint popularised: a
content repository + a permission model + a surface, with apps as editors over it. That pattern is
well-trodden in FOSS, which de-risks it and — more importantly — means we should **adopt and expose
standards rather than build**, forking/vendoring a standards-based engine wherever a good, permissively
licensed one exists. **Stance: build as little as possible.**

**Prior art.**

- *Product shape (one surface over shared content):* **Nextcloud** + Nextcloud Office (Collabora via
  **WOPI**) / OnlyOffice — the self-host SharePoint analogue. We borrow its *content-surface* shape, **not**
  its reliance on third-party editors: the suite's editors are **word0/grid0/pdf0, built in-house** — that is
  the product. AGPLv3, PHP — a reference and a product an operator may run alongside, not something we vendor
  (the licensing standard bars AGPL in what we distribute).
- *Repository abstraction (one content store many apps share):* **JCR / Apache Jackrabbit (Oak)** and the
  **CMIS** (OASIS) interop standard with **Apache Chemistry** (Apache-2.0, Java) — the right conceptual model
  and the interop surface to speak, even though the implementations are JVM-bound.
- *Full ECM engines:* **Alfresco Community** (LGPLv3) and **Nuxeo** (Apache-2.0) — complete CSPs, far heavier
  than the suite needs and JVM-bound.
- *Shared authorization (one tuple store many apps check):* **Google Zanzibar** → **OpenFGA** / **SpiceDB**
  (Apache-2.0). `zero-authz` already *is* a Zanzibar-style engine, so this layer is solved in-house.

**The adopt-vs-build map.**

| Layer | Decision | Engine / standard | Licence |
|---|---|---|---|
| Authorization (ReBAC) | **Already have it — build nothing** | `zero-authz` (Zanzibar-style) | ours (MPL-2.0) |
| Storage backends (bytes) | **Adopt / vendor** | **Apache OpenDAL** (Rust; S3, WebDAV, fs, azblob, gcs — 50+ backends) behind the `DocumentStore` seam | Apache-2.0 |
| Content model (identity, renditions, versions, metadata, lineage) | **Build — thin**; no permissive non-JVM engine to fork (CMIS servers are Java, or AGPL e.g. NemakiWare) | suite-specific glue over OpenDAL + zero-authz | ours (MPL-2.0) |
| Editing surfaces | **Build — this *is* the product** | word0 / grid0 / pdf0, the specialisation surfaces (§4b); the suite exists to be the editor | ours (MPL-2.0) |
| Interop (optional) | **Expose standards** | **CMIS** / **WOPI** surfaces so documents move in and out and external tools can reach suite content — import/export, **not** a substitute for our editors | open protocols |

**Net:** we build what the suite *is* — the editors (**word0/grid0/pdf0**) and the **thin content model**
(document identity + renditions + lineage, a few tables and a seam) — and we **don't** rebuild commodity
plumbing: **OpenDAL** for storage bytes, **zero-authz** for permissions, and optional **CMIS/WOPI** interop
surfaces so documents move in and out of the suite. This resolves the earlier build-vs-adopt fork in favour of
**adopt the commodity substrate, build the product**.
