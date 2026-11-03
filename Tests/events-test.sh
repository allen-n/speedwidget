#!/bin/bash
# End-to-end with real network failures, headless, separate data dir (real history stays clean):
# 1) pinging an unreachable address must log a "noInternet" event
# 2) a speed test against an unreachable URL must log a "testFailed" event
set -euo pipefail
cd "$(dirname "$0")/.."
run_case() {
  local dir=$1; shift
  env SPEEDWIDGET_DIR="$dir" SPEEDWIDGET_HEADLESS=1 "$@" ./build/speedwidget 2>/dev/null &
  local pid=$!
  sleep 45
  kill "$pid"
  cat "$dir/events.jsonl"
}
A=$(mktemp -d); B=$(mktemp -d)
run_case "$A" SPEEDWIDGET_PING_HOST=10.255.255.1 &
run_case "$B" SPEEDWIDGET_BURST_URL=https://10.255.255.1/x &
wait
grep -q '"state":"noInternet"' "$A/events.jsonl" && echo "PASS unreachable ping -> noInternet event"
grep -q '"testFailed":true' "$B/events.jsonl" && echo "PASS failed speed test -> testFailed event"
