#!/bin/bash
# No maintainer hosting, keys, or Cloudflare measurement calls. Full Apple tests are manual, not byte-capped.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -I - <<'PY'
import pathlib, re
sources = {p.name: p.read_text() for p in pathlib.Path('Sources').glob('*.swift')}
for name, source in sources.items():
    assert not re.search(r'https?://(?:speed\.)?cloudflare\.|1\.1\.1\.1', source), f'old external endpoint: {name}'
    for url in re.findall(r'https?://[^" )\\]+', source):
        assert url.startswith(('https://www.itu.int/', 'https://help.netflix.com/', 'https://www.metageek.com/')), url
assert '?? "mensura.cdn-apple.com"' in sources['Ping.swift']
assert '?? "/usr/bin/networkQuality"' in sources['NetworkQuality.swift']
assert 'static let arguments = ["-c", "-M", "30"]' in sources['NetworkQuality.swift']
assert sources['Monitor.swift'].count('quality.run()') == 1
assert 'shouldAutoTest' not in sources['Monitor.swift']
assert not any(p in sources for p in ['Burst.swift', 'UploadBurst.swift', 'BurstPolicy.swift'])
print('PASS Apple measurement defaults, no Cloudflare endpoints or automatic full-test policy')
PY
if git ls-files | grep -qiE '(^|/)wrangler\.(toml|json)$'; then
  echo 'FAIL repo contains a hosting config'; exit 1
fi
if git grep -qiE 'api[_-]?key|secret|bearer |sk_live|sk-' -- Sources; then
  echo 'FAIL Sources reference keys or secrets'; exit 1
fi
echo 'PASS no hosting config or keys in the app'
