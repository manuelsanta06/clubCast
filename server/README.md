# clubCast server

Go and PostgreSQL backend foundation. It currently includes environment-based
configuration, connection pooling, HTTP, health checks, and graceful shutdown.
User, club, match, and YouTube integration logic has not been implemented yet.

## Structure

```text
main.go                 Process startup and shutdown.
internal/config/        Environment variable loading and validation.
internal/database/      PostgreSQL connection pool and connection checks.
internal/httpapi/       HTTP server and infrastructure routes.
migrations/             Location for future SQL migrations.
scripts/initPostgres.sh Initial local database setup.
compose.yaml            PostgreSQL for development.
```

HTTP, JSON, and logging use the Go standard library. The external runtime
dependency is `pgx` for PostgreSQL, along with its transitive dependencies.

## Start the local environment

Requirements: Go 1.27 and Docker with Compose and a running daemon. Run the
following commands from `server/`.

1. Prepare the environment variables:

   ```bash
   cp .env.example .env
   chmod 600 .env
   ```

   Edit `.env` and replace `POSTGRES_PASSWORD` and `DATABASE_PASSWORD` with different
   values. You can generate them with `openssl rand -hex 24`. The connection URL
   uses the application account password; special characters must also be properly
   URL-encoded. Git ignores `.env`.

2. Start PostgreSQL:

   ```bash
   docker compose up -d --wait postgres
   ```

   This creates a `clubcast` database and a `clubcast` account without superuser
   privileges. Data persists in a Docker volume. The database port is exposed only
   on `127.0.0.1:5432`.

3. Load the environment variables and start Go:

   ```bash
   set -a
   source .env
   set +a
   unset POSTGRES_PASSWORD
   go run .
   ```

   This example uses Bash and keeps the administrative password out of the Go
   process environment. Go reads process environment variables; it does not load
   `.env` automatically. If PostgreSQL is unavailable or the configuration is
   invalid, the process exits with an error before starting the HTTP server.

4. Check the server from another terminal:

   ```bash
   curl --fail http://127.0.0.1:8080/health/live
   curl --fail http://127.0.0.1:8080/health/ready
   ```

   Both return `{"status":"ok"}` while the database is available.

Stop Go with `Ctrl+C`. To stop PostgreSQL while keeping its data:

```bash
docker compose down
```

The initialization script only runs against an empty volume. Changing a password
in `.env` does not change the password of an existing database account; update it
explicitly in PostgreSQL.

## Configuration

| Variable | Default | Purpose |
|---|---|---|
| `DATABASE_URL` | Required | PostgreSQL connection string; must use an account without superuser privileges. |
| `HTTP_ADDR` | `127.0.0.1:8080` | HTTP listening address and port. |
| `DATABASE_MAX_CONNECTIONS` | `10` | Maximum pool connections per process. |
| `LOG_LEVEL` | `INFO` | `DEBUG`, `INFO`, `WARN`, or `ERROR`. |

`POSTGRES_PASSWORD` and `DATABASE_PASSWORD` configure PostgreSQL through Compose;
Go only needs `DATABASE_URL` to connect.

You can also use an existing PostgreSQL installation: create a database and an
application account without superuser privileges, then export `DATABASE_URL`.
The Go application does not install PostgreSQL, start its process, or create databases.

## Health checks and shutdown

- `GET /health/live`: checks that the HTTP process responds without querying the database.
- `GET /health/ready`: checks PostgreSQL with a two-second timeout. On failure,
  returns HTTP 503 with `{"status":"database_unavailable"}`, without internal details.
- Startup waits up to five seconds for PostgreSQL. HTTP has timeouts for headers,
  reads, writes, and idle connections.
- `SIGINT` and `SIGTERM` stop accepting new connections and allow up to ten seconds
  for in-flight requests to finish before closing the pool.
- Logs use JSON with English messages. Database URLs and passwords are not printed.

## Development checks

```bash
go test ./...
go vet ./...
go build -o bin/clubcast .
```

`go.mod` and `go.sum` are versioned. Binaries in `bin/` are ignored.

## Future deployment

Compose and `.env.example` describe a local environment. Before a public deployment,
we need to define HTTPS, secret management, runtime and migration permissions, and
backups. For a remote database, configure TLS and certificate verification, for
example with `sslmode=verify-full`. The API does not have authentication or business
routes yet and listens only on the local interface by default.
