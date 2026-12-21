# Draggable Route Card and Home Panel Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** In portrait, make the route card collapse and the home panel minimise and expand, by drag, map tap, grabber or VoiceOver, without the map moving (GitHub #47).

**Architecture:** Pure types decide everything testable: which heights exist, where a drag ends, who owns a touch, and how outside events change the state. One generic `DraggableCard` view does the drawing, measuring and gesture for both cards, using a UIKit pan recognizer so it can settle scroll-versus-drag before either starts. `MapView` holds the two positions and sees only *settled* card frames. `RouteMapView` applies MapLibre's inset itself so it can hold the map still.

**Tech Stack:** SwiftUI, UIKit gesture recognizers (`UIGestureRecognizerRepresentable`), Swift Testing, MapKit, MapLibre (`swiftui-dsl` 0.25.0). iOS 26.5 minimum.

**Spec:** [`docs/superpowers/specs/2026-12-21-draggable-cards-design.md`](../specs/2026-12-21-draggable-cards-design.md). Read it alongside this plan. Its decisions are approved, so don't reopen them. If you find a gap, ask Paul.

## Global Constraints

- Never commit to `main`. Work in a worktree on a branch that contains the design (PR #51). Paul approves every push and PR.
- Keep swiftui-dsl at exactly `0.25.0` and Ferrostar at exactly `0.57.0`. No new packages.
- Never hand-edit `project.pbxproj` to add source files (synced folders).
- Run `pgrep -fl xcodebuild` before every build. If another session is building, wait. Every `xcodebuild` needs `-skipMacroValidation`.
- Swift Testing only. `MemberImportVisibility` is on: import every module whose members you use.
- Portrait only. In landscape (`verticalSizeClass == .compact`) both cards are fixed and scroll, exactly as today, with no grabber or card drag.
- Height caps: 55% of the map's height for route full and home usual, two-thirds for home expanded. The cap covers the whole card, grabber included.
- Lists: 3 + 3 at the usual height; up to 10 recents and 10 favourites when expanded. "See all" stays in both.
- The scrubber's `DragGesture(minimumDistance: 0)` isn't changed.
- **`MapView`'s state must not change on every frame of a drag.** swiftui-dsl removes and re-adds every map layer each time `MapView`'s body updates (`updateLayers`, marked FIXME upstream), so per-frame updates would make drags stutter.
- `docs/SPEC.md` is updated in the same commit as each change it describes.
- A new worktree has a placeholder API key. Copy the real one in, as CLAUDE.md → Secrets says. Never print or stage it.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

`TEST` below means:

```
xcodebuild test -project "Wheel Routes.xcodeproj" -scheme "Wheel Routes" -destination "platform=iOS Simulator,id=4BC79ACC-CBA4-442F-BC64-F217D861FC80" -skipMacroValidation -parallel-testing-enabled NO
```

There are two devices named iPhone 17, hence the id. For a targeted run add `-only-testing:"Wheel RoutesTests/<Suite>"`. `BUILD` is the same command with `build`.

## Review Focus

1. **The state outlives its reason.** The rider expands home, clears recents in Settings and comes back. The panel should be at the usual height, not "expanded" with nothing more to show. Pinned in Task 1 (`reconcileDropsPositionsThatNoLongerExist`).
2. **Dragging one way, then flicking back.** The flick wins, so the card doesn't move the way the finger first went. Pinned in Task 1 (`flickBackCancelsTheDrag`).
3. **Recenter while the route card is up.** `isLoading` is also true during a Recenter fix. The card must still collapse then. Pinned in Task 1 (`canCollapseDuringARecenterFix`).
4. **Collapsing while the route-fit animation is still running.** The route must still end up framed. No unit test can reach it: Task 4, check 6.
5. **A drag that starts on a button or trip row.** It moves the card and doesn't also press the button. No unit test can reach it: Task 3, check 4, and Task 5, check 4.

## How the design's open points are settled

| Left to the builder | Approach | Settled by |
|---|---|---|
| Thresholds and feel | Named constants in `CardDragRule`, with starting values. Tests are written against the constants, so tuning doesn't break them. | Task 3 checks 2–3, Task 5 check 2; final values go in the SPEC |
| Scroll/drag hand-over | A `UIPanGestureRecognizer` whose delegate asks a pure function who owns the touch before it begins. The scroll view's pan waits for ours to fail. Ownership is decided once per touch: grow the card, then a new swipe scrolls. | Task 1 tests, Task 5 check 5 |
| Full card's height while collapsed | Lay out every form that isn't showing, hidden, and measure it. The height is always for the current journey, never a remembered one. | Task 4 check 4 |
| Keeping MapLibre still | Read a fixed screen point's coordinate, apply the inset, measure how far that coordinate moved, and re-centre by the difference, all in one update. Assumes nothing about how MapLibre re-centres. | Task 4 checks 1–2 |
| Keeping the Apple home map still | Measure first, then try the fixes in order. | Task 5 step 4 |

It ships as one PR, with the tasks in the order below. The map still jumps on collapse between Tasks 3 and 4.

## File Structure

| File | Responsibility |
|---|---|
| Create `Wheel Routes/Features/Map/CardPosition.swift` | `CardPosition` protocol, `RouteCardPosition`, `HomePanelPosition`, `CardStep`, `CardMoves`, `BottomCards` |
| Create `Wheel Routes/Features/Map/CardDragRule.swift` | `CardDragRule` and `CardLayout`: pure drag and layout maths |
| Create `Wheel Routes/Features/Map/DraggableCard.swift` | The shared card view, grabber and pan recognizer |
| Create `Wheel Routes/Features/Map/MapInsetChange.swift` | How a MapLibre inset change is applied |
| Modify `MapView.swift`, `RouteMapView.swift`, `MapViewModel.swift`, `RouteSummaryView.swift` (chart frame only) | Wiring |
| Modify `RouteCard.swift`, `HomePanel.swift`, `RecentTripsViewModel.swift`, `SavedRoutesViewModel.swift` | Card forms and list lengths |
| Tests in `Wheel RoutesTests/Features/` | `CardPositionTests`, `CardDragRuleTests`, `MapInsetChangeTests`, plus additions to existing suites |

---

### Task 1: Card positions and drag rules

**Files:**
- Create: `CardPosition.swift`, `CardDragRule.swift` (paths above)
- Modify: `Wheel Routes/Features/Map/MapViewModel.swift`
- Test: create `CardPositionTests.swift`, `CardDragRuleTests.swift`; extend `MapViewModelTests.swift`
- Modify: `docs/SPEC.md` (`MapViewModel` bullets: `canCollapseRouteCard`; Test coverage: the two new suites)

**Interfaces — produces:**

```swift
enum CardStep { case grow, shrink }

struct CardMoves: Equatable {
    let canGrow: Bool
    let canShrink: Bool
    /// What tapping the grabber does: grow if it can, else shrink, else nothing.
    var grabberStep: CardStep? { get }
}

/// `allCases` runs from smallest to largest.
protocol CardPosition: CaseIterable, Hashable {
    static var shrinkName: String { get }   // VoiceOver action; growing is always "Expand"
    var stateName: String { get }           // "collapsed", "full", …
}
extension CardPosition {
    /// A move exists when the neighbouring case is in `reachable`.
    func moves(within reachable: [Self]) -> CardMoves
    /// The neighbouring case, or `self` at either end.
    func applying(_ step: CardStep) -> Self
}
enum RouteCardPosition: CardPosition { case collapsed, full        // shrinkName "Collapse"
    static func reachable(canCollapse: Bool) -> [Self] }
enum HomePanelPosition: CardPosition { case minimised, usual, expanded   // shrinkName "Minimise"
    static func reachable(canExpand: Bool) -> [Self] }

/// Both cards' positions and how events outside the card change them.
struct BottomCards: Equatable {
    var route: RouteCardPosition = .full
    var home: HomePanelPosition = .usual
    mutating func mapTapped(onRouteScreen: Bool, canCollapse: Bool)
    mutating func newTrip()        // route → .full
    mutating func wentHome()       // home → .usual
    /// Leaves a position that is no longer reachable: route → .full, home .expanded → .usual.
    mutating func reconcile(canCollapse: Bool, canExpand: Bool)
}

enum CardDragRule {
    static let stepDistance: CGFloat = 50          // starting value, tuned in Task 3
    static let projectionTime: CGFloat = 0.2       // seconds of release velocity added on
    static let rubberBandLimit: CGFloat = 60       // the most a card stretches past its range
    /// Translation and velocity are vertical, positive downwards, as UIKit reports them.
    static func step(translation: CGFloat, velocity: CGFloat, moves: CardMoves) -> CardStep?
    static func liveHeight(settled: CGFloat, translation: CGFloat, range: ClosedRange<CGFloat>) -> CGFloat
    /// Whether the card, not its content, takes a drag that is about to begin.
    static func cardTakesDrag(velocity: CGPoint, startsOnExcludedArea: Bool, contentOverflows: Bool,
                              isScrolledToTop: Bool, canGrow: Bool) -> Bool
}

/// Settled card frames in global coordinates.
struct CardLayout<Position: CardPosition>: Equatable {
    let settled: CGRect
    let frames: [Position: CGRect]
    /// `nil` until every position's content has been measured. `edge` gives the card's x, width
    /// and bottom (`maxY`). Height = min(content + grabberHeight, cap).
    init?(position: Position, contentHeights: [Position: CGFloat], grabberHeight: CGFloat,
          cap: (Position) -> CGFloat, edge: CGRect)
}

// MapViewModel
var canCollapseRouteCard: Bool { get }
```

`step` compares one number, `translation + velocity * projectionTime`, with `±stepDistance`. That covers slow drags (velocity near 0) and short flicks alike, and lets a flick back cancel a drag. It returns at most one step.

`liveHeight` is `settled - translation` inside `range`. Beyond an end by `x`, it's that end plus or minus `limit * x / (x + limit)`.

`canCollapseRouteCard` is `currentJourney != nil && !needsStartChoice && (!isLoading || isFetchingFix)`. `isFetchingFix` is a new private flag, true only during `currentLocationFix()` (Recenter and the navigation check). Without it, `isLoading` would block collapsing during a Recenter. An old journey stays in `routeOptions` while a changed trip re-plans, so `currentJourney` alone isn't enough.

- [ ] **Step 1: Write the failing tests.**

`CardPositionTests`:
```swift
@Test func routeCardMoves() {
    let all = RouteCardPosition.reachable(canCollapse: true)
    #expect(RouteCardPosition.full.moves(within: all) == CardMoves(canGrow: false, canShrink: true))
    #expect(RouteCardPosition.collapsed.moves(within: all) == CardMoves(canGrow: true, canShrink: false))
    #expect(RouteCardPosition.full.moves(within: RouteCardPosition.reachable(canCollapse: false))
            == CardMoves(canGrow: false, canShrink: false))
}
@Test func homePanelMoves() {
    let all = HomePanelPosition.reachable(canExpand: true)
    #expect(HomePanelPosition.minimised.moves(within: all) == CardMoves(canGrow: true, canShrink: false))
    #expect(HomePanelPosition.usual.moves(within: all) == CardMoves(canGrow: true, canShrink: true))
    #expect(HomePanelPosition.expanded.moves(within: all) == CardMoves(canGrow: false, canShrink: true))
    #expect(HomePanelPosition.usual.moves(within: HomePanelPosition.reachable(canExpand: false))
            == CardMoves(canGrow: false, canShrink: true))
}
@Test func stepsMoveOnePositionAtATime() {
    #expect(HomePanelPosition.minimised.applying(.grow) == .usual)
    #expect(HomePanelPosition.usual.applying(.grow) == .expanded)
    #expect(HomePanelPosition.expanded.applying(.shrink) == .usual)
    #expect(HomePanelPosition.usual.applying(.shrink) == .minimised)
    #expect(RouteCardPosition.full.applying(.shrink) == .collapsed)
    #expect(RouteCardPosition.collapsed.applying(.grow) == .full)
}
@Test func grabberGrowsIfItCanElseShrinks() {
    #expect(CardMoves(canGrow: true, canShrink: true).grabberStep == .grow)
    #expect(CardMoves(canGrow: false, canShrink: true).grabberStep == .shrink)
    #expect(CardMoves(canGrow: false, canShrink: false).grabberStep == nil)
}
@Test func mapTapCollapsesOnlyTheCardOnScreen() {
    var cards = BottomCards(route: .full, home: .expanded)
    cards.mapTapped(onRouteScreen: true, canCollapse: true)
    #expect(cards == BottomCards(route: .collapsed, home: .expanded))
    cards.mapTapped(onRouteScreen: false, canCollapse: false)
    #expect(cards == BottomCards(route: .collapsed, home: .minimised))
}
@Test func mapTapLeavesARouteCardThatCannotCollapse() {
    var cards = BottomCards()
    cards.mapTapped(onRouteScreen: true, canCollapse: false)
    #expect(cards.route == .full)
}
@Test func newTripOpensFullAndBackLandsOnUsual() {
    var cards = BottomCards(route: .collapsed, home: .minimised)
    cards.newTrip()
    #expect(cards == BottomCards(route: .full, home: .minimised))
    cards.wentHome()
    #expect(cards == BottomCards(route: .full, home: .usual))
}
@Test func reconcileDropsPositionsThatNoLongerExist() {
    var cards = BottomCards(route: .collapsed, home: .expanded)
    cards.reconcile(canCollapse: true, canExpand: true)
    #expect(cards == BottomCards(route: .collapsed, home: .expanded))
    cards.reconcile(canCollapse: false, canExpand: false)
    #expect(cards == BottomCards(route: .full, home: .usual))
    cards.home = .minimised
    cards.reconcile(canCollapse: false, canExpand: false)
    #expect(cards.home == .minimised)
}
```

`CardDragRuleTests` (`d = CardDragRule.stepDistance`, `both = CardMoves(canGrow: true, canShrink: true)`):
```swift
@Test func slowDragPastTheDistanceSteps() {
    #expect(CardDragRule.step(translation: -d, velocity: 0, moves: both) == .grow)
    #expect(CardDragRule.step(translation: d, velocity: 0, moves: both) == .shrink)
}
@Test func slowDragShortOfTheDistanceStays() {
    #expect(CardDragRule.step(translation: -(d - 1), velocity: 0, moves: both) == nil)
    #expect(CardDragRule.step(translation: d - 1, velocity: 0, moves: both) == nil)
}
@Test func shortFlickSteps() {
    let flick = d / CardDragRule.projectionTime
    #expect(CardDragRule.step(translation: -5, velocity: -flick, moves: both) == .grow)
    #expect(CardDragRule.step(translation: 5, velocity: flick, moves: both) == .shrink)
}
@Test func flickBackCancelsTheDrag() {
    #expect(CardDragRule.step(translation: 2 * d, velocity: -2 * d / CardDragRule.projectionTime, moves: both) == nil)
}
@Test func missingMovesStay() {
    let none = CardMoves(canGrow: false, canShrink: false)
    #expect(CardDragRule.step(translation: -10 * d, velocity: -5000, moves: none) == nil)
    #expect(CardDragRule.step(translation: 10 * d, velocity: 5000, moves: none) == nil)
}
@Test func liveHeightFollowsTheFingerInRange() {
    #expect(CardDragRule.liveHeight(settled: 300, translation: 80, range: 100...400) == 220)
    #expect(CardDragRule.liveHeight(settled: 300, translation: -80, range: 100...400) == 380)
}
@Test func liveHeightRubberBandsPastTheRange() {
    let limit = CardDragRule.rubberBandLimit
    let near = CardDragRule.liveHeight(settled: 300, translation: -110, range: 100...400)
    let far = CardDragRule.liveHeight(settled: 300, translation: -2000, range: 100...400)
    #expect(near > 400 && near < 410)
    #expect(far > near && far < 400 + limit)
    let low = CardDragRule.liveHeight(settled: 300, translation: 2000, range: 100...400)
    #expect(low < 100 && low > 100 - limit)
}
```
`cardTakesDrag`, as one parameterised test, `whoOwnsTheDrag`, over this table:

| Velocity (x, y) | On chart | Overflows | At top | Can grow | Card takes it |
|---|---|---|---|---|---|
| (0, 100) | no | no | yes | no | yes |
| (100, 40) (sideways) | no | no | yes | yes | no |
| (0, 100) | **yes** | no | yes | yes | no |
| (0, 100) | no | yes | yes | no | yes |
| (0, 100) | no | yes | **no** | yes | no |
| (0, −100) | no | yes | yes | yes | yes |
| (0, −100) | no | yes | yes | **no** | no |
| (0, −100) | no | no | yes | no | yes (it rubber-bands) |

`CardLayout`:
```swift
@Test func layoutSharesABottomEdgeAndAppliesCaps() throws {
    let layout = try #require(CardLayout<RouteCardPosition>(
        position: .collapsed, contentHeights: [.collapsed: 100, .full: 900], grabberHeight: 20,
        cap: { $0 == .full ? 480 : .infinity }, edge: CGRect(x: 0, y: 700, width: 402, height: 140)))
    #expect(layout.settled == CGRect(x: 0, y: 720, width: 402, height: 120))
    #expect(layout.frames[.full] == CGRect(x: 0, y: 360, width: 402, height: 480))
}
@Test func layoutWaitsForEveryMeasurement()   // [.collapsed: 100] only → nil
```

`MapViewModelTests`, using the existing `makeTripVM()`, `cafe`, `onPlanJourney` and `onCurrentLocation`:
- `canCollapseOnlyWithAJourney`: false before a trip, true after `planTrip`, false after `clearRoute()`.
- `cannotCollapseWhileReplanning`: plan once, then set `onPlanJourney` to record `vm.canCollapseRouteCard` and call `changeDestination`. Every recorded value is false, and it's true afterwards.
- `cannotCollapseWhileStartNeeded`: false after a denied `planTrip`.
- `cannotCollapseWhenEveryPlanFails`: false.
- `canCollapseDuringARecenterFix`: plan once, then record it from `onCurrentLocation` during `centerOnCurrentLocation()`. The recorded value is true, and it's still true after a fix that throws.

- [ ] **Step 2:** Run `TEST` for the three suites. Expected: compile failure, because the new types don't exist.
- [ ] **Step 3:** Implement the three source files to the signatures above. `isFetchingFix` resets on every path out of `currentLocationFix()` (use `defer`).
- [ ] **Step 4:** Run the three suites, then the full `TEST`. Expected: all pass.
- [ ] **Step 5:** Update the SPEC and commit: `feat: card positions and drag rules for draggable cards (#47)`.

### Task 2: Expanded home lists

**Files:**
- Modify: `RecentTripsViewModel.swift`, `SavedRoutesViewModel.swift`, `HomePanel.swift:109-125` (call sites only)
- Test: `RecentTripsViewModelTests.swift`, `SavedRoutesViewModelTests.swift`
- Modify: `docs/SPEC.md` (Persistence and Saved Routes: the new members)

**Interfaces — produces** (these replace the `homeTrips` and `homeRoutes` properties):
- `RecentTripsViewModel`: `func homeTrips(expanded: Bool) -> [RecentTrip]` (3, or all of them, already capped at `RecentTrip.limit`) and `var hasMoreThanUsual: Bool` (more than 3).
- `SavedRoutesViewModel`: `static let homeCount = 3`, `static let expandedHomeCount = 10`, `func homeRoutes(expanded: Bool) -> [SavedRoute]`, `var hasMoreThanUsual: Bool`.

- [ ] **Step 1: Write the failing tests.** In `keepsOnlyNewest10`, change the two `homeTrips` lines to `homeTrips(expanded: false)`. Rename `homeRoutesIsFirstThree` to `homeRoutesUsualAndExpanded`. Add:
```swift
@Test func homeTripsExpandedShowsAll() {   // record 12 distinct trips
    #expect(vm.homeTrips(expanded: true).count == 10)
    #expect(vm.homeTrips(expanded: true).first?.destination.name == "P11")
}
@Test func hasMoreThanUsualNeedsAFourthTrip()   // 3 trips → false; a 4th → true; clearAll() → false

@Test func homeRoutesUsualAndExpanded() throws {   // save r1…r12, then load
    #expect(vm.homeRoutes(expanded: false).map(\.name) == ["r12", "r11", "r10"])
    #expect(vm.homeRoutes(expanded: true).count == 10)
    #expect(vm.homeRoutes(expanded: true).last?.name == "r3")
}
@Test func hasMoreThanUsualNeedsAFourthFavourite()   // 3 → false; 4 → true
```
- [ ] **Step 2:** Run both suites. Expected: compile failure.
- [ ] **Step 3:** Implement. `HomePanel` passes `expanded: false` for now.
- [ ] **Step 4:** Run the full `TEST`. Expected: all pass.
- [ ] **Step 5:** Update the SPEC and commit: `feat: expanded home list lengths (#47)`.

### Task 3: The shared card, on the route screen

Build-verify plus simulator checks: this is gesture, layout and animation.

**Files:**
- Create: `Wheel Routes/Features/Map/DraggableCard.swift`
- Modify: `RouteCard.swift`, `RouteSummaryView.swift` (report the chart's frame), `MapView.swift`
- Modify: `docs/SPEC.md` (Layout, Route card, Elevation scrubber's gate, Test coverage → Known gaps)

**Interfaces:**
- Consumes: Task 1.
- Produces:
```swift
struct DraggableCard<Position: CardPosition, Content: View>: View {
    let name: String                               // "Route details", "Home panel"
    let position: Position
    let reachable: [Position]
    /// Draw the next larger form while the finger pulls the card up into it.
    let revealsLargerContent: Bool
    let heightCap: (Position) -> CGFloat
    let onStep: (CardStep) -> Void
    let onLayoutChange: (CardLayout<Position>) -> Void
    @ViewBuilder let content: (Position) -> Content
}
/// Global frames of areas that keep their own touches (the elevation chart).
struct CardDragExclusionKey: PreferenceKey   // Value = [CGRect], default [], reduce appends
// RouteCard gains `let position: RouteCardPosition`
// MapView gains: @State cards = BottomCards(); @State routeFullCardFrame = CGRect.zero
```

**How `DraggableCard` works:**
- **Structure:** a 20 pt grabber row above a `ScrollView` of `content(displayed)`. Move `bottomCard`'s background, shadow, clip and `.scrollBounceBehavior(.basedOnSize)` across unchanged, with their comments. Use one `content(...)` call so the content's identity, and any open favourite alert, survives a position change.
- **Measuring:** the visible content reports its height. Every *other* position's content sits in a `.background`, `.fixedSize(horizontal: false, vertical: true)` and `.hidden()`, so it takes no touches and isn't in the accessibility tree, and reports its height too. Store them in one `[Position: CGFloat]` and build `CardLayout` from it. Report with `.onChange(of: layout, initial: true)`. The layout uses settled heights only, so a drag never changes it.
- **Card edge:** measure the card's global `minX`, `width` and `maxY` only, never its moving `minY`.
- **Height:** `liveHeight` while dragging, otherwise the settled height. The range runs from the smallest to the largest reachable height. The drag translation is `@State` inside the card. Animate with `.animation(isDragging || reduceMotion ? nil : .snappy, value: height)` on the card. Don't wrap `onStep` in `withAnimation`: that would leak the animation into the map's inputs.
- **Displayed content:** the current position's. With `revealsLargerContent`, while dragging up, it's the smallest reachable position at least as tall as the live height. The route card passes `false`, because its collapsed form isn't the top of its full form and swapping mid-drag would jump.
- **Pan:** a `UIGestureRecognizerRepresentable` around `UIPanGestureRecognizer`, with its coordinator as delegate. Read translation and velocity in window coordinates (`in: nil`), because the card itself moves. `shouldBegin` calls `CardDragRule.cardTakesDrag`, with "starts on excluded area" tested against the preference's rects at the touch-down point. `shouldBeRequiredToFailBy` returns `true` for a `UIScrollView`'s pan. On `.ended` call `CardDragRule.step`; on `.cancelled` go back to the settled height.
- **Exclusions:** read the preference from the visible content only, so a hidden copy's chart can't block touches.
- **Scroll position:** `onScrollGeometryChange` gives "at top" and "overflows". Scroll to the top whenever `position` changes, or a minimised card could show scrolled-away content.
- **Grabber:** a `Button`, 36 × 5 pt capsule in `.tertiary`, hit area the full width of its row. It calls `onStep(moves.grabberStep)`, and is disabled when that's nil. Label: `"\(name), \(position.stateName)"`. Hint: "Expands the card" or "Collapses the card" ("Minimises the panel" on home). Custom actions "Expand" and `Position.shrinkName`, each only when that move exists.

**Wiring in `MapView`:**
- `RouteCard` in `.collapsed` draws only the legend and the action row. `RouteSummaryView` adds `CardDragExclusionKey` with its chart's global frame, outside the existing gesture.
- `bottomCard` becomes: landscape → today's fixed card, unchanged, always `.full`, which writes its live frame to both `bottomOverlayFrame` and `routeFullCardFrame`. Portrait with a trip → `DraggableCard<RouteCardPosition>`, whose `onLayoutChange` sets `bottomOverlayFrame = layout.settled` and `routeFullCardFrame = layout.frames[.full]`. Portrait without a trip → today's fixed card until Task 5.
- Replace `cardContentHeight > 0` in `overlayInset` and `launchCenterFix` with `!bottomOverlayFrame.isEmpty`, and `summaryCardHeight` with `bottomOverlayFrame.height`. `bottomOverlayFrame` stays the settled frame, which #48 will need.
- `controlsFrame` now moves with the card. Only its x extent is used, so record it with `y: 0` and it won't change on every frame.
- Map tap: `vm.dismissScrubber()`, then in portrait only `cards.mapTapped(onRouteScreen: vm.hasTrip, canCollapse: vm.canCollapseRouteCard)`. In landscape a tap leaves the stored positions alone.
- Call `cards.newTrip()` in `startTrip(to:from:)`, in `loadFavourite`, and in `handle(_:for:)` for `changeStart` and `changeDestination`. Call `cards.wentHome()` beside `vm.clearRoute()` in the Back button.
- `.onChange(of: vm.canCollapseRouteCard)` calls `cards.reconcile(canCollapse:canExpand: true)`. This also covers the ✕ on the Start row, which re-plans from inside `RouteCard`.
- `scrubMarker`'s guard gains `cards.route == .full`.

- [ ] **Step 1:** Implement. Run `BUILD`. Expected: `** BUILD SUCCEEDED **`.
- [ ] **Step 2:** Run the full `TEST`. Expected: all pass.
- [ ] **Step 3: Simulator checks** on CyclOSM, portrait, with a planned route:
  1. Map tap, pull down and grabber each collapse the card to legend + heart/Start. Drag up and grabber restore it. The map tap also clears the scrub line and marker.
  2. **Thresholds:** make ten slow drags of about half the card's height and ten short flicks each way. All 40 must step. Ten accidental nudges of about 20 pt must all spring back. If not, change `stepDistance` or `projectionTime` and repeat.
  3. **Feel:** the card's edge stays under the finger and doesn't wobble, and rubber-banding is visible but short. Tune `rubberBandLimit` and the spring if not.
  4. A vertical drag that starts on Start, the heart, the Start row or a legend chip moves the card and doesn't trigger the button. Taps still work.
  5. Drags that start on the chart, sideways or vertical, scrub and never move the card. Tap-to-place still works.
  6. At the largest text size (`xcrun simctl ui <id> content_size accessibility-extra-extra-extra-large`) the legend still scrolls sideways.
  7. While routes load, after a planning error and at "Choose a start" (`xcrun simctl privacy <id> revoke location <bundle id>`), no route collapses the card, and a pull down rubber-bands.
  8. Put a temporary `let _ = Self._printChanges()` in `MapView.body`. A drag prints nothing until release. Remove it.

  If the recognizer can't be made to win or yield to the SwiftUI scroll view, fall back to `.simultaneousGesture(DragGesture)` with `.scrollDisabled` driven by the same `cardTakesDrag`. Note the change in the SPEC, and rerun checks 2–6.
- [ ] **Step 4:** Update the SPEC (including the tuned constants) and commit: `feat: draggable route card (#47)`.

### Task 4: Hold the MapLibre map still, and frame for the full card

**Files:**
- Create: `Wheel Routes/Features/Map/MapInsetChange.swift`; test `MapInsetChangeTests.swift`
- Modify: `RouteMapView.swift` (`osmMap`), `MapView.swift` (`RouteFitLayout`, `frameRoute`, the fit task); test `RouteFramingTests.swift`
- Modify: `docs/SPEC.md` (Content insets, Route framing, Test coverage, and the Known limitations line about the map shifting)

**Interfaces — produces:**
```swift
enum MapInsetChange: Equatable {
    case none        // same inset
    case follow      // tracking the user: animate, so the dot glides to the new clear area
    case holdStill   // only the bottom changed, from one measured card to another
    case plain       // anything else, as today: first measurement, rotation
    init(from old: UIEdgeInsets, to new: UIEdgeInsets, isTracking: Bool)
}
// RouteMapView gains: var onCenterMovedByInset: (CLLocationCoordinate2D) -> Void
```

- [ ] **Step 1: Write the failing tests.** `MapInsetChangeTests`, with `bottom(_:)` building an inset with only a bottom edge:
```swift
#expect(MapInsetChange(from: bottom(400), to: bottom(400), isTracking: true) == .none)
#expect(MapInsetChange(from: bottom(400), to: bottom(150), isTracking: true) == .follow)
#expect(MapInsetChange(from: bottom(400), to: bottom(150), isTracking: false) == .holdStill)
#expect(MapInsetChange(from: .zero, to: bottom(400), isTracking: false) == .plain)
#expect(MapInsetChange(from: bottom(400), to: UIEdgeInsets(top: 0, left: 440, bottom: 0, right: 0), isTracking: false) == .plain)
```
`RouteFramingTests.fullCardFramingWithACollapsedInset`: frame with the full card's obstruction (bottom 280), discount a collapsed inset (bottom 120), and expect `padding.bottom + 120 == 280 + RouteFraming.margin`. This one passes already. It pins the arithmetic the fit now relies on.
- [ ] **Step 2:** Run both suites. Expected: compile failure for `MapInsetChange`.
- [ ] **Step 3:** Implement `MapInsetChange`. Run. Expected: PASS.
- [ ] **Step 4: Apply the inset in `osmMap`.** Drop the `.mapContentInset` modifier: it sets the inset before our code can read where the map was. Instead:
  - Build the controller through `MapView(makeViewController:styleURL:camera:)`, setting `automaticallyAdjustsContentInset = false` and the current inset before returning it, so a style switch mounts with the right inset.
  - In the existing `.unsafeMapViewControllerModifier`, once the view has a non-zero frame, switch on `MapInsetChange(from: mapView.contentInset, to: mapContentInset, isTracking: mapView.userTrackingMode != .none)`:
    - `.none`: nothing. `.plain`: set `contentInset`. `.follow`: `setContentInset(_:animated: true, completionHandler: nil)`.
    - `.holdStill`:
```swift
let anchor = CGPoint(x: mapView.bounds.midX, y: mapView.bounds.midY)
let coordinate = mapView.convert(anchor, toCoordinateFrom: mapView)
mapView.contentInset = newInset
let moved = mapView.convert(coordinate, toPointTo: mapView)
let center = mapView.convert(mapView.centerCoordinate, toPointTo: mapView)
let held = mapView.convert(CGPoint(x: center.x + moved.x - anchor.x, y: center.y + moved.y - anchor.y),
                           toCoordinateFrom: mapView)
mapView.setCenter(held, animated: false)
```
    then report `held` through `onCenterMovedByInset` in a `Task`, because state can't change during a view update.
  - In `MapView`, that callback rewrites `mapLibreCamera` with the new centre **only when it's `.centered`**, keeping its zoom, pitch, pitch range and direction. Otherwise Reset to north would jump back to the old centre. Skip it while `trackingStartTask` is waiting, or it would cancel the start of tracking. Set `trackingStartTask` to `nil` when it finishes so this can be checked.
- [ ] **Step 5: Frame for the full card.**
  - In `RouteFitLayout`, replace `bottomOverlayFrame` with `fullCardFrame: CGRect` (from `routeFullCardFrame`) and add `routeKey: String` (from `routeFitKey`). A card state change then can't restart a fit, and a plan switch during a fit always gets its own.
  - `frameRoute` pads for `fullCardFrame` and discounts `mapLibreContentInset`, read when it runs, so it's the inset actually applied.
  - After `frameRoute`, the fit task remembers the inset and camera it used and waits 500 ms (`UserTrackingCamera.settleDelay`, longer than MapLibre's 0.3 s animation) before clearing `isRouteFitPending`. If the inset changed meanwhile and `mapLibreCamera` is still the one it wrote, it calls `frameRoute` again. Otherwise `.holdStill` could freeze a fit halfway.
- [ ] **Step 6:** `BUILD`, then the full `TEST`. Expected: all pass.
- [ ] **Step 7: Simulator checks** on CyclOSM and OSM Standard:
  1. Take `xcrun simctl io <id> screenshot` before and after collapse and expand. Compare the map between the status bar and the full card's top: nothing moves by more than 1 pt. Also check it zoomed, rotated and pitched.
  2. Repeat straight after a route fit, before any gesture, and after a pan.
  3. Rotate the map, collapse the card, then tap the compass. It turns north about the same centre.
  4. While collapsed, switch between all three plans, then expand. The route is clear of the full card each time.
  5. With a simulated location (`xcrun simctl location <id> set 52.2053,0.1218`), Recenter, then collapse and expand. The dot glides to the middle of the clear area and keeps following. Collapse again within half a second of tapping Recenter: tracking still starts.
  6. Collapse the card the moment routes arrive, and again as the fit starts. The route ends up framed for the full card.
  7. Attribution is visible and opens at both heights.
  8. On Apple Standard, checks 1, 4 and 6. The route screen has no Apple padding, so the map should already stay still.

  If check 1 fails, log `moved` and `anchor` before trying anything else. If `setCenter` can't hold it, try `setCamera(_:animated: false)` with the same centre.
- [ ] **Step 8:** Update the SPEC and commit: `feat: keep the map still when the card moves, and frame for the full card (#47)`.

### Task 5: The home panel

Build-verify plus simulator checks.

**Files:**
- Modify: `HomePanel.swift`, `MapView.swift`, `RouteMapView.swift` (Apple path, if step 4 needs it)
- Modify: `docs/SPEC.md` (Layout, Content insets, Home panel), `docs/superpowers/specs/2026-12-19-home-screen-favourites-recents-design.md` (pointer)

**Interfaces:**
- Consumes: Tasks 1–3. `HomePanel` gains `let position: HomePanelPosition`.

- [ ] **Step 1: Implement.**
  - `HomePanel`: `.minimised` draws only "Where to?". `.usual` is today's panel. `.expanded` passes `expanded: true` to both lists.
  - `MapView`: portrait without a trip uses `DraggableCard<HomePanelPosition>` named "Home panel", with `revealsLargerContent: true` and caps of 55% (usual), two-thirds (expanded) and none (minimised). `onLayoutChange` sets `bottomOverlayFrame`. Landscape keeps the fixed card at `.usual`.
  - `canExpandHome = recents.hasMoreThanUsual || favourites.hasMoreThanUsual`. Pass it to `reachable`, and to `reconcile` in place of Task 3's `true`. Also reconcile on `.onChange(of: canExpandHome)`.
- [ ] **Step 2:** `BUILD`, then the full `TEST`. Expected: all pass.
- [ ] **Step 3: Simulator checks** on CyclOSM and OSM Standard, with more than 3 recents and more than 3 favourites:
  1. Map tap minimises from usual and from expanded. "Where to?" opens search at every height.
  2. Flick up from minimised → usual → expanded; pull down goes back one step each time. Repeat Task 3's threshold counts here. If one card needs different values from the other, prefer values that suit both: they should feel the same.
  3. Expanded is at most two-thirds of the screen and shows up to 10 + 10.
  4. A drag that starts on a trip row or shortcut moves the panel without planning a trip. Long-pressing Home still opens its menu.
  5. **Hand-over**, expanded with long lists, then usual and expanded at the largest text size: a pull down with the content at its top moves the panel; scrolled down, it scrolls. A push up grows the panel if it can, and scrolls if it can't. Every row can be reached.
  6. With 3 or fewer of each, a flick up rubber-bands and the grabber minimises. Expand, then Settings → Clear recent trips (with 3 or fewer favourites), then back: the panel is at usual.
  7. The map stays still (as Task 4 check 1) between all three heights. With tracking on, the dot glides instead.
  8. Launch and Back both land on usual. Opening Places and returning keeps the height.
- [ ] **Step 4: Settle the Apple home map** (Apple Standard). `appleMapSafeAreaInset` applies on home, so first compare screenshots across the three heights, both after a pan and on the launch region. If the map moves, try these in order and keep the first that holds it within 1 pt:
  - **A. Re-centre with the padding.** Unless `position.followsUserLocation`, use `MapReader` to convert the middle of the *new* clear area to a coordinate before the padding changes. Then, in one update without animation, set the padding and `position = .camera(MapCamera(centerCoordinate: thatCoordinate, distance:heading:pitch:))`, with the other values from `lastAppleCamera`.
  - **B. Hold the padding.** Keep the last padding while not following, and apply the current one when tracking starts. Check that Apple's logo and Legal link stay visible at every height.

  If B hides Apple's attribution, stop and ask Paul. While following, the padding must track the panel and the dot must move smoothly. Remove the option you don't use.
- [ ] **Step 5:** Update the SPEC. At the top of the Stage B design, below its header lines, add: `> **Superseded in part:** the fixed home panel and route card are replaced in portrait by draggable cards. See [2026-12-21-draggable-cards-design.md](2026-12-21-draggable-cards-design.md) (GitHub #47).` Commit: `feat: draggable home panel (#47)`.

### Task 6: Acceptance and hand-over

**Files:**
- Modify: `docs/SPEC.md` ("Last verified against", Design record links), `docs/superpowers/plans/2026-12-20-uat-findings-home-screen.md` (status of items 1, 2, 5 and 6)

- [ ] **Step 1:** Walk every acceptance criterion in the design on CyclOSM, OSM Standard and Apple Standard, on the finished build. Tasks 3–5 don't cover these, so give them a full pass here:
  - **Landscape:** both cards fixed and scrolling, no grabber. Collapse or expand in portrait, rotate there and back: the state is restored. A map tap in landscape doesn't change it.
  - **State:** switch plans, open Itinerary, and open then cancel Start search while collapsed. The card stays collapsed. Changing the destination or start opens it full.
  - **Scrubber:** set a scrub point, collapse by pulling down (not a map tap), then expand. The line and marker come back.
  - **Collapsed card:** the heart adds and removes, and Start shows the safety notice the first time, then navigates (`-simulateNavigation`).
  - **Reduce Motion** on: the height changes without a spring.
  - **Accessibility:** the accessibility tree holds no hidden content at any height, and the grabber's label matches the state. Custom actions need a VoiceOver pass on Paul's phone. List that as not checked until he's done it.
- [ ] **Step 2:** Run the full `TEST` and work through `docs/REVIEW_CHECKLIST.md`.
- [ ] **Step 3:** Commit: `docs: draggable cards verification notes (#47)`. Report what was checked, on which style, and what wasn't. Ask Paul before pushing.
