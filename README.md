# speedwidget

A macOS desktop widget that tells you how fast and how stable your internet is - while using almost no data.
Built for laptops that live on phone hotspots and hotel Wi-Fi.

<img src="docs/widget.png" width="420" alt="speedwidget on the desktop: 48 Mbps, 24 ms ping, speed test history, stable connection, Wi-Fi details, 6 hour chart (fictional example data)">

*(screenshot rendered from fictional example data)*

## Why

Normal speed tests download tens to hundreds of megabytes per run. On a metered hotspot that hurts.
speedwidget measures continuously and spends only a few kilobytes per hour:

| What | How | Data |
|---|---|---|
| Real traffic | reads the kernel's interface byte counters every 2 s | 0 bytes |
| Ping | bare TCP handshake to `1.1.1.1:443` once a minute (every 10 s while down) | ~250 bytes each, ~0.36 MB/day |
| Speed test | one 256 KB download from `speed.cloudflare.com`; automatic at most every 3 h, skipped if your own traffic already proved the speed, never on restart; on click any time | ~262 KB each |
| Public IP | one ~200 byte `1.1.1.1/cdn-cgi/trace` on network change and every 30 min | tiny |

Without manual tests it stays under ~2.5 MB a day. The footer shows exactly how much it used today.

## Features

- **Speed and ping** with the last 6 speed tests as bars (failed tests in red).
- **Outage tracking**: *offline* (no network), *no internet* (connected, but 2 pings in a row failed - e.g. a hotspot
  without mobile data), *back online (down 3 min)*. Failed speed tests are logged too: often the first sign of trouble.
- **Stability rating** (stable / unstable / down, 0-100) for the last hour, reset when you switch to a different
  network. Mac sleep, restarts and network switches are not counted as outages.
- **Connection details**: Wi-Fi vs iPhone hotspot vs Ethernet, metered (Low Data Mode), Wi-Fi band, channel, signal
  (dBm) and link rate, public IP and the Cloudflare location serving you.
- **History chart** (up to 6 h): traffic, speed tests and ping, with offline / no-internet bands.
- **Mouse-over on every number**: what it is, what is good or bad, the verdict for the current value, and the source.
- **Click the public IP** to copy it. Click anywhere else to run a speed test now.
- **API for scripts and AI agents**: `status.json`, JSONL history and a CLI (see below).

## Install

Click the **menu bar icon** to see the current connection, last download speed, last ping, and last-test date/time.
The summary refreshes whenever you open the menu, without running a test. Testing status or the latest failed test
appears when applicable. Right-click the desktop widget for the same menu.

**Mac App Store** (free): the sandboxed app, same features. The menu also has *Run Speed Test Now*, *Open at
Login*, *Show Data Folder*, *Copy Terminal Command* and *Quit*.

**From source** (this repo): requires macOS and the Swift compiler from the Xcode Command Line Tools (`xcode-select --install`). No Xcode needed.
Developed and tested on macOS 26 with Swift 6.3.

```bash
git clone https://github.com/franzenzenhofer/speedwidget.git
cd speedwidget
bash install.sh
```

`install.sh` builds `build/speedwidget` and installs a LaunchAgent, so the widget starts at login and restarts if it
crashes. It sits on the desktop layer (under your windows, on every Space), top-right corner.

Uninstall: `bash uninstall.sh` (moves the LaunchAgent to the Trash; your history stays in
`~/Library/Application Support/speedwidget/`).

## Privacy

No account, no analytics, no tracking, no server of its own: [docs/privacy.md](docs/privacy.md).
Release builds for the Mac App Store: `bash build-app.sh` + the lanes in `fastlane/Fastfile`.

## CLI and API

```bash
speedwidget status            # live status JSON (exit 2 = widget not running)
speedwidget history [hours]   # one JSON line per minute (default 6 h, kept 7 days)
speedwidget events [hours]    # offline / no internet / back online / network switch / failed test (default 24 h)
speedwidget test              # ask the running widget for a speed test now (~262 KB), print the new status
speedwidget --once            # standalone ping + speed test, no widget needed
```

Put it on your PATH with `ln -s "$PWD/build/speedwidget" ~/.local/bin/speedwidget` (or any PATH directory).
App Store version: menu bar icon > *Copy Terminal Command* puts the matching `ln -s` line on your clipboard
(the CLI is the app's own executable, `/Applications/speedwidget.app/Contents/MacOS/speedwidget`).

Files in `~/Library/Application Support/speedwidget/` (App Store version:
`~/Library/Containers/com.franzai.speedwidget/Data/Library/Application Support/speedwidget/`): `status.json` (rewritten on every change), `history.jsonl`,
`events.jsonl`, `widget.log` (plain-text log of every event, test and click).

### Claude Code skill

`skill/SKILL.md` teaches [Claude Code](https://claude.com/claude-code) to answer "how fast / how stable is my
internet, was it down, are we on the hotspot?" from real numbers, and to check the connection before big downloads.
Install: `mkdir -p ~/.claude/skills/connection-status && cp skill/SKILL.md ~/.claude/skills/connection-status/`.

## Good and bad values

| Number | Good | OK | Bad | Source |
|---|---|---|---|---|
| Ping (round trip) | < 100 ms | 100-300 ms | > 300 ms (very bad > 800) | [ITU-T G.114](https://www.itu.int/rec/T-REC-G.114): < 150 ms one-way "essentially transparent", > 400 ms "unacceptable" |
| Download | 5-15 Mbps (Full HD), 15+ very good (4K) | 3-5 Mbps (HD) | < 3 Mbps | [Netflix speed recommendations](https://help.netflix.com/en/node/306) |
| Wi-Fi signal | -67 dBm or better | -70 dBm | -80 weak, -90 unusable | [MetaGeek, Understanding RSSI](https://www.metageek.com/training/resources/understanding-rssi/) |

Quotes and details: [docs/SOURCES.md](docs/SOURCES.md).

## Honest limits

- A 256 KB test cannot reach full speed on fast lines (TCP slow start), so the speed is a **lower bound** there.
  The rate is taken over the second half of the download to reduce this. The chart's real-traffic peaks show what
  your line actually delivered when you used it.
- macOS hides the Wi-Fi network name (SSID) without location permission, so the widget identifies networks by
  type + router address, and the iPhone hotspot by its `172.20.10.x` router.
- Ping uses a TCP handshake, not ICMP, so it works without special permissions; values are comparable to ICMP ping.

## Privacy

The widget only talks to Cloudflare (`1.1.1.1` and `speed.cloudflare.com`). No accounts, no analytics.
All history stays on your Mac.

## Development

```bash
bash build.sh          # compile
bash test.sh           # logic, click, hover, render tests + real network tests (~0.3 MB of data)
bash render-readme.sh  # re-render docs/widget.png from fictional data
```

## License

[MIT](LICENSE)
