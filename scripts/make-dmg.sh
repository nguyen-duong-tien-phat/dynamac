#!/bin/bash
# Builds the universal Release app and packs it into build/Dynamac.dmg.
# Set DERIVED_DATA to keep Xcode's intermediates somewhere else.
set -euo pipefail
cd "$(dirname "$0")/.."

derived="${DERIVED_DATA:-build/DerivedData}"
staging="build/dmg"

# Without the injected base entitlements the app does not carry the debugger's get-task-allow.
# Code coverage would leave counters and source paths in the app.
xcodebuild build -quiet -project dynamac.xcodeproj -scheme dynamac -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$derived" \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO ENABLE_CODE_COVERAGE=NO

rm -rf "$staging" build/Dynamac.dmg
mkdir -p "$staging"
ditto "$derived/Build/Products/Release/Dynamac.app" "$staging/Dynamac.app"
# The debug symbols name the folder this was built in.
code=("$staging/Dynamac.app/Contents/Frameworks/libPlayingHelper.dylib" "$staging/Dynamac.app/Contents/MacOS/Dynamac")
strip -Sx "${code[@]}" 2>/dev/null
if LC_ALL=C grep -qF "$HOME" "${code[@]}"; then echo "The app still contains $HOME" >&2; exit 1; fi
ln -s /Applications "$staging/Applications"

# macOS ties the Accessibility permission to the signature. An ad hoc one changes with every build, so the user would
# have to allow each new version again.
identity="Dynamac Self-Signed"
if security find-identity -p codesigning | grep -F "\"$identity\"" >/dev/null; then
    for code in "$staging/Dynamac.app/Contents/Frameworks/libPlayingHelper.dylib" "$staging/Dynamac.app"; do
        codesign --force --options runtime --timestamp=none --sign "$identity" "$code"
    done
    codesign -d -r- "$staging/Dynamac.app" 2>&1 | grep certificate >/dev/null || { echo "Not signed with $identity" >&2; exit 1; }
else
    echo "No \"$identity\" in the keychain: signed ad hoc" >&2
    codesign --force --sign - "${code[0]}"
    codesign --force --sign - "$staging/Dynamac.app"
fi

codesign --verify --deep --strict "$staging/Dynamac.app"
lipo "$staging/Dynamac.app/Contents/MacOS/Dynamac" -verify_arch arm64 x86_64
# The system perl that loads the helper runs as arm64e on Apple silicon.
lipo "$staging/Dynamac.app/Contents/Frameworks/libPlayingHelper.dylib" -verify_arch arm64e x86_64

hdiutil create -quiet -volname Dynamac -srcfolder "$staging" -format UDZO build/Dynamac.dmg
# Spotlight would offer this copy next to the installed app.
rm -rf "$staging"
echo "Made build/Dynamac.dmg"
