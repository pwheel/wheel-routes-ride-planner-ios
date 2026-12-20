# App Store Release — Coordination

**Design:** [`2026-12-12-app-store-release-design.md`](../specs/2026-12-12-app-store-release-design.md). It holds the steps and acceptance criteria; this file only says who does what, and in what order.

One coordinator session starts each work package in its own session, checks the result against the design, and keeps the table below up to date.

## Work packages

| # | Package | Design steps | Starts after | Status |
|---|---|---|---|---|
| 1 | Licence and release build | A1, A6 | Now | Merged (#41) |
| 2 | Re-plan button | A4 | 1 is merged | Merged (#42) |
| 3 | Privacy, credits and notices | A5 | 2 is merged | In review |
| 4 | Stage B design: home screen, favourites, recents | B | Any time: design only, no app code | Not started |
| 5 | Stage B build | B | 3 is merged, 4 is approved, friends have tried the TestFlight build (Paul started it early, on 3's branch) | In progress |
| 6 | Launch readiness | C1–C3 | 5 is merged and tried by friends | Not started |

**Paul's own steps:** A2 (membership) now; A7 (upload and ride) after package 3; A8 (friends) after A7; C4 and C5 at the end.

## Why code packages run one at a time

- Packages 1 and 3 both change `SettingsView.swift` and `project.pbxproj`.
- Packages 2 and 3 both change `NavigationScreen.swift`.
- All three change `docs/SPEC.md`.
- Parallel `xcodebuild test` runs kill each other, because every worktree builds the same bundle ID.

## Rules for each package session

1. Work in your own worktree and branch. Do only your package's steps.
2. The design is approved, so don't redesign. Write an implementation plan with superpowers:writing-plans, commit it, then carry it out in the same session.
3. A new worktree has a placeholder API key. Copy the real one from the main checkout as `AGENTS.md` describes, and never print or commit it.
4. Before running tests, check that no other `xcodebuild test` is running. Use `-parallel-testing-enabled NO`.
5. Work through `docs/REVIEW_CHECKLIST.md` before finishing.
6. Ask Paul before pushing or opening a pull request. Never merge it yourself.
7. If the design is wrong or unclear, stop and ask rather than guessing.
8. Finish with: the branch, each acceptance criterion as met or not met with its evidence, and anything left for Paul. Put the branch and any unmet criteria first.
