# Mobile Operator App

Add the driver-operator experience (one person, `ROLE_OPERATOR`) to the Flutter app: assigned deliveries, the physical delivery flow and in-app notifications. No telemetry. Buyer and provider screens stay as they are.

## Objective and problem

The backend (branch `feat/operator-role-and-deliveries`) now lets a driver sign in with `ROLE_OPERATOR`, list their deliveries (`/api/operator/deliveries`), run `start` / `arrive` / `complete` / `fail`, and receive `DELIVERY_ASSIGNED` / `DELIVERY_CANCELLED` notifications. The app has no operator screens, so such a user lands on the buyer home.

## Scope and constraints

| Area | Detail |
|---|---|
| Branch | `feat/operator-app` from `main`. No commit, push or PR: the diff and proposed commits go to the user. |
| Source of truth | Backend repo (read-only): `docs/api-ledger/operator-deliveries.md`, `provider-driver-access.md`, `openapi-snapshot.json`. Files win over the task prompt; contradictions are reported. |
| TDD | Strict. Observed RED, GREEN, REFACTOR per task. Runner `flutter test`. |
| Visual system | README tokens, default/loading/empty/error states, orange primary action at the bottom, state = text + icon (never colour alone). |
| Mock | Guest preview with `?role=operator` shows the whole flow, including a cancelled delivery and a `DELIVERY_CANCELLED` notification. |
| Out of scope | Backend changes, telemetry/GPS, cancel (provider only), password change, push notifications. |

## Checklist

- [x] **T1** API layer: operator routes, `arrive`, `complete` with `receiverName`; `OperatorDelivery` model with tolerant physical state.
- [x] **T2** `ApiOperatorRepository`: list, detail, start, arrive, complete, fail; status codes mapped to typed failures.
- [x] **T3** Notifications: tolerant `type` parsing, `referenceId`, unread count.
- [x] **T4** Mock operator repository (incl. cancelled delivery and `DELIVERY_CANCELLED`) and providers (guest uses the mock).
- [x] **T5** `ROLE_OPERATOR` routing: home redirect, guards, `?role=operator` preview.
- [x] **T6** Deliveries list page (loading, empty, error, cancelled chip, read-only terminal states).
- [x] **T7** Delivery detail and actions driven by `physicalState` (start, arrive, complete form, fail); 404/409 reload and notice.
- [x] **T8** Notifications page with unread bell and deep link to the delivery.
- [x] **T9** Full verification, task evidence, diff and proposed Conventional Commits.

### Round 2 (review against the product checklist)

- [x] **T10** Alerts core: poll `/me/notifications/unread` every 60 s while the app is open, unread list for the badge, in-app notice on a new `DELIVERY_ASSIGNED`.
- [x] **T11** Operator shell: bottom bar Entregas / Alertas / Cuenta (badge on Alertas, sign-out in Cuenta) replacing the header actions; in-app notice host.
- [x] **T12** List: sections Hoy / Próximas ordered by window; filters Pendientes / En curso / Finalizadas.
- [x] **T13** Safety checklist (7 mandatory items) before `arrive`; kept in memory with its time and shown in the detail.
- [x] **T14** Incidents: fixed reasons, comment mandatory for "Otro", fail notice, `reason = "<Motivo>: <comentario>"`.
- [x] **T15** Closing rules: volume > 0 and <= requested (unit and requested visible), receiver 3..120 characters.
- [x] **T16** Re-verification, evidence, updated commits.

## Acceptance

- `flutter analyze` shows no new issues (baseline 17 pre-existing) and `flutter test` is green.
- Every task has tests written first (RED observed).
- No screen reports success without a backend (or labelled mock) call.

## Backend contract notes (verified in the backend repo)

- Cancelled delivery: `physicalState` is `CANCELLED` while the legacy `status` is `FAILED` (legacy enum has no cancelled). Only `physicalState` tells FAILED and CANCELLED apart.
- `ProviderDeliveryResource.physicalState` is a plain string in the OpenAPI snapshot (no enum), so the app parses it tolerantly.
- `complete` from `ARRIVED` runs `DELIVERING` inside the same transaction; `DELIVERING` is not expected as a stored state in the list, but the backend does allow `fail` from it.

## Progress

T1-T16 done on `feat/operator-app`; nothing committed, pushed or opened as a PR. The backend repo was only read.

### Round 2 evidence

- RED observed for T13 (missing `safety_checklist.dart`), T14 (missing `incident.dart`) and T15 (3 repository tests + 4 UI tests failing) before implementing. T10-T12 followed the same cycle.
- `flutter test`: 318 passed, 0 failed. `flutter analyze`: 17 issues, all the pre-existing baseline; 0 in operator, router, API, notification or theme files.
- `pubspec.lock` restored after each run (`git checkout pubspec.lock`).

### Decisions taken in round 2 (interpretations, to confirm)

- "Llegué: checklist de seguridad" is the primary action in STARTED. ASSIGNED keeps "Iniciar entrega" (arrive is only valid after start).
- The list has a third section "Anteriores" for finished past deliveries; overdue open deliveries go in "Hoy"; open ones without window go in "Próximas".
- Filter chips toggle; none selected shows everything.
- Incident without comment (non-"Otro") sends just `<Motivo>` (no trailing colon).
- Alerts poll while any operator screen is mounted; Dart timers pause if the OS suspends the app (no push channel). Alerts already unread at open are the baseline and are not announced.
- Checklist record lives in memory and resets when the session token changes; it is not sent to the backend.

### Proposed commits (Conventional Commits)

Ordered so each one compiles on top of the previous ones (`flutter analyze`: no new issues at any step).

1. `feat(operator): add delivery model and operator API adapters`
2. `feat(operator): add repository contract, API implementation and notification types`
3. `feat(auth): route ROLE_OPERATOR to the operator area with role guards`
4. `feat(operator): add mock repository, providers and alerts polling`
5. `feat(operator): add operator screens, safety checklist, incidents, closing rules, alerts and bottom navigation`
6. `docs(odd): add mobile-operator-app task with evidence`
