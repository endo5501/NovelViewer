#!/usr/bin/env bash
# Verifies the artifact produced by scripts/build_speech_macos.sh.
#
# Asserts the properties the macOS build must hold (spec
# speech-cpp-desktop-build): one arm64 dynamic library with ggml linked in,
# linking only against the OS, installed as @rpath/libspeech_cpp.dylib,
# exporting the C API and nothing else, with ggml's Metal shaders embedded and
# a minimum macOS no newer than the build's. Exits non-zero on any failure.
#
# Usage: scripts/test/verify_speech_macos.sh [dylib-path]
set -u

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DYLIB="${1:-$PROJECT_ROOT/macos/Frameworks/libspeech_cpp.dylib}"

# The minimum macOS scripts/build_speech_macos.sh builds for. Without it CMake
# takes the build host's version, and the app would not load the library on an
# older macOS.
DEPLOYMENT_TARGET="13.3"

# Every symbol SpeechCppNativeBindings looks up (design D5).
C_API_SYMBOLS=(
  speech_last_error
  speech_load_params_free
  speech_load_params_new
  speech_load_params_set_device
  speech_model_free
  speech_model_get_info
  speech_model_info_free
  speech_model_info_sample_rate
  speech_model_load
  speech_option_from_name
  speech_request_free
  speech_request_new
  speech_request_set_float
  speech_request_set_int
  speech_request_set_progress
  speech_request_set_string
  speech_request_set_text
  speech_status_name
  speech_synthesize
  speech_version
  speech_voice_add
)

pass=0
fail=0

ok() {
  pass=$((pass + 1))
  printf 'ok   - %s\n' "$1"
}

ng() {
  fail=$((fail + 1))
  printf 'FAIL - %s\n' "$1"
}

# check_eq <description> <expected> <actual>
check_eq() {
  if [ "$2" = "$3" ]; then ok "$1"; else ng "$1 (expected '$2', got '$3')"; fi
}

# check_match <description> <extended-regex> <text>
check_match() {
  local desc="$1" pattern="$2" text="$3"
  if printf '%s\n' "$text" | grep -qE "$pattern"; then ok "$desc"; else ng "$desc"; fi
}

# check_empty <description> <text> : passes when text is empty, else lists it.
check_empty() {
  if [ -z "$2" ]; then
    ok "$1"
  else
    ng "$1"
    printf '%s\n' "$2" | sed 's/^/       /'
  fi
}

plist_value() {
  plutil -extract "$2" raw -o - "$1" 2>/dev/null || true
}

# version_le <a> <b> : true when version a is at most version b.
version_le() {
  [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n 1)" = "$1" ]
}

printf 'Verifying: %s\n\n' "$DYLIB"

if [ ! -f "$DYLIB" ]; then
  ng "libspeech_cpp.dylib exists"
  printf '\n%d passed, %d failed\n' "$pass" "$fail"
  printf 'Hint: run scripts/build_speech_macos.sh first.\n'
  exit 1
fi
ok "libspeech_cpp.dylib exists"

check_eq "architecture is arm64 only" "arm64" "$(lipo -archs "$DYLIB" 2>/dev/null)"
check_match "binary is a dynamic library" 'DYLIB' "$(otool -hv "$DYLIB" 2>/dev/null)"

minos="$(otool -l "$DYLIB" 2>/dev/null | awk '/LC_BUILD_VERSION/{f=1} f&&/minos/{print $2; exit}')"
if [ -n "$minos" ] && version_le "$minos" "$DEPLOYMENT_TARGET"; then
  ok "minimum macOS $minos is at most $DEPLOYMENT_TARGET"
else
  ng "minimum macOS is at most $DEPLOYMENT_TARGET (got '${minos:-<none>}')"
fi

check_eq "install name is @rpath/libspeech_cpp.dylib" \
  "@rpath/libspeech_cpp.dylib" "$(otool -D "$DYLIB" 2>/dev/null | tail -n 1)"

# The first entry of otool -L for a dylib is its own install name.
foreign="$(otool -L "$DYLIB" 2>/dev/null | tail -n +2 | awk '{print $1}' |
  grep -vE '^(/System/Library/|/usr/lib/|@rpath/libspeech_cpp\.dylib$)' | grep -v '^$' || true)"
check_empty "depends only on the OS" "$foreign"

exported="$(nm -gU "$DYLIB" 2>/dev/null | awk '{print $3}')"
missing=""
for sym in "${C_API_SYMBOLS[@]}"; do
  printf '%s\n' "$exported" | grep -qx "_$sym" || missing="$missing $sym"
done
if [ -z "$missing" ]; then
  ok "all ${#C_API_SYMBOLS[@]} C API functions are exported"
else
  ng "all ${#C_API_SYMBOLS[@]} C API functions are exported (missing:$missing)"
fi

# Statically linked ggml must stay hidden: audio.cpp and qwen3-tts.cpp bring
# their own into the same process. The linker's Mach-O header symbol is the
# one tolerated exception.
extra="$(printf '%s\n' "$exported" | grep -vE '^(_speech_|__mh_dylib_header$)' | grep -v '^$' | head -20 || true)"
check_empty "exports nothing but the C API" "$extra"

# GGML_METAL_EMBED_LIBRARY compiles the shader source in as text; without it
# ggml looks for a default.metallib the app does not ship.
if strings -n 6 "$DYLIB" 2>/dev/null | grep -q '^kernel void '; then
  ok "Metal shader source is embedded"
else
  ng "Metal shader source is embedded"
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"

# A check that dies before reaching ok/ng leaves the summary reading "0 failed"
# while having verified nothing, so assert the count as well as the verdicts.
EXPECTED_CHECKS=9
if [ $((pass + fail)) -ne "$EXPECTED_CHECKS" ]; then
  printf 'FAIL - expected %d checks to run, but %d did\n' \
    "$EXPECTED_CHECKS" "$((pass + fail))"
  exit 1
fi

[ "$fail" -eq 0 ]
