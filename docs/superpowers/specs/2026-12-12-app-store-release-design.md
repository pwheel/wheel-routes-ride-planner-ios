# App Store Release — Design

**Status:** Reviewed draft, awaiting Paul's approval
**Date:** 2026-12-12
**Scope:** Stage A (TestFlight) and Stage C (public App Store launch). Stage B (home screen, favourites and recents) appears only as a gate; it gets its own design.

## Intent

Paul wants Wheel Routes on their own phone without it expiring, and wants to share it with friends. A free Apple account can't do either: its builds stop working after 7 days and can't be shared through TestFlight.

**Success is:**

1. Paul has installed the app from the App Store, and it doesn't expire.
2. Friends can install it themselves, first through TestFlight and later from the App Store.
3. The home screen and favourites/recents are improved before the public sees the app.

### Non-goals

- Income of any kind: no price, ads or in-app purchases.
- Background navigation (#25), localization (#13) or a cycling vector style (#40).
- Automated uploads from CI. Archives are uploaded by hand from Xcode.

### Anti-goals

- Launching publicly before Stage B is done.
- Shipping without the permissions the services require, then having to pull the app.
- Publishing a real API key in this public repo.

## Approaches considered

| Approach | Trade-off | Outcome |
|---|---|---|
| **TestFlight first, then App Store** | Quick route to friends and real feedback. Builds expire after 90 days, so uploads must continue until launch | **Chosen by Paul** |
| Straight to the App Store | One release to prepare, but 7-day expiry continues until then, and friends' first try is the public version | Not chosen |
| TestFlight only | Least paperwork, but the 90-day uploads never end | Doesn't meet success point 1 |
| Unlisted (link-only) App Store app | Needs full App Review plus Apple's approval; aimed at staff, partners or event attendees | Ruled out |

## Where things stand

Checked against `main` @ `22f25d0`.

| Area | Today | Needed |
|---|---|---|
| Apple account | Free. `DEVELOPMENT_TEAM` is set, but to a free team | Paid membership |
| Licence | GPL v3 notice naming CycleStreets Ltd, which is wrong | Paul's copyright, plus an App Store exception |
| API key | Dev and live files hold the same key. A missing or blank live key silently falls back to the dev file | Release builds always contain a real key (A6), shown to work on a phone (A7) |
| Privacy | No policy, no in-app link, no app privacy manifest | All three |
| Credits | Settings links to CycleStreets, OpenStreetMap and Photon, but not the map providers | Add OpenFreeMap, OpenMapTiles and CyclOSM credits, a routing credit, a safety notice and open-source licences |
| Rerouting | Automatic whenever the rider leaves the route | CycleStreets' agreement, or a manual version |
| Devices | iPhone and iPad, iOS 26.5 or later | iPhone only (see Calls made) |
| Map credits | Shown on the Map screen, but **missing during navigation**: Ferrostar's map hides MapLibre's attribution button | Shown on both |
| Location prompt | Mentions only route start and end points | Also mentions navigation, the map and nearby search |
| Search privacy | Sends Photon the phone's exact position to rank results | Approximate position |
| App icon | Present | Nothing |

## Constraints

- **CycleStreets API** ([policy](https://www.cyclestreets.net/api/policy/)): free for free apps up to about 10,000 km/day of planned routes. Apps with "automated and regular re-planning during a route (i.e. a satnav-style application)" normally need a paid key; CycleStreets may waive this on request for low-volume use. Wheel Routes replans automatically when the rider leaves the route, so it probably falls under this rule. Requires an OpenStreetMap credit, a linked CycleStreets credit, and telling users they follow routes at their own risk.
- **Photon**: project use is allowed; heavy use is throttled. No availability guarantee.
- **OpenFreeMap**: commercial and app use allowed, no key. Attribution required. MapLibre supplies it, but only where its attribution button is visible. Its full credit is "OpenFreeMap © OpenMapTiles, Data from OpenStreetMap". Naming OpenFreeMap is optional under its terms; Paul wants it included.
- **CyclOSM** (the app's default map): donation-funded tiles run by OpenStreetMap France under a fair-use policy. Suitable for friends; needs checking before a public launch.
- **Apple:** guideline 5.1.1 needs a privacy policy linked in App Store Connect and in the app. Guideline 5.2.2 needs proof of permission for third-party services if asked. Uploads need Xcode 26 and the iOS 26 SDK or later.

---

## Stage A — TestFlight for Paul and friends

Owner key: **Paul** = only Paul can do it. **Code** = a change in this repo.

### A1. Correct the licence — Code, after Paul confirms

**Precondition:** Paul confirms that no code or artwork was copied from the old CycleStreets Objective-C app. If anything was, stop: CycleStreets' permission is needed first.

Steps:

1. Replace `LICENSE` with the full, unmodified GPL v3 text.
2. Add a `NOTICE` file with `Copyright (C) 2026 Paul Wheeler`, the standard GPL v3 "or later" notice, and an additional permission under GPL v3 section 7 allowing distribution through Apple's App Store and TestFlight under their standard terms.
3. Update the licence section of `README.md` to describe both.

Acceptance criteria:

- [ ] Paul's confirmation about copied material is recorded in the pull request.
- [ ] No current licence file or notice credits CycleStreets Ltd with the copyright. (Historical plans stay unchanged.)
- [ ] GitHub detects the licence as GPL-3.0.
- [ ] The App Store exception is in `NOTICE` and mentioned in `README.md`.

### A2. Join the Apple Developer Program — Paul

Steps:

1. Enroll as an **Individual** at developer.apple.com/programs/enroll, with the Apple ID already used in Xcode. Two-factor authentication must be on.
2. Pay the annual fee and accept the agreements.
3. Select the paid team in Xcode. If its ID differs from `M3FCVZWW33`, update `DEVELOPMENT_TEAM` for the app target in both configurations.

Acceptance criteria:

- [ ] The developer account page shows an active membership and its renewal date.
- [ ] `uk.slartibartfast.Wheel-Routes` is registered to the paid team.
- [ ] A Release build signs and runs on Paul's iPhone.

### A3. Ask CycleStreets about the app — Paul

Send one message describing the app (free, no ads, initially a few friends, later public) and ask:

1. The app replans automatically, but only when the rider leaves the route. Does the [re-planning rule](https://www.cyclestreets.net/api/policy/) apply, and if so, will you waive the paid key for low-volume use, now and after a public launch?
2. Is the key registered for this app and its current name?

Acceptance criteria:

- [ ] A written reply is saved outside the repo, where it can be shown to Apple.
- [ ] The outcome is applied before any friend is invited:
  - **Yes:** no code change.
  - **No, or no reply after 14 days:** do A4.

### A4. Manual rerouting — Code, only if A3 requires it

Replace automatic replanning with an "Off route" banner and a **Re-plan** button. This is a one-way replacement, not a switchable setting. If CycleStreets agrees later, restoring automatic rerouting is a separate change.

- **While off route:** guidance stays on the original route, so the rider can rejoin it.
- **After a tap:** the button is disabled until the request finishes. One tap makes one request.
- **If it fails:** the existing "Couldn't recalculate route" message appears and the button is available again. There is no automatic retry.

Acceptance criteria:

- [ ] Leaving the route sends no routing request until the rider taps Re-plan (unit tested).
- [ ] One tap sends exactly one request, and the new route is followed (unit tested).
- [ ] A failed request shows the error, keeps the session running and allows another tap (unit tested).
- [ ] The banner clears when the rider rejoins the route.
- [ ] `docs/SPEC.md` describes the new behaviour in the same commit.

### A5. Privacy policy, notices and manifest — Code

Steps:

1. Add `PRIVACY.md` to the repo. Its GitHub page is the policy URL. It states:
   - There are no accounts, ads, analytics or tracking.
   - Saved routes, locations and settings stay on the phone and go when the app is deleted.
   - Start and end points go to CycleStreets to plan routes. CycleStreets keeps planned routes, which is how saved routes are reloaded by ID.
   - Search text, and an approximate position if location is allowed, go to Photon.
   - Map providers (Apple, OpenFreeMap, OpenStreetMap France) see the phone's IP address and the area being viewed.
   - How to ask a question or request deletion.
2. Add an app `PrivacyInfo.xcprivacy`: no tracking, the `UserDefaults` required reason (`CA92.1`), and collected data matching C4.
3. In Settings → About, add: Privacy Policy, "Routing by CycleStreets" (linked), map credits (OpenFreeMap, OpenMapTiles and CyclOSM, each linked, beside the existing OpenStreetMap and Photon links), Source code, the safety notice, and Open-source licences (MapLibre, swiftui-dsl, Ferrostar and their bundled dependencies). Point the existing licence link at the repo's licence.
4. Show the safety notice once, before the first navigation session: routes are followed at your own risk; obey signs and road conditions. Start continues only after the rider accepts.
5. Set `ITSAppUsesNonExemptEncryption` to `NO`. The app only uses HTTPS.
6. Show map attribution on the navigation screen, clear of Ferrostar's banners and buttons.
7. Round the position sent to Photon to two decimal places (about 1 km). That is enough to rank nearby results.
8. Reword the location prompt to cover planning routes, showing position on the map, navigation and nearby search results.

Acceptance criteria:

- [ ] `PRIVACY.md` opens without signing in to GitHub, and every claim in it matches the code.
- [ ] Every new Settings row opens the right content.
- [ ] The safety notice appears before the first navigation session, not after it's accepted, and is always available in Settings (acceptance logic unit tested).
- [ ] The built app contains the manifest. (Apple checks its contents at upload; see A7.)
- [ ] Photon requests never contain a position more precise than two decimal places (unit tested).
- [ ] The location prompt covers every use of location in the app.
- [ ] Attribution can be reached on every OSM map style, in portrait and landscape, including navigation. OSM Standard credits OpenFreeMap, OpenMapTiles and OpenStreetMap; CyclOSM credits CyclOSM, OpenStreetMap France and OpenStreetMap.
- [ ] `docs/SPEC.md` covers the Settings and navigation changes.

### A6. Make the release build safe — Code

Steps:

1. Make a Release build fail if `APIKey_live.txt` is missing, blank or contains the placeholder. Debug builds keep working without it.
2. Keep `APIKey_dev.txt` out of Release builds.
3. Set the app to iPhone only.
4. Write `docs/RELEASING.md`: raise the build number, run tests, archive, check, upload, tag, and note the expiry date.

Acceptance criteria:

- [ ] A Release build fails with a clear message for each of the three bad-key cases, and succeeds with a real key.
- [ ] The archive contains `APIKey_live.txt` and not `APIKey_dev.txt`.
- [ ] CI still passes without a live key.
- [ ] No real key appears in the diff, the build log or git history.
- [ ] `docs/SPEC.md` → Secrets matches the new behaviour.

### A7. Upload and try it yourself — Paul

Steps:

1. In App Store Connect, create the app record: name "Wheel Routes", the bundle ID above, and a SKU. If the name is taken, choose another before going further.
2. Declare EU trader status. A free hobby app with no income points to non-trader; the decision is Paul's.
3. Follow `docs/RELEASING.md` to upload version 1.0.
4. Install it through TestFlight as an internal tester, then go for a ride.

Acceptance criteria:

- [ ] The build finishes processing with no unresolved warning emails from Apple, including any about the privacy manifest.
- [ ] Installed from TestFlight on Paul's iPhone, all of these work: search, current location, planning all three route types, saving and reloading a route and a location, GPX export, and every map style.
- [ ] One real ride is navigated from start to arrival, with voice, and includes leaving the route on purpose.
- [ ] No crashes on that ride. Any blocking problem is fixed and retested.

### A8. Invite friends — Paul

**Depends on:** A1–A7, including the A3 outcome.

Steps:

1. Create an external group and fill in the beta description, feedback email, contact details and "What to Test".
2. Submit the build for Beta App Review.
3. Share the public link, with a tester limit of 25. Tell friends it needs iOS 26.5 or later.

Acceptance criteria:

- [ ] Beta App Review approves the build.
- [ ] At least one friend installs from the link without help and plans a route.
- [ ] The build's expiry date is in Paul's calendar, with a reminder 14 days before.

**Stage A is done when** every A criterion is met (A4 only if it applied).

---

## Stage B — Improve the app (gate only)

The home screen and favourites/recents get their own design, starting from #8, #14 and #30 and friends' feedback.

Acceptance criteria for the gate:

- [ ] The Stage B design is approved, built, merged and tried by friends in TestFlight.
- [ ] A working TestFlight build is always available: a new one is uploaded before the current one expires.

---

## Stage C — Public App Store launch

**Depends on:** Stages A and B.

### C1. Check the services can take public traffic — Paul, with a possible code change

Steps:

1. Confirm A3's answer covers a public launch.
2. Ask OpenStreetMap France whether CyclOSM can be the default map in a public app, including during navigation.
3. If the answer is no, or there's no reply after 14 days, make OSM Standard (OpenFreeMap) the default. Navigation started from an Apple map style must switch too: it is hard-coded to CyclOSM today, separately from the default. If the answer rules out any use, remove CyclOSM.

Acceptance criteria:

- [ ] Each service has a saved written permission or a terms link, with the date checked.
- [ ] The default map, and the map used when navigating from an Apple style, both comply with the answer (unit tested if changed). People who already chose a map keep it, unless it was removed.

### C2. Final quality pass — Code

Acceptance criteria:

- [ ] The full test suite passes on the release commit.
- [ ] No open bug loses data, crashes the app or gives wrong navigation instructions.
- [ ] With no network, search, route planning, reloading a saved route and GPX export each show an error within 15 seconds. With location denied, the app explains how to allow it and a route can still be planned by searching.
- [ ] On Map, Itinerary, Saved and Settings, these can be done with VoiceOver, and at the largest non-accessibility text size with nothing cut off: plan a route, read its directions, save it, reload it, and change a setting. Ferrostar's own navigation screen is checked and problems are noted, but they don't block the launch.
- [ ] No placeholder text or dead links.

### C3. Store listing — drafts by agent, approved by Paul

Prepare the subtitle, description, keywords, Navigation category, support URL (the repo's Issues page), privacy policy URL, copyright line, and screenshots showing the Stage B design.

Acceptance criteria:

- [ ] Text and screenshots show only features in the submitted build.
- [ ] Screenshots meet Apple's required iPhone sizes on the day of submission.
- [ ] The listing credits CycleStreets, OpenStreetMap and OpenFreeMap, and doesn't suggest that any of them endorses the app.
- [ ] Paul has approved the final text.

### C4. Declarations — Paul

Steps:

1. **App privacy:** declare Precise Location and Search History as collected for app functionality, not linked to identity and not used for tracking. CycleStreets keeps planned routes, so this is the cautious answer.
2. Complete the age rating questionnaire.
3. Set the price to free and choose countries.

Acceptance criteria:

- [ ] The privacy answers, `PRIVACY.md` and the privacy manifest agree.
- [ ] App Store Connect shows no missing information.

### C5. Submit and release — Paul

Steps:

1. Upload the release build and put it through the A7 checks.
2. Add review notes: no login needed, an example start and end point, why location is used, that navigation runs only in the foreground, and a short video of navigation working.
3. Choose **manual release**, then submit.
4. If rejected, fix the cause and resubmit. If that changes the app's behaviour, update this spec.
5. Once approved, release it and tag the commit `v1.0`.

Acceptance criteria:

- [ ] The app is approved and can be found in the App Store.
- [ ] Paul has replaced the TestFlight version with the App Store version, and saved routes and locations are still there.
- [ ] A friend has installed it from the App Store.
- [ ] The release commit is tagged, and the membership renewal date is in Paul's calendar. If the membership lapses, the app is removed from sale.

**The release is done when** every C criterion is met.

---

## Order of work

```
A1 licence ─────────────┐
A2 membership ──────────┤
A3 ask CycleStreets ─A4?┼─ A7 upload + ride ─ A8 friends ─ Stage B ─ C1 ─ C2 ─ C3/C4 ─ C5
A5 privacy + notices ───┤
A6 release build ───────┘
```

A1, A2, A3, A5 and A6 can start in any order. Start A2 and A3 first, because they involve waiting. A7 doesn't have to wait for A3's reply; A8 does. If A4 is needed, upload a new build and repeat the A7 ride before A8.

## Risks

| Risk | Response |
|---|---|
| CycleStreets refuses automatic rerouting | A4 |
| "Wheel Routes" is taken | Found at A7; choose a new name before inviting friends |
| Material from the old app turns up | Stop at A1; ask CycleStreets or replace it |
| Photon throttles or goes away | Accepted for 1.0; search must show a clear error (C2) |
| The key is extracted from the app | Can't be fully prevented without a server. Ask CycleStreets for a new key and ship an update |
| Apple's rules change before Stage C | Recheck Apple's upcoming requirements at the start of C1 |

## Calls made (not decided by Paul)

1. **iPhone only for 1.0.** It avoids iPad testing and screenshots. iPad support can be added later, but is hard to withdraw once released.
2. **Keep iOS 26.5 as the minimum.** Lower it only if a friend's phone can't update.
3. **Keep GPL v3, with an App Store exception.** The repo is already public under the GPL.
4. **Enroll as an Individual.** It's simplest, but shows Paul's legal name as the seller.
5. **Host the privacy policy and support on GitHub.** No website needed, and no personal email published.
6. **Silence from a service counts as "no" after 14 days.**
7. **One key for dev and live is fine,** because both are the same app.

8. **Photon gets an approximate position,** rather than a policy that admits to sending the exact one.
9. **Manual rerouting, if needed, is a one-way replacement.** A switch would add code for a case that may never arise.
10. **Errors must appear within 15 seconds.** The system default is 60, which feels like a hang.

## Left to the builder

Exact wording and layout of notices and Settings rows, how the Release key check is implemented, how licence texts are gathered, and how screenshots are made.
