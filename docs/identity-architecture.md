# Identity architecture — Keycloak as the engine, id0 as the identity-api

**Status:** proposed · **Date:** 2026-12-24 · **Scope:** suite-wide identity, orgs, federation
· **Supersedes:** the identity decision in [`platform-identity-and-shell.md`](platform-identity-and-shell.md) §4.1 (id0 built on `zero-auth`; Keycloak an "escape hatch")

## 1. Why this revises the earlier decision

`platform-identity-and-shell.md` put identity in **id0 built on `zero-auth`** — a small,
hand-rolled, password-only IdP. Shipping that exposed the cost: id0 can create an org and
its first admin and nothing else. A real identity system also needs invites, multi-user
management, password reset, MFA, account self-service, deactivation, an admin console, and
**federation to customers' existing IdPs (SAML/OIDC) + SCIM**. Hand-rolling that is a large,
security-sensitive surface we should not own.

**We already run the thing that does all of it: Keycloak** (the Kotahi/Karo stack —
realm-as-code via OpenTofu, a Helm deployment, a branded login theme, and custom
*identity-first* + *organization-member-link* authenticators). This ADR adopts that engine
for the suite and reduces id0 to the thin **identity-api** wrapper Kotahi already proves.

## 2. Decision

- **Keycloak is the IdP engine.** Users, credentials, authentication, the account console
  (self-service password reset / MFA / profile), the admin console, **Organizations**, and
  **IdP brokering / SCIM** (real federation) all live in Keycloak.
- **id0 becomes the suite's identity-api** (the Kotahi `identity-api` pattern): a thin service
  over Keycloak's **admin REST API** for suite-shaped user/org/role management, plus the one
  concept Keycloak doesn't model — **per-org product entitlements**. It stores no credentials
  and performs no authentication. Its current `zero-auth` password login, Postgres session
  store, and RS256 token signing are **retired and replaced by Keycloak**.
- **Apps are OIDC clients of Keycloak.** They already validate a JWT against a JWKS (the id0
  client path): repoint issuer/JWKS at the Keycloak realm and read `org` + `entitlements`
  from Keycloak claims (an Organization attribute surfaced by a protocol mapper). Keycloak's
  SSO session provides "sign in once, move between apps" natively.
- **The gateway** runs a standard OIDC authorization-code flow against Keycloak (replacing
  the password relay) and keeps serving the `@0/ui` shell.
- **Realm-as-code (OpenTofu) + Helm**, reusing the Kotahi realm config, authenticators, and
  theme.

## 3. One topology for the three org models

The org models we must serve are the **same Keycloak topology** — one realm + **Organizations**
for tenants — differing only in *who deploys it* and *who holds the cross-org admin role*:

| Model | Keycloak | Admin scope | Federation |
|---|---|---|---|
| **Single org, self-deploy (low tech)** | their realm, **one** Organization | the org's own admin, via the id0 UI | optional — broker *their* IdP into that Organization (an MSP can set it up) |
| **MSP, many tenants, central mgmt** | one realm, **many** Organizations | an **MSP admin** role spanning Organizations | per-Organization brokering (each tenant → its own IdP) |
| **Forkable hosted** | our realm, customers = Organizations | **Forkable super-admin** | per-customer brokering, same mechanism |

Only two things vary — **deployment ownership** and **admin scope** — and both are just role
assignments. "Single org connects their own IdP" and "each MSP tenant has its own IdP" are the
*same* Organizations-brokering feature, one org vs many. This is why **Organizations** beats
realm-per-org: models 2 and 3 need one admin over many tenants, which realm-per-org fragments.

**Escape hatch — physical isolation:** a hosted customer that demands its own realm/DB (not
just an Organization) gets **realm-per-customer**; the id0 identity-api abstracts "which
realm/org", so both coexist. Default is Organizations; isolation is opt-in.

## 4. What this changes vs. the current id0

- **Retired:** id0's `zero-auth` password login, `login_attempts` lockout, Postgres session
  store, and RS256 JWT/JWKS signing — Keycloak owns all of it.
- **Kept / reshaped:** the **entitlement model** (now a Keycloak Organization attribute that a
  mapper puts in the token) and id0 as a service — but its endpoints become a wrapper over the
  Keycloak admin API (provision users/orgs, manage roles + entitlements, invites).
- **Apps:** the id0-client seam survives almost unchanged — it already validates a JWT against
  a JWKS; it just points at Keycloak's realm and reads Keycloak's claim names. The `/enter`
  shim gives way to a real OIDC flow (gateway or per-app).
- **Umbrella chart:** gains **Keycloak** as a dependency (Helm) + realm provisioning; id0's
  Postgres shrinks to the entitlement store (or folds into the realm as attributes).

## 5. The suite admin UI

Non-technical customers (model 1) must **not** be handed Keycloak's raw admin console. The
id0 identity-api fronts a small, suite-branded admin surface (invite users, assign roles, set
entitlements), role-scoped so the same UI serves org-admins, MSP admins, and the Forkable
super-admin with wider views. (Kotahi's `identity-management` module is the template.)

## 6. Federation, concretely

Reuse the Kotahi **identity-first** flow: the login page takes an email, and Keycloak routes
the user to their Organization's configured IdP (SAML/OIDC) — or to password if none — and the
**organization-member-link** authenticator attaches the brokered user to the right
Organization. SCIM (directory sync) is a Keycloak extension, enabled per Organization when a
customer needs provisioning from their directory.

## 7. Consequences

- **Less code we own**, far more identity capability (MFA, reset, invites, social, SAML/OIDC
  federation, SCIM) — all maintained upstream and already operated in-house.
- A heavier runtime dependency (Keycloak + its DB) in every deployment; mitigated by the Helm
  chart and the fact that ops already run it.
- Some of the just-built id0 (its auth/token code) is discarded — accepted, because the
  entitlement model and the app-side validation seam (the parts worth keeping) carry over.

## 8. Next steps

1. Stand up Keycloak in the suite (Helm + OpenTofu realm, reusing Kotahi's values /
   authenticators / theme) with Organizations + a per-org `entitlements` attribute + mapper.
2. Reshape id0 → identity-api over the Keycloak admin API (+ the entitlement store) and the
   admin UI; retire its password/JWT code.
3. Repoint grid0 / word0 / gateway to Keycloak OIDC.
4. Add Keycloak to the suite umbrella chart; provision the realm + per-app clients.
5. Prove the three models end-to-end (single org self-serve; MSP multi-org; brokered external
   IdP).
