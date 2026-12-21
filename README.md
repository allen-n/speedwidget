# speedwidget

A lightweight macOS menu bar monitor that tells you how fast and how stable your internet is.
Built for laptops that live on phone hotspots and hotel Wi-Fi.

This fork runs in the menu bar only: no desktop card or popover.

## Why

Normal speed tests download tens to hundreds of megabytes per run. On a metered hotspot that hurts.
speedwidget measures continuously and spends only a few kilobytes per hour:

| What | How | Data |
|---|---|---|
| Real traffic | reads the kernel's interface byte counters every 2 s | 0 bytes |
| Ping | bare TCP handshake to `1.1.1.1:443` once a minute (every 10 s while down) | ~250 bytes each, ~0.36 MB/day |
| Speed test | 256 KB download followed by 256 KB generated upload to `speed.cloudflare.com`; automatic at most every 3 h, skipped if download traffic already proved the speed; manual any time | ~524 KB per pair |
| Public IP | one ~200 byte `1.1.1.1/cdn-cgi/trace` on network change and every 30 min | tiny |

Routine automatic checks on a healthy connection use roughly 5 MB a day, including up to eight paired tests.
Manual tests and retries add data. `status.json` reports estimated usage, including upload attempts that fail.

## Features

- **Menu bar summary**: current connection, latest successful download and upload estimates, ping, and last-test date/time.
- **Paired speed tests**: Run Speed Test measures download and upload sequentially. A failed direction does not discard the other result.
- **Outage tracking**: *offline* (no network), *no internet* (connected, but 2 pings in a row failed - e.g. a hotspot
  without mobile data), *back online (down 3 min)*. Failed speed tests are logged too: often the first sign of trouble.
- **Stability and connection details via CLI/API**: last-hour stability, drops, Wi-Fi signal/link rate, public IP,
  Cloudflare location, metered connection status, and network type. Sleep and network switches are not outages.
- **Local history**: per-minute traffic, ping, download/upload tests, and connection events, retained for 7 days.
- **API for scripts and AI agents**: `status.json`, JSONL history and a CLI (see below).

## Install

Click the **menu bar icon** to see the current connection, last download/upload estimates, last ping, and last-test date/time.
The summary refreshes whenever you open the menu, without running a test. Testing status or the latest failed test
appears when applicable. The menu also has *Run Speed Test Now*, *Open at Login* (when available), *Show Data Folder*,
*Copy Terminal Command* and *Quit*.

**Mac App Store**: the upstream release retains its original UI. The menu-only/upload changes here apply to builds from this fork.

**From source** (this repo): requires macOS and the Swift compiler from the Xcode Command Line Tools (`xcode-select --install`). No Xcode needed.
Developed and tested on macOS 26 with Swift 6.3.

```bash
git clone https://github.com/allen-n/speedwidget.git
cd speedwidget
bash install.sh
```

`install.sh` builds `build/speedwidget` and installs/restarts a LaunchAgent, so the app starts at login and restarts
if it crashes. Monitoring runs in the background; only the menu bar icon is shown.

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
speedwidget test              # paired down/up test (~524 KB), wait for completion, print status; exit 1 on partial failure
speedwidget --once            # standalone ping + download + upload, no running app needed
```

Put it on your PATH with `ln -s "$PWD/build/speedwidget" ~/.local/bin/speedwidget` (or any PATH directory).
App Store version: menu bar icon > *Copy Terminal Command* puts the matching `ln -s` line on your clipboard
(the CLI is the app's own executable, `/Applications/speedwidget.app/Contents/MacOS/speedwidget`).

Files in `~/Library/Application Support/speedwidget/` (App Store version:
`~/Library/Containers/com.franzai.speedwidget/Data/Library/Application Support/speedwidget/`): `status.json` (rewritten on every change), `history.jsonl`,
`events.jsonl`, `widget.log` (plain-text log of events and tests).

Status keeps the existing `burstMbps`/`burstAt` download fields and adds `uploadMbps`/`uploadAt` and `testCompletedAt`
(ISO 8601 with fractional seconds). Optional `uploadMbps`/`uploadFailed` history fields preserve old history compatibility.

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
  your line actually delivered when you used it (available through history/status).
- Upload is a **small-payload estimate**, calculated from 256 KB divided by the full POST request duration,
  including connection setup, server handling, and latency. It can substantially understate fast links; it is not
  a sustained-capacity measurement. The payload is generated zero bytes, never files or personal data.
- macOS hides the Wi-Fi network name (SSID) without location permission, so the widget identifies networks by
  type + router address, and the iPhone hotspot by its `172.20.10.x` router.
- Ping uses a TCP handshake, not ICMP, so it works without special permissions; values are comparable to ICMP ping.

## Privacy

The widget only talks to Cloudflare (`1.1.1.1` and `speed.cloudflare.com`). No accounts, no analytics.
All history stays on your Mac.

## Development

```bash
bash build.sh          # compile
bash test.sh           # logic/UI, menu-only/CLI and real network tests (several MB of data)
bash render-readme.sh  # render the legacy card from fictional data (not shown by the running app)
```

## License

[MIT](LICENSE)
