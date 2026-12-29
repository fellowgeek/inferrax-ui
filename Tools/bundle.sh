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
revision=""
if [[ -z "${INFERRAX_BINARY:-}" ]]; then
    bash Engine/build.sh
    INFERRAX_BINARY=.build/engine/target/release/inferrax
    revision="$(git -C "${INFERRAX_SOURCE:-..}" rev-parse --short=7 HEAD 2>/dev/null || true)"
fi
version="$(NO_COLOR=1 "$INFERRAX_BINARY" --version | awk '$1 == "inferrax" { print $2 }')"
[[ -n "$version" ]] || { echo "Cannot determine the Inferrax engine version." >&2; exit 1; }
printf '%s\n' "$version${revision:+ ($revision)}" > "$resources/InferraxVersion.txt"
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

# Gemma's image encoder runs in a separate, local llama.cpp server.
mkdir -p .build
version=b13681
archive=".build/llama-$version-bin-macos-arm64.tar.gz"
checksum=7394369cf68fb72757fe7308c6a0546b1f764e6f152010f68e0888e8ee02f1fd
if [[ ! -f "$archive" ]]; then
    download="$(mktemp .build/llama.XXXXXX)"
    trap 'rm -f "$download"' EXIT
    curl --fail --location --silent --show-error --retry 3 \
        "https://github.com/ggml-org/llama.cpp/releases/download/$version/${archive##*/}" -o "$download"
    echo "$checksum  $download" | shasum -a 256 -c -
    mv "$download" "$archive"
fi
echo "$checksum  $archive" | shasum -a 256 -c -
tar -xzf "$archive" -C "$work"
llama="$work/llama-$version"
mkdir -p "$contents/Frameworks"
for lib in "$llama"/*.1.dylib "$llama"/libllama-server-impl.dylib; do
    target="$contents/Frameworks/${lib##*/}"
    cp -L "$lib" "$target"
    sign "$target"
done
server="$contents/MacOS/llama-server"
cp "$llama/llama-server" "$server"
install_name_tool -rpath @loader_path @executable_path/../Frameworks "$server"
# An ad hoc build has no Team ID for library validation. Distribution builds
# sign the helper and all of its libraries with the same Developer ID.
if [[ "$identity" == "-" ]]; then
    codesign --force --sign - "$server"
else
    sign "$server"
fi
printf '\nllama.cpp %s\n' "$version" >> "$resources/ThirdPartyNotices.txt"
cat "$llama/LICENSE" >> "$resources/ThirdPartyNotices.txt"
