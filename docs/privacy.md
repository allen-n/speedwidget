# speedwidget privacy policy — Apple measurement fork

Last updated: 2026-12-21

This fork has no account, analytics, tracking, advertising, or server of its own.

## What stays on your Mac

Measurements, connection events, status/history JSON, and logs stay in the app's Application Support directory.
Per-minute history is retained for 7 days. The app does not upload these files to an application backend.

## Network connections

- A manually requested test launches macOS `/usr/bin/networkQuality` with JSON output and a 30-second runtime limit.
  It uses Apple's default measurement configuration/service; the app does not supply a custom test server.
- Lightweight background connectivity checks make a bare TCP connection to `mensura.cdn-apple.com:443`, then close it.
  Normal DNS resolution and operating-system networking also apply.
- Local interface counters and Wi-Fi radio details are read from macOS without an external request.

Apple's service sees your public IP and the test traffic. Apple's privacy policy applies:
https://www.apple.com/legal/privacy/. Full networkQuality tests can send/receive substantial data and affect
other traffic; they run only when explicitly requested. A runtime limit does not impose a byte budget.

There are no Cloudflare speed-test or public-IP/location requests in this version. Legacy public-IP/location status
properties remain empty. Background probe byte estimates do not include the native test's unknown total traffic.

## Wi-Fi details

Wi-Fi band, channel, signal strength, and link rate are read locally. The app does not request location permission
or use the Wi-Fi network name (SSID).

## Contact

Questions about this fork: https://github.com/allen-n/speedwidget/issues
