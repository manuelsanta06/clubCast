# Administrative command

The `admin` executable promotes a specific existing account to superadministrator.
It connects directly to PostgreSQL; there is no public promotion endpoint and no
special password or first-registration bootstrap rule. Normal signup always
creates an unprivileged account.

The command requires only `DATABASE_URL` and optionally
`DATABASE_MAX_CONNECTIONS`, using a non-superuser PostgreSQL role with permission
to update users and revoke sessions. It does not need SMTP configuration or
`AUTH_CODE_SECRET`.

## Account selection and promotion

Register the account through the normal application/API flow and verify its email.
The account must be enabled. Identify it using its UUID from `/v1/me` or its exact
email and authentication method:

```bash
/opt/clubcast/bin/admin promote --user-id=00000000-0000-0000-0000-000000000000
```

Or:

```bash
/opt/clubcast/bin/admin promote --email=owner@example.com --auth-method=password
```

The UUID and email above are placeholders. Supply exactly one selection method.
Email lookup requires an explicit `password` or `google` method. It rejects
multiple matches rather than choosing an arbitrary Google account. Password and
Google accounts with the same email are not promoted together. Use an exact UUID
if the email/method combination is ambiguous.

Promotion and revocation of existing sessions are one database transaction. Sign
in again afterward: old sessions do not gain global privileges. Repeating the
command for an already-promoted enabled account is idempotent and does not revoke
its new sessions. The command does not change the password or bypass email
verification. It prints the account ID and result, not credentials.

The executable currently provides promotion only; it does not create accounts,
reset passwords, or expose a global-role management API.

## Build and run on a deployed host

Build `bin/admin` alongside the API and migration binaries:

```bash
go build -o bin/admin ./cmd/admin
```

Install it as `/opt/clubcast/bin/admin` following the release layout in
[the deployment guide](deployment.md). With that guide's protected environment
file, run it through a transient systemd service:

```bash
sudo systemd-run --unit=clubcast-admin --wait --pipe --collect \
  --property=User=clubcast \
  --property=Group=clubcast \
  --property=WorkingDirectory=/opt/clubcast \
  --property=EnvironmentFile=/etc/clubcast/server.env \
  /opt/clubcast/bin/admin promote --email=owner@example.com --auth-method=password
```

Restrict access to the executable's database credentials and administrative host
access: either permits this privileged operation. The command is a manual account
operation, not an API startup task.

## Local development

From `server/`, after registering and verifying a local test account, load the
[local environment](local-development.md) and run:

```bash
set -a
source .env
set +a
unset POSTGRES_PASSWORD
go run ./cmd/admin promote --email=owner@example.com --auth-method=password
```

Use the test account's actual email and log in again after promotion. Flutter
exposes platform management from the club list and account menu. Create clubs,
assign verified accounts, and manage permissions there, or use the [clubs API](clubs.md)
directly. Global status does not create an implicit membership; self-assignment
uses the same explicit member permission form as any other account.
