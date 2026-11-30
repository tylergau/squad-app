# Notes for Claude

- The owner has no Mac. All building and testing happens in GitHub Actions (`.github/workflows/ci.yml`); there is no Swift toolchain in the cloud container, so CI is the only compile check.
- The Xcode project is generated from `project.yml` with XcodeGen. Edit `project.yml`, never a `.xcodeproj`.
- Keep testable logic in `SquadKit` (pure Swift, no UIKit/EventKit) and cover it in `SquadKitTests`.
- Never upload calendar event details. Only `Slot` status (free/maybe/busy per morning/afternoon/night) may leave the device, and only per the person's `SharingLevel`.
- Swift language mode is 5 for now to avoid strict-concurrency failures that can't be checked locally.
