# Licence and Release Build Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** License the app under MPL 2.0, and make it impossible to ship a Release build without a real CycleStreets key.

**Architecture:** A build phase on the app target runs a small shell script that stops any non-Debug build whose `APIKey_live.txt` is unusable. A Release-only build setting keeps `APIKey_dev.txt` out of the bundle. `APIKey.load()` loses its live-to-dev fallback, so each configuration uses exactly one key file.

**Tech Stack:** Xcode project build settings and script phase, POSIX shell, Swift, Swift Testing.

**Spec:** [`2026-12-12-app-store-release-design.md`](../specs/2026-12-12-app-store-release-design.md), steps A1 and A6. Session rules: [`2026-12-12-app-store-release-coordination.md`](2026-12-12-app-store-release-coordination.md).

## Global Constraints

- The repo is public: no key may appear in the diff, git history, a build log or a script's output.
- Copyright line, verbatim: `Copyright (C) 2026 Paul Wheeler`.
- Debug builds and CI have no `APIKey_live.txt` and must keep working.
- `ENABLE_USER_SCRIPT_SANDBOXING` stays `YES`: every file the script phase reads must be a declared input.
- iOS 26.5 stays the minimum; bundle ID and `DEVELOPMENT_TEAM` don't change.
- `docs/SPEC.md` changes land in the same commit as the behaviour they describe.
- Historical documents under `docs/superpowers/` keep their GPL wording.
- Not here: Re-plan button, privacy policy or manifest, map credits, location permission text.
- Every `xcodebuild` call needs `-skipMacroValidation`; tests also use `-parallel-testing-enabled NO`, and only run when no other `xcodebuild` is running.

## Review Focus

1. A key file holding only spaces or newlines: counts as blank. Pinned in Task 2, step 5.
2. A real key with a trailing newline or Windows line ending: accepted by both the script and the app. Pinned in Task 2, steps 1 and 5.
3. The key goes bad after a good build: an incremental Release build must still fail. Pinned in Task 2, step 5, by reusing one DerivedData folder for every case.
4. A placeholder with extra text around it: rejected. Pinned in Task 2, step 5.
5. The live key is unusable but a dev key is present at run time: `load()` throws, and doesn't use the dev key. Pinned in Task 2, step 1.

---

### Task 1: MPL 2.0 licence (A1)

**Files:**
- Replace: `LICENSE` (the unmodified text from `https://www.mozilla.org/media/MPL/2.0/index.txt`)
- Create: `NOTICE`
- Modify: `README.md` (License section), `Wheel Routes/Features/Settings/SettingsView.swift` (About section), `docs/SPEC.md` (Settings section)

- [ ] **Step 1:** Replace `LICENSE`. Verify: SHA-256 is `3f3d9e0024b1921b067d6f7f88deb4a60cbe7a78e76c64e3f1d7fc3b779b9d04`, and the text matches SPDX's MPL-2.0 copy.
- [ ] **Step 2:** Create `NOTICE`: app name, the copyright line, then the MPL Exhibit A notice, reworded only to cover the whole project rather than one file.
- [ ] **Step 3:** In `README.md`, link to both `LICENSE` and `NOTICE` and name the copyright holder.
- [ ] **Step 4:** In Settings, replace the GPL link with `Link("Mozilla Public License 2.0", destination: URL(string: "https://www.mozilla.org/MPL/2.0/")!)`. Verify: the URL answers 200. This is view wiring, so it has no unit test.
- [ ] **Step 5:** Name the link in SPEC's Settings section.
- [ ] **Step 6:** Search tracked files outside `docs/superpowers/` for `GPL`, `GNU` and `CycleStreets Ltd`. Expected: only the MPL's own definition of "Secondary License" in `LICENSE`.
- [ ] **Step 7:** Commit.

### Task 2: One key file per configuration, checked at build time (A6 steps 1 and 2)

**Files:**
- Create: `scripts/check-release-api-key.sh`
- Modify: `Wheel Routes/Networking/APIKey.swift`, `Wheel Routes.xcodeproj/project.pbxproj`, `docs/SPEC.md` (Secrets), `AGENTS.md` (Secrets)
- Test: `Wheel RoutesTests/Networking/APIKeyTests.swift`

**Interfaces:**
- Produces: `static func load(from bundle: Bundle = .main) throws -> String`. `AppEnvironment` keeps calling `load()`.
- Produces: `scripts/check-release-api-key.sh`, which reads `CONFIGURATION` and `SRCROOT`. It exits 0 for `Debug` or a usable key, and otherwise prints one `error:` line and exits 1.

- [ ] **Step 1: Write the failing tests.** Each builds a temporary bundle whose Info.plist sets `APIKeyFileName` to `APIKey_live`.

```swift
@Test func loadsNamedFileAndTrimsIt()            // live "live-key\r\n", dev "dev-key" → "live-key"
@Test func missingLiveKeyDoesNotFallBackToDev()  // no live file, dev "dev-key" → throws .fileNotFound
@Test func blankLiveKeyDoesNotFallBackToDev()    // live " \n", dev "dev-key" → throws .empty
```

- [ ] **Step 2:** Add only the `from bundle:` parameter and run `APIKeyTests`. Expected: the two "does not fall back" tests fail because `load` returned `dev-key`.
- [ ] **Step 3:** Remove the fallback overload and rerun. Expected: all pass.
- [ ] **Step 4: Show the build problem.** With `APIKey_live.txt` moved away, run a Release build (command below). Expected before the fix: it succeeds, and the bundle holds `APIKey_dev.txt`.

```bash
xcodebuild build -project "Wheel Routes.xcodeproj" -scheme "Wheel Routes" -configuration Release \
  -destination "generic/platform=iOS" -derivedDataPath "$SCRATCH/dd" -skipMacroValidation CODE_SIGNING_ALLOWED=NO
```

- [ ] **Step 5: Add the guard.** Write the script. Add it as the app target's first build phase, "Check release API key", always run, environment hidden from the log, with the script and key file as declared inputs. Set `EXCLUDED_SOURCE_FILE_NAMES = APIKey_dev.txt` in the app target's Release settings. Then run the same build for each case:

| `APIKey_live.txt` | Expected |
|---|---|
| missing | fails: "is missing" |
| empty; only spaces and newlines | fails: "is blank" |
| `YOUR_API_KEY_HERE`; the same with text around it | fails: "still holds the placeholder" |
| real key; real key plus `\r\n` | succeeds; the bundle has the live file and not the dev file |

- [ ] **Step 6:** Run a Debug build with no live key file. Expected: it succeeds.
- [ ] **Step 7:** Search every saved build log for the key, without printing it. Expected: no match.
- [ ] **Step 8:** Rewrite SPEC → Secrets and the `APIKey_live.txt` line in `AGENTS.md`, then commit.

### Task 3: iPhone only (A6 step 3)

**Files:** Modify `Wheel Routes.xcodeproj/project.pbxproj`, `docs/SPEC.md` (Overview)

- [ ] **Step 1:** Set `TARGETED_DEVICE_FAMILY = 1` in all six target configurations, and remove both `INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad` lines.
- [ ] **Step 2:** Build Release. Expected: the built Info.plist has `UIDeviceFamily = [1]` and no iPad orientations.
- [ ] **Step 3:** State in SPEC that the app is iPhone only with iOS 26.5 as the minimum, and commit.

### Task 4: Release instructions (A6 step 4)

**Files:** Create `docs/RELEASING.md`; modify `README.md` (Setup: one line linking to it)

- [ ] **Step 1:** Write, in order: what you need first, raise the build number (`CURRENT_PROJECT_VERSION`), run tests, archive, check the archive (commands that show the key files present, the device family and the version, without printing the key), upload, tag, note the 90-day TestFlight expiry.
- [ ] **Step 2:** Run every local command in it, using an unsigned archive. Expected: each works as written.
- [ ] **Step 3:** Commit.

### Task 5: Final checks

- [ ] **Step 1:** Run the full test suite, UI tests included, and record the real result.
- [ ] **Step 2:** Run CI's command with the placeholder dev key and no live key. Expected: passes.
- [ ] **Step 3:** Search the branch diff and all git history for the real key, without printing it. Expected: no match.
- [ ] **Step 4:** Work through `docs/REVIEW_CHECKLIST.md`, get one fresh review of the branch, and fix what it finds.
- [ ] **Step 5:** Report each A1 and A6 criterion as met, not met or pending.

**Can't be checked here:** a signed App Store archive and upload (no paid membership yet), and GitHub's licence detection (only after this is on `main`).
