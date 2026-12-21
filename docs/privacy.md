# speedwidget privacy policy

Last updated: 2026-12-21 (menu-only fork with upload tests)

**speedwidget collects no data.** It has no account, no analytics, no tracking, no ads and no server of its own.

## What stays on your Mac

All measurements (speed tests, pings, connection events, the history chart, `status.json`, `history.jsonl`,
`events.jsonl`, `widget.log`) are written only to the app's own folder on your Mac
(`~/Library/Containers/com.franzai.speedwidget/Data/Library/Application Support/speedwidget/` for the App Store
version). History is kept for 7 days and then deleted automatically. Measurements and files are not uploaded.
Upload speed tests send only a fixed, generated 256 KB payload of zero bytes.

## Network connections

To measure your connection, speedwidget talks directly from your Mac to Cloudflare's public services, and nothing else:

| Connection | Purpose |
|---|---|
| TCP handshake to `1.1.1.1:443` | ping (round-trip time) |
| `https://speed.cloudflare.com/__down` | 256 KB download speed test |
| `https://speed.cloudflare.com/__up` | 256 KB upload speed test using generated zero bytes, after each download attempt |
| `https://1.1.1.1/cdn-cgi/trace` | your public IP and the Cloudflare location serving you, available in status.json |

Like any website you visit, Cloudflare sees your IP address when these requests are made. Cloudflare's own privacy
policy applies: https://www.cloudflare.com/privacypolicy/. speedwidget sends no identifiers, cookies or personal data.

## Wi-Fi details

Wi-Fi band, channel, signal strength and link rate are read locally from macOS. speedwidget does not read your network
name (SSID) and does not ask for location access.

## Contact

Questions: open an issue at https://github.com/franzenzenhofer/speedwidget/issues
