#!/usr/bin/env bash
# Wait for the main test run (test.yml) of a commit, and fail unless it passed.
#
# Usage: scripts/wait_for_test_run.sh <commit-sha>
#
# Used by .github/workflows/release.yml before it publishes: the release does
# not run the tests again, so it must not publish a commit whose tests did not
# pass. Needs `gh` with a token that can read Actions.
#
# WAIT_INTERVAL (seconds) and WAIT_ATTEMPTS set how long to wait: 30 minutes by
# default. An API error and a run that has not appeared yet are tried again.
set -euo pipefail

if [ "$#" -ne 1 ] || [ -z "${1:-}" ]; then
  echo "Usage: scripts/wait_for_test_run.sh <commit-sha>" >&2
  exit 1
fi
sha="$1"
interval="${WAIT_INTERVAL:-30}"
attempts="${WAIT_ATTEMPTS:-60}"

last="no test run found for $sha"
for ((n = 1; n <= attempts; n++)); do
  if answer="$(gh run list --workflow test.yml --event push --branch main \
      --commit "$sha" --limit 1 --json status,conclusion,url \
      --jq '.[] | [.status, (if (.conclusion // "") == "" then "-" else .conclusion end), .url] | @tsv' 2>&1)"; then
    if [ -z "$answer" ]; then
      last="no test run found for $sha"
    else
      IFS=$'\t' read -r status conclusion url <<<"$answer"
      if [ "$status" = "completed" ]; then
        if [ "$conclusion" = "success" ]; then
          echo "Tests passed: $url"
          exit 0
        fi
        echo "error: the tests of $sha ended in $conclusion: $url" >&2
        exit 1
      fi
      last="the test run is still $status: $url"
    fi
  else
    last="could not read the test run: $answer"
  fi
  echo "[$n/$attempts] $last"
  [ "$n" -eq "$attempts" ] || sleep "$interval"
done

echo "error: gave up waiting: $last" >&2
exit 1
