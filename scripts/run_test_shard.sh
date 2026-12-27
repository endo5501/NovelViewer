#!/usr/bin/env bash
# Run one shard of the tests (scripts/list_test_shard.sh) with `flutter test`.
#
# Usage: scripts/run_test_shard.sh <index> <total>   (index counts from 0)
#
# On Windows, `flutter` hands its arguments to flutter.bat even when it is
# called from bash, and cmd.exe stops at 8191 characters. xargs splits the list
# into calls well under that. It runs every call and fails if any of them did.
set -euo pipefail

list="$(bash "$(dirname "${BASH_SOURCE[0]}")/list_test_shard.sh" "$@")"
echo "Shard $1 of $2: $(printf '%s\n' "$list" | wc -l) files"
printf '%s\n' "$list" | xargs -s 6000 flutter test
