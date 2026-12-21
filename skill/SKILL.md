---
name: connection-status
description: Use when asked about this Mac's internet speed, upload, latency, responsiveness, outages, stability, hotspot or metered status, or whether a large transfer is appropriate. Read the local speedwidget CLI before guessing.
---

# connection-status (speedwidget API)

This fork is a menu bar monitor using Apple's `networkQuality` for explicitly requested full tests.
Read existing measurements first; never claim speed or responsiveness without returned tool output and timestamps.

## Commands

| Command | Network impact | Result |
|---|---|---|
| `speedwidget status` | No new test | Live status JSON; exit 2 means absent/stale (>3 min) |
| `speedwidget history [hours]` | None | Per-minute JSONL (default 6 h, retained 7 days) |
| `speedwidget events [hours]` | None | Connection and test events (default 24 h) |
| `speedwidget test` | **Potentially substantial** | Manual native test in running app; waits up to 65 s, prints completed status; exit 1 on failed/partial result |
| `speedwidget --once` | **Potentially substantial** | Standalone native test; normalized JSON, exit 1 on failed/partial result |

Full tests are **manual only**. Do not run one automatically just because results are old, especially on a hotspot
or metered connection. Confirm bandwidth use is acceptable first. The 30-second native runtime limit is not a byte cap.
There is no longer a fixed 256 KB/524 KB test budget or automatic three-hour test.

## Interpret the fields

- `burstMbps`, `burstAt`: legacy download keys, now native throughput in Mbps. Not a small-burst lower-bound estimate.
- `uploadMbps`, `uploadAt`: last successful native upload throughput and time.
- `idleLatencyMs`: native idle latency in milliseconds; lower is better.
- `responsivenessRpm`: native loaded responsiveness in round-trips per minute; higher is better. It is **not idle ping**.
- `pingMs`: separate lightweight background Apple TCP reachability probe latency, not the native idle-latency result.
- `measurementSource`: `networkQuality` for full tests. Background-only history rows use `reachability`.
- `testCompletedAt`: ISO 8601 time with fractional seconds. `testing` is true while the process is running.
- `lastFailedTest`, `lastFailedTestAt`: latest failure. Tool/JSON errors do not by themselves prove the internet is down.
  A partial result may preserve an older successful direction, so quote per-direction timestamps.
- `state`: `online`, `noInternet` (network connected, reachability probe failed), or `offline` (no usable network).
- `network`, `interface`, `kind`, `gateway`, `metered`, `iPhoneHotspot`, `wifi`: local connection/radio facts.
  Wi-Fi `linkMbps` is the radio link rate, **not internet throughput**.
- `stability`: background-probe/connection history rating, not the native RPM classification.
- `last6h`: local history aggregates; retained older observations may use the previous measurement method.
- `reachabilityBytesToday`: estimated background probe bytes only. **`widgetBytesToday` is omitted** because total
  networkQuality data use is unknown. Never quote probe bytes as total app usage.
- Legacy `publicIP` and `cloudflareLocation` are empty; this fork does not fetch them.

Existing untagged history is preserved but is not restored as Apple throughput. Missing metrics are unknown, not zero.

## Operational notes

Source-install data: `~/Library/Application Support/speedwidget/` (`status.json`, `history.jsonl`, `events.jsonl`, `widget.log`).
Use `build/speedwidget` directly or the executable installed on PATH. Sandboxed builds have a separate container directory.

If the monitor is not running, restart the source-installed LaunchAgent:

```bash
launchctl kickstart -k gui/$(id -u)/io.github.franzenzenhofer.speedwidget
```

Or re-run `bash install.sh` from https://github.com/allen-n/speedwidget. No Cloudflare measurement calls are made;
full tests use Apple's default service and background probes connect to `mensura.cdn-apple.com:443`.
