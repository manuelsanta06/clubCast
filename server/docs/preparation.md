# Teams and match preparation

Migration `00004_teams_matches.sql` adds reusable team catalogs, normalized badge
images, and internal match drafts. Apply it before starting this API revision.
These endpoints do not create YouTube events, reserve a transmitter, issue stream
credentials, or authorize publishing. Flutter's management forms and match list
are not connected to these endpoints yet.

## Identity and permissions

`teams` gives each team a stable UUID and records its creating/owning club.
`club_teams` separately associates that identity with a club's catalog and records
local archival. The current API only creates teams in the requesting club's
catalog. There is no global team directory, cross-club search, attachment, merge,
or club-as-team endpoint. Separate identity and catalog membership allow those
features later without changing existing match references. Names are not unique;
identical names do not imply identical teams.

IDs use the standard 36-character UUID layout (`8-4-4-4-12` hexadecimal digits).
Uppercase hexadecimal is accepted; malformed separators are rejected before any
database lookup or mutation.

Matches reference the local and visiting team IDs through the club's catalog.
They do not copy team names or images. Reads resolve the current team identity,
so renaming a team or replacing/removing its badge affects prepared matches
automatically. This also applies to current canceled-draft records; they are not
immutable name/image snapshots. `updated_at` includes changes to referenced team
identity. This does not synchronize an external YouTube event; that integration
is a separate lifecycle step.

All endpoints require a verified, enabled account and an actual membership of the
club. Global superadmin status alone does not grant access to these preparation
operations. A superadmin can explicitly assign itself a club membership through
platform management. Current roles have these capabilities:

| Operation | Club administrator | Broadcaster only |
|---|---|---|
| Read team catalog and authorized badges | Allowed | Allowed |
| Create/edit/archive teams; upload/remove badges | Active club only | Forbidden |
| Create/edit/cancel drafts | Active club only | Forbidden |
| List draft/canceled matches | Allowed | Empty list |
| Read one draft/canceled match | Allowed | Not found |

Inactive clubs retain readable data, but mutations are blocked. Team identity
edits require the creating club; catalog archival is per club. An unrelated club
cannot use a team UUID absent from its own catalog, even if the UUID is known.
Composite foreign keys enforce that restriction in PostgreSQL as well.

## Team API

Base path: `/v1/clubs/{clubID}`.

| Method and path | Input/result |
|---|---|
| `GET /teams` | `{"teams":[...],"next_cursor":""}`. UUID `limit`/`after` pagination; archived entries excluded unless `include_inactive=true`. |
| `POST /teams` | `{"name":"SAGAB"}` → `201 {"team":{...}}`. Creates identity and catalog entry atomically. |
| `GET /teams/{teamID}` | `200 {"team":{...}}`, including an archived entry. |
| `PATCH /teams/{teamID}` | One or both of `name` and `is_active` → updated team. |
| `PUT /teams/{teamID}/badge` | Raw PNG/JPEG body, not JSON or multipart → updated team with `badge_id`. |
| `DELETE /teams/{teamID}/badge` | Removes the current badge → updated team with `badge_id:null`. |
| `GET /badges/{badgeID}` | Authorized normalized PNG image. |

Team shape:

```json
{"id":"team-uuid","name":"SAGAB","badge_id":null,"is_active":true,"created_at":"2026-12-07T12:00:00Z","updated_at":"2026-12-07T12:00:00Z"}
```

Names are trimmed and contain 1–100 Unicode characters without controls. Archive
with `{"is_active":false}` and restore with `{"is_active":true}`. No permanent
team deletion endpoint exists. Archived teams cannot be newly selected for a
match. Existing match references remain readable; editing unrelated match fields
does not require reactivating those teams. Switching participants requires active
catalog entries. Archival never deletes matches or alters another club's catalog.

## Badge handling

Uploads accept `image/png` or `image/jpeg`, at most 4 MiB compressed, with each
dimension at most 4096 and at most 4,194,304 pixels. The server checks permissions
before decoding and rechecks before committing. At most two images decode
concurrently per API process; upload attempts are limited to 30 per 15 minutes per
account. The image is decoded and re-encoded as a 256×256 PNG, centered with its
aspect ratio preserved and transparent padding. Original metadata/trailing data
is not stored; SVG, GIF and remote-image URLs are not accepted.

The small normalized PNG is stored once in PostgreSQL, referenced by `badge_id`.
It is included in ordinary database backups and needs no upload directory or new
environment setting. Matches reference the team, not a separate image copy.
Replacing/removing a badge deletes the old blob when no team references it.
A stale badge ID then returns 404; refresh the team's/match's metadata to obtain
its current reference. Do not treat badge IDs as permanent team identifiers.

Badge downloads authenticate and check catalog access before conditional/range
handling. Responses use `image/png`, `nosniff`, private revalidation caching, and an
ETag based on the badge ID. Browser clients with an allowed origin can read ETag
and send `If-None-Match`. Clients may download images to local files for a match;
the API never asks the server to fetch an arbitrary URL.

## Match API

| Method and path | Result |
|---|---|
| `GET /matches` | `{"matches":[...],"next_cursor":""}` ordered by scheduled time, then UUID. Default `state=draft`; `state=canceled` and `state=all` are available. |
| `POST /matches` | Creates an internal draft, returns `201 {"match":{...}}`. |
| `GET /matches/{matchID}` | Returns `200 {"match":{...}}`. |
| `PATCH /matches/{matchID}` | Updates supplied draft fields, returns the updated match. |
| `POST /matches/{matchID}/cancel` | `{}` → updated canceled match. Repeating cancellation is harmless. |

Creation requires different `home_team_id` and `away_team_id` from the active
catalog, and `scheduled_start_at` as RFC 3339 with an explicit UTC/offset suffix:

```json
{
  "home_team_id":"home-team-uuid",
  "away_team_id":"away-team-uuid",
  "scheduled_start_at":"2027-01-01T18:30:00-03:00",
  "description":"Partido del club",
  "period_duration_seconds":1500,
  "countdown":false
}
```

Times are stored as instants and returned in UTC. Past dates remain valid for
internal preparation/testing; provider-specific scheduling rules are checked when
publishing is implemented. Period duration defaults to 1500 seconds and accepts
1–86400; countdown defaults to false. These are match rules, not local video-quality
preferences. No score, elapsed clock, scenes or RTMP credentials are stored here.

An omitted/empty `title` selects an automatic `Home vs Away` title, limited to 100
Unicode characters while retaining both opponents. It follows current team names.
A nonempty title is independent custom text; renaming a team preserves that custom
title. Send `{"title":""}` to return to automatic naming. Descriptions accept up
to 5000 Unicode characters, with line breaks/tabs but no other controls. Limits
follow the [YouTube broadcast metadata fields](https://developers.google.com/youtube/v3/live/docs/liveBroadcasts#snippet),
without calling that service in this module. This is not a guarantee that every
draft already satisfies the provider's publishing requirements.

Responses include `id`, `club_id`, `home` and `away` objects (`id`, `name`,
`badge_id`), effective `title`, `title_is_custom`, `description`,
`scheduled_start_at`, `period_duration_seconds`, `countdown`, `state`,
`canceled_at`, `created_at` and `updated_at`. Unknown input fields are rejected;
omitted/null PATCH fields are unchanged. Explicit false/zero are not ignored:
false switches countdown off, while an invalid zero duration is rejected.

Match lists accept `limit` from 1–100, default 50. Their `next_cursor` is opaque
and includes scheduled time/UUID; unlike club/team pagination, it is not a UUID.
Pass it unchanged as `after`. Pages are not a snapshot across concurrent edits;
refresh after rescheduling. Broadcasters receive no drafts/canceled events,
regardless of the selected filter. Published availability and transmission
exclusivity will be introduced with the next lifecycle change.

Only `draft` and `canceled` exist in this revision. Cancellation retains the
record, its references and settings, and cannot be edited/reopened. No permanent
match deletion or published/live/completed transition endpoint exists. Mutations
serialize with club deactivation and permission changes through the club lock.

## Errors and deployment

The common JSON error envelope and authentication codes still apply. Additional
codes include:

| HTTP | Codes |
|---|---|
| 400 | `invalid_team_id`, `invalid_team_name`, `invalid_team_update`, `invalid_team_filter`, `same_match_team`, `invalid_match_id`, `invalid_match_title`, `invalid_match_description`, `invalid_match_start`, `invalid_period_duration`, `invalid_match_update`, `invalid_match_filter`, `invalid_cursor`, `invalid_badge` |
| 403 | `forbidden` |
| 404 | `team_not_found`, `match_not_found`, `badge_not_found`, `club_not_found` |
| 409 | `team_inactive`, `club_inactive`, `invalid_match_state` |
| 413 | `badge_too_large`, `request_too_large` |
| 415 | `badge_image_required`, `json_required` |

Team JSON requests use the usual 8 KiB limit. Match creation/PATCH allow 64 KiB to
support full Unicode descriptions. Reverse proxies must allow 4 MiB badge uploads
and forward the authenticated API paths; these image endpoints are not public
static files. Existing environment files need no new variables. Restart the API
after applying migration 00004. Existing clubs, memberships and invitations are
preserved. Rolling back 00004 deletes teams, badges, catalog entries and match
drafts; do not use rollback as ordinary club deactivation.
