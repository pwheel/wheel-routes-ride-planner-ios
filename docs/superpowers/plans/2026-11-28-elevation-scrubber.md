# Elevation Profile Scrubber Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the user tap and drag along the route summary card's elevation chart and see a marker at the matching point on the map, in both map engines (GitHub #33).

**Architecture:** One value, `MapViewModel.scrubDistance: Double?` (metres along the route), is the single source of truth. The card writes it through a `DragGesture` in `chartOverlay`. Both map engines read `MapViewModel.scrubPosition`, which `Journey.position(atDistance:)` derives by walking the same cumulative per-point distances as `elevationProfile` and interpolating linearly.

**Tech Stack:** SwiftUI, Swift Charts, MapKit (`Map`/`Annotation`), MapLibreSwiftUI (`ShapeSource`/`CircleStyleLayer`), Swift Testing.

**Spec:** `docs/superpowers/specs/2026-11-28-elevation-scrubber-design.md`

## Global Constraints

- The map never pans or zooms in response to scrubbing.
- Lifting your finger leaves the line and marker in place. Only a map tap, a plan change, `clearRoute()`, `planRoute(from:to:)` or `loadJourney(_:)` clears them.
- The card's height must not change when the line appears.
- Map marker: plan colour (`color(for:)` / `uiColor(for:)`), white outline, about 14 pt diameter, drawn above the route lines and the Start/End markers.
- Haptic: one `.sensoryFeedback(.selection, …)` when the line first appears. Nothing while dragging.
- VoiceOver: the chart is one adjustable element, with steps of 5% of the route. The first adjustment with no line places it at 0.
- Swift Testing only (`import Testing`, `@Test`, `#expect`). `@Observable @MainActor` VM. `MemberImportVisibility` is on, so import every module whose members you use.
- Every `xcodebuild` call needs `-skipMacroValidation`. Test command:
  `xcodebuild test -project "Wheel Routes.xcodeproj" -scheme "Wheel Routes" -destination "platform=iOS Simulator,name=iPhone 17" -skipMacroValidation`
  To run one suite, add `-only-testing:"Wheel RoutesTests/<SuiteName>"`.
- This worktree needs the real `APIKey_dev.txt` and `ThunderforestAPIKey_dev.txt` copied in for the manual check. See CLAUDE.md → Secrets, "New-worktree gotcha".
- `docs/SPEC.md` is updated in the same commit as the UI wiring (Task 4).

## Review Focus

1. **Tapping the already-selected plan chip** must *not* clear the line, because the plan hasn't changed. Guard the `didSet` with `oldValue`. Tested in Task 2.
2. **A journey with no elevation data** (e.g. some saved routes) has no chart, so no marker may show even if `scrubDistance` is stale. Tested in Task 2 (`scrubPosition` is nil).
3. **Dragging past either end of the chart** clamps to the start or end of the route and never extrapolates off it. Tested in Task 1 (clamping) and enforced in Task 3 (clamped to `distanceDomain(for:)`).
4. **Re-planning while a line is placed** must not carry the old distance onto the new route. Tested in Task 2 (`planRoute` clears).
5. **Imperial readout** formats both parts in imperial units ("2.0 mi · 285 ft"), not a mix. Tested in Task 3.

---

### Task 1: `Journey.position(atDistance:)`

**Files:**
- Modify: `Wheel Routes/Models/Journey.swift`
- Test: `Wheel RoutesTests/Models/JourneyTests.swift`

**Interfaces:**
- Produces:
  - `struct RoutePosition: Equatable { let distanceMetres: Double; let elevationMetres: Double; let coordinate: Coordinate }`, declared next to `ElevationSample`.
  - `func position(atDistance distance: Double) -> RoutePosition?` on `Journey`.
  - `static func formattedDistance(metres: Double, metric: Bool) -> String` on `Journey`. It gives `"%.1f km"` / `"%.1f mi"`, the same format as today. The existing instance `formattedDistance(metric:)` delegates to it.

- [ ] **Step 1: Write the failing tests** in the `// MARK: - Elevation` section, using the file's existing `segment(_:elevations:distances:)` and `journey(_:)` helpers. The `segment` helper puts point *i* at longitude *i*, latitude 0.

```swift
@Test func positionExactlyAtPoint() {
    let route = journey([segment(1, elevations: [10, 20, 30], distances: [0, 100, 100])])
    #expect(route.position(atDistance: 100) == RoutePosition(distanceMetres: 100, elevationMetres: 20, coordinate: Coordinate(longitude: 1, latitude: 0)))
}

@Test func positionInterpolatesBetweenPoints() {
    let route = journey([segment(1, elevations: [10, 20], distances: [0, 100])])
    #expect(route.position(atDistance: 25) == RoutePosition(distanceMetres: 25, elevationMetres: 12.5, coordinate: Coordinate(longitude: 0.25, latitude: 0)))
}

@Test func positionClampsToRouteEnds() {
    let route = journey([segment(1, elevations: [10, 20], distances: [0, 100])])
    #expect(route.position(atDistance: -50)?.coordinate == Coordinate(longitude: 0, latitude: 0))
    #expect(route.position(atDistance: -50)?.distanceMetres == 0)
    #expect(route.position(atDistance: 500)?.coordinate == Coordinate(longitude: 1, latitude: 0))
    #expect(route.position(atDistance: 500)?.distanceMetres == 100)
}

@Test func positionAcrossSegmentBoundaryDoesNotDoubleCountSharedPoint() {
    // Segment 2's first point repeats segment 1's last. The helper restarts longitudes at 0 per
    // segment, so build segment 2 by hand to keep the geometry continuous.
    let second = Segment(number: 2, name: "Seg 2", distanceMetres: 0, timeSeconds: 0, turn: nil,
                         points: [Coordinate(longitude: 1, latitude: 0), Coordinate(longitude: 2, latitude: 0)],
                         elevations: [20, 40], pointDistances: [0, 50])
    let route = journey([segment(1, elevations: [10, 20], distances: [0, 100]), second])
    #expect(route.position(atDistance: 125) == RoutePosition(distanceMetres: 125, elevationMetres: 30, coordinate: Coordinate(longitude: 1.5, latitude: 0)))
}

@Test func positionNilWhenProfileUnavailable() {
    #expect(journey([segment(1, elevations: [10, 20], distances: [])]).position(atDistance: 0) == nil)
    #expect(journey([]).position(atDistance: 0) == nil)
}
```

- [ ] **Step 2: Run the suite and confirm the build fails** with `cannot find 'RoutePosition' in scope`.

Run: the test command with `-only-testing:"Wheel RoutesTests/JourneyTests"`.

- [ ] **Step 3: Implement `RoutePosition`, `position(atDistance:)` and the static `formattedDistance(metres:metric:)`.**

Approach:
- Return `nil` whenever `elevationProfile` is `nil`, so both share the same validity rules.
- Walk the segments the way `elevationProfile` does, building parallel arrays of cumulative distance, `Coordinate` and elevation, and skipping each later segment's index-0 point.
- Clamp `distance` to `0...last`.
- Find the first index whose cumulative distance is ≥ the clamped value. Interpolate linearly from the previous point (fraction `t`). If the two points sit at the same cumulative distance, `t = 0`.

- [ ] **Step 4: Run the suite and confirm all `JourneyTests` pass**, including the existing elevation and `formattedDistance` tests.

- [ ] **Step 5: Commit**

```bash
git add "Wheel Routes/Models/Journey.swift" "Wheel RoutesTests/Models/JourneyTests.swift"
git commit -m "feat: interpolate a route position at a distance along the journey (#33)"
```

---

### Task 2: Scrub state on `MapViewModel`

**Files:**
- Modify: `Wheel Routes/Features/Map/MapViewModel.swift`
- Test: `Wheel RoutesTests/Features/MapViewModelTests.swift`

**Interfaces:**
- Consumes: `Journey.position(atDistance:) -> RoutePosition?` (Task 1).
- Produces:
  - `var scrubDistance: Double?`, a settable stored property, with `nil` meaning no line.
  - `var scrubPosition: RoutePosition? { … }`, computed as `scrubDistance.flatMap { currentJourney?.position(atDistance: $0) }`.
  - `func dismissScrubber()`.

- [ ] **Step 1: Write the failing tests.** Add a private helper `elevatedJourney(plan: RoutePlan = .balanced) -> Journey`: one segment with two points `(0.1132, 52.2054)` and `(0.1140, 52.2060)`, `elevations: [10, 20]` and `pointDistances: [0, 100]`.

```swift
@Test func scrubPositionFollowsScrubDistance() {
    vm.loadJourney(elevatedJourney())
    vm.scrubDistance = 50
    #expect(vm.scrubPosition?.elevationMetres == 15)
}

@Test func scrubPositionNilWithoutElevationData() {
    vm.loadJourney(client.makeJourney())   // no elevations
    vm.scrubDistance = 50
    #expect(vm.scrubPosition == nil)
}

@Test func dismissScrubberClearsIt() {
    vm.loadJourney(elevatedJourney()); vm.scrubDistance = 50
    vm.dismissScrubber()
    #expect(vm.scrubDistance == nil)
}

@Test func changingPlanClearsScrub() {
    vm.loadJourney(elevatedJourney(plan: .balanced)); vm.scrubDistance = 50
    vm.selectedPlan = .quietest
    #expect(vm.scrubDistance == nil)
}

@Test func reselectingSamePlanKeepsScrub() {
    vm.loadJourney(elevatedJourney(plan: .balanced)); vm.scrubDistance = 50
    vm.selectedPlan = .balanced
    #expect(vm.scrubDistance == 50)
}

@Test func clearRouteClearsScrub() {
    vm.loadJourney(elevatedJourney()); vm.scrubDistance = 50
    vm.clearRoute()
    #expect(vm.scrubDistance == nil)
}

@Test func loadJourneyClearsScrub() {
    vm.loadJourney(elevatedJourney()); vm.scrubDistance = 50
    vm.loadJourney(elevatedJourney(plan: .balanced))
    #expect(vm.scrubDistance == nil)
}

@Test func planRouteClearsScrub() async {
    client.journeyToReturn = elevatedJourney()
    vm.loadJourney(elevatedJourney()); vm.scrubDistance = 50
    let c = CLLocationCoordinate2D(latitude: 52.2, longitude: 0.11)
    await vm.planRoute(from: c, to: c)
    #expect(vm.scrubDistance == nil)
}
```

`loadJourneyClearsScrub` reloads the *same* plan, so the `selectedPlan` `didSet` doesn't fire and `loadJourney` has to clear the value itself.

- [ ] **Step 2: Run the suite and confirm the build fails** with `value of type 'MapViewModel' has no member 'scrubDistance'`.

Run: the test command with `-only-testing:"Wheel RoutesTests/MapViewModelTests"`.

- [ ] **Step 3: Implement.**
  - Add `scrubDistance`, `scrubPosition` and `dismissScrubber()`.
  - Give `selectedPlan` a `didSet { if oldValue != selectedPlan { scrubDistance = nil } }` with a one-line comment: the legend chips write `selectedPlan` directly, so a setter method would miss them.
  - Set `scrubDistance = nil` in `clearRoute()`, `loadJourney(_:)` and at the start of `planRoute(from:to:)`.

- [ ] **Step 4: Run the suite and confirm all `MapViewModelTests` pass.**

- [ ] **Step 5: Commit**

```bash
git add "Wheel Routes/Features/Map/MapViewModel.swift" "Wheel RoutesTests/Features/MapViewModelTests.swift"
git commit -m "feat: hold elevation scrub position on MapViewModel with reset rules (#33)"
```

---

### Task 3: Scrubbable chart in `RouteSummaryView`

**Files:**
- Modify: `Wheel Routes/Features/Map/RouteSummaryView.swift`
- Test: `Wheel RoutesTests/Features/RouteSummaryViewTests.swift`

**Interfaces:**
- Consumes: `RoutePosition`, `Journey.position(atDistance:)`, `Journey.formattedDistance(metres:metric:)` and `Journey.formattedHeight(metres:metric:)` (Task 1).
- Produces:
  - `RouteSummaryView(journey: Journey, tint: Color, scrubDistance: Binding<Double?>)`, with the new parameter declared as `@Binding var scrubDistance: Double?`.
  - `static func scrubReadout(for position: RoutePosition, metric: Bool) -> String`, e.g. `"3.2 km · 87 m"`.
  - `static func scrubAccessibilityValue(for position: RoutePosition, metric: Bool) -> String`, e.g. `"3.2 kilometres, 87 metres"` or `"2.0 miles, 285 feet"`.
  - `static func adjustedScrubDistance(_ current: Double?, increment: Bool, total: Double) -> Double`.

- [ ] **Step 1: Write the failing tests.**

```swift
private func position(distance: Double, elevation: Double) -> RoutePosition {
    RoutePosition(distanceMetres: distance, elevationMetres: elevation, coordinate: Coordinate(longitude: 0, latitude: 0))
}

@Test func scrubReadoutMetric() {
    #expect(RouteSummaryView.scrubReadout(for: position(distance: 3210, elevation: 86.6), metric: true) == "3.2 km · 87 m")
}

@Test func scrubReadoutImperial() {
    #expect(RouteSummaryView.scrubReadout(for: position(distance: 3218.7, elevation: 86.9), metric: false) == "2.0 mi · 285 ft")
}

@Test func scrubAccessibilityValueInWords() {
    #expect(RouteSummaryView.scrubAccessibilityValue(for: position(distance: 3210, elevation: 86.6), metric: true) == "3.2 kilometres, 87 metres")
    #expect(RouteSummaryView.scrubAccessibilityValue(for: position(distance: 3218.7, elevation: 86.9), metric: false) == "2.0 miles, 285 feet")
}

@Test func adjustStepsFivePercentAndClamps() {
    #expect(RouteSummaryView.adjustedScrubDistance(nil, increment: true, total: 1000) == 0)
    #expect(RouteSummaryView.adjustedScrubDistance(nil, increment: false, total: 1000) == 0)
    #expect(RouteSummaryView.adjustedScrubDistance(100, increment: true, total: 1000) == 150)
    #expect(RouteSummaryView.adjustedScrubDistance(980, increment: true, total: 1000) == 1000)
    #expect(RouteSummaryView.adjustedScrubDistance(20, increment: false, total: 1000) == 0)
}
```

For the height, round the elevation to the nearest metre (`Int(elevation.rounded())`), then pass it to `formattedHeight`. The accessibility strings spell out the units: kilometres/miles, metres/feet.

- [ ] **Step 2: Run the suite and confirm the build fails** with `type 'RouteSummaryView' has no member 'scrubReadout'`.

Run: the test command with `-only-testing:"Wheel RoutesTests/RouteSummaryViewTests"`.

- [ ] **Step 3: Implement the four helpers** above, plus the binding property.

- [ ] **Step 4: Run the suite and confirm all `RouteSummaryViewTests` pass.**

- [ ] **Step 5: Wire up the chart.** This step is build-verify only, with no unit test.
  - **Gesture.** Use `.chartOverlay { proxy in GeometryReader { geo in Rectangle().fill(.clear).contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { … }) } }`.
    - Convert `value.location.x - geo[proxy.plotFrame!].origin.x` with `proxy.value(atX:as: Double.self)`.
    - Clamp the result to `Self.distanceDomain(for: profile)` and assign it to `scrubDistance`.
    - Leave `onEnded` empty, so the line stays.
  - **Marks.** When `scrubDistance` and `journey.position(atDistance:)` are both non-nil, add:
    - `RuleMark(x: .value("Scrub", position.distanceMetres))` in `.primary`, `lineWidth: 1`.
    - `PointMark` at `(distance, elevation)` in `tint`, `symbolSize` about 40.
    - The readout `Text(Self.scrubReadout(…)).font(.caption2)` with a `.regularMaterial` capsule background, as a `RuleMark` `.annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .disabled))`.
    - If the annotation clips the 60 pt frame or makes the card grow, move the readout into the chart's top-trailing corner instead. Either way the card height stays fixed (Global Constraints).
  - **Haptic.** Add `.sensoryFeedback(.selection, trigger: scrubDistance != nil) { old, new in !old && new }`.
  - **Accessibility.** Replace `.accessibilityHidden(true)` with:
    - `.accessibilityElement()` and `.accessibilityLabel("Elevation profile")`.
    - `.accessibilityValue(<scrubAccessibilityValue, or "No point selected">)`.
    - `.accessibilityAdjustableAction { direction in scrubDistance = Self.adjustedScrubDistance(scrubDistance, increment: direction == .increment, total: Self.distanceDomain(for: profile).upperBound) }`.

- [ ] **Step 6: Update the call site so the project builds.** In `MapView.swift`, the card is created as `RouteSummaryView(journey: journey, tint: color(for: journey.plan))` (~line 277). Pass `scrubDistance: $vm.scrubDistance`. If `vm` isn't already bindable in `body`, add `@Bindable var vm = vm` at the top of the relevant view builder.

Run: `xcodebuild build -project "Wheel Routes.xcodeproj" -scheme "Wheel Routes" -destination "platform=iOS Simulator,name=iPhone 17" -skipMacroValidation`
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 7: Commit**

```bash
git add "Wheel Routes/Features/Map/RouteSummaryView.swift" "Wheel RoutesTests/Features/RouteSummaryViewTests.swift" "Wheel Routes/Features/Map/MapView.swift"
git commit -m "feat: drag to scrub the elevation profile on the route summary card (#33)"
```

---

### Task 4: Map markers, map-tap dismissal, SPEC

**Files:**
- Modify: `Wheel Routes/Features/Map/MapView.swift`
- Modify: `docs/SPEC.md`

**Interfaces:**
- Consumes: `vm.scrubPosition`, `vm.dismissScrubber()` (Task 2).

- [ ] **Step 1: Add a visibility gate.** Add a computed `showsScrubMarker: Bool` to `MapView`. It's true when `vm.scrubPosition != nil`, the vertical size class isn't `.compact`, and the search field isn't focused, which are the conditions under which the chart is drawn. If `MapView` doesn't already read `verticalSizeClass`, add `@Environment(\.verticalSizeClass)`.

- [ ] **Step 2: Add the Apple marker.** In `appleMap`'s content, after the Start/End `Marker`s, add `if showsScrubMarker, let position = vm.scrubPosition, let plan = vm.currentJourney?.plan`. Inside it, `Annotation("", coordinate: position.coordinate.clCoordinate, anchor: .center)` holds a 14 pt `Circle()` filled with `color(for: plan)` and a 3 pt white stroke overlay. Add `.annotationTitles(.hidden)`.

- [ ] **Step 3: Add the OSM marker.** In `osmMap`'s content, after the `waypoint-end-symbol` layer, add `ShapeSource(identifier: "scrub-position") { MLNPointFeature(coordinate: …) }` and a `CircleStyleLayer(identifier: "scrub-position-circle", source:)` with:
  - `.radius(7)`
  - `.color(uiColor(for: plan))`
  - `.strokeColor(.white)`
  - `.strokeWidth(3)`

  Use the same `if` guard as Step 2. Check the modifier names against swiftui-dsl 0.25.0's `CircleStyleLayer` and adjust if they differ.

- [ ] **Step 4: Dismiss on map tap.** In both `.onTapGesture { isSearchFieldFocused = false }` closures (`appleMap` ~line 429, `osmMap` ~line 526), also call `vm.dismissScrubber()`.

- [ ] **Step 5: Build.** Run the Task 3 Step 6 build command. Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 6: Run the full test suite** with the test command. Expected: `** TEST SUCCEEDED **` and no failures. If a new test is missing from the output, see CLAUDE.md → stale incremental build.

- [ ] **Step 7: Manual simulator check** on the iPhone 17 simulator with the real API keys and live data. Plan a hilly route (e.g. the Bath test route), then check:
  - **Gesture:** tap and drag on the chart on an Apple style *and* an OSM style (e.g. CyclOSM). The line, readout and map marker move together, and the map doesn't pan.
  - **Lifting your finger:** the line and marker stay.
  - **Dismissal:** tapping the map clears both.
  - **Resets:** switching plan clears them. Tapping the already-selected chip keeps them. Clear removes them.
  - **Hidden chart:** rotating to landscape hides the marker, and rotating back restores the line and marker. Focusing search hides the marker.
  - **Units:** imperial units show `mi · ft`.
  - **Layout:** the card height doesn't change when the line appears. The readout stays inside the card at both ends of the chart.
  - **VoiceOver:** swiping up and down on the chart moves the line and reads the value.

  Fix anything that fails before continuing.

- [ ] **Step 8: Update `docs/SPEC.md`.**
  - **Map screen paragraph**, after the `RouteSummaryView` sentence about the chart:
    - Dragging on the chart places a persistent scrub line with a readout.
    - A plan-coloured, white-outlined marker sits at the matching route point on both engines and is hidden whenever the chart is hidden.
    - Tapping the map dismisses it. The map never pans.
    - The chart is now a VoiceOver adjustable element instead of hidden.
    - Add a design-record pointer to `docs/superpowers/specs/2026-11-28-elevation-scrubber-design.md`.
  - **ViewModel contract:**
    - `MapViewModel.scrubDistance`, `scrubPosition` and `dismissScrubber()`.
    - The reset rules: a plan change via a `didSet` guarded by `oldValue`, plus `clearRoute`, `planRoute` and `loadJourney`.
  - **Model list:** `RoutePosition`, `Journey.position(atDistance:)` (interpolated, clamped, `nil` under `elevationProfile`'s conditions) and the static `Journey.formattedDistance(metres:metric:)`.
  - **Test coverage → Known gaps:** the `RouteSummaryView` entry now covers `scrubReadout`, `scrubAccessibilityValue` and `adjustedScrubDistance` as tested. Add the scrub gesture, marks, haptic and map markers as manual-check-only.
  - **Design doc status:** set the spec's **Status** line to "Implemented (GitHub #33)".

- [ ] **Step 9: Work through `docs/REVIEW_CHECKLIST.md`, then commit.**

```bash
git add "Wheel Routes/Features/Map/MapView.swift" docs/SPEC.md docs/superpowers/specs/2026-11-28-elevation-scrubber-design.md
git commit -m "feat: show elevation scrub position on the map and dismiss on map tap (#33)"
```
