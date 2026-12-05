# clubCast app

Flutter client for club accounts and phone-based sports broadcasting. Android is
currently the primary target.

## Local authentication

Start PostgreSQL, Mailpit, migrations and the API following
[`../server/README.md`](../server/README.md). From this directory:

```bash
cp .env.example .env.development
flutter pub get
flutter gen-l10n
adb reverse tcp:8080 tcp:8080
flutter run --dart-define-from-file=.env.development
```

USB forwarding lets a physical Android phone reach the computer's loopback API
without exposing it to the LAN. The forwarding command must be repeated after a
reconnection if necessary. `localhost` without forwarding is the phone itself.
The default debug URL is also `http://127.0.0.1:8080/`.

Open Mailpit at `http://127.0.0.1:8025` on the computer to obtain verification codes.
The supported flow is registration, six-digit email verification, login, session
restoration and logout. Verified users currently reach a temporary no-clubs page;
club membership is not fetched yet. Unverified sessions stay in verification.
Google login and password recovery await backend support.

## Server configuration

`API_BASE_URL` is a compile-time Dart declaration. Use an ignored `.env` or JSON
file; no runtime dotenv package or asset is needed. API paths are relative to this
base, which may include a deployment prefix. Credentials in URLs, queries and
fragments are rejected. Release builds require an explicit HTTPS base URL.

```dotenv
API_BASE_URL=https://api.your-domain.example
```

```bash
flutter build apk --release --dart-define-from-file=.env.production
```

The URL is public configuration. Never put SMTP credentials, OAuth secrets or
other server secrets in the Flutter environment. These values enter the binary.
Changing the API URL requires a rebuild; moving hosting behind the same domain
usually only requires a DNS update.

## Sessions and platform setup

Bearer tokens are stored using `flutter_secure_storage`, with a separate key per
API base URL. Passwords and verification codes are never persisted. Startup asks
`GET /v1/me`; a 401 clears the stored session, while connectivity or server errors
keep it and offer retry. Logout revokes the remote session before clearing local
storage; errors remain visible for retry. Auth requests have a 20-second deadline,
no automatic retries and no redirects forwarding credentials.

Android secure preferences and encryption metadata are excluded from both cloud
backup and device transfer. Plain HTTP is enabled only in debug/profile manifests.
Release API configuration always requires HTTPS. The iOS runner has the Keychain
entitlement and uses device-only, unlocked accessibility; validate signing and
storage on a real iPhone when iOS work begins. No camera permission is requested by
the authentication flow.

The existing broadcast page remains in `lib/pages/broadcast/` and is intentionally
not reachable from the temporary account page. Future club/match routes must check
server authorization before opening it.

## Development

```bash
flutter analyze
flutter test
```

Edit Spanish UI strings in `lib/l10n/app_es.arb`, then run `flutter gen-l10n`.
Generated localizations and plugin registrants are ignored. See
[`../MOBILE-DESIGN.md`](../MOBILE-DESIGN.md) for the access screens' design contract
and [`../server/docs/auth.md`](../server/docs/auth.md) for the API contract.
