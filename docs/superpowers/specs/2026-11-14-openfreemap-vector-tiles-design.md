# Design: Replace Thunderforest with OpenFreeMap Vector Tiles

> Supersedes the Thunderforest parts of `2026-07-26-map-tile-providers-design.md`.

## The ask, and why

Two of the Map screen's three OSM styles ("OSM Standard" and "Cycle Map") are Thunderforest raster
tiles. Thunderforest's free tier stops at 150,000 tile requests a month and the next tier is about
$125/month. The app won't earn enough to pay that. Raster tiles also use that allowance quickly:
every zoom level and pan fetches new 256px images.

Move both Thunderforest styles to [OpenFreeMap](https://openfreemap.org): free OSM **vector**
tiles, no API key and no request limit, built for MapLibre, which this app already uses. Running
cost for map tiles should stay at about zero however much the app is used.

## Goals

- "OSM Standard" renders OpenFreeMap's **Liberty** style unchanged.
- "Cycle Map" renders a **cycling-focused style of our own**, based on Liberty, bundled in the app.
- Thunderforest is removed completely: no key, no key files, no key-gating UI.
- Turn-by-turn navigation (Ferrostar) works with both new styles.
- Users who previously picked either style keep their choice with no migration.

## Non-goals

- **CyclOSM is unchanged.** It stays a raster style on `tile-cyclosm.openstreetmap.fr`, and stays
  the default and the navigation fallback for Apple styles. Its fair-use exposure is a separate
  problem.
- No offline map downloads. OpenFreeMap limits bulk downloads (about 3,000 tiles / 50 MB per
  download), and the app has no offline feature today.
- No contour lines or hillshading. OpenFreeMap's tiles have no elevation data.
- No self-hosting of tiles (OpenFreeMap Btrfs images or Protomaps). That stays available as a
  fallback if OpenFreeMap ever goes away; see Risks.
- No changes to Apple styles, `MapViewModel`, route fetching or thumbnails.

## Anti-goals

- Cycleway highlighting that clashes with the route overlay colours (quietest = green,
  balanced = yellow, fastest = red). If a rider can't tell a planned route from a cycleway, the
  Cycle Map has made the app worse.
- Any new per-request cost, API key or account, including "free tier" providers with caps.
- A cycle style that's hard to change. Edits should be a JSON diff in a PR, not Swift code.

## Constraints

- **OpenFreeMap's terms on custom styles:** you must host the style JSON yourself. Bundling it in
  the app satisfies this. The tiles, fonts and sprites still come from OpenFreeMap's servers.
- **Tile data is the OpenMapTiles schema, max zoom 14** (MapLibre overzooms beyond 14). Checked
  against `https://tiles.openfreemap.org/planet` on 2026-11-14:
  - `transportation` has `class`/`subclass` (`path` + `cycleway`), plus `bicycle`, `foot`,
    `horse`, `surface`, `mtb_scale`, `access`, `oneway`.
  - `transportation_name` has `route_N_network` / `route_N_ref` / `route_N_name` /
    `route_N_colour` (N = 1 to 21). **Not yet verified:** whether OSM bicycle route relations
    (`ncn`/`rcn`/`lcn`) appear here. See "Left to the builder".
  - `poi` has `class`/`subclass`.
- **Current URLs** in Liberty: vector source `https://tiles.openfreemap.org/planet` (TileJSON,
  which points at a dated tile path and carries the attribution string), glyphs
  `https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf`, sprite
  `https://tiles.openfreemap.org/sprites/ofm_f384/ofm`. The sprite path is **versioned**, so a
  bundled copy pins today's sprite version.
- Project rules apply: Swift Testing, TDD for logic, exact-pinned dependencies (no new ones here),
  `docs/SPEC.md` updated in the same change.

## Approaches considered

1. **Liberty loaded by remote URL; Cycle Map as a bundled JSON file (chosen).**
   "OSM Standard" points MapLibre straight at `https://tiles.openfreemap.org/styles/liberty`, so it
   picks up OpenFreeMap's fixes, including sprite/font version bumps, with no app release. The
   cycle style is a Liberty copy edited in Maputnik and committed to `Resources/`, which is what
   OpenFreeMap asks for custom styles. Trade-off: the bundled style can drift from upstream (for
   example, an old sprite path being retired) and needs an occasional refresh.
2. **Both styles bundled.** The same rendering on every launch and nothing upstream can change
   behind our back. But both styles pin sprite/font versions and both need manual refreshes, for
   no real gain on the plain style.
3. **Cycle style built at runtime:** fetch live Liberty, insert cycle layers in Swift, cache it.
   Never drifts and is unit-testable as a pure function. Rejected because it adds a network
   step before the first map render, an offline/cache fallback, and makes the style harder to
   tweak. That conflicts with "edits should be a JSON diff".

## Design

### `MapStyleOption`

- Keep all six cases **and their raw values** (`osmStandard`, `cycleMap`), so the persisted
  `@AppStorage("mapStyle")` keeps working with no migration.
- Display names: keep "OSM Standard" and "Cycle Map". The provider change is visible only in the
  attribution.
- Remove `requiresThunderforestKey`.
- Replace `mapLibreStyleDocument(thunderforestKey:)` with a single way to get a style URL for
  each OSM case. Builder's call on shape; one option is
  `enum MapLibreStyleSource { case remote(URL), bundled(resourceName: String), raster(MapLibreStyleDocument) }`
  with MapView turning it into a `URL`:
  - `.osmStandard` → `https://tiles.openfreemap.org/styles/liberty` (remote).
  - `.cycleMap` → the bundled `WheelRoutesCycle.json` (MapLibre can load a `file://` URL from the
    app bundle directly, with no temp-file copy).
  - `.cyclOSM` → the existing generated raster `MapLibreStyleDocument`, minus the key
    substitution.
- `MapLibreStyleDocument` stays, but only CyclOSM uses it. Remove the `<key>` placeholder logic.
- `navigationStyle` is unchanged (Apple → CyclOSM).

### `MapView`

- `osmStyleURLCache` and `navigationStyleURL()` move to the new style-source accessor. Only
  CyclOSM still needs `writeToTemporaryFile`.
- Remove `@Environment(\.thunderforestAPIKey)`.
- **Route overlay ordering:** with a vector base map, the route `LineStyleLayer`s and markers
  must draw above roads. Whether they should go *below* the base map's labels (so street names
  stay readable over the route) is a builder's call to judge on device. Above everything is
  acceptable for v1.
- The attribution control (already moved to bottom-left) picks up OpenFreeMap / OpenMapTiles /
  OSM credit from the TileJSON. Check that it's present and tappable for both vector styles.

### `MapStyleSheet`

Remove the "needs a Thunderforest key" disabled state and its placeholder-key check. Every style
is always selectable.

### The Cycle Map style (`Wheel Routes/Resources/WheelRoutesCycle.json`)

A copy of Liberty, edited in Maputnik. Intent, in priority order:

1. **Cycleways stand out.** `transportation` features with `subclass = cycleway`, or
   `bicycle = designated`, are drawn in a strong **blue** (OpenCycleMap's convention), wider than
   Liberty's paths, from about z12. Blue keeps clear of the green/yellow/red route colours.
2. **Bike-friendly and unfriendly ways are told apart.** Paths with `bicycle = yes`/`permissive`
   get a lighter blue. Ways with `bicycle = no`, and motorways, are muted.
3. **Surface is visible on paths.** Unpaved `surface` values (gravel, dirt, grass, ground…) get a
   dashed line. This matters to riders on road bikes.
4. **Bike POIs.** Show bicycle shops, rental and parking from the `poi` layer, if those classes
   are present in the data (the builder verifies the actual `class`/`subclass` values).
5. **Cycle route networks (stretch goal).** If `route_N_network` carries `ncn`/`rcn`/`lcn`,
   label or highlight National Cycle Network routes. If it doesn't, drop this; don't fake it.
6. Everything else stays Liberty: background, land use, labels, buildings.

The JSON keeps OpenFreeMap's `openmaptiles` source URL, glyphs and sprite exactly as in Liberty,
and sets a `name` so MapLibre and tests can identify it.

**Refresh process** (documented in SPEC.md): when Liberty's sprite or font paths change, re-copy
Liberty and reapply the cycle edits. The edits should be few enough to reapply by hand; if they
grow, revisit approach 3.

### Thunderforest removal

Delete, or remove Thunderforest from, every one of these:

- `Wheel Routes/Networking/APIKey.swift`: `loadThunderforestKey()`. Keep the shared
  `loadKey(named:devFallback:)` helpers only if the CycleStreets key still uses them.
- `Wheel Routes/App/AppEnvironment.swift`: `ThunderforestAPIKeyKey` and the environment value.
- `Wheel Routes.xcodeproj/APIKeyInfo.plist` and `project.pbxproj`: the
  `ThunderforestAPIKeyFileName` / `CYCLESTREETS_THUNDERFOREST_KEY_FILE` settings. These are build
  settings, not source files, so editing `project.pbxproj` here is expected.
- `Wheel Routes/Resources/ThunderforestAPIKey_dev.txt` (tracked placeholder): `git rm` it.
  Before doing so, run `git update-index --no-skip-worktree` on it, or the removal won't stage.
- `.gitignore`: the `ThunderforestAPIKey_live.txt` entry.
- `Wheel RoutesTests/Networking/APIKeyTests.swift`: the Thunderforest tests.
- `AGENTS.md`, `CLAUDE.md` (Secrets section), `docs/REVIEW_CHECKLIST.md`, `docs/SPEC.md`: every
  Thunderforest reference. CI config too, if it names the key file.
- After merging (a manual step for Paul, outside the PR): delete any local real-key files, and
  cancel or ignore the Thunderforest account.

## Testing

TDD for the logic in `MapStyleOptionTests`:

- `.osmStandard`'s style source is the remote Liberty URL; `.cycleMap`'s is the bundled resource,
  and that resource exists in the app bundle.
- The bundled cycle JSON parses, has `version: 8`, uses the OpenFreeMap `openmaptiles` vector
  source, glyphs and sprite, and contains the cycleway highlight layer(s), checked by layer id.
- No style or source contains `thunderforest` or `apikey`. This is a regression guard.
- CyclOSM's raster document is unchanged apart from the removed key substitution.
- `requiresThunderforestKey` tests are removed along with the property.

Build-verify-only (per SPEC's Test coverage list): `MapView` wiring and `MapStyleSheet`.

**Manual on-device checks:** both new styles load in the UK and somewhere else. Cycleways in a
known area (for example central London or Cambridge) show blue. The three route colours are
easily told apart from cycleways. The attribution shows. Navigation with "Cycle Map" selected
renders with tilt and rotation. Switching styles keeps the camera as it does today.

## Risks

- **OpenFreeMap is one donation-funded operator with no SLA.** Mitigation: the style JSON points
  at a single source URL, so moving to self-hosted OpenFreeMap or a Protomaps PMTiles file on
  Cloudflare R2 means changing a URL (Protomaps also needs a schema-compatible style). Consider
  donating.
- **Bundled sprite version gets retired.** Icons go missing in Cycle Map only. Mitigation: the
  refresh process above. A CI check that the sprite URL returns 200 would be a cheap optional
  extra.
- **Liberty changes remotely** and "OSM Standard" looks different overnight. Accepted; that's the
  point of approach 1.
- **First launch with no network:** remote Liberty can't load its style, so the map is blank until
  the device is online (no worse than today, since raster tiles need the network too). MapLibre's
  ambient cache covers later offline launches. The bundled Cycle Map style always loads, but its
  tiles still need the network.

## Left to the builder

- Exact shape of the style-source API on `MapStyleOption` (see the suggestion above).
- Exact colours, widths and zoom stops for the cycle layers, within the intent and anti-goals
  above.
- Route overlay layer ordering relative to labels.
- Verify on real tiles whether bicycle route relations (`ncn`/`rcn`/`lcn`) show up in
  `transportation_name.route_N_network`, and which `poi` classes exist for bike shops, rental and
  parking. Record both findings in SPEC.md.
- Whether `MapStyleThumbnail` colours/symbols need any tweak (probably not).
