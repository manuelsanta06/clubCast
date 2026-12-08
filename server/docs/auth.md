# Authentication API

This contract is shared by native applications, browser clients, and other API
consumers. Paths are versioned under `/v1`. JSON field names and error codes are
English. Clients translate error codes into their own UI language. Verification
email text is currently Spanish and lives in `internal/mailer/templates/es/`.

## Account model

A user has an ID, display name, email, authentication method, verification state,
superadministrator flag, optional disabled timestamp, and creation/update/login
timestamps. Password hashes and Google identifiers are never returned by the API.
Club memberships and permissions are separate records; see the [clubs API](clubs.md).

The implemented registration and login endpoints use passwords. Google
accounts are independent, even with an identical email. No automatic linking or
privilege inheritance occurs between the two methods. Normal registration cannot
set `is_superadmin`, verification timestamps, or another authentication method.

Email is trimmed and lowercased; provider-specific dot or plus-address rewriting
is not performed. Display names are trimmed and contain 1–100 Unicode characters
without control characters. Passwords contain 15–128 Unicode characters and are
not trimmed or silently truncated. There are no uppercase/digit/symbol rules.
Passwords use Argon2id with 19 MiB of memory, two iterations, one lane, a random
16-byte salt, and a 32-byte key. Expensive hash operations are concurrency-bounded.

## Register and verify

All endpoints accepting a JSON body require `Content-Type: application/json` and
reject unknown fields, extra JSON values, and bodies larger than 8 KiB.

### `POST /v1/auth/register`

```json
{"email":"parent@example.com","password":"a long password chosen by the user","display_name":"Alex"}
```

Returns HTTP 202:

```json
{"verification":{"id":"opaque-verification-id","expires_in":600,"resend_after":60}}
```

The identifier is a random 32-byte value encoded with base64url without padding.
Keep it in the client's pending registration state; it must accompany the code.
Existing verified accounts receive the same response shape without changing their
profile or credentials or sending a new code. A short-lived inert challenge keeps
cooldown and attempt responses consistent with an unverified registration.
Clients can direct existing account holders to login. Repeating an unverified registration creates a fresh challenge tied to
that registration's password and display name. It cannot overwrite verified credentials.

HTTP 202 means the request was accepted, not that a message reached the inbox.
SMTP delivery failures are logged without recipient addresses, codes, or credentials;
the pending registration remains available for resend. This version has no background
email retry queue. Use the resend flow if delivery fails or the message does not arrive.

### `POST /v1/auth/verification/confirm`

```json
{"verification_id":"opaque-verification-id","code":"012345","client_name":"Android phone","session_mode":"bearer"}
```

Codes are strings, so leading zeroes are preserved. Codes have six random decimal
digits, expire ten minutes after the challenge was created, and allow five attempts.
Incorrect codes and unknown or consumed challenges return `verification_invalid`.
Expired challenges return `verification_expired`; exhausted challenges return
`verification_attempts_exhausted`. The latter two tell the client to restart the
registration rather than continue resending an unusable challenge.
A successful confirmation marks the password account as verified, consumes every
pending challenge for that account, revokes its previous sessions, and creates a
new session. Concurrent submissions of the same code can succeed only once.

The selected password and display name come from the exact registration challenge
being confirmed. This prevents another pending signup for the same email from
substituting credentials while the actual owner verifies their registration.

### `POST /v1/auth/verification/resend`

```json
{"verification_id":"opaque-verification-id"}
```

Returns HTTP 202 with `{"status":"accepted"}`. Wait at least sixty seconds between
resends. The new code replaces the previous code, but does not reset attempts or
extend the original deadline. Unknown identifiers receive the generic accepted
response. Expired or exhausted identifiers return the corresponding verification
error; register again to restart that flow.

### `POST /v1/auth/verification/request`

Requires an authenticated, unverified password account. No body is needed. Creates
and sends a new challenge using its current credentials, returning the same verification
object as registration. This supports users who log in before verifying their email
or need to recover the verification flow after restarting the app.

## Sessions

### `POST /v1/auth/login`

```json
{"email":"parent@example.com","password":"a long password chosen by the user","client_name":"Android phone","session_mode":"bearer"}
```

Login and successful verification return HTTP 200 with:

```json
{"user":{"id":"user-uuid","auth_method":"password","email":"parent@example.com","display_name":"Alex","email_verified":true,"email_verified_at":"2026-12-04T12:00:00Z","is_superadmin":false,"created_at":"2026-12-04T11:50:00Z","updated_at":"2026-12-04T12:00:00Z","last_login_at":"2026-12-04T12:00:00Z"},"token":"opaque-session-token","expires_at":"2027-01-03T12:00:00Z"}
```

Unverified accounts may log in and inspect their own profile, request verification,
or log out. Club endpoints require `email_verified=true` in addition to their membership or
platform-role checks. Invalid passwords,
unknown password accounts, and disabled accounts use the same `invalid_credentials`
response. An email belonging only to a Google account does not authenticate here.

Session tokens are 32 random bytes encoded with base64url without padding. The
server stores only their SHA-256 hashes. Sessions expire after thirty days, have no
automatic renewal yet, and can be individually revoked. Disabled accounts cannot
use existing sessions. Verification invalidates pre-verification sessions.

### Native and service clients

`session_mode` defaults to `bearer`. Send `Authorization: Bearer <token>` on later
requests. Tokens must not appear in URLs, logs, or regular preferences storage.
The Flutter client stores tokens in platform secure storage and uses HTTPS for
release API connections. Plain HTTP is limited to local development builds.

### Browser clients

Set `session_mode` to `cookie`. The response sets a host-only
`__Host-clubcast_session` cookie with `HttpOnly`, `SameSite=Lax`, `Path=/`, and
`Secure` by default, and omits the JSON token. The `__Host-` prefix prevents sibling
domains from overriding this cookie. Local HTTP development requires
`COOKIE_SECURE=false` and uses the unprefixed name `clubcast_session`. Use browser cookies
rather than persisting bearer credentials in localStorage. Authorization headers,
when present, take precedence over cookies; clients should use one mode at a time.

Unsafe cross-origin browser requests are rejected by Go's `CrossOriginProtection`.
Only origins explicitly listed in `WEB_ORIGINS` are trusted and receive credentialed
CORS headers. Cookies target same-site deployments; CORS alone does not make Lax
cookies work across unrelated sites. A future cross-site frontend needs a deliberate
cookie/BFF design. Never add wildcard origins or blanket CSRF bypasses.

### `GET /v1/me`

Requires a valid session. Returns `{"user":{...},"expires_at":"..."}`. Reads current
account state from PostgreSQL instead of trusting client-provided user fields.

### `POST /v1/auth/logout`

Revokes the supplied session and clears the browser cookie. Returns HTTP 204. It
is idempotent for missing or already-invalid tokens. Other devices remain signed in.

## Errors and throttling

Errors have the shape `{"error":{"code":"invalid_credentials"}}`. Internal errors
never expose SQL, stack traces, credentials, or request bodies. All auth responses
are non-cacheable. Clients should switch on `error.code`, not parse text messages.
Unknown routes and unsupported methods may use standard HTTP responses; clients
should handle non-JSON errors defensively as well.

| Status | Codes |
|---|---|
| 400 | `invalid_json`, `invalid_email`, `invalid_display_name`, `invalid_password`, `invalid_client_name`, `invalid_session_mode`, `verification_invalid`, `verification_expired`, `verification_attempts_exhausted` |
| 401 | `invalid_credentials`, `unauthorized` |
| 403 | `cross_origin_denied` |
| 409 | `email_already_verified` |
| 413 | `request_too_large` |
| 415 | `json_required` |
| 429 | `rate_limited` with a `Retry-After` header in seconds |
| 500 | `internal_error` |

Rate limits are stored in PostgreSQL and shared across server processes. Per IP,
registration allows ten requests per fifteen minutes; login, confirmation, resend,
and verification requests each allow thirty per fifteen minutes. Registration is
also limited to five requests per email per hour, login to ten per email per fifteen
minutes, and verification requests/resends to five per email per hour for each flow.
The five-guess verification limit remains in force across resends and restarts.

Limits use the direct peer IP by default. `X-Forwarded-For` is honored only when
requests arrive through a configured `TRUSTED_PROXIES` CIDR, walking the proxy chain
from the trusted end. Configure actual proxy ranges when deploying behind a proxy;
otherwise every caller may appear to use the proxy's address. Rate-limit keys are
HMAC hashes, not plaintext email addresses or IPs. Expired sessions, challenges,
and rate-limit records are cleaned up hourly.

`AUTH_CODE_SECRET` must remain stable across instances and restarts. Short codes
are stored as HMACs bound to their opaque challenge IDs, not plaintext or bare
low-entropy hashes. Rotating that secret invalidates pending codes and changes
rate-limit keys; session hashes are independent of that secret.

## Deployment and client integration

Use the [deployment guide](deployment.md) for a persistent host and public HTTPS
endpoint. Use [local development](local-development.md) for PostgreSQL/Mailpit and
captured verification messages. Mailpit does not deliver mail to public users.

The [Flutter client](../../app/README.md) implements password registration,
verification, login, session restoration, and logout. Unverified accounts remain
in verification; verified accounts access the club and platform-management flows.
Browser cookie support is provided by the API; no web frontend is included.

The backend [clubs API](clubs.md) exposes club records and membership permissions.
The Flutter client consumes those endpoints. Google sign-in, password recovery,
and profile editing are not implemented. Club invitations use the separate
[invitation API](invitations.md). Deploying the API
does not add these endpoints.
Team catalogs, badges and match drafts have a separate
[preparation API](preparation.md), not yet integrated in the Flutter account flow.
