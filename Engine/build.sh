#!/bin/bash
# Apply UI-specific changes to a disposable copy of the engine.
set -euo pipefail
cd "$(dirname "$0")/.."
source_dir="$(cd "${INFERRAX_SOURCE:-..}" && pwd)"
work="$PWD/.build"
mkdir -p "$work"
stage="$(mktemp -d "$work/inferrax.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
cp -R "$source_dir"/{Cargo.toml,Cargo.lock,build.rs,src,native,vendor} "$stage/"
patch -s -f -F 0 -d "$stage" -p1 < Engine/muse.patch
patch -s -f -F 0 -d "$stage" -p1 < Engine/sampling.patch
patch -s -f -F 0 -d "$stage" -p1 < Engine/telemetry.patch
cp Engine/sampling.rs "$stage/src/"
export CARGO_TARGET_DIR="$work/engine/target"
cd "$stage"
if [[ "${1:-}" == "--test" ]]; then
    cargo test --release --locked --lib
else
    cargo build --release --locked
fi
