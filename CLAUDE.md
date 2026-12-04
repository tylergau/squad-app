# Notes for Claude

- There is no Swift toolchain in the cloud container, so GitHub Actions (`.github/workflows/ci.yml`) is the only compile check from here. The owner has a Mac with Xcode for installing on a phone, but isn't a developer.
- The Xcode project is generated from `project.yml` with XcodeGen. Edit `project.yml`, never a `.xcodeproj`.
- Keep testable logic in `SquadKit` (pure Swift, no UIKit/EventKit) and cover it in `SquadKitTests`.
- Never upload calendar event details. The calendar only pre-fills a person's own answer; only the times they send are shared.
- The app's display name is iSquad (logo and app icon "iS"); targets and bundle IDs keep the internal name Squad.
- CI screenshots: launch arguments `-onboarded YES|NO`, `-welcomeStep hello|name|squad|partner|look|permissions` and `-startScreen home|newdate|pick|date|place|now|settings|plans|invite|join|create|squad` (`settings` is My settings, `squad` is squad settings) open specific screens. Screenshot runs use the sample squad and never save.
- People can be in many squads (`Squad` in SquadKit), joined by a twelve-character, case-sensitive invite code shown as XXXX-XXXX-XXXX. Nothing is hard-coded to one group; `SampleSquad` is only for screenshots and the demo code TheS-quad-7777.
- Swift language mode is 5 for now to avoid strict-concurrency failures that can't be checked locally.
- Freemium (same as One Less Decision): free users can be in one squad; creating or joining another needs iSquad Pro, a one-time non-consumable `com.tylergau.squad.pro` (StoreKit 2). Rules in `SquadKit/Pro.swift`, store in `App/Services/ProStore.swift`, details and App Store Connect steps in `docs/pro-unlock.md`. Launch argument `-proUnlocked YES|NO` fixes Pro for screenshots (screenshot runs default to free); `-startScreen pro` opens the Pro sheet.
