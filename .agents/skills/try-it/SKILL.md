---
name: try-it
description: Build the current Tomo changes and hand them to the user to try. Use whenever the user says "try it", "try it out", "let me try", or asks to try out changes — stop the running app, build Release, install a timestamped beta beside the self-updating production app, verify it, relaunch, and tell the user it's ready.
---

# Try It: build, install, and relaunch Tomo Beta

Ship the working tree into `/Applications` under a unique beta name and start
that copy. Never replace `/Applications/Tomo.app`; it is the user's
self-updating production installation.

1. Stop any running copy (fine if none is running):
   ```sh
   pkill -x Tomo || true
   ```

2. Build Release into local derived data. Tomo's sandbox and keychain
   entitlements require a provisioning profile, and `Config/Local.xcconfig`
   supplies the development team, so preserve the project's automatic signing:
   ```sh
   xcodebuild -project Tomo.xcodeproj -scheme Tomo -configuration Release \
     -derivedDataPath build build
   ```

   If the build fails, report the failure and stop. Leave every installed app
   untouched.

3. Give the build a timestamped beta filename and copy it alongside the
   production app:
   ```sh
   beta_name="Tomo-beta-$(date +%Y%m%d-%H%M%S).app"
   ditto build/Build/Products/Release/Tomo.app "/Applications/$beta_name"
   ```

   The destination is new on each run, so do not remove or overwrite any
   existing Tomo bundle. Writing to `/Applications` is outside the workspace;
   request sandbox escalation if needed.

4. Verify the copied bundle and launch that exact path:
   ```sh
   codesign --verify --strict "/Applications/$beta_name"
   open "/Applications/$beta_name"
   ```

5. Tell the user the exact beta filename that is installed and running, and
   remind them that `/Applications/Tomo.app` was not modified.
