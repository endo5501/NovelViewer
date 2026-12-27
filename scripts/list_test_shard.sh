#!/usr/bin/env bash
# List the test files one parallel CI job runs.
#
# Usage: scripts/list_test_shard.sh <index> <total>   (index counts from 0)
#
# Deals the sorted *_test.dart files under test/ out to <total> shards in turn,
# so each file is in exactly one shard and the slow directories are spread over
# all of them. `flutter test --total-shards` is not used: it splits after
# loading, so every shard would still load every file.
#
# Fails rather than printing nothing: `flutter test` with no files runs them all.
set -euo pipefail

usage() { echo "Usage: scripts/list_test_shard.sh <index> <total>" >&2; exit 1; }

[ "$#" -eq 2 ] || usage
printf '%s' "$1" | grep -Eq '^[0-9]+$' || usage
printf '%s' "$2" | grep -Eq '^[1-9][0-9]*$' || usage
index="$1"
total="$2"
if [ "$index" -ge "$total" ]; then
  echo "error: index $index is outside 0..$((total - 1))" >&2
  exit 1
fi

files="$(find test -name '*_test.dart' | LC_ALL=C sort |
  awk -v i="$index" -v n="$total" '(NR - 1) % n == i')"
if [ -z "$files" ]; then
  echo "error: shard $index of $total has no test files" >&2
  exit 1
fi
printf '%s\n' "$files"
