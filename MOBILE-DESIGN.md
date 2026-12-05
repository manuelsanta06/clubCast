---
version: 2
stack: flutter
platforms: {android: first-class, ios: best-effort, web: none}
posture: android-first
dials: {expression: 5, motion: 2, density: 4}
visual_identity:
  territory: sports broadcast booth × camera viewfinder
  emotional_target: be ready to help the club without learning streaming technology
  not: esports dashboard or social sports feed
references:
  - source: Existing clubCast broadcast screen
    principles:
      - {type: color, observation: charcoal canvas and muted violet actions, principle: access belongs to the existing tool, application: reuse background and action family}
      - {type: hierarchy, observation: preview dominates while secondary tools stay quiet, principle: one task deserves visual priority, application: credentials and code dominate their respective steps}
    do_not_copy: landscape control density or gradients on the access screens
  - source: Material 3 text fields and navigation
    principles:
      - {type: interaction, observation: persistent labels and visible validation, principle: explain the current input without hiding its name, application: all credentials fields}
      - {type: navigation, observation: back follows the task stack, principle: system back and visible back agree, application: registration and verification pages}
    do_not_copy: demo dashboards or a card around each input group
visual_dna:
  composition: leading focused tasks for access; centered single-message state for no clubs; immersive broadcast remains separate
  hierarchy: headline by position and weight, active input by contrast, supporting explanation muted
  typography: system sans; five even sizes; one display heading; tabular verification digits
  imagery: small replaceable camera-frame logo on login only; no stock photography
  color: existing charcoal and violet; accent on primary action and focus; errors use semantic pink
  surfaces: open canvas with tonal input fills; no enclosing form card, shadows, glass or gradients
  shapes: 12dp fields and buttons; camera frame corners belong only to the logo
  iconography: Material outlined icons; functional visibility/back/logout icons, no field icon badges
  motion: native route transitions and pressed feedback only; no entrances or loops
  interaction: explicit submit, pasteable code, inline errors and resend cooldown; keyboard next/done
composition:
  default_archetype: focused-task
  allowed: [focused-task, immersive, list, centered-single-message]
  prohibited: [editorial, feed, dashboard]
  repetition_limits: 0 decorative cards; 1 filled action per screen; 1 display element
colors-dark:
  surface: '#10131D'
  surface-alt: '#1C2230'
  text: '#F5F5F7'
  text-muted: '#B0B3C0'
  accent: '#BBA2EE'
  on-accent: '#23163D'
  outline: '#41495E'
  danger: '#FFB4AB'
type:
  ui-family: system
  display-family: none
  scale:
    caption: {size: 12, line: 16}
    body: {size: 14, line: 20}
    body-lg: {size: 16, line: 24}
    heading: {size: 20, line: 28}
    display: {size: 32, line: 40}
  dynamic-type: true
spacing: [4, 8, 12, 16, 24, 32, 40, 48]
radius: {control: 12, sheet: platform}
elevation: {flat: 0}
icons: {family: material, weight: regular}
motion: {durations: {base: 200}, reduced-motion: native}
---

# Mobile interface reference

This document describes the account interface implemented by `app/lib/theme/`
and `app/lib/pages/auth/`. Existing broadcast controls use separate components
and tokens under `app/lib/pages/broadcast/`. It is a source reference, not an
installation or deployment procedure.

## Composition and components

Account pages use a leading text axis, an open canvas, and a content column capped
at 440 logical pixels. A small camera-frame mark and the localized clubCast name
appear on login. Registration and verification use native back controls. The
no-clubs page centers its membership message and places logout at the bottom
leading corner.

Titles, field labels, and supporting text use the theme roles listed above.
Credential fields use tonal fills and 12-pixel corners. The OTP is a single
pasteable numeric field with tabular digits, preserving leading zeroes. Material
icons identify navigation, password visibility, and logout. Native route
transitions and control feedback provide the existing interaction motion.

## Routes and session boundaries

```text
/session                       Restoring session or displaying a retryable error.
/login                         Unauthenticated root.
/login -> /register -> /verify  Registration and email verification stack.
/verify                        Root for an authenticated, unverified account.
/clubs                         Root for a verified account; placeholder membership state.
```

`AuthGate` builds this stack from the session state. Successful authentication
replaces the unauthenticated stack. Logout removes authenticated pages. System
back follows the native stack; credential operations prevent leaving while a
request is pending. There are no tabs, sheets, or public deep-link handlers in
this account flow.

The broadcast screen is a separate immersive camera interface, not an account
route. It cannot currently be opened from `/clubs`.

## Screen behavior

| Screen | Main content | Actions | Loading and errors |
|---|---|---|---|
| Login | Club broadcasting headline, email, password | Sign in; create account | Disable submission during requests; show field/API errors inline. |
| Registration | Display name, email, password, password-length guidance | Create account; back | Validate required data and password length; show API errors inline. |
| Verification | Recipient, six-digit code, expiry explanation | Verify; resend; restart when unusable; logout for an existing session | Cooldown for resend; handle wrong, expired, and exhausted codes. |
| Account | No-clubs explanation and signed-in identity | Logout at the bottom leading corner | Preserve the page and expose retryable logout errors. |
| Session | Progress or connection/storage error | Retry on failure | Preserve stored credentials for connection failures; clear rejected sessions. |

The no-clubs screen is an interim account destination; it does not fetch membership
records. Google and password recovery actions are absent because the corresponding
API endpoints are not implemented. Interface strings are generated from
`app/lib/l10n/app_es.arb`.

## Layout and accessibility

- Backgrounds extend behind system insets; controls use `SafeArea` inside the
  Scaffold. No fixed status-bar or navigation-bar heights are assumed.
- Credential content scrolls within the keyboard-resized body. The OTP Verify
  button is a footer inside that body, remaining above the keyboard.
- Inputs use email/password/name/one-time-code keyboard and autofill hints, with
  next/done actions, outside-tap dismissal, and drag-to-dismiss scrolling.
- Registration and code entry focus the first input. Login leaves the keyboard
  closed until an input is selected.
- Text follows platform scaling without a fixed maximum. Controls have at least
  48-pixel touch targets; primary buttons have a 56-pixel minimum height.
- Password visibility has an accessible tooltip. Errors and resend feedback use
  live-region semantics. Headings expose heading semantics.
- The account flow requests no camera or microphone permission.

## Verification

Run application analysis and tests from `app/`, following
[the app guide](app/README.md#development-checks-and-source-map). Device checks cover
small viewports, landscape, enlarged text, native keyboard behavior, autofill,
assistive technology, and real secure storage. Build/test output and temporary
capture locations are not part of this interface specification.
