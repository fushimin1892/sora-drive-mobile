#!/usr/bin/env bash
# Sideloadly signs the device app with the user's Apple account at install time.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub get --enforce-lockfile
flutter build ios --release --no-codesign --no-pub
app="$PWD/build/ios/iphoneos/Runner.app"
executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Info.plist")
lipo "$app/$executable" -verify_arch arm64
xcrun vtool -show-build "$app/$executable" | grep -Eq 'platform[[:space:]]+IOS$'
test -f "$app/Frameworks/Flutter.framework/Flutter"
test -f "$app/Frameworks/App.framework/App"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/Payload" build/ios/ipa
ditto "$app" "$stage/Payload/Runner.app"
out="$PWD/build/ios/ipa/Sora.ipa"
ditto -c -k --norsrc --keepParent "$stage/Payload" "$stage/Sora.ipa"
unzip -tq "$stage/Sora.ipa"
mv -f "$stage/Sora.ipa" "$out"
shasum -a 256 "$out"
