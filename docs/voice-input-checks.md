# KEV-27 · Voice logging

## User flow

[Home screen alternatives](../design/kev-27/home-options.png) · [Voice flow with simulated meal data](../design/kev-27/voice-flow.png)

Tap the waveform on Today to open chat and request microphone permission. Hold it for Log food, Scan barcode or Speak. In chat the mic takes the place of the inactive send button. Recording replaces the text field with a cancel control, elapsed time, audio levels, Review and a send arrow. Review returns editable text. When a typed draft exists, speech appends to it for review. The 30-second limit also routes to review. Cancel and interruption discard the recording.

The native long-press menu follows iOS placement and styling. The design comparison illustrates its contents. The proposal still needs explicit confirmation before a diary write.

## Build and reproduce

Run `scripts/prepare-voice.sh` once per clean checkout on an Apple silicon Mac with Xcode and CMake. This downloads the [quantized English weights](https://huggingface.co/ggerganov/whisper.cpp) and builds the [pinned whisper.cpp source](https://github.com/ggml-org/whisper.cpp/tree/96ec4d9823e9d0211944172da35f9f29134af990). The script verifies the model SHA-256 and source commit. The cache defaults to `~/Library/Caches/NutrientVoice`. The generated XCFramework and model live under ignored `ios/App/Voice`. Both licenses ship in VoiceLicenses.txt. No credentials or model downloads are needed at runtime for recognition.

Run `scripts/test-voice.sh BOOTED_SIMULATOR_UDID` against an isolated simulator. It synthesizes speech locally with macOS voices. For the full run pass a scratch fixture directory and `--all` after the UDID. The test target compiles the actual iOS recognizer and diary store with an isolated backend double. Use [the comparison benchmark](voice-benchmark.md) to reproduce model selection.

## Results

- Xcode 26.3 built the iOS Simulator target and unsigned arm64 iPhone Release target. The unpacked Release app measured about 69 MiB including the 57 MiB model.
- A 36-clip Simulator pass using the native adapter produced 14 normalized word errors across 318 reference words, with 27 exact phrases and 30 preserving the selected terms in order. Median decode time including model initialization was 0.94 seconds on the Mac, ranging from 0.92 to 0.99 seconds. Synthetic samples are a regression set, not a field accuracy estimate.
- Silence and constant noise were rejected. Clean, noisy and 48 kHz repeat-meal recordings decoded correctly. The isolated test timed out the first chat attempt, retried, rejected a duplicate retry, checked the proposal before confirmation and reopened the saved test diary to verify one entry. Separate JS checks exercised the shared agent with mocked model responses.
- The iPhone SE and iPhone 17 Pro simulators were used for UI inspection, including light and dark views, large accessibility text, cancellation and an editable transcript. The recording fixtures supply synthetic audio. The physical microphone, actual long-press interaction, VoiceOver, real speech accuracy, energy use, interruptions and the deployed chat service still require device validation.

## Device trial

Use an isolated test diary. Try a denied permission, a call interruption, cancellation during recording and transcription, and an existing typed draft. Confirm each leaves unsent content safe. Compare a short request and a 30-second request in a quiet room and in a kitchen. Try “I ate that meal again, but this time I had half the rice” and “two eggs, actually three.” Check quantities, clarify an ambiguous meal and verify the persisted entry count after confirmation and relaunch. Record device model, iOS version, latency and memory pressure. Keep microphone audio private.

## Architecture

AVAudioEngine supplies a bounded in-memory mono recording. The recorder draws a short level history from the same samples. An energy check rejects silence and steady noise. AVAudioConverter resamples to 16 kHz. A serial Swift actor runs the quantized Whisper Base English model with three CPU threads and Accelerate, then frees the context. Cancellation interrupts decoding and suppresses late delivery. The fixed vocabulary hint contains no diary data.

Review edits the text locally. Send enters the same NutrientStore.send path as typing. The existing hosted chat service receives the message and its usual meal context, never the waveform. It may incur the existing model provider's usage charges. The speech feature introduces no hosted inference, metered transcription, new service or background listener. The user confirms the meal proposal before local persistence.
