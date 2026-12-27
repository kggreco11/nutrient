# English meal transcription benchmark

**Recommendation for KEV-27** — bundle `ggml-base.en-q5_1.bin` and condition the decoder with “My food diary. Meals, ingredients, serving sizes and quantities.” This fixed hint contains no diary or user data. Base costs about 26 MiB more than Tiny and handled noisy speech and mid-sentence corrections better in this sample.

## Measured results

Each row used the same 36 synthesized utterances and two controls. Six phrases cover repeated meals, portions, quantities, negation, corrections and dinner ingredients. macOS generated each in three voices (Samantha, Daniel, Karen) at 170 words per minute. Each clean sample has a copy with seeded white noise at 12 dB signal-to-noise ratio. Controls contain three seconds of silence or stationary noise alone.

| English Q5_1 | Model size | Clean WER | Noisy WER | Overall WER | Exact phrases | Key terms in order | Median time |
|---|---:|---:|---:|---:|---:|---:|---:|
| Tiny | 30.7 MiB | 8.2% | 22.0% | 15.1% | 17/36 | 19/36 | 312 ms |
| Base | 57.0 MiB | 8.2% | 12.6% | 10.4% | 19/36 | 27/36 | 473 ms |
| Tiny with hint | 30.7 MiB | 8.2% | 14.5% | 11.3% | 22/36 | 22/36 | 233 ms |
| Base with hint | 57.0 MiB | 2.5% | 6.3% | 4.4% | 27/36 | 30/36 | 386 ms |

A second pass of Base with the hint reproduced all 38 raw transcripts, including both control errors. Its median speech time was 374 ms. All six variants of the repeated-meal request with half the rice matched the normalized reference.

Word error rate (WER) counts insertions, deletions and substitutions per reference word. Scoring normalizes case, punctuation, selected numbers, units and yogurt spelling. The key-term metric checks ordered words and can miss meaning-changing errors such as “not” in place of “log.” Base with the hint preserved both egg counts and their correction in all six variants. It still misheard “no butter” as “no bother” in one clean recording. Keep transcript editing and the explicit meal confirmation step.

**Control failures** — with the hint, raw Base returned “You” on silence and “Sizzling.” on noise alone. Raw Tiny returned “You” and “Food diary.” Neither result should be sent to chat. A separate check of 20 ms audio frames found the ratio of 95th to 25th percentile RMS was 1.08 for steady noise and at least 2.58 for speech here. This is a limited check of a potential prefilter. Human voices and variable background sounds still need testing.

Each timing covers one fresh CPU-only whisper.cpp CLI process, model load and decode on an M1 Max with macOS 27.3. Concurrent build load varied. Controls are excluded from the speech table. These figures cannot predict iPhone performance. The hint was selected on the same small synthetic set. Recheck with independent consented speech and real microphones before treating these scores as field accuracy.

## Reproduce on macOS

Use a fresh temporary directory for each new fixture set. The benchmark contains no recorded user audio and writes no diary entries. With the voice build cache prepared by `scripts/prepare-voice.sh`, run the following in Bash from the repo root. The optional Tiny comparison below needs the additional [Q5_1 weights](https://huggingface.co/ggerganov/whisper.cpp/tree/main). The fixture generator alone needs only the three installed voices and Python 3.

```bash
set -e
cache="${VOICE_CACHE:-$HOME/Library/Caches/NutrientVoice}"
d="$(mktemp -d)"
python3 scripts/voice-benchmark.py "$d/clips"

cmake -S "$cache/whisper.cpp" -B "$d/build" -DCMAKE_BUILD_TYPE=Release \
  -DGGML_METAL=OFF -DWHISPER_BUILD_TESTS=OFF -DWHISPER_BUILD_SERVER=OFF -DBUILD_SHARED_LIBS=OFF
cmake --build "$d/build" --target whisper-cli -j 5
curl -fLSs https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-tiny.en-q5_1.bin -o "$d/tiny.bin"
echo "c77c5766f1cef09b6b7d47f21b546cbddd4157886b3b5d6d4f709e91e66c7c2b  $d/tiny.bin" | shasum -a 256 -c -
models=("$d/tiny.bin" "$cache/ggml-base.en-q5_1.bin")
for hint in '' 'My food diary. Meals, ingredients, serving sizes and quantities.'
do
  python3 scripts/voice-benchmark.py "$d/clips" --cli "$d/build/bin/whisper-cli" --models "${models[@]}" --prompt "$hint"
done
echo "$d/clips"
```

The output directory contains 16 kHz mono PCM WAV files, `manifest.json` with references and expected terms, and per-model JSON with raw transcripts, wall times and scores. Decoder settings are three threads, greedy sampling and non-speech token suppression on [whisper.cpp v1.9.6](https://github.com/ggml-org/whisper.cpp/tree/v1.9.6). The CLI measures decoding before app-specific rejection checks.
