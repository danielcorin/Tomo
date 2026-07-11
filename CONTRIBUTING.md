# Contributing to Tomo

Thanks for contributing. Tomo is a small, independently maintained macOS project, so focused changes with a clear rationale are the easiest to review.

## Development setup

1. Install Xcode 16 or later and clone the repository.
2. Open `Tomo.xcodeproj` and let Xcode resolve Swift package dependencies.
3. For a signed local build, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and set your Apple Developer Team ID and a bundle identifier you control.

Run unit tests without code signing:

```sh
xcodebuild -project Tomo.xcodeproj -scheme TomoTests \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

## Pull requests

- Keep changes scoped and explain user-visible behavior and tradeoffs.
- Add or update tests for parsing, persistence, provider behavior, and other logic that can be exercised without macOS permissions.
- Manually verify affected capture, permission, hotkey, and window behavior when automated coverage is impractical.
- Do not commit API keys, signing certificates, provisioning profiles, Team IDs, local bundle identifiers, or captured private content.
- Update the README when a change affects setup, privacy, permissions, providers, or known limitations.

Use [SECURITY.md](SECURITY.md) instead of a public issue for suspected vulnerabilities.
