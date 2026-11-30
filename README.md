# Squad

An iPhone app for one friend group to share availability (morning, afternoon or night) and plan hangouts, with an iMessage extension for proposals and votes.

Plan: https://claude.ai/artifact/UN5pzev8k8NcA9HEfmFyL8

## Layout

| Folder | What it is |
| --- | --- |
| `SquadKit/` | Shared logic used by the app and the extension: slots, calendar-to-slot suggestions, group grid, partner permissions, the iMessage proposal payload |
| `SquadKitTests/` | Unit tests for SquadKit |
| `App/` | The SwiftUI app: Home (Tonight + best times), Group grid, My availability |
| `MessagesExtension/` | The iMessage extension: post a proposal bubble, view one when tapped |
| `project.yml` | XcodeGen spec; the `.xcodeproj` is generated, not committed |

## Building

Nobody on the team needs a Mac. GitHub Actions (`.github/workflows/ci.yml`) generates the project with XcodeGen, builds the app and extension for the iPhone simulator, and runs the tests on every push and pull request.

On a Mac: `brew install xcodegen && xcodegen generate && open Squad.xcodeproj`.

## Privacy rules

- Calendar events are read only on the phone. Only morning/afternoon/night status the person chooses to share ever leaves it.
- Sharing is with the whole group. Confirmed partners can edit each other's shared slots, but never see each other's calendar or private suggestions.
