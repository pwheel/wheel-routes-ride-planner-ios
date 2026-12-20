# Wheel Routes privacy policy

_Last updated: 20 December 2026_

Wheel Routes is a free iPhone app for planning cycle routes and following them with turn-by-turn navigation. It's written and published by Paul Wheeler, and its source code is public at <https://github.com/pwheel/wheel-routes-ride-planner-ios>.

## In short

- There are no accounts, no ads, no analytics and no tracking. Wheel Routes doesn't collect information about you for itself, and it doesn't sell or share anything for advertising.
- To work, it has to send some things to the online services that plan routes, find places and draw maps. This page lists exactly what goes where.

## What stays on your phone

- **Favourite trips** (routes you keep with the heart): a name, the names of its start and end if they were known, the route type, its distance and time, and the CycleStreets route number used to reload it.
- **Places** (places you save, including Home and Work): the name you give each one, its position, and whether you marked it as Home or Work.
- **Recent trips:** the names and positions of the destination and start of routes you've planned, and when you planned them. This is a record of where you've been going, and it stays on your phone. At most 10 are kept, and the oldest drops off when there are more. You can delete them one by one from the list of recent trips (Recent trips → See all on the home screen), or clear them all in Settings.
- **Settings:** your default route type, units, chosen map style, whether navigation voice is muted, and whether you've accepted the safety notice.
- **Map tiles:** the map library keeps recently viewed map images on the phone so they load faster.

None of this is sent anywhere by Wheel Routes. It's removed when you delete the app. Like other app data, it's included in your iPhone's own backups (to iCloud or a computer) if you use them.

## Location

Wheel Routes asks to use your location only while you're using the app. It's used to show where you are on the map, to plan a route from where you are, to guide you during navigation, and to put nearby search results first. Navigation only runs while the app is open on screen. The app never uses your location in the background.

## What is sent to other services

Every request to an online service includes your phone's IP address and the standard technical details any app sends, such as the app and iOS version.

### CycleStreets (route planning)

[CycleStreets](https://www.cyclestreets.net) plans the routes. When you plan a route, Wheel Routes sends CycleStreets:

- the start and end points (your exact position, when the trip starts from your current location),
- the route type (quietest, balanced or fastest),
- the app's key, which identifies the Wheel Routes app, not you.

If you tap **Re-plan** during navigation, your current position and the destination are sent the same way. When you open a favourite trip or export a route as GPX, the app sends the route's number.

**CycleStreets keeps the routes it plans.** That's how a favourite trip can be reloaded later from its number. See the [CycleStreets privacy policy](https://www.cyclestreets.net/privacy/).

### Photon (place search)

[Photon](https://photon.komoot.io), a search service run by komoot using OpenStreetMap data, finds places as you type. Wheel Routes sends it:

- the text you type in the search box,
- if you've already allowed location access, an **approximate** position, rounded to about 1 km, so nearby places come first. Your exact position is never sent to Photon.

See [komoot's privacy policy](https://www.komoot.com/privacy).

### Map providers

The map is drawn from images and data downloaded as you look around. Whichever provider serves your chosen map style sees your IP address and the area of the map you're viewing, including the area along your route during navigation:

- **Apple** for the Apple map styles ([Apple's privacy policy](https://www.apple.com/legal/privacy/)),
- **[OpenFreeMap](https://openfreemap.org)** for OSM Standard,
- **[OpenStreetMap France](https://www.openstreetmap.fr)** for CyclOSM, which is also used for navigation whenever an Apple style is chosen.

## Children

Wheel Routes isn't aimed at children and doesn't knowingly collect anything from them.

## Questions and deletion requests

Wheel Routes holds nothing about you away from your phone, so deleting the app removes everything it stored. To ask a question about this policy, or for help asking CycleStreets, komoot or a map provider about data they hold, open an issue at <https://github.com/pwheel/wheel-routes-ride-planner-ios/issues>. Issues are public, so please don't post personal details there.

## Changes

If this policy changes, the new version will be published here with a new date. Its full history is in the repository.
