# Streaming plugin examples

Standalone Flutter examples for the local `rtmp_streaming` package. This is not
the clubCast application and is not part of the Go host deployment.

## Local setup

From `packages/rtmp_streaming/example/`, resolve this example's dependencies before
analyzing, testing, or running it:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Configure a controlled streaming destination before starting capture/publishing.
The example contains network publishing and recording controls; application tests
do not need to publish to an external service.

`lib/scoreboard.dart` contains helpers for the Android module overlay API. They are
called by an initialized controller with a mounted native preview; the file is not
a standalone Flutter entry point. See [OVERLAYS.md](../OVERLAYS.md).

The iOS playback entry point can be run on a configured iOS development machine:

```bash
flutter run -t lib/playback.dart
```

Protocol/device capabilities and platform build configuration are described in
[the plugin README](../README.md). The plugin's bundled fastlane lanes are upstream
maintenance tooling, not the clubCast deployment process.
