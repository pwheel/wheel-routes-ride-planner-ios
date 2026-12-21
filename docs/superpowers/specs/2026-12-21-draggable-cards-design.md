# Draggable route card and home panel — Design

**Issue:** GitHub #47 (UAT items 1, 2, 5 and 6 in [`../plans/2026-12-20-uat-findings-home-screen.md`](../plans/2026-12-20-uat-findings-home-screen.md))
**Date:** 2026-12-21
**Status:** Approved by Paul, 2026-12-21. No implementation plan yet: Paul decides when to build it.
**Changes:** the Stage B design ([`2026-12-19-home-screen-favourites-recents-design.md`](2026-12-19-home-screen-favourites-recents-design.md)), which says the home panel is "fixed (not a draggable sheet)". That decision is replaced in portrait by this design. Stage B's ruling against iOS's built-in pull-up sheet still stands.
**Related:** #48 (map follows the elevation scrubber) builds on this. #49 (a framed route's end can sit on the card's top edge) touches the same route framing code.

## Intent

The bottom card covers a lot of the map: the home panel at its usual height, and the route card with its Start/End rows, legend, summary and elevation chart. Paul wants what Citymapper does: the card gets out of the way when you want the map, and comes back when you want the details. On the home screen, the panel can also grow to show more of your trips.

**Success is:** on either screen, one gesture gives most of the screen to the map, and one gesture brings the card back. Nothing on the map jumps, and nothing the card used to do stops working.

### Goals

1. The route card collapses to the plan picker, the heart and Start, from a tap on the map or a pull down on the card. Dragging it up shows the whole card again.
2. The home panel has three heights: minimised, usual (today's) and expanded (up to two-thirds of the screen). Flicking up expands it; pulling down goes back one step. Tapping the map minimises it.
3. The expanded home panel shows longer trip lists, so the extra height has something in it.
4. Both cards use one shared draggable card, so they move and feel the same.
5. The map's content inset follows the card, so the location dot and attribution stay clear of it.

### Non-goals

- Landscape. The card stays fixed and scrolls there, as today (Paul: nobody rides or plans in landscape, and fixed is simpler).
- Refitting the route when the card changes height (Paul's decision, below).
- The map following the elevation scrubber (#48), and the framing bug (#49). They're separate issues.
- The turn-by-turn navigation screen (Ferrostar's own UI).
- Remembering the card's state between launches.
- iPad.

### Anti-goals

- The card's drag fighting the elevation scrubber's sideways drag, a tap on a button, the legend's sideways scroll, or the panel's own scrolling at large text sizes.
- The map visibly jumping when the card changes height.
- A route hidden behind the card after expanding it.
- A state that can only be reached by dragging (VoiceOver and Switch Control users must reach every state).
- A third-party package for this.

## Decisions

### Paul's

- **The map stays still** when either card collapses, expands or minimises. No refit. A route framed for the full card is still visible when the card collapses, with more map around it.
- **The minimised home panel keeps "Where to?"**, so a trip can start without dragging the panel up (decided in the issue).
- **Tapping the home map minimises the home panel**, from usual or expanded, as tapping the route map collapses the route card (Paul, 2026-12-21, replacing Claude's proposal that it did nothing).
- **Portrait only.** In landscape (compact vertical size class) both cards are fixed, scrolling when their content doesn't fit, exactly as today.
- **The expanded home panel shows all recent trips (up to 10, `RecentTrip.limit`) and up to 10 favourites**, and scrolls within its height. The usual height keeps 3 of each, as today. "See all" stays in both, because the full lists are where trips are deleted and favourites renamed.

### Claude's (Paul accepted them in the playback; he can still correct any)

- **The route card has two states: full and collapsed.** Full is today's card. Collapsed shows the plan legend and the heart-and-Start row only (no Start/End rows, no summary, no chart).
- **Every new trip opens with the full card**: `planTrip`, `changeStart`, `changeDestination`, a recent, a favourite. Switching plans with the legend keeps the card's state, as does returning from a pushed screen (Itinerary, search).
- **Route framing always frames for the full card**, even when the fit runs while the card is collapsed (for example switching plans while collapsed). Because the map never refits, framing for the collapsed card would leave the route partly under the card once it expands.
- **The minimised home panel shows only "Where to?"**, not the Home, Work and Places shortcuts.
- **Going Back from the route screen always lands on the usual home height.** A launch also starts at usual.
- **On the route screen, a map tap both collapses the card and dismisses the scrubber**, as one tap. Today a map tap only dismisses the scrubber. (The UAT note says a tap on a route line selects that route. No such code exists, so there's no clash to resolve.)
- **A collapsed route card hides the chart, so the scrubber's map marker hides too.** `scrubDistance` is kept, as it already is in landscape, so expanding restores both. Tapping the map still clears it.
- **A grabber bar at the card's top** (the usual short rounded bar). Dragging anywhere on the card works (see Gestures). Tapping the grabber moves one step: collapsed → full, full → collapsed on the route card; minimised → usual → expanded → usual on home. VoiceOver gets custom actions on the card, "Expand" and "Collapse" (or "Minimise"), offering only the moves that exist from the current state. The grabber is a button labelled with the current state ("Route details, collapsed", for example).
- **One step per gesture on home.** A flick up from minimised goes to usual, not straight to expanded. A pull down from expanded goes to usual. This matches the issue's wording ("pulling down returns it to its usual size", "pulling down from the usual size minimises it").
- **Reduce Motion:** the card changes height without a spring animation.
- **The route card can only collapse once the selected plan has a journey.** While routes are loading, after an error, or while the rider must choose a start (`needsStartChoice`, where "Choose a start" is the one action that moves the trip on), the card stays full: a map tap only clears the scrubber, a pull down rubber-bands back, and the grabber and VoiceOver offer no Collapse. A new trip opens full anyway, and failed plans can't be selected from the legend, so a collapsed card never loses its journey except through a new trip.
- **The home panel can only expand when there's more to show**: more than 3 recent trips or more than 3 favourites. Otherwise a flick up from usual rubber-bands back, and the grabber and VoiceOver offer only Minimise. This stops a state that looks exactly like usual (a new install, or after "Clear recent trips").
- **The elevation chart doesn't move the card.** The scrubber's gesture (`DragGesture(minimumDistance: 0)`) keeps every touch that starts on the chart, unchanged, so tap-to-place scrubbing feels as it does today. A pull down anywhere else on the card, or on the grabber, moves it. The chart is 60 pt, so most of the card still responds.

## Approaches considered

| Approach | Trade-off | Outcome |
|---|---|---|
| **Make the existing overlay card draggable.** `MapView.bottomCard` already hosts both cards in one place. Wrap it in a shared draggable card with a drag gesture and snap heights, and put the end-of-drag decision in a pure, tested function. | All the code is ours (about 150 lines of SwiftUI plus the pure logic), and it keeps today's measurement, content inset and route framing wiring. We tune gesture conflicts ourselves. | **Chosen** (Claude's call; Paul talks outcomes, not the how) |
| iOS's built-in sheet with `presentationDetents` | Free snap heights and drag physics, but Stage B ruled it out: it handles the keyboard and pushed screens worse than an overlay. A sheet is presented over the navigation stack, so pushing Itinerary or search means dismissing and re-presenting it, and its height isn't in the map's layout for insets and framing. | Ruled out |
| A third-party bottom-sheet package | Saves the gesture code, but adds a dependency to review and pin for something small. The project keeps dependencies to what it can't reasonably build. | Ruled out |

## Design

### The shared card

A new view (name the builder's call, for example `DraggableCard`) replaces the body of `MapView.bottomCard` in portrait. It owns:

- the solid, top-rounded background, shadow and clipping that `bottomCard` has today, and the grabber;
- the drag gesture, the snap animation and the height while dragging;
- reporting its frame upward, as `bottomCard` does today (`bottomOverlayFrame`, `summaryCardHeight`).

It doesn't own the states. Each card defines its own (route: `full`, `collapsed`; home: `minimised`, `usual`, `expanded`), and `MapView` holds the current one in `@State`, so a map tap, Back and a new trip can set it. The card is given, per state, the content to show. Its height is that content's measured height, capped:

| State | Content | Height cap |
|---|---|---|
| Route full | today's `RouteCard` | 55% of the map's height (today's cap) |
| Route collapsed | legend + heart/Start row | none needed |
| Home minimised | "Where to?" | none needed |
| Home usual | today's `HomePanel` (3 + 3) | 55% of the map's height (today's cap) |
| Home expanded | `HomePanel` with up to 10 + 10 | two-thirds of the map's height (the map is full-screen, so this is two-thirds of the screen) |

Content taller than its cap scrolls, as today (large Dynamic Type). `RouteCard` and `HomePanel` take a parameter saying which form to draw. The trip rows, the shortcuts and the heart's alerts stay where they are.

### Gestures

- The card follows the finger vertically while dragging, rubber-banding past its smallest and largest heights.
- On release, the pure decision function picks the next state from the current state, the drag's translation and its predicted end translation (velocity), so a short flick counts. It moves at most one step (see Claude's calls). Thresholds are the builder's call; tune them on the simulator.
- **Vertical drags only.** A drag that starts mostly sideways never moves the card, so the legend's sideways `ScrollView` keeps working.
- **The chart is excluded.** A touch that starts on the elevation chart belongs to the scrubber (`DragGesture(minimumDistance: 0)` in its `chartOverlay`), whatever direction it moves. The scrubber's gesture isn't changed.
- **Whether a move exists** comes into the decision function as inputs: "can collapse" (the route card has a journey) and "can expand" (home has more than 3 recents or favourites). Without the move, the drag rubber-bands back.
- **Scrolling content:** when the card's content is scrolled to its top, a pull down moves the card. Otherwise it scrolls the content. A push up on a card that can grow grows it, then scrolls once it's at its largest. How to build this in SwiftUI (scroll position checks, `simultaneousGesture`, `ScrollView` geometry) is the builder's call. It must hold at the largest accessibility text size, where the usual home panel already scrolls.
- Taps on buttons and rows inside the card work as today.
- In landscape the gesture is off and the grabber hidden.

### State changes from outside the card

| Event | Route card | Home panel |
|---|---|---|
| Tap on the map (route screen) | → collapsed, and the scrubber clears | — |
| Tap on the map (home) | — | → minimised (from usual or expanded) |
| New trip (any way in) | → full | — |
| Plan switch with the legend | unchanged | — |
| Back (`clearRoute`) | — | → usual |
| Return from a pushed screen | unchanged | unchanged |
| Rotate to landscape | shows full; state kept for rotating back | shows usual; state kept |

### Map, content inset and framing

- **Content inset.** The MapLibre content inset (`mapLibreContentInset`) and the Apple map's safe-area padding (`appleMapSafeAreaInset`, home only) follow the card's settled height, as they follow its measured frame today. Recompute on settle, not on every frame of a drag. MapLibre places its logo and attribution inside the inset, so they move with the card and stay visible and tappable.
- **The map stays still.** Changing MapLibre's content inset moves the map's visual centre (SPEC's Known limitations notes this today). The camera must be adjusted so the map doesn't visibly move when the inset changes. How is the builder's call (for example, offset the camera by the inset change in the same update, or apply the inset without letting MapLibre re-centre). The Apple map on the route screen gets no padding today, so it already stays still there.
- **Except while following the user.** With follow-user tracking on (after Recenter, or the launch auto-centre), the dot re-centres in the new clear area, animated. That's what tracking means, and it keeps the dot clear of the card. (Claude's call, since "the map stays still" was decided for the route screen.)
- **Framing for the full card.** `RouteFraming` gets the full route card's frame, not the current one, so the route stays clear of the card when it expands. While collapsed, the full card's height must still be known. Use its last measured full height, or measure the full content off-screen (the builder's call). The full card's height can change with the route (the chart appears once a journey arrives), so a fit owed while collapsed must use a full height measured for the current journey, or wait for it. MapLibre's `edgePadding(discounting:)` must discount the inset actually applied (the collapsed one) while padding for the full card.
- `routeFitLayout` must not restart a fit just because the card changed state, now that a card resize is something the rider does. A fit only runs while one is owed, which is already true.

### Elevation scrubber and #48

The chart is only visible on the full route card, in portrait. `scrubMarker`'s gate gets one more condition: the card is full. #48 will move the camera to keep the scrub marker inside the area clear of the card and controls, and will need that area's frame. Keep the settled card frame available (`bottomOverlayFrame`, as today) rather than only the live dragging height.

### Accessibility

- The grabber is a button with a label naming the card and its state, and a hint saying what tapping it does.
- Custom actions "Expand" / "Collapse" (route card) and "Expand" / "Minimise" (home panel), offering only the valid moves.
- Content that isn't shown in the current state isn't in the accessibility tree.
- Reduce Motion: no spring.

## Constraints

- **Branching:** worktree branch; never commit to `main`. Paul approves every push and PR.
- **Pins:** swiftui-dsl stays at exactly 0.25.0, Ferrostar at 0.57.0. No new packages.
- **Builds:** `-skipMacroValidation` on every `xcodebuild`. Don't overlap with other sessions' `xcodebuild` runs (`pgrep -fl xcodebuild` first).
- **TDD** for the testable logic: the end-of-drag decision function, the outside state changes if they live in a model, and the expanded list counts (`RecentTripsViewModel`, `SavedRoutesViewModel`). The gesture, layout and animation are build-verify-only with a simulator check, as the project convention says.
- **SPEC update in the same commits:** `docs/SPEC.md` → Home and route screen (Layout, Content insets, Home panel, Route card, Elevation scrubber's gate, Route framing), Test coverage (Known gaps) and Known limitations (the content-inset shift line). Add a one-line pointer at the top of the Stage B design saying its fixed-panel decision is replaced in portrait by this design.
- Builds on Stage B (PR #46, merged to `main`).

## Acceptance criteria

Checked on an iPhone 17 simulator, on CyclOSM, OSM Standard and Apple Standard, unless noted.

- [ ] Route screen: tapping the map collapses the card to the legend and heart/Start, and clears the scrubber. Pulling the card down collapses it. Dragging up, or tapping the grabber, shows the full card.
- [ ] The collapsed card's legend still switches plans and Start still starts navigation (safety notice first time). The heart works.
- [ ] Home: tapping the map minimises the panel from usual or expanded. Flick up from usual → expanded (up to two-thirds), showing up to 10 recents and 10 favourites. Pull down from expanded → usual; from usual → minimised, showing "Where to?" only. Flick up from minimised → usual. "Where to?" works from every height.
- [ ] No state change moves the map, on either engine, unless follow-user tracking is on, when the dot moves smoothly to the new clear area's centre.
- [ ] A route framed then collapsed then expanded is fully clear of the card. A plan switch made while collapsed, then expanding, also leaves the route clear of the full card.
- [ ] MapLibre's attribution stays visible and tappable above the card at every height.
- [ ] The elevation scrubber scrubs without moving the card, including a drag that starts on the chart and moves vertically. The legend scrolls sideways where it overflows.
- [ ] While routes load, after a planning error, and while "Choose a start" shows, the route card doesn't collapse (map tap, pull down, grabber, VoiceOver).
- [ ] With 3 or fewer recents and 3 or fewer favourites, the home panel doesn't expand, and VoiceOver offers no Expand.
- [ ] At the largest accessibility text size the usual and expanded home panels scroll, a pull down at their top moves the card, and nothing is unreachable.
- [ ] A new trip opens full. Back lands on the usual home height. Returning from Itinerary or search keeps the state.
- [ ] Landscape: both cards are fixed and scroll as today, with no grabber. Rotating back to portrait restores the state.
- [ ] VoiceOver reaches every state through the grabber or the custom actions.
- [ ] Unit tests cover the end-of-drag decision (every state, both directions, flick versus slow drag, below threshold, and with "can collapse" / "can expand" false) and the expanded list counts. The full suite passes.

## Left to the builder

- The shared card's name, file and API shape; where the state enums live.
- Drag thresholds, the velocity rule, spring parameters and rubber-band feel.
- How scrolling content and the card drag hand over (see Gestures for the behaviour required).
- How to keep the map still when MapLibre's inset changes, and how to know the full route card's height while collapsed.
- The grabber's exact look, the VoiceOver wording beyond what's specified, and the collapsed card's spacing.
- Whether `homeRoutes` / `homeTrips` become count-taking functions or gain expanded siblings.
- Whether to split the work into more than one PR (for example, shared card plus route card first, then home).
