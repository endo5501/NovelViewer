#!/usr/bin/env bash
# Tests for scripts/run_test_shard.sh
#
# A stub `flutter` records the arguments of each call. No Flutter, no network.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN="$SCRIPT_DIR/run_test_shard.sh"

pass=0
fail=0
check() { # check <description> <condition-exit-code>
  if [ "$2" -eq 0 ]; then pass=$((pass + 1)); printf 'ok   - %s\n' "$1"
  else fail=$((fail + 1)); printf 'FAIL - %s\n' "$1"; fi
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
cat >"$tmp/bin/flutter" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB_DIR/calls"
# Fails for the call that holds the file named in FAIL_ON.
case " $* " in *" ${FAIL_ON:-none} "*) exit 1 ;; esac
exit 0
STUB
chmod +x "$tmp/bin/flutter"

# 300 files with paths as long as this repository's
dir=test/features/text_viewer/presentation/widgets
mkdir -p "$tmp/$dir"
for ((n = 100; n < 400; n++)); do touch "$tmp/$dir/some_descriptive_name_${n}_test.dart"; done

run() { # run <index> <total>: sets $status and $tmp/calls
  : >"$tmp/calls"
  ( cd "$tmp" && STUB_DIR="$tmp" PATH="$tmp/bin:$PATH" bash "$RUN" "$@" ) >"$tmp/out" 2>&1
  status=$?
}
calls() { echo $(($(wc -l <"$tmp/calls"))); }

run 0 1
[ "$status" -eq 0 ] && [ "$(calls)" -gt 1 ]
check "a long list is split over several calls" $?

# flutter.bat gets the whole line plus its own paths; cmd.exe stops at 8191.
[ -s "$tmp/calls" ] && [ "$(awk '{ if (length > m) m = length } END { print m + 0 }' "$tmp/calls")" -le 6000 ]
check "no call comes near cmd.exe's line limit" $?

[ -s "$tmp/calls" ] && ! grep -qv '^test ' "$tmp/calls"
check "every call is flutter test" $?

sed 's/^test //' "$tmp/calls" | tr ' ' '\n' | LC_ALL=C sort >"$tmp/ran"
( cd "$tmp" && find test -name '*_test.dart' ) | LC_ALL=C sort >"$tmp/all"
cmp -s "$tmp/ran" "$tmp/all"
check "every file runs exactly once" $?

all="$(calls)"
FAIL_ON="$dir/some_descriptive_name_100_test.dart" run 0 1
[ "$status" -ne 0 ] && [ "$(calls)" -eq "$all" ] && [ "$all" -gt 1 ]
check "a failing call fails the shard, and the rest still run" $?

run 500 501
[ "$status" -ne 0 ] && [ "$(calls)" -eq 0 ] && grep -q "no test files" "$tmp/out"
check "an empty shard fails without calling flutter" $?

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
