# clubCast app

Flutter client for account access and phone-based sports broadcasting. The account
flow supports password registration, email verification, login, session
restoration, and logout. Verified accounts can select their clubs and access
club capabilities. Superadministrators have a separate platform-management flow.
Match endpoints are not implemented.

The Android broadcast screen and native video overlays exist separately from the
account flow. There is no route from the account page to broadcasting yet. The
local overlay module API is unsupported on iOS; iOS distribution is not validated.

## Requirements and setup

Use a Flutter SDK compatible with `pubspec.yaml` (Dart 3.13.4 or newer within the
supported range), the Android SDK required by the Gradle configuration, and the
platform build tools. Run all Flutter commands from `app/`, rather than the
monorepo root. The local `rtmp_streaming` dependency must remain available at
`../packages/rtmp_streaming`.

```bash
flutter pub get
flutter gen-l10n
```

## Release builds

Deploy the [API](../server/docs/deployment.md) first and configure its public HTTPS
base URL in an ignored file such as `.env.production`:

```dotenv
API_BASE_URL=https://api.example.net
```

An HTTPS URL using a public IP is also accepted, provided the server presents a
certificate trusted by the device that covers that IP. A self-signed certificate
or plain HTTP endpoint does not satisfy release connectivity requirements.

```bash
flutter build apk --release --dart-define-from-file=.env.production
```

The default APK output is `build/app/outputs/flutter-apk/app-release.apk`. With an
authorized USB-connected Android device, an explicit installation command is:

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

**Distribution status:** the Android project still uses `com.example.app` and
signs release builds with the debug key. Configure the final application ID,
release signing key, and versioning before distribution to end users or a store.
`--release` selects the build mode; it does not configure production signing.
Existing installations can only be updated with a compatible application ID,
signing key, and version. Follow the
[Flutter Android release guide](https://docs.flutter.dev/deployment/android).

The Flutter application is built and distributed separately from the API. Updating
a compatible backend does not require rebuilding the client. Changing the embedded
base URL does require a new build.

## API configuration

`API_BASE_URL` is a compile-time Dart declaration read with `String.fromEnvironment`.
`--dart-define-from-file` accepts an environment or JSON file; no runtime dotenv
package or bundled environment asset is used. Requests resolve versioned paths
relative to the base URL, which may include a deployment prefix. URLs containing
credentials, queries, or fragments are rejected. Release mode requires an explicit
HTTPS URL; debug/profile default to `http://127.0.0.1:8080/`.

The API URL is public configuration embedded in the binary. SMTP passwords,
database credentials, and OAuth secrets belong exclusively to the server.

## Sessions and platform configuration

Bearer tokens use `flutter_secure_storage`, with separate storage keys per API base
URL. Passwords and verification codes are not persisted. Startup checks
`GET /v1/me`: a 401 clears the stored session, while connection/server failures
preserve it and display a retry action. Logout revokes the remote session before
clearing local storage. Connection failures allow retry; a rejected/revoked session
clears the in-memory account even if deleting its stored token fails. Requests have
a 20-second deadline, no automatic retries, and do not follow redirects.

Unverified accounts remain in email verification. Google login, password recovery,
invitations, teams, and match management are not implemented. Backend permissions
are described in the [clubs API](../server/docs/clubs.md).

Android excludes secure preference files and encryption metadata from cloud backup
and device transfer. Plain HTTP is enabled only in debug/profile manifests. The
iOS runner declares Keychain entitlements and uses unlocked, device-only storage;
signing, storage, and the account flow require validation on iOS hardware. The
account flow does not request camera or microphone permissions.

## Clubs and platform management

After authentication, the app requests the account's club memberships. Empty,
loading, and failed requests are separate states. Club lists and rosters paginate
with explicit load-more controls and support refresh. A sole club or the last
selected membership opens automatically at startup. The last club ID is stored
in local preferences, scoped by API URL and user ID, and validated against the
server before reuse. Preference failures do not prevent club access.

The club header opens the club list for switching. Entering or refreshing a club
reads its current membership; old administrative controls are removed during
reload and after permission loss. Inactive clubs display their status without
shared operational controls. Club administrators can read the member roster.
The match section is an interim empty state: no match list endpoint or publish
authorization is called, and the broadcast screen is not linked from it.

Superadministrators can open platform management from the club list or account
menu. This includes creating a club with a verified existing administrator,
renaming, reversible deactivation/reactivation, roster management, and setting or
removing independent membership permissions. Account lookup uses an exact email;
results show the authentication method so separate password/Google accounts can
be distinguished. The server enforces account eligibility and last-admin rules.

Global administration and club capabilities remain separate. A superadmin without
a membership can inspect a club but does not get its shared administrative or
broadcasting actions. The platform club page's own-permissions entry uses the same
membership API as other users. Explicit self-assignment refreshes the shared view
and the account's club list. There is no automatic self-enrollment.

Logout or a rejected API session removes the entire authenticated navigation stack.
On resume, profile and visible club data are refreshed. Network failures offer
retry and do not masquerade as an empty membership list. No camera/microphone
permission is requested by these screens.

## Local development

This section is for a developer computer and an Android device, not a public host.
Start the API, local PostgreSQL, and Mailpit using
[the local server guide](../server/docs/local-development.md).

From `app/`, create `.env.development` from `.env.example` if it does not already
exist, retaining the local API URL:

```bash
cp .env.example .env.development
adb reverse tcp:8080 tcp:8080
flutter run --dart-define-from-file=.env.development
```

Run `flutter pub get` and `flutter gen-l10n` first if setup has not been completed.
`adb reverse` forwards the phone's loopback port to the computer over USB. Without
forwarding, the phone's `localhost` refers to the phone. Forwarding may need to be
repeated after reconnection. If the API port changes, update both the forward and
the URL; changing PostgreSQL's port does not change either.

Use [Mailpit](http://127.0.0.1:8025) on the computer for local verification codes.
Test registration, verification, app restart/session restoration, logout, and login.
Local captured mail is not delivered to an external inbox. Database cleanup is
covered by the [local server guide](../server/docs/local-development.md#stop-or-remove-local-data).

## Development checks and source map

```bash
flutter analyze
flutter test
```

Tests use isolated fixtures; production credentials and live streaming destinations
are not required. Run the plugin example's checks from its own directory after
resolving its dependencies, not as part of a root-level Flutter analysis.

| Location | Responsibility |
|---|---|
| `lib/api/` | Build-time configuration and HTTP client. |
| `lib/auth/` | Accounts, verification challenges, sessions, and secure storage. |
| `lib/pages/auth/` | Authentication navigation and pages. |
| `lib/clubs/` | Club models, API calls, and remembered selection. |
| `lib/pages/clubs/` | Club selection, shared view, rosters, and empty/error states. |
| `lib/pages/platform/` | Superadmin club and membership management. |
| `lib/pages/broadcast/` | Camera, transmission lifecycle, scoreboard, scenes, and preferences. |
| `lib/l10n/app_es.arb` | Spanish interface strings. |
| `lib/theme/` | Account-screen theme tokens. |

Edit `app_es.arb` and run `flutter gen-l10n`; do not edit generated localization
Dart files. Generated localizations and plugin registrants are ignored. The
[authentication contract](../server/docs/auth.md) and
[native overlay API](../packages/rtmp_streaming/OVERLAYS.md) describe the corresponding
interfaces and behavior.
