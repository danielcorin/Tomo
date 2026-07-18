#!/bin/bash

set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "$TEST_DIR/.." && pwd -P)"
export TOMO_PUBLISH_RELEASE_FUNCTIONS_ONLY=1
# shellcheck source=../scripts/publish-release.sh
source "$REPO_ROOT/scripts/publish-release.sh"
unset TOMO_PUBLISH_RELEASE_FUNCTIONS_ONLY

die() {
    echo "FAIL: $*" >&2
    exit 1
}

test_public_candidate_r2_base_disagreement() (
    local tmp
    local status
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    WORK_DIR="$tmp/work"
    OUT_DIR="$tmp/out"
    mkdir -p "$WORK_DIR" "$OUT_DIR"
    APPCAST_OUTPUT="$OUT_DIR/candidate.xml"
    local base="$tmp/base.xml"
    printf '<appcast>candidate</appcast>\n' > "$APPCAST_OUTPUT"
    printf '<appcast>base</appcast>\n' > "$base"
    APPCAST_BASE_SHA256="$(sha256 "$base")"
    PUBLIC_BASE_URL="https://test.invalid"
    BUILD_NUMBER=99
    APPCAST_ALREADY_LIVE=0

    download_url() {
        cp "$APPCAST_OUTPUT" "$2"
    }
    xmllint() {
        return 0
    }
    validate_appcast() {
        return 0
    }
    r2_object_md5() {
        md5_digest "$base"
    }

    set +e
    ( require_appcast_base_unchanged test ) >"$tmp/output" 2>&1
    status=$?
    set -e
    [[ "$status" -ne 0 ]] || die "public candidate with durable base was accepted"
    grep -q 'public appcast and durable R2 appcast disagree' "$tmp/output" ||
        die "public/R2 disagreement did not produce the fail-closed diagnostic"
)

test_transient_lock_readback_retries() (
    local tmp
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    WORK_DIR="$tmp/work"
    mkdir -p "$WORK_DIR"
    PRODUCT_NAME=Tomo
    VERSION=1.2.3
    BUILD_NUMBER=99
    HEAD_COMMIT=0123456789abcdef
    R2_DEST=test-r2:tomo
    RELEASE_LOCK_HELD=0
    local read_count="$tmp/read-count"
    local deleted="$tmp/deleted"
    printf '0\n' > "$read_count"

    rclone() {
        case "$1" in
            copyto)
                return 0
                ;;
            deletefile)
                : > "$deleted"
                return 0
                ;;
            *)
                die "unexpected rclone command in lock test: $1"
                ;;
        esac
    }
    r2_path_md5() {
        local count
        count="$(cat "$read_count")"
        count=$((count + 1))
        printf '%s\n' "$count" > "$read_count"
        if [[ "$count" -gt 1 ]]; then
            md5_digest "$RELEASE_LOCK_FILE"
        fi
    }
    sleep() {
        return 0
    }

    acquire_release_lock
    [[ "$RELEASE_LOCK_HELD" -eq 1 ]] || die "lock was not held after transient acquisition read"
    [[ "$(cat "$read_count")" -eq 2 ]] || die "acquisition ownership read was not retried"

    printf '0\n' > "$read_count"
    release_publish_lock
    [[ "$RELEASE_LOCK_HELD" -eq 0 ]] || die "lock remained held after transient release read"
    [[ -f "$deleted" ]] || die "owned lock was not deleted after transient release read"
    [[ "$(cat "$read_count")" -eq 2 ]] || die "release ownership read was not retried"
)

test_created_lock_remains_cleanup_eligible() (
    local tmp
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    WORK_DIR="$tmp/work"
    mkdir -p "$WORK_DIR"
    PRODUCT_NAME=Tomo
    VERSION=1.2.3
    BUILD_NUMBER=99
    HEAD_COMMIT=0123456789abcdef
    R2_DEST=test-r2:tomo
    RELEASE_LOCK_HELD=0
    local readable="$tmp/readable"
    local deleted="$tmp/deleted"

    rclone() {
        case "$1" in
            copyto)
                return 0
                ;;
            deletefile)
                : > "$deleted"
                return 0
                ;;
            *)
                die "unexpected rclone command in cleanup test: $1"
                ;;
        esac
    }
    r2_path_md5() {
        if [[ -f "$readable" ]]; then
            md5_digest "$RELEASE_LOCK_FILE"
        fi
    }
    sleep() {
        return 0
    }
    fail() {
        return 1
    }

    if acquire_release_lock >/dev/null 2>&1; then
        die "acquisition unexpectedly passed with no ownership readback"
    fi
    [[ "$RELEASE_LOCK_HELD" -eq 1 ]] ||
        die "successfully created lock was not retained for EXIT cleanup"

    : > "$readable"
    release_publish_lock
    [[ -f "$deleted" ]] || die "created lock was not cleaned after readback recovered"
    [[ "$RELEASE_LOCK_HELD" -eq 0 ]] || die "cleanup did not clear held state"
)

test_latest_dmg_alias_replaces_and_verifies() (
    local tmp
    local existing_md5=11111111111111111111111111111111
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    WORK_DIR="$tmp/work"
    mkdir -p "$WORK_DIR"
    DMG_PATH="$tmp/Tomo-1.2.3.dmg"
    printf 'release dmg\n' > "$DMG_PATH"
    LATEST_DMG_NAME=Tomo.dmg
    PUBLIC_BASE_URL=https://test.invalid
    BUILD_NUMBER=99

    r2_object_md5() {
        printf '%s\n' "$existing_md5"
    }
    conditional_r2_replace() {
        [[ "$1" == "$DMG_PATH" ]] || die "alias replacement used the wrong local file"
        [[ "$2" == "$LATEST_DMG_NAME" ]] || die "alias replacement used the wrong remote name"
        [[ "$3" == "$existing_md5" ]] || die "alias replacement did not use the existing ETag"
        [[ "$4" == "no-cache" ]] || die "alias replacement omitted mutable-object cache control"
        existing_md5="$(md5_digest "$DMG_PATH")"
    }
    conditional_r2_create() {
        die "alias replacement unexpectedly used create semantics"
    }
    verify_public_object_as() {
        [[ "$1" == "$DMG_PATH" ]] || die "public alias verification used the wrong local file"
        [[ "$2" == "$LATEST_DMG_NAME" ]] || die "public alias verification used the wrong remote name"
        [[ "$3" == "$WORK_DIR/public-latest-dmg-check" ]] ||
            die "public alias verification used the wrong work directory"
    }

    publish_latest_dmg_alias
    [[ "$existing_md5" == "$(md5_digest "$DMG_PATH")" ]] ||
        die "alias replacement did not leave the expected durable bytes"
)

test_latest_dmg_alias_uses_create_if_missing() (
    local tmp
    local created=0
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    WORK_DIR="$tmp/work"
    mkdir -p "$WORK_DIR"
    DMG_PATH="$tmp/Tomo-1.2.3.dmg"
    printf 'release dmg\n' > "$DMG_PATH"
    LATEST_DMG_NAME=Tomo.dmg
    PUBLIC_BASE_URL=https://test.invalid
    BUILD_NUMBER=99

    r2_object_md5() {
        if [[ "$created" -eq 1 ]]; then
            md5_digest "$DMG_PATH"
        fi
    }
    conditional_r2_replace() {
        die "missing alias unexpectedly used replacement semantics"
    }
    conditional_r2_create() {
        [[ "$1" == "$DMG_PATH" ]] || die "alias creation used the wrong local file"
        [[ "$2" == "$LATEST_DMG_NAME" ]] || die "alias creation used the wrong remote name"
        [[ "$3" == "no-cache" ]] || die "alias creation omitted mutable-object cache control"
        created=1
    }
    verify_public_object_as() {
        return 0
    }

    publish_latest_dmg_alias
    [[ "$created" -eq 1 ]] || die "missing alias was not created"
)

test_conditional_create_accepts_committed_transport_failure() (
    local tmp
    local local_file
    local intended_md5
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    local_file="$tmp/Tomo.dmg"
    printf 'release dmg\n' > "$local_file"
    intended_md5="$(md5_digest "$local_file")"
    R2_DEST=test-r2:tomo

    rclone() {
        [[ "$1" == "copyto" ]] || die "conditional create used an unexpected rclone command"
        return 1
    }
    r2_object_md5() {
        printf '%s\n' "$intended_md5"
    }

    conditional_r2_create "$local_file" Tomo.dmg no-cache ||
        die "conditional create rejected a committed write after a transport failure"
)

test_public_candidate_r2_base_disagreement
test_transient_lock_readback_retries
test_created_lock_remains_cleanup_eligible
test_latest_dmg_alias_replaces_and_verifies
test_latest_dmg_alias_uses_create_if_missing
test_conditional_create_accepts_committed_transport_failure
echo "publish-release safety tests passed"
