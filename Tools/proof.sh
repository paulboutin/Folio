#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../Proofreading"
# Rebuild the local Swift/Xcode dependency. The app has no Rust toolchain dependency at runtime.
platform=${1:-all}
case "$platform" in
    macOS|simulator|all) ;;
    *) echo "Usage: Tools/proof.sh [macOS|simulator|all]" >&2; exit 2 ;;
esac
mac=(aarch64-apple-darwin)
sim=(aarch64-apple-ios-sim)
if [[ "${UNIVERSAL:-1}" == 1 ]]; then
    mac+=(x86_64-apple-darwin)
    sim+=(x86_64-apple-ios)
fi
case "$platform" in
    macOS) targets=("${mac[@]}") ;;
    simulator) targets=("${sim[@]}") ;;
    all) targets=("${mac[@]}" "${sim[@]}" aarch64-apple-ios) ;;
esac
# Keep local directories out of the shipped library's diagnostic messages.
flags=${CARGO_ENCODED_RUSTFLAGS:-${RUSTFLAGS:-}}
if [[ -z "${CARGO_ENCODED_RUSTFLAGS:-}" ]]; then flags=${flags// /$'\x1f'}; fi
export CARGO_ENCODED_RUSTFLAGS="${flags:+$flags$'\x1f'}--remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=/cargo"$'\x1f'"--remap-path-prefix=$PWD=/folio"
rustup target add "${targets[@]}"
for arch in "${targets[@]}"; do
    cargo build --locked --release --target "$arch"
done
mkdir -p target/{mac,sim,device}
library=libfolio_proof.a
pack() {
    local platform=$1
    shift
    local inputs=()
    for arch in "$@"; do inputs+=("target/$arch/release/$library"); done
    xcrun lipo -create "${inputs[@]}" -output "target/$platform/$library"
}
libraries=()
if [[ "$platform" != simulator ]]; then
    pack mac "${mac[@]}"
    libraries+=(-library "target/mac/$library" -headers include)
fi
if [[ "$platform" != macOS ]]; then
    pack sim "${sim[@]}"
    libraries+=(-library "target/sim/$library" -headers include)
fi
if [[ "$platform" == all ]]; then
    pack device aarch64-apple-ios
    libraries+=(-library "target/device/$library" -headers include)
fi
stage=$(mktemp -d "$PWD/target/package.XXXXXXXX")
xcodebuild -create-xcframework "${libraries[@]}" -output "$stage/FolioProof.xcframework"
if [[ -d FolioProof.xcframework ]]; then mv FolioProof.xcframework "$stage/Previous"; fi
mv "$stage/FolioProof.xcframework" .
