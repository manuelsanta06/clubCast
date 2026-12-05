# Migrations

SQL migrations are embedded in the migration executable and managed by Goose.
Load the database environment from `server/.env`, then run from `server/`:

```bash
go run ./cmd/migrate status
go run ./cmd/migrate up
```

The command needs only the database configuration. It does not require SMTP or
an authentication secret. The API never changes the schema automatically.

`00001_users.sql` creates users, sessions, email verification challenges, and
persistent authentication rate limits. Password email addresses are unique within
the password method. Google subjects are unique within the Google method, so the
same email may belong to two independent accounts.

The migration includes its Goose down section. `go run ./cmd/migrate down` rolls
back the latest migration and deletes its tables and data; use it only deliberately.
After a migration has been applied to a shared environment, add another numbered
migration rather than editing the existing one.

`scripts/initPostgres.sh` only creates the local database and its account on an empty
Docker volume. That initialization step does not replace schema migrations.
