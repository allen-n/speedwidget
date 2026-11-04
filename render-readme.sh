#!/bin/bash
# Re-render docs/widget.png (README screenshot) from fictional example data. No network, no real history touched.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
LIB=$(ls Sources/*.swift | grep -v main.swift)
swiftc -swift-version 5 -parse-as-library -framework CoreWLAN -o build/readme-render Tests/ReadmeRender.swift Tests/FictionalData.swift $LIB
./build/readme-render
