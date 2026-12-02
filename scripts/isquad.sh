#!/bin/bash
# Installs the latest iSquad on the iPhone plugged into this Mac.
#
#   isquad              build the latest code and put it on the phone
#   ISQUAD_BRANCH=main isquad    use a different branch
#   ISQUAD_TEAM=ABCDE12345 isquad      set the signing team by hand (saved for next time)
#   ISQUAD_BUNDLE=com.example.isquad isquad   set the bundle ID by hand (saved for next time)
#
# One-time setup (GitHub CLI login and this command) is in README.md.
# Everything lives in ~/.isquad; delete that folder to start over.

set -euo pipefail

REPO="tylergau/squad-app"
HOME_DIR="$HOME/.isquad"
BIN="$HOME_DIR/bin"
GH="$BIN/gh"
SRC="$HOME_DIR/src"
BUILD="$HOME_DIR/build"
LOG="$HOME_DIR/build.log"
mkdir -p "$BIN"

say() { printf '\n\033[1;38;5;202m▸ %s\033[0m\n' "$*"; }
fail() { printf '\n\033[1;31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

[ -x "$GH" ] || GH="$(command -v gh || true)"
[ -n "$GH" ] || fail "GitHub CLI isn't set up. Run the one-time setup from the iSquad thread first."
"$GH" auth status >/dev/null 2>&1 || fail "Not signed in to GitHub. Run: $GH auth login --web"
xcode-select -p >/dev/null 2>&1 || fail "Xcode isn't installed."

# Which branch: the one asked for, else the work branch, else main.
BRANCH="${ISQUAD_BRANCH:-}"
if [ -z "$BRANCH" ]; then
  if "$GH" api "repos/$REPO/branches/scaffold-app" >/dev/null 2>&1; then BRANCH="scaffold-app"; else BRANCH="main"; fi
fi

# Keep this command up to date with the repo (once per run).
if [ -z "${ISQUAD_UPDATED:-}" ]; then
  NEW="$HOME_DIR/isquad.new"
  if "$GH" api -H "Accept: application/vnd.github.raw" "repos/$REPO/contents/scripts/isquad.sh?ref=$BRANCH" > "$NEW" 2>/dev/null \
     && [ -s "$NEW" ] && ! cmp -s "$NEW" "$BIN/isquad"; then
    chmod +x "$NEW" && mv "$NEW" "$BIN/isquad"
    ISQUAD_UPDATED=1 ISQUAD_BRANCH="$BRANCH" exec "$BIN/isquad" "$@"
  fi
  rm -f "$NEW"
fi

say "Downloading the latest iSquad ($BRANCH)"
rm -rf "$SRC" && mkdir -p "$SRC"
"$GH" api "repos/$REPO/tarball/$BRANCH" > "$HOME_DIR/src.tgz" || fail "Couldn't download the code."
tar -xzf "$HOME_DIR/src.tgz" -C "$SRC" --strip-components 1
rm -f "$HOME_DIR/src.tgz"

XCODEGEN="$HOME_DIR/xcodegen/bin/xcodegen"
if [ ! -x "$XCODEGEN" ]; then
  say "Getting XcodeGen (first time only)"
  curl -fsSL -o "$HOME_DIR/xcodegen.zip" https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip
  rm -rf "$HOME_DIR/xcodegen" && unzip -qo "$HOME_DIR/xcodegen.zip" -d "$HOME_DIR"
  rm -f "$HOME_DIR/xcodegen.zip"
  [ -x "$XCODEGEN" ] || fail "XcodeGen download didn't work."
fi

# Signing team: saved, given, or read from this Mac's Apple Development certificate.
TEAM="${ISQUAD_TEAM:-$(cat "$HOME_DIR/team" 2>/dev/null || true)}"
if [ -z "$TEAM" ]; then
  TEAM="$(security find-certificate -a -c "Apple Development" -p 2>/dev/null \
    | openssl x509 -noout -subject 2>/dev/null | sed -nE 's/.*OU ?= ?([A-Z0-9]{10}).*/\1/p' | head -1 || true)"
fi
[ -n "$TEAM" ] || fail "No signing team found. Open Xcode once, sign in under Xcode › Settings › Accounts, then try again."
echo "$TEAM" > "$HOME_DIR/team"

# Bundle ID: saved, given, or the one Xcode already made a profile for, else the default.
BUNDLE="${ISQUAD_BUNDLE:-$(cat "$HOME_DIR/bundle" 2>/dev/null || true)}"
if [ -z "$BUNDLE" ]; then
  for f in "$HOME"/Library/Developer/Xcode/UserData/Provisioning\ Profiles/*.mobileprovision \
           "$HOME"/Library/MobileDevice/Provisioning\ Profiles/*.mobileprovision; do
    [ -f "$f" ] || continue
    id="$(security cms -D -i "$f" 2>/dev/null | plutil -extract Entitlements.application-identifier raw -o - - 2>/dev/null || true)"
    id="${id#*.}"
    case "$id" in
      com.tylergau.*.messages|com.tylergau.*.kit|*\**) ;;
      com.tylergau.*) BUNDLE="$id"; break ;;
    esac
  done
fi
BUNDLE="${BUNDLE:-com.tylergau.squad}"
echo "$BUNDLE" > "$HOME_DIR/bundle"
if [ "$BUNDLE" != "com.tylergau.squad" ]; then
  sed -i '' "s/com\.tylergau\.squad/$BUNDLE/g" "$SRC/project.yml"
fi

say "Making the Xcode project"
(cd "$SRC" && "$XCODEGEN" generate --quiet) || fail "XcodeGen failed."

# The first connected iPhone: devicectl (Xcode 15+), else xctrace.
UDID=""; NAME=""
JSON="$HOME_DIR/devices.json"
if xcrun devicectl list devices --json-output "$JSON" >/dev/null 2>&1; then
  get() { plutil -extract "result.devices.$1.$2" raw -o - "$JSON" 2>/dev/null || true; }
  for i in 0 1 2 3 4 5 6 7 8 9; do
    platform="$(get $i hardwareProperties.platform)"
    [ -n "$platform" ] || [ -n "$(get $i identifier)" ] || break
    [ "$platform" = "iOS" ] || continue
    [ "$(get $i connectionProperties.tunnelState)" = "unavailable" ] && continue
    UDID="$(get $i hardwareProperties.udid)"
    NAME="$(get $i deviceProperties.name)"
    [ -n "$UDID" ] && break
  done
fi
if [ -z "$UDID" ]; then
  LINE="$(xcrun xctrace list devices 2>/dev/null \
    | awk '/^== Devices ==/{on=1; next} /^== /{on=0} on' \
    | grep -E '\([0-9.]+\) \([0-9A-Fa-f-]+\)$' | grep -v -i 'mac' | head -1 || true)"
  if [ -n "$LINE" ]; then
    UDID="$(echo "$LINE" | sed -E 's/.*\(([0-9A-Fa-f-]+)\)$/\1/')"
    NAME="$(echo "$LINE" | sed -E 's/ \([0-9.]+\) \([0-9A-Fa-f-]+\)$//')"
  fi
fi
[ -n "$UDID" ] || fail "No iPhone found. Plug it in, unlock it, and tap Trust if it asks."
NAME="${NAME:-your iPhone}"

say "Building for $NAME (takes a minute or two)"
if ! xcodebuild -project "$SRC/Squad.xcodeproj" -scheme Squad -configuration Debug \
      -destination "id=$UDID" -derivedDataPath "$BUILD" \
      -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
      DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic \
      build > "$LOG" 2>&1; then
  grep -E "error:|Signing|provisioning" "$LOG" | sort -u | tail -20
  fail "Build failed. Copy the lines above (or $LOG) into the iSquad thread."
fi

APP="$BUILD/Build/Products/Debug-iphoneos/Squad.app"
[ -d "$APP" ] || fail "Build finished but the app wasn't where expected."

say "Installing on $NAME"
xcrun devicectl device install app --device "$UDID" "$APP" >/dev/null || fail "Install failed. Make sure the phone is unlocked."
xcrun devicectl device process launch --device "$UDID" "$BUNDLE" >/dev/null 2>&1 || true

say "Done. iSquad is on $NAME."
