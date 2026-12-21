#!/bin/bash
# Guard: the widget must never create costs for the maintainer. It talks only to Cloudflare's free public
# endpoints straight from the user's Mac - no own server, Worker, API key or account.
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { echo "FAIL $1"; exit 1; }

ALLOWED='^(https://1\.1\.1\.1/cdn-cgi/trace|https://speed\.cloudflare\.com/__(down|up)\?bytes=)$'
URLS=$(grep -ohE 'https?://[^" )\\]+' Sources/*.swift | grep -vE '^https://(www\.itu\.int|help\.netflix\.com|www\.metageek\.com)/' | sed 's/\\(.*//' | sort -u)
while read -r url; do
  [ -z "$url" ] && continue
  echo "$url" | grep -qE "$ALLOWED" || fail "unexpected network endpoint in Sources: $url"
done <<< "$URLS"
echo "PASS app endpoints are only Cloudflare's free public ones"

git ls-files | grep -qiE '(^|/)wrangler\.(toml|json)$' && fail "repo contains a wrangler config (paid hosting risk)"
git grep -qiE 'api[_-]?key|secret|bearer |sk_live|sk-' -- Sources && fail "Sources reference keys or secrets"
echo "PASS no hosting config, no keys in the app"
