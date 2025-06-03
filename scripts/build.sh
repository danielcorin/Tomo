#!/bin/bash

set -e

# Fetch licenses
echo "Fetching licenses..."
./scripts/fetch-licenses.sh

PROJECT_NAME="Tomo"
SCHEME="Tomo"
BUILD_DIR="./build"
RELEASES_DIR="./releases"

echo "Building $PROJECT_NAME..."

# Clean build
xcodebuild -project "$PROJECT_NAME.xcodeproj" \
           -scheme "$SCHEME" \
           -configuration "Release" \
           -archivePath "$BUILD_DIR/Tomo.xcarchive" \
           clean archive

# Read version info after archive is created
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$BUILD_DIR/Tomo.xcarchive/Products/Applications/Tomo.app/Contents/Info.plist")
BUILD_NUMBER=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$BUILD_DIR/Tomo.xcarchive/Products/Applications/Tomo.app/Contents/Info.plist")

echo "Version: $VERSION"
echo "Build Number: $BUILD_NUMBER"

# Extract the .app from archive
mkdir -p "$BUILD_DIR/export" "$RELEASES_DIR"
cp -r "$BUILD_DIR/Tomo.xcarchive/Products/Applications/Tomo.app" "$BUILD_DIR/export/"

# Create zip for Sparkle
cd "$BUILD_DIR/export"
zip -r "../../$RELEASES_DIR/Tomo-$VERSION.zip" Tomo.app
cd - > /dev/null

SPARKLE_BIN=$(find ~/Library/Developer/Xcode/DerivedData/Tomo* -path "*/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast" -type f 2>/dev/null | head -n 1)
if [ -z "$SPARKLE_BIN" ]; then
    echo "Error: Could not find Sparkle's generate_appcast binary"
    exit 1
fi

"$SPARKLE_BIN" ./releases
