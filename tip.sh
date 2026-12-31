#!/usr/bin/env bash
# tip.sh <head sha> <base branch>: says whether this merge queue run may skip its own tests.
# A queue run holds the code of every PR ahead of it. So a run with others built on it waits for the last of them (the tip).
# The tip passed: the group is good as a whole, and this run passes with it. As in any batch, a fault that a later PR of the
# group repairs is not seen on its own.
# The tip failed, left the queue, could not be read or took too long: nothing is known, and this run tests itself.
set -uo pipefail
CADENCE=15 # GitHub sends a job no event for another run's check, so the tip is read this often, in seconds
WAIT=240   # seconds; past it the run tests itself, which must still fit in the job's timeout-minutes
head=$1 base=$2

test_itself() { echo "this run tests itself: $1"; exit 0; }
# "<sha> <ref>" of every queue branch. A ref ends in the commit it was built on.
refs() { git ls-remote "$GITHUB_SERVER_URL/$GITHUB_REPOSITORY" "refs/heads/gh-readonly-queue/$base/*"; }

queue=$(refs) || test_itself "the queue could not be read"
printf 'queue:\n%s\n' "$queue"
tip=$head
while next=$(awk -v on="-$tip" 'substr($2, length($2) - length(on) + 1) == on { print $1; exit }' <<<"$queue") && [ -n "$next" ]; do
  tip=$next
done
[ "$tip" != "$head" ] || test_itself "it is the last in the queue"

echo "waiting for the tip $tip"
while [ "$SECONDS" -lt "$WAIT" ]; do
  # A failed read is no answer, so the next pass reads again.
  result=$(gh api "repos/$GITHUB_REPOSITORY/commits/$tip/check-runs?check_name=gate" -q '.check_runs[0].conclusion // ""') || result=
  case "$result" in
    success) echo "the tip passed"; echo "passed=true" >>"$GITHUB_OUTPUT"; exit 0 ;;
    ?*) test_itself "the tip ended $result" ;;
  esac
  if queue=$(refs) && ! grep -q "^$tip" <<<"$queue"; then test_itself "the tip left the queue"; fi
  sleep "$CADENCE"
done
test_itself "the tip took over ${WAIT}s"
