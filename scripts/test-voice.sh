#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
device=${1:?Pass a booted isolated simulator UDID}
tmp=$(mktemp -d /tmp/nutrient-voice-tests.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
clips=${2:-$tmp/clips}
if [[ ! -f "$clips/manifest.json" ]]; then python3 scripts/voice-benchmark.py "$clips"; fi
cp "$clips"/{silence,noise-only,Samantha-repeat-clean,Daniel-repeat-noise}.wav "$tmp/"
afconvert -f WAVE -d LEI16@48000 "$tmp/Samantha-repeat-clean.wav" "$tmp/repeat-48k.wav"
lib="$PWD/ios/App/Voice/whisper.xcframework/ios-arm64-simulator"
xcrun --sdk iphonesimulator swiftc -parse-as-library -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
  -target arm64-apple-ios17.0-simulator -I "$lib/Headers" "$lib/libwhisper.a" \
  ios/App/App/Native{Models,Capture}.swift tests/NativeVoiceChecks.swift -o "$tmp/check"
suite=()
if [[ "${3:-}" == "--all" ]]; then suite+=("$clips"); fi
xcrun simctl spawn "$device" "$tmp/check" "$tmp" "$PWD/ios/App/Voice/MealVoice.bin" "$PWD/ios/App/App/NativeSeed.json" "$tmp" ${suite[@]+"${suite[@]}"}
