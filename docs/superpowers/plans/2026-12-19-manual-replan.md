# Manual Re-plan Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace automatic rerouting during navigation with an "Off route" banner and a Re-plan button (release step A4).

**Architecture:** `CoreDelegateProxy` returns `.doNothing` for every deviation, so Ferrostar never asks for a route by itself. `NavigationViewModel` derives `isOffRoute` from the published `NavigationState` and gains `replan()`, which sends one request through `FerrostarCore.getRoutes(initialLocation:waypoints:)` (still backed by `WheelRoutesRerouteProvider`) and starts navigation on the first route it returns. `NavigationScreen`'s top-centre banner shows "Off route" or the failure message, with a large Re-plan button.

**Tech Stack:** Swift 6, SwiftUI, Ferrostar 0.57.0 (pinned, unchanged), Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-12-app-store-release-design.md`, step A4. Coordination rules: `docs/superpowers/plans/2026-12-12-app-store-release-coordination.md`.

## Global Constraints

- One-way replacement, not a setting. No toggle.
- No routing request while off route until the rider taps Re-plan.
- One tap = one request; button disabled until it finishes.
- Failure shows the existing message `"Couldn't recalculate route"`, keeps the session running, button available again. No automatic retry.
- Guidance stays on the original route while off route; the banner clears on rejoining.
- Ferrostar stays pinned at `0.57.0`. Tests run with `-parallel-testing-enabled NO -skipMacroValidation`, after checking no other `xcodebuild test` is running.
- Keep `NavigationScreen.swift` changes contained to `statusBanner` (package 3 edits this file next).

## Review Focus

1. Session stopped (Exit) while a re-plan is in flight → the late result neither restarts navigation nor shows an error. Test: `stopDuringReplanIgnoresTheResult`.
2. Rider rejoins the route while a request is in flight → the new route is still accepted (they asked for it); no stale banner afterwards. Covered by the success path clearing the error; no extra test.
3. Second tap while the first request is in flight → ignored. Test: inside `replanSendsOneRequestAndFollowsTheNewRoute` via `MockAPIClient.onPlanJourney`.
4. `replan()` called when not off route (banner just cleared under the finger) → no request. Test: `replanDoesNothingWhileOnRoute`.
5. GPS noise flickering the off-route state → accepted; thresholds are already "pending real rides" in SPEC Known limitations.

---

### Task 1: View model — no automatic reroute, manual `replan()`

**Files:**
- Modify: `Wheel Routes/Features/Navigation/NavigationViewModel.swift`
- Modify: `Wheel Routes/Features/Navigation/WheelRoutesRerouteProvider.swift` (drop `onFailure`: failures now reach the view model directly through `getRoutes`' throw)
- Test: `Wheel RoutesTests/Features/Navigation/NavigationViewModelTests.swift`, `WheelRoutesRerouteProviderTests.swift`

**Interfaces (produces, used by Task 2):**
- `var isOffRoute: Bool { get }` — `navigationState?.currentDeviation` is `.deviation`.
- `private(set) var isReplanning: Bool`
- `func replan()` — no-op unless active, off route and not already replanning.
- Existing `rerouteErrorMessage`, `dismissRerouteError()`, `rerouteFailedMessage` kept.

- [ ] **Step 1: Replace the three automatic-reroute tests with failing manual ones**

Using the existing helpers (`ManualLocationProvider`, `send`, `farOffRoute`), two off-route fixes then `waitUntil { vm.isOffRoute }`:
- `leavingTheRouteSendsNoRequestUntilReplanIsTapped`: `#expect(client.planJourneyCalls.isEmpty)`, route geometry unchanged (first coordinate equals the original), `!vm.isReplanning`.
- `replanSendsOneRequestAndFollowsTheNewRoute`: `client.onPlanJourney` records `vm.isReplanning` and calls `vm.replan()` again; after `vm.replan()`, wait for geometry starting at `(52.2054, 0.1132)`; expect `planJourneyCalls.count == 1`, plan `.quietest`, recorded `isReplanning == true`, now `false`, no error.
- `failedReplanShowsTheErrorKeepsNavigatingAndAllowsAnotherTap`: `shouldThrow`; replan → wait error == `rerouteFailedMessage`, `navigationState != nil`, `!isReplanning`; replan again → `planJourneyCalls.count == 2`.
- `rejoiningTheRouteClearsTheOffRouteStateAndError`: failed replan, then back on High Street (two fixes) → `!isOffRoute`, error nil.
- `replanDoesNothingWhileOnRoute`: on route → `replan()` → `planJourneyCalls.isEmpty`, `!isReplanning`.
- `stopDuringReplanIgnoresTheResult`: `onPlanJourney` calls `vm.stop()`, `shouldThrow` set; wait until `!vm.isReplanning`; error nil.
- Provider tests: rename the two `reports…` tests to `rethrows…`, dropping `onFailure`.

- [ ] **Step 2: Run, expect compile failure** (`isOffRoute`, `replan`, `isReplanning` undefined).

- [ ] **Step 3: Implement**
- `CoreDelegateProxy.core(_:correctiveActionForDeviation:remainingWaypoints:)` returns `.doNothing`; drop `onRoutesLoaded` / `loadedAlternateRoutes` forwarding (empty conformance).
- `replan()`: guard; read waypoints from `navigationState?.remainingWaypoints` and location from `locationProvider.lastLocation` (fall back to the navigating state's raw user location); set `isReplanning = true`, clear error; store a `Task` that awaits `core.getRoutes`, then if still active `core.startNavigation(route: routes[0])`, else drop; on error (while active) set `rerouteErrorMessage`; finally `isReplanning = false`. `stop()` cancels the task.
- `handle(_:)`: clear the error on `.noDeviation` only (no more `isCalculatingNewRoute`).
- Update the type's doc comment.

- [ ] **Step 4: Run the navigation tests, expect pass.**

### Task 2: Banner, SPEC, verification (same commit as Task 1's behaviour change)

**Files:**
- Modify: `Wheel Routes/Features/Navigation/NavigationScreen.swift` (`statusBanner` only)
- Modify: `docs/SPEC.md` (Navigation: reroute provider, view model deviation bullet, banners; Test coverage unchanged list)
- Modify: coordination table (package 1 "Merged (#41)", package 2 "In review")

- [ ] **Step 1:** `statusBanner`: when `vm.isOffRoute` or an error is set, a capsule card with the icon + text ("Off route" / error message / "Re-planning…") and a `.borderedProminent`, `.controlSize(.large)` **Re-plan** button (min 44 pt, disabled while `isReplanning`, shows a `ProgressView` then). The error shows only inside the off-route card (in place of "Off route") and clears on rejoining, so the old tap-to-dismiss banner and "Recalculating route…" go.
- [ ] **Step 2:** Build; run the full suite with `-parallel-testing-enabled NO`; record the real result.
- [ ] **Step 3:** Simulator check: launch with `-simulateNavigation`, confirm banner hidden on route; drive a deviation (simulator location set away from the route) and confirm the banner and button appear and work.
- [ ] **Step 4:** Work through `docs/REVIEW_CHECKLIST.md`; commit code + SPEC together.
