#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/ios/App/Voice"
cache="${VOICE_CACHE:-$HOME/Library/Caches/NutrientVoice}"
mkdir -p "$out" "$cache"
src="$cache/whisper.cpp"
commit=96ec4d9823e9d0211944172da35f9f29134af990
model=ggml-base.en-q5_1.bin
digest=4baf70dd0d7c4247ba2b81fafd9c01005ac77c2f9ef064e00dcf195d0e2fdd2f
check_model() {
  [[ -f "$1" ]] && [[ "$(shasum -a 256 "$1" | cut -d' ' -f1)" == "$digest" ]]
}
if ! check_model "$cache/$model"; then
  curl -fLSs --retry 3 "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/$model" -o "$cache/$model.tmp"
  check_model "$cache/$model.tmp" || { echo "Incorrect voice model checksum" >&2; exit 1; }
  mv "$cache/$model.tmp" "$cache/$model"
fi
check_model "$out/MealVoice.bin" || cp "$cache/$model" "$out/MealVoice.bin"
if [[ -d "$out/whisper.xcframework" && -f "$out/version" && "$(cat "$out/version")" == "$commit" ]]; then exit 0; fi
if [[ ! -d "$src" ]]; then
  git clone --depth 1 --branch v1.9.6 https://github.com/ggml-org/whisper.cpp.git "$src"
fi
[[ "$(git -C "$src" rev-parse HEAD)" == "$commit" && -z "$(git -C "$src" status --porcelain)" ]] || { echo "Expected clean pinned whisper.cpp source" >&2; exit 1; }
build=$(mktemp -d "$cache/build.XXXXXXXX")
trap 'rm -rf "$build"' EXIT
mkdir "$build/Headers"
cp "$src/include/whisper.h" "$src"/ggml/include/*.h "$build/Headers/"
cat > "$build/Headers/module.modulemap" <<'EOF'
module whisper {
  header "whisper.h"
  link framework "Accelerate"
  link "c++"
  export *
}
EOF
args=()
for sdk in iphonesimulator iphoneos; do
  dir="$build/$sdk"
  cmake -S "$src" -B "$dir" -DCMAKE_BUILD_TYPE=Release -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=17.0 -DCMAKE_OSX_SYSROOT="$sdk" -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DBUILD_SHARED_LIBS=OFF -DWHISPER_BUILD_EXAMPLES=OFF -DWHISPER_BUILD_TESTS=OFF \
    -DWHISPER_BUILD_SERVER=OFF -DGGML_METAL=OFF -DGGML_NATIVE=OFF -DGGML_OPENMP=OFF \
    -DGGML_BLAS=OFF -DGGML_ACCELERATE=ON -DGGML_CCACHE=OFF
  cmake --build "$dir" --target whisper --parallel 5
  xcrun libtool -static -o "$dir/libwhisper.a" "$dir/src/libwhisper.a" "$dir"/ggml/src/libggml*.a
  args+=(-library "$dir/libwhisper.a" -headers "$build/Headers")
done
xcodebuild -create-xcframework "${args[@]}" -output "$build/whisper.xcframework"
rm -rf "$out/whisper.xcframework"
mv "$build/whisper.xcframework" "$out/"
echo "$commit" > "$out/version"
