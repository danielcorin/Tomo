#!/bin/bash
# Render canonical Markdown release notes to the HTML page Sparkle shows.
# publish-release.sh uses this during a release; run it directly to preview
# notes or regenerate a page.
#
# Usage: scripts/render-release-notes.sh NOTES.md OUTPUT.html
set -euo pipefail

[[ $# -eq 2 ]] || { echo "usage: scripts/render-release-notes.sh NOTES.md OUTPUT.html" >&2; exit 1; }
markdown="$1"
html="$2"
[[ -f "$markdown" ]] || { echo "error: notes not found: $markdown" >&2; exit 1; }

title="$(awk '/^#+[[:space:]]/ { sub(/^#+[[:space:]]+/, ""); print; exit }' "$markdown")"
title="${title:-Tomo} Release Notes"

LC_ALL=C awk -v title="$title" '
    function escape(value) {
        gsub(/&/, "\\&amp;", value)
        gsub(/</, "\\&lt;", value)
        gsub(/>/, "\\&gt;", value)
        gsub(/"/, "\\&quot;", value)
        return value
    }
    function close_list() {
        if (in_list) {
            print "    </ul>"
            in_list = 0
        }
    }
    BEGIN {
        print "<!doctype html>"
        print "<html lang=\"en\">"
        print "<head>"
        print "  <meta charset=\"utf-8\">"
        print "  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
        print "  <title>" escape(title) "</title>"
        print "  <style>"
        print "    :root { color-scheme: light dark; }"
        print "    body { font: -apple-system-body; line-height: 1.5; margin: 1.5rem; max-width: 48rem; }"
        print "    h1, h2, h3 { line-height: 1.2; }"
        print "    li + li { margin-top: 0.4rem; }"
        print "    code { font-family: ui-monospace, monospace; }"
        print "  </style>"
        print "</head>"
        print "<body>"
    }
    /^[[:space:]]*$/ {
        close_list()
        next
    }
    /^###[[:space:]]+/ {
        close_list()
        line = $0
        sub(/^###[[:space:]]+/, "", line)
        print "  <h3>" escape(line) "</h3>"
        next
    }
    /^##[[:space:]]+/ {
        close_list()
        line = $0
        sub(/^##[[:space:]]+/, "", line)
        print "  <h2>" escape(line) "</h2>"
        next
    }
    /^#[[:space:]]+/ {
        close_list()
        line = $0
        sub(/^#[[:space:]]+/, "", line)
        print "  <h1>" escape(line) "</h1>"
        next
    }
    /^[-*][[:space:]]+/ {
        if (!in_list) {
            print "    <ul>"
            in_list = 1
        }
        line = $0
        sub(/^[-*][[:space:]]+/, "", line)
        print "      <li>" escape(line) "</li>"
        next
    }
    {
        close_list()
        print "  <p>" escape($0) "</p>"
    }
    END {
        close_list()
        print "</body>"
        print "</html>"
    }
' "$markdown" > "$html"
