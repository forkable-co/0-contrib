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
  role — ADR 0004 — becomes a capability permission on the document/org, not a pdf0-local concept.)
- **Pluggable backends** as ADR 0001 intended (Postgres today; object store / BYO drive later), now once
  for the suite.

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

- **Phase 0 — shared content plane.** Extract `zero-docstore` (0-libs): document identity + renditions +
  provenance, RLS + zero-authz preserved. Migrate one app's store onto it behind the existing seam (no UX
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
