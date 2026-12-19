# Privacy, Credits and Notices (A5) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship release step A5: a privacy policy, a privacy manifest, credits and licences in Settings, a one-time safety notice before navigation, map attribution during navigation, an approximate position for Photon, a reworded location prompt and the encryption declaration.

**Architecture:** Map credits become data on `MapStyleOption` (`credits: [MapCredit]`), shared by the navigation screen's new attribution menu and Settings. Safety-notice acceptance is a small `UserDefaults`-backed store injected into `MapViewModel`, which gates the Start button. Licence texts ship as bundled `.txt` resources shown by a new Settings screen. Info.plist keys stay in the app target's build settings.

**Tech Stack:** SwiftUI, Swift Testing, Ferrostar 0.57.0 (`navigationViewInnerGrid`), MapLibre swiftui-dsl 0.25.0.

**Spec:** `docs/superpowers/specs/2026-12-12-app-store-release-design.md`, step A5 and Constraints. Coordination rules: `docs/superpowers/plans/2026-12-12-app-store-release-coordination.md`.

## Global Constraints

- Photon gets a position rounded to two decimal places (about 1 km), never more precise.
- OSM Standard credits OpenFreeMap, OpenMapTiles and OpenStreetMap ("OpenFreeMap © OpenMapTiles, Data from OpenStreetMap"); CyclOSM credits CyclOSM, OpenStreetMap France and OpenStreetMap.
- Contact is the repo's Issues page (`https://github.com/pwheel/wheel-routes-ride-planner-ios/issues`), never a personal email.
- Policy URL: `https://github.com/pwheel/wheel-routes-ride-planner-ios/blob/main/PRIVACY.md` (live once merged to `main`).
- Privacy manifest: `NSPrivacyTracking` false, no tracking domains, `NSPrivacyAccessedAPICategoryUserDefaults` reason `CA92.1`, collected data Precise Location and Search History, purpose App Functionality, not linked, not tracking (matches C4).
- `ITSAppUsesNonExemptEncryption = NO`.
- `docs/SPEC.md` changes go in the same commit as the code they describe.
- Tests: `-skipMacroValidation -parallel-testing-enabled NO`, and check no other `xcodebuild test` is running first.

## Review Focus

1. A coordinate exactly on a rounding boundary or negative (west of Greenwich, `-0.1278`) must round, not truncate, and print without float noise (`-0.13`, not `-0.13000000000000001`). Test in Task 1.
2. A rider who cancels the safety notice must not be marked as accepted, and the next Start tap shows it again. Test in Task 2.
3. An existing user upgrading has never seen the notice: absent key means not accepted. Test in Task 2.
4. Apple map styles have no MapLibre attribution of their own, but navigation from them renders CyclOSM, so navigation must use the *navigation* style's credits, not the selected style's. Test in Task 3.
5. The attribution button must stay reachable in landscape, where Ferrostar moves its banner to the side. Manual check in Task 5.

---

### Task 1: Approximate position for Photon (A5.7)

**Files:**
- Modify: `Wheel Routes/Search/PhotonEndpoint.swift`
- Test: `Wheel RoutesTests/Search/PhotonEndpointTests.swift`

**Interfaces:**
- Produces: `PhotonEndpoint.search(query:near:)` unchanged in signature; `lat`/`lon` now hold at most two decimals.

- [ ] **Step 1: Write failing tests** — replace `searchBuildsCorrectURLWithBias` with:
  - `searchRoundsBiasToTwoDecimals`: `(52.2053, 0.1218)` → `items["lat"] == "52.21"`, `items["lon"] == "0.12"`.
  - `searchRoundsNegativeBias`: `(51.5074, -0.1278)` → `"51.51"`, `"-0.13"`.
  - `searchBiasNeverHasMoreThanTwoDecimals`: for a grid of coordinates (latitudes −89.999…89.999, longitudes −179.999…179.999 with odd fractional parts), every `lat`/`lon` value's fractional part after `.` has `count <= 2`.
- [ ] **Step 2: Run and see them fail** (`52.2053` is sent today).
- [ ] **Step 3: Implement** a private `static func approximate(_ degrees: CLLocationDegrees) -> String` formatting with `String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), degrees)`; use it for both items. Update the doc comment to say why (privacy, Paul's choice).
- [ ] **Step 4: Run, see green.**
- [ ] **Step 5: Commit** with the SPEC "Search" paragraph updated (`lat`/`lon` rounded to two decimals).

### Task 2: Safety notice acceptance (A5.4 logic)

**Files:**
- Create: `Wheel Routes/Features/Navigation/SafetyNotice.swift`
- Modify: `Wheel Routes/Features/Map/MapViewModel.swift`
- Test: `Wheel RoutesTests/Features/SafetyNoticeTests.swift`, `Wheel RoutesTests/Features/MapViewModelTests.swift`

**Interfaces:**
- Produces:
  - `enum SafetyNotice { static let title: String; static let message: String }` — the one copy of the wording, used by the alert and Settings.
  - `struct SafetyNoticeAcceptance { init(defaults: UserDefaults = .standard); var isAccepted: Bool { get }; func accept(); static let defaultsKey = "safetyNoticeAccepted" }`
  - `MapViewModel.init(..., safetyNotice: SafetyNoticeAcceptance = SafetyNoticeAcceptance())` (last parameter, defaulted).
  - `MapViewModel.isPresentingSafetyNotice: Bool`
  - `MapViewModel.requestNavigationStart() -> Bool` — `true` if accepted; otherwise sets `isPresentingSafetyNotice = true` and returns `false`.
  - `MapViewModel.acceptSafetyNotice()` — records acceptance, clears `isPresentingSafetyNotice`.
  - `MapViewModel.declineSafetyNotice()` — clears `isPresentingSafetyNotice` only.

Copy (exact):
- title: `Ride safely`
- message: `Routes are suggestions, and you follow them at your own risk. Always obey traffic signs and signals, and judge road and path conditions for yourself. Don't handle your phone while riding.`

- [ ] **Step 1: Write failing tests** using `UserDefaults(suiteName: "SafetyNoticeTests-\(UUID())")!`:
  - `newInstallIsNotAccepted`: fresh suite → `isAccepted == false`.
  - `acceptPersistsAcrossInstances`: `accept()` on one instance → a new instance on the same suite reports `true`.
  - In `MapViewModelTests`: `startRequiresSafetyNoticeFirstTime` (returns `false`, `isPresentingSafetyNotice == true`); `acceptingNoticeAllowsLaterStarts` (after `acceptSafetyNotice()`, flag false and `requestNavigationStart() == true` without presenting); `decliningNoticeDoesNotAccept` (after `declineSafetyNotice()`, flag false and next `requestNavigationStart()` presents again).
- [ ] **Step 2: Run and see them fail** (types don't exist).
- [ ] **Step 3: Implement** as above.
- [ ] **Step 4: Run, see green.**
- [ ] **Step 5: Commit** together with Task 5's UI if done in one go; otherwise commit with SPEC's `MapViewModel` bullet updated.

### Task 3: Map credits as data

**Files:**
- Modify: `Wheel Routes/Features/Map/MapStyleOption.swift`
- Test: `Wheel RoutesTests/Features/MapStyleOptionTests.swift`

**Interfaces:**
- Produces:
  - `struct MapCredit: Equatable, Identifiable { let name: String; let url: URL; var id: String { name } }` with static constants `.openFreeMap` (`https://openfreemap.org`), `.openMapTiles` (`https://openmaptiles.org`), `.openStreetMap` (name `OpenStreetMap contributors`, `https://www.openstreetmap.org/copyright`), `.cyclOSM` (`https://www.cyclosm.org`), `.openStreetMapFrance` (`https://www.openstreetmap.fr`).
  - `MapStyleOption.credits: [MapCredit]` — OSM Standard `[.openFreeMap, .openMapTiles, .openStreetMap]`; CyclOSM `[.cyclOSM, .openStreetMapFrance, .openStreetMap]`; Apple styles `[]` (MapKit shows its own legal link).

- [ ] **Step 1: Failing tests**: `osmStandardCreditsOpenFreeMapOpenMapTilesAndOSM`, `cyclOSMCreditsCyclOSMOSMFranceAndOSM`, `everyNavigationStyleHasCredits` (for every case, `option.navigationStyle.credits` is non-empty and contains `.openStreetMap`).
- [ ] **Step 2: See them fail. Step 3: Implement. Step 4: Green.** Commit with Task 4/5 (no SPEC change on its own).

### Task 4: Settings About, credits and licences (A5.3)

**Files:**
- Modify: `Wheel Routes/Features/Settings/SettingsView.swift`
- Create: `Wheel Routes/Features/Settings/LicensesView.swift` (list + text screen), `Wheel Routes/Features/Settings/SafetyNoticeView.swift`
- Create resources: `Wheel Routes/Resources/Licenses/MapLibreNative-LICENSE.txt` (MapLibre Native iOS `platform/ios/LICENSE.md` at tag `ios-v6.28.0`, the version in `Package.resolved`, which includes its bundled third-party notices), `MapLibreSwiftUIDSL-LICENSE.txt` (swiftui-dsl 0.25.0 `LICENSE.md`), `Ferrostar-LICENSE.txt` (Ferrostar 0.57.0 `LICENSE.txt`).

Rows:
- **About:** Version; Privacy Policy (policy URL); Source Code (repo URL); Safety Notice (→ `SafetyNoticeView`, showing `SafetyNotice.title`/`message`); Mozilla Public License 2.0 (existing); Open-Source Licences (→ `LicensesView`).
- **Credits:** Routing by CycleStreets (`https://www.cyclestreets.net`); Map data © OpenStreetMap contributors; Search by Photon; then the five map `MapCredit`s not already listed, labelled `Map style by OpenFreeMap`, `Map tiles schema: OpenMapTiles`, `CyclOSM map style`, `CyclOSM tiles by OpenStreetMap France`.
- `LicensesView`: one row per bundled file (MapLibre Native, MapLibre SwiftUI DSL, Ferrostar), each opening the text in a scrolling, selectable, monospaced-free `Text` split by paragraph in a `LazyVStack` (the MapLibre file is ~2,200 lines). A footer row "Ferrostar's Rust core dependencies" links to `https://github.com/stadiamaps/ferrostar/blob/0.57.0/common/Cargo.lock`. Missing resource shows "Licence text not found." rather than crashing.

Build-verify only (SettingsView is on SPEC's build-verify list); manual check that every row opens the right content. Commit with SPEC's Settings paragraph updated.

### Task 5: Safety notice UI and navigation attribution (A5.4 UI, A5.6)

**Files:**
- Modify: `Wheel Routes/Features/Map/MapView.swift`, `Wheel Routes/Features/Navigation/NavigationScreen.swift`

**Interfaces:**
- Consumes: Task 2's `requestNavigationStart()`, `acceptSafetyNotice()`, `declineSafetyNotice()`, `isPresentingSafetyNotice`; Task 3's `credits`.
- Produces: `ActiveNavigation` gains `let credits: [MapCredit]`, set from `selectedMapStyle.navigationStyle.credits` in `MapView.startNavigation()`.

- [ ] Start button: `if vm.requestNavigationStart() { startNavigation() }`. Alert titled `SafetyNotice.title`, message `SafetyNotice.message`, buttons `Cancel` (cancel role → `declineSafetyNotice()`) and `Accept and Start` (→ `acceptSafetyNotice()` then `startNavigation()`).
- [ ] Navigation: Ferrostar's `NavigationMapView` hard-codes `.mapControls { }`, so MapLibre's own attribution button can't be restored from outside. Add a `Menu` in Ferrostar's free `bottomLeading` inner-grid slot (same `.navigationViewInnerGrid` call as `topCenter`), a circular `info.circle` button styled like Ferrostar's controls, accessibility label "Map credits", listing `© <name>` as `Link`s. Bottom-leading keeps it clear of the top banner, the 180 pt off-route card (top centre), the trailing camera/mute/zoom buttons and the bottom trip-progress bar.
- [ ] Manual check (iPhone 17 simulator, `-simulateNavigation` and live): OSM Standard and CyclOSM, portrait and landscape, both on the Map screen (existing MapLibre button) and in navigation (new menu); the menu lists the right credits and each link opens; off-route card and menu don't overlap. Notice shows on first Start only; Cancel leaves it unaccepted.
- [ ] Commit with SPEC's Map (Start button) and Navigation (banners) paragraphs and Test coverage known-gaps updated.

### Task 6: Info.plist, manifest and policy (A5.1, A5.2, A5.5, A5.8)

**Files:**
- Modify: `Wheel Routes.xcodeproj/project.pbxproj` (app target, Debug and Release)
- Create: `Wheel Routes/PrivacyInfo.xcprivacy`, `PRIVACY.md`

- [ ] `INFOPLIST_KEY_NSLocationWhenInUseUsageDescription = "Wheel Routes uses your location to show where you are on the map, plan routes from or to where you are, guide you during navigation, and rank nearby search results first."` in both configurations.
- [ ] `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` in both. Verify it reaches the built `Info.plist` (`plutil -p`); if Xcode drops it (as it does for unknown keys, see SPEC → Secrets), add it to `APIKeyInfo.plist` instead.
- [ ] Manifest per Global Constraints. Verify it's at the root of the built `.app`.
- [ ] Required-reason check: grep app sources, and `nm -u` the built app binary (which statically links Ferrostar's Swift and Rust code and swiftui-dsl) for file-timestamp, boot-time, disk-space and keyboard APIs (`stat`, `fstat`, `lstat`, `getattrlist*`, `statfs`, `statvfs`, `mach_absolute_time`, `systemUptime`, `activeInputModes`, `creationDate`, `modificationDate`). MapLibre is a dynamic framework with its own manifest (file timestamp C617.1, boot time 35F9.1, UserDefaults CA92.1). Add a category only if the binary uses one; record the finding in SPEC.
- [ ] `PRIVACY.md`: each claim checked against code — no accounts/ads/analytics/tracking; saved routes (`Documents/saved_routes.json`), locations and settings (`UserDefaults`) stay on the phone, included in device backups, removed with the app; CycleStreets gets start/end coordinates, plan type and the app's key per request, the itinerary ID on reload and GPX export, the rider's position on Re-plan, and keeps planned routes (that's how saved routes reload by ID); Photon (run by komoot) gets search text as typed and, only if location is already allowed, a position rounded to ~1 km; Apple, OpenFreeMap and OpenStreetMap France see IP address and the map area; MapLibre caches tiles on the phone; every request carries the IP address and the system's standard app/OS version header. Contact and deletion via Issues, plus links to CycleStreets' and komoot's privacy policies.
- [ ] SPEC: Overview/Secrets-adjacent note on the manifest and Info keys; coordination table: package 2 "Merged (#42)", package 3 "In review". Commit.

### Task 7: Verify

- [ ] Full suite (`xcodebuild test … -skipMacroValidation -parallel-testing-enabled NO`), real result recorded.
- [ ] Work through `docs/REVIEW_CHECKLIST.md`; hand-over note in the shared notes folder.
