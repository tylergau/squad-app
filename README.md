# iSquad

An iPhone app for one friend group to plan hangouts. Three request types: **Anyone free?** (In / Maybe / Out for right now, tonight, tomorrow or a picked day), **Find a date** (the requester sets a range; everyone taps the mornings, afternoons and nights they're free) and **Pick a place** (a vote on places from Apple Maps, on its own or attached to either). Requests can go to everyone or a sub-group, and nudges only go to people who haven't answered.

Plan: https://claude.ai/artifact/UN5pzev8k8NcA9HEfmFyL8

## Layout

| Folder | What it is |
| --- | --- |
| `SquadKit/` | Shared logic used by the app and the extension: requests, answers, best overlap, quick fills, nudge rule, sub-groups, partners, calendar-to-slot suggestions, the iMessage payload |
| `SquadKitTests/` | Unit tests for SquadKit |
| `App/` | The SwiftUI app: welcome wizard, Home, the three composers, request screens, time picker, Apple Maps search, Add to Calendar, group settings |
| `MessagesExtension/` | The iMessage extension: "Anyone free?" with In / Maybe / Out answered in the chat; Find a date and Pick a place open the app |
| `project.yml` | XcodeGen spec; the `.xcodeproj` is generated, not committed |

## Building

Nobody on the team needs a Mac. GitHub Actions (`.github/workflows/ci.yml`) generates the project with XcodeGen, builds the app and extension for the iPhone simulator, and runs the tests on every push and pull request.

On a Mac: `brew install xcodegen && xcodegen generate && open Squad.xcodeproj`.

## Privacy rules

- Calendar events are read only on the phone, to pre-fill your own answer. Only the times you send are shared.
- Partners can fill in each other's times.

Requests currently live on the phone with sample data; the shared backend (Firebase) comes next.
