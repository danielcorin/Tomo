# Beta releases

Tomo uses Sparkle's native channels, supported by its existing pinned Sparkle
2.7.0 dependency. No framework fork or dependency upgrade is needed.
[Sparkle's channel documentation](https://sparkle-project.org/documentation/publishing/#channels)
describes the shared feed and `allowedChannels(for:)` delegate.

## Receiving betas

- Stable installations receive only untagged stable updates by default.
- **Settings → Updates → Include beta updates** enables the `beta` channel in
  addition to stable updates. Manual and automatic checks use the same policy.
- Installing a beta enables beta updates when no preference has been saved.
  Explicit opt-outs are preserved; opting in persists across later stable updates.
- Disabling beta updates does not downgrade the installed app. It waits for a
  stable release with a higher build number.
- Existing 0.2.12 installations lack the new setting and skip beta feed items.
  Update to 0.2.13 first, then check **Include beta updates** to receive betas.
  The shared feed is compatible with released Tomo versions' Sparkle 2 support.

## Initial rollout

1. Release **0.2.13 (build 16)** on the stable channel with the beta checkbox.
2. Release **0.3.0-beta.1 (build 17)** on the beta channel.

Build 15 was used for local beta testing and is not reused. The channel is
embedded as `TomoReleaseChannel` in the app's Info.plist. Each release has
matching canonical notes in `release-notes/`.

Build numbers form one increasing sequence across both channels. For example,
beta 1 is build 17, beta 2 can be build 18, and the final 0.3.0 build 19. Never reuse
a beta's build number for a stable release: Sparkle orders these releases using
the build number, not their displayed marketing versions.

## Preparing and publishing

For a future candidate, start from committed work and use
`scripts/prepare-release.sh 0.3.0-beta.2 18`. That command creates the notes on
its first run; after editing them, rerunning updates the version, build, and
channel and commits the release metadata.

On the beta branch, validate the configured plan without packaging or
publishing:

```sh
scripts/publish-release.sh --version 0.3.0-beta.1 --build 17 --channel beta \
  --notes release-notes/0.3.0-beta.1.md --allow-dirty --dry-run
```

After committing the candidate, omit `--allow-dirty --dry-run` to test, sign,
notarize, and package it without publishing. Once the artifacts are reviewed
and the commit is pushed, add `--publish` to distribute the same verified bytes.
Setting up beta support does not itself publish any artifacts or update the feed.

The release pipeline:

- Passes `--channel beta` and the specific build to Sparkle's appcast generator.
- Requires `<sparkle:channel>beta</sparkle:channel>` for beta items and no channel
  tag for stable items; it also checks that a beta preserves the current stable item.
- Creates GitHub prereleases with `--prerelease --latest=false` and rejects
  existing releases with a mismatched prerelease status.
- Includes the channel in artifact manifests so reviewed artifacts cannot be
  reused under another channel.
- Publishes versioned beta downloads and the shared appcast, while leaving
  the stable `Tomo.dmg` download alias untouched.

The final stable release uses `X.Y.Z`, `TOMO_RELEASE_CHANNEL = stable`, a higher
build, and untagged feed items. Beta subscribers also receive that release.

## Checks

`UpdateChannelSettingsTests` covers enrollment, persistence, opt-in, and opt-out.
`bash tests/beta-release-safety.sh` exercises naming, feed tags, preservation of
the stable update, manifest channel mismatches, GitHub publication flags, and
protection of the stable download alias. These checks use fixtures and do not
publish or install remote updates.
