#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="MindDesk"
APP_DISPLAY_NAME="MindDesk"
LEGACY_APP_NAME="My""Desk"
BUNDLE_ID="studio.qiushan.minddesk"
MIN_SYSTEM_VERSION="14.0"
COPYRIGHT="Copyright © 2026 Qiushan Huang. All rights reserved."

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="$(tr -d '[:space:]' <"$ROOT_DIR/VERSION")"
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "VERSION must be semantic x.y.z, got: ${VERSION:-<empty>}" >&2
  exit 1
fi
IFS=. read -r VERSION_MAJOR VERSION_MINOR VERSION_PATCH <<<"$VERSION"
VERSION_MAJOR_DEC=$((10#$VERSION_MAJOR))
VERSION_MINOR_DEC=$((10#$VERSION_MINOR))
VERSION_PATCH_DEC=$((10#$VERSION_PATCH))
if [[ -z "${BUILD_NUMBER:-}" ]]; then
  if (( VERSION_MINOR_DEC > 99 || VERSION_PATCH_DEC > 99 )); then
    echo "VERSION minor and patch components must be 0...99 for CFBundleVersion derivation." >&2
    exit 1
  fi
  BUILD_NUMBER="$((VERSION_MAJOR_DEC * 10000 + VERSION_MINOR_DEC * 100 + VERSION_PATCH_DEC))"
fi
if [[ ! "$BUILD_NUMBER" =~ ^[0-9]+$ || "$BUILD_NUMBER" == "0" ]]; then
  echo "BUILD_NUMBER must be a positive integer, got: ${BUILD_NUMBER:-<empty>}" >&2
  exit 1
fi
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_DISPLAY_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"
SOURCE_RESOURCES="$ROOT_DIR/Sources/MindDesk/Resources"

pkill -x "$APP_NAME" >/dev/null 2>&1 || true
pkill -x "$LEGACY_APP_NAME" >/dev/null 2>&1 || true

cd "$ROOT_DIR"
swift build
BUILD_DIR="$(swift build --show-bin-path)"
BUILD_BINARY="$BUILD_DIR/$APP_NAME"
SWIFTPM_RESOURCE_BUNDLES=("$BUILD_DIR"/*.bundle)

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS"
mkdir -p "$APP_RESOURCES"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"
cp "$SOURCE_RESOURCES/AppIcon.icns" "$APP_RESOURCES/AppIcon.icns"
if [[ ! -e "${SWIFTPM_RESOURCE_BUNDLES[0]}" ]]; then
  echo "Missing SwiftPM resource bundles in: $BUILD_DIR" >&2
  exit 1
fi
for resource_bundle in "${SWIFTPM_RESOURCE_BUNDLES[@]}"; do
  cp -R "$resource_bundle" "$APP_RESOURCES/"
done

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_DISPLAY_NAME</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_DISPLAY_NAME</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>MindDesk paired canvas</string><key>CFBundleURLSchemes</key><array><string>minddesk</string></array></dict></array>
  <key>MindDeskExactNavigationVersion</key><integer>1</integer>
  <key>CFBundleShortVersionString</key>
  <string>$VERSION</string>
  <key>CFBundleVersion</key>
  <string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSHumanReadableCopyright</key>
  <string>$COPYRIGHT</string>
  <key>NSAppleEventsUsageDescription</key>
  <string>MindDesk uses Automation only after confirmation to create Finder aliases and run commands in Terminal.</string>
  <key>NSDesktopFolderUsageDescription</key>
  <string>MindDesk can create Finder aliases in folders you choose.</string>
  <key>NSDocumentsFolderUsageDescription</key>
  <string>MindDesk can create Finder aliases in folders you choose.</string>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP_BUNDLE"

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

open_app_for_ui_smoke() {
  local ui_support_dir
  ui_support_dir="$(mktemp -d "${TMPDIR:-/tmp}/minddesk-ui-smoke-support.XXXXXX")"
  echo "Launching $APP_DISPLAY_NAME with isolated Application Support:"
  echo "  MINDDESK_APPLICATION_SUPPORT_DIR=$ui_support_dir"
  echo "Remove this directory after manual UI smoke if you no longer need the test data."
  /usr/bin/open -n \
    --env "MINDDESK_APPLICATION_SUPPORT_DIR=$ui_support_dir" \
    "$APP_BUNDLE"
}

verify_bundle() {
  codesign --verify --deep --strict "$APP_BUNDLE"
  local actual_identifier
  actual_identifier="$(codesign -dv "$APP_BUNDLE" 2>&1 | sed -n 's/^Identifier=//p')"
  if [[ "$actual_identifier" != "$BUNDLE_ID" ]]; then
    echo "Bundle identifier mismatch: expected $BUNDLE_ID, got ${actual_identifier:-<empty>}" >&2
    exit 1
  fi
}

case "$MODE" in
  run)
    open_app
    ;;
  --ui-smoke|ui-smoke)
    verify_bundle
    open_app_for_ui_smoke
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    verify_bundle
    open_app
    sleep 2
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  --verify-bundle|verify-bundle)
    verify_bundle
    ;;
  *)
    echo "usage: $0 [run|--debug|--logs|--telemetry|--verify|--verify-bundle|--ui-smoke]" >&2
    exit 2
    ;;
esac
