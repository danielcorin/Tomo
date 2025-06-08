# Tomo

Tomo is a macOS application written in Swift that allows you to chat with different language models via OpenAI compatible APIs.

## Doing a release

- Notarize and export a build to ~/Desktop in a folder called `Tomo` from Xcode via the Product > Archive menu
- Run `./scripts/create-dmg.sh` to create a DMG in the root of this project
- Rename to `Tomo-<version>.dmg`
- Move to the `releases` folder
- Run `./scripts/update-appcast.sh` to update the appcast.xml file
- Update the appcast.xml with description of changes
- Copy DMG to the "Tomo" Cloudflare R2 bucket
