#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../Proofreading"
# Rebuild the local Swift/Xcode dependency. The app has no Rust toolchain dependency at runtime.
platform=${1:-all}
case "$platform" in
    macOS|all) ;;
    *) echo "Usage: Tools/proof.sh [macOS|all]" >&2; exit 2 ;;
esac
targets=(aarch64-apple-darwin)
if [[ "${UNIVERSAL:-1}" == 1 ]]; then targets+=(x86_64-apple-darwin); fi
if [[ "$platform" == all ]]; then
    targets+=(aarch64-apple-ios-sim aarch64-apple-ios)
    if [[ "${UNIVERSAL:-1}" == 1 ]]; then targets+=(x86_64-apple-ios); fi
fi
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
if [[ "${UNIVERSAL:-1}" == 1 ]]; then
    pack mac aarch64-apple-darwin x86_64-apple-darwin
else
    pack mac aarch64-apple-darwin
fi
libraries=(-library "target/mac/$library" -headers include)
if [[ "$platform" == all ]]; then
    pack device aarch64-apple-ios
    if [[ "${UNIVERSAL:-1}" == 1 ]]; then
        pack sim aarch64-apple-ios-sim x86_64-apple-ios
    else
        pack sim aarch64-apple-ios-sim
    fi
    libraries+=(-library "target/device/$library" -headers include -library "target/sim/$library" -headers include)
fi
stage=$(mktemp -d "$PWD/target/package.XXXXXXXX")
xcodebuild -create-xcframework "${libraries[@]}" -output "$stage/FolioProof.xcframework"
if [[ -d FolioProof.xcframework ]]; then mv FolioProof.xcframework "$stage/Previous"; fi
mv "$stage/FolioProof.xcframework" .
