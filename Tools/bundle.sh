#!/bin/bash
# Shared by the Xcode app target and the standalone package builder.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
contents="${1:?Supply the built app Contents directory}"
work="${2:?Supply a temporary build directory}"
identity="${3:--}"
resources="$contents/Resources"
mkdir -p "$contents/MacOS" "$resources" "$work/Inferrax.iconset"
if [[ -z "${INFERRAX_BINARY:-}" ]]; then
    bash Engine/build.sh
    INFERRAX_BINARY=.build/engine/target/release/inferrax
fi
for size in 16 32 128 256 512; do
    base="$work/Inferrax.iconset/icon_${size}x${size}"
    sips -z "$size" "$size" Assets/InferraxUI.png --out "$base.png" >/dev/null
    sips -z "$((size * 2))" "$((size * 2))" Assets/InferraxUI.png --out "$base@2x.png" >/dev/null
done
iconutil -c icns "$work/Inferrax.iconset" -o "$resources/InferraxUI.icns"
cp LICENSE "$resources/"
if [[ -n "${INFERRAX_NOTICES:-}" ]]; then
    cp "$INFERRAX_NOTICES" "$resources/ThirdPartyNotices.txt"
else
    (cd "${INFERRAX_SOURCE:-..}" && cargo metadata --locked --format-version 1 --filter-platform aarch64-apple-darwin) \
        | python3 Tools/notices.py > "$resources/ThirdPartyNotices.txt"
fi
cp "$INFERRAX_BINARY" "$contents/MacOS/inferrax-server"
sign() {
    if [[ "$identity" == "-" ]]; then
        codesign --force --options runtime --sign - "$1"
    else
        codesign --force --options runtime --timestamp --sign "$identity" "$1"
    fi
}
sign "$contents/MacOS/inferrax-server"
