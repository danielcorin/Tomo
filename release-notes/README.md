# Release notes

The Markdown file for each Tomo release is the canonical, reviewed release-note
source. Name it after the marketing version, for example `0.2.12.md`, and track
it in Git with the release commit.

The release script renders this source for Sparkle and uses it as the GitHub
release description. Generated HTML, appcasts, DMGs, and delta archives belong
in the ignored `releases/` staging directory and must not be edited as source.

## Style

Notes open with `## Tomo <version>` followed by roughly five bullets. Each
bullet is one sentence, starts with a present-tense verb (Fixes, Improves,
Adds, Redesigns), groups related changes, describes user-facing behavior
rather than implementation, and ends with a period.
`scripts/prepare-release.sh` checks this shape before making the release
commit; preview the Sparkle rendering with
`scripts/render-release-notes.sh <notes.md> <out.html>`.
