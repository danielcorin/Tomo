#!/bin/bash

set -euo pipefail

usage() {
  cat <<'EOF'
Usage: scripts/create-dmg.sh [--replace] /path/to/Tomo.app [output.dmg]

Creates a compressed Tomo disk image using only macOS system tools. Relative
output paths are resolved from the repository root. Existing output is never
overwritten unless --replace is supplied.
EOF
}

fail() {
  echo "error: $*" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || fail "required command not found: $1"
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd -P)"
PLIST_BUDDY=/usr/libexec/PlistBuddy
EXPECTED_BUNDLE_ID="${TOMO_BUNDLE_ID:-llc.wvlen.Tomo}"
REPLACE=0
POSITIONAL=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --replace)
      REPLACE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      fail "unknown option: $1"
      ;;
    *)
      POSITIONAL+=("$1")
      shift
      ;;
  esac
done

if [[ "${#POSITIONAL[@]}" -lt 1 || "${#POSITIONAL[@]}" -gt 2 ]]; then
  usage >&2
  exit 64
fi

for command in ditto hdiutil ln mktemp mv; do
  require_command "$command"
done
[[ -x "$PLIST_BUDDY" ]] || fail "PlistBuddy not found at $PLIST_BUDDY"

APP_PATH="${POSITIONAL[0]}"
if [[ "$APP_PATH" != /* ]]; then
  APP_PATH="$PWD/$APP_PATH"
fi
APP_PARENT="$(cd "$(dirname "$APP_PATH")" && pwd -P)" ||
  fail "app parent directory not found: $(dirname "$APP_PATH")"
APP_PATH="$APP_PARENT/$(basename "$APP_PATH")"

[[ -d "$APP_PATH" ]] || fail "app bundle not found: $APP_PATH"
[[ -f "$APP_PATH/Contents/Info.plist" ]] ||
  fail "not a macOS app bundle: $APP_PATH"

ACTUAL_BUNDLE_ID="$("$PLIST_BUDDY" -c 'Print :CFBundleIdentifier' "$APP_PATH/Contents/Info.plist" 2>/dev/null)" ||
  fail "could not read CFBundleIdentifier from $APP_PATH"
[[ "$ACTUAL_BUNDLE_ID" == "$EXPECTED_BUNDLE_ID" ]] ||
  fail "bundle identifier is $ACTUAL_BUNDLE_ID, expected $EXPECTED_BUNDLE_ID"

OUTPUT_DMG="${POSITIONAL[1]:-$REPO_ROOT/Tomo.dmg}"
if [[ "$OUTPUT_DMG" != /* ]]; then
  OUTPUT_DMG="$REPO_ROOT/$OUTPUT_DMG"
fi
OUTPUT_PARENT="$(cd "$(dirname "$OUTPUT_DMG")" && pwd -P)" ||
  fail "output directory not found: $(dirname "$OUTPUT_DMG")"
OUTPUT_DMG="$OUTPUT_PARENT/$(basename "$OUTPUT_DMG")"

if [[ -e "$OUTPUT_DMG" || -L "$OUTPUT_DMG" ]]; then
  [[ "$REPLACE" -eq 1 ]] ||
    fail "output already exists: $OUTPUT_DMG (pass --replace to overwrite it)"
  [[ ! -d "$OUTPUT_DMG" && ! -L "$OUTPUT_DMG" ]] ||
    fail "refusing to replace a directory or symbolic link: $OUTPUT_DMG"
fi

APP_NAME="$(basename "$APP_PATH")"
STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/tomo-dmg.XXXXXX")"
OUTPUT_TEMP_DIR="$(mktemp -d "$OUTPUT_PARENT/.tomo-dmg-output.XXXXXX")"
TEMP_DMG="$OUTPUT_TEMP_DIR/$(basename "$OUTPUT_DMG")"

cleanup() {
  rm -rf "$STAGING_DIR" "$OUTPUT_TEMP_DIR"
}
trap cleanup EXIT

ditto "$APP_PATH" "$STAGING_DIR/$APP_NAME"
ln -s /Applications "$STAGING_DIR/Applications"

echo "Creating $OUTPUT_DMG..."
hdiutil create \
  -volname "Tomo" \
  -srcfolder "$STAGING_DIR" \
  -fs APFS \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$TEMP_DMG"

echo "Verifying disk image structure..."
hdiutil verify "$TEMP_DMG"
if [[ "$REPLACE" -eq 1 ]]; then
  [[ ! -d "$OUTPUT_DMG" && ! -L "$OUTPUT_DMG" ]] ||
    fail "refusing to replace a directory or symbolic link: $OUTPUT_DMG"
  mv -f "$TEMP_DMG" "$OUTPUT_DMG"
else
  mv -n "$TEMP_DMG" "$OUTPUT_DMG"
  [[ ! -e "$TEMP_DMG" ]] ||
    fail "output appeared while the disk image was being built: $OUTPUT_DMG"
fi
hdiutil verify "$OUTPUT_DMG"
echo "Created $OUTPUT_DMG"
