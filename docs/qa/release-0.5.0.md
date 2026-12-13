# Voxstead 0.5.0 preview · build 27

This is an Apple Silicon preview for macOS 26 or later. It keeps the open-source license and existing library format. No checkout, subscription or hosted inference is active.

## Local verification on December 11, 2026

- Xcode Swift 6.4.2 on macOS 27.2.1. Swift Testing reported 97 tests in eight suites. 96 passed, one physical microphone test was skipped. Synthetic English, Spanish and two-voice audio exercised local recognition, translation and speaker separation. Tests also covered provider removal, disabled plans, backup recovery, usage counters and packaged speech without a local installation.
- In an isolated home directory, the welcome screen opened Phone call setup without starting capture. Settings showed the included model. A test provider allowed review of the local counter, disabling AI and inspecting the support report. No provider request was needed for these checks.
- Mounted the preview read-only and launched the app from the image. With AI off, importing a synthetic Spanish WAV produced the expected transcript, including “presupuesto” and “viernes”. The app quit and the image detached normally. The installed application and personal library were not replaced.
- The release script built the pinned helper, checked a sample transcript, included the model and notices, and signed the helper before the app. The packaging check validated the arm64 binaries, system dependencies, signatures, model checksum, Applications link and mounted bundle. The 144,124,149-byte local DMG has SHA-256 `f202bc0b48e13704fc28e52713b38757d08cc81cc187733b910a0e572036cf26`. Rebuilds can have different checksums.
- Missing signing and notarization credentials were rejected. This Mac had no available Developer ID Application signing identity. The preview is ad hoc signed and has no notarization ticket.

## Reproduce the preview

Run on Apple Silicon with full Xcode, CMake and network access for dependencies. The helper uses [whisper.cpp v1.9.5](https://github.com/ggml-org/whisper.cpp/releases/tag/v1.9.5). The release contains the [Whisper model notice](https://github.com/openai/whisper/blob/main/LICENSE) and the [helper notice](https://github.com/ggml-org/whisper.cpp/blob/v1.9.5/LICENSE). A verified local model can be reused during packaging. The customer does not need CMake to use automatic dictation.

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift test
VOXSTEAD_BUILD_CONFIGURATION=release ./script/build_and_run.sh --build-only
./script/package_dmg.sh --preview
(cd dist/release/v0.5.0-preview && shasum -a 256 -c SHA256SUMS)
```

The script refuses to replace an existing output directory. Archive prior artifacts first. For extra audio tests set `VOXSTEAD_TEST_AUDIO` and `VOXSTEAD_TEST_AUDIO_ES` to English and Spanish fixtures with the expected phrases, `VOXSTEAD_TEST_PHONE_AUDIO` to the two-voice fixture, `VOXSTEAD_TEST_TRANSLATION=1` and `VOXSTEAD_TEST_BUNDLE` to the absolute path to the staged app. Run `xcrun swift test` again. The basic suite skips tests that lack fixtures.

## Commercial distribution remains blocked

A release owner can build with `VOXSTEAD_EDITION=managed`, `VOXSTEAD_BUILD_CONFIGURATION=release` and `VOXSTEAD_SIGN_IDENTITY` set to a Developer ID Application identity. This disables the OSS ChatGPT plan path. After configuring a Keychain notary profile in `VOXSTEAD_NOTARY_PROFILE`, the explicit command `./script/package_dmg.sh --notarize-managed` signs the DMG, submits it to Apple, staples the ticket and checks Gatekeeper. See [Apple’s notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow). That path has not been exercised with production credentials.

Before accepting payments, verify a quarantined install and signed update on a clean Mac, Keychain continuity, microphone permissions and real calls with separate audio sources. Complete keyboard, VoiceOver and light appearance checks. Validate first-party accounts, hosted AI, metering, limits, renewals, cancellations, refunds and retention against the [managed service plan](../product/managed-edition.md). Local counts cannot authorize service or settle a bill.

## Upgrade and rollback

Back up the library from File before upgrading. Automatic replies require a new opt-in for the chosen provider. Restoring a backup turns off AI and tools. Before downgrading, export new sessions and keep a fresh backup. Older versions ignore the AI Off setting and may select a provider, so review their settings before recording.
