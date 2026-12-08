# Clubs and memberships API

Club metadata and permissions are managed by the server. All endpoints require a
valid session and a verified, enabled account. Bearer and cookie sessions use the
same authentication and browser-origin rules as the [authentication API](auth.md).
Club IDs and user IDs are UUIDs. JSON field names and error codes are English.

## Access model

`users.is_superadmin` is a global platform permission. Club permissions belong to
`club_memberships`, whose primary key is `(club_id,user_id)`:

- `is_admin` allows reading that club's member roster and represents its
  administrative role for subsequent club features.
- `can_broadcast` is independent of administrator status. It is stored permission,
  not an authorization to publish a particular match.
- A membership must grant at least one permission. Remove the membership rather
  than setting both flags to false.

Only superadministrators can create/edit clubs or directly assign arbitrary
membership flags through this API. Club administrators cannot appoint other
administrators or directly add users. They can create single-use invitations and
remove broadcasting rights through the [invitation API](invitations.md).

Global administration does not create club membership or broadcasting permission.
The member club list and the platform-wide club list are separate endpoints.
Permissions are read from PostgreSQL on each request; client-supplied roles are not
trusted. Unauthorized club IDs and member rosters return `club_not_found` rather
than disclosing whether an unrelated club exists.

| Operation | Superadmin | Club administrator | Club broadcaster |
|---|---|---|---|
| List own clubs | Own memberships only | Own memberships only | Own memberships only |
| Read a club | Any club | Own clubs | Own clubs |
| Read a club roster | Any club | Own clubs | Unavailable |
| List all clubs; find accounts | Allowed | Unavailable | Unavailable |
| Create/edit/deactivate/reactivate a club | Allowed | Unavailable | Unavailable |
| Assign/change/remove arbitrary memberships | Allowed | Unavailable | Unavailable |
| Invite broadcasters; remove broadcasting permission | Allowed | Own active clubs | Unavailable |

## Club state

A club contains `id`, `name`, `is_active`, `deactivated_at`, `created_at`,
`updated_at`, and `membership`. `membership` contains the requesting account's
stored permission flags, or `null` when a superadmin has no membership.

Deactivation records a timestamp. Reactivation clears it. Neither operation
deletes or rewrites users, memberships, permissions, or club records. Inactive
clubs remain readable/listed for their members and the superadmin; the disabled
state can therefore be displayed by clients. Superadmins can still manage them.
There is no permanent club deletion endpoint.

Stored membership flags remain unchanged while inactive. Team/match mutations in
the [preparation API](preparation.md) require an active club and actual club admin
membership, including for a superadmin. Future publishing must check active state
and current permissions; `can_broadcast=true` alone is insufficient. No transmission endpoints
exist in this API, and deactivation does not contact YouTube or stop native video.

## List clubs

- `GET /v1/clubs`: only clubs with a membership for the requesting account.
- `GET /v1/admin/clubs`: all clubs; superadmin only.

Optional query parameters: `limit` (1–100, default 50) and `after` (the previous
`next_cursor`). Results are ordered by club UUID and include active/inactive clubs.
These pages are not a snapshot across concurrent changes.

```json
{"clubs":[{"id":"club-uuid","name":"Example Club","is_active":true,"deactivated_at":null,"created_at":"2026-12-05T12:00:00Z","updated_at":"2026-12-05T12:00:00Z","membership":{"is_admin":true,"can_broadcast":false}}],"next_cursor":""}
```

An empty `next_cursor` means no further page. Empty lists are `[]`, not `null`.
`GET /v1/clubs/{clubID}` returns the same club shape inside `{"club":{...}}`.

## Create or update a club

`POST /v1/admin/clubs`:

```json
{"name":"Example Club","admin_user_id":"existing-user-uuid"}
```

Creates the club and its first administrator atomically. The account must already
be verified and enabled. The initial membership grants `is_admin=true` and
`can_broadcast=false`. Returns HTTP 201 with `{"club":{...}}`.

Names are trimmed, contain 1–100 Unicode characters, and cannot contain control
characters. Names do not have to be globally unique; club IDs identify records.
Badges, subscription state, and YouTube configuration are not fields in this schema.

`PATCH /v1/admin/clubs/{clubID}` accepts one or both of:

```json
{"name":"Updated Club","is_active":false}
```

Returns HTTP 200 with `{"club":{...}}`. Use `{"is_active":true}` to reactivate.
At least one non-null field is required. Unknown JSON fields are rejected.

## Identify existing accounts

`GET /v1/admin/users?email=parent%40example.com` performs an exact normalized email
lookup. It is restricted to superadmins and returns only verified, enabled
accounts, with at most 100 results:

```json
{"users":[{"id":"user-uuid","display_name":"Alex","email":"parent@example.com","auth_method":"password"}]}
```

Password and Google accounts with the same email are independent records. Select
an exact `id` and authentication method; assigning permissions to one account does
not affect the other. No password hashes, sessions, or Google subject identifiers
are returned. This endpoint does not provide a directory/search of every user.

## Read or change memberships

`GET /v1/clubs/{clubID}/members` is available to a club administrator or superadmin.
It uses the same `limit`/`after` pagination, ordered by user UUID. Returns
`{"members":[...],"next_cursor":"..."}`. Each member contains `user_id`,
`display_name`, `email`, `auth_method`, `is_admin`, `can_broadcast`, `created_at`,
and `updated_at`.

`PUT /v1/admin/clubs/{clubID}/members/{userID}` creates a membership or replaces
both stored permission flags. Both fields must be explicitly provided:

```json
{"is_admin":true,"can_broadcast":true}
```

The target account must be verified and enabled. Returns HTTP 200 with
`{"member":{...}}`. This operation does not create a user or invitation.

`DELETE /v1/admin/clubs/{clubID}/members/{userID}` removes the membership and returns
204. It does not delete the account or affect other clubs. A missing membership
returns `member_not_found`.

The last administrator cannot be removed or demoted when no other verified,
enabled administrator remains. Assign a replacement first. Club-row locks serialize
membership changes, so concurrent removals of the final two administrators cannot
both succeed. Deactivation/reactivation and membership changes use the same club
lock. Database changes outside these operations must preserve the same invariant.

## Flutter client

The client provides a member club list, shared capability-based club view, and a
separate superadmin interface for these operations. Self-assignment uses the same
membership endpoint and does not bypass eligibility or last-administrator checks.
The shared club view uses only `membership` flags, including for a superadmin.
Global administrative inspection is kept in the platform flow. Invitations have
a [separate contract](invitations.md). Match publishing and badge management remain
outside this contract.

## Errors and operation limits

The common JSON error shape is `{"error":{"code":"..."}}`. Endpoints use a
10-second request deadline; JSON bodies share the authentication API's 8 KiB limit,
content-type validation, and unknown-field rejection.

| Status | Codes |
|---|---|
| 400 | `invalid_club_id`, `invalid_user_id`, `invalid_club_name`, `invalid_club_update`, `invalid_permissions`, `invalid_email`, `invalid_page`, `invalid_cursor`, `invalid_json` |
| 401 | `unauthorized` |
| 403 | `email_not_verified`, `forbidden`, `cross_origin_denied` |
| 404 | `club_not_found`, `user_not_found`, `member_not_found` |
| 409 | `user_not_eligible`, `last_club_admin` |
| 413 / 415 | `request_too_large` / `json_required` |
| 500 | `internal_error` |

Unregistered routes/methods may use standard non-JSON HTTP errors. Successful club
and membership mutations emit structured server logs with actor/club/target IDs;
there is no durable audit-history API. These endpoints do not change global
superadmin status. [Local administrative tooling](administration.md) handles the
initial explicit promotion.
