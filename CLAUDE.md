# Notes for Claude

- The owner has no Mac. All building and testing happens in GitHub Actions (`.github/workflows/ci.yml`); there is no Swift toolchain in the cloud container, so CI is the only compile check.
- The Xcode project is generated from `project.yml` with XcodeGen. Edit `project.yml`, never a `.xcodeproj`.
- Keep testable logic in `SquadKit` (pure Swift, no UIKit/EventKit) and cover it in `SquadKitTests`.
- Never upload calendar event details. The calendar only pre-fills a person's own answer; only the times they send are shared.
- The app's display name is iSquad (logo "7/7"); targets and bundle IDs keep the internal name Squad.
- CI screenshots: launch arguments `-onboarded YES|NO` and `-startScreen home|newdate|pick|date|place|now|settings|plans` open specific screens.
- Swift language mode is 5 for now to avoid strict-concurrency failures that can't be checked locally.
