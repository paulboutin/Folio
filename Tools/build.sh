#!/bin/bash
set -eo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
if [[ ! -d Proofreading/FolioProof.xcframework ]]; then
    echo "Build the native checker first with Tools/proof.sh (or Tools/proof.sh macOS for Mac only)." >&2
    exit 1
fi
platform=${1:-macOS}
dest="platform=macOS"
if [[ "$platform" == iOS ]]; then dest="generic/platform=iOS Simulator"; fi
settings=()
if [[ "${UNIVERSAL:-1}" == 0 ]]; then settings+=(ARCHS=arm64 ONLY_ACTIVE_ARCH=YES); fi
if [[ "$platform" == macOS && "${2:-Debug}" == Release ]]; then
    # Strip the linker's local object paths before Xcode signs the app.
    settings+=(DEPLOYMENT_POSTPROCESSING=YES DEPLOYMENT_LOCATION=NO STRIP_INSTALLED_PRODUCT=YES STRIP_STYLE=non-global)
fi
xcodebuild -scheme Folio -configuration "${2:-Debug}" -destination "$dest" -derivedDataPath .build/Xcode "${settings[@]}" build > ".build/$platform.log" 2>&1 || { grep -E 'warning:|error:|Undefined symbols' ".build/$platform.log" | head -45; exit 1; }
grep -E 'warning:|SUCCEEDED' ".build/$platform.log" | tail -15
