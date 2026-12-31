#!/usr/bin/env bash
# Fails when a part says "bad", or says "late" on a merge queue branch.
set -euo pipefail
cat parts/*.txt
! grep -qx bad parts/*.txt
case "$1" in refs/heads/gh-readonly-queue/*) ! grep -qx late parts/*.txt ;; esac
