#!/bin/bash
# Fixtures for full tests + a loopback TCP probe: no real networkQuality load test.
set -euo pipefail
cd "$(dirname "$0")"
bash build.sh >/dev/null
LIB=$(ls Sources/*.swift | grep -v main.swift)
for name in LogicTest NetworkQualityTest StatusMenuTest ClickCardTest HoverRenderTest TipRenderTest MenuOnlyTest; do
  swiftc -swift-version 5 -parse-as-library -framework CoreWLAN -o "build/$name" "Tests/$name.swift" $LIB
  "./build/$name"
done
python3 -I - <<'PY'
import json, os, pathlib, subprocess
executable = str(pathlib.Path('Tests/Fixtures/networkQuality').resolve())
cases = [
    ({'dl_throughput': 125000000, 'ul_throughput': 25000000, 'base_rtt': 24.5, 'responsiveness': 1200}, 0),
    ({'dl_throughput': 125000000, 'error_code': 42, 'error_domain': 'fixture'}, 1),
    ({}, 1),
]
for fixture, expected in cases:
    p = subprocess.run(['./build/speedwidget', '--once'], env={**os.environ,
        'SPEEDWIDGET_NETWORK_QUALITY_EXECUTABLE': executable, 'SPEEDWIDGET_TEST_JSON': json.dumps(fixture)},
        capture_output=True, text=True, timeout=10)
    result = json.loads(p.stdout)
    assert p.returncode == expected and result['source'] == 'networkQuality', result
    if expected == 0:
        assert result['burstMbps'] == 125 and result['uploadMbps'] == 25
        assert result['idleLatencyMs'] == 24.5 and result['responsivenessRpm'] == 1200
    else:
        assert result['error']
print('PASS standalone native test success and partial/error JSON, without a real load test')
PY
bash Tests/no-cost-test.sh
