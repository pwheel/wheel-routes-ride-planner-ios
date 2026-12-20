# UAT Findings: Home screen, favourites and recent trips (Stage B)

> Source plan: [`2026-12-19-home-screen-favourites-recents.md`](./2026-12-19-home-screen-favourites-recents.md)
> Source design: [`2026-12-19-home-screen-favourites-recents-design.md`](../specs/2026-12-19-home-screen-favourites-recents-design.md)
> Found during Paul's manual walkthrough of the Stage B branch (`claude/stage-b-build-c4b5e0`), 2026-12-20, before merge.

**For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement these fixes. Use TDD where a fix has testable logic (for example card-state transitions, or a camera-follow decision). Pure SwiftUI layout and gesture changes are build-verify-only, matching the source plan, and get a simulator check.

**Most of these change the approved design rather than fix a bug.** Items 1, 2, 5 and 6 replace the fixed home panel and fixed route card with collapsible, draggable cards. The design says the panel is "fixed (not a draggable sheet)". Item 3 reverses the elevation scrubber design's "the map doesn't move" decision. Item 4 adds a second way to add a place, beside the design's search-result bookmark. Update the design and `docs/SPEC.md` in the same commits as each change.

**Status key:** ⬜ Open · 🔶 In progress · ✅ Resolved · ➡️ Follow-up (its own PR)

---

## Route screen

### 1. Tapping the map collapses the route card

**Status:** ➡️ Follow-up, GitHub #47. Moved out of PR #46 on 2026-12-20 to keep it reviewable.

**Reported:** Tapping the map on the Route screen should collapse the route card, so most of the screen is map. The collapsed card shows only the route type picker (Quietest, Balanced, Fastest), the heart and the Start button. Dragging the card up shows all of it again.

**Notes:**
- The map already reports taps through `RouteMapView` (used to pick a route by tapping its line). A tap on a route line must still select that route. Decide whether it also collapses the card.
- When the card collapses, the map's content inset changes. The route should reframe into the larger map area, or at least stay visible.
- In landscape the card sits beside the map. Decide whether collapsing applies there too.

### 2. Pulling down on the route card collapses it

**Status:** ➡️ Follow-up, GitHub #47. Moved out of PR #46 on 2026-12-20 to keep it reviewable.

**Reported:** Pulling down on the route card should also collapse it, to the same collapsed state as item 1.

**Notes:** Item 1 and item 2 share one collapsed state, so build them together. The elevation scrubber's horizontal drag inside the card must keep working, and must not be read as a vertical card drag.

### 3. The map doesn't follow the elevation scrubber off-screen

**Status:** ➡️ Follow-up, GitHub #48. Moved out of PR #46 on 2026-12-20 to keep it reviewable.

**Reported:** When the scrubbed point on the route is outside the visible map, the map doesn't pan to follow the distance/elevation scrubber.

**Notes:**
- This is working as designed today. The elevation scrubber design says "The map doesn't move. No panning or zooming to follow the marker, even if it's off-screen (user decision)." This UAT item reverses that decision.
- The scrubber design also says "The drag must never pan the map underneath it", meaning the user's drag must not move the map. Moving the camera on purpose to keep the marker in view is a different thing. It should be gentle: pan only when the marker would leave the area clear of the card and controls, rather than re-centring on every step.
- More likely to show up once item 1 exists. A collapsed card leaves more map, but the scrubber is only visible when the card is expanded.

## Places

### 4. Add a new Place from the Places screen

**Status:** ✅ Resolved, 2026-12-20. Places has a + button ("Add place") that pushes the search screen in a new `.addPlace` mode: recent destinations before you type, Photon results after, no bookmark buttons. Tapping a result or a recent destination saves it under the search result's name and returns to Places. It can be renamed with the existing Rename swipe action. Adding a place already saved within 1 m keeps the existing one instead of saving a duplicate (`SavedLocationsViewModel.add`, tested). Checked in the simulator: Places → + → "Kings College Cambridge" → King's College Chapel, which then appeared in Places.

**Reported:** It doesn't seem possible to add a Place that isn't Home or Work. The Places screen should have a way to add one.

**Notes:**
- Today a place can be added another way, as the design intended: search for it in "Where to?" and tap the bookmark on a result ("Location Saved"). That path isn't discoverable from the Places screen.
- The likely shape is an add (+) button on the Places screen that opens `PlaceSearchView` for choosing a place, saves the chosen result, and comes back. Decide whether it asks for a name, or uses the search result's name and relies on Rename.

## Home screen

### 5. Flick up to expand the home panel to two-thirds of the screen

**Status:** ➡️ Follow-up, GitHub #47. Moved out of PR #46 on 2026-12-20 to keep it reviewable.

**Reported:** Flicking up on the home card should expand it to fill up to two-thirds of the screen. Pulling down returns it to its original size.

### 6. Pull down to minimise the home panel

**Status:** ➡️ Follow-up, GitHub #47. Moved out of PR #46 on 2026-12-20 to keep it reviewable.

**Decided (Paul, 2026-12-20):** the minimised panel keeps "Where to?", so a trip can still start without dragging the panel up.

**Reported:** Pulling down on the home card should minimise it, so more of the map is visible.

**Notes (items 5 and 6):**
- Together these give the home panel three heights: minimised, the current height, and expanded (up to two-thirds). Pulling down from expanded goes back to the current height, and pulling down again minimises it.
- Decide what the minimised panel keeps showing. At least the "Where to?" field is likely.
- Build items 1, 2, 5 and 6 on one shared card component, so the route card and home panel drag the same way. Each height change updates the map's content inset, which keeps the location dot and route clear of the card.
- In landscape the panel sits beside the map. Decide whether the heights apply there.
- The panel already scrolls when its content doesn't fit, for large text sizes. Scrolling inside the panel and dragging the panel must not fight each other.

## All screens

### 7. The map doesn't reach the top corners of the screen

**Status:** ✅ Resolved, 2026-12-20. The map now ignores every safe-area edge and runs under the status bar and navigation bar, in portrait and landscape, on both engines. A soft fade behind the bars keeps the clock readable. Route framing treats the bars as a top obstruction (`RouteFraming.obstructions(…contentTop:)`, tested). MapLibre's content inset leaves the bars out, because a top inset made MapLibre leave a black strip of the same height at the map's bottom edge. Checked in the simulator: home and route screens, portrait and landscape, CyclOSM and Apple Standard. Not checked: the turn-by-turn navigation screen (Ferrostar's own view), because the simulator had no location fix.

**Reported:** On every screen, the map doesn't cover the top corners of the screen. Citymapper's map covers the whole top of the screen, so this should be possible.

**Cause:** the map only ignored the bottom safe area, so it stopped below the navigation bar, and the window showed black above it.

## Found while checking

### 8. A framed route's end can sit on the card's top edge

**Status:** ➡️ Follow-up, GitHub #49.

**Seen:** in the simulator, 2026-12-20, framing the Harringay Green Lanes → Angel Building trip in portrait. The end marker sat on the route card's top edge, half covered, and the start sat a little higher than the 32 pt margin below the bars allows. The same happened before item 7's change (the screenshot taken before it shows the end marker on the card edge), so it isn't caused by item 7.

**Notes:** Not investigated. `RouteFraming`'s tests show the computed padding is right, so look at how MapLibre applies `boundingBox` with `edgePadding` plus its content inset, and whether the card's height changes after the fit runs (for example while the chart loads). Rotating doesn't refit the route either, which is long-standing.
