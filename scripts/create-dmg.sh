#!/bin/bash

set -euo pipefail

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  echo "Usage: $0 /path/to/Tomo.app [output.dmg]" >&2
  exit 64
fi

if ! command -v create-dmg >/dev/null 2>&1; then
  echo "Error: create-dmg is not installed." >&2
  exit 127
fi

APP_PATH=$1
OUTPUT_DMG=${2:-"$PWD/Tomo.dmg"}

if [ ! -d "$APP_PATH" ]; then
  echo "Error: app bundle not found at $APP_PATH" >&2
  exit 66
fi

if [[ "$OUTPUT_DMG" != /* ]]; then
  OUTPUT_DMG="$PWD/$OUTPUT_DMG"
fi

APP_NAME=$(basename "$APP_PATH")
STAGING_DIR=$(mktemp -d "${TMPDIR:-/tmp}/tomo-dmg.XXXXXX")
trap 'rm -rf "$STAGING_DIR"' EXIT
cp -R "$APP_PATH" "$STAGING_DIR/$APP_NAME"

create-dmg \
  --volname "Tomo" \
  --window-pos 200 120 \
  --window-size 800 400 \
  --icon-size 100 \
  --icon "$APP_NAME" 200 190 \
  --hide-extension "$APP_NAME" \
  --app-drop-link 600 185 \
  "$OUTPUT_DMG" "$STAGING_DIR"
