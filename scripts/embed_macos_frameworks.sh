#!/bin/sh
set -eu

printf '%s\n' "$PRODUCT_NAME.app" > "$PROJECT_DIR/Flutter/ephemeral/.app_filename"

normalize_framework_symlinks() {
  framework="$1"
  [ -d "$framework/Versions/A" ] || return 0

  if [ -e "$framework/Versions/Current" ] && [ ! -L "$framework/Versions/Current" ]; then
    echo "error: Expected a symbolic link at $framework/Versions/Current" >&2
    exit 1
  fi
  if [ "$(readlink "$framework/Versions/Current" || true)" != "A" ]; then
    rm -f "$framework/Versions/Current"
    ln -s A "$framework/Versions/Current"
  fi

  if [ -d "$framework/Versions/Current/Resources" ]; then
    if [ -e "$framework/Resources" ] && [ ! -L "$framework/Resources" ]; then
      echo "error: Expected a symbolic link at $framework/Resources" >&2
      exit 1
    fi
    if [ "$(readlink "$framework/Resources" || true)" != "Versions/Current/Resources" ]; then
      rm -f "$framework/Resources"
      ln -s Versions/Current/Resources "$framework/Resources"
    fi
  fi

  binary_name=$(basename "$framework" .framework)
  if [ -f "$framework/Versions/Current/$binary_name" ]; then
    if [ -e "$framework/$binary_name" ] && [ ! -L "$framework/$binary_name" ]; then
      echo "error: Expected a symbolic link at $framework/$binary_name" >&2
      exit 1
    fi
    if [ "$(readlink "$framework/$binary_name" || true)" != "Versions/Current/$binary_name" ]; then
      rm -f "$framework/$binary_name"
      ln -s "Versions/Current/$binary_name" "$framework/$binary_name"
    fi
  fi
}

# Flutter's native_assets builder can generate Resources -> Versions/A/Resources,
# whereas App Store Connect (ITMS-90291) requires Resources -> Versions/Current/Resources.
# Fix symlinks and strip quarantine attributes before macos_assemble.sh copies and signs.
app_root="${FLUTTER_APPLICATION_PATH:-$PROJECT_DIR/..}"
case "${FLUTTER_BUILD_DIR:-build}" in
  /*) flutter_build_dir="$FLUTTER_BUILD_DIR" ;;
  *) flutter_build_dir="$app_root/${FLUTTER_BUILD_DIR:-build}" ;;
esac
native_assets="$flutter_build_dir/native_assets/macos"

for framework in "$native_assets"/*.framework; do
  [ -d "$framework" ] || continue
  normalize_framework_symlinks "$framework"
  /usr/bin/xattr -drs com.apple.quarantine "$framework" 2>/dev/null || true
done

for framework in "$BUILT_PRODUCTS_DIR/App.framework" "$BUILT_PRODUCTS_DIR/FlutterMacOS.framework"; do
  [ -d "$framework" ] || continue
  normalize_framework_symlinks "$framework"
  /usr/bin/xattr -drs com.apple.quarantine "$framework" 2>/dev/null || true
done

dest_frameworks="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH"
if [ -d "$dest_frameworks" ]; then
  for framework in "$dest_frameworks"/*.framework; do
    [ -d "$framework" ] || continue
    if [ -L "$framework/Resources" ] && [ "$(readlink "$framework/Resources" || true)" != "Versions/Current/Resources" ]; then
      rm -f "$framework/Resources"
    fi
  done
fi

"$FLUTTER_ROOT/packages/flutter_tools/bin/macos_assemble.sh" embed

# AppKit's About panel links to an offline, searchable copy of the notices.
flutter_assets="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH/App.framework/Resources/flutter_assets"
notices="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/ThirdPartyNotices.txt"
{
  for notice in "$flutter_assets"/assets/licenses/*.txt; do
    cat "$notice"
    printf '\n\n%s\n\n' '────────────────────────────────────────'
  done
  /usr/bin/gunzip -c "$flutter_assets/NOTICES.Z"
} > "$notices"

# Strip any download quarantine attributes copied into the app bundle so far.
app_bundle="$TARGET_BUILD_DIR/${WRAPPER_NAME:-$PRODUCT_NAME.app}"
if [ -d "$app_bundle" ]; then
  /usr/bin/xattr -drs com.apple.quarantine "$app_bundle" 2>/dev/null || true
fi
