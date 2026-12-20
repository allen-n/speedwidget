#!/bin/bash
# 1) logic tests, 2) click test, 3) one real ping + 256 KB burst that must stay inside the data budget.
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
OUT=$(./build/speedwidget --once)
echo "$OUT"
python3 -I - "$OUT" <<'PY'
import json, sys
r = json.loads(sys.argv[1])
assert r["burstMbps"] > 0, "burst must be > 0"
assert r["pingMs"] > 0, "ping must succeed"
assert r["bytesUsed"] <= 300_000, f"data budget broken: {r['bytesUsed']}"
print("PASS real test within 300 KB")
PY
bash Tests/events-test.sh
bash Tests/no-cost-test.sh
