#!/bin/bash
# Build speedwidget with the Command Line Tools (no Xcode) into ./build/speedwidget
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc -O -swift-version 5 -framework CoreWLAN -o build/speedwidget Sources/*.swift
echo "built $(pwd)/build/speedwidget"
