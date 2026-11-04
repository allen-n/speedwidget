#!/bin/bash
# Render the widget in fictional states at 3x into marketing/aso/captures/ (App Store screenshot sources).
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p build
LIB=$(ls Sources/*.swift | grep -v main.swift)
swiftc -swift-version 5 -parse-as-library -framework CoreWLAN -framework ServiceManagement \
  -o build/store-render Tests/StoreRender.swift Tests/FictionalData.swift $LIB
./build/store-render
