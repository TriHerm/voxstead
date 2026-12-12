#!/usr/bin/env bash
set -euo pipefail

version=v1.9.5
model_hash=60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe
local_speech="$HOME/Library/Application Support/Voxstead/Speech"
destination="$local_speech"
if [[ $# == 2 && $1 == --bundle ]]; then
  destination="$2"
elif [[ $# != 0 ]]; then
  echo "Usage: $0 [--bundle staging-directory]" >&2
  exit 2
fi
umask 077
mkdir -p "$destination"
stage="$(mktemp -d "$destination/.setup.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

verified() {
  [[ -f "$1" ]] && [[ "$(shasum -a 256 < "$1" | cut -d' ' -f1)" == "$2" ]]
}

# Never sign a previously installed executable. Compile from pinned source for each release.
if [[ $# != 0 || ! -x "$destination/whisper-cli-$version" ]]; then
  command -v cmake >/dev/null || { echo 'Install CMake to build the speech helper.' >&2; exit 1; }
  git clone --quiet --depth 1 --branch "$version" https://github.com/ggml-org/whisper.cpp.git "$stage/source"
  [[ "$(git -C "$stage/source" rev-parse HEAD)" == d1be6fde11ac6e0407606b4e42fe72d34add8037 ]]
  cmake -S "$stage/source" -B "$stage/build" -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DBUILD_SHARED_LIBS=OFF -DGGML_METAL=OFF -DGGML_NATIVE=OFF -DGGML_OPENMP=OFF -DWHISPER_BUILD_TESTS=OFF
  cmake --build "$stage/build" --target whisper-cli --parallel 6
  if [[ $# != 0 ]]; then
    cp "$stage/source/LICENSE" "$destination/whisper.cpp.txt"
    curl -fsSL --retry 3 https://raw.githubusercontent.com/openai/whisper/main/LICENSE -o "$stage/model-license"
    verified "$stage/model-license" b5d65a59060e68c4ff940e1eddfa6f94b2d68fdf58ed7f4dd57721c997e35e9d
    mv "$stage/model-license" "$destination/Whisper.txt"
  fi
  mv "$stage/build/bin/whisper-cli" "$destination/whisper-cli-$version"
fi

if ! verified "$destination/ggml-base.bin" "$model_hash"; then
  if verified "$local_speech/ggml-base.bin" "$model_hash"; then
    cp "$local_speech/ggml-base.bin" "$stage/ggml-base.bin"
  else
    curl --fail --silent --show-error --location --retry 3 \
      https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.bin \
      -o "$stage/ggml-base.bin"
  fi
  verified "$stage/ggml-base.bin" "$model_hash" || { echo 'Whisper model checksum mismatch.' >&2; exit 1; }
  mv "$stage/ggml-base.bin" "$destination/ggml-base.bin"
fi

if [[ $# != 0 ]]; then
  "$destination/whisper-cli-$version" -m "$destination/ggml-base.bin" -l auto \
    -f "$stage/source/samples/jfk.wav" -nt -np | grep -iq 'your country'
fi
printf 'Multilingual dictation is ready.\n'
