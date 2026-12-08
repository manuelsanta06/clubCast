# Server deployment

Reference procedure for a persistent Linux host using systemd. PostgreSQL and the
HTTPS reverse proxy are separate services; the database may also be managed by a
hosting provider. The API implements account authentication, clubs, and membership
permissions.
Deploying it does not enable the unimplemented YouTube
endpoints.

The repository does not include an automated production provisioner, an API
container image, or an installed systemd unit. Configuration blocks below are
examples to install on the target host. The checked-in `compose.yaml` and
`.env.example` are exclusively for [local development](local-development.md).

## 1. Prepare the host and database

Provision:

- A Linux host with systemd, CA certificates, outbound SMTP access, and a service
  account and group named `clubcast`, without interactive login.
- Go as declared in `server/go.mod` on the build machine. Build for the target
  host's OS/architecture; production only needs the resulting executables.
- A persistent PostgreSQL service. The local reference uses PostgreSQL 18.
- A public HTTPS endpoint with a certificate trusted by the mobile OS.
- An SMTP provider with an authorized sender, and database backup storage.

Provision the database using its administrator or the provider's control panel.
For a self-managed PostgreSQL instance, the equivalent administrative `psql`
session is:

```sql
CREATE ROLE clubcast WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE;
\password clubcast
CREATE DATABASE clubcast OWNER clubcast;
REVOKE ALL ON DATABASE clubcast FROM PUBLIC;
```

`\password` is an interactive psql command, not SQL sent by the API. Use the
provider's provisioning procedure when administrative SQL is restricted. The
application/migration connection uses the non-superuser role. In this reference
that role owns the database and can create and alter the application schema.

Restrict database access to the API and authorized administrative/backup clients.
Use `sslmode=verify-full` and the required CA configuration for a remote database.
An intentionally host-local database can use loopback or a Unix socket without
exposing a public database port.

## 2. Build a release

Check out the intended revision. From its `server/` directory:

```bash
go mod download
go build -o bin/clubcast .
go build -o bin/migrate ./cmd/migrate
go build -o bin/admin ./cmd/admin
```

The migration executable embeds that revision's SQL files. Deploy the API,
migration, and administrative binaries from the same revision. Build and run tests
in development or CI with a dedicated test database, not the deployed account
database.

For this reference layout, create `/opt/clubcast/bin` and install the three binaries
there. For example, from the build directory on the target host:

```bash
sudo install -d -m 0755 /opt/clubcast/bin
sudo install -o root -g root -m 0755 bin/clubcast /opt/clubcast/bin/clubcast
sudo install -o root -g root -m 0755 bin/migrate /opt/clubcast/bin/migrate
sudo install -o root -g root -m 0755 bin/admin /opt/clubcast/bin/admin
sudo install -d -o root -g root -m 0700 /etc/clubcast
```

For an update, stop the API before replacing its executable, or use versioned
release directories and switch the active release. Retain the previous binaries
until the new release is checked.

## 3. Configure the process environment

Create `/etc/clubcast/server.env`, owned by root with mode `0600`. Substitute real
values for every `REPLACE_*` field before starting anything:

```dotenv
DATABASE_URL=postgres://clubcast:REPLACE_WITH_URL_ENCODED_PASSWORD@db.example.net:5432/clubcast?sslmode=verify-full
DATABASE_MAX_CONNECTIONS=10
HTTP_ADDR=127.0.0.1:8080
LOG_LEVEL=INFO
INVITATION_BASE_URL=https://join.example.net
ANDROID_APP_ID=com.example.app
ANDROID_SHA256_FINGERPRINTS=
APPLE_APP_ID=
APP_DOWNLOAD_URL=
AUTH_CODE_SECRET=REPLACE_WITH_BASE64_SECRET
COOKIE_SECURE=true
WEB_ORIGINS=
TRUSTED_PROXIES=127.0.0.1/32
SMTP_HOST=smtp.example.net
SMTP_PORT=587
SMTP_FROM="clubCast <no-reply@example.net>"
SMTP_TLS=starttls
SMTP_USERNAME=REPLACE_WITH_SMTP_USERNAME
SMTP_PASSWORD=REPLACE_WITH_SMTP_PASSWORD
```

Generate `AUTH_CODE_SECRET` with `openssl rand -base64 32` and retain it across
releases and instances. Database and SMTP passwords belong to this environment,
not the repository or the Flutter build. URL-encode special characters in the
database password. For a database with a private CA, add the provider's
`sslrootcert` parameter and make the certificate readable by the service account.

This is a systemd `EnvironmentFile`, not a shell script. Write the complete
`DATABASE_URL`; `${DATABASE_PASSWORD}` is not expanded by systemd. Do not copy the
local example's variable interpolation or `COOKIE_SECURE=false` into this file.

The proxy example below connects over `127.0.0.1`, matching `TRUSTED_PROXIES` above.
Use the actual proxy CIDRs for another topology. An empty value ignores forwarded
client IPs, which makes proxied users share the proxy's rate-limit identity.
`WEB_ORIGINS` can remain empty for native Flutter; add exact HTTPS origins if a
browser client is deployed. Set SMTP TLS/port and sender according to the provider.

## 4. Apply migrations

Run migrations explicitly before starting the API. The following transient systemd
service reads the protected environment file and runs as the service account:

```bash
sudo systemd-run --unit=clubcast-migrate --wait --pipe --collect \
  --property=User=clubcast \
  --property=Group=clubcast \
  --property=WorkingDirectory=/opt/clubcast \
  --property=EnvironmentFile=/etc/clubcast/server.env \
  /opt/clubcast/bin/migrate up
```

Do not continue if migration exits with an error. Only one deployment should
apply migrations at a time. See [migration operations](../migrations/README.md)
for `status`, permissions, and destructive rollback behavior. Migrations are not
part of the API service's normal startup/restart command.

## 5. Install the API service

Create `/etc/systemd/system/clubcast.service`:

```ini
[Unit]
Description=clubCast API
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=clubcast
Group=clubcast
WorkingDirectory=/opt/clubcast
EnvironmentFile=/etc/clubcast/server.env
ExecStart=/opt/clubcast/bin/clubcast
Restart=on-failure
RestartSec=5s
TimeoutStopSec=20s
NoNewPrivileges=true
PrivateTmp=true
ProtectHome=true
ProtectSystem=strict
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
```

The API currently requires no writable application directory; data is stored in
PostgreSQL. Ensure configured CA files are readable within the service's filesystem
restrictions. PostgreSQL must be available before the API can start. For a local
database, enable its own service/container startup independently; a network target
alone does not guarantee database readiness. Connection failures cause API startup
to fail, and the service retries according to its restart policy.

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now clubcast.service
sudo systemctl status clubcast.service
sudo journalctl -u clubcast.service -n 100 --no-pager
curl --fail http://127.0.0.1:8080/health/ready
```

Run the health request on the host. It should return `{"status":"ok"}`. This is
a database readiness check, not an SMTP or end-to-end user-flow check.

## 6. Expose HTTPS

The Go executable serves HTTP. Configure a reverse proxy to terminate TLS and
forward requests to `127.0.0.1:8080`; keep that API port private. For a Caddy
installation with a public domain pointing to the host, a Caddyfile can contain:

```caddyfile
api.example.net {
    reverse_proxy 127.0.0.1:8080
}
```

Replace the example hostname, provision the proxy using its installation guide,
and allow the public HTTP/HTTPS ports needed by its certificate validation and
HTTPS listener. Keep certificate storage persistent and renewal automatic.
Configure the proxy to replace untrusted client-supplied forwarding headers.

A domain is not required by the API. An IP-based endpoint requires a publicly
trusted certificate that explicitly covers that public IP. The domain example
above does not configure this: a proxy's self-signed local certificate for an IP
will not satisfy the mobile client's normal certificate checks. Select an ACME
client/proxy that supports public IP certificates and automatic renewal. Let's
Encrypt IP certificates have a 160-hour lifetime.

Check the endpoint from outside the host using the deployed hostname or certified
IP, without disabling certificate verification:

```bash
curl --fail https://api.example.net/health/ready
```

Build Flutter with this HTTPS origin in `API_BASE_URL`, following the
[app deployment instructions](../../app/README.md#release-builds).

For invitations, configure the public `INVITATION_BASE_URL` origin and serve its
`/invite/*` and `/.well-known/*` paths through this API without authentication or
redirects on the association files. If it differs from the API host, add that
hostname to the HTTPS proxy too. Configure the actual app ID and signing
certificate fingerprints; never authorize development signing keys in production.
Disable or redact access logging of `/invite/*` paths because they contain secret
tokens. The [invitation guide](invitations.md#configuration-and-hosting) covers
Android/iOS association and the installation fallback. An IP-only API deployment
does not configure verified domain links.

## Administrative access

Register and verify the intended platform account, then promote it explicitly with
[the administrative command](administration.md). There is no automatic first-user
promotion. Existing sessions are revoked on promotion, so sign in again afterward.
Use the [clubs API](clubs.md) to create a club and assign a verified existing account
as its first administrator. Flutter exposes these operations in platform
management; the shared club view uses explicit membership permissions.

## 7. Verify delivery and operation

Use a controlled account and a real inbox to check registration, SMTP delivery,
code verification, login, session restoration, and logout. Mailpit is not a mail
provider for public users. Provider acceptance and HTTP readiness do not guarantee
inbox delivery. SMTP sends are attempted synchronously; failures are logged and
there is no background delivery retry queue.

Configure monitoring for process failures, readiness, certificate renewal, SMTP
failures, storage capacity, and database backups. Store backups outside the API
host and verify restoration into a separate database. Back up the authentication
secret separately using an appropriate secret-management process. Sessions remain
sensitive data in database backups.

## Updates and recovery

1. Build all release binaries from the new revision and check migration compatibility.
2. Ensure a recoverable database backup exists for schema/data changes.
3. Stop the API for this single-instance update, replace the binaries, and run
   pending migrations using step 4. This procedure has downtime.
4. Start the service, check local and public readiness, and inspect its logs.
5. Verify the account flow when authentication behavior changed.

Do not automatically run `migrate down` to recover from a failed release; it may
delete data. Reverting a binary requires a compatible schema. If migration fails,
leave the API stopped until the database state and recovery plan are understood.
Neither database reinitialization nor `docker compose down --volumes` is an update
step. Retain data, configuration, and backups independently of application releases.

Password recovery, Google sign-in, YouTube integration and transmission
authorization are not implemented. Team catalogs, badges and match drafts are
provided by the [preparation API](preparation.md); their Flutter forms are not
integrated yet. These limitations remain after host deployment.

## References

- [systemd services](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html)
  and [execution environment](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html).
- [Caddy reverse proxy](https://caddyserver.com/docs/quick-starts/reverse-proxy).
- [Let's Encrypt public IP certificates](https://letsencrypt.org/2026/01/15/6day-and-ip-general-availability).
- [PostgreSQL backup and restore](https://www.postgresql.org/docs/18/backup.html).
