#!/usr/bin/env bash
# tip.sh <head sha> <base branch>: says whether this merge queue run may skip its own tests.
# A queue run holds the code of every PR ahead of it. So a run with others built on it waits for the last of them (the tip):
# when the tip's gate passes, this code passed with it. When the tip fails or leaves the queue, nothing is known about this
# code, and the run tests itself, so a PR is only ever failed by its own tests.
set -euo pipefail
CADENCE=5 # GitHub sends a job no event for another run's check, so the tip is read this often, in seconds
head=$1 base=$2

# "<sha> <ref>" of every queue branch. A ref ends in the commit it was built on.
refs() { git ls-remote "$GITHUB_SERVER_URL/$GITHUB_REPOSITORY" "refs/heads/gh-readonly-queue/$base/*"; }

queue=$(refs)
printf 'queue:\n%s\n' "$queue"
tip=$head
while next=$(awk -v on="-$tip" 'substr($2, length($2) - length(on) + 1) == on { print $1; exit }' <<<"$queue") && [ -n "$next" ]; do
  tip=$next
done
if [ "$tip" = "$head" ]; then
  echo "this is the last run in the queue: it tests itself"
  exit 0
fi

echo "waiting for the tip $tip"
while :; do # bounded by the job's timeout-minutes
  result=$(gh api "repos/$GITHUB_REPOSITORY/commits/$tip/check-runs?check_name=gate" -q '.check_runs[0].conclusion // ""')
  [ -z "$result" ] || break
  grep -q "^$tip" <<<"$(refs)" || { result="left the queue"; break; }
  sleep "$CADENCE"
done
echo "the tip: $result"
if [ "$result" = success ]; then echo "passed=true" >>"$GITHUB_OUTPUT"; fi
