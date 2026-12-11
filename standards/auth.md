# Authentication standard

How a user proves who they are: the login / signup / credential flow. Tenancy, authz and secret handling
live in [`security.md`](security.md); this is the handler-level standard that sits in front of them.

An app MAY instead delegate authentication to an external IdP (OIDC / Keycloak). If it does, rules 1–8 are
the IdP's responsibility and the app only validates signed tokens — but the app MUST then own no password
login path of its own. These rules bind every app that verifies a password itself.

## Password verification

1. Verify a login credential with `zero_auth::verify_credential(password, stored_hash: Option<&str>)` —
   **never** a bare `verify_password` reached only after the user is found. Pass `None` when the account, or
   its password, does not exist. The `None` path still spends argon2 time, so response latency does not reveal
   whether an account exists. A lookup that returns before the hash compare is a user-enumeration timing
   oracle, even when the status and body are identical.
2. Passwords are hashed with argon2 via `zero_auth::hash_password`; persist the PHC string. (API-token
   hashing is in `security.md`.)

## No account enumeration

3. Login returns the **identical** response — same status (`401`), same body — for "no such user", "no
   password set" and "wrong password". No distinct message, status, redirect or timing may separate them.
4. Signup, password-reset and invite responses MUST NOT confirm whether an email already exists. No
   `409 "email already registered"` — use a generic message. Where the flow allows, prefer a deferred
   verification email over immediate create-and-sign-in, so a duplicate is indistinguishable from a new
   address.
5. The rule is about *observable difference*, not just wording: status codes, body bytes, redirects and
   timing all count. A lockout (rule 7) is the one intended exception — it is allowed to be observable.

## Per-account lockout

6. Every password-login deployment MUST enforce **per-account** lockout. Per-IP rate limiting alone does not
   stop an attacker rotating source IPs against one account, so it is not sufficient on its own. Because the
   control is required on *every* deployment, it cannot be conditional on which backend an app happens to run:
   an app with its own password login runs on Postgres and uses the shared `zero_auth::lockout` store.
7. Use `zero_auth::lockout`: `check` before verifying (reject while locked), `record_failure` on every failed
   attempt, `clear` on success. Key it on the identifier **as presented** (lower-cased email), so an unknown
   address is throttled exactly like a real one and the throttle leaks nothing. Policy is
   `zero_auth::lockout::Policy::default()` (5 failures / 15 min) unless a repo documents otherwise; the
   `login_attempts` table is created from `zero_auth::lockout::MIGRATION_SQL` and is deliberately cross-tenant
   and **not** under RLS (it is consulted before any tenant context exists).
8. A locked login returns `429` with a `Retry-After` header — `zero_http::AppError::TooManyRequests(Some(secs))`.

## Sessions

9. Store the logged-in identity with the `zero-auth` session/bearer helpers (`set_session` / `require_user`);
   do not hand-roll session cookies. Session lifetime and API-token handling follow `security.md`.
