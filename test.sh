#!/bin/bash
# Logic/UI checks, menu-only/CLI integration, and real paired down/up tests with a data budget.
set -euo pipefail
cd "$(dirname "$0")"
bash build.sh >/dev/null
LIB=$(ls Sources/*.swift | grep -v main.swift)
swiftc -swift-version 5 -parse-as-library -framework CoreWLAN -o build/logic-test Tests/LogicTest.swift $LIB
./build/logic-test
swiftc -swift-version 5 -parse-as-library -framework CoreWLAN -o build/statusmenu-test Tests/StatusMenuTest.swift $LIB
./build/statusmenu-test
swiftc -swift-version 5 -parse-as-library -o build/clickcard-test Tests/ClickCardTest.swift Sources/ClickCard.swift
./build/clickcard-test
swiftc -swift-version 5 -parse-as-library -framework CoreWLAN -o build/hover-test Tests/HoverRenderTest.swift $LIB
./build/hover-test
swiftc -swift-version 5 -parse-as-library -framework CoreWLAN -o build/tip-test Tests/TipRenderTest.swift $LIB
./build/tip-test
swiftc -swift-version 5 -parse-as-library -framework CoreWLAN -o build/menuonly-test Tests/MenuOnlyTest.swift $LIB
./build/menuonly-test
OUT=$(./build/speedwidget --once)
echo "$OUT"
python3 -I - "$OUT" <<'PY'
import json, sys
r = json.loads(sys.argv[1])
assert r["burstMbps"] > 0, "burst must be > 0"
assert r["uploadMbps"] > 0, "upload must be > 0"
assert r["pingMs"] > 0, "ping must succeed"
assert r["bytesUsed"] <= 550_000, f"data budget broken: {r['bytesUsed']}"
print("PASS real download + upload test within 550 KB")
import os, subprocess
for direction, field, error in [("UPLOAD", "burstMbps", "uploadError"), ("BURST", "uploadMbps", "downloadError")]:
    p = subprocess.run(["./build/speedwidget", "--once"],
                       env={**os.environ, f"SPEEDWIDGET_{direction}_URL": "http://127.0.0.1:1/"},
                       capture_output=True, text=True, timeout=45)
    partial = json.loads(p.stdout)
    assert p.returncode == 1 and partial[field] > 0 and error in partial, partial
print("PASS standalone paired tests preserve partial success")
PY
bash Tests/events-test.sh
bash Tests/no-cost-test.sh
