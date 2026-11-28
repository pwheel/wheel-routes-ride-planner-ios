# Elevation profile scrubber — Design

**Issue:** GitHub #33
**Date:** 2026-11-28
**Status:** Design approved pending review; not yet implemented.

## Intent

The route summary card (GitHub #7) shows the elevation profile, so the hills are easy to spot, but there's no way to tell *where* on the map a given hill is. Touching the profile should place a line on it that you can drag, with a marker on the map showing the matching point on the route. The line and the marker stay in sync.

## Goals

- Tap anywhere on the elevation chart to place a vertical line there. Drag to move it.
- A marker on the map sits at the matching point on the selected route and follows the line live.
- Lifting your finger leaves the line and marker where they are, so you can look at the map without your hand in the way.
- Tapping the map dismisses both.

## Non-goals

- **The map doesn't move.** No panning or zooming to follow the marker, even if it's off-screen (user decision). The route is framed to fit when it's planned, so the marker is normally visible.
- No scrubbing in `NavigationScreen`.
- No change to how gain/loss is calculated (the hysteresis follow-up from #7 stays separate).

## Anti-goals

- The drag must never pan the map underneath it.
- The card must not change height when the line appears. A card that jumps under your finger would make dragging feel broken.
- A marker left over from one route must never show on another (after a plan switch, Clear, a new route, or loading a saved route).

## Approaches considered

| Approach | Trade-off | Outcome |
|---|---|---|
| **1. Custom drag gesture over the chart** (`chartOverlay` + `ChartProxy` + `DragGesture(minimumDistance: 0)`) | ~20 lines of gesture code we own. Does exactly the agreed behaviour: responds from the first touch, and the line stays when you lift your finger. | **Chosen** |
| 2. Swift Charts' `chartXSelection(value:)` | Almost no code, but it clears the selection when you lift your finger, which is the opposite of what we want. Keeping it would mean mirroring values into a second variable and ignoring the "cleared" events. | Rejected |
| 3. A separate slider under the chart | Simplest, with native VoiceOver support, but you drag below the hills instead of on them, and it makes the card taller over the map. | Rejected |

## Decisions

| Question | Decision |
|---|---|
| Behaviour after lifting your finger | The line and marker stay (user decision). |
| Dismissal | Tapping the map (user decision). It hooks into the existing `.onTapGesture { isSearchFieldFocused = false }` on both `appleMap` and `osmMap`. Tapping the chart again just moves the line. |
| Map following | None; the map stays static (user decision). |
| Shared state | A single `scrubDistance: Double?` (metres along the route) on `MapViewModel`. The card writes it and both map engines read it. *My call:* keeping it on the view model makes the reset rules unit-testable. |
| Reset rules | `scrubDistance` becomes `nil` when the map is tapped, when `selectedPlan` changes, and in `clearRoute()`, `planRoute(from:to:)` and `loadJourney(_:)`. |
| Readout | *My call:* the line carries a small label, `"3.2 km · 87 m"`, showing distance from the start and height at that point, following `useMetric`. It must not change the card's height (see Anti-goals). One way to do this is a `RuleMark` annotation with `overflowResolution` set to fit. The exact placement is left to the builder. |
| Line style | *My call:* a thin `RuleMark` in `.primary`, plus a small dot on the profile line in the plan colour. |
| Map marker | *My call:* a circle in the plan colour with a white outline, about 14 pt, drawn above the route lines and the Start/End pins. It's deliberately unlike the green/red pins and the blue location dot. |
| Haptics | *My call:* one `.sensoryFeedback(.selection, …)` tick when the line first appears. Nothing continuous while dragging. |
| When the chart is hidden (landscape, search field focused) | *My call:* the map marker is hidden whenever the chart is hidden, but `scrubDistance` is kept, so rotating back brings both back. A marker with no visible line to explain it would be confusing. |
| Accessibility | *My call:* the chart stops being `accessibilityHidden` and becomes one adjustable element. Swiping up or down moves the line in steps of 5% of the route, and the element's value is the readout ("3.2 kilometres, 87 metres"). With no line placed, the first adjustment places it at the start. |

## Components

### Model (`Models/Journey.swift`)

- New `struct RoutePosition: Equatable { distanceMetres: Double; elevationMetres: Double; coordinate: Coordinate }`.
- New `Journey.position(atDistance:) -> RoutePosition?`:
  - It uses the same walk as `elevationProfile`: cumulative `pointDistances` across segments, with each later segment's repeated first point collapsed. It returns `nil` under exactly the same conditions as `elevationProfile`.
  - It finds the two points either side of the distance and linearly interpolates both the coordinate (lat/lon) and the elevation. Linear lat/lon interpolation is fine at the scale of a few metres between points.
  - Distances outside the route are clamped to the ends, so a value below 0 gives the start and a value past the end gives the end.
  - The builder decides whether to precompute the cumulative distance table. Per-drag cost is O(points), which is fine for typical routes. If a long route stutters on a device, add a cached table or binary search.

### View model (`Features/Map/MapViewModel.swift`)

- `var scrubDistance: Double?`.
- `var scrubPosition: RoutePosition?` is computed as `currentJourney?.position(atDistance:)`. It feeds both map engines and the readout.
- `func dismissScrubber()` sets `scrubDistance = nil`.
- Resetting on a `selectedPlan` change: a `didSet` on `selectedPlan`. The legend chips write `vm.selectedPlan` directly, so a setter method would miss them.

### Card (`Features/Map/RouteSummaryView.swift`)

- It gains `@Binding var scrubDistance: Double?` and gets the readout from the journey.
- A `chartOverlay` holds a clear, hit-testable rectangle with `DragGesture(minimumDistance: 0)`. In `onChanged`, it converts `location.x` to a distance through `proxy.plotFrame` and `proxy.value(atX:)`, clamps it to `distanceDomain(for:)`, and writes the binding. `onEnded` does nothing, so the line stays.
- The chart draws a `RuleMark(x:)` and a `PointMark`, plus the readout, whenever `scrubDistance` is non-nil.

### Map (`Features/Map/MapView.swift`)

- Pass `$vm.scrubDistance` to `RouteSummaryView` (via `@Bindable`).
- `appleMap`: an `Annotation` at `scrubPosition.coordinate`, anchored at the centre, with the circle view. Add it after the Start/End `Marker`s.
- `osmMap`: a `ShapeSource` (`"scrub-position"`) with an `MLNPointFeature`, drawn by a `CircleStyleLayer` with the plan colour, a white stroke and radius ~7. Declare it after the waypoint symbol layers so it draws on top.
- Both maps call `vm.dismissScrubber()` in their existing `.onTapGesture`.
- Both maps hide the marker when the chart isn't showing, i.e. when `verticalSizeClass == .compact` or the search field is focused.

## Testing (Swift Testing, TDD)

- `Journey.position(atDistance:)`:
  - Exactly at a point.
  - Midway between two points (coordinate and elevation interpolated).
  - Clamping below 0 and past the end.
  - Across a segment boundary, with no double counting of the shared point.
  - `nil` when elevation or distance data is missing or the counts don't match.
- `MapViewModel`: `scrubDistance` is cleared by `dismissScrubber()`, a `selectedPlan` change, `clearRoute()`, `planRoute`, and `loadJourney`. `scrubPosition` is `nil` when there's no current journey.
- Build-and-manual-check only, added to `docs/SPEC.md` → Test coverage "Known gaps":
  - Gesture-to-distance mapping, line, readout, map marker, haptic, VoiceOver adjustable.
  - Manual check on the iPhone 17 simulator with live data:
    - Tap, drag and lift on both an Apple style and an OSM style.
    - Tap the map to dismiss.
    - Plan switch and Clear reset it.
    - Landscape hides and then restores it.
    - Search focus hides it.
    - Imperial units.
    - VoiceOver adjusting.
    - The card height stays fixed.

## Docs

`docs/SPEC.md` must be updated in the same commit. Cover the `MapView` paragraph (scrubber + marker), `RouteSummaryView`'s new binding, `MapViewModel.scrubDistance`, `Journey.position(atDistance:)`, `RoutePosition` in the model list, and the test-coverage gaps.

## Left to the builder

- Exact readout placement, as long as the card height stays fixed and the label stays within the card.
- Whether to precompute the cumulative-distance table.
- Exact marker size and colours, within the "plan colour + white outline" decision.
