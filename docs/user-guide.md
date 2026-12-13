# Voxstead user guide

## First use

On a fresh workspace, the guide offers a bilingual example, phone call setup, meeting setup and dictation setup. The example runs on-device with built-in responses for Explain, Catch me up, What should I say?, and Debrief. Dictation setup covers recognition language and clipboard behavior. Voxstead requests microphone access when you start an audio check or recording.

Use **Getting started** in the sidebar or **Help → Voxstead getting started** to replay the guide. You can go back or skip; unfinished progress resumes after relaunch, while skipped guides stay dismissed. Existing libraries are not interrupted by an automatic tour. The first dictation launched from the guide includes contextual Stop/copy/paste instructions.

## A simpler workspace

![Voxstead Home with meeting, phone call and dictation controls](screenshots/workspace.jpg)

**Home** offers phone calls, meetings, practice, dictation, and recent sessions. Choose **Phone call** for one-on-one captions and brief replies, or **Start a meeting** to track decisions and tasks. Both support a microphone and optional Mac audio. The sidebar keeps those tools, **Ask your meetings**, **Action items**, and **Coach** in the workspace window. Use **⌘1** to return to Home, or **⌘[** and **⌘]** to move through your navigation history. Returning to a session restores its last open tab for the current launch. Filter the library by folder or session type, or search titles and transcripts. Use the folder menu to create a folder, then move a session from its context menu. **Settings → General** explains local recording and optional AI. Select a default provider there to keep it across launches. Choose **Off** to stop new AI requests while keeping your connections and local library. Deleting the selected provider leaves AI off. Switching providers pauses automatic replies, debriefs, coaching and any configured dictation transformations. Review these under call setup, Recording, Coach and Personalize before enabling them again.

This build is the open-source, bring-your-own-AI edition. A managed subscription for simpler setup and built-in AI is planned, but there is no billing or hosted AI service in this build. See the [managed edition plan](product/managed-edition.md).

## Run locally

Voxstead requires macOS 26 or later, a Mac that supports Apple SpeechTranscriber for live transcription, and Xcode with Swift 6.2 or later.

```bash
./script/build_and_run.sh
```

The script builds and opens `dist/Voxstead.app` with a local ad hoc signature. Use `--build-only` to package the bundle without opening it. Quit a running workspace copy before rebuilding so it can finish the capture and save. From Codex, use **Run**. For an offline dictation bundle, build with `VOXSTEAD_BUILD_CONFIGURATION=release ./script/build_and_run.sh --build-only`. The build machine needs CMake and internet access. See the [preview checks](qa/release-0.5.0.md). If upgrading from the Cluinn OSS preview, Voxstead copies the old library once and continues to use the existing Keychain entries.

## Dictation

- Hold **Control–Option–D** while speaking, then release. Voxstead saves the result and copies it to the clipboard by default. To write into the original field, enable **Insert dictated text at the cursor** under **Settings → Recording** and grant Accessibility access. If the field changed or doesn't support insertion, the text goes to the clipboard.
- Under **Settings → Recording → Microphone**, choose **System default** or an available input. Voxstead remembers the choice for dictation and meetings without changing the macOS input. You can also choose the input in **Start meeting** or while the meeting is paused.
- The 0.5.0 preview includes **Automatic (Whisper)** and a verified multilingual model of about 148 MB. No separate installation is needed for dictation. For a development build without the bundled engine, choose a specific language or run `./script/setup_dictation.sh` once with CMake installed. Whisper detects the dominant spoken language per dictation or imported audio file. Under **Settings → Recording**, you can also select an explicit language from those available to Apple's on-device recognizer. Live meetings use the separately selected language.
- Under **Settings → Personalize**, set an optional output language or add writing instructions for individual apps. Those options send dictated text to the selected provider. Voxstead preserves the original transcript alongside the processed output. Add names and technical terms to **Speech dictionary** to help Apple’s on-device recognizer.
- Use **⌘⇧I** to transcribe an audio file. In the **New session** menu, **Add transcript** can also bring existing text into a dictation or meeting.

## Phone calls on speaker

1. Choose **Home → Phone call** and select the spoken language. Under **Call audio**, choose **Microphone only** for a phone on speaker near your Mac. For a call on the Mac, select the app playing the call or **Microphone + all Mac audio**. **Check audio** previews the selected inputs.
2. Under **Caller and preparation notes**, optionally add the caller’s name and notes such as goals, dates, codes, and limits. These notes are pinned above the live captions. Replies default to English with an optional meaning in Spanish.
3. Choose **Start listening**. With Mac audio, the microphone is labeled **You** and the app audio is labeled **Caller**. With microphone-only audio, say a few words and choose **That’s me** beside your line. That mode uses a local model that downloads the first time. After a pause, mark your voice again in microphone-only mode.
4. Use **What should I say?** or **⌘⌥3** for up to two short sentences. **Clarify** gives you a question to ask aloud and **Simpler** rephrases a suggested answer. Enable **Suggest replies automatically** in setup if you want Voxstead to send speech excerpts without a button press. It starts off in this preview, including after an upgrade. Your choice is remembered for the selected connection. The live **Auto replies** switch controls the current call. A completed reply stays visible while you speak. Choose **Give me a moment** in the reply menu or press **⌘⌥4** for a phrase you can use immediately, even while the provider is working.
5. **End & recap** finishes the transcript and opens a recap with agreements, dates, open requirements, and next steps. Choose **End without recap** from the arrow to save the call for later.

The Mac transcribes audio and estimates who spoke from the selected microphone. Similar or overlapping voices can be ambiguous. To correct a label, right-click the line where you spoke and choose **Mark this voice as mine**. The transcript is saved in your library. Suggestions send recent text and your preparation notes to your selected AI provider. Generating a recap sends the finished transcript.

With a phone on speaker, **Check audio** also prepares on-device voice separation in the background. With Mac audio, set **Mac audio language** separately from **Microphone language** when you and the caller use different languages. Each input uses its selected language until you change it. Under preparation notes, **Preparation profiles** lets you save and reapply goals, known details, and limits for recurring calls or meetings.

## Speaking across languages

In meeting or call setup, **Say my reply in** sets the language of AI suggestions. Choose **English** to practice answering in English even when someone speaks another language. Enable reply meanings and choose your own language to see what the suggested sentence means.

During a call, open **Phrases** (the book button). Under **Phrase my thought**, type what you want to say in any language, choose your reply language, and select **Phrase it with** your provider. The reply appears under the transcript. This action uses your draft as its context and is available before anyone speaks.

The same book button has four offline phrases for asking someone to repeat, slow down, give an example, or give you time to think. Choose from English, Spanish, French, Portuguese and German for the phrase and its meaning. To rehearse before a call, open **Home → Try an example → Practice a phrase** and choose **Listen slowly**.

When the provider returns multiple tones, use the picker above the phrase to switch between them. **Copy phrase** and **Simpler** use the selected wording. The first valid phrase can appear while a streaming provider prepares its translation and alternatives. **Settings → Personalize → Live replies** lets you turn alternatives off or open **Reply style memory**. Enable it to use a preferred tone, add up to three examples you wrote, or let Voxstead learn tone from phrases you copy. The app stores the memory locally and sends its style preferences to the provider for live suggestions while enabled. You can edit the examples or forget learned tones there.

## Live meetings

1. Choose **Start a meeting** and select the microphone, all Mac audio, or a running app alongside the microphone. For a browser call, choose the browser playing it. Voxstead captures the selected audio locally and does not send a bot to the call. macOS can request microphone and Screen & System Audio Recording access. Use **Check audio** for a temporary preview of what Voxstead hears. Under **Language**, choose the language people will speak and add any specific names or terms. Turn on **Translate live captions** to choose the output language. Prepare the Apple language assets there when prompted.
   With **Auto replies** enabled, English and Spanish questions and direct requests can trigger replies before punctuation appears. Longer finalized turns from Mac audio can also trigger a check for a useful reply. In microphone-only meetings, questions from either speaker can trigger a reply. With **Follow speech** on, the main transcript keeps incoming words in view. Suggestions appear below the live transcript and use your selected provider. You can switch them off during the meeting.

2. **Preparation notes** lets you write goals and ask for an opening line, a question, and a next step before recording. In the live panel, **Explain** uses your preferred language, **Catch me up** starts with the finalized transcript and remembers its place for later recaps in the meeting language. **Recap from start** revisits the whole transcript. **What should I say?** uses recent speech, relevant earlier excerpts and the latest recap when available to suggest one short phrase in the language of the conversation. **Language support** can show its meaning below, and **Copy phrase** copies the phrase on its own. The live caption switch translates supported speech on-device from the recognized text, including previews of speech that is still in progress. You can change the caption language in the transcript header. Use **Window options** in the live panel to pin it above other windows or use the compact meeting layout. Use **⌘⇧L** in Voxstead to reopen the live panel.

   Click the timestamp under the quick actions to open the latest part of the transcript covered by the saved recap.

   A live suggestion can run while a recap or another question is in progress. A manual suggestion replaces an automatic request. Voxstead waits up to four seconds for the first phrase. Once a streaming provider sends a complete phrase, you can copy it immediately while Voxstead waits up to eight seconds total for its meaning and other tones.

   If the conversation changes language, pause the meeting, pick the new **Spoken language**, and resume. The new setting applies to the rest of the recording.
3. **Scan now** checks the recent transcript for useful follow-up cards, such as unresolved questions. Optional automatic scans check new transcript text about every 45 seconds while the meeting is recording. Mark a card resolved or dismiss it from its menu. Under Debrief, the card history links to the supporting transcript. Asking and scanning send excerpts to the selected provider.
4. After ending, open **Debrief** for a summary, decisions, notes, and an editable action-item checklist. Choose a General, Follow-up or Interview template. Regenerating refreshes pending AI suggestions and keeps tasks you edited or completed. **Prepare follow-up** brings the decisions and open actions you choose into editable preparation notes for another meeting. **Action items** shows pending tasks across meetings. **Coach** reviews the communication habit you set and offers language to try when it can ground the suggestion in a microphone transcript passage. Automatic post-meeting debriefs and coaching are opt-in.
5. **Ask your meetings** searches saved transcripts and notes and sends excerpts from up to eight relevant meetings to the selected provider. Scope a question to a folder or jump to an excerpt from the sources below an answer.

The transcript identifies microphone and Mac audio separately. Remote participants share the Mac audio channel. Use a transcript row’s context menu to label its speaker manually. Audio is processed on the device and is not retained in the library. Automatic dictation uses temporary recordings that are deleted after processing. The library lives at `~/Library/Application Support/Voxstead/library.json`. **File → Back Up Library…** exports a JSON snapshot. **Restore Library Backup…** reviews and replaces the workspace from a snapshot, and keeps the previous file in **Library Recovery**. Restoring starts with AI and tools off. Review the restored providers and tool commands in Settings before using them. New or changed destinations may require new credentials. Deleting a meeting also deletes saved cross-meeting answers that used it. Quit waits for active capture to finish and for pending changes to save.

## Providers and MCP

**Settings → General → Usage on this Mac** offers optional counters for the selected connection. They count completed responses, including connection tests and individual steps of tool calls. The totals include input and output tokens only when the provider reports both. Streaming responses may omit them. The counter excludes interrupted requests, which providers may still bill. For actual charges use the provider’s account page. Counts are local, separate from library backups and reset each calendar month. Turn the counter off to clear it.

**Settings → General → Support** lets you review and copy a short report with app and macOS versions, permission status, input type, speech availability, hotkey status and provider type. It excludes transcripts, account details, endpoints, keys and device names.

Add profiles in **Settings → AI providers**. Enter your API key when required, then use **Browse available models** to search the provider’s catalog. You can also enter a model ID manually; base URLs are under **Advanced**. Catalog availability does not guarantee chat/tool compatibility, so **Test connection** sends a short test prompt. Supported profiles include OpenAI, Anthropic, Google Gemini, OpenRouter, Ollama, and other Chat Completions-compatible endpoints.

For an installed model on a local Ollama connection, use **Prepare reply model** before a meeting or call. **Check audio** also starts preparation in the background. Ollama receives the model ID and a request to keep it loaded for five minutes. In the Ollama provider settings, **Reduce reasoning for live replies** can shorten the wait for models that support it. Other AI actions continue to use the model’s default reasoning.

Under **Settings → Tools**, add a **Local process (stdio)** using an absolute executable path and one argument per line, or **Streamable HTTP** using a full server URL and an optional bearer token. Local processes run with your permissions. **Test connection** shows the advertised tools.

Enable the server and select **Use MCP** in a session or the live panel. When the model requests a tool, Voxstead shows the server, tool, and arguments and asks for approval. The selected model receives the textual or structured result. Keys and credentials are stored in Keychain. HTTPS is used for remote endpoints and HTTP is allowed for localhost. MCP supports tool calls over POST and bearer authentication. Interactive OAuth is outside this version.

## Development

```bash
xcrun swift test
```

Use full Xcode with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` if the standalone Command Line Tools SDK lacks SwiftUI macros. The tests use Python 3 for local test servers.

### Measure live reply timing

Quit Voxstead, then run the workspace build from the repository root with timing enabled.

```bash
VOXSTEAD_LOG_REPLY_TIMING=1 ./dist/Voxstead.app/Contents/MacOS/Voxstead
```

In a second terminal, read the local macOS log while testing meeting or call replies.

```bash
log stream --style compact --predicate 'subsystem == "labs.triherm.voxstead" AND category == "LiveReplyTiming"'
```

Each started job reports milliseconds spent scheduling the reply, preparing the request, and waiting for the first readable sentence. Manual suggestions measure from request entry. Automatic suggestions report timing from a recognized transcript update when available. The `estimated_audio_end_to_reply_ms` field uses the audio buffer clock and the recognized turn's end time when available. It estimates the time to a sentence ready for display. Screen rendering and input-device delay need separate measurement. `timed_out` reports an expired request. Check `time_to_reply_ms` to see whether a complete phrase arrived before alternatives or a translation timed out. The log records timings, mode, and outcome without speech, reply text, or credentials.

For a real-call check, sample English and Spanish from a browser and a native calling app. Try withdrawing a question and speaking over a slow reply. Compare model cold and warm runs, and one phrase against alternative tones. Count lost turns alongside timed replies. Use the share of expected turns that got a useful phrase within 2.5 seconds and note any incorrect names, numbers, or commitments.

[Product research notes](analysis-cluinn.md) · [MIT license](../LICENSE)


### Use your ChatGPT plan (local OSS preview)

Open **Settings → AI providers → Continue with ChatGPT**. Sign in in your browser, review OpenAI's plan-usage permission, choose an available model, and select **Use this connection**. Your credentials stay in macOS Keychain. No API key is required for this connection. You can add another account/workspace as a separate connection.

AI calls use the selected account's allowance or applicable credits; **Manage usage** opens ChatGPT's controls. Voxstead does not automatically switch to API billing when a limit is reached. This does not import ChatGPT conversations or purchase a Voxstead subscription. Disconnect from the connection's settings; if remote revocation cannot be confirmed, also disconnect in ChatGPT settings.

This integration is for the local OSS edition. Sign-in, model discovery, persistence and a short response were verified with one eligible account. Other account types, live revocation and quota exhaustion still require acceptance testing. Paid/hosted distribution requires a separate commercial integration process; see [the business model](product/managed-edition.md). Managed builds must disable `VoxsteadAllowsChatGPTPlan` until that integration is approved and configured.
