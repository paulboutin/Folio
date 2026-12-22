#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=".build/Xcode/Build/Products/Release/Folio.app"
out=".build/release"
codesign --verify --deep --strict "$app"
archs=$(xcrun lipo -archs "$app/Contents/MacOS/Folio")
for arch in arm64 x86_64; do
    [[ " $archs " == *" $arch "* ]] || { echo "Missing $arch slice" >&2; exit 1; }
done
cmp Proofreading/Notices.txt "$app/Contents/Resources/Notices.txt"
if LC_ALL=C grep -aFq '/Users/' "$app/Contents/MacOS/Folio"; then
    echo "A build directory appears in the executable. Rebuild the checker with Tools/proof.sh." >&2
    exit 1
fi
mkdir -p "$out"
stage=$(mktemp -d "$PWD/.build/package.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/image"
ditto --norsrc --noextattr --noacl "$app" "$stage/image/Folio.app"
codesign --verify --deep --strict "$stage/image/Folio.app"
ln -s /Applications "$stage/image/Applications"
hdiutil create -volname Folio -fs HFS+ -format UDZO -srcfolder "$stage/image" "$stage/Folio.dmg"
hdiutil verify "$stage/Folio.dmg"
(cd "$stage" && shasum -a 256 Folio.dmg > Folio.dmg.sha256)
mv "$stage/Folio.dmg" "$stage/Folio.dmg.sha256" "$out/"
(cd "$out" && shasum -a 256 -c Folio.dmg.sha256)
