#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
xcodebuild -scheme FolioUITests -destination "platform=iOS Simulator,id=$1" -derivedDataPath .build/Xcode -jobs 2 -collect-test-diagnostics never -parallel-testing-enabled NO "${2:-test}"
