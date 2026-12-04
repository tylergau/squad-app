# iSquad

An iPhone app for planning hangouts with your squads. Three request types: **Anyone free?** (In / Maybe / Out for right now, tonight, tomorrow or a picked day), **Find a date** (the requester sets a range; everyone taps the mornings, afternoons and nights they're free) and **Pick a place** (a vote on places from Apple Maps, on its own or attached to either). Requests can go to everyone or a sub-group, and nudges only go to people who haven't answered.

Plan: https://claude.ai/artifact/UN5pzev8k8NcA9HEfmFyL8

## Layout

| Folder | What it is |
| --- | --- |
| `SquadKit/` | Shared logic used by the app and the extension: requests, answers, best overlap, quick fills, nudge rule, sub-groups, partners, calendar-to-slot suggestions, the iMessage payload |
| `SquadKitTests/` | Unit tests for SquadKit |
| `App/` | The SwiftUI app: welcome wizard, Home, the three composers, request screens, time picker, Apple Maps search, Add to Calendar, group settings |
| `MessagesExtension/` | The iMessage extension: "Anyone free?" with In / Maybe / Out answered in the chat; Find a date and Pick a place open the app |
| `StoreKit/` | Local StoreKit test file for the iSquad Pro purchase, used when running from Xcode |
| `docs/` | Notes, including [iSquad Pro](docs/pro-unlock.md) |
| `project.yml` | XcodeGen spec; the `.xcodeproj` is generated, not committed |

## Building

GitHub Actions (`.github/workflows/ci.yml`) generates the project with XcodeGen, builds the app and extension for the iPhone simulator, and runs the tests on every push and pull request.

### Put it on your iPhone (Mac with Xcode)

One-time setup: paste this into Terminal. It downloads the GitHub CLI into `~/.isquad`, signs you in to GitHub in the browser, and installs the `isquad` command.

```sh
mkdir -p ~/.isquad/bin && cd ~/.isquad && V=$(curl -sI https://github.com/cli/cli/releases/latest | grep -i '^location' | sed 's#.*/v##' | tr -d '\r') && A=$(uname -m | sed 's/x86_64/amd64/') && curl -fsSL -o gh.zip "https://github.com/cli/cli/releases/download/v$V/gh_${V}_macOS_$A.zip" && unzip -qo gh.zip && cp gh_*_macOS_*/bin/gh bin/ && rm -rf gh.zip gh_*_macOS_* && bin/gh auth login --hostname github.com --git-protocol https --web && bin/gh api -H 'Accept: application/vnd.github.raw' 'repos/tylergau/squad-app/contents/scripts/isquad.sh?ref=scaffold-app' > bin/isquad && chmod +x bin/isquad && { grep -q isquad/bin ~/.zshrc 2>/dev/null || echo 'export PATH="$HOME/.isquad/bin:$PATH"' >> ~/.zshrc; } && bin/isquad
```

After that, plug in and unlock the phone and run `isquad`. It downloads the latest code, generates the project, signs it with your team, builds, installs and opens the app. See `scripts/isquad.sh`.

The double-clickable **Install iSquad** app is built from `scripts/install-isquad-launcher.applescript` with `osacompile`; it closes its Terminal window when the install works.

## iSquad Pro

Free users can be in one squad. **iSquad Pro**, a one-time in-app purchase, lets you be in as many as you like. How it works, how to test it, and the App Store Connect setup are in [docs/pro-unlock.md](docs/pro-unlock.md).

## Privacy rules

- Calendar events are read only on the phone, to pre-fill your own answer. Only the times you send are shared.
- Partners can fill in each other's times.

Requests currently live on the phone with sample data; the shared backend (Firebase) comes next.
