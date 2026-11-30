#!/bin/sh
set -eu

app_bundle="$TARGET_BUILD_DIR/${WRAPPER_NAME:-$PRODUCT_NAME.app}"
frameworks_dir="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH"

if [ ! -d "$app_bundle" ]; then
  echo "error: Expected app bundle at $app_bundle" >&2
  exit 1
fi

# 1. Strip com.apple.quarantine across the entire .app bundle (including Pods
#    frameworks and localized .lproj resources) to prevent ITMS-91109.
/usr/bin/xattr -drs com.apple.quarantine "$app_bundle" 2>/dev/null || true

# 2. Repair and verify canonical macOS framework symlink anatomy across all
#    embedded frameworks (including Dart native_assets and CocoaPods) to prevent ITMS-90291.
if [ -d "$frameworks_dir" ]; then
  for framework in "$frameworks_dir"/*.framework; do
    [ -d "$framework" ] || continue
    [ -d "$framework/Versions/A" ] || continue

    repaired=0

    if [ -e "$framework/Versions/Current" ] && [ ! -L "$framework/Versions/Current" ]; then
      echo "error: $framework/Versions/Current must be a symbolic link" >&2
      exit 1
    fi
    if [ "$(readlink "$framework/Versions/Current" || true)" != "A" ]; then
      rm -f "$framework/Versions/Current"
      ln -s A "$framework/Versions/Current"
      repaired=1
    fi

    if [ -d "$framework/Versions/Current/Resources" ]; then
      if [ -e "$framework/Resources" ] && [ ! -L "$framework/Resources" ]; then
        echo "error: $framework/Resources must be a symbolic link" >&2
        exit 1
      fi
      if [ "$(readlink "$framework/Resources" || true)" != "Versions/Current/Resources" ]; then
        rm -f "$framework/Resources"
        ln -s Versions/Current/Resources "$framework/Resources"
        repaired=1
      fi
    fi

    binary_name=$(basename "$framework" .framework)
    if [ -f "$framework/Versions/Current/$binary_name" ]; then
      if [ -e "$framework/$binary_name" ] && [ ! -L "$framework/$binary_name" ]; then
        echo "error: $framework/$binary_name must be a symbolic link" >&2
        exit 1
      fi
      if [ "$(readlink "$framework/$binary_name" || true)" != "Versions/Current/$binary_name" ]; then
        rm -f "$framework/$binary_name"
        ln -s "Versions/Current/$binary_name" "$framework/$binary_name"
        repaired=1
      fi
    fi

    if [ "$repaired" -eq 1 ] && [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ] && [ "${CODE_SIGNING_REQUIRED:-YES}" != "NO" ]; then
      /usr/bin/codesign --force --verbose --sign "$EXPANDED_CODE_SIGN_IDENTITY" -- "$framework/$binary_name"
    fi
  done
fi

# 3. Hard assertions: fail the build if any quarantine attribute or malformed framework remains.
quarantined=$(/usr/bin/xattr -lrs "$app_bundle" 2>/dev/null | grep -F 'com.apple.quarantine' || true)
if [ -n "$quarantined" ]; then
  echo "error: ITMS-91109 check failed — com.apple.quarantine present in $app_bundle:" >&2
  printf '%s\n' "$quarantined" >&2
  exit 1
fi

if [ -d "$frameworks_dir" ]; then
  for framework in "$frameworks_dir"/*.framework; do
    [ -d "$framework" ] || continue
    if [ ! -L "$framework/Versions/Current" ] || [ "$(readlink "$framework/Versions/Current")" != "A" ]; then
      echo "error: ITMS-90291 check failed — $framework/Versions/Current must point to A" >&2
      exit 1
    fi
    if [ -d "$framework/Versions/Current/Resources" ]; then
      if [ ! -L "$framework/Resources" ] || [ "$(readlink "$framework/Resources")" != "Versions/Current/Resources" ]; then
        echo "error: ITMS-90291 check failed — $framework/Resources must point to Versions/Current/Resources" >&2
        exit 1
      fi
    fi
  done
fi
