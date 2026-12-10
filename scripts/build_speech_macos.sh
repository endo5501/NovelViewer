#!/bin/bash
set -euo pipefail

# Build speech.cpp for macOS (Metal) as macos/Frameworks/libspeech_cpp.dylib.
# Irodori-TTS v5 runs on it on the desktop (openspec change
# irodori-v5-speech-cpp, design D3; spec speech-cpp-desktop-build).
#
# The options follow upstream's release workflow for macOS: Metal (on by
# default on Apple) with the shader source compiled in, since the app ships no
# default.metallib, and GGML_NATIVE=OFF, which would otherwise tune the build
# to this Mac's CPU. ggml is linked statically and only the C API is exported,
# so it does not clash with the ggml of audio.cpp and qwen3-tts.cpp in the
# same process.
#
# The library is renamed from libspeech to libspeech_cpp, as on iOS, so it is
# not confused with other libraries. The build directory is build/speech-macos/,
# outside the submodule, so its working tree stays clean.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
SPEECH_DIR="$PROJECT_ROOT/third_party/speech.cpp"
BUILD_DIR="$PROJECT_ROOT/build/speech-macos"
FRAMEWORKS_DIR="$PROJECT_ROOT/macos/Frameworks"
DYLIB="$FRAMEWORKS_DIR/libspeech_cpp.dylib"

# Without it CMake takes the build host's macOS version, and the app would not
# load the library on an older one. scripts/test/verify_speech_macos.sh checks
# the same value.
DEPLOYMENT_TARGET="13.3"

NUM_CORES=$(sysctl -n hw.logicalcpu 2>/dev/null || echo 4)

if [ ! -f "$SPEECH_DIR/CMakeLists.txt" ] || [ ! -f "$SPEECH_DIR/ggml/CMakeLists.txt" ]; then
    echo "Error: speech.cpp or its ggml submodule is missing." >&2
    echo "Run: git submodule update --init --recursive third_party/speech.cpp" >&2
    exit 1
fi

echo "=== Configuring speech.cpp for macOS (Metal, embedded shaders) ==="
cmake -S "$SPEECH_DIR" -B "$BUILD_DIR" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$DEPLOYMENT_TARGET" \
    -DGGML_METAL_EMBED_LIBRARY=ON \
    -DGGML_NATIVE=OFF

echo "=== Building libspeech ==="
cmake --build "$BUILD_DIR" --config Release --target speech -j "$NUM_CORES"

echo "=== Copying to macos/Frameworks/libspeech_cpp.dylib ==="
mkdir -p "$FRAMEWORKS_DIR"
# Written beside the target and moved into place once its install name is
# set, so a failure leaves any existing dylib untouched.
STAGED="$BUILD_DIR/libspeech_cpp.dylib"
# libspeech.dylib is a symlink to the versioned file; -L copies the binary.
cp -L "$BUILD_DIR/libspeech.dylib" "$STAGED"
install_name_tool -id "@rpath/libspeech_cpp.dylib" "$STAGED"
mv "$STAGED" "$DYLIB"

echo "=== Done ==="
echo "Shared library: $DYLIB"
echo "The Runner embeds macos/Frameworks/*.dylib, so no Xcode changes are needed."
echo "Verify with: scripts/test/verify_speech_macos.sh"
