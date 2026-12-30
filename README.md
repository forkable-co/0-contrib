<p align="center">
  <img src=".github/banner.svg" alt="0-contrib — standards" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/standards-64748b?style=flat-square&labelColor=64748b" alt="standards">&nbsp;
  <img src="https://img.shields.io/badge/license-MPL--2.0-2563eb?style=flat-square" alt="MPL-2.0">&nbsp;
  <img src="https://img.shields.io/badge/deploy-self--hosted-16a34a?style=flat-square" alt="self-hosted">&nbsp;
  <img src="https://img.shields.io/badge/stack-Docs-475569?style=flat-square" alt="Docs">&nbsp;
  <a href="https://github.com/forkable-co/suite"><img src="https://img.shields.io/badge/%E2%AC%A2%20forkable%20suite-64748b?style=flat-square&labelColor=0b1020" alt="part of the forkable suite"></a>
</p>

The shared **standards** for the [forkable-co](https://github.com/forkable-co) **0 suite** — the apps built
on the shared substrate.

One set of rules, versioned in one place. Each app repo carries a **generated** `AGENTS.md` / `CLAUDE.md`
built from the files in [`standards/`](standards); the copy in an app repo is not edited by hand. Rules change
only through a PR **here**, so the apps can't drift apart one commit at a time.

> Inspired by the structure of the open-source [ArtCraft / Craft](https://github.com/storytold) org
> (`craft-contrib`, `craft-libs`, `craft-common-actions`). This is the forkable analog.

## Layout

| Path | What it is |
|------|------------|
| [`standards/core.md`](standards/core.md) | Authority, scope, the non-negotiables |
| [`standards/rust.md`](standards/rust.md) | Rust house rules (no panic, lints as gates, layering) |
| [`standards/security.md`](standards/security.md) | Tenancy + Postgres RLS, authz, secrets, prompt-injection posture |
| [`standards/auth.md`](standards/auth.md) | Login flow: constant-time verify, no enumeration, per-account lockout |
| [`standards/testing.md`](standards/testing.md) | Co-located tests, the RLS integration harness |
| [`standards/pull-requests.md`](standards/pull-requests.md) | One-issue PRs, conventional commits, rev bumps |
| [`standards/agents.md`](standards/agents.md) | Rules for AI agents working in a 0 repo |
| [`standards/time-and-i18n.md`](standards/time-and-i18n.md) | Dates with `chrono`; English-keyed translation |
| [`AGENTS.template.md`](AGENTS.template.md) | The header stitched over the standards into each repo's `AGENTS.md` |
| [`scripts/render-agents.sh`](scripts/render-agents.sh) | Concatenates the template + standards into an app's `AGENTS.md` |

## How an app gets its rules

```sh
# from an app repo, with 0-contrib checked out alongside:
../0-contrib/scripts/render-agents.sh > AGENTS.md
ln -sf AGENTS.md CLAUDE.md   # same content; both names are read
```

The generated file is pinned to a `0-contrib` commit (recorded in a header marker), the same way `0-libs`
crates are pinned to one `rev`. A standards change → re-render → its own PR in each app.

## The shape of the platform

```
forkable-co/
├─ 0-contrib          ← you are here (standards)
├─ 0-libs             ← shared crates, pinned to ONE rev (zero-tenant, zero-auth, …)
├─ 0-common-actions   ← shared CI
└─ apps (private)                     ← consume 0-libs, never each other
```

MPL-2.0. See the platform overview for the full rationale and roadmap.

## Part of the forkable suite

`0-contrib` is one piece of the **[forkable suite](https://github.com/forkable-co/suite)** — a self-hostable alternative to Microsoft&nbsp;365 / Google&nbsp;Workspace, built for NGOs and the social sector. One sign-in (Keycloak), one content plane (file0), your server.

[suite](https://github.com/forkable-co/suite) · [gateway](https://github.com/forkable-co/gateway) · [id0](https://github.com/forkable-co/id0) · [file0](https://github.com/forkable-co/file0) · [word0](https://github.com/forkable-co/word0) · [grid0](https://github.com/forkable-co/grid0) · [pdf0](https://github.com/forkable-co/pdf0) · [plan0](https://github.com/forkable-co/plan0) · [type0](https://github.com/forkable-co/type0)
