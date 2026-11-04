#!/usr/bin/env python3
"""Set the Mac App Store price for speedwidget to FREE.

Reads the App Store Connect API key from ~/.claude/keys/AuthKey_FJW7WA846Q.p8
(KEY_ID FJW7WA846Q, ISSUER 69a6de8b-...). Locates the app by its bundle id,
finds its FREE price point in the base territory (DEU), then creates a new
appPriceSchedule with that single manual price effective immediately.

Idempotent: if the current schedule already resolves to a free price point
in DEU, the script exits without rewriting it.
"""
import base64
import datetime
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

import jwt

KEY_ID = "FJW7WA846Q"
ISSUER_ID = "69a6de8b-d55a-47e3-e053-5b8c7c11a4d1"
KEY_PATH = Path(os.path.expanduser("~/.claude/keys/AuthKey_FJW7WA846Q.p8"))
BUNDLE_ID = "com.franzai.speedwidget"
BASE_TERRITORY = "DEU"
API = "https://api.appstoreconnect.apple.com"


def make_token() -> str:
    private_key = KEY_PATH.read_text()
    now = int(time.time())
    return jwt.encode(
        {
            "iss": ISSUER_ID,
            "iat": now,
            "exp": now + 60 * 15,
            "aud": "appstoreconnect-v1",
        },
        private_key,
        algorithm="ES256",
        headers={"kid": KEY_ID, "typ": "JWT"},
    )


def request(method: str, path: str, token: str, body: dict | None = None) -> dict:
    url = path if path.startswith("http") else f"{API}{path}"
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", f"Bearer {token}")
    req.add_header("Accept", "application/json")
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", "replace")
        print(f"HTTP {e.code} {method} {url}\n{body}", file=sys.stderr)
        raise


def find_app(token: str) -> dict:
    qs = urllib.parse.urlencode({"filter[bundleId]": BUNDLE_ID})
    res = request("GET", f"/v1/apps?{qs}", token)
    items = res.get("data", [])
    if not items:
        raise SystemExit(f"app not found for bundle {BUNDLE_ID}")
    return items[0]


def find_free_price_point(token: str, app_id: str) -> str:
    """Walk the app's price points in DEU and return the id where customerPrice == 0."""
    qs = urllib.parse.urlencode(
        {
            "filter[territory]": BASE_TERRITORY,
            "limit": "200",
        }
    )
    url = f"/v1/apps/{app_id}/appPricePoints?{qs}"
    while url:
        res = request("GET", url, token)
        for p in res.get("data", []):
            attrs = p.get("attributes", {})
            cp = attrs.get("customerPrice")
            try:
                if cp is not None and float(cp) == 0.0:
                    return p["id"]
            except (TypeError, ValueError):
                pass
        url = res.get("links", {}).get("next")
    raise SystemExit("no free price point found in territory " + BASE_TERRITORY)


def _decode_price_id(price_id: str) -> dict:
    """Each appPrices.id is base64(JSON{s,t,p,sd,ed}). Decode it."""
    pad = "=" * (-len(price_id) % 4)
    raw = base64.urlsafe_b64decode(price_id + pad)
    return json.loads(raw)


def get_current_schedule_price_point(token: str, app_id: str) -> str | None:
    """Return the current customerPrice for the app's manualPrice in BASE_TERRITORY."""
    try:
        res = request("GET", f"/v1/apps/{app_id}/appPriceSchedule?include=manualPrices", token)
    except urllib.error.HTTPError as e:
        if e.code == 404:  # a brand-new app has no price schedule yet
            return None
        raise
    incl = res.get("included", [])
    prices = [x for x in incl if x.get("type") == "appPrices"]
    if not prices:
        return None
    decoded = _decode_price_id(prices[0]["id"])
    pp_inner = {"s": decoded["s"], "t": decoded["t"], "p": decoded["p"]}
    pp_id = (
        base64.urlsafe_b64encode(
            json.dumps(pp_inner, separators=(",", ":")).encode()
        )
        .decode()
        .rstrip("=")
    )
    pp_res = request("GET", f"/v3/appPricePoints/{pp_id}", token)
    return pp_res.get("data", {}).get("attributes", {}).get("customerPrice")


def create_free_schedule(token: str, app_id: str, free_price_point_id: str) -> dict:
    body = {
        "data": {
            "type": "appPriceSchedules",
            "relationships": {
                "app": {"data": {"type": "apps", "id": app_id}},
                "baseTerritory": {
                    "data": {"type": "territories", "id": BASE_TERRITORY}
                },
                "manualPrices": {
                    "data": [{"type": "appPrices", "id": "${price1}"}]
                },
            },
        },
        "included": [
            {
                "type": "appPrices",
                "id": "${price1}",
                "attributes": {"startDate": None},
                "relationships": {
                    "appPricePoint": {
                        "data": {
                            "type": "appPricePoints",
                            "id": free_price_point_id,
                        }
                    }
                },
            }
        ],
    }
    return request("POST", "/v1/appPriceSchedules", token, body)


def main() -> int:
    token = make_token()
    app = find_app(token)
    app_id = app["id"]
    print(f"app id: {app_id}  bundle: {app['attributes'].get('bundleId')}")

    current = get_current_schedule_price_point(token, app_id)
    print(f"current customerPrice ({BASE_TERRITORY}): {current!r}")
    try:
        if current is not None and float(current) == 0.0:
            print("already free, nothing to do")
            return 0
    except (TypeError, ValueError):
        pass

    free_pp = find_free_price_point(token, app_id)
    print(f"free price point id: {free_pp}")

    res = create_free_schedule(token, app_id, free_pp)
    sched_id = res.get("data", {}).get("id")
    print(f"created appPriceSchedule id: {sched_id}")

    after = get_current_schedule_price_point(token, app_id)
    print(f"new customerPrice ({BASE_TERRITORY}): {after!r}")
    try:
        if after is None or float(after) != 0.0:
            print("WARN: schedule created but resolved customerPrice is not 0", file=sys.stderr)
            return 2
    except (TypeError, ValueError):
        print("WARN: could not parse new customerPrice", file=sys.stderr)
        return 2
    print(f"done at {datetime.datetime.now().isoformat()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
