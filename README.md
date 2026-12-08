# clubCast

Phone-based sports broadcasting application with a Go API and PostgreSQL account
storage. Video is encoded on the phone, including native graphic overlays, and
sent directly to an RTMP/RTMPS destination. The API does not relay video.

## Components

| Directory | Component |
|---|---|
| `app/` | Flutter client: account access and an Android broadcasting screen. |
| `server/` | Go API, PostgreSQL migrations, and SMTP verification delivery. |
| `packages/rtmp_streaming/` | Local streaming plugin fork with Android overlay composition. |

## Setup and deployment

- [Server deployment](server/docs/deployment.md): persistent Linux host,
  PostgreSQL, process supervision, HTTPS, SMTP, and updates.
- [App build and distribution](app/README.md#release-builds): API configuration,
  Android builds, and current signing requirements.
- [Local server development](server/docs/local-development.md): Docker Compose,
  Mailpit, manual account testing, and database cleanup.
- [Local app development](app/README.md#local-development): USB device access to
  the local API and Flutter checks.

The server Compose file and environment examples configure local test services.
They are not a production hosting configuration. The app is distributed separately
from the API. Hosting and certificates are provisioned outside this repository.

## Implemented behavior

Password registration, email verification codes, login, profile retrieval,
revocable sessions, and logout are implemented in the API and Flutter client.
The backend also provides clubs, reversible deactivation, membership permissions,
and explicit local superadmin promotion. Flutter lists memberships, switches club
context, reads rosters, and provides platform administration for club records and
permissions. The shared club view uses actual memberships; global administration
does not grant implicit broadcasting access. Single-use invitations grant
broadcasting access with ten-hour HTTPS links. The backend provides reusable team
catalogs, normalized badges, and editable/cancelable match drafts. Flutter does not
consume these preparation endpoints yet. YouTube integration is not implemented.
Google login and password recovery are also not implemented.

The Android broadcasting screen supports camera/microphone capture, RTMP/RTMPS,
scoreboard/time overlays, scenes, quality preferences, and interruption handling.
It remains separate from the authenticated account navigation until club and match
authorization is implemented. Native overlay modules are Android-only; iOS
broadcasting parity and distribution are not validated. Android production signing
and a final application ID still require configuration.

## Technical references

- [Authentication API](server/docs/auth.md)
- [Clubs and memberships API](server/docs/clubs.md)
- [Teams and match preparation](server/docs/preparation.md)
- [Administrative command](server/docs/administration.md)
- [Database migrations](server/migrations/README.md)
- [Streaming plugin](packages/rtmp_streaming/README.md)
- [Native overlay API](packages/rtmp_streaming/OVERLAYS.md)
