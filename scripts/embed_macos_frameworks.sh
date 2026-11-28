#!/bin/sh
set -eu

printf '%s\n' "$PRODUCT_NAME.app" > "$PROJECT_DIR/Flutter/ephemeral/.app_filename"

# Flutter can generate Resources -> Versions/A/Resources. App Store Connect
# requires this link to go through Current. Fix it before Flutter signs the copy.
native_assets="${FLUTTER_APPLICATION_PATH:-$PROJECT_DIR/..}/$FLUTTER_BUILD_DIR/native_assets/macos"
for framework in "$native_assets"/*.framework; do
  [ -d "$framework/Versions/Current/Resources" ] || continue
  if [ -e "$framework/Resources" ] && [ ! -L "$framework/Resources" ]; then
    echo "Expected a symbolic link at $framework/Resources" >&2
    exit 1
  fi
  if [ "$(readlink "$framework/Resources" || true)" != "Versions/Current/Resources" ]; then
    ln -shf Versions/Current/Resources "$framework/Resources"
  fi
done

"$FLUTTER_ROOT/packages/flutter_tools/bin/macos_assemble.sh" embed

# Xcode can preserve download attributes when it copies localized resources.
if [ "$ACTION" = install ]; then
  xattr -drs com.apple.quarantine "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
fi
