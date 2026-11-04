#!/bin/bash
cd /Users/franzenzenhofer/dev/speedwidget/marketing/aso/art || exit 1
for i in $(seq 1 55); do
  if ! pgrep -f "codex exec -m gpt-6.1-sol" > /dev/null; then echo "codex finished"; break; fi
  sleep 10
done
ls -la *.png
tail -5 codex-run.log
