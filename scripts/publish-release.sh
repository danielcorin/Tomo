#!/bin/bash

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/release-channel.sh"

usage() {
    cat <<'EOF'
Usage:
  scripts/publish-release.sh --version VERSION --build BUILD --notes FILE [options]
  scripts/publish-release.sh --setup-notary-profile [--apple-id APPLE_ID] [options]

Build, sign, notarize, package, and verify a Tomo release from committed source.
Publishing is a separate, explicit step: payload objects and the GitHub Release
are verified before appcast.xml is replaced in Cloudflare R2.

Required release arguments:
  --version VERSION          Assert MARKETING_VERSION; never rewrites source.
  --build BUILD              Assert CURRENT_PROJECT_VERSION; never rewrites source.
  --notes FILE               Tracked Markdown release notes for this version.
  --channel stable|beta      Assert TOMO_RELEASE_CHANNEL from source metadata.

Release options:
  --publish                  Publish to GitHub and Cloudflare R2.
  --dry-run                  Run preflight and print the resolved plan only.
  --keep-work-dir            Preserve archive, export, and appcast work files.
  --allow-dirty              Permit a dirty non-publishing build.
                             This cannot be combined with --publish.
  --output-dir PATH          Artifact directory (default: releases).
  --app PATH                 Reuse an existing notarized app, skipping archive,
                             upload, and Apple's app-notarization wait.
  --project PATH             Xcode project (default: Tomo.xcodeproj).
  --scheme NAME              App scheme (default: Tomo).
  --test-scheme NAME         Unit-test scheme (default: TomoTests).
  --target NAME              App target (default: Tomo).
  --team-id ID               Assert the resolved Xcode development team.
  --identity IDENTITY        Override the Developer ID Application identity.
  --notary-profile PROFILE   notarytool profile (default: MacAppsNotary).
  --notary-timeout SECONDS   App notarization wait limit (default: 1800).
  --repo OWNER/REPO          GitHub repository (default: danielcorin/Tomo).
  -h, --help                 Show this help.

Credential setup:
  --setup-notary-profile     Store the outer-DMG notary credential in Keychain.
  --apple-id APPLE_ID        Apple ID for credential setup. The password comes
                             from APPLE_ID_PASSWORD, or notarytool prompts.

Environment:
  TEAM_ID, DEVELOPER_ID_APPLICATION, NOTARY_PROFILE, NOTARY_TIMEOUT,
  APPLE_ID, APPLE_ID_PASSWORD, RELEASE_OUTPUT_DIR, GH_REPO,
  R2_DEST (default: tomo-r2:tomo),
  PUBLIC_BASE_URL (default: https://tomo.wvlen.com),
  LEGACY_PUBLIC_BASE_URL (default: https://tomo.wvlen.llc; also accepted for
    historical appcast entries, empty to disable),
  SPARKLE_ACCOUNT (default: ed25519),
  SPARKLE_MAX_VERSIONS (default: 10),
  SPARKLE_MAX_DELTAS (default: 5),
  SPARKLE_DELTA_COMPRESSION (default: lzma)
EOF
}

fail() {
    echo "error: $*" >&2
    exit 1
}

require_value() {
    [[ $# -gt 1 ]] || fail "$1 requires a value"
}

command_exists() {
    command -v "$1" >/dev/null 2>&1 || fail "required command not found: $1"
}

canonical_path() {
    local input="$1"
    local parent

    case "$input" in
        /*) ;;
        *) input="$CALLER_PWD/$input" ;;
    esac
    parent="$(cd "$(dirname "$input")" && pwd -P)" || return 1
    printf '%s/%s\n' "$parent" "$(basename "$input")"
}

plist_value() {
    "$PLIST_BUDDY" -c "Print :$1" "$2"
}

file_size() {
    /usr/bin/stat -f '%z' "$1"
}

sha256() {
    shasum -a 256 "$1" | awk '{ print $1 }'
}

md5_digest() {
    md5 -q "$1"
}

xml_string() {
    local xml="$1"
    local expression="$2"
    xmllint --xpath "string($expression)" "$xml"
}

xml_count() {
    local xml="$1"
    local expression="$2"
    xmllint --xpath "count($expression)" "$xml" | awk -F. '{ print $1 }'
}

read_build_settings() {
    local configuration="$1"
    local status
    local output

    set +e
    output="$(xcodebuild \
        -project "$PROJECT_PATH" \
        -scheme "$SCHEME" \
        -configuration "$configuration" \
        -destination 'generic/platform=macOS' \
        -derivedDataPath "$METADATA_DERIVED_DATA_PATH" \
        -clonedSourcePackagesDirPath "$SOURCE_PACKAGES_DIR" \
        -disableAutomaticPackageResolution \
        -onlyUsePackageVersionsFromResolvedFile \
        -showBuildSettings 2>&1)"
    status=$?
    set -e

    if [[ "$status" -ne 0 ]]; then
        printf '%s\n' "$output" >&2
        fail "could not resolve $configuration build settings for target $TARGET"
    fi
    printf '%s\n' "$output"
}

setting_from() {
    local settings="$1"
    local wanted="$2"

    awk -F ' = ' -v wanted="$wanted" '
        {
            key = $1
            sub(/^[[:space:]]+/, "", key)
            if (key == wanted) {
                print $2
                exit
            }
        }
    ' <<< "$settings"
}

require_matching_setting() {
    local key="$1"
    local debug_value
    local release_value

    debug_value="$(setting_from "$DEBUG_BUILD_SETTINGS" "$key")"
    release_value="$(setting_from "$RELEASE_BUILD_SETTINGS" "$key")"
    [[ -n "$debug_value" ]] || fail "$key is empty in Debug"
    [[ -n "$release_value" ]] || fail "$key is empty in Release"
    [[ "$debug_value" == "$release_value" ]] || \
        fail "$key differs between Debug ('$debug_value') and Release ('$release_value')"
    printf '%s\n' "$release_value"
}

resolve_source_metadata() {
    local configured_team

    DEBUG_BUILD_SETTINGS="$(read_build_settings Debug)"
    RELEASE_BUILD_SETTINGS="$(read_build_settings Release)"

    VERSION="$(require_matching_setting MARKETING_VERSION)"
    BUILD_NUMBER="$(require_matching_setting CURRENT_PROJECT_VERSION)"
    RELEASE_CHANNEL="$(require_matching_setting TOMO_RELEASE_CHANNEL)"
    BUNDLE_ID="$(require_matching_setting PRODUCT_BUNDLE_IDENTIFIER)"
    PRODUCT_NAME="$(require_matching_setting PRODUCT_NAME)"
    INFO_PLIST_SETTING="$(require_matching_setting INFOPLIST_FILE)"
    [[ "$(require_matching_setting TARGET_NAME)" == "$TARGET" ]] || \
        fail "scheme $SCHEME does not resolve app target $TARGET"
    configured_team="$(require_matching_setting DEVELOPMENT_TEAM)"

    if [[ -n "$TEAM_ID" ]]; then
        [[ "$TEAM_ID" == "$configured_team" ]] || \
            fail "configured DEVELOPMENT_TEAM is $configured_team, but --team-id/TEAM_ID is $TEAM_ID"
    else
        TEAM_ID="$configured_team"
    fi

    case "$INFO_PLIST_SETTING" in
        /*) SOURCE_INFO_PLIST="$INFO_PLIST_SETTING" ;;
        *) SOURCE_INFO_PLIST="$REPO_ROOT/$INFO_PLIST_SETTING" ;;
    esac
    [[ -f "$SOURCE_INFO_PLIST" ]] || fail "Info.plist not found: $SOURCE_INFO_PLIST"
}

sparkle_pin_version() {
    local pin_count
    local index=0
    local identity

    pin_count="$(plutil -extract pins raw -o - "$PACKAGE_RESOLVED")" || return 1
    [[ "$pin_count" =~ ^[0-9]+$ ]] || return 1
    while [[ "$index" -lt "$pin_count" ]]; do
        identity="$(plutil -extract "pins.$index.identity" raw -o - "$PACKAGE_RESOLVED" 2>/dev/null || true)"
        if [[ "$identity" == "sparkle" ]]; then
            plutil -extract "pins.$index.state.version" raw -o - "$PACKAGE_RESOLVED" 2>/dev/null
            return
        fi
        index=$((index + 1))
    done
    return 1
}

find_developer_id_identity() {
    security find-identity -v -p codesigning | awk -v team="($TEAM_ID)" '
        index($0, "Developer ID Application:") && index($0, team) {
            first = index($0, "\"")
            if (first > 0) {
                rest = substr($0, first + 1)
                last = index(rest, "\"")
                if (last > 1) {
                    print substr(rest, 1, last - 1)
                    exit
                }
            }
        }
    '
}

ensure_release_tree() {
    local dirty

    dirty="$(git -C "$REPO_ROOT" status --porcelain --untracked-files=normal)"
    SOURCE_DIRTY=0
    [[ -z "$dirty" ]] || SOURCE_DIRTY=1
    if [[ -n "$dirty" && ( "$PUBLISH" -eq 1 || "$ALLOW_DIRTY" -eq 0 ) ]]; then
        printf '%s\n' "$dirty" >&2
        fail "the working tree must be clean; commit changes or use --allow-dirty for a non-publishing run"
    fi
}

tag_commit() {
    local tag="$1"
    git -C "$REPO_ROOT" rev-list -n 1 "$tag" 2>/dev/null || true
}

remote_tag_commit() {
    local tag="$1"
    local output
    local peeled
    local direct

    output="$(git -C "$REPO_ROOT" ls-remote --tags "$RELEASE_GIT_REMOTE" \
        "refs/tags/$tag" "refs/tags/$tag^{}")"
    peeled="$(awk -v wanted="refs/tags/$tag^{}" '$2 == wanted { print $1; exit }' <<< "$output")"
    direct="$(awk -v wanted="refs/tags/$tag" '$2 == wanted { print $1; exit }' <<< "$output")"
    if [[ -n "$peeled" ]]; then
        printf '%s\n' "$peeled"
    else
        printf '%s\n' "$direct"
    fi
}

github_slug_from_remote_url() {
    local url="$1"
    local slug

    case "$url" in
        git@github.com:*) slug="${url#git@github.com:}" ;;
        ssh://git@github.com/*) slug="${url#ssh://git@github.com/}" ;;
        https://github.com/*) slug="${url#https://github.com/}" ;;
        *) return 1 ;;
    esac
    slug="${slug%/}"
    slug="${slug%.git}"
    [[ "$slug" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || return 1
    printf '%s\n' "$slug"
}

prepare_publish_preflight() {
    local branch
    local upstream
    local remote_name
    local merge_ref
    local remote_head
    local remote_url
    local remote_github_slug
    local local_tag
    local remote_tag
    local legacy_local
    local legacy_remote

    command_exists gh
    command_exists rclone
    gh auth status >/dev/null 2>&1 || fail "GitHub CLI is not authenticated"

    branch="$(git -C "$REPO_ROOT" branch --show-current)"
    [[ -n "$branch" ]] || fail "publishing from a detached HEAD is not supported"
    upstream="$(git -C "$REPO_ROOT" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null)" || \
        fail "the current branch has no upstream"
    [[ "$(git -C "$REPO_ROOT" rev-parse HEAD)" == "$(git -C "$REPO_ROOT" rev-parse "$upstream")" ]] || \
        fail "HEAD differs from $upstream; push or pull before publishing"

    remote_name="$(git -C "$REPO_ROOT" config "branch.$branch.remote")"
    merge_ref="$(git -C "$REPO_ROOT" config "branch.$branch.merge")"
    [[ -n "$remote_name" && -n "$merge_ref" ]] || fail "could not resolve the upstream remote branch"
    RELEASE_GIT_REMOTE="$remote_name"
    remote_url="$(git -C "$REPO_ROOT" remote get-url "$RELEASE_GIT_REMOTE")" || \
        fail "could not resolve URL for upstream remote $RELEASE_GIT_REMOTE"
    remote_github_slug="$(github_slug_from_remote_url "$remote_url")" || \
        fail "upstream remote $RELEASE_GIT_REMOTE is not a supported GitHub URL: $remote_url"
    [[ "$remote_github_slug" == "$GH_REPOSITORY" ]] || \
        fail "upstream remote maps to $remote_github_slug, but GH_REPO is $GH_REPOSITORY"

    remote_head="$(git -C "$REPO_ROOT" ls-remote "$RELEASE_GIT_REMOTE" "$merge_ref" | awk 'NR == 1 { print $1 }')"
    [[ -n "$remote_head" ]] || fail "could not read $remote_name/$merge_ref"
    [[ "$remote_head" == "$HEAD_COMMIT" ]] || \
        fail "remote branch is $remote_head, but HEAD is $HEAD_COMMIT"

    local_tag="$(tag_commit "$TAG")"
    remote_tag="$(remote_tag_commit "$TAG")"
    [[ -z "$local_tag" || "$local_tag" == "$HEAD_COMMIT" ]] || \
        fail "local tag $TAG points to $local_tag instead of HEAD"
    [[ -z "$remote_tag" || "$remote_tag" == "$HEAD_COMMIT" ]] || \
        fail "remote tag $TAG points to $remote_tag instead of HEAD"

    legacy_local="$(tag_commit "v$VERSION")"
    legacy_remote="$(remote_tag_commit "v$VERSION")"
    [[ -z "$legacy_local" && -z "$legacy_remote" ]] || \
        fail "legacy tag v$VERSION exists; release tags must be the plain version ($TAG)"

    gh repo view "$GH_REPOSITORY" >/dev/null 2>&1 || \
        fail "cannot access GitHub repository $GH_REPOSITORY"

    GH_RELEASE_EXISTS=0
    if gh release view "$TAG" --repo "$GH_REPOSITORY" >/dev/null 2>&1; then
        GH_RELEASE_EXISTS=1
        verify_github_release_channel
        [[ -n "$remote_tag" && "$remote_tag" == "$HEAD_COMMIT" ]] || \
            fail "GitHub Release $TAG exists without a matching remote tag"
    fi
}

store_notary_profile() {
    [[ -n "$APPLE_ID" ]] || fail "--apple-id or APPLE_ID is required"
    if [[ -n "$APPLE_ID_PASSWORD" ]]; then
        xcrun notarytool store-credentials "$NOTARY_PROFILE" \
            --apple-id "$APPLE_ID" \
            --team-id "$TEAM_ID" \
            --password "$APPLE_ID_PASSWORD"
    else
        echo "notarytool will securely prompt for an app-specific password."
        xcrun notarytool store-credentials "$NOTARY_PROFILE" \
            --apple-id "$APPLE_ID" \
            --team-id "$TEAM_ID"
    fi
    xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null
}

ensure_notary_profile() {
    if xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
        return
    fi
    fail "notary profile '$NOTARY_PROFILE' is unavailable; run scripts/publish-release.sh --setup-notary-profile --apple-id you@example.com"
}

verify_app() {
    local app="$1"
    local info="$app/Contents/Info.plist"
    local actual_version
    local actual_build
    local actual_bundle
    local actual_team
    local executable
    local architectures
    local signature
    local public_key
    local feed_url
    local cli="$app/Contents/Helpers/tomo"

    [[ -d "$app" && -f "$info" ]] || fail "invalid app bundle: $app"
    [[ -x "$cli" ]] || fail "app is missing the executable companion CLI at Contents/Helpers/tomo"
    echo "Verifying $app..."
    codesign --verify --deep --strict --verbose=4 "$app"
    codesign --verify --strict --verbose=4 "$cli"
    "$cli" help >/dev/null
    xcrun stapler validate "$app"
    spctl --assess --type execute --verbose=4 "$app"
    syspolicy_check distribution "$app"

    actual_version="$(plist_value CFBundleShortVersionString "$info")"
    actual_build="$(plist_value CFBundleVersion "$info")"
    actual_bundle="$(plist_value CFBundleIdentifier "$info")"
    executable="$(plist_value CFBundleExecutable "$info")"
    public_key="$(plist_value SUPublicEDKey "$info")"
    feed_url="$(plist_value SUFeedURL "$info")"
    signature="$(codesign -dvvv "$app" 2>&1)"
    actual_team="$(awk -F= '/^TeamIdentifier=/ { print $2; exit }' <<< "$signature")"
    architectures="$(lipo -archs "$app/Contents/MacOS/$executable")"

    [[ "$actual_version" == "$VERSION" ]] || fail "app version is $actual_version, expected $VERSION"
    [[ "$actual_build" == "$BUILD_NUMBER" ]] || fail "app build is $actual_build, expected $BUILD_NUMBER"
    [[ "$(plist_value TomoReleaseChannel "$info")" == "$RELEASE_CHANNEL" ]] || fail "app release channel does not match $RELEASE_CHANNEL"
    [[ "$actual_bundle" == "$BUNDLE_ID" ]] || fail "app bundle ID is $actual_bundle, expected $BUNDLE_ID"
    [[ "$actual_team" == "$TEAM_ID" ]] || fail "app Team ID is $actual_team, expected $TEAM_ID"
    [[ "$public_key" == "$SPARKLE_PUBLIC_KEY" ]] || fail "app Sparkle key does not match Keychain account $SPARKLE_ACCOUNT"
    [[ "$feed_url" == "$PUBLIC_BASE_URL/appcast.xml" ]] || \
        fail "app feed URL is $feed_url, expected $PUBLIC_BASE_URL/appcast.xml"
    grep -q 'flags=.*runtime' <<< "$signature" || fail "app is missing hardened runtime"

    case " $architectures " in
        *" arm64 "*) ;;
        *) fail "app is missing arm64" ;;
    esac
    case " $architectures " in
        *" x86_64 "*) ;;
        *) fail "app is missing x86_64" ;;
    esac
    echo "Verified $PRODUCT_NAME $VERSION ($BUILD_NUMBER), Team $TEAM_ID, $architectures."
}

# Notarize the exported app with the keychain notary profile, the same
# mechanism the DMG uses. The previous flow uploaded through Xcode's
# account-bound `destination: upload` export, which fails with "No Accounts"
# on machines where no Apple ID is signed into Xcode.
notarize_and_staple_app() {
    local zip_path="$WORK_DIR/$PRODUCT_NAME-notarize.zip"

    echo "Submitting the app for notarization..."
    ditto -c -k --keepParent "$APP_PATH" "$zip_path"
    xcrun notarytool submit "$zip_path" \
        --keychain-profile "$NOTARY_PROFILE" \
        --wait \
        --timeout "${NOTARY_TIMEOUT_SECONDS}s"
    rm -f "$zip_path"
    xcrun stapler staple "$APP_PATH"
}

resolve_pinned_packages() {
    echo "Resolving packages from tracked Package.resolved (Sparkle $SPARKLE_PIN)..."
    xcodebuild \
        -project "$PROJECT_PATH" \
        -scheme "$SCHEME" \
        -clonedSourcePackagesDirPath "$SOURCE_PACKAGES_DIR" \
        -disableAutomaticPackageResolution \
        -onlyUsePackageVersionsFromResolvedFile \
        -resolvePackageDependencies
    [[ "$(sha256 "$PACKAGE_RESOLVED")" == "$PACKAGE_RESOLVED_SHA" ]] || \
        fail "xcodebuild modified Package.resolved"
}

run_unit_tests() {
    echo "Checking release publication safeguards..."
    bash "$REPO_ROOT/tests/publish-release-safety.sh"
    bash "$REPO_ROOT/tests/beta-release-safety.sh"
    echo "Running unit tests..."
    xcodebuild \
        -project "$PROJECT_PATH" \
        -scheme "$TEST_SCHEME" \
        -configuration Debug \
        -destination 'platform=macOS' \
        -derivedDataPath "$DERIVED_DATA_PATH" \
        -clonedSourcePackagesDirPath "$SOURCE_PACKAGES_DIR" \
        -disableAutomaticPackageResolution \
        -onlyUsePackageVersionsFromResolvedFile \
        test
}

archive_and_export_app() {
    plutil -create xml1 "$EXPORT_OPTIONS"
    "$PLIST_BUDDY" -c 'Add :destination string export' "$EXPORT_OPTIONS"
    "$PLIST_BUDDY" -c 'Add :method string developer-id' "$EXPORT_OPTIONS"
    "$PLIST_BUDDY" -c 'Add :signingCertificate string Developer ID Application' "$EXPORT_OPTIONS"
    "$PLIST_BUDDY" -c 'Add :signingStyle string automatic' "$EXPORT_OPTIONS"
    "$PLIST_BUDDY" -c "Add :teamID string $TEAM_ID" "$EXPORT_OPTIONS"

    echo "Archiving $PRODUCT_NAME $VERSION ($BUILD_NUMBER)..."
    xcodebuild \
        -project "$PROJECT_PATH" \
        -scheme "$SCHEME" \
        -configuration Release \
        -destination 'generic/platform=macOS' \
        -derivedDataPath "$DERIVED_DATA_PATH" \
        -clonedSourcePackagesDirPath "$SOURCE_PACKAGES_DIR" \
        -disableAutomaticPackageResolution \
        -onlyUsePackageVersionsFromResolvedFile \
        -archivePath "$ARCHIVE_PATH" \
        -allowProvisioningUpdates \
        archive

    echo "Developer ID-signing the app locally..."
    xcodebuild \
        -exportArchive \
        -archivePath "$ARCHIVE_PATH" \
        -exportPath "$EXPORT_PATH" \
        -exportOptionsPlist "$EXPORT_OPTIONS" \
        -allowProvisioningUpdates

    APP_PATH="$(find "$EXPORT_PATH" -maxdepth 1 -type d -name '*.app' -print -quit)"
    [[ -n "$APP_PATH" && -d "$APP_PATH" ]] || fail "Xcode exported no app at $EXPORT_PATH"
    notarize_and_staple_app
}

# Rendering lives in render-release-notes.sh so notes can be previewed and
# regenerated outside a full release run.
render_notes_html() {
    "$RENDER_NOTES_SCRIPT" "$1" "$2"
}

mount_dmg() {
    local plist="$WORK_DIR/mount.plist"
    local index=0
    local candidate

    hdiutil attach -nobrowse -readonly -plist "$DMG_PATH" > "$plist"
    while [[ "$index" -lt 32 ]]; do
        candidate="$("$PLIST_BUDDY" -c "Print :system-entities:$index:mount-point" "$plist" 2>/dev/null || true)"
        if [[ -n "$candidate" && -d "$candidate" ]]; then
            MOUNT_POINT="$candidate"
            return
        fi
        index=$((index + 1))
    done
    fail "could not determine the mounted DMG path"
}

verify_dmg() {
    local mounted_app

    hdiutil verify "$DMG_PATH"
    codesign --verify --verbose=4 "$DMG_PATH"
    xcrun stapler validate "$DMG_PATH"
    spctl --assess --type open --context context:primary-signature --verbose=4 "$DMG_PATH"
    mount_dmg
    mounted_app="$MOUNT_POINT/$PRODUCT_NAME.app"
    [[ -L "$MOUNT_POINT/Applications" ]] || fail "DMG is missing the Applications symlink"
    [[ "$(readlink "$MOUNT_POINT/Applications")" == "/Applications" ]] || \
        fail "DMG Applications symlink has an unexpected target"
    verify_app "$mounted_app"
    hdiutil detach "$MOUNT_POINT"
    MOUNT_POINT=""
}

build_and_verify_dmg() {
    echo "Creating $DMG_NAME..."
    TOMO_BUNDLE_ID="$BUNDLE_ID" "$CREATE_DMG_SCRIPT" "$APP_PATH" "$DMG_PATH"
    echo "Signing $DMG_NAME with $IDENTITY..."
    codesign --force --sign "$IDENTITY" --timestamp "$DMG_PATH"
    codesign --verify --verbose=4 "$DMG_PATH"

    echo "Submitting the DMG for notarization..."
    xcrun notarytool submit "$DMG_PATH" \
        --keychain-profile "$NOTARY_PROFILE" \
        --wait
    xcrun stapler staple "$DMG_PATH"
    verify_dmg
}

download_url() {
    local url="$1"
    local destination="$2"
    curl --fail --location --silent --show-error --retry 3 \
        -H 'Cache-Control: no-cache' \
        "$url" \
        --output "$destination"
}

hydrate_appcast_workspace() {
    local live_url="$PUBLIC_BASE_URL/appcast.xml"
    local item_count
    local download_count
    local index
    local url
    local filename
    local current_build
    local enclosure_length
    local enclosure_signature

    mkdir -p "$APPCAST_DIR"
    echo "Hydrating isolated appcast workspace from $live_url..."
    download_url "$live_url?release-preflight=$BUILD_NUMBER" "$PREVIOUS_APPCAST"
    xmllint --noout "$PREVIOUS_APPCAST"
    APPCAST_BASE_SHA256="$(sha256 "$PREVIOUS_APPCAST")"
    cp "$PREVIOUS_APPCAST" "$APPCAST_DIR/appcast.xml"
    cp "$PREVIOUS_APPCAST" "$PREVIOUS_APPCAST_OUTPUT"

    current_build="$(xml_string "$PREVIOUS_APPCAST" "(//*[local-name()='item'])[1]/*[local-name()='version']")"
    [[ "$current_build" =~ ^[0-9]+$ ]] || fail "live appcast has an invalid current build: $current_build"
    [[ "$current_build" -lt "$BUILD_NUMBER" ]] || \
        fail "live appcast build $current_build is not older than release build $BUILD_NUMBER"

    item_count="$(xml_count "$PREVIOUS_APPCAST" "//*[local-name()='channel']/*[local-name()='item']")"
    download_count="$SPARKLE_MAX_DELTAS"
    [[ "$download_count" -le "$item_count" ]] || download_count="$item_count"
    index=1
    while [[ "$index" -le "$download_count" ]]; do
        url="$(xml_string "$PREVIOUS_APPCAST" "(//*[local-name()='channel']/*[local-name()='item'])[$index]/*[local-name()='enclosure']/@url")"
        [[ "$url" == "$PUBLIC_BASE_URL/"* ||
           ( -n "$LEGACY_PUBLIC_BASE_URL" && "$url" == "$LEGACY_PUBLIC_BASE_URL/"* ) ]] ||
            fail "historical enclosure is outside $PUBLIC_BASE_URL: $url"
        filename="$(basename "${url%%\?*}")"
        enclosure_length="$(xml_string "$PREVIOUS_APPCAST" "(//*[local-name()='channel']/*[local-name()='item'])[$index]/*[local-name()='enclosure']/@length")"
        enclosure_signature="$(xml_string "$PREVIOUS_APPCAST" "(//*[local-name()='channel']/*[local-name()='item'])[$index]/*[local-name()='enclosure']/@*[local-name()='edSignature']")"
        [[ "$filename" =~ ^[A-Za-z0-9._-]+[.]dmg$ ]] || fail "unsafe historical DMG name: $filename"
        echo "Downloading historical archive $filename for delta generation..."
        download_url "$url" "$APPCAST_DIR/$filename"
        [[ "$enclosure_length" == "$(file_size "$APPCAST_DIR/$filename")" ]] || \
            fail "historical archive length does not match the live appcast: $filename"
        validate_sparkle_signature "$APPCAST_DIR/$filename" "$enclosure_signature"
        index=$((index + 1))
    done

    cp "$DMG_PATH" "$APPCAST_DIR/$DMG_NAME"
    cp "$HTML_PATH" "$APPCAST_DIR/$HTML_NAME"
}

validate_sparkle_signature() {
    local file="$1"
    local signature="$2"
    [[ -n "$signature" ]] || fail "missing Sparkle signature for $(basename "$file")"
    "$SPARKLE_SIGN_UPDATE" \
        --account "$SPARKLE_ACCOUNT" \
        --verify "$file" "$signature" >/dev/null
}

validate_appcast() {
    local appcast="$1"
    local assets_dir="$2"
    local top_item="(//*[local-name()='channel']/*[local-name()='item'])[1]"
    local actual_build
    local actual_version
    local notes_url
    local enclosure_url
    local enclosure_length
    local enclosure_signature
    local enclosure_name
    local delta_count
    local index
    local delta_url
    local delta_name
    local delta_length
    local delta_signature
    local delta_from

    xmllint --noout "$appcast"
    actual_build="$(xml_string "$appcast" "$top_item/*[local-name()='version']")"
    actual_version="$(xml_string "$appcast" "$top_item/*[local-name()='shortVersionString']")"
    notes_url="$(xml_string "$appcast" "$top_item/*[local-name()='releaseNotesLink']")"
    enclosure_url="$(xml_string "$appcast" "$top_item/*[local-name()='enclosure']/@url")"
    enclosure_length="$(xml_string "$appcast" "$top_item/*[local-name()='enclosure']/@length")"
    enclosure_signature="$(xml_string "$appcast" "$top_item/*[local-name()='enclosure']/@*[local-name()='edSignature']")"
    enclosure_name="$(basename "${enclosure_url%%\?*}")"

    [[ "$actual_build" == "$BUILD_NUMBER" ]] || fail "appcast build is $actual_build, expected $BUILD_NUMBER"
    [[ "$actual_version" == "$VERSION" ]] || fail "appcast version is $actual_version, expected $VERSION"
    tomo_validate_appcast_channel "$appcast" "$BUILD_NUMBER" "$RELEASE_CHANNEL" || fail "appcast channel mismatch"
    if [[ "$RELEASE_CHANNEL" == "beta" && -f "${PREVIOUS_APPCAST_OUTPUT:-}" ]]; then
        tomo_validate_stable_update_preserved "$PREVIOUS_APPCAST_OUTPUT" "$appcast" "$PUBLIC_BASE_URL/" || fail "beta appcast changed the stable update"
    fi
    [[ "$notes_url" == "$PUBLIC_BASE_URL/$HTML_NAME" ]] || fail "unexpected release notes URL: $notes_url"
    [[ "$enclosure_url" == "$PUBLIC_BASE_URL/$DMG_NAME" ]] || fail "unexpected enclosure URL: $enclosure_url"
    [[ "$enclosure_name" == "$DMG_NAME" ]] || fail "unexpected enclosure filename: $enclosure_name"
    [[ -f "$assets_dir/$enclosure_name" ]] || fail "missing enclosure asset: $enclosure_name"
    [[ "$enclosure_length" == "$(file_size "$assets_dir/$enclosure_name")" ]] || \
        fail "appcast enclosure length does not match $enclosure_name"
    validate_sparkle_signature "$assets_dir/$enclosure_name" "$enclosure_signature"

    delta_count="$(xml_count "$appcast" "$top_item/*[local-name()='deltas']/*[local-name()='enclosure']")"
    [[ "$delta_count" -le "$SPARKLE_MAX_DELTAS" ]] || fail "appcast generated $delta_count deltas, maximum is $SPARKLE_MAX_DELTAS"
    index=1
    while [[ "$index" -le "$delta_count" ]]; do
        delta_url="$(xml_string "$appcast" "($top_item/*[local-name()='deltas']/*[local-name()='enclosure'])[$index]/@url")"
        delta_name="$(basename "${delta_url%%\?*}")"
        delta_length="$(xml_string "$appcast" "($top_item/*[local-name()='deltas']/*[local-name()='enclosure'])[$index]/@length")"
        delta_signature="$(xml_string "$appcast" "($top_item/*[local-name()='deltas']/*[local-name()='enclosure'])[$index]/@*[local-name()='edSignature']")"
        delta_from="$(xml_string "$appcast" "($top_item/*[local-name()='deltas']/*[local-name()='enclosure'])[$index]/@*[local-name()='deltaFrom']")"
        [[ "$delta_url" == "$PUBLIC_BASE_URL/"* ]] || fail "delta URL is outside $PUBLIC_BASE_URL: $delta_url"
        [[ "$delta_name" =~ ^[A-Za-z0-9._-]+[.]delta$ ]] || fail "unsafe delta filename: $delta_name"
        [[ "$delta_from" =~ ^[0-9]+$ ]] || fail "invalid delta source build: $delta_from"
        [[ "$delta_from" -lt "$BUILD_NUMBER" ]] || fail "delta source $delta_from is not older than $BUILD_NUMBER"
        [[ -f "$assets_dir/$delta_name" ]] || fail "missing generated delta: $delta_name"
        [[ "$delta_length" == "$(file_size "$assets_dir/$delta_name")" ]] || \
            fail "appcast delta length does not match $delta_name"
        validate_sparkle_signature "$assets_dir/$delta_name" "$delta_signature"
        index=$((index + 1))
    done
}

generate_appcast() {
    local generated_delta

    SPARKLE_GENERATE_APPCAST="$SOURCE_PACKAGES_DIR/artifacts/sparkle/Sparkle/bin/generate_appcast"
    SPARKLE_GENERATE_KEYS="$SOURCE_PACKAGES_DIR/artifacts/sparkle/Sparkle/bin/generate_keys"
    SPARKLE_SIGN_UPDATE="$SOURCE_PACKAGES_DIR/artifacts/sparkle/Sparkle/bin/sign_update"
    [[ -x "$SPARKLE_GENERATE_APPCAST" ]] || fail "pinned Sparkle generator not found: $SPARKLE_GENERATE_APPCAST"
    [[ -x "$SPARKLE_GENERATE_KEYS" ]] || fail "pinned Sparkle key tool not found: $SPARKLE_GENERATE_KEYS"
    [[ -x "$SPARKLE_SIGN_UPDATE" ]] || fail "pinned Sparkle signing tool not found: $SPARKLE_SIGN_UPDATE"

    SPARKLE_PUBLIC_KEY="$("$SPARKLE_GENERATE_KEYS" --account "$SPARKLE_ACCOUNT" -p)"
    [[ -n "$SPARKLE_PUBLIC_KEY" ]] || fail "Sparkle account '$SPARKLE_ACCOUNT' has no public key"
    [[ "$SPARKLE_PUBLIC_KEY" == "$(plist_value SUPublicEDKey "$APP_PATH/Contents/Info.plist")" ]] || \
        fail "Sparkle account '$SPARKLE_ACCOUNT' does not match the app's SUPublicEDKey"

    hydrate_appcast_workspace
    echo "Generating appcast with pinned Sparkle $SPARKLE_PIN..."
    "$UPDATE_APPCAST_SCRIPT" \
        --sparkle-bin "$SPARKLE_GENERATE_APPCAST" \
        --build "$BUILD_NUMBER" \
        --version "$VERSION" \
        --channel "$RELEASE_CHANNEL" \
        --account "$SPARKLE_ACCOUNT" \
        --download-url-prefix "$PUBLIC_BASE_URL/" \
        --release-notes-url-prefix "$PUBLIC_BASE_URL/" \
        --maximum-versions "$SPARKLE_MAX_VERSIONS" \
        --maximum-deltas "$SPARKLE_MAX_DELTAS" \
        --delta-compression "$SPARKLE_DELTA_COMPRESSION" \
        "$APPCAST_DIR"

    validate_appcast "$APPCAST_DIR/appcast.xml" "$APPCAST_DIR"
    cp "$APPCAST_DIR/appcast.xml" "$APPCAST_OUTPUT"
    while IFS= read -r generated_delta; do
        cp "$generated_delta" "$OUT_DIR/$(basename "$generated_delta")"
    done < <(find "$APPCAST_DIR" -maxdepth 1 -type f -name "$PRODUCT_NAME$BUILD_NUMBER-*.delta" -print | LC_ALL=C sort)
    validate_appcast "$APPCAST_OUTPUT" "$OUT_DIR"
}

write_checksums() {
    local delta

    (
        cd "$OUT_DIR"
        shasum -a 256 "$DMG_NAME"
        shasum -a 256 "$HTML_NAME"
        while IFS= read -r delta; do
            shasum -a 256 "$(basename "$delta")"
        done < <(find . -maxdepth 1 -type f -name "$PRODUCT_NAME$BUILD_NUMBER-*.delta" -print | LC_ALL=C sort)
        shasum -a 256 "$(basename "$APPCAST_OUTPUT")"
    ) > "$CHECKSUM_PATH"
    (
        cd "$OUT_DIR"
        shasum -a 256 -c "$(basename "$CHECKSUM_PATH")"
    )
}

manifest_value() {
    local key="$1"
    awk -F '\t' -v key="$key" '$1 == key { print $2; exit }' "$MANIFEST_PATH"
}

manifest_lists_file() {
    local filename="$1"
    awk -F '\t' -v filename="$filename" '
        $1 == "FILE" && $4 == filename { found = 1 }
        END { exit(found ? 0 : 1) }
    ' "$MANIFEST_PATH"
}

artifact_manifest_matches() {
    local line_type
    local expected_hash
    local expected_size
    local filename
    local path
    local delta
    local manifest_base

    [[ -f "$MANIFEST_PATH" ]] || return 1
    [[ "$(manifest_value FORMAT)" == "3" ]] || return 1
    [[ "$(manifest_value VERSION)" == "$VERSION" ]] || return 1
    [[ "$(manifest_value CHANNEL)" == "$RELEASE_CHANNEL" ]] || return 1
    [[ "$(manifest_value BUILD)" == "$BUILD_NUMBER" ]] || return 1
    [[ "$(manifest_value COMMIT)" == "$HEAD_COMMIT" ]] || return 1
    [[ "$(manifest_value DIRTY)" == "0" ]] || return 1
    [[ "$(manifest_value BUNDLE_ID)" == "$BUNDLE_ID" ]] || return 1
    [[ "$(manifest_value TEAM_ID)" == "$TEAM_ID" ]] || return 1
    [[ "$(manifest_value IDENTITY)" == "$IDENTITY" ]] || return 1
    [[ "$(manifest_value NOTES_SHA256)" == "$(sha256 "$NOTES_PATH")" ]] || return 1
    [[ "$(manifest_value PACKAGE_RESOLVED_SHA256)" == "$PACKAGE_RESOLVED_SHA" ]] || return 1
    [[ "$(manifest_value PUBLIC_BASE_URL)" == "$PUBLIC_BASE_URL" ]] || return 1
    [[ "$(manifest_value R2_DEST)" == "$R2_DEST" ]] || return 1
    [[ "$(manifest_value GH_REPOSITORY)" == "$GH_REPOSITORY" ]] || return 1
    [[ "$(manifest_value SPARKLE_ACCOUNT)" == "$SPARKLE_ACCOUNT" ]] || return 1
    [[ "$(manifest_value SPARKLE_PIN)" == "$SPARKLE_PIN" ]] || return 1
    [[ "$(manifest_value SPARKLE_MAX_VERSIONS)" == "$SPARKLE_MAX_VERSIONS" ]] || return 1
    [[ "$(manifest_value SPARKLE_MAX_DELTAS)" == "$SPARKLE_MAX_DELTAS" ]] || return 1
    [[ "$(manifest_value SPARKLE_DELTA_COMPRESSION)" == "$SPARKLE_DELTA_COMPRESSION" ]] || return 1
    manifest_base="$(manifest_value APPCAST_BASE_SHA256)"
    [[ "$manifest_base" =~ ^[0-9a-f]{64}$ ]] || return 1
    APPCAST_BASE_SHA256="$manifest_base"

    while IFS=$'\t' read -r line_type expected_hash expected_size filename; do
        [[ "$line_type" == "FILE" ]] || continue
        [[ "$filename" =~ ^[A-Za-z0-9._-]+$ ]] || return 1
        path="$OUT_DIR/$filename"
        [[ -f "$path" ]] || return 1
        [[ "$(file_size "$path")" == "$expected_size" ]] || return 1
        [[ "$(sha256 "$path")" == "$expected_hash" ]] || return 1
    done < "$MANIFEST_PATH"

    for filename in "$DMG_NAME" "$HTML_NAME" "$(basename "$APPCAST_OUTPUT")" "$CHECKSUM_NAME"; do
        manifest_lists_file "$filename" || return 1
    done
    while IFS= read -r delta; do
        manifest_lists_file "$(basename "$delta")" || return 1
    done < <(find "$OUT_DIR" -maxdepth 1 -type f -name "$PRODUCT_NAME$BUILD_NUMBER-*.delta" -print | LC_ALL=C sort)
    return 0
}

write_release_manifest() {
    local artifact

    [[ "$APPCAST_BASE_SHA256" =~ ^[0-9a-f]{64}$ ]] || \
        fail "cannot write release manifest without the source appcast hash"
    {
        printf 'FORMAT\t3\n'
        printf 'VERSION\t%s\n' "$VERSION"
        printf 'CHANNEL\t%s\n' "$RELEASE_CHANNEL"
        printf 'BUILD\t%s\n' "$BUILD_NUMBER"
        printf 'COMMIT\t%s\n' "$HEAD_COMMIT"
        printf 'DIRTY\t%s\n' "$SOURCE_DIRTY"
        printf 'BUNDLE_ID\t%s\n' "$BUNDLE_ID"
        printf 'TEAM_ID\t%s\n' "$TEAM_ID"
        printf 'IDENTITY\t%s\n' "$IDENTITY"
        printf 'NOTES_SHA256\t%s\n' "$(sha256 "$NOTES_PATH")"
        printf 'PACKAGE_RESOLVED_SHA256\t%s\n' "$PACKAGE_RESOLVED_SHA"
        printf 'PUBLIC_BASE_URL\t%s\n' "$PUBLIC_BASE_URL"
        printf 'R2_DEST\t%s\n' "$R2_DEST"
        printf 'GH_REPOSITORY\t%s\n' "$GH_REPOSITORY"
        printf 'SPARKLE_ACCOUNT\t%s\n' "$SPARKLE_ACCOUNT"
        printf 'SPARKLE_PIN\t%s\n' "$SPARKLE_PIN"
        printf 'SPARKLE_MAX_VERSIONS\t%s\n' "$SPARKLE_MAX_VERSIONS"
        printf 'SPARKLE_MAX_DELTAS\t%s\n' "$SPARKLE_MAX_DELTAS"
        printf 'SPARKLE_DELTA_COMPRESSION\t%s\n' "$SPARKLE_DELTA_COMPRESSION"
        printf 'APPCAST_BASE_SHA256\t%s\n' "$APPCAST_BASE_SHA256"
        for artifact in "$DMG_PATH" "$HTML_PATH"; do
            printf 'FILE\t%s\t%s\t%s\n' \
                "$(sha256 "$artifact")" "$(file_size "$artifact")" "$(basename "$artifact")"
        done
        while IFS= read -r artifact; do
            printf 'FILE\t%s\t%s\t%s\n' \
                "$(sha256 "$artifact")" "$(file_size "$artifact")" "$(basename "$artifact")"
        done < <(find "$OUT_DIR" -maxdepth 1 -type f -name "$PRODUCT_NAME$BUILD_NUMBER-*.delta" -print | LC_ALL=C sort)
        for artifact in "$APPCAST_OUTPUT" "$CHECKSUM_PATH"; do
            printf 'FILE\t%s\t%s\t%s\n' \
                "$(sha256 "$artifact")" "$(file_size "$artifact")" "$(basename "$artifact")"
        done
    } > "$MANIFEST_PATH"
}

recover_reviewed_artifacts() {
    local recovered_manifest=0
    local line_type
    local expected_hash
    local expected_size
    local filename
    local destination
    local status

    [[ "$PUBLISH" -eq 1 ]] || return 1
    echo "Looking for a reviewed artifact manifest from a partial release..."
    rm -f \
        "$DMG_PATH" "$HTML_PATH" "$CHECKSUM_PATH" "$MANIFEST_PATH" \
        "$APPCAST_OUTPUT" "$PREVIOUS_APPCAST_OUTPUT"
    find "$OUT_DIR" -maxdepth 1 -type f \
        -name "$PRODUCT_NAME$BUILD_NUMBER-*.delta" -delete

    set +e
    rclone copyto "$(remote_object "$MANIFEST_NAME")" "$MANIFEST_PATH" >/dev/null 2>&1
    status=$?
    set -e
    # rclone copyto can exit 0 without copying when the source object does
    # not exist; only trust the download if the file actually landed.
    if [[ "$status" -eq 0 && -f "$MANIFEST_PATH" ]]; then
        recovered_manifest=1
        echo "Recovered $MANIFEST_NAME from R2."
    elif [[ "$GH_RELEASE_EXISTS" -eq 1 ]]; then
        rm -f "$MANIFEST_PATH"
        set +e
        gh release download "$TAG" \
            --repo "$GH_REPOSITORY" \
            --pattern "$MANIFEST_NAME" \
            --dir "$OUT_DIR" >/dev/null 2>&1
        status=$?
        set -e
        if [[ "$status" -eq 0 ]]; then
            recovered_manifest=1
            echo "Recovered $MANIFEST_NAME from GitHub."
        fi
    fi
    [[ "$recovered_manifest" -eq 1 ]] || return 1

    while IFS=$'\t' read -r line_type expected_hash expected_size filename; do
        [[ "$line_type" == "FILE" ]] || continue
        [[ "$filename" =~ ^[A-Za-z0-9._-]+$ ]] || fail "unsafe filename in recovered manifest"
        destination="$OUT_DIR/$filename"
        rm -f "$destination"
        set +e
        rclone copyto "$(remote_object "$filename")" "$destination" >/dev/null 2>&1
        status=$?
        set -e
        if [[ "$status" -ne 0 && "$GH_RELEASE_EXISTS" -eq 1 ]]; then
            rm -f "$destination"
            set +e
            gh release download "$TAG" \
                --repo "$GH_REPOSITORY" \
                --pattern "$filename" \
                --dir "$OUT_DIR" >/dev/null 2>&1
            status=$?
            set -e
        fi
        [[ "$status" -eq 0 && -f "$destination" ]] || \
            fail "could not recover reviewed artifact $filename"
    done < "$MANIFEST_PATH"

    artifact_manifest_matches || \
        fail "recovered artifact manifest or payloads do not match this release"
    echo "Recovered and verified the reviewed artifact set."
    return 0
}

remote_object() {
    printf '%s/%s\n' "$R2_DEST" "$1"
}

r2_path_md5() {
    local path="$1"
    rclone hashsum MD5 "$path" 2>/dev/null |
        awk 'NR == 1 { print $1 }' || true
}

r2_object_md5() {
    local name="$1"
    r2_path_md5 "$(remote_object "$name")"
}

r2_path_md5_retry() {
    local path="$1"
    local max_attempts="${2:-5}"
    local retry_delay="${3:-1}"
    local attempt=1
    local actual

    while [[ "$attempt" -le "$max_attempts" ]]; do
        actual="$(r2_path_md5 "$path" || true)"
        if [[ "$actual" =~ ^[0-9A-Fa-f]{32}$ ]]; then
            printf '%s\n' "$actual" | tr '[:upper:]' '[:lower:]'
            return 0
        fi
        if [[ "$attempt" -lt "$max_attempts" ]]; then
            sleep "$retry_delay"
        fi
        attempt=$((attempt + 1))
    done
    return 1
}

conditional_r2_replace() {
    local local_file="$1"
    local remote_name="$2"
    local expected_etag="$3"
    local cache_control="${4:-}"
    local -a upload_options=()
    local status
    local actual

    if [[ -n "$cache_control" ]]; then
        upload_options+=(--header-upload "Cache-Control: $cache_control")
    fi
    set +e
    rclone copyto \
        --s3-no-check-bucket \
        --retries 1 \
        --low-level-retries 1 \
        --header-upload "If-Match: \"$expected_etag\"" \
        ${upload_options[@]+"${upload_options[@]}"} \
        "$local_file" "$(remote_object "$remote_name")"
    status=$?
    set -e
    if [[ "$status" -eq 0 ]]; then
        return 0
    fi

    # A connection can fail after R2 committed the conditional write. Treat the
    # operation as successful only when the backend now has the intended bytes.
    actual="$(r2_object_md5 "$remote_name")"
    [[ "$actual" == "$(md5_digest "$local_file")" ]]
}

conditional_r2_create() {
    local local_file="$1"
    local remote_name="$2"
    local cache_control="${3:-}"
    local -a upload_options=()
    local status
    local actual

    if [[ -n "$cache_control" ]]; then
        upload_options+=(--header-upload "Cache-Control: $cache_control")
    fi
    set +e
    rclone copyto \
        --s3-no-check-bucket \
        --retries 1 \
        --low-level-retries 1 \
        --header-upload 'If-None-Match: *' \
        ${upload_options[@]+"${upload_options[@]}"} \
        "$local_file" "$(remote_object "$remote_name")"
    status=$?
    set -e
    if [[ "$status" -eq 0 ]]; then
        return 0
    fi

    # As with a conditional replacement, accept an ambiguous transport failure
    # only when R2 now contains the intended bytes.
    actual="$(r2_object_md5 "$remote_name")"
    [[ "$actual" == "$(md5_digest "$local_file")" ]]
}

acquire_release_lock() {
    local status
    local expected
    local actual

    RELEASE_LOCK_OBJECT="$R2_DEST/.release-lock/appcast.xml.lock"
    RELEASE_LOCK_FILE="$WORK_DIR/appcast-release-lock.txt"
    {
        printf 'product=%s\n' "$PRODUCT_NAME"
        printf 'version=%s\n' "$VERSION"
        printf 'build=%s\n' "$BUILD_NUMBER"
        printf 'commit=%s\n' "$HEAD_COMMIT"
        printf 'token=%s-%s\n' "$(basename "$WORK_DIR")" "$$"
    } > "$RELEASE_LOCK_FILE"
    expected="$(md5_digest "$RELEASE_LOCK_FILE")"

    echo "Acquiring the R2 release lock..."
    set +e
    rclone copyto \
        --s3-no-check-bucket \
        --retries 1 \
        --low-level-retries 1 \
        --header-upload 'If-None-Match: *' \
        "$RELEASE_LOCK_FILE" "$RELEASE_LOCK_OBJECT"
    status=$?
    set -e
    # A zero status proves this process created the If-None-Match object. Keep
    # that ownership state even if the immediate readback is temporarily
    # unavailable so the EXIT cleanup can retry and remove our lock.
    if [[ "$status" -eq 0 ]]; then
        RELEASE_LOCK_HELD=1
    fi
    actual="$(r2_path_md5_retry "$RELEASE_LOCK_OBJECT" || true)"
    if [[ "$actual" == "$expected" ]]; then
        RELEASE_LOCK_HELD=1
        return
    fi

    if [[ "$RELEASE_LOCK_HELD" -eq 1 ]]; then
        fail "created $RELEASE_LOCK_OBJECT but could not verify its ownership after bounded retries; cleanup will retry before exiting"
    fi
    fail "another release holds $RELEASE_LOCK_OBJECT; verify no publisher is running before removing a stale lock"
}

release_publish_lock() {
    local expected
    local actual

    [[ "${RELEASE_LOCK_HELD:-0}" -eq 1 ]] || return 0
    expected="$(md5_digest "$RELEASE_LOCK_FILE")"
    actual="$(r2_path_md5_retry "$RELEASE_LOCK_OBJECT" || true)"
    if [[ "$actual" != "$expected" ]]; then
        echo "WARNING: release lock ownership changed; refusing to delete $RELEASE_LOCK_OBJECT" >&2
        RELEASE_LOCK_HELD=0
        return 1
    fi
    if ! rclone deletefile "$RELEASE_LOCK_OBJECT"; then
        echo "WARNING: could not release $RELEASE_LOCK_OBJECT; remove it after confirming no publisher is running" >&2
        return 1
    fi
    RELEASE_LOCK_HELD=0
    RELEASE_LOCK_OBJECT=""
    echo "Released the R2 release lock."
}

r2_access_preflight() {
    local local_probe="$WORK_DIR/r2-write-probe.txt"
    local downloaded_probe="$WORK_DIR/r2-write-probe-downloaded.txt"
    local status

    R2_PREFLIGHT_OBJECT="$R2_DEST/.release-preflight/$HEAD_COMMIT-$$.txt"
    printf 'Tomo release preflight\ncommit=%s\n' "$HEAD_COMMIT" > "$local_probe"
    echo "Checking R2 read/write/delete access with an inert probe..."
    rclone copyto --s3-no-check-bucket --immutable "$local_probe" "$R2_PREFLIGHT_OBJECT"
    set +e
    rclone copyto "$R2_PREFLIGHT_OBJECT" "$downloaded_probe"
    status=$?
    set -e
    if [[ "$status" -eq 0 ]]; then
        [[ "$(sha256 "$downloaded_probe")" == "$(sha256 "$local_probe")" ]] || status=1
    fi
    rclone deletefile "$R2_PREFLIGHT_OBJECT" >/dev/null 2>&1 || true
    R2_PREFLIGHT_OBJECT=""
    [[ "$status" -eq 0 ]] || fail "R2 inert-payload round-trip verification failed"
}

verify_r2_object() {
    local local_file="$1"
    local object
    local expected
    local actual

    object="$(remote_object "$(basename "$local_file")")"
    expected="$(md5_digest "$local_file")"
    actual="$(rclone hashsum MD5 "$object" | awk 'NR == 1 { print $1 }')"
    [[ "$actual" == "$expected" ]] || fail "R2 checksum mismatch for $(basename "$local_file")"
}

upload_r2_object_immutable() {
    local local_file="$1"
    local object
    local expected
    local existing

    object="$(remote_object "$(basename "$local_file")")"
    expected="$(md5_digest "$local_file")"
    existing="$(rclone hashsum MD5 "$object" 2>/dev/null | awk 'NR == 1 { print $1 }' || true)"
    if [[ -n "$existing" ]]; then
        [[ "$existing" == "$expected" ]] || \
            fail "refusing to replace non-identical R2 object: $(basename "$local_file")"
        echo "Reusing byte-identical R2 object $(basename "$local_file")."
        return
    fi
    rclone copyto --s3-no-check-bucket --immutable "$local_file" "$object"
    verify_r2_object "$local_file"
}

verify_public_object() {
    local local_file="$1"
    local verification_dir="$2"
    local name

    name="$(basename "$local_file")"
    verify_public_object_as "$local_file" "$name" "$verification_dir"
}

verify_public_object_as() {
    local local_file="$1"
    local name="$2"
    local verification_dir="$3"
    local downloaded

    downloaded="$verification_dir/$name"
    download_url "$PUBLIC_BASE_URL/$name?release-check=$BUILD_NUMBER-$$" "$downloaded"
    [[ "$(sha256 "$downloaded")" == "$(sha256 "$local_file")" ]] || \
        fail "public checksum mismatch for $name"
}

publish_latest_dmg_alias() {
    [[ "${RELEASE_CHANNEL:-stable}" == "stable" ]] || { echo "Skipping stable download alias for beta release."; return 0; }
    local expected
    local existing
    local verify_dir="$WORK_DIR/public-latest-dmg-check"

    expected="$(md5_digest "$DMG_PATH")"
    existing="$(r2_object_md5 "$LATEST_DMG_NAME" | tr '[:upper:]' '[:lower:]')"
    if [[ -n "$existing" && ! "$existing" =~ ^[0-9a-f]{32}$ ]]; then
        fail "could not verify the existing R2 object $LATEST_DMG_NAME"
    fi

    echo "Publishing stable download alias $LATEST_DMG_NAME..."
    if [[ -n "$existing" ]]; then
        conditional_r2_replace "$DMG_PATH" "$LATEST_DMG_NAME" "$existing" "no-cache" ||
            fail "conditional update of $LATEST_DMG_NAME was rejected or failed"
    else
        conditional_r2_create "$DMG_PATH" "$LATEST_DMG_NAME" "no-cache" ||
            fail "conditional creation of $LATEST_DMG_NAME was rejected or failed"
    fi

    [[ "$(r2_object_md5 "$LATEST_DMG_NAME")" == "$expected" ]] ||
        fail "R2 checksum mismatch for $LATEST_DMG_NAME"
    mkdir -p "$verify_dir"
    verify_public_object_as "$DMG_PATH" "$LATEST_DMG_NAME" "$verify_dir"
}

verify_latest_dmg_alias() {
    [[ "${RELEASE_CHANNEL:-stable}" == "stable" ]] || return 0
    local verify_dir="$WORK_DIR/public-latest-dmg-final-check"

    verify_r2_object_as "$DMG_PATH" "$LATEST_DMG_NAME" ||
        fail "R2 checksum mismatch for $LATEST_DMG_NAME after appcast publication"
    mkdir -p "$verify_dir"
    verify_public_object_as "$DMG_PATH" "$LATEST_DMG_NAME" "$verify_dir"
}

upload_r2_payloads() {
    local delta
    local verify_dir="$WORK_DIR/public-payload-check"

    mkdir -p "$verify_dir"
    echo "Uploading inert R2 payloads (appcast.xml remains unchanged)..."
    upload_r2_object_immutable "$DMG_PATH"
    upload_r2_object_immutable "$HTML_PATH"
    while IFS= read -r delta; do
        upload_r2_object_immutable "$delta"
    done < <(find "$OUT_DIR" -maxdepth 1 -type f -name "$PRODUCT_NAME$BUILD_NUMBER-*.delta" -print | LC_ALL=C sort)
    upload_r2_object_immutable "$APPCAST_OUTPUT"
    upload_r2_object_immutable "$CHECKSUM_PATH"
    upload_r2_object_immutable "$MANIFEST_PATH"

    verify_r2_object "$DMG_PATH"
    verify_r2_object "$HTML_PATH"
    while IFS= read -r delta; do
        verify_r2_object "$delta"
    done < <(find "$OUT_DIR" -maxdepth 1 -type f -name "$PRODUCT_NAME$BUILD_NUMBER-*.delta" -print | LC_ALL=C sort)
    verify_r2_object "$APPCAST_OUTPUT"
    verify_r2_object "$CHECKSUM_PATH"
    verify_r2_object "$MANIFEST_PATH"

    verify_public_object "$DMG_PATH" "$verify_dir"
    verify_public_object "$HTML_PATH" "$verify_dir"
    while IFS= read -r delta; do
        verify_public_object "$delta" "$verify_dir"
    done < <(find "$OUT_DIR" -maxdepth 1 -type f -name "$PRODUCT_NAME$BUILD_NUMBER-*.delta" -print | LC_ALL=C sort)
    verify_public_object "$APPCAST_OUTPUT" "$verify_dir"
    verify_public_object "$CHECKSUM_PATH" "$verify_dir"
    verify_public_object "$MANIFEST_PATH" "$verify_dir"
}

ensure_release_tag() {
    local local_tag
    local remote_tag

    local_tag="$(tag_commit "$TAG")"
    remote_tag="$(remote_tag_commit "$TAG")"
    if [[ -z "$local_tag" && -n "$remote_tag" ]]; then
        git -C "$REPO_ROOT" fetch "$RELEASE_GIT_REMOTE" "refs/tags/$TAG:refs/tags/$TAG"
        local_tag="$(tag_commit "$TAG")"
    elif [[ -z "$local_tag" ]]; then
        git -C "$REPO_ROOT" tag -a "$TAG" -m "$PRODUCT_NAME $VERSION" "$HEAD_COMMIT"
        local_tag="$HEAD_COMMIT"
    fi
    if [[ -z "$remote_tag" ]]; then
        git -C "$REPO_ROOT" push "$RELEASE_GIT_REMOTE" "refs/tags/$TAG"
    fi
    [[ "$(remote_tag_commit "$TAG")" == "$HEAD_COMMIT" ]] || fail "published tag $TAG does not resolve to HEAD"
}

verify_github_release_channel() {
    local expected=false actual
    [[ "${RELEASE_CHANNEL:-stable}" != "beta" ]] || expected=true
    actual="$(gh release view "$TAG" --repo "$GH_REPOSITORY" --json isPrerelease --jq .isPrerelease)"
    [[ "$actual" == "$expected" ]] || fail "GitHub Release prerelease status does not match channel ${RELEASE_CHANNEL:-stable}"
}

publish_github_release() {
    local verify_dir="$WORK_DIR/github-check"
    local release_json
    local existing_body
    local existing_title
    local asset
    local asset_name
    local asset_exists
    local remote_asset_name
    local expected
    local delta
    local assets
    local release_flags=(--latest)
    if [[ "${RELEASE_CHANNEL:-stable}" == "beta" ]]; then
        release_flags=(--prerelease --latest=false)
    fi

    assets=("$DMG_PATH" "$HTML_PATH")
    while IFS= read -r delta; do
        assets+=("$delta")
    done < <(find "$OUT_DIR" -maxdepth 1 -type f -name "$PRODUCT_NAME$BUILD_NUMBER-*.delta" -print | LC_ALL=C sort)
    assets+=("$APPCAST_OUTPUT" "$CHECKSUM_PATH" "$MANIFEST_PATH")

    if [[ "$GH_RELEASE_EXISTS" -eq 1 ]]; then
        verify_github_release_channel
        existing_title="$(gh release view "$TAG" --repo "$GH_REPOSITORY" --json name --jq .name)"
        existing_body="$(gh release view "$TAG" --repo "$GH_REPOSITORY" --json body --jq .body)"
        [[ "$existing_title" == "$PRODUCT_NAME $VERSION" ]] || \
            fail "existing GitHub Release title differs; refusing to edit it"
        [[ "$existing_body" == "$(cat "$NOTES_PATH")" ]] || \
            fail "existing GitHub Release notes differ; refusing to edit them"
    else
        gh release create "$TAG" \
            --repo "$GH_REPOSITORY" \
            --target "$HEAD_COMMIT" \
            --title "$PRODUCT_NAME $VERSION" \
            --notes-file "$NOTES_PATH" \
            "${release_flags[@]}" \
            "${assets[@]}"
    fi

    mkdir -p "$verify_dir"
    for asset in "${assets[@]}"; do
        asset_name="$(basename "$asset")"
        asset_exists="$(gh release view "$TAG" \
            --repo "$GH_REPOSITORY" \
            --json assets \
            --jq ".assets[] | select(.name == \"$asset_name\") | .name")"
        if [[ -z "$asset_exists" ]]; then
            gh release upload "$TAG" --repo "$GH_REPOSITORY" "$asset"
        fi
        rm -f "$verify_dir/$asset_name"
        gh release download "$TAG" \
            --repo "$GH_REPOSITORY" \
            --pattern "$asset_name" \
            --dir "$verify_dir"
        [[ "$(sha256 "$verify_dir/$asset_name")" == "$(sha256 "$asset")" ]] || \
            fail "GitHub asset differs from reviewed artifact: $asset_name"
    done

    while IFS= read -r remote_asset_name; do
        expected=0
        for asset in "${assets[@]}"; do
            [[ "$(basename "$asset")" == "$remote_asset_name" ]] && expected=1
        done
        [[ "$expected" -eq 1 ]] || \
            fail "GitHub Release contains unexpected, unverified asset: $remote_asset_name"
    done < <(gh release view "$TAG" --repo "$GH_REPOSITORY" --json assets --jq '.assets[].name')

    release_json="$(gh release view "$TAG" \
        --repo "$GH_REPOSITORY" \
        --json isDraft,isPrerelease,tagName,url)"
    [[ "$(printf '%s\n' "$release_json" | plutil -extract isDraft raw -o - -)" == "false" ]] || \
        fail "GitHub Release is still a draft"
    verify_github_release_channel
    [[ "$(printf '%s\n' "$release_json" | plutil -extract tagName raw -o - -)" == "$TAG" ]] || \
        fail "GitHub Release tag mismatch"

    RELEASE_URL="$(printf '%s\n' "$release_json" | plutil -extract url raw -o - -)"
}

live_appcast_matches() {
    local attempt=1
    local candidate="$WORK_DIR/live-appcast-after.xml"

    while [[ "$attempt" -le 10 ]]; do
        if download_url "$PUBLIC_BASE_URL/appcast.xml?release-check=$BUILD_NUMBER-$attempt" "$candidate" &&
            cmp -s "$candidate" "$APPCAST_OUTPUT"; then
            validate_appcast "$candidate" "$OUT_DIR"
            return 0
        fi
        attempt=$((attempt + 1))
        sleep 2
    done
    return 1
}

require_appcast_base_unchanged() {
    local phase="$1"
    local candidate="$WORK_DIR/live-appcast-$phase.xml"
    local current_sha
    local public_md5
    local durable_md5

    [[ "$APPCAST_BASE_SHA256" =~ ^[0-9a-f]{64}$ ]] || \
        fail "reviewed artifacts do not record a valid source appcast hash"
    download_url "$PUBLIC_BASE_URL/appcast.xml?release-gate=$BUILD_NUMBER-$phase-$$" "$candidate"
    xmllint --noout "$candidate"
    public_md5="$(md5_digest "$candidate")"
    durable_md5="$(r2_object_md5 appcast.xml)"
    [[ "$durable_md5" =~ ^[0-9a-f]{32}$ ]] || \
        fail "could not verify the durable R2 appcast during the $phase release gate"
    [[ "$durable_md5" == "$public_md5" ]] || \
        fail "public appcast and durable R2 appcast disagree during the $phase release gate; refusing to publish while cache and origin differ"
    if cmp -s "$candidate" "$APPCAST_OUTPUT"; then
        validate_appcast "$candidate" "$OUT_DIR"
        APPCAST_ALREADY_LIVE=1
        return
    fi

    current_sha="$(sha256 "$candidate")"
    [[ "$current_sha" == "$APPCAST_BASE_SHA256" ]] || \
        fail "production appcast changed after artifact review; increment version/build and prepare a new reviewed release (expected $APPCAST_BASE_SHA256, found $current_sha)"
    cp "$candidate" "$PREVIOUS_APPCAST"
    cp "$candidate" "$PREVIOUS_APPCAST_OUTPUT"
    APPCAST_ALREADY_LIVE=0
}

rollback_appcast() {
    local previous_md5
    local candidate_md5
    local current_md5

    previous_md5="$(md5_digest "$PREVIOUS_APPCAST")"
    candidate_md5="$(md5_digest "$APPCAST_OUTPUT")"
    current_md5="$(r2_object_md5 appcast.xml)"
    if [[ "$current_md5" == "$previous_md5" ]]; then
        echo "Production appcast already has the previous bytes; no rollback needed." >&2
        return
    fi
    if [[ "$current_md5" != "$candidate_md5" ]]; then
        echo "CRITICAL: production appcast no longer matches this release; refusing to clobber it during rollback." >&2
        return 1
    fi

    echo "Conditionally restoring the previous production appcast..." >&2
    if conditional_r2_replace "$PREVIOUS_APPCAST" appcast.xml "$candidate_md5" &&
        verify_r2_object_as "$PREVIOUS_APPCAST" appcast.xml; then
        echo "Previous appcast restored." >&2
    else
        echo "CRITICAL: conditional appcast rollback failed; inspect production before restoring $PREVIOUS_APPCAST_OUTPUT manually." >&2
        return 1
    fi
}

verify_r2_object_as() {
    local local_file="$1"
    local remote_name="$2"
    local expected
    local actual

    expected="$(md5_digest "$local_file")"
    actual="$(rclone hashsum MD5 "$(remote_object "$remote_name")" | awk 'NR == 1 { print $1 }')"
    [[ "$actual" == "$expected" ]]
}

publish_appcast_last() {
    local expected_base_etag

    require_appcast_base_unchanged final
    if [[ "$APPCAST_ALREADY_LIVE" -eq 1 ]]; then
        echo "Production appcast is already byte-identical; reusing it."
        return
    fi
    expected_base_etag="$(md5_digest "$PREVIOUS_APPCAST")"
    [[ "$(r2_object_md5 appcast.xml)" == "$expected_base_etag" ]] ||
        fail "R2 appcast changed after the final public-feed gate"

    echo "Publishing appcast.xml with an If-Match compare-and-swap..."
    if ! conditional_r2_replace "$APPCAST_OUTPUT" appcast.xml "$expected_base_etag"; then
        rollback_appcast || true
        fail "conditional appcast upload was rejected or failed; safe rollback was attempted"
    fi
    if ! verify_r2_object_as "$APPCAST_OUTPUT" appcast.xml; then
        rollback_appcast || true
        fail "R2 appcast checksum verification failed; rollback attempted"
    fi
    if ! live_appcast_matches; then
        rollback_appcast || true
        fail "public appcast verification failed; rollback attempted"
    fi
}

cleanup() {
    set +e
    release_publish_lock || true
    if [[ -n "${R2_PREFLIGHT_OBJECT:-}" ]]; then
        rclone deletefile "$R2_PREFLIGHT_OBJECT" >/dev/null 2>&1
    fi
    if [[ -n "${MOUNT_POINT:-}" && -d "$MOUNT_POINT" ]]; then
        hdiutil detach "$MOUNT_POINT" >/dev/null 2>&1
    fi
    if [[ -n "${WORK_DIR:-}" && -d "$WORK_DIR" ]]; then
        if [[ "$KEEP_WORK_DIR" -eq 1 ]]; then
            echo "Preserved release work directory: $WORK_DIR"
        else
            rm -rf "$WORK_DIR"
        fi
    fi
}

# The focused shell safety tests source these functions with all release side
# effects disabled. Normal invocations never set this variable.
if [[ "${TOMO_PUBLISH_RELEASE_FUNCTIONS_ONLY:-0}" -eq 1 ]]; then
    return 0 2>/dev/null || exit 0
fi

CALLER_PWD="$PWD"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd -P)"

# mise loads .env into interactive shells; load it here too so non-interactive
# runs (agents, CI, cron) resolve the same credentials deterministically.
# Values already present in the environment win.
if [[ -f "$REPO_ROOT/.env" ]]; then
    while IFS='=' read -r env_key env_value; do
        [[ "$env_key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
        env_value="${env_value%$'\r'}"
        # Strip surrounding quotes the way dotenv loaders like mise do
        if [[ "$env_value" =~ ^\"(.*)\"$ || "$env_value" =~ ^\'(.*)\'$ ]]; then
            env_value="${BASH_REMATCH[1]}"
        fi
        [[ -n "${!env_key:-}" ]] || export "$env_key=$env_value"
    done < "$REPO_ROOT/.env"
fi
PLIST_BUDDY=/usr/libexec/PlistBuddy
CREATE_DMG_SCRIPT="$SCRIPT_DIR/create-dmg.sh"
RENDER_NOTES_SCRIPT="$SCRIPT_DIR/render-release-notes.sh"
UPDATE_APPCAST_SCRIPT="$SCRIPT_DIR/update-appcast.sh"
PACKAGE_RESOLVED="$REPO_ROOT/Tomo.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"

PROJECT="Tomo.xcodeproj"
SCHEME="Tomo"
TEST_SCHEME="TomoTests"
TARGET="Tomo"
EXPECTED_VERSION=""
EXPECTED_BUILD=""
EXPECTED_CHANNEL=""
RELEASE_CHANNEL=""
NOTES_INPUT=""
TEAM_ID="${TEAM_ID:-}"
IDENTITY="${DEVELOPER_ID_APPLICATION:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-MacAppsNotary}"
NOTARY_TIMEOUT_SECONDS="${NOTARY_TIMEOUT:-1800}"
APPLE_ID="${APPLE_ID:-}"
APPLE_ID_PASSWORD="${APPLE_ID_PASSWORD:-}"
export -n APPLE_ID_PASSWORD
OUT_DIR="${RELEASE_OUTPUT_DIR:-releases}"
GH_REPOSITORY="${GH_REPO:-danielcorin/Tomo}"
R2_DEST="${R2_DEST:-tomo-r2:tomo}"
PUBLIC_BASE_URL="${PUBLIC_BASE_URL:-https://tomo.wvlen.com}"
# Releases before the move to wvlen.com list enclosures on the old host, which
# still serves the same bucket.
LEGACY_PUBLIC_BASE_URL="${LEGACY_PUBLIC_BASE_URL-https://tomo.wvlen.llc}"
SPARKLE_ACCOUNT="${SPARKLE_ACCOUNT:-ed25519}"
SPARKLE_MAX_VERSIONS="${SPARKLE_MAX_VERSIONS:-10}"
SPARKLE_MAX_DELTAS="${SPARKLE_MAX_DELTAS:-5}"
SPARKLE_DELTA_COMPRESSION="${SPARKLE_DELTA_COMPRESSION:-lzma}"
PUBLISH=0
DRY_RUN=0
KEEP_WORK_DIR=0
ALLOW_DIRTY=0
SETUP_NOTARY_PROFILE=0
DEBUG_BUILD_SETTINGS=""
RELEASE_BUILD_SETTINGS=""
VERSION=""
BUILD_NUMBER=""
BUNDLE_ID=""
PRODUCT_NAME=""
SOURCE_INFO_PLIST=""
INFO_PLIST_SETTING=""
SPARKLE_PIN=""
SPARKLE_PUBLIC_KEY=""
SPARKLE_GENERATE_APPCAST=""
SPARKLE_GENERATE_KEYS=""
SPARKLE_SIGN_UPDATE=""
LATEST_DMG_NAME=""
WORK_DIR=""
MOUNT_POINT=""
APP_PATH=""
APP_INPUT=""
HEAD_COMMIT=""
GH_RELEASE_EXISTS=0
RELEASE_URL=""
SOURCE_DIRTY=0
APPCAST_ALREADY_LIVE=0
R2_PREFLIGHT_OBJECT=""
RELEASE_GIT_REMOTE=""
APPCAST_BASE_SHA256=""
RELEASE_LOCK_HELD=0
RELEASE_LOCK_OBJECT=""
RELEASE_LOCK_FILE=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --version)
            require_value "$@"
            EXPECTED_VERSION="$2"
            shift 2
            ;;
        --build)
            require_value "$@"
            EXPECTED_BUILD="$2"
            shift 2
            ;;
        --channel)
            require_value "$@"
            EXPECTED_CHANNEL="$2"
            shift 2
            ;;
        --notes)
            require_value "$@"
            NOTES_INPUT="$2"
            shift 2
            ;;
        --publish)
            PUBLISH=1
            shift
            ;;
        --dry-run)
            DRY_RUN=1
            shift
            ;;
        --keep-work-dir)
            KEEP_WORK_DIR=1
            shift
            ;;
        --allow-dirty)
            ALLOW_DIRTY=1
            shift
            ;;
        --output-dir)
            require_value "$@"
            OUT_DIR="$2"
            shift 2
            ;;
        --app)
            require_value "$@"
            APP_INPUT="$2"
            shift 2
            ;;
        --project)
            require_value "$@"
            PROJECT="$2"
            shift 2
            ;;
        --scheme)
            require_value "$@"
            SCHEME="$2"
            shift 2
            ;;
        --test-scheme)
            require_value "$@"
            TEST_SCHEME="$2"
            shift 2
            ;;
        --target)
            require_value "$@"
            TARGET="$2"
            shift 2
            ;;
        --team-id)
            require_value "$@"
            TEAM_ID="$2"
            shift 2
            ;;
        --identity)
            require_value "$@"
            IDENTITY="$2"
            shift 2
            ;;
        --notary-profile)
            require_value "$@"
            NOTARY_PROFILE="$2"
            shift 2
            ;;
        --notary-timeout)
            require_value "$@"
            NOTARY_TIMEOUT_SECONDS="$2"
            shift 2
            ;;
        --repo)
            require_value "$@"
            GH_REPOSITORY="$2"
            shift 2
            ;;
        --setup-notary-profile)
            SETUP_NOTARY_PROFILE=1
            shift
            ;;
        --apple-id)
            require_value "$@"
            APPLE_ID="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            fail "unknown option: $1"
            ;;
    esac
done

R2_DEST="${R2_DEST%/}"
PUBLIC_BASE_URL="${PUBLIC_BASE_URL%/}"
LEGACY_PUBLIC_BASE_URL="${LEGACY_PUBLIC_BASE_URL%/}"

[[ "$R2_DEST" =~ ^[A-Za-z0-9._-]+:[A-Za-z0-9._/-]+$ ]] || fail "invalid R2_DEST: $R2_DEST"
[[ "$GH_REPOSITORY" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || fail "invalid GH_REPO: $GH_REPOSITORY"
[[ "$PUBLIC_BASE_URL" =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._~-]+)*$ ]] || \
    fail "PUBLIC_BASE_URL must be an HTTPS origin/path without query or fragment: $PUBLIC_BASE_URL"
[[ -z "$LEGACY_PUBLIC_BASE_URL" || "$LEGACY_PUBLIC_BASE_URL" =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._~-]+)*$ ]] || \
    fail "LEGACY_PUBLIC_BASE_URL must be an HTTPS origin/path without query or fragment: $LEGACY_PUBLIC_BASE_URL"
[[ "$SPARKLE_ACCOUNT" =~ ^[A-Za-z0-9._-]+$ ]] || fail "invalid SPARKLE_ACCOUNT: $SPARKLE_ACCOUNT"
[[ "$NOTARY_TIMEOUT_SECONDS" =~ ^[1-9][0-9]*$ ]] || fail "invalid --notary-timeout: $NOTARY_TIMEOUT_SECONDS"
[[ "$SPARKLE_MAX_VERSIONS" =~ ^[1-9][0-9]*$ ]] || fail "invalid SPARKLE_MAX_VERSIONS"
[[ "$SPARKLE_MAX_DELTAS" =~ ^[1-9][0-9]*$ ]] || fail "invalid SPARKLE_MAX_DELTAS"
case "$SPARKLE_DELTA_COMPRESSION" in
    default|lzma|lzfse|lz4) ;;
    *) fail "invalid SPARKLE_DELTA_COMPRESSION: $SPARKLE_DELTA_COMPRESSION" ;;
esac
[[ "$PUBLISH" -eq 0 || "$ALLOW_DIRTY" -eq 0 ]] || fail "--allow-dirty cannot be combined with --publish"

for required_command in awk codesign curl find git lipo md5 plutil security shasum spctl syspolicy_check xcodebuild xcrun xmllint; do
    command_exists "$required_command"
done
[[ -x "$PLIST_BUDDY" ]] || fail "PlistBuddy not found"
[[ -x /usr/bin/stat ]] || fail "macOS stat not found at /usr/bin/stat"
[[ -x "$CREATE_DMG_SCRIPT" ]] || fail "DMG helper is not executable: $CREATE_DMG_SCRIPT"
[[ -x "$UPDATE_APPCAST_SCRIPT" ]] || fail "appcast helper is not executable: $UPDATE_APPCAST_SCRIPT"
[[ -f "$PACKAGE_RESOLVED" ]] || fail "Package.resolved not found: $PACKAGE_RESOLVED"
git -C "$REPO_ROOT" ls-files --error-unmatch \
    "${PACKAGE_RESOLVED#"$REPO_ROOT/"}" >/dev/null 2>&1 || fail "Package.resolved must be tracked"

case "$PROJECT" in
    /*) PROJECT_PATH="$PROJECT" ;;
    *) PROJECT_PATH="$REPO_ROOT/$PROJECT" ;;
esac
[[ -d "$PROJECT_PATH" ]] || fail "Xcode project not found: $PROJECT_PATH"

TMP_BASE="${TMPDIR:-/tmp}"
TMP_BASE="${TMP_BASE%/}"
WORK_DIR="$(mktemp -d "$TMP_BASE/tomo-release-preflight.XXXXXX")"
trap cleanup EXIT
SOURCE_PACKAGES_DIR="$WORK_DIR/SourcePackages"
METADATA_DERIVED_DATA_PATH="$WORK_DIR/MetadataDerivedData"

resolve_source_metadata
[[ "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]] || fail "invalid Developer Team ID: $TEAM_ID"

if [[ "$SETUP_NOTARY_PROFILE" -eq 1 ]]; then
    [[ "$PUBLISH" -eq 0 ]] || fail "--setup-notary-profile cannot be combined with --publish"
    echo "Storing notary profile '$NOTARY_PROFILE' for Team $TEAM_ID..."
    if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "Dry run complete; no credential was stored."
        exit 0
    fi
    store_notary_profile
    echo "Stored and validated notary profile '$NOTARY_PROFILE'."
    exit 0
fi

[[ -n "$EXPECTED_VERSION" ]] || fail "--version is required"
[[ -n "$EXPECTED_BUILD" ]] || fail "--build is required"
[[ -n "$NOTES_INPUT" ]] || fail "--notes is required"
tomo_validate_release_channel "$EXPECTED_VERSION" "$RELEASE_CHANNEL" || exit 1
[[ -z "$EXPECTED_CHANNEL" || "$EXPECTED_CHANNEL" == "$RELEASE_CHANNEL" ]] || fail "configured channel is $RELEASE_CHANNEL, expected $EXPECTED_CHANNEL"
[[ "$EXPECTED_BUILD" =~ ^[1-9][0-9]*$ ]] || fail "invalid build: $EXPECTED_BUILD"
[[ "$VERSION" == "$EXPECTED_VERSION" ]] || \
    fail "configured version is $VERSION, expected $EXPECTED_VERSION; update and commit source first"
[[ "$BUILD_NUMBER" == "$EXPECTED_BUILD" ]] || \
    fail "configured build is $BUILD_NUMBER, expected $EXPECTED_BUILD; update and commit source first"
[[ "$PRODUCT_NAME" =~ ^[A-Za-z0-9._-]+$ ]] || fail "unsafe PRODUCT_NAME: $PRODUCT_NAME"

NOTES_PATH="$(canonical_path "$NOTES_INPUT")" || fail "release notes parent directory not found"
[[ -f "$NOTES_PATH" ]] || fail "release notes not found: $NOTES_PATH"
[[ -s "$NOTES_PATH" ]] || fail "release notes are empty: $NOTES_PATH"
case "$NOTES_PATH" in
    "$REPO_ROOT"/*) NOTES_REPO_PATH="${NOTES_PATH#"$REPO_ROOT/"}" ;;
    *) fail "release notes must be inside the repository" ;;
esac
[[ "$NOTES_REPO_PATH" == "release-notes/$VERSION.md" ]] || \
    fail "canonical release notes must be release-notes/$VERSION.md"
FIRST_NOTES_HEADING="$(awk '
    /^#{1,6}[[:space:]]+/ {
        line = $0
        sub(/^#{1,6}[[:space:]]+/, "", line)
        sub(/[[:space:]]+$/, "", line)
        print line
        exit
    }
' "$NOTES_PATH")"
[[ "$FIRST_NOTES_HEADING" == "Tomo $VERSION" ]] || \
    fail "the first release-notes heading must be 'Tomo $VERSION'"

case "$OUT_DIR" in
    /*) ;;
    *) OUT_DIR="$REPO_ROOT/$OUT_DIR" ;;
esac
if [[ -n "$APP_INPUT" ]]; then
    APP_PATH="$(canonical_path "$APP_INPUT")" || fail "app parent directory not found"
    [[ -d "$APP_PATH" ]] || fail "app not found: $APP_PATH"
fi

SPARKLE_PIN="$(sparkle_pin_version)"
[[ -n "$SPARKLE_PIN" ]] || fail "Sparkle is not pinned in Package.resolved"
PACKAGE_RESOLVED_SHA="$(sha256 "$PACKAGE_RESOLVED")"
HEAD_COMMIT="$(git -C "$REPO_ROOT" rev-parse HEAD)"
TAG="$VERSION"
DMG_NAME="$PRODUCT_NAME-$VERSION.dmg"
LATEST_DMG_NAME="$PRODUCT_NAME.dmg"
HTML_NAME="$PRODUCT_NAME-$VERSION.html"
CHECKSUM_NAME="$PRODUCT_NAME-$VERSION-SHA256SUMS.txt"
MANIFEST_NAME="$PRODUCT_NAME-$VERSION-release-manifest.txt"
REVIEWED_APPCAST_NAME="$PRODUCT_NAME-$VERSION-appcast.xml"
DMG_PATH="$OUT_DIR/$DMG_NAME"
HTML_PATH="$OUT_DIR/$HTML_NAME"
CHECKSUM_PATH="$OUT_DIR/$CHECKSUM_NAME"
MANIFEST_PATH="$OUT_DIR/$MANIFEST_NAME"
APPCAST_OUTPUT="$OUT_DIR/$REVIEWED_APPCAST_NAME"
PREVIOUS_APPCAST_OUTPUT="$OUT_DIR/appcast-before-$VERSION.xml"

ensure_release_tree
if [[ "$PUBLISH" -eq 1 ]]; then
    git -C "$REPO_ROOT" ls-files --error-unmatch "$NOTES_REPO_PATH" >/dev/null 2>&1 || \
        fail "publishing requires tracked release notes: $NOTES_REPO_PATH"
    prepare_publish_preflight
fi

if [[ -z "$IDENTITY" ]]; then
    IDENTITY="$(find_developer_id_identity)"
fi
[[ -n "$IDENTITY" ]] || fail "no Developer ID Application identity found for Team $TEAM_ID"
[[ "$IDENTITY" == *"Developer ID Application:"*"($TEAM_ID)"* ]] || \
    fail "Developer ID identity does not belong to Team $TEAM_ID: $IDENTITY"

echo "Release plan"
echo "  Source:       $PROJECT_PATH ($SCHEME/$TARGET)"
if [[ -n "$APP_PATH" ]]; then
    echo "  App:          $APP_PATH (archive/upload/export reuse mode)"
fi
echo "  Tests:        $TEST_SCHEME (Debug)"
echo "  Product:      $PRODUCT_NAME $VERSION ($BUILD_NUMBER)"
echo "  Channel:      $RELEASE_CHANNEL"
echo "  Bundle ID:    $BUNDLE_ID"
echo "  Team ID:      $TEAM_ID"
echo "  Identity:     $IDENTITY"
echo "  Notes:        $NOTES_PATH"
echo "  Packages:     tracked Package.resolved (Sparkle $SPARKLE_PIN)"
echo "  Architectures: arm64 + x86_64 required"
echo "  Notary:       $NOTARY_PROFILE"
echo "  Output:       $OUT_DIR"
if [[ "$PUBLISH" -eq 1 ]]; then
    echo "  GitHub:       $GH_REPOSITORY release/tag $TAG"
    echo "  Sparkle:      $PUBLIC_BASE_URL/appcast.xml"
    if [[ "$RELEASE_CHANNEL" == "stable" ]]; then
        echo "  Latest DMG:   $PUBLIC_BASE_URL/$LATEST_DMG_NAME"
    else
        echo "  GitHub type:  prerelease (stable download alias is preserved)"
    fi
    echo "  R2:           $R2_DEST (appcast uploaded last)"
else
    echo "  Publish:      disabled"
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "Dry run complete; no tests, archive, artifacts, tags, or uploads were created."
    exit 0
fi

for required_command in cmp hdiutil mktemp readlink; do
    command_exists "$required_command"
done

DERIVED_DATA_PATH="$WORK_DIR/DerivedData"
ARCHIVE_PATH="$WORK_DIR/$PRODUCT_NAME-$VERSION.xcarchive"
EXPORT_PATH="$WORK_DIR/notarized"
EXPORT_OPTIONS="$WORK_DIR/ExportOptions.plist"
APPCAST_DIR="$WORK_DIR/appcast"
PREVIOUS_APPCAST="$WORK_DIR/appcast-before.xml"

mkdir -p "$OUT_DIR"
if [[ "$PUBLISH" -eq 1 ]]; then
    r2_access_preflight
fi

# Validate notary credentials before the expensive test and build phases so
# a missing profile fails in seconds rather than minutes.
ensure_notary_profile

resolve_pinned_packages
run_unit_tests

SPARKLE_GENERATE_APPCAST="$SOURCE_PACKAGES_DIR/artifacts/sparkle/Sparkle/bin/generate_appcast"
SPARKLE_GENERATE_KEYS="$SOURCE_PACKAGES_DIR/artifacts/sparkle/Sparkle/bin/generate_keys"
SPARKLE_SIGN_UPDATE="$SOURCE_PACKAGES_DIR/artifacts/sparkle/Sparkle/bin/sign_update"
[[ -x "$SPARKLE_GENERATE_APPCAST" ]] || fail "pinned Sparkle generator not found: $SPARKLE_GENERATE_APPCAST"
[[ -x "$SPARKLE_GENERATE_KEYS" ]] || fail "pinned Sparkle key tool not found: $SPARKLE_GENERATE_KEYS"
[[ -x "$SPARKLE_SIGN_UPDATE" ]] || fail "pinned Sparkle signing tool not found: $SPARKLE_SIGN_UPDATE"
SPARKLE_PUBLIC_KEY="$("$SPARKLE_GENERATE_KEYS" --account "$SPARKLE_ACCOUNT" -p)"
[[ -n "$SPARKLE_PUBLIC_KEY" ]] || fail "Sparkle account '$SPARKLE_ACCOUNT' has no public key"

if ! artifact_manifest_matches && [[ "$PUBLISH" -eq 1 ]]; then
    echo "Local reviewed artifacts are absent or invalid; attempting remote recovery."
    if ! recover_reviewed_artifacts; then
        echo "No remotely recoverable reviewed artifact set found; a fresh build is required."
    fi
fi

REUSE_ARTIFACTS=0
if artifact_manifest_matches; then
    echo "Reusing reviewed artifacts described by $MANIFEST_PATH..."
    validate_appcast "$APPCAST_OUTPUT" "$OUT_DIR"
    (
        cd "$OUT_DIR"
        shasum -a 256 -c "$CHECKSUM_NAME"
    )
    verify_dmg
    REUSE_ARTIFACTS=1
fi

if [[ "$REUSE_ARTIFACTS" -eq 0 ]]; then
    echo "No matching reviewed artifact set found; building a fresh one."
    ensure_notary_profile
    rm -f \
        "$DMG_PATH" "$HTML_PATH" "$CHECKSUM_PATH" "$MANIFEST_PATH" \
        "$APPCAST_OUTPUT" "$PREVIOUS_APPCAST_OUTPUT"
    find "$OUT_DIR" -maxdepth 1 -type f -name "$PRODUCT_NAME$BUILD_NUMBER-*.delta" -delete

    if [[ -z "$APP_PATH" ]]; then
        archive_and_export_app
    fi
    verify_app "$APP_PATH"
    render_notes_html "$NOTES_PATH" "$HTML_PATH"
    build_and_verify_dmg
    generate_appcast
    write_checksums
    write_release_manifest
fi

echo "Verified release artifacts:"
echo "  $DMG_PATH"
echo "  $HTML_PATH"
echo "  $APPCAST_OUTPUT"
echo "  $CHECKSUM_PATH"
echo "  $MANIFEST_PATH"

if [[ "$PUBLISH" -eq 1 ]]; then
    acquire_release_lock
    require_appcast_base_unchanged prepublish
    upload_r2_payloads
    ensure_release_tag
    publish_github_release
    publish_latest_dmg_alias
    publish_appcast_last
    verify_latest_dmg_alias
    echo "Published:"
    echo "  $RELEASE_URL"
    echo "  $PUBLIC_BASE_URL/$DMG_NAME"
    if [[ "$RELEASE_CHANNEL" == "stable" ]]; then
        echo "  $PUBLIC_BASE_URL/$LATEST_DMG_NAME"
    fi
    echo "  $PUBLIC_BASE_URL/appcast.xml"
else
    echo "Package-only release complete. Re-run from a clean, pushed commit with --publish to distribute it."
fi
