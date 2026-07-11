#!/bin/bash

set -euo pipefail

RELEASES_DIR=${1:-./releases}

if [ ! -d "$RELEASES_DIR" ]; then
    echo "Error: releases directory not found at $RELEASES_DIR" >&2
    exit 66
fi

# Generate appcast for Sparkle
echo ""
echo "=== Generating Sparkle appcast ==="
SPARKLE_BIN=${SPARKLE_BIN:-}
DERIVED_DATA_ROOT="$HOME/Library/Developer/Xcode/DerivedData"
if [ -z "$SPARKLE_BIN" ] && [ -d "$DERIVED_DATA_ROOT" ]; then
    SPARKLE_BIN=$(find "$DERIVED_DATA_ROOT" -path "*/Tomo*/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast" -type f -print -quit)
fi
if [ -z "$SPARKLE_BIN" ] || [ ! -x "$SPARKLE_BIN" ]; then
    echo "Error: Could not find Sparkle's generate_appcast binary. Set SPARKLE_BIN explicitly." >&2
    exit 1
fi

# Additional options for better release notes handling:
# --release-notes-url-prefix: Base URL for release notes
# --maximum-versions: Limit number of versions in appcast (optional)

"$SPARKLE_BIN" "$RELEASES_DIR" \
    --release-notes-url-prefix "https://tomo.wvlen.llc/" \
    --maximum-versions 10

echo ""
echo "=== All Done! ==="
echo "Ready for distribution!"
