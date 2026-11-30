# Voxstead 0.4.0 release checks

This release covers the macOS Apple Silicon app distributed through GitHub and Homebrew. The bundle uses an ad hoc signature, as in 0.3.18. macOS 26 remains the minimum version.

## Candidate checks

| Check | Evidence |
| --- | --- |
| Live reply regressions | The transport suite verifies that live suggestions run alongside other requests, discard superseded turns, and release the action after a timeout. It also verifies streaming, alternative tones, style memory, and fallback for Ollama servers that reject the optional reasoning setting. A paired audio regression checks that near-synchronous copies of the caller's words picked up by the microphone do not cancel a suggestion, while a new spoken reply still cancels it. |
| Audio and language | Run Swift Testing with the English and Spanish speech fixtures, the two-voice fixture, and the translation flag. On macOS 27.2.1, the selected-microphone check verified that the built-in input delivered audio without changing the system default Bluetooth input. |
| Library compatibility | Run the legacy decode and background writer tests. Before trying the candidate against an existing workspace, back up the library. Check that sessions, preferences, and the selected AI provider still appear after relaunch. |
| Live audio | Exercise an English question and a Spanish question over system audio. Pause and change the Mac audio language between runs. Confirm the intended reply and confirm that a withdrawn question cannot save a later reply. |
| Distribution | Build in release configuration and verify the ad hoc signature and arm64 executable. Mount the DMG read-only, check the bundle version, and launch the packaged app. Verify the SHA-256 against the exact uploaded DMG before updating Homebrew. |

The optional live timing log is described in the [user guide](../user-guide.md#measure-live-reply-timing). For a pilot, count expected turns that produce no suggestion alongside the measured replies. The target is a useful first phrase within 2.5 seconds in 95 percent of eligible turns.

## Compatibility and rollback

The library and credential identifiers stay the same. New reply options, style memory, and preparation profiles use optional keys in the library. A backup preserves them if the user reopens the library in an older build and that build saves the document.

If first launch, capture, library persistence, or upgrades regress, restore the [0.3.18 DMG](https://github.com/TriHerm/voxstead/releases/tag/v0.3.18) and use the pre-upgrade backup if the library needs recovery. Verify Home, library access, microphone capture, and the desired provider after reverting. For a distribution regression, restore the 0.3.18 Homebrew cask metadata and move the GitHub latest marker back to 0.3.18 while preparing the fix.
