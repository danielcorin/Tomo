---
name: release
description: Push a release to the Cloudflare R2 bucket after the user has exported a notarized build from Xcode
argument-hint: [version]
disable-model-invocation: true
allowed-tools: Read, Bash(./scripts/*), Bash(mv *), Bash(ls *), Bash(rclone *), Bash(eval *), Bash(git *)
---

Push a release to the Cloudflare R2 bucket.

## Determine version

If a version was provided as an argument (`$ARGUMENTS`), use that.

If no version was provided, determine what makes sense:

1. Find the current MARKETING_VERSION in `Tomo.xcodeproj/project.pbxproj`
2. Look at commits since the last git tag to understand the scope of changes
3. Use AskUserQuestion to propose version options based on the changes:
   - **Patch bump** (e.g., 0.2.10 -> 0.2.11) for bug fixes, internal refactoring, minor tweaks
   - **Minor bump** (e.g., 0.2.10 -> 0.3.0) for new features or significant changes
   - **Major bump** (e.g., 0.2.10 -> 1.0.0) for breaking changes or major milestones

After confirming the version, bump MARKETING_VERSION and CURRENT_PROJECT_VERSION in the project.pbxproj (both Debug and Release configurations for the Tomo target), commit the version bump, tag it, and push.

## Prerequisites

The user must have already notarized and exported a build to `~/Desktop/Tomo/Tomo.app` from Xcode (Product > Archive).

Confirm the exported app exists at `~/Desktop/Tomo/Tomo.app` before proceeding.

## Steps

1. **Create DMG**: Run `./scripts/create-dmg.sh` to create `Tomo.dmg` in the project root
2. **Rename and move**: Rename to `Tomo-$ARGUMENTS.dmg` and move to the `releases/` folder
3. **Create release notes**: Create `releases/Tomo-$ARGUMENTS.html` with a brief description of changes. Look at recent commits since the last tag to summarize changes. Follow the format of existing release notes HTML files in `releases/`.
4. **Update appcast**: Run `./scripts/update-appcast.sh` to regenerate `releases/appcast.xml`
5. **Verify appcast**: Read the appcast.xml and confirm the new version entry looks correct (version, build number, URLs, signature)
6. **Upload to R2**: Source direnv for R2 credentials, then upload new files:
   ```
   eval "$(direnv export bash 2>/dev/null)" && rclone copy releases/ tomo-r2:tomo/ \
     --include "Tomo-$ARGUMENTS.dmg" \
     --include "Tomo-$ARGUMENTS.html" \
     --include "Tomo*.delta" \
     --include "appcast.xml" \
     --verbose
   ```
7. **Report**: Summarize what was uploaded

## Notes

- The rclone remote `tomo-r2` is configured for the Cloudflare R2 bucket
- The R2 credentials come from `R2_ACCESS_KEY_ID` and `R2_SECRET_ACCESS_KEY` env vars (loaded via direnv)
- The bucket name is `tomo`
- Public URL prefix is `https://tomo.wvlen.llc/`
