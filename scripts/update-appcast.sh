#!/bin/bash

set -euo pipefail

usage() {
  cat <<'EOF'
Usage: scripts/update-appcast.sh [options] [archives-directory]

Options:
  --sparkle-bin PATH          Exact generate_appcast binary to invoke.
  --build BUILD               Generate and verify only this CFBundleVersion.
  --version VERSION           Verify the newest short version after generation.
  --channel stable|beta       Assert the channel inferred from --version.
  --account ACCOUNT           Sparkle signing-key account (default: ed25519).
  --download-url-prefix URL   Update download prefix.
  --release-notes-url-prefix URL
                              Release-notes prefix.
  --maximum-versions COUNT    Feed versions to preserve (default: 10).
  --maximum-deltas COUNT      Deltas for the newest update (default: 5).
  --delta-compression METHOD  Sparkle delta compression (default: lzma).

SPARKLE_BIN, SPARKLE_KEY_ACCOUNT, PUBLIC_BASE_URL, MAXIMUM_VERSIONS,
MAXIMUM_DELTAS, and DELTA_COMPRESSION provide equivalent defaults.
EOF
}

fail() {
  echo "error: $*" >&2
  exit 1
}

require_value() {
  [[ $# -gt 1 ]] || fail "$1 requires a value"
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || fail "required command not found: $1"
}

sha256() {
  shasum -a 256 "$1" | awk '{ print $1 }'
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

reviewed_generate_appcast_sha256() {
  # Hash the generate_appcast executable from Sparkle's official SPM release
  # archive. Updating Sparkle requires reviewing and adding its new hash here.
  case "$1" in
    2.7.0)
      printf '%s\n' "db6e5a2a991a9a7e7f7b38c08bb98946775d5ddff18964ea5137f8078ee00a44"
      ;;
    *)
      return 1
      ;;
  esac
}

canonical_executable() {
  local path="$1"
  local target
  local hops=0
  local directory

  case "$path" in
    /*) ;;
    *) path="$PWD/$path" ;;
  esac
  while [[ -L "$path" ]]; do
    hops=$((hops + 1))
    [[ "$hops" -le 32 ]] || return 1
    target="$(readlink "$path")" || return 1
    case "$target" in
      /*) path="$target" ;;
      *) path="$(dirname "$path")/$target" ;;
    esac
  done
  directory="$(cd "$(dirname "$path")" && pwd -P)" || return 1
  printf '%s/%s\n' "$directory" "$(basename "$path")"
}

install_file_atomically() {
  local source="$1"
  local destination="$2"
  local name

  name="$(basename "$destination")"
  [[ "$name" =~ ^[A-Za-z0-9._-]+$ ]] ||
    fail "unsafe generated filename: $name"
  INSTALL_TEMP="$(mktemp "$RELEASES_DIR/.$name.XXXXXX")"
  cp -p "$source" "$INSTALL_TEMP"
  cmp -s "$source" "$INSTALL_TEMP" ||
    fail "staged copy differs before installing $name"
  mv -f "$INSTALL_TEMP" "$destination"
  INSTALL_TEMP=""
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
source "$SCRIPT_DIR/release-channel.sh"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd -P)"
PACKAGE_RESOLVED="$REPO_ROOT/Tomo.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
PLIST_BUDDY=/usr/libexec/PlistBuddy
STAGED_RELEASES_DIR=""
INSTALL_TEMP=""
RELEASES_DIR=""
GENERATE_APPCAST="${SPARKLE_BIN:-}"
BUILD_NUMBER=""
VERSION=""
EXPECTED_CHANNEL=""
RELEASE_CHANNEL="stable"
KEY_ACCOUNT="${SPARKLE_KEY_ACCOUNT:-ed25519}"
PUBLIC_BASE="${PUBLIC_BASE_URL:-https://tomo.wvlen.com}"
PUBLIC_BASE="${PUBLIC_BASE%/}"
DOWNLOAD_URL_PREFIX="${DOWNLOAD_URL_PREFIX:-$PUBLIC_BASE/}"
RELEASE_NOTES_URL_PREFIX="${RELEASE_NOTES_URL_PREFIX:-$PUBLIC_BASE/}"
MAX_VERSIONS="${MAXIMUM_VERSIONS:-10}"
MAX_DELTAS="${MAXIMUM_DELTAS:-5}"
DELTA_METHOD="${DELTA_COMPRESSION:-lzma}"

cleanup() {
  if [[ -n "$INSTALL_TEMP" ]]; then
    rm -f "$INSTALL_TEMP"
  fi
  if [[ -n "$STAGED_RELEASES_DIR" && -d "$STAGED_RELEASES_DIR" ]]; then
    rm -rf "$STAGED_RELEASES_DIR"
  fi
}
trap cleanup EXIT

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sparkle-bin)
      require_value "$@"
      GENERATE_APPCAST="$2"
      shift 2
      ;;
    --build)
      require_value "$@"
      BUILD_NUMBER="$2"
      shift 2
      ;;
    --version)
      require_value "$@"
      VERSION="$2"
      shift 2
      ;;
    --channel)
      require_value "$@"
      EXPECTED_CHANNEL="$2"
      shift 2
      ;;
    --account)
      require_value "$@"
      KEY_ACCOUNT="$2"
      shift 2
      ;;
    --download-url-prefix)
      require_value "$@"
      DOWNLOAD_URL_PREFIX="$2"
      shift 2
      ;;
    --release-notes-url-prefix)
      require_value "$@"
      RELEASE_NOTES_URL_PREFIX="$2"
      shift 2
      ;;
    --maximum-versions)
      require_value "$@"
      MAX_VERSIONS="$2"
      shift 2
      ;;
    --maximum-deltas)
      require_value "$@"
      MAX_DELTAS="$2"
      shift 2
      ;;
    --delta-compression)
      require_value "$@"
      DELTA_METHOD="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      fail "unknown option: $1"
      ;;
    *)
      [[ -z "$RELEASES_DIR" ]] ||
        fail "only one archives directory may be provided"
      RELEASES_DIR="$1"
      shift
      ;;
  esac
done

[[ "$MAX_VERSIONS" =~ ^[1-9][0-9]*$ ]] ||
  fail "invalid maximum versions: $MAX_VERSIONS"
[[ "$MAX_DELTAS" =~ ^[0-9]+$ ]] ||
  fail "invalid maximum deltas: $MAX_DELTAS"
[[ -z "$BUILD_NUMBER" || "$BUILD_NUMBER" =~ ^[0-9]+$ ]] ||
  fail "invalid build number: $BUILD_NUMBER"
if [[ -n "$VERSION" ]]; then
  RELEASE_CHANNEL="$(tomo_release_channel_for_version "$VERSION")" || exit 1
fi
[[ -z "$EXPECTED_CHANNEL" || "$EXPECTED_CHANNEL" == "$RELEASE_CHANNEL" ]] ||
  fail "channel $EXPECTED_CHANNEL does not match version $VERSION ($RELEASE_CHANNEL)"
if [[ "$RELEASE_CHANNEL" == "beta" ]]; then
  [[ -n "$BUILD_NUMBER" && -n "$VERSION" ]] || fail "beta generation requires --build and --version"
fi
[[ "$KEY_ACCOUNT" =~ ^[A-Za-z0-9._-]+$ ]] ||
  fail "invalid Sparkle key account: $KEY_ACCOUNT"
case "$DELTA_METHOD" in
  default|lzma|lzfse|lz4) ;;
  *) fail "invalid delta compression: $DELTA_METHOD" ;;
esac

RELEASES_DIR="${RELEASES_DIR:-$REPO_ROOT/releases}"
if [[ "$RELEASES_DIR" != /* ]]; then
  RELEASES_DIR="$REPO_ROOT/$RELEASES_DIR"
fi
[[ -d "$RELEASES_DIR" ]] ||
  fail "archives directory not found: $RELEASES_DIR"
RELEASES_DIR="$(cd "$RELEASES_DIR" && pwd -P)"
[[ "$RELEASES_DIR" != "/" && "$RELEASES_DIR" != "$REPO_ROOT" ]] ||
  fail "refusing to use a repository or filesystem root as the archives directory"

for command in awk cmp cp ditto find git mktemp mv plutil readlink shasum sort xmllint; do
  require_command "$command"
done

if [[ -z "$GENERATE_APPCAST" ]]; then
  CANDIDATE="$REPO_ROOT/build/release-tools/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast"
  if [[ -x "$CANDIDATE" ]]; then
    GENERATE_APPCAST="$CANDIDATE"
  else
    CANDIDATE="$REPO_ROOT/build/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast"
    [[ -x "$CANDIDATE" ]] && GENERATE_APPCAST="$CANDIDATE"
  fi
fi
[[ -n "$GENERATE_APPCAST" && -x "$GENERATE_APPCAST" ]] ||
  fail "exact Sparkle generate_appcast binary not found; pass --sparkle-bin or set SPARKLE_BIN"
GENERATE_APPCAST="$(canonical_executable "$GENERATE_APPCAST")" ||
  fail "could not resolve generate_appcast path"
[[ -x "$GENERATE_APPCAST" ]] ||
  fail "resolved generate_appcast is not executable: $GENERATE_APPCAST"
[[ -f "$PACKAGE_RESOLVED" ]] ||
  fail "tracked Swift package lockfile not found: $PACKAGE_RESOLVED"
[[ -x "$PLIST_BUDDY" ]] ||
  fail "PlistBuddy not found at $PLIST_BUDDY"
git -C "$REPO_ROOT" ls-files --error-unmatch \
  "${PACKAGE_RESOLVED#"$REPO_ROOT/"}" >/dev/null 2>&1 ||
  fail "Package.resolved must be tracked"
PACKAGE_RESOLVED_SHA256="$(sha256 "$PACKAGE_RESOLVED")"

PINNED_SPARKLE_VERSION="$(sparkle_pin_version)"
[[ -n "$PINNED_SPARKLE_VERSION" ]] ||
  fail "Sparkle must have an exact semantic version in $PACKAGE_RESOLVED"

SPARKLE_DISTRIBUTION="$(cd "$(dirname "$GENERATE_APPCAST")/.." && pwd -P)"
SPARKLE_INFO_PLIST="$SPARKLE_DISTRIBUTION/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework/Versions/B/Resources/Info.plist"
[[ -f "$SPARKLE_INFO_PLIST" ]] ||
  fail "cannot verify Sparkle distribution for $GENERATE_APPCAST (missing $SPARKLE_INFO_PLIST)"
ACTUAL_SPARKLE_VERSION="$(
  "$PLIST_BUDDY" -c 'Print :CFBundleShortVersionString' "$SPARKLE_INFO_PLIST" 2>/dev/null
)" || fail "could not read Sparkle version from $SPARKLE_INFO_PLIST"
[[ "$ACTUAL_SPARKLE_VERSION" == "$PINNED_SPARKLE_VERSION" ]] ||
  fail "generate_appcast is from Sparkle $ACTUAL_SPARKLE_VERSION, but Package.resolved pins $PINNED_SPARKLE_VERSION"
EXPECTED_GENERATE_APPCAST_SHA256="$(reviewed_generate_appcast_sha256 "$PINNED_SPARKLE_VERSION")" ||
  fail "Sparkle $PINNED_SPARKLE_VERSION has no reviewed generate_appcast checksum; update scripts/update-appcast.sh"
ACTUAL_GENERATE_APPCAST_SHA256="$(sha256 "$GENERATE_APPCAST")"
[[ "$ACTUAL_GENERATE_APPCAST_SHA256" == "$EXPECTED_GENERATE_APPCAST_SHA256" ]] ||
  fail "generate_appcast checksum mismatch for reviewed Sparkle $PINNED_SPARKLE_VERSION"

case "$DOWNLOAD_URL_PREFIX" in
  */) ;;
  *) DOWNLOAD_URL_PREFIX="$DOWNLOAD_URL_PREFIX/" ;;
esac
case "$RELEASE_NOTES_URL_PREFIX" in
  */) ;;
  *) RELEASE_NOTES_URL_PREFIX="$RELEASE_NOTES_URL_PREFIX/" ;;
esac
HTTPS_PREFIX_RE='^https://[^[:space:]?#]+/$'
[[ "$DOWNLOAD_URL_PREFIX" =~ $HTTPS_PREFIX_RE ]] ||
  fail "download URL prefix must be HTTPS and contain no query or fragment"
[[ "$RELEASE_NOTES_URL_PREFIX" =~ $HTTPS_PREFIX_RE ]] ||
  fail "release-notes URL prefix must be HTTPS and contain no query or fragment"

RELEASES_PARENT="$(dirname "$RELEASES_DIR")"
STAGED_RELEASES_DIR="$(mktemp -d "$RELEASES_PARENT/.tomo-appcast-stage.XXXXXX")"
echo "Staging archives for transactional appcast generation..."
ditto "$RELEASES_DIR" "$STAGED_RELEASES_DIR"

ARGS=(
  "$STAGED_RELEASES_DIR"
  --account "$KEY_ACCOUNT"
  --download-url-prefix "$DOWNLOAD_URL_PREFIX"
  --release-notes-url-prefix "$RELEASE_NOTES_URL_PREFIX"
  --maximum-versions "$MAX_VERSIONS"
  --maximum-deltas "$MAX_DELTAS"
  --delta-compression "$DELTA_METHOD"
)
if [[ -n "$BUILD_NUMBER" ]]; then
  ARGS+=(--versions "$BUILD_NUMBER")
fi
if [[ "$RELEASE_CHANNEL" == "beta" ]]; then
  ARGS+=(--channel beta)
fi

echo "Generating Sparkle appcast with $GENERATE_APPCAST..."
"$GENERATE_APPCAST" "${ARGS[@]}"

APPCAST_PATH="$STAGED_RELEASES_DIR/appcast.xml"
[[ -f "$APPCAST_PATH" ]] ||
  fail "Sparkle generated no appcast at $APPCAST_PATH"
xmllint --noout "$APPCAST_PATH"

NEWEST_BUILD="$(xmllint --xpath \
  'string((//*[local-name()="item"])[1]/*[local-name()="version"])' \
  "$APPCAST_PATH")"
NEWEST_VERSION="$(xmllint --xpath \
  'string((//*[local-name()="item"])[1]/*[local-name()="shortVersionString"])' \
  "$APPCAST_PATH")"
NEWEST_SIGNATURE="$(xmllint --xpath \
  'string((//*[local-name()="item"])[1]/*[local-name()="enclosure"][1]/@*[local-name()="edSignature"])' \
  "$APPCAST_PATH")"

[[ -z "$BUILD_NUMBER" || "$NEWEST_BUILD" == "$BUILD_NUMBER" ]] ||
  fail "newest appcast build is $NEWEST_BUILD, expected $BUILD_NUMBER"
[[ -z "$VERSION" || "$NEWEST_VERSION" == "$VERSION" ]] ||
  fail "newest appcast version is $NEWEST_VERSION, expected $VERSION"
[[ -n "$NEWEST_SIGNATURE" ]] ||
  fail "newest appcast enclosure has no Ed25519 signature"
tomo_validate_release_channel "$NEWEST_VERSION" "$RELEASE_CHANNEL" || exit 1
tomo_validate_appcast_channel "$APPCAST_PATH" "$NEWEST_BUILD" "$RELEASE_CHANNEL" || exit 1
if [[ "$RELEASE_CHANNEL" == "beta" && -f "$RELEASES_DIR/appcast.xml" ]]; then
  tomo_validate_stable_update_preserved "$RELEASES_DIR/appcast.xml" "$APPCAST_PATH" "$DOWNLOAD_URL_PREFIX" || exit 1
fi

[[ "$(sha256 "$PACKAGE_RESOLVED")" == "$PACKAGE_RESOLVED_SHA256" ]] ||
  fail "Package.resolved changed during appcast generation"

while IFS= read -r delta; do
  install_file_atomically "$delta" "$RELEASES_DIR/$(basename "$delta")"
done < <(find "$STAGED_RELEASES_DIR" -maxdepth 1 -type f -name '*.delta' -print | LC_ALL=C sort)

FINAL_APPCAST_PATH="$RELEASES_DIR/appcast.xml"
install_file_atomically "$APPCAST_PATH" "$FINAL_APPCAST_PATH"
cmp -s "$APPCAST_PATH" "$FINAL_APPCAST_PATH" ||
  fail "installed appcast differs from the validated staged appcast"

echo "Generated and validated $FINAL_APPCAST_PATH ($NEWEST_VERSION, build $NEWEST_BUILD)."
