# Direct distribution on macOS

Download the signed app for Apple silicon from [GitHub Releases](https://github.com/x1phyr/aswas/releases/latest). The app and its source are available under the [MIT License](../LICENSE).

To build a release, use Xcode 16 or later and Python 3. These scripts build for the current Mac’s architecture. They do not submit to the Mac App Store.

## Local testing

```sh
ASWAS_SIGNING_IDENTITY=- ./Scripts/build-app.sh
open build/Release/aswas.app
```

Local builds use an ad hoc signature and Hardened Runtime. No credentials or uploads are involved. An optional first argument selects the output directory.

A sync service can add Finder metadata to a loose `.app` after signing and cause strict verification to fail. If that happens, build into an unsynced directory with `./Scripts/build-app.sh "$HOME/Library/Caches/aswas/Release"`. The notarization script always stages the app in a temporary directory and copies only the final ZIP to the destination.

## Set up Developer ID

1. Install a **Developer ID Application** certificate with its private key in your login keychain. Check for a valid identity with `security find-identity -v -p codesigning`. A local Apple Development identity cannot sign a distribution build.
2. Copy the 40-character fingerprint for the intended Developer ID identity. Set `ASWAS_SIGNING_IDENTITY` in your shell. The exact certificate label also works. Keep credentials, account details, and signing files outside the repository.
3. Store the notarization credentials once using the interactive prompt. For Apple Account authentication, enter an app-specific password when prompted.

```sh
xcrun notarytool store-credentials ASWAS_NOTARY
```

The default local profile is `ASWAS_NOTARY`. Set `ASWAS_NOTARY_PROFILE` to select a different saved profile. Never put passwords on the command line or paste unredacted certificate output into shared logs.

## Sign and notarize

Run these commands from the project root, substituting your fingerprint.

```sh
swift test && \
  ASWAS_SIGNING_IDENTITY='<Developer ID Application fingerprint>' ./Scripts/notarize.sh
```

The script builds a fresh copy, strips local symbols, checks for embedded paths, and verifies the Developer ID signature and secure timestamp. It submits a temporary ZIP to Apple using the keychain profile. After Apple returns `Accepted`, the script staples the ticket to the app, builds a new ZIP, extracts it, and checks the signature, stapled ticket, and Gatekeeper assessment.

Distribute **`build/Distribution/aswas.zip`** only after the command succeeds. A failed attempt may leave a previous ZIP at that path. Pass an optional directory to `notarize.sh` to change the destination. Both archives omit local user and group IDs and macOS extended attributes. The script never publishes a release to GitHub.

To sign locally without submitting to Apple’s notary service, run `./Scripts/build-app.sh` with the same identity set. A Developer ID signature requires network access to Apple’s timestamp service. Recipients can inspect the signing certificate and team identifier. An individual certificate may reveal your name.

## Publish on GitHub

1. Build from the commit you intend to tag. Check that the version in `Configuration/Info.plist` matches the tag, such as `v0.1.0` for version `0.1.0`.
2. After notarization, verify the unzipped app contains a copy of the repository's MIT license in `Contents/Resources/LICENSE.txt`. Run `shasum -a 256 build/Distribution/aswas.zip`.
3. Create a release at that commit in [GitHub Releases](https://github.com/x1phyr/aswas/releases). Include the supported macOS versions, CPU architecture, known limitations and SHA-256 checksum in the notes. Attach the verified archive as `aswas.zip` so the README download link keeps working.
4. After publication, download the asset and verify the checksum, code signature, stapled ticket and Gatekeeper assessment again.

## Troubleshooting

If submission fails, set `SUBMISSION_ID` to the reported ID and check it with the same keychain profile.

```sh
xcrun notarytool info "$SUBMISSION_ID" --keychain-profile ASWAS_NOTARY
xcrun notarytool log "$SUBMISSION_ID" --keychain-profile ASWAS_NOTARY
```

Check a local bundle or distribution archive independently with `python3 Scripts/check-privacy.py PATH`. This scans file contents for local build paths and checks for common signing files. It cannot anonymize a public certificate or detect every kind of sensitive data. Keep build logs and unstripped binaries private.

See Apple’s [Developer ID signing guide](https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac/) and [notarization requirements](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).

## Release checklist

- Run `swift test`.
- Run the Finder manual test plan on macOS 14 and the current macOS release.
- Verify first-run Automation consent from the signed app bundle.
- Verify permission denial, later grant, and revocation.
- Verify Open and confirmed Replace modes.
- Close the main window and verify menu-bar Open results, errors, and Replace confirmation remain visible.
- Verify Save & Close never closes after a forced persistence failure.
- Verify display removal and at least one real multi-display arrangement.
- Confirm Finder tabs are described as best effort, not full fidelity.
- Verify separate Finder windows with identical bounds are not merged into one tab group.
- Verify duplicate tab titles are either matched unambiguously or rejected without writing.
- Verify overlapping multi-tab windows restore tabs into the intended physical window.
- Verify a failed Command-T is detected before changing the current tab target.
- Verify a newer unsupported workspace Schema is preserved and reported as incompatible rather than damaged.
- Confirm logs do not expose private paths in the release build.
- Notarize, staple, and assess the exact artifact to distribute.
