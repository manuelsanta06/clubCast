# Database migrations

SQL migrations are embedded in the migration executable and managed by Goose.
Build the migration and API binaries from the same revision. The API checks for
the required authentication and club tables at startup but never applies pending
migrations.

## Deployed database

The migration command requires `DATABASE_URL` and optionally
`DATABASE_MAX_CONNECTIONS`. It does not require SMTP settings or an authentication
secret. Its database role must not be a PostgreSQL superuser and must have the
ownership/DDL permissions required by the migrations. A minimally privileged API
role does not automatically have those permissions.

With the deployment environment loaded by the process manager, the commands are:

```bash
/opt/clubcast/bin/migrate status
/opt/clubcast/bin/migrate up
```

These commands do not read an environment file themselves. For the protected
systemd environment file and service account, use the transient service command in
[the deployment guide](../docs/deployment.md#4-apply-migrations), changing the final
argument to `status` when needed. Apply migrations once per deployment, with a
backup/recovery plan for schema or data changes. `up` skips migrations already
recorded as applied. The command has a two-minute context deadline.

## Local development

From `server/`, load the local environment with Bash:

```bash
set -a
source .env
set +a
unset POSTGRES_PASSWORD
go run ./cmd/migrate status
go run ./cmd/migrate up
```

Configure and start local PostgreSQL first using
[the local development guide](../docs/local-development.md). The initialization
script `scripts/initPostgres.sh` creates the local database and its account only
on an empty Docker volume; it does not replace schema migrations.

## Current schema and changes

`00001_users.sql` creates users, sessions, email verification challenges, and
persistent authentication rate limits. Password emails are unique within the
password method. Google subjects are unique within the Google method, so the same
email can belong to independent accounts. Schema support for Google does not
provide a Google login endpoint.

`00002_clubs.sql` creates clubs and independent administrator/broadcaster
memberships, plus an email lookup index for account selection. Memberships restrict
accidental deletion of referenced clubs/users. Club deactivation updates a timestamp
and does not invoke a down migration or remove membership records.

After a migration has been applied to a shared environment, add a new numbered
migration rather than editing it. Rebuild the migration executable to include the
new SQL files.

`00003_invitations.sql` creates hashed, expiring club invitations and acceptance
records. It preserves existing clubs, users and memberships. The down migration
deletes invitation records without undoing permissions already granted.

`00004_teams_matches.sql` creates team identities, club catalog relations,
normalized badge blobs and match drafts. Matches reference catalog/team IDs;
names and badges are not copied per match. Rolling it back deletes these new
records without deleting accounts, clubs, memberships or invitations. Badge blobs
are included in the database backup; no filesystem upload directory is required.

`migrate down` rolls back the latest applied migration. The initial migration's
down section drops its tables and deletes their data. The club migration's down
section deletes clubs and memberships. Neither is a reversible club-deactivation
operation. Rollback is not a routine service
stop, update, or automatic binary rollback command.
