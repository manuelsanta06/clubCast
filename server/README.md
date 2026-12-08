# clubCast server

Go HTTP API backed by PostgreSQL. Implemented features include password
registration, email verification codes, revocable sessions, profile retrieval,
SMTP delivery, clubs, independent membership permissions, single-use broadcaster
invitations, reusable teams with normalized badges, match drafts, and health checks.
YouTube integration and transmission authorization are not implemented.

## Setup and operation

- [Deployment](docs/deployment.md): build and run the API on a Linux host using
  systemd, an existing PostgreSQL service, HTTPS, and an SMTP provider.
- [Local development](docs/local-development.md): isolated PostgreSQL and Mailpit
  services with Docker Compose, migrations, local account testing, and cleanup.
- [Authentication API](docs/auth.md): request/response formats and session behavior.
- [Clubs API](docs/clubs.md): club state, memberships, and platform permissions.
- [Invitations](docs/invitations.md): ten-hour links, acceptance, and domain association.
- [Preparation](docs/preparation.md): teams, badge uploads, and match drafts.
- [Administration](docs/administration.md): explicit superadmin promotion.
- [Migrations](migrations/README.md): schema management and rollback behavior.

`compose.yaml`, `.env.example`, and `scripts/initPostgres.sh` configure local
services only. They are not a production deployment configuration. Go reads the
process environment; it does not load `.env`, install PostgreSQL, or create a
server/database automatically.

## Requirements and build

The Go toolchain version is declared in `go.mod` (1.27). Local Compose uses
PostgreSQL 18. The database connection must use a non-superuser role; both the API
and migration executable reject PostgreSQL superuser credentials.

From `server/`:

```bash
go mod download
go build -o bin/clubcast .
go build -o bin/migrate ./cmd/migrate
go build -o bin/admin ./cmd/admin
```

The migration executable embeds the SQL files. The administrative executable
provides explicit account promotion without a separate password. Apply pending
migrations explicitly before starting a release; API startup checks for required
authentication and club tables but never applies migrations. `go.mod` and `go.sum`
are versioned; `bin/` is ignored.

## Structure

```text
main.go                 Startup, background cleanup, and graceful shutdown.
internal/config/        Environment configuration and validation.
internal/database/      PostgreSQL pool and connection checks.
internal/httpapi/       JSON/image endpoints, browser protection, and health checks.
internal/auth/          Accounts, verification, sessions, and rate limits.
internal/clubs/         Clubs, memberships, invitations, teams, badges, and match drafts.
internal/admin/         Local account promotion and session revocation.
internal/mailer/        SMTP delivery and email templates.
cmd/migrate/            Explicit schema migration command.
cmd/admin/              Explicit superadmin promotion command.
migrations/             Embedded SQL migrations.
scripts/initPostgres.sh Local Docker database initialization.
compose.yaml            Local PostgreSQL and Mailpit services.
docs/                   API, deployment, and development guides.
```

HTTP, JSON, and logging use the Go standard library. External libraries include
`pgx`, `argon2id`, `go-mail`, Goose, and `golang.org/x/image` for badge scaling.

## Configuration

All values are read at process startup. Restart the API after changing them.

| Variable | Default | Purpose |
|---|---|---|
| `DATABASE_URL` | Required | PostgreSQL connection string using a non-superuser role. Use certificate-verified TLS for a remote database. |
| `DATABASE_MAX_CONNECTIONS` | `10` | Maximum connections in each process's pool. |
| `HTTP_ADDR` | `127.0.0.1:8080` | HTTP listen address. TLS terminates at a reverse proxy. |
| `LOG_LEVEL` | `INFO` | `DEBUG`, `INFO`, `WARN`, or `ERROR`. |
| `INVITATION_BASE_URL` | Empty | Public HTTPS origin for invitation links; empty disables creation. |
| `ANDROID_APP_ID` | `com.example.app` | Android application ID for domain verification. |
| `ANDROID_SHA256_FINGERPRINTS` | Empty | Comma-separated signing certificate SHA-256 fingerprints. |
| `APPLE_APP_ID` | Empty | Apple team ID plus bundle ID for Universal Links. |
| `APP_DOWNLOAD_URL` | Empty | Optional HTTPS installation page for the browser fallback. |
| `AUTH_CODE_SECRET` | Required | Standard base64 encoding of at least 32 random bytes. Keep stable across restarts and instances. |
| `COOKIE_SECURE` | `true` | Secure session cookies; `false` is for local HTTP development. |
| `WEB_ORIGINS` | Empty | Comma-separated allowed browser origins, with no paths or wildcards. Native Flutter clients do not require a CORS entry. |
| `TRUSTED_PROXIES` | Empty | Comma-separated CIDR ranges allowed to supply client IPs in `X-Forwarded-For`. |
| `SMTP_HOST` | Required | SMTP hostname. |
| `SMTP_PORT` | `587` | SMTP port; set `465` explicitly for implicit TLS. |
| `SMTP_FROM` | Required | Sender address, optionally including a display name. |
| `SMTP_TLS` | `starttls` | Required STARTTLS, implicit `tls`, or `none` for unauthenticated loopback SMTP only. |
| `SMTP_USERNAME` / `SMTP_PASSWORD` | Empty | Optional credentials; configure both together when authentication is required. |

`POSTGRES_PASSWORD` and `DATABASE_PASSWORD` are local Compose settings. The API
uses `DATABASE_URL` and does not read either password variable directly. Supported
SMTP configuration does not imply that a provider will accept or deliver a message;
verify the sender and delivery requirements with that provider.

## Health checks and logs

| Endpoint | Meaning | Success | Failure |
|---|---|---|---|
| `GET /health/live` | HTTP process responds | `200 {"status":"ok"}` | No response if the process is unavailable |
| `GET /health/ready` | PostgreSQL responds within two seconds | `200 {"status":"ok"}` | `503 {"status":"database_unavailable"}` |

Readiness does not test SMTP delivery, YouTube, or the completeness of a deployment.
Logs are JSON on standard output. `SIGINT` and `SIGTERM` initiate graceful HTTP
shutdown with a ten-second deadline. Expired authentication records are cleaned
up hourly while the API is running.

## Development checks

These commands are for development or CI, from `server/`, not a live database:

```bash
go test ./...
go vet ./...
```

Database-backed account and club tests are skipped unless `TEST_DATABASE_URL` points to a
dedicated, migrated test database. The browser protection test does not require
PostgreSQL. See [local development](docs/local-development.md#automated-checks)
for the database-backed test workflow.
