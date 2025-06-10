#!/bin/bash

set -e

# Generate appcast for Sparkle
echo ""
echo "=== Generating Sparkle appcast ==="
SPARKLE_BIN=$(find ~/Library/Developer/Xcode/DerivedData/Tomo* -path "*/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast" -type f 2>/dev/null | head -n 1)
if [ -z "$SPARKLE_BIN" ]; then
    echo "Error: Could not find Sparkle's generate_appcast binary"
    exit 1
fi

# Additional options for better release notes handling:
# --release-notes-url-prefix: Base URL for release notes
# --maximum-versions: Limit number of versions in appcast (optional)

"$SPARKLE_BIN" ./releases \
    --release-notes-url-prefix "https://tomo.wvlen.llc/" \
    --maximum-versions 10

echo ""
echo "=== All Done! ==="
echo "Ready for distribution!"
