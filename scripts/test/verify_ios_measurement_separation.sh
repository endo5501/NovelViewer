#!/usr/bin/env bash
# Verifies that measurement builds install as their own app on iOS, so a
# `flutter drive` run cannot remove the reader's app and its data (openspec
# change ios-measurement-separate-app, design D4; spec ios-build-target).
#
# 1. Static: the Runner target's Release configuration keeps the reader's
#    bundle ID, display name and URL scheme, and Debug and Profile use the
#    measurement ones.
# 2. Simulator (skipped with --static-only): a stand-in for the reader's app,
#    a debug build relabelled with the reader's bundle ID, is installed with a
#    marker file in its data container. Then an integration test is run with a
#    plain `flutter drive` (no --keep-app-running, as if the flag were
#    forgotten), and the stand-in must still be installed, in the same data
#    container, with the marker in it.
#
# Never touches a physical device: the UDID must name a simulator, and the
# simulator's copies of both apps are removed when the run starts and ends.
#
# Usage: scripts/test/verify_ios_measurement_separation.sh --static-only
#        scripts/test/verify_ios_measurement_separation.sh <simulator-udid> [phone|pad]
set -u

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
READER_ID=com.endo5501.novelViewer
MEASURE_ID=com.endo5501.novelViewer.measure
MARKER=Documents/measurement-separation-marker.txt

usage() {
  echo "usage: $0 --static-only | <simulator-udid> [phone|pad]" >&2
  exit 2
}

static_only=false
udid=""
kind=phone
case "${1:-}" in
  --static-only) static_only=true ;;
  "") usage ;;
  -*) usage ;;
  *)
    udid="$1"
    kind="${2:-phone}"
    case "$kind" in phone | pad) ;; *) usage ;; esac
    ;;
esac

failures=0
pass() { echo "  PASS: $1"; }
fail() {
  echo "  FAIL: $1" >&2
  failures=$((failures + 1))
}

# --- 1. Build settings per configuration ------------------------------------

setting() { # <configuration> <key>
  xcodebuild -project "$PROJECT_ROOT/ios/Runner.xcodeproj" -target Runner \
    -configuration "$1" -showBuildSettings 2>/dev/null |
    awk -v key="$2" '$1 == key && $2 == "=" { sub(/^[^=]*= /, ""); print; exit }'
}

expect_setting() { # <configuration> <key> <expected>
  local actual
  actual="$(setting "$1" "$2")"
  if [ "$actual" = "$3" ]; then
    pass "$1 $2 = $3"
  else
    fail "$1 $2 is '$actual', expected '$3'"
  fi
}

echo "== Build settings =="
expect_setting Release PRODUCT_BUNDLE_IDENTIFIER "$READER_ID"
expect_setting Release APP_DISPLAY_NAME "Novel Viewer"
expect_setting Release APP_URL_SCHEME novelviewer
for config in Profile Debug; do
  expect_setting "$config" PRODUCT_BUNDLE_IDENTIFIER "$MEASURE_ID"
  expect_setting "$config" APP_DISPLAY_NAME "NV Measure"
  expect_setting "$config" APP_URL_SCHEME novelviewer-measure
done

if [ "$static_only" = true ]; then
  [ "$failures" -eq 0 ] && echo "OK" || echo "$failures check(s) failed" >&2
  [ "$failures" -eq 0 ]
  exit
fi

# --- 2. A drive run on a simulator leaves the reader's app alone -------------

echo "== Simulator run =="
if ! xcrun simctl list devices | grep -q "($udid)"; then
  echo "error: $udid is not a simulator; this script never runs on a device" >&2
  exit 2
fi

work="$(mktemp -d)"
cleanup() {
  xcrun simctl uninstall "$udid" "$READER_ID" >/dev/null 2>&1
  xcrun simctl uninstall "$udid" "$MEASURE_ID" >/dev/null 2>&1
  rm -rf "$work"
}
trap cleanup EXIT

xcrun simctl boot "$udid" >/dev/null 2>&1
xcrun simctl bootstatus "$udid" -b >/dev/null || {
  echo "error: simulator $udid did not boot" >&2
  exit 1
}
xcrun simctl uninstall "$udid" "$READER_ID" >/dev/null 2>&1
xcrun simctl uninstall "$udid" "$MEASURE_ID" >/dev/null 2>&1

# The stand-in: Release cannot be built for the simulator, so a debug build
# is relabelled with the reader's bundle ID and signed again ad hoc.
(cd "$PROJECT_ROOT" && fvm flutter build ios --simulator --debug) >"$work/build.log" 2>&1 || {
  echo "error: simulator build failed, see below" >&2
  tail -20 "$work/build.log" >&2
  exit 1
}
cp -R "$PROJECT_ROOT/build/ios/iphonesimulator/Runner.app" "$work/StandIn.app"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $READER_ID" "$work/StandIn.app/Info.plist"
codesign --force --sign - --preserve-metadata=entitlements "$work/StandIn.app" >/dev/null 2>&1 || {
  echo "error: could not sign the stand-in app" >&2
  exit 1
}
xcrun simctl install "$udid" "$work/StandIn.app" || {
  echo "error: could not install the stand-in app" >&2
  exit 1
}

container_before="$(xcrun simctl get_app_container "$udid" "$READER_ID" data)"
mkdir -p "$container_before/Documents"
echo "written before the drive run" >"$container_before/$MARKER"
pass "stand-in installed as $READER_ID with a marker"

(cd "$PROJECT_ROOT" && fvm flutter drive \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/ios_device_kind_test.dart \
  --dart-define=EXPECTED_IOS_DEVICE_KIND="$kind" -d "$udid") >"$work/drive.log" 2>&1
drive_status=$?
if [ "$drive_status" -eq 0 ]; then
  pass "flutter drive run passed"
else
  fail "flutter drive exited $drive_status (log tail below)"
  tail -20 "$work/drive.log" >&2
fi

container_after="$(xcrun simctl get_app_container "$udid" "$READER_ID" data 2>/dev/null)"
if [ -z "$container_after" ]; then
  fail "the reader's app ($READER_ID) is gone after the drive run"
elif [ "$container_after" != "$container_before" ]; then
  fail "the reader's app has a new data container after the drive run"
elif [ ! -f "$container_after/$MARKER" ]; then
  fail "the marker in the reader's data container is gone"
else
  pass "the reader's app, its data container and the marker survived"
fi

[ "$failures" -eq 0 ] && echo "OK" || echo "$failures check(s) failed" >&2
[ "$failures" -eq 0 ]
