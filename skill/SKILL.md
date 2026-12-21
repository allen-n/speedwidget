---
name: connection-status
description: Use whenever you need to know your current internet connection on this Mac - "how fast is the internet", "am I online", "are we on the hotspot / metered / mobile data", "why is everything slow", "was the connection down", "ping", "speed test", "public IP", "Wi-Fi signal", or before deciding whether a large download, upload, install or deploy is OK right now. Reads the always-running speedwidget menu bar monitor for free (0 bytes); can trigger paired download/upload speed tests.
---

# connection-status (speedwidget API)

The menu bar monitor `speedwidget` (https://github.com/allen-n/speedwidget, LaunchAgent `io.github.franzenzenhofer.speedwidget`, or the Mac App Store app `com.franzai.speedwidget`) measures
the connection all the time with almost no data and exposes it to Claude. **Read before you guess:**
never claim the connection is fast/slow/down without this tool output.

## Commands (put `build/speedwidget` or `/Applications/speedwidget.app/Contents/MacOS/speedwidget` on your PATH, see README)

| Command | Network cost | What you get |
|---|---|---|
| `speedwidget status` | 0 bytes | live status JSON; **exit 2 = widget not running / stale (>3 min)** |
| `speedwidget history [hours]` | 0 bytes | one JSONL line per minute (default 6 h, kept 7 days) |
| `speedwidget events [hours]` | 0 bytes | connection events JSONL: offline / noInternet / online, network switches (default 24 h) |
| `speedwidget test` | ~524 KB (only when really needed) | asks the app for download + upload, waits up to 65 s, prints completed status; exit 1 on partial failure |
| `speedwidget --once` | ~524 KB | standalone ping + download + upload, works without the app |

Raw files: `~/Library/Application Support/speedwidget/{status.json,history.jsonl,events.jsonl}` (source install) or
`~/Library/Containers/com.franzai.speedwidget/Data/Library/Application Support/speedwidget/` (App Store app).
The CLI always reads the right one; if you read files directly, use whichever status.json is newer.

## status.json fields

- `state`: `online` | `noInternet` (link up, but 2 TCP pings in a row failed - e.g. hotspot without mobile data) | `offline` (no usable interface). `stateSince`, `lastEvent` (e.g. "back online (down 2 min)").
- `network` (e.g. "iPhone hotspot · metered"), `kind` (Wi-Fi/Ethernet/Cellular), `interface`, `gateway`,
  `iPhoneHotspot` (gateway 172.20.10.x), `metered` (macOS expensive/constrained = Low Data Mode / hotspot).
- `wifi`: `rssiDbm` (> -60 good, < -75 bad), `noiseDbm`, `linkMbps` (radio link rate Mac<->router, NOT internet speed), `channel`, `band`.
  SSID is not available (macOS hides it without location permission).
- `publicIP`, `cloudflareLocation` (Cloudflare colo + country, from a ~200 byte trace on network change / every 30 min).
- `pingMs`: TCP handshake time to 1.1.1.1:443 (once a minute online, every 10 s while down).
- `burstMbps`, `burstAt`: last 256 KB download burst (rate over the second half of the bytes). On fast links this is a
  LOWER BOUND (TCP slow start) - say so when quoting it.
- `uploadMbps`, `uploadAt`: last successful 256 KB upload test. Uses payload divided by the full POST duration,
  including setup and latency; a conservative small-test estimate, not sustained capacity. Sends generated zero bytes only.
- `testCompletedAt`: paired-test completion time (ISO 8601 with fractional seconds). `testing` stays true until both directions finish.
- `last6h`: `medianPingMs`, `maxObservedMbps` (peak of real traffic from the kernel byte counters, 0 bytes, shows what
  the line actually delivered when used), `maxBurstMbps`, `minutesOffline`, `minutesNoInternet`.
- `stability` (last 60 min, or since the last switch to a different network - field `since`; a widget restart,
  Mac sleep or drop + reconnect to the same network does not reset it): `label` stable | unstable | down, `score` 0-100 (>= 80 = stable), `drops`,
  `downMinutes`, `lostPings`, `failedTests`, `pingMedianMs`, `pingP90Ms`, `reasons` (human list).
  Penalties: drop -25, failed test -15, lost ping -5, minute down -10, ping spikes (p90 > 2.5x median and > 500 ms) -20.
- `lastFailedTest`, `lastFailedTestAt`: a failed speed test is logged as an event (`testFailed: true`), counts as a
  failed probe and triggers an immediate ping - it is often the first sign the connection broke.
- `widgetBytesToday`: data the widget itself used today.

## Good / bad thresholds (sources in docs/SOURCES.md in the repo)

- Ping (round trip): good < 100 ms, OK < 300, bad < 800, very bad above (ITU-T G.114: 150 ms one-way transparent,
  400 ms one-way unacceptable - https://www.itu.int/rec/T-REC-G.114).
- Download: bad < 3 Mbps, OK 3-5 (HD), good 5-15 (Full HD), very good 15+ (4K) (https://help.netflix.com/en/node/306).
- Wi-Fi RSSI: good >= -67 dBm, OK >= -70, weak >= -80, unusable below
  (https://www.metageek.com/training/resources/understanding-rssi/).

## Data budget (why it is cheap)

Passive traffic counters: 0 bytes. Ping: bare TCP handshake ~250 bytes/min (~0.36 MB/day).
Automatic paired test (256 KB download + 256 KB upload): at most every 3 h, also on mobile; recent tests survive
restart via history. Skipped when real download traffic in the last hour already reached the last measured download speed.
Manual: menu / `speedwidget test`. Roughly 5 MB/day for routine healthy automatic checks; manual tests/retries add data.
`widgetBytesToday` includes conservative upload-attempt estimates, even for failures.

## How to answer

1. Run `speedwidget status` and quote the numbers with their timestamps; for "is it stable?" quote `stability` with its reasons.
2. Outage question -> `speedwidget events 24` and give start, end, duration per event.
3. Need a fresh number -> `speedwidget test` (costs ~524 KB). A partial failure retains the other direction's successful result.
4. Exit 2 -> the widget is not running: `launchctl kickstart -k gui/$(id -u)/io.github.franzenzenhofer.speedwidget`, or
   reinstall with `bash install.sh` in the cloned repo.
