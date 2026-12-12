#!/usr/bin/env bash
# Verifies scripts/measure_ios.sh clears what an interrupted `flutter drive`
# leaves behind, and hands flutter drive a profile run that keeps the app
# (openspec change ios-measurement-separate-app, design D6).
#
# Copies the script into a throwaway project with a stub `fvm` first on PATH,
# so no build happens and the real checkout is never touched. The stub records
# its arguments, one per line.
#
# Usage: scripts/test/measure_ios_test.sh [path-to-measure_ios.sh]
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MEASURE="${1:-$(dirname "$SCRIPT_DIR")/measure_ios.sh}"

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

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/bin"
cat >"$WORK/bin/fvm" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$FVM_ARGS"
printf '%s\n' "$PWD" >"$FVM_PWD"
SH
chmod +x "$WORK/bin/fvm"

# A fresh fake project with the leftovers of an interrupted drive run.
setup_project() {
  PROJ="$WORK/proj"
  rm -rf "$PROJ"
  mkdir -p "$PROJ/scripts" "$PROJ/ios/Flutter" \
    "$PROJ/build/ios/iphoneos/Runner.app" "$PROJ/build/ios/Profile-iphoneos/Runner.app"
  if [ -f "$MEASURE" ]; then
    cp "$MEASURE" "$PROJ/scripts/measure_ios.sh"
  fi
  cat >"$PROJ/ios/Flutter/Generated.xcconfig" <<'XC'
// This is a generated file; do not edit or check into version control.
FLUTTER_ROOT=/fvm/stable
CONFIGURATION_BUILD_DIR=/proj/build/ios/iphoneos
FLUTTER_TARGET=integration_test/x.dart
XC
  rm -f "$WORK/args" "$WORK/pwd"
}

run() {
  FVM_ARGS="$WORK/args" FVM_PWD="$WORK/pwd" PATH="$WORK/bin:$PATH" \
    bash "$PROJ/scripts/measure_ios.sh" "$@" >"$WORK/out" 2>"$WORK/err"
}

# --- a measurement run -------------------------------------------------------
setup_project
run integration_test/speech_cpp_ios_test.dart -d UDID-1 --dart-define=SPEECH_CPP_VARIANT=q4_k
status=$?
[ "$status" -eq 0 ] && ok "a run succeeds" || ng "a run succeeds (exit $status)"

if grep -q '^CONFIGURATION_BUILD_DIR=' "$PROJ/ios/Flutter/Generated.xcconfig" 2>/dev/null; then
  ng "removes CONFIGURATION_BUILD_DIR from Generated.xcconfig"
else
  ok "removes CONFIGURATION_BUILD_DIR from Generated.xcconfig"
fi
if grep -qx 'FLUTTER_ROOT=/fvm/stable' "$PROJ/ios/Flutter/Generated.xcconfig" 2>/dev/null &&
  grep -qx 'FLUTTER_TARGET=integration_test/x.dart' "$PROJ/ios/Flutter/Generated.xcconfig"; then
  ok "keeps the other lines of Generated.xcconfig"
else
  ng "keeps the other lines of Generated.xcconfig"
fi
[ ! -e "$PROJ/build/ios/iphoneos/Runner.app" ] &&
  ok "removes build/ios/iphoneos/Runner.app" ||
  ng "removes build/ios/iphoneos/Runner.app"
[ -d "$PROJ/build/ios/Profile-iphoneos/Runner.app" ] &&
  ok "leaves the rest of build/ alone" ||
  ng "leaves the rest of build/ alone"

expected="flutter
drive
--profile
--keep-app-running
--driver=test_driver/integration_test.dart
--target=integration_test/speech_cpp_ios_test.dart
-d
UDID-1
--dart-define=SPEECH_CPP_VARIANT=q4_k"
if [ "$(cat "$WORK/args" 2>/dev/null)" = "$expected" ]; then
  ok "runs a profile drive that keeps the app, with the remaining arguments"
else
  ng "runs a profile drive that keeps the app, with the remaining arguments"
  printf '  got:\n%s\n' "$(cat "$WORK/args" 2>/dev/null)"
fi
[ "$(cat "$WORK/pwd" 2>/dev/null)" = "$(cd "$PROJ" && pwd -P)" ] ||
  [ "$(cat "$WORK/pwd" 2>/dev/null)" = "$PROJ" ] &&
  ok "runs from the project root" || ng "runs from the project root"

# --- a project with nothing to clean ----------------------------------------
setup_project
rm -rf "$PROJ/build" "$PROJ/ios/Flutter/Generated.xcconfig"
run integration_test/x.dart -d UDID-1
status=$?
[ "$status" -eq 0 ] && [ -f "$WORK/args" ] &&
  ok "runs when there is nothing to clean" ||
  ng "runs when there is nothing to clean (exit $status)"

# --- refused flags -----------------------------------------------------------
for flag in --release --debug --no-keep-app-running \
  --no-keep-app-running=true --no-keep-app-running=false \
  --keep-app-running=false \
  --use-application-binary=build/ios/iphoneos/Runner.app \
  --use-application-binary; do
  setup_project
  run integration_test/x.dart -d UDID-1 "$flag"
  status=$?
  if [ "$status" -ne 0 ] && [ ! -f "$WORK/args" ] &&
    grep -q '^CONFIGURATION_BUILD_DIR=' "$PROJ/ios/Flutter/Generated.xcconfig" &&
    [ -d "$PROJ/build/ios/iphoneos/Runner.app" ]; then
    ok "refuses $flag without touching files or running drive"
  else
    ng "refuses $flag without touching files or running drive (exit $status)"
  fi
done

# --- usage -------------------------------------------------------------------
setup_project
run
status=$?
if [ "$status" -ne 0 ] && [ ! -f "$WORK/args" ] && grep -qi 'usage' "$WORK/err"; then
  ok "prints usage and fails without a test"
else
  ng "prints usage and fails without a test (exit $status)"
fi

setup_project
run -d UDID-1
status=$?
if [ "$status" -ne 0 ] && [ ! -f "$WORK/args" ]; then
  ok "fails when the first argument is not a test file"
else
  ng "fails when the first argument is not a test file (exit $status)"
fi

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
