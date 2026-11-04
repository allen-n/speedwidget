#!/bin/bash
cd /Users/franzenzenhofer/dev/speedwidget/marketing/aso/art || exit 1
codex exec -m gpt-6.1-sol -c model_reasoning_effort=xhigh --skip-git-repo-check --sandbox workspace-write "$(cat PROMPT.md)" < /dev/null > codex-run.log 2>&1
