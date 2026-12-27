#!/usr/bin/env bash
# Tests for scripts/wait_for_test_run.sh
#
# A stub `gh` answers each call with the next line of a script, and repeats the
# last one. No network, and the polling interval is zero.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WAIT="$SCRIPT_DIR/wait_for_test_run.sh"
SHA=0123456789abcdef0123456789abcdef01234567

pass=0
fail=0
check() { # check <description> <condition-exit-code>
  if [ "$2" -eq 0 ]; then pass=$((pass + 1)); printf 'ok   - %s\n' "$1"
  else fail=$((fail + 1)); printf 'FAIL - %s\n' "$1"; fi
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
cat >"$tmp/bin/gh" <<'STUB'
#!/usr/bin/env bash
# Answers: "<status> <conclusion> <url>", "none" (no such run) or "error".
printf '%s\n' "$*" >>"$STUB_DIR/calls"
n="$(wc -l <"$STUB_DIR/calls")"
answer="$(sed -n "$((n))p" "$STUB_DIR/answers")"
[ -n "$answer" ] || answer="$(tail -1 "$STUB_DIR/answers")"
case "$answer" in
  error) echo "HTTP 502" >&2; exit 1 ;;
  none) ;;
  *) printf '%s\n' "$answer" | tr ' ' '\t' ;;
esac
STUB
chmod +x "$tmp/bin/gh"

# run_wait <attempts> <answer...>: sets $status, $tmp/out and $tmp/calls
run_wait() {
  local attempts="$1"; shift
  : >"$tmp/calls"
  printf '%s\n' "$@" >"$tmp/answers"
  STUB_DIR="$tmp" PATH="$tmp/bin:$PATH" WAIT_INTERVAL=0 WAIT_ATTEMPTS="$attempts" \
    bash "$WAIT" "$SHA" >"$tmp/out" 2>&1
  status=$?
}
calls() { echo $(($(wc -l <"$tmp/calls"))); }

run_wait 5 "completed success https://x/1"
[ "$status" -eq 0 ] && [ "$(calls)" -eq 1 ]
check "a successful run passes at once" $?

grep -q -- "--commit $SHA" "$tmp/calls" && grep -q -- "--workflow test.yml" "$tmp/calls" &&
  grep -q -- "--event push" "$tmp/calls" && grep -q -- "--branch main" "$tmp/calls"
check "asks for the main push run of test.yml at that commit" $?

run_wait 5 "queued - https://x/1" "in_progress - https://x/1" "completed success https://x/1"
[ "$status" -eq 0 ] && [ "$(calls)" -eq 3 ]
check "waits for a run in progress" $?

for conclusion in failure cancelled skipped timed_out; do
  run_wait 5 "completed $conclusion https://x/1"
  [ "$status" -eq 1 ] && [ "$(calls)" -eq 1 ] &&
    grep -q "$conclusion" "$tmp/out" && grep -q "https://x/1" "$tmp/out"
  check "a run that ended in $conclusion fails, and names the run" $?
done

run_wait 5 none none "completed success https://x/1"
[ "$status" -eq 0 ]
check "waits for a run that has not appeared yet" $?

run_wait 3 none
[ "$status" -eq 1 ] && [ "$(calls)" -eq 3 ] && grep -q "no test run" "$tmp/out"
check "gives up when no run appears" $?

run_wait 3 "in_progress - https://x/1"
[ "$status" -eq 1 ] && [ "$(calls)" -eq 3 ] && grep -q "in_progress" "$tmp/out"
check "gives up when the run does not finish" $?

run_wait 5 error "completed success https://x/1"
[ "$status" -eq 0 ]
check "a passing API error is tried again" $?

run_wait 3 error
[ "$status" -eq 1 ] && [ "$(calls)" -eq 3 ] && grep -q "HTTP 502" "$tmp/out"
check "a lasting API error fails, and shows the error" $?

bash "$WAIT" >"$tmp/out" 2>&1; status=$?
[ "$status" -ne 0 ] && grep -q "Usage" "$tmp/out"
check "a missing commit fails" $?

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
