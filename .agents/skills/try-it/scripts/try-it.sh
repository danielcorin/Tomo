#!/usr/bin/env bash
# Build the current macOS app project and install it to /Applications.
#
# Encapsulates the fragile parts of a dev install so they happen the same
# way every time: manual Developer ID signing (ad-hoc and personal-team
# development certs are refused registration in the Accessibility pane, and
# an unstable signature strands TCC grants), designated-requirement
# comparison so TCC records are reset only when the signature actually
# changes, and a staged atomic replace so a half-copied bundle is never live.
#
# Repo-agnostic: the app name comes from the project's sole .xcodeproj
# (generated from project.yml when needed), the signing team from the repo's
# xcconfig or project.yml, and the bundle ID from the built app's Info.plist.
set -euo pipefail

fail() { echo "try-it: $*" >&2; exit 1; }

# Walk up from a directory looking for the root of a macOS app project.
find_app_root() {
    local dir="$1"
    while [[ "$dir" != "/" ]]; do
        if [[ -f "$dir/project.yml" ]] || compgen -G "$dir/*.xcodeproj" >/dev/null; then
            printf '%s\n' "$dir"
            return 0
        fi
        dir="$(dirname "$dir")"
    done
    return 1
}

# This skill is installed globally (~/.agents/skills/try-it), so the project
# to build is wherever the user is working — the cwd or an ancestor of it.
# A copy vendored inside a repo (<repo>/.agents/skills/try-it/scripts) still
# works when invoked from outside that repo: its own root is the fallback.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(find_app_root "$PWD" || true)"
if [[ -z "$REPO_ROOT" ]]; then
    REPO_ROOT="$(find_app_root "$(cd "$SCRIPT_DIR/../../../.." && pwd -P)" || true)"
fi
[[ -n "$REPO_ROOT" ]] \
    || fail "no project.yml or .xcodeproj in $PWD or its parents; run this from a macOS app project"
cd "$REPO_ROOT"

# All wvlen apps sign with the wvlen LLC Developer ID team. A repo can
# override via DEVELOPMENT_TEAM in Configuration/*.xcconfig or project.yml.
DEFAULT_TEAM="93W5N4LQL7"
# `|| true` keeps set -e/pipefail from killing the script when a repo lacks
# project.yml or xcconfig files — the fallback team covers that case.
TEAM_ID="$({ grep -h "DEVELOPMENT_TEAM" Configuration/*.xcconfig project.yml 2>/dev/null || true; } \
    | head -1 | sed 's/.*[=:][[:space:]]*//' | tr -d '";' | tr -d '[:space:]')"
TEAM_ID="${TEAM_ID:-$DEFAULT_TEAM}"

# nix-darwin exports a C toolchain (LD, CC, SDKROOT, nix DEVELOPER_DIR) that
# breaks xcodebuild link steps; run it in a scrubbed environment.
xcb() {
    env -i \
        HOME="$HOME" \
        USER="$USER" \
        LOGNAME="${LOGNAME:-$USER}" \
        TERM="${TERM:-xterm-256color}" \
        PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
        DEVELOPER_DIR="${XCODE_DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" \
        xcodebuild "$@"
}

shopt -s nullglob
projects=( *.xcodeproj )
if [[ -f project.yml && ( ${#projects[@]} -eq 0 || project.yml -nt "${projects[0]}/project.pbxproj" ) ]]; then
    echo "Generating Xcode project from project.yml..."
    if command -v mise >/dev/null && [[ -f mise.toml ]]; then
        mise exec -- xcodegen generate
    else
        xcodegen generate
    fi
    projects=( *.xcodeproj )
fi
[[ ${#projects[@]} -eq 1 ]] || fail "expected exactly one .xcodeproj in $REPO_ROOT, found ${#projects[@]}"
APP_NAME="$(basename "${projects[0]}" .xcodeproj)"
BUILT_APP="build/Build/Products/Release/$APP_NAME.app"
INSTALL_PATH="/Applications/$APP_NAME.app"

echo "Building $APP_NAME in $REPO_ROOT (Release, Developer ID, team $TEAM_ID)..."
# Explicit template keeps mktemp portable across BSD and GNU (nix) variants.
build_log="$(mktemp "${TMPDIR:-/tmp}/try-it-build.XXXXXX")"
# The team is passed explicitly: SPM package targets do not inherit
# Configuration/Local.xcconfig, and manual signing without a team fails on
# their resource bundles.
if ! xcb -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration Release \
    -destination 'platform=macOS' \
    -derivedDataPath build build \
    CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="$TEAM_ID" \
    "CODE_SIGN_IDENTITY=Developer ID Application" \
    "OTHER_CODE_SIGN_FLAGS=--timestamp" >"$build_log" 2>&1; then
    if grep -q "requires a provisioning profile" "$build_log"; then
        # Entitlements such as keychain-access-groups need a provisioning
        # profile that manual signing cannot fetch. Use the same mechanism
        # as the repos' publish-release.sh: archive with Xcode-managed
        # signing, then export with method developer-id, which re-signs
        # Developer ID with the managed profile. The Developer ID authority
        # check below still gates the install.
        echo "Manual signing needs a provisioning profile; using archive + developer-id export..."
        export_options="$(mktemp "${TMPDIR:-/tmp}/try-it-export.XXXXXX.plist")"
        plutil -create xml1 "$export_options"
        /usr/libexec/PlistBuddy -c 'Add :destination string export' "$export_options"
        /usr/libexec/PlistBuddy -c 'Add :method string developer-id' "$export_options"
        /usr/libexec/PlistBuddy -c 'Add :signingCertificate string Developer ID Application' "$export_options"
        /usr/libexec/PlistBuddy -c 'Add :signingStyle string automatic' "$export_options"
        /usr/libexec/PlistBuddy -c "Add :teamID string $TEAM_ID" "$export_options"
        xcb -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration Release \
            -destination 'generic/platform=macOS' \
            -derivedDataPath build \
            -archivePath "build/try-it.xcarchive" \
            -allowProvisioningUpdates \
            archive >"$build_log" 2>&1 \
            || { tail -40 "$build_log" >&2; fail "archive failed; installed copy left untouched (full log: $build_log)"; }
        rm -rf "build/try-it-export"
        xcb -exportArchive \
            -archivePath "build/try-it.xcarchive" \
            -exportPath "build/try-it-export" \
            -exportOptionsPlist "$export_options" \
            -allowProvisioningUpdates >"$build_log" 2>&1 \
            || { tail -40 "$build_log" >&2; fail "developer-id export failed; installed copy left untouched (full log: $build_log)"; }
        BUILT_APP="build/try-it-export/$APP_NAME.app"
    else
        tail -40 "$build_log" >&2
        fail "build failed; installed copy left untouched (full log: $build_log)"
    fi
fi

[[ -d "$BUILT_APP" ]] || fail "no app produced at $BUILT_APP"
signing_info="$(codesign -dvvv "$BUILT_APP" 2>&1)"
grep -q "^Authority=Developer ID Application" <<<"$signing_info" \
    || fail "build is not Developer ID signed; the Accessibility pane would refuse to register it"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$BUILT_APP/Contents/Info.plist")"

old_requirement="$(codesign -d -r- "$INSTALL_PATH" 2>/dev/null || true)"
new_requirement="$(codesign -d -r- "$BUILT_APP" 2>/dev/null || true)"

if pgrep -x "$APP_NAME" >/dev/null; then
    echo "Closing the running $APP_NAME app..."
    osascript -e "tell application \"$APP_NAME\" to quit" >/dev/null 2>&1 || true
    for _ in $(seq 50); do pgrep -x "$APP_NAME" >/dev/null || break; sleep 0.1; done
    if pgrep -x "$APP_NAME" >/dev/null; then
        pkill -TERM -x "$APP_NAME" || true
        for _ in $(seq 50); do pgrep -x "$APP_NAME" >/dev/null || break; sleep 0.1; done
    fi
    # SIGTERM can wedge an instance half-exited (stuck in an at-exit
    # barrier) where it still owns its socket but never answers.
    if pgrep -x "$APP_NAME" >/dev/null; then
        pkill -9 -x "$APP_NAME" || true
        sleep 1
    fi
    pgrep -x "$APP_NAME" >/dev/null && fail "could not stop the running $APP_NAME app"
fi

echo "Installing $APP_NAME in /Applications..."
staging_dir="$(mktemp -d "/Applications/.$APP_NAME-install.XXXXXX")"
ditto "$BUILT_APP" "$staging_dir/$APP_NAME.app"
rm -rf "$INSTALL_PATH"
mv "$staging_dir/$APP_NAME.app" "$INSTALL_PATH"
rmdir "$staging_dir"

# macOS binds permission grants (TCC) to the code signature; a record left
# by a differently signed copy silently blocks new permission prompts.
# Same-signature updates keep their grants and must not be reset.
# Grants are kept when the new copy satisfies the requirement they were stored under. Xcode can
# write the same certificate's requirement differently, so a text comparison reset them needlessly.
signature_changed=0
if [[ -n "$old_requirement" && "$old_requirement" != "$new_requirement" ]]; then
    old_requirement_file="$(mktemp "${TMPDIR:-/tmp}/try-it-requirement.XXXXXX")"
    sed -n 's/^designated => //p' <<< "$old_requirement" > "$old_requirement_file"
    if [[ ! -s "$old_requirement_file" ]] || ! codesign -v -R "$old_requirement_file" "$INSTALL_PATH" >/dev/null 2>&1; then
        signature_changed=1
    fi
    rm -f "$old_requirement_file"
fi
if [[ "$signature_changed" -eq 1 ]]; then
    echo "Code signature changed; clearing stale permission records for $BUNDLE_ID..."
    for service in AddressBook Accessibility PostEvent Microphone ScreenCapture; do
        tccutil reset "$service" "$BUNDLE_ID" >/dev/null 2>&1 || true
    done
    echo "Re-grant the app's permissions in System Settings → Privacy & Security (add with + if unlisted)."
fi

codesign --verify --strict "$INSTALL_PATH"
open "$INSTALL_PATH"
for _ in $(seq 50); do pgrep -x "$APP_NAME" >/dev/null && break; sleep 0.1; done
pgrep -x "$APP_NAME" >/dev/null || fail "$APP_NAME did not launch"
echo "Installed and launched $INSTALL_PATH"

# An app that ships a companion CLI keeps it inside the bundle; point the
# user's symlink at the copy that was just installed. Never replace a real
# file — only a symlink or a missing path.
for helper in "$INSTALL_PATH/Contents/Helpers/"*; do
    [[ -f "$helper" && -x "$helper" ]] || continue
    link="$HOME/.local/bin/$(basename "$helper")"
    if [[ -L "$link" || ! -e "$link" ]]; then
        mkdir -p "$HOME/.local/bin"
        ln -sfn "$helper" "$link"
        echo "Linked $link -> $helper"
    else
        echo "try-it: $link exists and is not a symlink; left untouched" >&2
    fi
done
