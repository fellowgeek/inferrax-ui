#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
config="${CONFIGURATION:-release}"
identity="${SIGN_IDENTITY:--}"
app="dist/Inferrax UI.app"
dmg="dist/Inferrax UI.dmg"
contents="$app/Contents"
# SwiftPM copies the plist without expanding Xcode build settings.
xcode_config=Release
if [[ "$config" == "debug" ]]; then xcode_config=Debug; fi
bundle_id="$(xcodebuild -project 'Inferrax UI.xcodeproj' -target 'Inferrax UI' \
    -configuration "$xcode_config" -showBuildSettings | awk '$1 == "PRODUCT_BUNDLE_IDENTIFIER" { print $3 }')"
[[ -n "$bundle_id" ]] || { echo "Cannot determine the app bundle identifier." >&2; exit 1; }
mkdir -p dist
swift build -c "$config"
bin="$(swift build -c "$config" --show-bin-path)"
rm -rf "$app"
bash Tools/bundle.sh "$contents" .build "$identity"
cp Info.plist "$contents/"
plutil -replace CFBundleIdentifier -string "$bundle_id" "$contents/Info.plist"
cp "$bin/InferraxApp" "$contents/MacOS/Inferrax UI"
sign() {
    if [[ "$identity" == "-" ]]; then
        codesign --force --options runtime --sign - "$1"
    else
        codesign --force --options runtime --timestamp --sign "$identity" "$1"
    fi
}
sign "$app"
codesign --verify --deep --strict "$app"
if [[ "${1:-}" == "--dmg" ]]; then
    image="$(mktemp -d "$PWD/.build/image.XXXXXX")"
    trap 'rm -rf "$image"' EXIT
    ditto "$app" "$image/Inferrax UI.app"
    ln -s /Applications "$image/Applications"
    hdiutil create -ov -format UDZO -volname "Inferrax UI" -srcfolder "$image" "$dmg"
    if [[ "$identity" != "-" ]]; then sign "$dmg"; fi
    (cd dist && shasum -a 256 "Inferrax UI.dmg" > "Inferrax UI.dmg.sha256")
fi
echo "Built $PWD/$app"
