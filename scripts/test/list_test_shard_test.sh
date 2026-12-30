#!/usr/bin/env bash
# Tests for scripts/list_test_shard.sh
#
# Runs the script against throwaway test/ trees, and once against this
# repository's own tests. No Flutter, no network.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHARD="$SCRIPT_DIR/list_test_shard.sh"

pass=0
fail=0
check() { # check <description> <condition-exit-code>
  if [ "$2" -eq 0 ]; then pass=$((pass + 1)); printf 'ok   - %s\n' "$1"
  else fail=$((fail + 1)); printf 'FAIL - %s\n' "$1"; fi
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/test/a" "$tmp/test/b"
for n in 1 2 3 4 5; do touch "$tmp/test/a/f${n}_test.dart"; done
for n in 1 2 3 4 5; do touch "$tmp/test/b/g${n}_test.dart"; done
touch "$tmp/test/a/helper.dart" "$tmp/test/top_test.dart" "$tmp/test/b/with space_test.dart"

# union_matches <root> <total>: every test file is in exactly one shard
union_matches() {
  local root="$1" total="$2" i
  : >"$tmp/union"
  for ((i = 0; i < total; i++)); do
    ( cd "$root" && bash "$SHARD" "$i" "$total" ) >>"$tmp/union" || return 1
  done
  ( cd "$root" && find test -name '*_test.dart' ) | LC_ALL=C sort >"$tmp/all"
  LC_ALL=C sort "$tmp/union" | cmp -s - "$tmp/all"
}

for total in 1 3 4; do
  union_matches "$tmp" "$total"
  check "$total shards hold every test file exactly once" $?
done

union_matches "$SCRIPT_DIR/.." 4
check "4 shards hold every test file of this repository exactly once" $?

# The parts are of even size, so no job is left with most of the files.
sizes_even() {
  local i n min=999 max=0
  for i in 0 1 2 3; do
    n="$( cd "$tmp" && bash "$SHARD" "$i" 4 | wc -l )" || return 1
    [ "$n" -lt "$min" ] && min=$((n))
    [ "$n" -gt "$max" ] && max=$((n))
  done
  [ "$min" -gt 0 ] && [ $((max - min)) -le 1 ]
}
sizes_even
check "shard sizes differ by at most one file" $?

# The slowest files are dealt first, so no two of them share a shard.
slow="$(sed -n '/^SLOW_FILES="/,/"$/p' "$SHARD" | sed 's/^SLOW_FILES="//; s/"$//')"
slow_apart() {
  local i f n total=0
  [ -n "$slow" ] || return 1
  for i in 0 1 2 3; do
    n=0
    while IFS= read -r f; do
      ( cd "$SCRIPT_DIR/.." && bash "$SHARD" "$i" 4 ) | grep -qxF "$f" && n=$((n + 1))
    done <<<"$slow"
    [ "$n" -le 1 ] || return 1
    total=$((total + n))
  done
  # A listed file that was renamed or removed is in no shard.
  [ "$total" -eq "$(printf '%s\n' "$slow" | wc -l)" ]
}
slow_apart
check "the slow files of this repository exist and are in different shards" $?

same_twice() {
  local a b
  a="$( cd "$tmp" && bash "$SHARD" 1 4 )" || return 1
  b="$( cd "$tmp" && bash "$SHARD" 1 4 )" || return 1
  [ -n "$a" ] && [ "$a" = "$b" ]
}
same_twice
check "the same shard is the same list every time" $?

# fails_with <description> <message-part> <args...>: non-zero exit, nothing on
# stdout (a caller must never see a partial list), and a reason on stderr
fails_with() {
  local desc="$1" part="$2" out status; shift 2
  out="$( cd "$tmp" && bash "$SHARD" "$@" 2>"$tmp/err" )"; status=$?
  [ "$status" -ne 0 ] && [ -z "$out" ] && grep -q "$part" "$tmp/err"
  check "$desc" $?
}
fails_with "a shard with no files fails"       "no test files" 12 13
fails_with "an index at the total fails"       "index" 4 4
fails_with "a negative index fails"            "Usage" -1 4
fails_with "a total of zero fails"             "Usage" 0 0
fails_with "a missing argument fails"          "Usage" 0
fails_with "a non-numeric argument fails"      "Usage" a 4

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
