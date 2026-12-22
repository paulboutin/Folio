#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source_app=".build/Xcode/Build/Products/Release/Folio.app"
destination="/Applications/Folio.app"
if [[ -e "$destination" ]]; then
    echo "There is already an app at $destination. Move it before installing."
    exit 1
fi
codesign --verify --strict "$source_app"
ditto "$source_app" "$destination"
codesign --verify --strict "$destination"
registry=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
for variant in Debug Release; do
    build="$PWD/.build/Xcode/Build/Products/$variant/Folio.app"
    if [[ -d "$build" ]]; then "$registry" -u "$build" || true; fi
done
"$registry" -f "$destination"
swift Tools/Default.swift "$destination"
