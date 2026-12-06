# Club invitations and HTTPS links

Invitations grant broadcasting permission to one verified, enabled account. Each
link expires ten hours after creation and can be accepted by one account. It is
not bound to an email address; possession of the link allows acceptance. Password
and Google accounts remain separate identities.

Apply migration `00003_invitations.sql` before starting this API revision. Existing
clubs and memberships remain unchanged. The database stores a SHA-256 hash of a
32-byte cryptographically random URL token, never the original token. Invitation
records track the creator, expiration, revocation and accepting account.

## Configuration and hosting

Set these values in the server process environment, using a protected, ignored
environment file. Example hostnames are placeholders:

```dotenv
INVITATION_BASE_URL=https://join.example.net
ANDROID_APP_ID=com.example.app
ANDROID_SHA256_FINGERPRINTS=
APPLE_APP_ID=
APP_DOWNLOAD_URL=
```

`INVITATION_BASE_URL` must be an HTTPS origin without a path, query, credentials
or fragment. It is separate from the API address: a local Flutter API may still
use `adb reverse` while invitation URLs use a future public domain. Empty disables
creation with `503 invitations_unconfigured`; existing-token acceptance still
works through the API. The hostname must match the Flutter build's
`INVITATION_BASE_URL`. Changing it requires rebuilding the client and configuring
the new public host. Existing shared links retain their original hostname.

Route `/invite/*` and `/.well-known/*` from that public origin to this Go server
through an HTTPS reverse proxy. These paths are at the origin root, even if the
API uses a prefix. TLS certificates must be publicly trusted; do not redirect the
association-file endpoints to another host or require authentication on them.
The same host can expose the API and these paths; a separate frontend is not
required. See [deployment](deployment.md#6-expose-https).

- `ANDROID_APP_ID` defaults to the current development application ID. Set the
  actual published Android ID before distribution.
- `ANDROID_SHA256_FINGERPRINTS` is a comma-separated list of SHA-256 signing
  certificate fingerprints in colon-separated hexadecimal. For Google Play use
  the **app signing** certificate, not the upload certificate. Direct APK installs
  require the certificate that actually signed the APK. The endpoint
  `GET /.well-known/assetlinks.json` publishes these associations. Empty fingerprints
  return an empty association list. Do not authorize debug certificates on a
  production domain; a local server may publish a developer's debug fingerprint.
- `APPLE_APP_ID` is the Apple team ID followed by the iOS bundle identifier, such
  as `TEAMID1234.com.example.app`. When set, the server publishes `/invite/*`
  association rules at `GET /.well-known/apple-app-site-association`. Empty leaves
  the association list empty. Signed-device iOS verification is still required.
- `APP_DOWNLOAD_URL` optionally points to an HTTPS installation/store page.
  Otherwise the landing page asks the visitor to obtain installation instructions
  from the inviter. Installing the app does not automatically recover a link;
  open the original link again or paste it inside the app.

The public landing page is generic, has no analytics/external resources, and does
not query or accept an invitation. It uses no-store, no-referrer and noindex
headers. Do not record full `/invite/*` paths in proxy/access/analytics logs; they
contain credentials. API requests send the secret in JSON bodies, not their URL.
Application logs contain invitation IDs and account IDs, never raw links/tokens.
Protect and rotate infrastructure logs accordingly.

## API

All `/v1/` operations below require an authenticated, verified, enabled account.
Club administrators and superadmins can manage invitations. These are club
management operations and do not grant a superadmin implicit broadcasting rights.
Creation and broadcasting-permission removal require an active club. Listing and
revocation remain available for inactive clubs. Membership management still
reserves administrator assignments/removals to the superadmin.

| Method and path | Result |
|---|---|
| `POST /v1/clubs/{clubID}/invitations` with `{}` | `201 {"invitation":{...},"url":"https://join.example.net/invite/TOKEN"}`. Only this response contains the URL. |
| `GET /v1/clubs/{clubID}/invitations` | `200 {"invitations":[...],"next_cursor":""}`. Uses the usual `limit`/`after` UUID pagination, including historical records. |
| `DELETE /v1/clubs/{clubID}/invitations/{id}` | `204`. Repeated revocation is harmless; an accepted invitation cannot be revoked. |
| `POST /v1/invitations/preview` with `{"token":"TOKEN"}` | `200 {"invitation":{"club_id":"...","club_name":"...","expires_at":"..."}}`. No membership or consumption. |
| `POST /v1/invitations/accept` with `{"token":"TOKEN"}` | `200 {"club":{...}}` using the normal requesting-account club shape. |
| `DELETE /v1/clubs/{clubID}/broadcasters/{userID}` | `204`. Removes only broadcasting permission. Retains admin membership; removes the membership if broadcasting was its only permission. |

An invitation list item contains `id`, `club_id`, `created_by`, `created_at`,
`expires_at`, `status` and nullable `accepted_by`. Status is `pending`, `accepted`,
`revoked` or `expired`. The raw URL cannot be retrieved later: copy/share it when
created, or revoke and create another one. At most 100 pending, unexpired
invitations may exist per club. Creation and preview/accept have separate limits
of 30 requests per 15 minutes per acting account; standard `rate_limited` errors
include `Retry-After`.

Acceptance serializes on the club and invitation, validates current club/account
state, consumes the token and upserts `can_broadcast=true` in one transaction. It
preserves `is_admin`. Two different accounts cannot accept the same token. A retry
by the accepting account returns its current membership while it still has
broadcasting permission. The same account can preview its accepted invitation to
recover after a lost response or process restart, then explicitly confirm again.
Other accounts cannot preview/reuse it. Neither preview nor retry restores a
permission subsequently removed by an administrator. Revocation and deactivation
serialize with acceptance.

Additional errors use the common `{"error":{"code":"..."}}` shape:

| HTTP | Code |
|---|---|
| 404 | `invitation_not_found`, or normal inaccessible-club/member errors |
| 409 | `invitation_used`, `invitation_limit`, `club_inactive` |
| 410 | `invitation_expired`, `invitation_revoked` |
| 503 | `invitations_unconfigured` |

## Flutter behavior and local checks

Club administrators open **Integrantes → Invitaciones**, create a link and use
the native share sheet or copy action. Pending links can be revoked. Their roster
can remove broadcasting rights without altering administrator rights.

Android App Links/iOS Universal Links deliver HTTPS URLs to `app_links`. Flutter
accepts only its configured origin and exact `/invite/TOKEN` shape. Pending links
use device-only secure storage, scoped to the API URL, through authentication and
process recreation. Manually pasted links enter this same pending-link flow before
the first API preview, including when that request rejects an expired session.
The confirmation page identifies the target club and accepting
account. Opening a link or preview never sends the accept request. Back/cancel
discards the pending link; session rejection returns to login and preserves it.
**Mis clubes → Pegar invitación** is available without public DNS or link verification.

Build-time/native setup and local commands are in the
[app guide](../../app/README.md#invitation-links). Use two verified development
accounts, create an invitation as club admin, paste it with the other account and
confirm its new membership. A second account must fail to reuse it. No public
DNS, SMTP delivery or real broadcast is needed for this test.

Rolling back migration 00003 deletes invitations and their acceptance records;
it does not undo memberships already granted. Back up data before schema rollback.
