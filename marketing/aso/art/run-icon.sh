#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
codex exec -m gpt-6.1-sol -c model_reasoning_effort=xhigh --skip-git-repo-check --sandbox workspace-write "$(cat ICON-PROMPT.md)" < /dev/null > codex-icon.log 2>&1
