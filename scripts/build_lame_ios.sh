#!/bin/bash
set -euo pipefail

# Build the LAME wrapper (third_party/lame_enc_ffi) for iOS (device and
# simulator, both arm64) as ios/Frameworks/lame_enc_ffi.xcframework. iOS uses
# its MP3 decoder to turn MP3 reference voices into WAVE for speech.cpp (spec
# lame-ios-build; openspec change irodori-mp3-reference-conversion, design D6).
#
# - The same CMakeLists.txt as the desktop builds, cross-compiled with
#   CMAKE_SYSTEM_NAME=iOS. configMac.h fits arm64 iOS as it is.
# - Symbols are hidden by default, so only the LAME_ENC_API functions are
#   exported and the statically linked LAME and mpglib stay private. The
#   desktop builds are left as they are.
#
# The build directory is build/lame-ios/, outside the submodule, so the LAME
# working tree stays clean. The output is not tracked by Git; keep it in
# ios/Frameworks/ for an app build that offers MP3 reference voices.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
LAME_DIR="$PROJECT_ROOT/third_party/lame"
LAME_FFI_DIR="$PROJECT_ROOT/third_party/lame_enc_ffi"
WORK_DIR="$PROJECT_ROOT/build/lame-ios"
XCFRAMEWORK="$PROJECT_ROOT/ios/Frameworks/lame_enc_ffi.xcframework"

# Written into each framework's Info.plist as MinimumOSVersion too. It matches
# the Runner's IPHONEOS_DEPLOYMENT_TARGET, which the framework must not exceed.
DEPLOYMENT_TARGET="15.0"

NUM_CORES=$(sysctl -n hw.logicalcpu 2>/dev/null || echo 4)

if [ ! -f "$LAME_DIR/libmp3lame/lame.c" ]; then
    echo "Error: the LAME submodule is missing." >&2
    echo "Run: git submodule update --init third_party/lame" >&2
    exit 1
fi

# build_sdk <sdk> : configure and build the wrapper's shared library for one
# SDK.
build_sdk() {
    local sdk="$1"
    local build_dir="$WORK_DIR/$sdk"

    echo "=== Configuring lame_enc_ffi for $sdk ==="
    cmake -S "$LAME_FFI_DIR" -B "$build_dir" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_SYSTEM_NAME=iOS \
        -DCMAKE_OSX_SYSROOT="$sdk" \
        -DCMAKE_OSX_ARCHITECTURES=arm64 \
        -DCMAKE_OSX_DEPLOYMENT_TARGET="$DEPLOYMENT_TARGET" \
        -DCMAKE_C_VISIBILITY_PRESET=hidden

    echo "=== Building lame_enc_ffi for $sdk ==="
    cmake --build "$build_dir" --config Release --target lame_enc_ffi -j "$NUM_CORES"
}

# framework_path <sdk> : where make_framework assembles that SDK's framework.
framework_path() {
    echo "$WORK_DIR/framework-$1/lame_enc_ffi.framework"
}

# make_framework <sdk> <supported-platform> : wrap one SDK's dylib as a flat
# iOS framework (binary + Info.plist) at framework_path.
#
# Called directly, never inside $(...): bash drops errexit in command
# substitutions (and macOS's bash 3.2 has no inherit_errexit), so a failing
# step there would go unnoticed.
make_framework() {
    local sdk="$1" platform="$2"
    local build_dir="$WORK_DIR/$sdk"
    local framework
    framework="$(framework_path "$sdk")"

    rm -rf "$framework"
    mkdir -p "$framework"
    cp -L "$build_dir/liblame_enc_ffi.dylib" "$framework/lame_enc_ffi"
    # Dart opens "lame_enc_ffi.framework/lame_enc_ffi", resolved through the
    # Runner's @executable_path/Frameworks rpath.
    install_name_tool -id "@rpath/lame_enc_ffi.framework/lame_enc_ffi" "$framework/lame_enc_ffi"

    cat > "$framework/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>lame_enc_ffi</string>
    <key>CFBundleIdentifier</key>
    <string>com.endo5501.novelViewer.lame-enc-ffi</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>lame_enc_ffi</string>
    <key>CFBundlePackageType</key>
    <string>FMWK</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>$platform</string>
    </array>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>MinimumOSVersion</key>
    <string>$DEPLOYMENT_TARGET</string>
</dict>
</plist>
PLIST
}

build_sdk iphoneos
build_sdk iphonesimulator

echo "=== Assembling lame_enc_ffi.xcframework ==="
make_framework iphoneos iPhoneOS
make_framework iphonesimulator iPhoneSimulator

# Assembled beside the build and moved into place only once complete, so a
# failure anywhere above leaves the existing xcframework untouched, and no
# slice from an earlier run survives the replacement.
STAGED="$WORK_DIR/staged/lame_enc_ffi.xcframework"
rm -rf "$WORK_DIR/staged"
xcodebuild -create-xcframework \
    -framework "$(framework_path iphoneos)" \
    -framework "$(framework_path iphonesimulator)" \
    -output "$STAGED"

mkdir -p "$(dirname "$XCFRAMEWORK")"
rm -rf "$XCFRAMEWORK"
mv "$STAGED" "$XCFRAMEWORK"

echo "=== Done ==="
echo "xcframework: $XCFRAMEWORK"
echo ""
echo "The Runner target's 'Embed Native Frameworks' phase copies and signs the"
echo "matching slice into the .app, so no Xcode changes are needed."
echo "Verify with: scripts/test/verify_lame_ios.sh"
