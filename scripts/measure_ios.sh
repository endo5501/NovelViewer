#!/usr/bin/env bash
# Runs an on-device measurement test as the measurement app
# (com.endo5501.novelViewer.measure), after clearing what an interrupted
# `flutter drive` leaves behind (openspec change ios-measurement-separate-app,
# design D6; docs/ios.md).
#
# An interrupted drive leaves CONFIGURATION_BUILD_DIR=build/ios/iphoneos in
# ios/Flutter/Generated.xcconfig. The next drive then reads its build settings
# with that line in place, takes build/ios/iphoneos/Runner.app as its build,
# and has Xcode launch whatever sits there, while the fresh build lands in
# build/ios/Profile-iphoneos. If that stale app is a release build from
# install_ios.sh, it installs over the reader's app. So every run first
# removes the line and that app bundle, then runs a profile drive that keeps
# the measurement app (and its downloaded models) on the device.
#
# Usage: scripts/measure_ios.sh <integration_test/...dart> -d <device> [flutter drive arguments...]
#   e.g. scripts/measure_ios.sh integration_test/speech_cpp_ios_test.dart \
#          -d <device UDID> --dart-define=SPEECH_CPP_VARIANT=q4_k
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

usage() {
  echo "usage: $0 <integration_test/...dart> -d <device> [flutter drive arguments...]" >&2
  exit 64
}

[ $# -ge 1 ] || usage
target="$1"
shift
case "$target" in
  -* | "") usage ;;
esac

for arg in "$@"; do
  case "$arg" in
    --release | --debug | --no-keep-app-running | --no-keep-app-running=* | \
      --keep-app-running=* | --use-application-binary | --use-application-binary=*)
      # A release build, or a prebuilt binary that may be one, is the reader's
      # app; the keep-app forms with a value can turn the kept app back off.
      echo "error: $arg is not allowed: measurements run as profile builds of the" \
        "measurement app, kept on the device (a release build is the reader's app)" >&2
      exit 64
      ;;
  esac
done

cd "$PROJECT_ROOT"

generated=ios/Flutter/Generated.xcconfig
if [ -f "$generated" ] && grep -q '^CONFIGURATION_BUILD_DIR=' "$generated"; then
  grep -v '^CONFIGURATION_BUILD_DIR=' "$generated" >"$generated.tmp" || true
  mv "$generated.tmp" "$generated"
  echo "measure_ios: removed CONFIGURATION_BUILD_DIR left by an earlier drive run"
fi
if [ -e build/ios/iphoneos/Runner.app ]; then
  rm -rf build/ios/iphoneos/Runner.app
  echo "measure_ios: removed build/ios/iphoneos/Runner.app"
fi

exec fvm flutter drive --profile --keep-app-running \
  --driver=test_driver/integration_test.dart --target="$target" "$@"
