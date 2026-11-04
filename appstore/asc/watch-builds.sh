#!/bin/bash
# Poll App Store Connect until build N (arg 1) is VALID or fails; print state changes.
cd "$(dirname "$0")"
prev=""
for i in $(seq 1 60); do
  cur=$(node builds.mjs 2>&1 | tr '\n' ';')
  [ "$cur" != "$prev" ] && echo "builds: ${cur:-none yet}"
  prev=$cur
  echo "$cur" | grep -qE "build ${1:?build number} (VALID|INVALID|FAILED)" && exit 0
  sleep 30
done
echo "watch-builds: timed out after 30 min, last: $prev"
