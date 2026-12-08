# Local development and account testing

This guide runs services on a developer computer. It does not configure a public
host. For a deployed server, use the [deployment guide](deployment.md).

Requirements: Go as declared in `server/go.mod`, Docker Compose with access to a
running Docker daemon, OpenSSL, Bash, and curl. Flutter/device requirements are
listed in the [app README](../../app/README.md#local-development).

## Configure the local environment

Run from `server/`. If `.env` already exists, update it rather than overwriting it:

```bash
cp .env.example .env
chmod 600 .env
```

Generate two different passwords with `openssl rand -hex 24`, and set
`POSTGRES_PASSWORD` and `DATABASE_PASSWORD` in `.env`. The example's `DATABASE_URL`
expands `DATABASE_PASSWORD` when loaded through Bash or Compose.

Generate `AUTH_CODE_SECRET` with `openssl rand -base64 32`. Keep the resulting
value stable across restarts. All `.env` files containing local values are ignored
by Git; `.env.example` is a tracked template.

The checked-in Compose configuration uses:

| Service | Host address | Container port |
|---|---|---|
| PostgreSQL | `127.0.0.1:5433` | `5432` |
| Mailpit SMTP | `127.0.0.1:1025` | `1025` |
| Mailpit inbox | `http://127.0.0.1:8025` | `8025` |
| Go API, started separately | `http://127.0.0.1:8080` | Not containerized |

If a host port is occupied, change the host side of the Compose mapping. For a
PostgreSQL port change, also update `DATABASE_URL` in `.env`, then reload it before
running Go. The API port and Flutter configuration do not change with the database
port. Ports are bound to loopback and are not intended for LAN/public access.

## Start services and apply migrations

```bash
docker compose up -d --wait
set -a
source .env
set +a
unset POSTGRES_PASSWORD
go run ./cmd/migrate up
go run .
```

Keep the API terminal open. From another terminal:

```bash
curl --fail http://127.0.0.1:8080/health/live
curl --fail http://127.0.0.1:8080/health/ready
```

Both return `{"status":"ok"}` when the API and database are available. Readiness
checks the database, not SMTP.

Compose initializes the `clubcast` database and a non-superuser `clubcast` role
only when its volume is empty. Updating `.env` does not change credentials already
stored in PostgreSQL. Change existing role passwords through PostgreSQL, or reset
the disposable environment using the cleanup procedure below.

## Manual account flow

1. Run the Flutter app using the [local app setup](../../app/README.md#local-development).
2. Create an account with a display name, an email such as `test@example.com`, and
   a password of 15–128 characters.
3. Open [Mailpit](http://127.0.0.1:8025) on the computer and retrieve the six-digit
   verification code. Mailpit captures messages without sending them externally;
   the email address does not need a real inbox for this local test.
4. Confirm the code in the app. The authenticated account page currently displays
   the no-clubs state when that account has no memberships.
5. Close and reopen the app to check session restoration, then log out and log in
   with the same credentials.

Codes expire ten minutes after their original creation. Resending replaces the
code without extending its deadline or resetting attempts. Codes allow five
attempts; the app provides a restart path after expiration or exhaustion. Request
rate limits remain in the database across API restarts.

## Club administration checks

Promote a verified test account using the [local administrative command](administration.md#local-development),
then log in again. Open platform management from Flutter's club list/account menu,
or use the returned Bearer token with the [clubs API](clubs.md). Create a club with
a verified existing administrator, assign independent permissions, and switch to
those accounts to check their club list and shared view. A superadmin can explicitly
assign itself permissions through the club's own-permissions form. Verify that
global status alone does not expose shared club administration/broadcasting actions.
Deactivate/reactivate a club and check that memberships remain unchanged. Remove
a membership and refresh its shared view to check access loss. For single-use
invitations, follow the [invitation checks](invitations.md#flutter-behavior-and-local-checks).
Match endpoints are not required.

## Team and match preparation checks

Apply migration 00004 and restart the API. Using an actual club administrator's
session, create two teams through the [preparation API](preparation.md), upload an
optional PNG/JPEG badge, then create a draft with their IDs and a scheduled time.
Rename a team or replace its badge and read the draft again: current identities
must be reflected without editing the draft. Archive/restore a team and cancel a
draft to check their independent lifecycles. A broadcaster must receive an empty
match list; a superadmin without membership cannot operate on that club's drafts.
No YouTube channel or real broadcast is involved. Existing `.env` files need no
new settings; the small normalized badge is stored in PostgreSQL.

## Automated checks

Run from `server/`:

```bash
go test ./...
go vet ./...
```

To include database-backed authentication and club tests, provision a separate test database, grant a
non-superuser test role permission to own its schema, and set its connection URL
in `TEST_DATABASE_URL`. Do not reuse the development or deployed account database.
In a dedicated Bash terminal with the same test URL:

```bash
export DATABASE_URL="$TEST_DATABASE_URL"
go run ./cmd/migrate up
go test -race ./...
```

The migration uses `DATABASE_URL`; the tests use `TEST_DATABASE_URL`. The tests
insert uniquely named accounts and remove their own records. They do not require
SMTP credentials or send messages to real recipients. Restore the development
configuration with `source .env` under `set -a` before starting the API again.

## Stop or remove local data

Log out in the app, then stop Flutter and Go with `Ctrl+C` in their respective
terminals. From `server/`, stop the containers while preserving the database:

```bash
docker compose down
```

To permanently delete this local database and the account/session data it contains:

```bash
docker compose down --volumes
```

This deletes volumes belonging to the `clubcast-local` Compose project. It does
not delete an unrelated host PostgreSQL service. Mailpit has no persistent volume
in this configuration, so its inbox is lost when its container is removed. Docker
images and local `.env` files remain. After a database reset, rerun the migrations
before starting the API.

Volume deletion is a local reset operation, not an update or deployment step.
