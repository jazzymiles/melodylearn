#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Hosted tests run inside the actual release application, so they can inspect
# NSApp.applicationIconImage as well as the compiled bundle resources.
# A separate build directory keeps XCTest plug-ins out of the distributable app.
xcodebuild test -quiet \
  -workspace macos/MelodyLearn.xcworkspace \
  -scheme MelodyLearn \
  -configuration Release \
  -destination "platform=macOS,arch=$(uname -m)" \
  -derivedDataPath build/macos_icon_tests \
  -parallel-testing-enabled NO \
  -only-testing:RunnerTests
