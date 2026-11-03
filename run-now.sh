#!/bin/bash
# Ask the running widget to run a speed test now (same as clicking the card).
set -euo pipefail
cd "$(dirname "$0")"
swift Scripts/run-now.swift
