#!/bin/zsh
# Builds a notarized disk image: build/wdrive-<version>.dmg (version from Resources/Info.plist),
# and installs the app in it to /Applications.
#   --publish        also create a draft GitHub release v<version> with the DMG attached (needs gh)
#   --no-notarize    stop before notarizing, to check the build and the disk image locally
#   --stage          build in build/release without installing or restarting anything
#
# Notarization reads credentials stored in the keychain once with:
#   xcrun notarytool store-credentials wdrive --apple-id <apple-id> --team-id <team-id>
# (it asks for an app-specific password from account.apple.com). WDRIVE_NOTARY_PROFILE picks
# another profile name.
set -euo pipefail
cd "${0:A:h}/.."

PUBLISH=0; NOTARIZE=1; OUT=build
BUILD_ARGS=(--release --no-install)
for arg in "$@"; do
  case "$arg" in
    --publish) PUBLISH=1 ;;
    --no-notarize) NOTARIZE=0 ;;
    --stage) OUT=build/release; BUILD_ARGS+=(--stage) ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done
(( PUBLISH && !NOTARIZE )) && { echo "--publish needs notarization." >&2; exit 2; }

PROFILE="${WDRIVE_NOTARY_PROFILE:-wdrive}"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
TAG="v$VERSION"
APP="$OUT/wdrive.app"
DMG="$OUT/wdrive-$VERSION.dmg"
command -v uv >/dev/null || { echo "Install uv for DMG packaging (brew install uv)." >&2; exit 1; }

if (( PUBLISH )); then
  [[ -z "$(git status --porcelain)" ]] || { echo "Commit your changes first." >&2; exit 1; }
  git fetch -q origin
  [[ "$(git rev-parse HEAD)" == "$(git rev-parse '@{upstream}')" ]] || { echo "Push this commit first." >&2; exit 1; }
  ! gh release view "$TAG" >/dev/null 2>&1 || { echo "Release $TAG already exists; bump the version in Resources/Info.plist." >&2; exit 1; }
fi

notarize() {
  echo "Notarizing $(basename "$1")…"
  local out result id
  out="$(xcrun notarytool submit "$1" --keychain-profile "$PROFILE" --wait --output-format json)"
  result="$(plutil -extract status raw - <<<"$out")"
  id="$(plutil -extract id raw - <<<"$out")"
  if [[ "$result" != Accepted ]]; then
    echo "Notarization $result ($id):" >&2
    xcrun notarytool log "$id" --keychain-profile "$PROFILE" >&2 || true
    exit 1
  fi
}

./build.sh "${BUILD_ARGS[@]}"
ARCHS="$(lipo -archs "$APP/Contents/MacOS/wdrive")"
[[ "$ARCHS" == *arm64* && "$ARCHS" == *x86_64* ]] || { echo "Expected a universal app, got $ARCHS." >&2; exit 1; }
IDENTITY="$(codesign -dvv "$APP" 2>&1 | sed -n 's/^Authority=\(Developer ID Application: .*\)$/\1/p')"

# The app itself gets a ticket too, so it also passes Gatekeeper offline once copied out of the image.
if (( NOTARIZE )); then
  ZIP="$OUT/wdrive.zip"
  ditto -c -k --keepParent "$APP" "$ZIP"
  notarize "$ZIP"
  xcrun stapler staple "$APP"
  xcrun stapler validate "$APP"
  spctl --assess --type execute --verbose=2 "$APP"
fi

# Disk image: the app next to a link to Applications to drag it onto.
swift Scripts/dmg-background.swift "$OUT/install"
uv run --no-project --python 3.13 --with dmgbuild==2.0.0 dmgbuild \
  -s Scripts/dmg-settings.py -D "app=$PWD/$APP" -D "background=$PWD/$OUT/install.png" wdrive "$DMG"
codesign --force --timestamp --sign "$IDENTITY" "$DMG"
codesign --verify --strict "$DMG"
hdiutil verify -quiet "$DMG"

# Check the copy Finder will actually deliver, including its extended attributes.
(
  MOUNT="$(mktemp -d)"
  hdiutil attach -quiet -readonly -nobrowse -mountpoint "$MOUNT" "$DMG"
  trap 'hdiutil detach -quiet "$MOUNT"; rmdir "$MOUNT"' EXIT
  [[ "$(readlink "$MOUNT/Applications")" == /Applications ]]
  [[ -s "$MOUNT/.background.tiff" && -s "$MOUNT/.DS_Store" ]]
  codesign --verify --strict --verbose=2 "$MOUNT/wdrive.app"
  if (( NOTARIZE )); then xcrun stapler validate "$MOUNT/wdrive.app"; fi
)

if (( NOTARIZE )); then
  notarize "$DMG"
  xcrun stapler staple "$DMG"
  xcrun stapler validate "$DMG"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
fi
echo "Built $DMG"
if [[ "$OUT" == build ]]; then Scripts/install.sh "$APP"; fi

if (( PUBLISH )); then
  gh release create "$TAG" "$DMG" --draft --target "$(git rev-parse HEAD)" \
    --title "wdrive $VERSION" --generate-notes
  echo "Draft release $TAG created; review and publish it on GitHub."
fi
