#!/bin/bash

set -euo pipefail

if ! command -v license-plist >/dev/null 2>&1; then
  echo "Error: license-plist is not installed." >&2
  exit 127
fi

OUTPUT_DIR=${1:-./Licenses}
mkdir -p "$OUTPUT_DIR"
license-plist \
  --xcodeproj-path ./Tomo.xcodeproj \
  --output-path "$OUTPUT_DIR" \
  --suppress-opening-directory \
  --fail-if-missing-license
