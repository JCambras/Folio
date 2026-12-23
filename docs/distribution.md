# Private Developer ID build for Mac

Ordinary builds and GitHub artifacts remain ad hoc signed. Keep these separate from the private candidate. No script publishes a release. Review the pinned FFmpeg redistribution terms and obtain separate approval before sharing binaries.

## Prepare a trusted Mac

Use a clean checkout of the reviewed commit on Apple silicon running macOS 26 with Xcode and Gatekeeper enabled. Run the normal Mac tests and `bash Tools/setup-ffmpeg.sh`. Confirm the build inputs, including bundled demo files, are approved for transfer to Apple.

Install one valid **Developer ID Application** identity for your team, including its private key, in the signing user's unlocked Keychain. Create a notarization profile interactively with `xcrun notarytool store-credentials FolioNotary` using an authorized Apple developer account. Enter credentials only at the prompts. Never paste passwords, tokens or keys into scripts, environment variables, logs or chat. Run in a private terminal without tracing. The two settings below are a public team ID and a profile name.

## Submit only with approval

Replace the example team ID. This command contacts Apple, rebuilds in isolation, signs FFmpeg and Folio with hardened runtime and secure timestamps, signs the disk image and uploads that image to Apple's notary service.

```sh
export FOLIO_TEAM_ID=ABCDE12345
export FOLIO_NOTARY_PROFILE=FolioNotary
bash Tools/distribution.sh --submit
```

The script requires acceptance, staples the ticket to the outer disk image, checks the mounted contents and writes `build/distribution/Folio.dmg` only on success. A failed attempt leaves any previous candidate in place. If interrupted, inspect `xcrun notarytool history --keychain-profile FolioNotary` privately before resubmitting. Use `xcrun notarytool log SUBMISSION_ID --keychain-profile FolioNotary` for diagnostics.

## Verify and install

On a clean second Mac with Gatekeeper enabled, set the expected team ID independently and run the following from the reviewed checkout against the exact candidate. Verification requires no signing identity or profile.

```sh
export FOLIO_TEAM_ID=ABCDE12345
bash Tools/distribution.sh --verify /path/to/Folio.dmg
```

Record the commit, macOS version, matching SHA-256, Apple acceptance and submission ID, successful ticket validation and both Gatekeeper assessments (disk image and app). Keep diagnostics private. Stop on any failure. For a realistic first launch, use a quarantined copy obtained through an approved private transfer. Open the image, drag Folio into Applications, eject the image and launch Folio from Applications. Confirm the developer and play a sample. Record the result. Never bypass a warning or strip quarantine.

`bash Tests/distribution.sh build/Folio.dmg` exercises failure handling with the ordinary ad hoc image and simulated Apple tools. Those tests cannot establish notarization or Gatekeeper acceptance. Require real evidence before closing the release check.
