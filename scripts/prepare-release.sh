#!/bin/bash
# Scaffold a Tomo release deterministically. publish-release.sh asserts the
# version, build, and canonical notes path but never rewrites source; this
# script is the single place a release starts, so those assertions cannot be
# guessed wrong.
#
# Usage: scripts/prepare-release.sh VERSION [BUILD]
#   VERSION  marketing version, e.g. 0.3.0 or 0.3.0-beta.1
#   BUILD    integer build number (default: previous build + 1)
#
# First run creates release-notes/VERSION.md from a template and stops so the
# notes can be written. Second run bumps Config/Version.xcconfig, commits
# "Release VERSION", and prints the publish command.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd -P)"
VERSION_FILE="$REPO_ROOT/Config/Version.xcconfig"
source "$SCRIPT_DIR/release-channel.sh"

fail() { echo "error: $*" >&2; exit 1; }

[[ $# -ge 1 && $# -le 2 ]] || fail "usage: scripts/prepare-release.sh VERSION [BUILD]"
VERSION="$1"
CHANNEL="$(tomo_release_channel_for_version "$VERSION")" || exit 1

current_version="$(awk -F' = ' '/^MARKETING_VERSION/ { print $2 }' "$VERSION_FILE")"
current_build="$(awk -F' = ' '/^CURRENT_PROJECT_VERSION/ { print $2 }' "$VERSION_FILE")"
[[ "$current_build" =~ ^[0-9]+$ ]] || fail "could not read the current build from $VERSION_FILE"
BUILD="${2:-$((current_build + 1))}"
[[ "$BUILD" =~ ^[0-9]+$ ]] || fail "BUILD must be an integer"
[[ "$VERSION" != "$current_version" ]] || fail "version $VERSION is already current"
[[ "$BUILD" -gt "$current_build" ]] || fail "BUILD $BUILD must exceed the current build $current_build"

NOTES_REL="release-notes/$VERSION.md"
NOTES="$REPO_ROOT/$NOTES_REL"

# The notes file for this version is the only allowed working-tree change.
dirty="$(git -C "$REPO_ROOT" status --porcelain --untracked-files=normal | grep -v " $NOTES_REL\$" || true)"
[[ -z "$dirty" ]] || { printf '%s\n' "$dirty" >&2; fail "working tree must be clean apart from $NOTES_REL"; }

if [[ ! -f "$NOTES" ]]; then
    cat > "$NOTES" <<EOF
## Tomo $VERSION

- TODO: about five bullets, each one sentence starting with a present-tense verb (Fixes, Improves, Adds), grouping related user-facing changes.
EOF
    echo "Created $NOTES_REL from the template."
    echo "Write the release notes (style: release-notes/README.md), then rerun: scripts/prepare-release.sh $VERSION $BUILD"
    exit 1
fi

grep -q "TODO" "$NOTES" && fail "$NOTES_REL still contains TODO placeholders"

# Enforce the house style: a version heading, then verb-first sentence bullets
[[ "$(head -n 1 "$NOTES")" == "## Tomo $VERSION" ]] || \
    fail "$NOTES_REL must start with '## Tomo $VERSION'"
bullet_count=0
while IFS= read -r line; do
    [[ -z "$line" || "$line" == "## Tomo $VERSION" ]] && continue
    [[ "$line" =~ ^-\ [A-Z].*\.$ ]] || \
        fail "each notes line must be a '- Verb-first sentence.' bullet: $line"
    bullet_count=$((bullet_count + 1))
done < "$NOTES"
[[ "$bullet_count" -ge 1 ]] || fail "$NOTES_REL has no bullets"
[[ "$bullet_count" -le 7 ]] || \
    fail "$NOTES_REL has $bullet_count bullets; group related changes into at most 7 (aim for about 5)"

printf '%s\n' \
    "// Canonical app version metadata." \
    "//" \
    "// Update the version, build, and channel together before a release. Base.xcconfig" \
    "// includes this after Local.xcconfig so machine-local settings cannot shadow" \
    "// release metadata. TomoTests and TomoUITests retain independent versions." \
    "" \
    "MARKETING_VERSION = $VERSION" \
    "CURRENT_PROJECT_VERSION = $BUILD" \
    "TOMO_RELEASE_CHANNEL = $CHANNEL" > "$VERSION_FILE"

git -C "$REPO_ROOT" add "$VERSION_FILE" "$NOTES"
git -C "$REPO_ROOT" commit -m "Release $VERSION"

echo "Committed Release $VERSION (build $BUILD)."
echo "Next: git push origin main && scripts/publish-release.sh --version $VERSION --build $BUILD --notes $NOTES_REL --publish"
