#!/bin/bash
# Builds the universal Release app and packs it into build/Dynamac.dmg.
# Set DERIVED_DATA to keep Xcode's intermediates somewhere else.
set -euo pipefail
cd "$(dirname "$0")/.."

derived="${DERIVED_DATA:-build/DerivedData}"
staging="build/dmg"

# Without the injected base entitlements the app does not carry the debugger's get-task-allow.
xcodebuild build -quiet -project dynamac.xcodeproj -scheme dynamac -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$derived" \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO

rm -rf "$staging" build/Dynamac.dmg
mkdir -p "$staging"
ditto "$derived/Build/Products/Release/Dynamac.app" "$staging/Dynamac.app"
ln -s /Applications "$staging/Applications"

codesign --verify --deep --strict "$staging/Dynamac.app"
lipo "$staging/Dynamac.app/Contents/MacOS/Dynamac" -verify_arch arm64 x86_64
# The system perl that loads the helper runs as arm64e on Apple silicon.
lipo "$staging/Dynamac.app/Contents/Frameworks/libPlayingHelper.dylib" -verify_arch arm64e x86_64

hdiutil create -quiet -volname Dynamac -srcfolder "$staging" -format UDZO build/Dynamac.dmg
echo "Made build/Dynamac.dmg"
