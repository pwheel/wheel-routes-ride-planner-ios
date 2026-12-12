# UAT Findings: OpenFreeMap vector tiles (PR #39)

> Source plan: [`2026-11-29-openfreemap-vector-tiles.md`](./2026-11-29-openfreemap-vector-tiles.md)
> Source design: [`2026-11-14-openfreemap-vector-tiles-design.md`](../specs/2026-11-14-openfreemap-vector-tiles-design.md)
> Found during the user's manual walkthrough of PR #39, before merge.

**For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement these fixes. Use TDD where the fix has testable logic (`MapStyleOption`, the bundled style JSON via `CycleStyleTests`). Pure SwiftUI layout changes are build-verify-only, matching the source plan.

---

## Finding 1: "Cycle Map" and "OSM Standard" look the same

**Status:** ✅ Resolved by removal (direction 3), 2026-12-06. "Cycle Map" is removed from the app: the `.cycleMap` case, the bundled `WheelRoutesCycle.json`, `scripts/build_cycle_style.py`, `CycleStyleTests`, and the now-unused `MapLibreStyleSource.bundled` case. A saved `"cycleMap"` choice no longer decodes, so `MapView` falls back to `MapStyleOption.defaultOption` (CyclOSM); the test `cycleMapIsNoLongerOffered` pins this. Next step, tracked in GitHub #40 (not started): propose cycling data (`cycleway:*` lane tags, `route=bicycle` relations) upstream on hyperknot/openfreemap#93 / PR #134, and restore a cycle style once OpenFreeMap's tiles carry it. A self-built UK cycle overlay (direction 2) is the fallback.

**Severity:** High. Cycle Map is the app's one cycling-specific style beyond CyclOSM. If a rider can't tell it apart from the general map, it has no reason to exist.

**Symptom (reported by user):** Switching between the "Cycle Map" and "OSM Standard" layers, the map appears to be the same.

**What's established so far:**
- The two styles really are different documents: OSM Standard is remote Liberty, and Cycle Map is the bundled `WheelRoutesCycle.json`. In the 2026-11-29 simulator check, at about zoom 15-16 in central Cambridge, Cycle Map showed blue cycleways, light-blue bike-friendly paths and blue bike-shop icons that OSM Standard didn't have.
- **The differences vanish at the zooms people use most.** Feature counts in OpenFreeMap's tiles covering central Cambridge (52.2053, 0.1218), checked 2026-12-01:

  | Tile zoom | `path` features | cycleways (`subclass=cycleway` or `bicycle=designated`) | bike-friendly paths | bike POIs |
  |---|---|---|---|---|
  | 11 | 0 | 0 | 0 | 0 |
  | 12 | 39 | 11 | 11 | 0 |
  | 13 | 195 | 27 | 25 | 0 |
  | 14 | 320 | 23 | 27 | 594 |

  At zoom 11 and below there is nothing to highlight, so the only difference is the grey motorway fill. At zoom 12-13 there are only a few dozen thin lines across a whole tile. Our layers also start late (`wr-cycleway` from z12 at 1.5 px wide, `wr-bike-friendly-path` from z13, bike icons from z15, parking from z17). The camera when a route is shown sits around z13, so a rider looking at a route mostly sees Liberty.
- **The OpenMapTiles schema has no on-road cycle infrastructure.** `transportation` carries `bicycle` and `surface` but no `cycleway=lane/track/shared_lane` attribute. In UK towns, painted lanes and tracks along roads are a large share of cycle infrastructure, and neither style can show them. Only off-road paths (`highway=cycleway`, or paths tagged `bicycle=designated/yes`) can be highlighted. There are no cycle route relations either (no `ncn`/`rcn`/`lcn`; see SPEC "Cycle Map style data").

**Root cause (confirmed by the user, 2026-12-01):** not a wiring bug. The user does see the blue off-road cycle paths on Cycle Map, but there are so few of them that the difference from OSM Standard isn't obvious. The design overestimated what OpenFreeMap's data can show. Highlighting is limited to off-road paths, which are sparse, drawn subtly, and only appear when zoomed in. On-road lanes, the bulk of urban cycle infrastructure, are absent from the data.

**Question to settle before fixing:**
- What should Cycle Map make obvious at a glance? The design's intent was cycleways first, then bike-friendly paths, then surface, then bike POIs. Direction 1 alone can't change how *few* off-road paths there are; it only makes each one louder.

**Possible directions (not yet chosen):**
1. **Make what we can show louder and earlier.** Start the cycle layers at about z10-11 and draw them wider, with a white casing. Consider muting all other roads and paths more strongly than Liberty does, so blue stands out. This is cheap and stays within the current approach, but it still can't show on-road lanes or routes.
   - *Extending to roads' `bicycle` value (checked 2026-12-01):* `wr-bike-friendly-path` and `wr-cycleway` only match `class = path`, but roads carry `bicycle` too. It's rarely set, though. In the z14 tiles, 177 of 208 road features in central Cambridge and 633 of 658 in central London had no value. The values present were mostly `yes` on `minor`/`service` roads (filtered streets, contraflows, bus gates), with only 5 `designated` (London). Highlighting roads tagged `bicycle=yes/designated/permissive` is a cheap one-line filter change and adds a few useful "bikes allowed where cars aren't" streets, but it doesn't make the style obviously different. Maputnik (which OpenFreeMap's docs suggest for custom styles) edits the same style JSON that `scripts/build_cycle_style.py` generates, so it gives no access to data the tiles don't carry.
2. **Use a data source that has cycle tags.** For example, self-built vector tiles (Planetiler with a custom profile that keeps `cycleway*` tags and route relations) hosted as PMTiles on Cloudflare R2. That's close to the spec's own fallback, so running cost stays at about zero. It would show on-road lanes and NCN routes, but it's a project in its own right: tile builds, refreshes, a schema-compatible style.
3. **Drop or rename the style.** If neither is worth it, retire Cycle Map (CyclOSM already covers cycling detail) or rename it so it doesn't promise more than it shows.

**Files likely touched (direction 1):** `scripts/build_cycle_style.py`, `Wheel Routes/Resources/WheelRoutesCycle.json` (regenerated), `Wheel RoutesTests/Features/CycleStyleTests.swift`, `docs/SPEC.md` ("Cycle Map style data").
