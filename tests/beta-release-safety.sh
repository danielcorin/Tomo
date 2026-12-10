#!/bin/bash
set -euo pipefail
TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
export TOMO_PUBLISH_RELEASE_FUNCTIONS_ONLY=1
source "$TEST_DIR/../scripts/publish-release.sh"
unset TOMO_PUBLISH_RELEASE_FUNCTIONS_ONLY

die() { echo "FAIL: $*" >&2; exit 1; }
expect_failure() { if ( "$@" ) >/dev/null 2>&1; then die "unexpected success: $*"; fi; }

test_version_channels() (
    [[ "$(tomo_release_channel_for_version 0.3.0-beta.1)" == beta ]] || die "beta version"
    [[ "$(tomo_release_channel_for_version 0.3.0)" == stable ]] || die "stable version"
    tomo_validate_release_channel 0.3.0-beta.2 beta
    expect_failure tomo_validate_release_channel 0.3.0-beta.1 stable
    expect_failure tomo_validate_release_channel 0.3.0 beta
    for version in '0.3' '0.3.0-beta.0' '0.3.0-beta.x' '0.3.0-rc.1' '../0.3.0'; do
        expect_failure tomo_release_channel_for_version "$version"
    done
    expect_failure bash "$TEST_DIR/../scripts/update-appcast.sh" --build 15 --version 0.3.0-beta.1 --channel stable
    expect_failure bash "$TEST_DIR/../scripts/update-appcast.sh" --build 15 --version 0.3.0 --channel beta
)

test_feed_channels() (
    local tmp
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    cat > "$tmp/feed.xml" <<'XML'
<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel>
<item><sparkle:version>15</sparkle:version><sparkle:shortVersionString>0.3.0-beta.1</sparkle:shortVersionString><sparkle:channel>beta</sparkle:channel></item>
<item><sparkle:version>14</sparkle:version><sparkle:shortVersionString>0.2.12</sparkle:shortVersionString></item>
</channel></rss>
XML
    tomo_validate_appcast_channel "$tmp/feed.xml" 15 beta
    tomo_validate_appcast_channel "$tmp/feed.xml" 14 stable
    tomo_validate_stable_update_preserved "$tmp/feed.xml" "$tmp/feed.xml"
    expect_failure tomo_validate_appcast_channel "$tmp/feed.xml" 15 stable
    expect_failure tomo_validate_appcast_channel "$tmp/feed.xml" 14 beta
    expect_failure tomo_validate_appcast_channel "$tmp/feed.xml" 99 beta
    sed 's/<sparkle:channel>beta<\/sparkle:channel>/<channel>beta<\/channel>/' "$tmp/feed.xml" > "$tmp/invalid.xml"
    expect_failure tomo_validate_appcast_channel "$tmp/invalid.xml" 15 beta
    sed 's/<sparkle:version>14/<sparkle:version>15/' "$tmp/feed.xml" > "$tmp/duplicate.xml"
    expect_failure tomo_validate_appcast_channel "$tmp/duplicate.xml" 15 beta
    expect_failure tomo_validate_stable_update_preserved "$tmp/feed.xml" "$tmp/duplicate.xml"
    sed 's/0.2.12/0.3.0-beta.1/' "$tmp/feed.xml" > "$tmp/changed-stable.xml"
    expect_failure tomo_validate_stable_update_preserved "$tmp/feed.xml" "$tmp/changed-stable.xml"

    # Sparkle moves existing items onto the current download prefix; only that move is allowed.
    sed 's|0.2.12</sparkle:shortVersionString>|&<enclosure url="https://old.example/Tomo-0.2.12.dmg" sparkle:edSignature="sig"/>|' \
        "$tmp/feed.xml" > "$tmp/old-host.xml"
    sed 's|https://old.example/|https://new.example/|' "$tmp/old-host.xml" > "$tmp/new-host.xml"
    tomo_validate_stable_update_preserved "$tmp/old-host.xml" "$tmp/new-host.xml" "https://new.example/"
    expect_failure tomo_validate_stable_update_preserved "$tmp/old-host.xml" "$tmp/new-host.xml"
    expect_failure tomo_validate_stable_update_preserved "$tmp/old-host.xml" "$tmp/new-host.xml" "https://other.example/"
    sed 's|Tomo-0.2.12.dmg|Tomo-0.3.0.dmg|' "$tmp/new-host.xml" > "$tmp/new-file.xml"
    expect_failure tomo_validate_stable_update_preserved "$tmp/old-host.xml" "$tmp/new-file.xml" "https://new.example/"
    sed 's|edSignature="sig"|edSignature="other"|' "$tmp/new-host.xml" > "$tmp/new-signature.xml"
    expect_failure tomo_validate_stable_update_preserved "$tmp/old-host.xml" "$tmp/new-signature.xml" "https://new.example/"
)

test_beta_never_writes_stable_alias() (
    RELEASE_CHANNEL=beta
    r2_object_md5() { die "beta touched the stable alias"; }
    verify_r2_object_as() { die "beta checked itself against the stable alias"; }
    publish_latest_dmg_alias
    verify_latest_dmg_alias
)

test_manifest_channel_mismatch() (
    local tmp
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    MANIFEST_PATH="$tmp/manifest"
    VERSION=0.3.0-beta.1
    RELEASE_CHANNEL=beta
    printf 'FORMAT\t3\nVERSION\t%s\nCHANNEL\tstable\n' "$VERSION" > "$MANIFEST_PATH"
    expect_failure artifact_manifest_matches
)

test_github_publication() (
    local tmp channel="$1"
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    WORK_DIR="$tmp/work" OUT_DIR="$tmp/out"
    mkdir -p "$WORK_DIR" "$OUT_DIR"
    RELEASE_CHANNEL="$channel" PRODUCT_NAME=Tomo BUILD_NUMBER=15
    VERSION=0.3.0 TAG=0.3.0
    if [[ "$channel" == beta ]]; then VERSION=0.3.0-beta.1; TAG="$VERSION"; fi
    GH_RELEASE_EXISTS=0 GH_REPOSITORY=fixture/repo HEAD_COMMIT=fixture
    NOTES_PATH="$tmp/notes.md"
    printf 'Notes\n' > "$NOTES_PATH"
    DMG_PATH="$OUT_DIR/Tomo.dmg" HTML_PATH="$OUT_DIR/notes.html"
    APPCAST_OUTPUT="$OUT_DIR/feed.xml" CHECKSUM_PATH="$OUT_DIR/checksums.txt" MANIFEST_PATH="$OUT_DIR/manifest.txt"
    for file in "$DMG_PATH" "$HTML_PATH" "$APPCAST_OUTPUT" "$CHECKSUM_PATH" "$MANIFEST_PATH"; do
        printf 'fixture\n' > "$file"
    done
    gh() {
        case "$1 $2" in
            'release create') printf '%s\n' "$@" > "$tmp/create-args" ;;
            'release view')
                case "$*" in
                    *'--json isPrerelease'*) [[ "$RELEASE_CHANNEL" == beta ]] && echo true || echo false ;;
                    *'--json isDraft,isPrerelease,tagName,url'*)
                        printf '{"isDraft":false,"tagName":"%s","url":"https://example.invalid/release"}\n' "$TAG" ;;
                    *'--jq .assets[].name') printf '%s\n' Tomo.dmg notes.html feed.xml checksums.txt manifest.txt ;;
                    *'--json assets'*) echo exists ;;
                    *) die "unexpected gh view: $*" ;;
                esac
                ;;
            'release download')
                local pattern='' directory=''
                while [[ $# -gt 0 ]]; do
                    case "$1" in
                        --pattern) pattern="$2"; shift ;;
                        --dir) directory="$2"; shift ;;
                    esac
                    shift
                done
                cp "$OUT_DIR/$pattern" "$directory/$pattern"
                ;;
            *) die "unexpected gh command: $*" ;;
        esac
    }
    publish_github_release
    if [[ "$channel" == beta ]]; then
        grep -qx -- '--prerelease' "$tmp/create-args" || die "beta missing prerelease flag"
        grep -qx -- '--latest=false' "$tmp/create-args" || die "beta could become latest stable"
    else
        grep -qx -- '--latest' "$tmp/create-args" || die "stable missing latest flag"
        if grep -qx -- '--prerelease' "$tmp/create-args"; then die "stable marked prerelease"; fi
    fi
    gh() { echo wrong; }
    expect_failure verify_github_release_channel
)

test_version_channels
test_feed_channels
test_beta_never_writes_stable_alias
test_manifest_channel_mismatch
test_github_publication beta
test_github_publication stable
echo "beta release safety tests passed"
