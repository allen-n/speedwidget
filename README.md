# speedwidget

A macOS **menu bar** network monitor using Apple's built-in `networkQuality` command for manually requested tests.
No desktop card, popover, account, analytics, hosted backend, or third-party dependencies.

## What it measures

Click the menu bar gauge to see:

- Last download and upload throughput in Mbps.
- **Idle latency** in milliseconds, from `networkQuality`.
- **Responsiveness under load** in round-trips per minute (RPM), from `networkQuality`. Higher is better.
- Connection state/network, last-test time, and testing/failure status.

Choose **Run Network Quality Test (data-heavy)** to run `/usr/bin/networkQuality -c -M 30` against Apple's default measurement
service. The runner parses JSON, converts bits/s to decimal Mbps, and enforces a separate 45-second watchdog.
Missing/error results are not reported as zero or success; a partial test can retain the other direction's last good result.

**Full tests are manual only.** Startup, network changes, passive traffic timers, and reopening the menu never run one.
`networkQuality` deliberately loads the connection and can consume substantial data or compete with other traffic.
The runtime limit is **not a byte cap**, and a shortened/incomplete run may not report every metric.
There is no longer a 256 KB/524 KB per-test budget or an automatic three-hour speed test.

### Lightweight background monitoring

- Reads local interface traffic counters every 2 seconds, with no extra network traffic.
- Times a bare TCP handshake to `mensura.cdn-apple.com:443`, roughly once a minute online or every 10 seconds
  while down (~250 bytes per attempt, excluding DNS/OS overhead).
- Tracks offline/no-internet/recovery events and last-hour stability; Mac sleep and network switches aren't outages.
- Reads Wi-Fi band, channel, signal and link rate locally, without requesting SSID/location access.
- Writes local status and per-minute history, retained for 7 days.

The background probe is an **Apple-endpoint reachability check**, not `networkQuality`'s idle-latency or RPM measurement.
A failed system command or malformed result is logged but is not itself proof of an internet outage.

All measurement destinations default to Apple services. The old Cloudflare transfer and public-IP/location lookups
have been removed. Public IP and server location are no longer fetched.

## Install / update locally

Requires macOS with `/usr/bin/networkQuality`, Swift, and the Xcode Command Line Tools (`xcode-select --install`).
Developed on macOS 26+; the system command is available starting in macOS Monterey.

```bash
git clone https://github.com/allen-n/speedwidget.git
cd speedwidget
bash install.sh
```

`install.sh` builds `build/speedwidget` and installs/restarts a LaunchAgent. The app starts at login and restarts if it
crashes. Only the menu bar icon is shown. Re-run `bash install.sh` after changing branches or rebuilding a newer version.

The menu also provides Open at Login (when available), Show Data Folder, Copy Terminal Command, About, and Quit.
Uninstall with `bash uninstall.sh`; your stored history stays intact.

The upstream Mac App Store release has different behavior. This fork's subprocess integration is tested for the
source-installed build; App Store sandbox behavior has not been validated.

## CLI and API

```bash
speedwidget status            # live status JSON; exit 2 if absent/stale
speedwidget history [hours]   # per-minute JSONL (default 6 h, retained 7 days)
speedwidget events [hours]    # connection/test events (default 24 h)
speedwidget test              # explicit data-heavy test in running app; prints status; exit 1 on failure/partial result
speedwidget --once            # explicit standalone networkQuality test; prints normalized JSON
```

Put it on your PATH with `ln -s "$PWD/build/speedwidget" ~/.local/bin/speedwidget` (create that directory first).
The menu's Copy Terminal Command provides the matching command for the running app.

Data lives in `~/Library/Application Support/speedwidget/`: `status.json`, `history.jsonl`, `events.jsonl`, and `widget.log`.
Sandboxed builds use their corresponding container directory.

### Measurement fields and compatibility

- `burstMbps` / `burstAt`: retained download API keys, now representing **native throughput**, not tiny-burst estimates.
- `uploadMbps` / `uploadAt`: last successful native upload result.
- `idleLatencyMs`, `responsivenessRpm`: native idle latency and loaded responsiveness. These are different metrics.
- `pingMs`: separate lightweight background TCP reachability latency; don't relabel it as the native idle result.
- `testCompletedAt`: completion time, ISO 8601 with fractional seconds. `testing` stays true until the child process finishes.
- `measurementSource`: `networkQuality` for native results; `reachability` on background-only history rows.
- `reachabilityBytesToday`: estimated probe traffic only. **`widgetBytesToday` is omitted** because complete native
  test byte usage is unknown. Don't interpret the probe estimate as the app's total traffic.
- Legacy `publicIP` / `cloudflareLocation` status keys remain empty for compatibility; there are no associated requests.

Existing history is kept and remains readable, but old untagged transfer estimates are not restored as Apple results.
New history fields are optional. History aggregates may still include old observations while they're within retention.

### Agent reference

`skill/SKILL.md` documents the CLI. Install it with:

```bash
mkdir -p ~/.claude/skills/connection-status
cp skill/SKILL.md ~/.claude/skills/connection-status/
```

## Development

```bash
bash build.sh          # build source executable
bash test.sh           # parser/process/menu/history/CLI fixtures; loopback probes; no real load tests
bash render-readme.sh  # legacy card renderer, retained only for existing screenshot tools
```

Tests cover malformed/error JSON (including error fields with exit status 0), missing executables, timeout/cancellation,
partial results, legacy history, no automatic full tests, native units, and the absence of a desktop card.
A real full-bandwidth test is deliberately not part of the default suite: run it explicitly from the menu or CLI.

Apple's [network responsiveness overview](https://support.apple.com/en-us/101942) and local `man networkQuality`
explain RPM and the system command. Privacy: [docs/privacy.md](docs/privacy.md). Original project:
[franzenzenhofer/speedwidget](https://github.com/franzenzenhofer/speedwidget).

## License

[MIT](LICENSE)
