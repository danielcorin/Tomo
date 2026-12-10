#!/bin/bash
# Shared release naming and channel checks; sourcing this file has no side effects.

tomo_release_channel_for_version() {
    if [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+-beta\.[1-9][0-9]*$ ]]; then
        printf 'beta\n'
    elif [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        printf 'stable\n'
    else
        echo "error: version must be X.Y.Z or X.Y.Z-beta.N (N > 0): $1" >&2
        return 1
    fi
}

tomo_validate_release_channel() {
    local expected
    expected="$(tomo_release_channel_for_version "$1")" || return 1
    [[ "$2" == "$expected" ]] || {
        echo "error: version $1 requires channel $expected, got $2" >&2
        return 1
    }
}

tomo_validate_appcast_channel() {
    local appcast="$1" build="$2" channel="$3"
    [[ "$build" =~ ^[1-9][0-9]*$ ]] || return 1
    local item="/rss/channel/item[*[local-name()='version' and namespace-uri()='http://www.andymatuschak.org/xml-namespaces/sparkle']='$build']"
    local count actual tag_count
    count="$(xmllint --xpath "count($item)" "$appcast")" || return 1
    [[ "$count" == "1" ]] || { echo "error: expected one appcast item for build $build" >&2; return 1; }
    tag_count="$(xmllint --xpath "count($item/*[local-name()='channel'])" "$appcast")" || return 1
    actual="$(xmllint --xpath "string($item/*[local-name()='channel' and namespace-uri()='http://www.andymatuschak.org/xml-namespaces/sparkle'])" "$appcast")" || return 1
    case "$channel:$tag_count:$actual" in
        stable:0:|beta:1:beta) return 0 ;;
        *) echo "error: appcast build $build does not match release channel $channel" >&2; return 1 ;;
    esac
}

tomo_validate_stable_update_preserved() {
    # DOWNLOAD_PREFIX (optional, ending in /) is where generate_appcast points every item. Sparkle
    # rewrites existing enclosures onto it, so a stable URL that only moved there (same file name,
    # same signature) is preserved: that is how items on a previous host move to the current one.
    local previous="$1" candidate="$2" download_prefix="${3:-}"
    local prior_item="(/rss/channel/item[not(*[local-name()='channel'])])[1]"
    local build field before after next_item
    build="$(xmllint --xpath "string($prior_item/*[local-name()='version'])" "$previous")" || return 1
    [[ -n "$build" ]] || return 0
    tomo_validate_appcast_channel "$candidate" "$build" stable || return 1
    next_item="/rss/channel/item[*[local-name()='version']='$build']"
    for field in "*[local-name()='shortVersionString']" 'enclosure/@url' "enclosure/@*[local-name()='edSignature']"; do
        before="$(xmllint --xpath "string($prior_item/$field)" "$previous")" || return 1
        after="$(xmllint --xpath "string($next_item/$field)" "$candidate")" || return 1
        [[ "$before" == "$after" ]] && continue
        [[ "$field" == 'enclosure/@url' && -n "$download_prefix" && -n "$before" &&
           "$after" == "$download_prefix${before##*/}" ]] && continue
        echo "error: beta generation changed the current stable update" >&2
        return 1
    done
}
