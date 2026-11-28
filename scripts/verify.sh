#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter build macos --release --no-pub
./scripts/verify_macos_icon.sh
