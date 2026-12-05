---
version: 2
updated: 2026-12-04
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
  - source: Material 3 text fields and navigation (inferred category reference)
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
colors: dark only; light is intentionally inaccessible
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

# clubCast access design

## App Read

Sports broadcasting utility for club volunteers, often parents, using a phone at
an event. Spanish UI, dark only. Android first; iOS mechanics prepared but not
verified on a device. Brand logo is a replaceable placeholder. No new product
assumptions are needed for this slice.

## Direction: Broadcast booth

Chosen by the user on 2026-12-04. A camera frame and the existing broadcast palette
connect access to the tool. Open space, a strong leading headline, readable labels
and quiet native navigation make the task immediate. Expression 5 allows a small
brand mark; motion 2 avoids distractions; density 4 keeps field targets comfortable.

## Visual territory and reference principles

A sports broadcast booth supplies the charcoal canvas; a camera viewfinder supplies
the login mark. The existing app, rather than an unrelated color trend, supplies
the violet family. Material supplies visible field labels, in-place feedback and
predictable back navigation. Reference principles influence behavior and hierarchy;
the existing broadcast gradients and dense landscape composition are not copied.

## Visual DNA

Composition follows the task: leading credentials, large code input, centered
membership message. Position, weight and space establish hierarchy before color.
System type keeps platform text scaling; only the code uses tabular figures. There
is no photographic hero, shadow or enclosing form card. Functional icons explain
back, password visibility and logout. Only native transitions and pressed feedback
animate. A code remains one pasteable field rather than six awkward focus targets.

## Composition system

Access pages use open canvas and a bounded 440dp column. Large screens keep the
column readable; short and landscape screens scroll. The no-clubs page centers
its one message and keeps logout at the bottom leading corner. Broadcast retains
its immersive composition. No new dashboard is introduced.

## Signature, chrome and copy

The camera-frame placeholder beside the clubCast wordmark appears on login only.
This is the signature, supported by the short sports-specific headline. Other
steps have native back controls and task titles. Spanish copy uses voseo, short
verbs, no marketing claims and no invented club information.

## Deliberately not doing

No glass, accent gradients, emoji, social buttons without working endpoints,
centered forms, enclosing cards, tab bar or onboarding slides. No identical
composition for the empty membership state and credential tasks.

## Alternatives considered

Material utility (sports membership desk × platform settings): workable but less
connected to the already established broadcasting screen.

## Nav Read

```
NAV READ
platforms: Android first-class; iOS best-effort; web none
no tabs: root session gate and a native task stack
routes:
  /restoring       root session check
  /session-error   root recovery, retry only
  /login           unauthenticated root
  /register        native push over login
  /verify          native push after registration, or unverified session root
  /clubs           verified session root, temporary no-clubs state
entry points: register from login; verify from registration or pending session
sheets: none
modals: none
full-screen groups: auth; verified account
public deep links: none in this milestone
android back: normal pop; submitting requests temporarily prevent leaving;
  pending-session root has explicit logout; authenticated root cannot reveal login
max taps: registration 1; code follows submit; clubs follows successful auth
```

## Screen inventory

| Screen | Purpose | Archetype | Focal point | Hierarchy | Primary action | Signature | Content strategy | Surface strategy | States (L/E/Err/P) | Keyboard plan | Permissions |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Login | Access club account | Focused task | Access headline, top | headline > credentials > enter > register | Sign in | Camera-frame wordmark | Explain club streaming in one line | Open canvas | L disabled submit / E blank fields / Err inline / P credentials | Email next, password done, autofill, scroll | None |
| Register | Create password account | Focused task | Account title and display name | title > name and credentials > code delivery explanation > submit | Create account | None | Visible 15–128 character policy | Open canvas | L disabled / E blank / Err validation or API / P completed | Name then email then password, autofill, scroll | None |
| Verify | Verify email | Focused task | Verification heading above code | recipient > code > confirm > resend | Verify email | None | Real recipient, deadline and cooldown | Open canvas, large input | L confirm/request / E request challenge / Err invalid or expired with restart / P code | Numeric pasteable OTP, visible submit, scroll | None |
| Clubs | Explain absent memberships | Centered single message | No clubs title | message > invitation explanation > signed-in identity | None; quiet logout bottom-leading | None | Provisional membership state; no fabricated clubs | Open canvas | L logout / E no clubs / Err logout inline / P verified identity | None, safe-area footer | None |
| Session | Restore authenticated identity | Centered single message | Restoring label or retry explanation | status > recovery | Retry on error | None | Keep credentials on network failure | Open canvas | L spinner / E signed-out route / Err retry / P authenticated route | None | None |
| Broadcast (existing) | Transmit authorized match later | Immersive | Camera | preview > live controls > secondary controls | Start/stop | Existing scoreboard | Existing implementation, no route yet | Full camera | Existing states | Existing dialogs | Camera/mic only here |

Sameness check: three archetypes across six entries. Three task steps deliberately
share an archetype because they form a single authentication task; the OTP differs
in its anchor and field treatment. Allowed/prohibited lists confirmed unchanged.

## Flow decisions

Zero onboarding slides. Breaking delayed-sign-in because club permissions and
server-supplied broadcast configuration are required by the agreed product model.
Google and password recovery are absent until backend support exists. All camera
permissions remain confined to the broadcast page. Successful verification replaces
the entire auth stack; no success alert or celebratory animation.

## Visual QA contract

One anchor, zero decorative cards, at most one filled CTA, no clipped text or
clamped text scaling. Login signature appears only on login. Code supports paste,
leading zeroes and OTP autofill. Fields and actions scroll above the IME; content
uses SafeArea inside Scaffold, never fixed system-bar offsets. Native back matches
the route inventory. The no-clubs logout sits at the bottom leading corner, clears
the authenticated stack on success, and reports failure without false success.

## Rule exceptions

Breaking automatic first-field focus on login because opening the keyboard at cold
start would obscure the brief's product identity; other task steps focus their
first available input. Breaking the global archetype repetition limit within this
single auth task for three required steps; their anchors and input emphasis differ.
Breaking A1's generic-violet concern because violet is established in the existing
broadcast controls and explicitly retained in the chosen direction.

## Change log

- 2026-12-04: Created schema 2; user selected Broadcast booth. Native auth stack,
  verification, secure session restoration and temporary no-clubs state are scope.

## Delivery QA (2026-12-04)

Mechanical checks: `flutter build apk --debug` succeeded. The existing 62 tests
plus three auth tests passed (65 total). The focused tests cover connection failure
versus 401 restoration, registration/code/session/logout, and unverified session
gating. `flutter analyze` reports only the pre-existing `glintedButton.dart`
filename info. No phone or emulator was controlled.

Navigation matches the Nav Read: `/login -> /register -> /verify`, then auth stack
replacement by `/clubs`. Startup uses the `/session` page for restoring/error states
rather than two separate page identities; this keeps retry in place. AuthGate's
page removal callbacks and NavigatorPopHandler preserve normal system back.

Layout mechanics evidence:

- R-SA1/2: `authWidgets.dart:62`, `noClubsPage.dart:34`: SafeArea inside Scaffold,
  background outside insets. No system-bar constants.
- R-TT1: `appTheme.dart`: input padding, 56dp primary minimum, 48dp text/icon
  targets; controls grow with large text.
- R-KB1/2/7: `authWidgets.dart:62`: resized body, scrollable fields, OTP footer
  inside the resized body. The first review moved Verify to this footer so a
  numeric keyboard cannot hide the only submit action.
- R-KB4/5/6: drag and explicit outside-tap keyboard dismissal; email/password
  autofill and next/done actions; one-time-code numeric input with a visible CTA.
- R-DL/NV: no new dialogs, sheets, tabs or toast notifications; native back
  controls; pending submits are protected with PopScope.
- State inventory: form loading disables actions; blank inputs remain editable;
  field/API errors are inline; successful auth replaces routes. Restore failure
  has retry. No-clubs is the intentional empty state; logout errors allow retry.

Grep output (adapted to `app/lib`, excluding generated code where appropriate):

```
magic insets: 0
non-native toast: 0
unbounded scroll children: 0
clamped text: 0
keyboard avoidance disabled: 0
emoji: 0
generic copy: 0
inline CSS hex: 0
permission requests at launch: 0
inline colors outside theme: 28 (all pre-existing broadcast files)
font sizes outside theme: 7 (all pre-existing broadcast/overlay files)
gradients: 8 (all pre-existing broadcast controls)
UI dashes: 1 (existing scoreboard score separator, not prose)
SafeArea wrapping Scaffold: 4 textual hits, all false positives:
  each is Scaffold(body:SafeArea(...)), as required
new text sizes: 12,14,16,20,32 (theme only)
```

The stack grep block and generic tells were run. Legacy broadcast styles are outside
this access slice and were left intact. The chosen violet is explicitly justified
by the existing app palette. No new gradient, hex outside tokens or font size
outside tokens was introduced.

Visual evidence: headless Flutter captures with Roboto and Material icons were
inspected at 390x844 for login, registration, verification and clubs; verification
was also captured at 320x640 with 200% text and 260px simulated IME, and 844x390
with 200% text. No render exceptions. Captures and the temporary inspection runner
live under `/tmp/clubcast-*`, not in the repository. Native IME, TalkBack, autofill,
networking and secure storage still need an actual-device check. iOS signing and
Keychain were not built on this Linux machine. A separate root-level analyzer
invocation also scanned the fork's untouched example and found its unresolved
example dependencies; application checks are run from `app/`.

| Check | Login | Register | Verify | Clubs | Session |
|---|---|---|---|---|---|
| VQ1 anchor | Leading match headline | Account title | Verification heading above code | No-clubs sentence | Restore status (from code) |
| VQ2 hierarchy | Headline > fields > action | Title > name/credentials > action | Recipient > code > action | Message > explanation > account | Status > error > retry |
| VQ3 composition | Focused task | Focused task | Focused task | Single message | Single message |
| VQ4 repetition | 0 cards, 1 filled CTA | 0 cards, 1 filled CTA | 0 cards, 1 filled CTA | 0 cards, 0 filled CTA | 0 cards, at most 1 filled CTA |
| VQ5 identity | Camera mark and match copy | Club account task | Exact account recipient | Club invitation explanation | Same account restoration |
| VQ6 domain | Transmit club matches | Reusable club access | Access to verified club account | Administrator invitation | Session before club access |
| VQ7 signature | Present | Absent as specified | Absent as specified | Absent as specified | Absent as specified |
| VQ8 competition | 1 headline | 1 headline | Code is the input anchor; title secondary | 1 message | 1 status |
| VQ9 CTA | Enter after credentials | Create after policy | Verify above IME; resend quiet | Quiet logout bottom-leading | Retry only on failure |
| VQ10 genericity | Domain mark and headline survive accent change | Shared auth grammar is deliberate | Recipient and verification task, not decoration | Product-specific club state | Quiet infrastructure state (from code) |

First viewport: login identifies club broadcasting, credentials and Enter;
registration names the account task and inputs; verification names the recipient,
code and Verify; clubs explains membership and offers logout. At large text with
the IME open, informational text scrolls while code and Verify remain reachable.

H/I anti-slop pass: no universal card container, centered credential form, gradient,
competing CTA, ornamental imagery or fabricated membership content. Auth steps
share a declared archetype; camera and no-clubs compositions differ. The final
on-device audit can use `mobile-app-studio` if that skill becomes available; it is
not installed in the current skill catalog. No device audit is claimed here.
