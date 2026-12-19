# Home screen, favourites and recent trips — Design

**Issues:** GitHub #8 (heart to save to favourites), #14 (favourites when tapping search), #30 (recent routes). #34 (choose on map) is out of scope.
**Date:** 2026-12-19
**Status:** Approved by Paul, 2026-12-19. Implementation plans not yet written (see Constraints)
**Release stage:** Stage B of [`2026-12-12-app-store-release-design.md`](2026-12-12-app-store-release-design.md) (on branch `docs/app-store-release-spec` until merged). The public launch (Stage C) waits for this.

## Intent

Wheel Routes has two jobs: planning a route, and **getting you from where you are to somewhere**. The first works reasonably well today. The second doesn't: every trip starts by typing a From address, even when the start is simply "here". The app also has no memory of where you've been, and saved places and routes sit two taps away in a separate tab.

Paul wants a home screen modelled on Citymapper's: one box for "where to?", one-tap shortcuts for Home, Work and saved places, then recent trips. Wheel Routes adds favourite trips below the recents, which Citymapper doesn't have.

**Success is:** opening the app and starting a route to a regular destination takes one or two taps and no typing, while planning between two other places stays possible.

### Goals

1. Trips start from the rider's current location by default.
2. Home, Work and saved places are one tap from the home screen.
3. The app remembers recent trips, and one tap plans the trip again from where you are now.
4. Favourite trips keep an exact route, and one tap brings it back.
5. Tapping the search box offers Home, Work, places and recents before you type (#14).

### Non-goals

- Choosing a point on the map (#34). It stays a separate issue.
- Syncing anything between devices, accounts or a server. Everything stays on the phone.
- Changes to turn-by-turn navigation itself, the route card's contents, or map styles.
- iPad layouts. Version 1.0 is iPhone only.

### Anti-goals

- Any design that needs a backend or user accounts.
- Losing or corrupting anyone's existing saved routes or saved places when they update.
- Breaking route framing, plan switching or the hand-off to navigation while restructuring the Map screen.
- Location history leaving the phone, or appearing anywhere except this app.

## Approaches considered

### Home screen layout

Paul compared three mockups.

| Layout | Trade-off | Outcome |
|---|---|---|
| **A. Citymapper-style:** small map on top, fixed panel below with Where to?, Home/Work/Places, Recent trips, Favourite trips | Everything visible at a glance; the map is small until a route is planned | **Chosen by Paul** |
| B. Apple Maps-style: big map, pull-up sheet | Familiar on iOS, but recents and favourites are one swipe away | Not chosen |
| C. Today's full map, with shortcut chips and a richer search dropdown | Smallest change, but the home screen still looks like a blank map | Not chosen |

### What a recent trip does

| Option | Outcome |
|---|---|
| **Re-plan from here:** a recent is a destination; tapping plans fresh from the current location (or from its own start, if it had one) | **Chosen by Paul**. Matches the "from where I am" use and gives all three route options |
| Repeat the exact start and end | Not chosen |

### What a favourite trip keeps

| Option | Outcome |
|---|---|
| **The exact route**, reloaded by its CycleStreets itinerary ID, as Saved Routes does today | **Chosen by Paul**. Recents cover "take me there again"; favourites cover "this route, the way I like it". Existing saved routes carry over unchanged |
| A pinned destination and route type, re-planned from here | Not chosen: overlaps with Places, and loses the exact line |

### Navigation shell

| Option | Outcome |
|---|---|
| **No tab bar; a gear button opens Settings** | **Chosen by Paul** |
| Drop the Saved tab, keep Home and Settings tabs | Not chosen |
| Keep the Saved tab for managing things | Not chosen: the same items would appear in two places |

### How it's built

| Option | Trade-off | Outcome |
|---|---|---|
| Add the home panel inside today's `MapView` | Least risk on the launch path, but `MapView.swift` (925 lines) keeps growing | Not chosen |
| **Split first, then panel:** first separate the map drawing from the screen that owns planning, with nothing visible changing; then build the home screen on the new structure | Better long-term structure, and once the tab bar goes there's no cross-tab hand-off to preserve. Adds a step, and the split touches route framing, which only a manual check covers | **Chosen by Paul** |
| A native iOS pull-up sheet over the map | It's layout B, and handles the keyboard and navigation hand-off worse than a fixed panel | Ruled out |

### Where the start is chosen

Paul's first sketch had a start line on the home panel. After the builder check raised how long a chosen start should last, Paul chose Citymapper's flow instead: the home screen always starts from the current location, a separate screen picks the destination, and the start is adjusted on the route screen. A chosen start lasts until the route is cleared.

## Constraints

- **Order of work.** Both parts wait for Stage A to merge (coordination packages 1–3 all touch the Map, Navigation or Settings screens). The split (Part 1) changes nothing visible, so it doesn't need friends' feedback; it can start as soon as Stage A is merged. The home screen (Part 2) also waits for friends' TestFlight feedback (see "Waiting for friends' feedback").
- **Persistence stays JSON files in `Documents/`**, as `RouteStore` and `LocationStore` do today. Files written by the current version must load in the new one with nothing lost. New fields are optional when decoding.
- **Location permission is still never requested at launch.** The app asks in context, the first time a trip needs the current location, as `MapViewModel.useCurrentLocation(as:)` does today.
- **Privacy.** Recent trips are location history. They're stored only in the app's own files, never sent anywhere, and can be cleared. This keeps the App Store privacy answers from Stage A valid ("data not collected"). The files are included in the phone's normal device backups like the rest of `Documents/`; that's acceptable.
- **CycleStreets usage.** Tapping a recent plans three routes, as any new search does today. Favourites reload one route by ID. Neither adds automatic or background requests.
- **The implementation plans come later.** Part 1 is planned once Stage A has merged. Part 2 is planned only after friends' feedback has been weighed against the list at the end of this document.
- Project conventions in `AGENTS.md` apply: Swift Testing, TDD for logic, view-only wiring is build-verified plus manually checked, and `docs/SPEC.md` is updated in the same commit as each change.

---

## Part 1 — Split the Map screen (no visible change)

### Purpose

`MapView` currently both draws the map (two engines: Apple `Map` and MapLibre, routes, markers, scrub marker, heading capture, camera) and runs the planning screen (search, overlays, route card, alerts, navigation hand-off, route framing). Part 2 adds a third bottom-panel state and removes the tabs. Doing that inside one 925-line view mixes a redesign with a delicate refactor. Part 1 does only the refactor, so a regression in framing or navigation can't hide inside the redesign.

### Shape

- A **screen** view (working name `HomeView`, which may stay named `MapView` in Part 1 if that keeps the diff smaller) owns `MapViewModel`, the overlays, search, the route card, alerts, route framing and the navigation hand-off.
- A **map component** (working name `RouteMapView`) draws the map for the selected style. It receives what to draw (route options, selected plan, from/to markers, scrub position) and the camera bindings, and reports taps, heading changes and MapLibre's content inset back up. It holds no planning state.
- Where the line falls for camera state and route framing is the builder's call. The requirement is that framing still measures the overlays exactly as `RouteFraming` does today.

### Acceptance criteria (Part 1)

- [ ] `MapView.swift` no longer contains the map-engine drawing code; it lives in its own component file(s).
- [ ] No user-visible change: same screens, same tabs, same controls, same behaviour.
- [ ] All existing tests pass unchanged (tests may only be moved or renamed, not weakened).
- [ ] The manual route-framing check listed in `docs/SPEC.md` → Map → Route framing passes on an iPhone 17 simulator, for CyclOSM and Apple Standard: planning, plan switching, saved-route reload (including while tracking and at accessibility text size), landscape, and search focus leaving the camera alone.
- [ ] Starting navigation, the Re-plan button from Stage A, the compass, recenter and layers buttons, and the elevation scrubber all behave as before on both styles.
- [ ] `docs/SPEC.md` describes the new structure.

---

## Part 2 — Home screen, favourites and recent trips

### The app shell

- The `TabView` goes. The app opens on the home screen inside a single `NavigationStack`.
- A **gear button** at the top of the home screen opens Settings (pushed or as a sheet: builder's call).
- The Saved tab, `SavedRoutesView`'s and `SavedLocationsView`'s tab entry, and the cross-tab hand-off (`pendingMapJourney`, `pendingPlaceSelection`) go away. Everything is now reached from within the one stack, so the screen can act on a selection directly. `docs/SPEC.md` → "Cross-tab hand-off pattern" is rewritten or removed accordingly.

### The flow

The flow follows Citymapper's, which Paul showed in screenshots: **home → choose a destination → the route, with the start adjustable there.**

```
 Home                      Choose destination           Route
┌──────────────────┐     ┌──────────────────┐     ┌──────────────────┐
│ ⚙                │     │ ‹ 🔍 Where to?|  │     │ ‹                │
│   map (●)        │     │ [Recent][Places] │     │  map, 3 routes   │
│                  │ ──▶ │ 🏠 Home          │ ──▶ │  framed          │
├──────────────────┤     │ 📍 Mill Road Cafe│     ├──────────────────┤
│ 🔍 Where to?     │     │ 📍 Grantchester  │     │ Start ● Current  ✕│
│ [Home][Work][⭐] │     │ …                │     │ End   Mill Rd Cafe│
│ RECENT TRIPS     │     │   (keyboard)     │     │ legend · summary │
│ FAVOURITE TRIPS  │     └──────────────────┘     │ ♥   [Start ▶]    │
└──────────────────┘                              └──────────────────┘
       Home / Work / a recent / a favourite go straight to Route
```

**The map is always full-screen** behind everything, as it is today. The home panel and the route card are solid cards over its lower part, so the home state looks like layout A, but route framing measures them as bottom overlays exactly as it does today, and the map never changes size between states. (Builder-check finding, Claude's call.)

### Home state (no route planned)

```
┌─────────────────────────┐
│ ⚙                       │
│       map, centred      │
│      on you (●)    ◎ ▤  │  ← recenter, layers (compass when rotated)
├─────────────────────────┤
│ 🔍 Where to?            │
│ [🏠 Home] [💼 Work] [⭐ Places]
│ RECENT TRIPS            │
│ 🕘 To Mill Road Cafe   › │
│ 🕘 Station → Grantchester│
│ FAVOURITE TRIPS         │
│ ♥ Commute via Coldhams  │
└─────────────────────────┘
```

The panel is fixed (not a draggable sheet) and scrolls if its content doesn't fit, which matters at large text sizes and in landscape. It has no start line: the start is always the current location when you leave home, and you adjust it on the route screen. (Claude's call, following Paul's Citymapper flow.)

1. **Where to?** Opens the destination screen.
2. **Home / Work / Places.**
   - Tapping Home or Work goes straight to the route screen, planning from the current location to it.
   - If Home or Work isn't set, the button reads "Set home" / "Set work" and tapping it opens a search to choose one. The chosen place is saved and labelled.
   - Long-pressing Home or Work offers Change and Remove.
   - Places opens the saved-places list. Tapping a place goes to the route screen, planning from the current location to it. (Today's From/To dialog goes.)
3. **Recent trips:** the newest 3. A "See all" link opens the full list (up to 10). Tapping one goes straight to the route screen.
4. **Favourite trips:** the newest 3. A "See all" link opens the full list. Tapping one goes straight to the route screen.

Empty states: with no recents, the section shows one line such as "Trips you plan will appear here". With no favourites: "Tap ♥ on a route to keep it here". Exact wording is the builder's call.

### Choose-destination screen

- A full screen with a back button and a search field, focused with the keyboard up.
- **Before you type** (#14), two tabs: **Recent** (recent destinations, newest first) and **Places** (Home and Work if set, then saved places). Recent is selected by default.
- **Once you type**, results from the existing Photon search (same debounce and location bias) replace the tabs. Each result keeps today's bookmark button to save it as a place.
- Choosing anything goes to the route screen and plans from the current location to it.
- Citymapper's third (calendar) tab has no equivalent here and isn't included.

### Route screen (a route is planned)

- The map shows the three routes as today and frames the selected one.
- The bottom card holds, top to bottom:
  - a **Start** row: "Current location" or the chosen place's name, with ✕ to reset it to the current location;
  - an **End** row with the destination's name;
  - today's route card: the plan legend, the summary with the elevation scrubber, the Re-plan button from Stage A where it applies, **a heart** (see Favourites, #8), and Start navigation.
- **Tapping the Start row** opens the choose-start screen: the same as the choose-destination screen, but with "Current location" pinned first. Choosing a start re-plans.
- **Tapping the End row** opens the choose-destination screen again. Choosing re-plans from the same start.
- **Back (‹)** clears the route and returns home. Itinerary stays available as today.
- **The start lasts until the route is cleared** (Paul's decision). A start you choose stays while you adjust the destination or switch route types. Going back home or relaunching the app resets it to the current location.
- A recent with its own start ("Station → Grantchester") or a favourite opens with its own start in the Start row.
- Route framing, plan switching, the map controls and navigation all behave as today. Today's search bar and From/To picker at the top of the Map screen go.
- **Planning starts as soon as the route screen opens**, with no extra "go" tap like Citymapper's arrow. Planning three routes costs one tap less and the routes are what the rider came for; while they load, the map shows the start and end markers. (Claude's call; Paul may prefer Citymapper's confirm step.)

### Location access

- **Not yet asked** (every new install): the app still treats the start as the current location, and asks for permission in context the first time the route screen needs it, as `useCurrentLocation(as:)` does today. Never at launch. (Builder-check finding, Claude's call.)
- **Denied:** the route screen's Start row reads "Choose a start", no plan is made until one is chosen, and today's "Location Access Needed" alert with Open Settings is shown once on arriving at the route screen.

### Recent trips

**What's recorded.** A trip is recorded when planning succeeds for at least one route type, whether it came from search, a shortcut, a place or a recent. Reloading a favourite doesn't record a recent.

**What a recent holds** (new model, working name `RecentTrip`):
- `id`, `plannedAt: Date`
- `destination`: name and coordinate
- `start`: name and coordinate, or none, meaning "from the current location"
- No route type and no CycleStreets ID: tapping a recent always plans all three types fresh, and pre-selects the default route type from Settings, as any new search does.

**Duplicates.** A new trip with the same destination and the same start as an existing recent replaces it and moves to the top. "Same" means coordinates within about 50 m, and both starts being "current location" counts as the same start. The exact matching rule is the builder's call, but it must be tested.

**Limits.** The newest 10 are kept; older ones are dropped. Home shows 3.

**Display.** From the current location: "To Mill Road Cafe". From a chosen start: "Station → Grantchester". A secondary line may show how long ago it was planned (builder's call).

**Tapping** plans from the current location to the destination, or from the recent's own start if it has one.

**Managing.** The "See all" list supports swipe to delete. Settings gets **Clear recent trips** (with a confirmation).

**Storage.** A new JSON file in `Documents/` (for example `recent_trips.json`), same pattern as `RouteStore`.

### Favourite trips

Favourites are today's saved routes, shown on the home screen.

- **Model.** `SavedRoute` keeps every existing field. It gains optional `startName` and `endName`, decoded with defaults so existing `saved_routes.json` files load unchanged.
- **Adding.** The heart on the route card asks for a name, pre-filled with a default: "To ⟨end⟩" when the start is the current location, otherwise "⟨start⟩ → ⟨end⟩". Leaving it as is keeps the default. The route saved is the selected route type, by CycleStreets itinerary ID, as Itinerary's Save does today.
- **Already a favourite.** When the selected route (same itinerary ID and route type) is already a favourite, the heart is filled. Tapping a filled heart offers Remove from favourites.
- **Itinerary's Save button** goes. The heart is the one way to add a favourite. (Builder may keep a heart in Itinerary's toolbar too if that's simpler, but not a second, different save flow.)
- **Tapping a favourite** reloads that exact route by ID (today's `SavedRoutesViewModel.reload(route:)`), shows it with its own start and end markers, and frames it. Start navigation guides from the rider's position as it does today.
- **Order.** Newest first.
- **Managing.** The "See all" list supports swipe to delete and rename.
- **Existing saved routes** appear as favourites with their existing names. Their markers still read "Start" and "End" because no names were stored. New favourites use `startName`/`endName` for the markers.

### Saved places, Home and Work

- **Model.** `SavedLocation` gains an optional `label` with two values, home and work, decoded with a default so existing `saved_locations.json` files load unchanged.
- At most one place carries each label. Setting Home when one exists moves the label to the new place. Removing Home clears the label; the place itself stays in Places unless it was created only to be Home (builder's call on that detail).
- The Places list supports swipe to delete and rename (renaming places is a long-standing roadmap item in `docs/SPEC.md`).
- Places are still added from search results with the bookmark button, and now also by setting Home or Work.

### Settings

- Reached from the gear button.
- Gains **Clear recent trips**.
- Otherwise unchanged by this design (Stage A adds the privacy, credits and licence content).

### Acceptance criteria (Part 2)

Shell
- [ ] The app has no tab bar and opens on the home screen; a gear button opens Settings and you can return from it.
- [ ] The cross-tab hand-off state (`pendingMapJourney`, `pendingPlaceSelection`) is gone, and `docs/SPEC.md` no longer describes it as current.

Starting from where you are
- [ ] With location access granted, choosing any destination opens the route screen and plans from the current location with no further input; the Start row reads "Current location".
- [ ] Tapping the Start row and choosing a place re-plans from that place, and the row shows its name; ✕ or "Current location" in the start search switches back.
- [ ] A chosen start survives changing the destination and switching route types, and resets to the current location after Back or a relaunch.
- [ ] Location permission is never requested at launch. With access not yet asked, the first trip asks in context; with access denied, the Start row reads "Choose a start" and the existing "Location Access Needed" alert is shown.

Shortcuts and search
- [ ] With Home set, one tap on Home opens the route screen planning from the current location to Home. Same for Work.
- [ ] With Home not set, the button reads "Set home", and choosing a place sets it; the label survives relaunching the app.
- [ ] Long-pressing Home or Work offers Change and Remove.
- [ ] Places lists saved places, and tapping one opens the route screen planning to it.
- [ ] Where to? opens the choose-destination screen with the keyboard up, showing Recent and Places tabs before typing; typing shows Photon results with the bookmark button.

Recents
- [ ] Each successful plan adds a recent at the top; a repeat of the same start and destination moves the existing entry to the top instead of duplicating it (unit tested, including the "both from current location" case).
- [ ] At most 10 recents are kept; home shows the newest 3, and "See all" shows the rest.
- [ ] Tapping a recent from the current location re-plans from where the rider is now; a recent with its own start re-plans from that start. Both show all three route types.
- [ ] Reloading a favourite doesn't create a recent.
- [ ] Recents can be deleted individually, and Settings → Clear recent trips removes them all after confirmation.
- [ ] Recents survive relaunching the app.

Favourites
- [ ] The route card shows a heart. Tapping it saves the selected route with a pre-filled, editable name, and the heart fills.
- [ ] A filled heart offers removal, and removing empties it.
- [ ] Home shows the newest 3 favourites; "See all" lists all, with swipe to delete and rename.
- [ ] Tapping a favourite reloads that exact route (same itinerary ID and route type), framed, with its stored start and end names on the markers.

Migration
- [ ] A `saved_routes.json` and a `saved_locations.json` written by the current release load in the new build with every entry and field intact (unit tested with fixture files in today's format), and those routes appear as favourites.

Route state and regressions
- [ ] On the route screen, the home panel gives way to the Start and End rows and the route card; Back returns to the home state with the route cleared.
- [ ] The map stays full-screen in every state; only the cards over it change.
- [ ] Route framing, plan switching, the elevation scrubber, Re-plan, navigation, map styles and the map controls behave as before (same manual check as Part 1, run on the new home screen).
- [ ] The home panel is usable at the largest accessibility text size and in landscape (it scrolls; nothing is cut off or unreachable), and its buttons have VoiceOver labels.

Docs
- [ ] `docs/SPEC.md` describes the new shell, home screen, models (`RecentTrip`, the new `SavedRoute` and `SavedLocation` fields), stores and Settings item.
- [ ] Release-design step C3 screenshots will show this design (no work here, just a reminder for Stage C).

## Left to the builder

- Names of new types and files, and whether Part 1 renames `MapView`.
- Where the line falls between the screen and the map component for camera and framing state (Part 1), within the requirement that framing behaves exactly as today.
- Settings as a push or a sheet.
- Exact copy for empty states, buttons and confirmation dialogs.
- Whether recents show a "how long ago" line.
- The exact coordinate-matching rule for duplicate recents (about 50 m), as long as it's tested.
- How the panel adapts in landscape, as long as it meets the acceptance criterion.
- Whether to split Part 2 into several pull requests, for example models and stores first, then the shell, then the panel.

## Waiting for friends' feedback

The Part 2 build starts only after friends have tried the Stage A TestFlight build. Revisit these points against what they say before planning Part 2:

1. **Is "start from here" the main way they use it?** If friends mostly plan between two other places, choosing the start only on the route screen may feel buried.
2. **Home / Work / Places:** the right three shortcuts, or would they rather see their saved places listed directly?
3. **How many recents** to show on home (3) and keep (10), and whether a recent should be recorded on planning (this design) or only when navigation starts.
4. **Favourite naming and order:** whether the default names make sense, and whether people want to reorder favourites (not in this design).
5. **"Choose on map" (#34):** whether friends ask for it; if so, it's a candidate for Stage B or straight after launch.
6. **Planning straight away vs a confirm step:** whether the route screen should wait for a "go" tap, as Citymapper's does.
7. **The small map on the home state:** whether the panel takes too much of the screen.
8. **The gear button:** whether people find Settings without a tab bar.
9. Anything friends report about saving routes and places today, since this design replaces both flows.

Part 1 doesn't wait for feedback, only for Stage A to merge.
