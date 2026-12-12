# Releasing Wheel Routes

How to build a version and upload it to TestFlight or the App Store. Archives are uploaded by hand from Xcode, not from CI.

## Before your first release

- A paid Apple Developer Program membership, with its team selected in Xcode (target **Wheel Routes** → **Signing & Capabilities**).
- An app record for `uk.slartibartfast.Wheel-Routes` in App Store Connect.
- The real CycleStreets API key in `Wheel Routes/Resources/APIKey_live.txt`, on one line with nothing else in the file. Git ignores this file, so each new checkout or worktree needs its own copy. The repo is public: never commit the key or paste it into an issue.

## 1. Prepare the commit

1. On a branch, raise **Build** (`CURRENT_PROJECT_VERSION`) for the **Wheel Routes** target. Apple rejects a build number already used for the same version.
2. Raise **Version** (`MARKETING_VERSION`) too if this version is already on the App Store.
3. Merge the branch, then check out `main` and pull. `git status` should show no changes.

## 2. Run the tests

```bash
xcodebuild test -project "Wheel Routes.xcodeproj" -scheme "Wheel Routes" -destination "platform=iOS Simulator,name=iPhone 17" -skipMacroValidation -parallel-testing-enabled NO
```

Stop if anything fails.

## 3. Archive

In Xcode, choose **Any iOS Device (arm64)** as the destination, then **Product → Archive**.

The archive uses the Release configuration. Its first step checks the API key, and stops the build with one of these messages:

| Message says `APIKey_live.txt` | Fix |
|---|---|
| is missing | Create the file, or copy it from another checkout |
| is blank | Put the key in it |
| still holds the placeholder | Replace `YOUR_API_KEY_HERE` with the key |

The check can't tell whether CycleStreets accepts the key. Step 6 does that.

## 4. Check the archive

In Xcode's Organizer, right-click the archive and choose **Show in Finder**. Set `ARCHIVE` to its path:

```bash
ARCHIVE="/path/to/Wheel Routes.xcarchive"
```

List the key files. Only `APIKey_live.txt` should appear:

```bash
find "$ARCHIVE" -name "APIKey_*.txt"
```

Show the version, build number and supported devices. `UIDeviceFamily` should contain only `1` (iPhone):

```bash
plutil -p "$ARCHIVE/Products/Applications/Wheel Routes.app/Info.plist" | grep -A 2 -E "CFBundleShortVersionString|CFBundleVersion|UIDeviceFamily"
```

## 5. Upload

In the Organizer, select the archive, then **Distribute App → App Store Connect**. Wait for Apple's email saying that processing has finished, and fix anything it warns about.

## 6. Try it

Install the build through TestFlight. Search for a place, then plan a route: route planning only works if the key is valid.

## 7. Tag the commit

Use the version and build number you uploaded, for example version 1.0, build 1:

```bash
git tag -a v1.0-build1 -m "Version 1.0, build 1"
```

```bash
git push origin v1.0-build1
```

The commit released on the App Store also gets a plain version tag, such as `v1.0`.

## 8. Note the expiry date

A TestFlight build stops working 90 days after upload. Put the date in your calendar, with a reminder 14 days before, and upload a new build before then. App Store versions don't expire.
