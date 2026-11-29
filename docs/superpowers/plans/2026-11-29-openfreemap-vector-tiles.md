# OpenFreeMap Vector Tiles Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the two Thunderforest raster styles with OpenFreeMap vector styles ("OSM Standard" becomes remote Liberty, "Cycle Map" becomes a bundled cycling style) and remove Thunderforest entirely.

**Architecture:** `MapStyleOption` returns a `MapLibreStyleSource` (remote URL, bundled JSON resource, or generated raster document) instead of a key-substituted raster document. `MapView` resolves that source to a `URL` for both the map and navigation. The cycle style is a committed copy of Liberty with extra `wr-*` layers.

**Tech Stack:** Swift / SwiftUI, MapLibre via `maplibre/swiftui-dsl` 0.25.0, Ferrostar 0.57.0, Swift Testing, MapLibre style spec v8, OpenMapTiles schema.

**Spec:** `docs/superpowers/specs/2026-11-14-openfreemap-vector-tiles-design.md`

## Global Constraints

- Work in a git worktree on a new branch, never `main`. A new worktree has the placeholder `APIKey_dev.txt`: copy the real one in from the primary checkout and re-run `git update-index --skip-worktree` on it (see CLAUDE.md → Secrets).
- Build/test: `xcodebuild test -project "Wheel Routes.xcodeproj" -scheme "Wheel Routes" -destination "platform=iOS Simulator,name=iPhone 17" -skipMacroValidation`. Add `-only-testing:"Wheel RoutesTests/<Suite>"` for a single suite. `-skipMacroValidation` is mandatory.
- If a changed test doesn't seem to rerun, check the `.xctest` mtime and `touch` the file (CLAUDE.md → stale build gotcha). Don't retry resource-related failures in a loop.
- Swift Testing only (`import Testing`, `@Test`, `#expect`/`#require`). TDD for logic; `MapView` and `MapStyleSheet` wiring are build-verify-only.
- `MemberImportVisibility` is on: import every module you use.
- New files under `Wheel Routes/` and `Wheel RoutesTests/` are auto-included (synchronized groups), JSON in `Resources/` included as a bundle resource. Don't hand-edit `project.pbxproj` to add files. Task 3 does edit it, to remove two build settings.
- No new dependencies. Keep `swiftui-dsl` and Ferrostar pins exactly as they are.
- `MapStyleOption` raw values (`osmStandard`, `cycleMap`, `cyclOSM`, …) and display names do not change.
- Pinned values: Liberty URL `https://tiles.openfreemap.org/styles/liberty`. Vector source URL `https://tiles.openfreemap.org/planet`. Glyphs `https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf`. Sprite: whatever the Liberty copy contains when fetched (it was `https://tiles.openfreemap.org/sprites/ofm_f384/ofm` on 2026-11-14). Bundled resource name `WheelRoutesCycle` (`.json`). Cycle style `name`: `"Wheel Routes Cycle"`.
- Cycleway blue `#0B5FD9`; bike-friendly path light blue `#7FB2F0`; muted grey `#BDBDBD`. None may be green, yellow or red (route overlay colours).
- `docs/SPEC.md` is updated in the same commit as each behaviour change (CLAUDE.md rule).

## Review Focus

1. **A user upgrading with "Cycle Map" or "OSM Standard" saved** expects the map to open in the new version of that style, not reset or blank. The test is in Task 2 (`persistedRawValuesStillResolveToAStyle`).
2. **Starting navigation from every style**, including Apple styles and Cycle Map, should present a map, never the "Couldn't load the navigation map" error. The test is in Task 2 (`everyNavigationStyleResolvesToAURL`).
3. **Labels and route overlays on the vector map.** The cycle layers must sit under the base map's labels, so street names stay readable. Route lines must stay distinguishable from cycleways. Tests are in Task 1 (`cycleLayersSitBelowAllLabels`, `cycleLayerColoursAreNotRouteColours`), plus a manual check in Task 4.
4. **First launch with no network on "OSM Standard"**: no crash, and the map recovers once online. Manual check in Task 4.
5. **Switching between Apple and vector styles while the camera is panned or tracking** should behave exactly as it does today. Manual check in Task 4.

---

### Task 1: Bundled cycle style JSON

**Files:**
- Create: `Wheel Routes/Resources/WheelRoutesCycle.json`
- Create: `Wheel RoutesTests/Features/CycleStyleTests.swift`
- Modify: `docs/SPEC.md` (Map tile data notes)

**Interfaces:**
- Produces: bundle resource `WheelRoutesCycle.json` in `Bundle.main`, a v8 style whose added layer ids are `wr-cycleway`, `wr-cycleway-unpaved`, `wr-bike-friendly-path`, `wr-no-bikes`, `wr-bike-poi`, and optionally `wr-cycle-route-label`.

- [ ] **Step 1: Verify the two open data questions on real tiles**

Fetch the TileJSON at `https://tiles.openfreemap.org/planet`, take its `tiles[0]` template, and download the z14 tiles covering central Cambridge (52.2053, 0.1218) and central London (51.5072, -0.1276). Decode them in a scratchpad venv (`pip install mapbox-vector-tile`; run Python with `-I`, keeping downloads in their own directory). Record:
(a) the distinct `route_N_network` values in `transportation_name`. Are `ncn`/`rcn`/`lcn` (or similar bicycle networks) present?
(b) the distinct `poi` `class`/`subclass` values related to bicycles (shop, rental, parking).
Also fetch the sprite index (`<sprite URL>.json`) and note whether an icon named like `bicycle` exists.

- [ ] **Step 2: Write the failing tests** in `CycleStyleTests.swift`

A helper loads `Bundle.main.url(forResource: "WheelRoutesCycle", withExtension: "json")` via `#require` and parses it with `JSONSerialization`.

```swift
@Test func bundledCycleStyleIsAV8StyleNamedForTheApp()
// version == 8, name == "Wheel Routes Cycle"
@Test func usesOpenFreeMapSourceGlyphsAndSprite()
// sources["openmaptiles"]["type"] == "vector", ["url"] == "https://tiles.openfreemap.org/planet"
// glyphs == "https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf"
// sprite (String) hasPrefix "https://tiles.openfreemap.org/sprites/"
@Test func containsTheCycleLayers()
// layer ids include wr-cycleway, wr-cycleway-unpaved, wr-bike-friendly-path, wr-no-bikes, wr-bike-poi
// each of the first four has "source-layer" == "transportation" and type "line"
@Test func cycleLayersSitBelowAllLabels()
// index of every wr-* line layer < index of the first layer whose type == "symbol"
@Test func cycleLayerColoursAreNotRouteColours()
// wr-cycleway paint line-color == "#0B5FD9"; wr-bike-friendly-path == "#7FB2F0"
@Test func containsNoThunderforestOrAPIKeyReference()
// raw file text, lowercased, contains neither "thunderforest" nor "apikey"
```

- [ ] **Step 3: Run to verify they fail**

Run the build/test command with `-only-testing:"Wheel RoutesTests/CycleStyleTests"`.
Expected: FAIL. The `#require` on the bundle URL fails because the resource doesn't exist.

- [ ] **Step 4: Create `WheelRoutesCycle.json`**

Start from `curl -s https://tiles.openfreemap.org/styles/liberty`, pretty-printed (2-space indent, so later diffs are readable). Set `"name": "Wheel Routes Cycle"`. Insert the four line layers, in this order, immediately before the first `symbol` layer:

| id | filter (OpenMapTiles `transportation`) | paint |
|---|---|---|
| `wr-bike-friendly-path` | `class == path`, `bicycle in [yes, permissive]`, `subclass != cycleway` | `#7FB2F0`, minzoom 13 |
| `wr-cycleway` | `class == path` and (`subclass == cycleway` or `bicycle == designated`) | `#0B5FD9`, minzoom 12, width ~1.5 at z12 up to ~4 at z18 |
| `wr-cycleway-unpaved` | the `wr-cycleway` filter plus `surface == unpaved` | `#0B5FD9`, `line-dasharray` [2, 1.5], same widths, drawn over `wr-cycleway` |
| `wr-no-bikes` | `bicycle == no` | `#BDBDBD`, thin, `line-dasharray` [1, 2] |

OpenMapTiles normalises `surface` to `paved`/`unpaved`. Also set `line-color` to `#BDBDBD` on Liberty's existing motorway line layers (find them by their `class == motorway` filter), leaving casings alone.

Append `wr-bike-poi` (type `symbol`, `source-layer` `poi`) at the end of the layer list, filtered to the bicycle classes found in Step 1. Use the sprite's bicycle icon if one exists, otherwise a `text-field` of `{name}` with `#0B5FD9` text. If Step 1 found bicycle route networks, also append `wr-cycle-route-label` (symbol on `transportation_name`, filtered to those networks, showing `route_1_ref`). If not, don't add it.

- [ ] **Step 5: Run to verify the tests pass**

Same command. Expected: all six `CycleStyleTests` PASS.

- [ ] **Step 6: Record the data findings in `docs/SPEC.md`**

Add a short "Cycle Map style data" note under Architecture. Include: the Step 1 answers (bicycle route networks present or not; POI classes used), the sprite path that is pinned, and the refresh process. To refresh: re-fetch Liberty, reapply the `wr-*` layers and the motorway recolour, and rerun `CycleStyleTests`.

- [ ] **Step 7: Commit**

```bash
git add "Wheel Routes/Resources/WheelRoutesCycle.json" "Wheel RoutesTests/Features/CycleStyleTests.swift" docs/SPEC.md
git commit -m "feat: add bundled OpenFreeMap-based cycle map style"
```

---

### Task 2: Switch `MapStyleOption` and the Map screen to style sources

**Files:**
- Modify: `Wheel Routes/Features/Map/MapStyleOption.swift`
- Modify: `Wheel Routes/Features/Map/MapView.swift` (lines ~44, ~129-137, ~533, ~575-582)
- Modify: `Wheel Routes/Features/Map/MapStyleSheet.swift`
- Test: `Wheel RoutesTests/Features/MapStyleOptionTests.swift`
- Modify: `docs/SPEC.md` (Architecture line 20, Map screen section)

**Interfaces:**
- Consumes: the `WheelRoutesCycle.json` bundle resource (Task 1).
- Produces (in `MapStyleOption.swift`):
  ```swift
  enum MapLibreStyleSource: Equatable {
      case remote(URL)
      case bundled(resourceName: String)
      case generated(MapLibreStyleDocument)
      enum Error: Swift.Error, Equatable { case missingBundledStyle(String) }
      /// remote → the URL; bundled → bundle.url(forResource:withExtension: "json") or throws
      /// missingBundledStyle; generated → document.writeToTemporaryFile(named: temporaryFileName)
      func resolveURL(in bundle: Bundle = .main, temporaryFileName: String) throws -> URL
  }
  extension MapStyleOption {
      static let openFreeMapLibertyURL: URL     // https://tiles.openfreemap.org/styles/liberty
      static let cycleStyleResourceName: String // "WheelRoutesCycle"
      var mapLibreStyleSource: MapLibreStyleSource?  // nil for Apple cases
  }
  ```
- Removes: `mapLibreStyleDocument(thunderforestKey:)`, `requiresThunderforestKey`, and the `<key>` placeholder. `MapStyleSheet.init` loses its `thunderforestAPIKey` parameter.

- [ ] **Step 1: Rewrite the failing tests** in `MapStyleOptionTests.swift`

Keep `osmStylesAreNotApple`, `allCasesHaveDisplayNameAndDistinctThumbnailSymbol`, `osmStylesNavigateInTheirOwnStyle` and `appleStylesNavigateInCyclOSM` unchanged. Delete the Thunderforest and `requiresThunderforestKey` tests. Replace the rest with:

```swift
@Test func appleStylesHaveNoMapLibreStyleSource()            // mapLibreStyleSource == nil for all 3
@Test func osmStandardLoadsRemoteOpenFreeMapLiberty()
// == .remote(URL(string: "https://tiles.openfreemap.org/styles/liberty")!)
@Test func cycleMapLoadsTheBundledCycleStyle()               // == .bundled(resourceName: "WheelRoutesCycle")
@Test func cyclOSMIsAGeneratedRasterDocumentWithThreeSubdomains()
// case .generated(doc): doc.sources["raster-tiles"]?.tiles == the existing 3 a/b/c URLs;
// attribution contains "OpenStreetMap"
@Test func remoteSourceResolvesToItsOwnURL()
@Test func bundledSourceResolvesToAnExistingFileURL()
// .bundled("WheelRoutesCycle").resolveURL(temporaryFileName: "x"): isFileURL, file exists
@Test func missingBundledSourceThrows()
// #expect(throws: MapLibreStyleSource.Error.missingBundledStyle("NoSuchStyle")) { ... }
@Test func generatedSourceWritesValidJSONToDisk()
// port of styleDocumentWritesValidJSONToDisk using resolveURL(temporaryFileName: "test-cyclosm-style")
@Test func persistedRawValuesStillResolveToAStyle()
// for raw in ["osmStandard", "cycleMap", "cyclOSM"]: MapStyleOption(rawValue:) non-nil, mapLibreStyleSource non-nil
@Test func everyNavigationStyleResolvesToAURL()
// for every case: try navigationStyle.mapLibreStyleSource?.resolveURL(temporaryFileName: "nav-test-\(rawValue)") != nil
@Test func noStyleSourceReferencesThunderforest()
// remote URLs' absoluteString and generated tile templates, lowercased, never contain "thunderforest"/"apikey"
```

- [ ] **Step 2: Run to verify they fail**

Run with `-only-testing:"Wheel RoutesTests/MapStyleOptionTests"`.
Expected: compile FAIL (`MapLibreStyleSource` / `mapLibreStyleSource` not defined).

- [ ] **Step 3: Implement the Interfaces above in `MapStyleOption.swift`**

`tileURLTemplates` and `attribution` shrink to the CyclOSM case only. `.cyclOSM` returns `.generated(MapLibreStyleDocument(...))`, built as today without key substitution. Update the doc comments that mention Thunderforest. `navigationStyle` is unchanged.

- [ ] **Step 4: Run to verify the tests pass**

Same command. Expected: all `MapStyleOptionTests` PASS.

- [ ] **Step 5: Wire `MapView` and `MapStyleSheet`**

- `MapView`: delete `@Environment(\.thunderforestAPIKey)`. Have `updateOSMStyleCacheIfNeeded()` store `try? selectedMapStyle.mapLibreStyleSource?.resolveURL(temporaryFileName: selectedMapStyle.rawValue)`. Have `navigationStyleURL()` use the same with `temporaryFileName: "navigation-\(style.rawValue)"`. Update both doc comments, and the fallback comment in `map` ("style JSON hasn't been written yet" now also covers a bundled style failing to resolve). Call `MapStyleSheet(selection: mapStyleBinding)`.
- `MapStyleSheet`: remove `thunderforestAPIKey`, `placeholderThunderforestKey`, `isUnavailable`, the warning icon, the "Map style misconfigured" caption and the `.opacity` modifier.

- [ ] **Step 6: Build and run the full suite**

Run the full build/test command. Expected: build succeeds and every test passes. `APIKeyTests.testThunderforestAPIKeyLoadsFromBundle` still exists and may fail in a worktree with the placeholder key; Task 3 removes it.

- [ ] **Step 7: Update `docs/SPEC.md`**

- Line 20: OSM styles are now "CyclOSM (raster, generated style JSON), OSM Standard (OpenFreeMap Liberty, remote vector style) and Cycle Map (bundled vector style `WheelRoutesCycle.json`)", resolved through `MapLibreStyleSource`.
- Map screen section: remove any mention of key-gated or "misconfigured" styles.

- [ ] **Step 8: Commit**

```bash
git add "Wheel Routes/Features/Map" "Wheel RoutesTests/Features/MapStyleOptionTests.swift" docs/SPEC.md
git commit -m "feat: render OSM Standard and Cycle Map from OpenFreeMap vector styles"
```

---

### Task 3: Remove Thunderforest key plumbing

**Files:**
- Modify: `Wheel Routes/Networking/APIKey.swift` (delete `loadThunderforestKey()`; keep both private `loadKey` helpers, which `load()` uses)
- Modify: `Wheel Routes/App/AppEnvironment.swift` (delete `ThunderforestAPIKeyKey` and `thunderforestAPIKey`)
- Modify: `Wheel RoutesTests/Networking/APIKeyTests.swift` (delete `testThunderforestAPIKeyLoadsFromBundle`)
- Modify: `Wheel Routes.xcodeproj/APIKeyInfo.plist` (delete the `ThunderforestAPIKeyFileName` key/string pair)
- Modify: `Wheel Routes.xcodeproj/project.pbxproj` (delete both `CYCLESTREETS_THUNDERFOREST_KEY_FILE = …;` lines, Debug and Release)
- Delete: `Wheel Routes/Resources/ThunderforestAPIKey_dev.txt`
- Modify: `.gitignore` (delete both `ThunderforestAPIKey_live.txt` lines)
- Modify: `AGENTS.md` (CLAUDE.md is a symlink to it): delete the Thunderforest Secrets bullet. Rewrite the Ferrostar note's mention only if it names Thunderforest.
- Modify: `docs/REVIEW_CHECKLIST.md` line 31, `docs/SPEC.md` line 149

**Interfaces:**
- Consumes: Task 2 has already removed every use of `thunderforestAPIKey` in `MapView`/`MapStyleSheet`.
- Produces: nothing new.

- [ ] **Step 1: Write the failing check**

Run:
```bash
grep -rn -i thunderforest "Wheel Routes" "Wheel RoutesTests" "Wheel Routes.xcodeproj" .gitignore AGENTS.md docs/SPEC.md docs/REVIEW_CHECKLIST.md
```
Expected: matches (this is the failing state).

- [ ] **Step 2: Make the code and config edits listed under Files**

Untrack the key file in a way that is safe for the local real key: `git update-index --no-skip-worktree "Wheel Routes/Resources/ThunderforestAPIKey_dev.txt"` then `git rm --cached` it, then delete the working copy. Don't touch the untracked `Wheel Routes/Resources/ThunderforestAPIKey_live` file in the primary checkout: it's the user's to remove (it's mentioned in the hand-off).

- [ ] **Step 3: Re-run the grep**

Expected: no output, except in docs history (`docs/superpowers/**` is not searched and stays as historical record).

- [ ] **Step 4: Build and run the full suite**

Expected: build succeeds and all tests pass, with no Thunderforest test left.

- [ ] **Step 5: Commit**

```bash
git add -A "Wheel Routes" "Wheel RoutesTests" "Wheel Routes.xcodeproj" .gitignore AGENTS.md docs/SPEC.md docs/REVIEW_CHECKLIST.md
git commit -m "chore: remove Thunderforest API key plumbing"
```
Check with `git status` before committing that neither `APIKey_dev.txt` nor any real key is staged.

---

### Task 4: Simulator verification

**Files:** none, unless a check fails (fix it in the owning task's files, then rerun that task's tests).

- [ ] **Step 1: Run the app in the iPhone 17 simulator** with the real `APIKey_dev.txt`, and check each item:
  - [ ] OSM Standard shows Liberty; Cycle Map shows blue cycleways in Cambridge and central London; CyclOSM is unchanged.
  - [ ] Attribution (bottom-left) is tappable on both vector styles and credits OpenFreeMap / OpenMapTiles / OpenStreetMap.
  - [ ] Plan a route on Cycle Map: the green/yellow/red route lines are clearly distinct from the blue cycleways; street labels are readable.
  - [ ] Switching Apple ↔ Cycle Map ↔ OSM Standard keeps the viewport. Tracking behaves as SPEC describes (dropped across engines, kept within one).
  - [ ] Start navigation with Cycle Map selected, then with Apple Standard selected (expect CyclOSM). Both present a map that tilts and rotates. Use `-simulateNavigation`.
  - [ ] Network Link Conditioner "100% Loss" (or airplane mode) on a fresh install, select OSM Standard: no crash. Restore the network: the map loads.
  - [ ] The layers sheet shows no warning icons or "misconfigured" captions.

- [ ] **Step 2: Work through `docs/REVIEW_CHECKLIST.md`** and confirm SPEC.md reflects the final state.
