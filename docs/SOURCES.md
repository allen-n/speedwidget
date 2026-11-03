# Sources for the good / bad thresholds in the mouse-over texts

Read on 2026-11-03.

## Ping - ITU-T G.114 (05/2003), One-way transmission time

- URL: https://www.itu.int/rec/T-REC-G.114 (copy read: https://www.cs.columbia.edu/~andreaf/new/documents/other/T-REC-G.114-200305.pdf, the PDF is copyrighted and not redistributed here)
- Quote: "if delays can be kept below this figure [150 ms], most applications, both speech and non-speech,
  will experience essentially transparent interactivity."
- Quote: "While delays above 400 ms are unacceptable for general network planning purposes, ..."
- The widget's ping is a TCP handshake = one ROUND trip, so roughly 2x one-way.
  Widget thresholds (round trip): good < 100 ms, OK < 300 ms (~150 ms one-way), bad < 800 ms (~400 ms one-way), very bad above.

## Download - Netflix Help, Internet connection speed recommendations

- URL: https://help.netflix.com/en/node/306
- Quote: HD (720p) "3 Mbps or higher", Full HD (1080p) "5 Mbps or higher", UHD (4K) "15 Mbps or higher".
- Widget thresholds: bad < 3, OK 3-5, good 5-15, very good 15+.

## Wi-Fi signal - MetaGeek, Understanding RSSI

- URL: https://www.metageek.com/training/resources/understanding-rssi/ (read at https://downloads.metageek.com/training/understanding-rssi/)
- Table: -30 dBm "Amazing"; -67 dBm "Very Good" (VoIP/VoWi-Fi, streaming video); -70 dBm "Okay" (email, web);
  -80 dBm "Not Good"; -90 dBm "Unusable".
- Widget thresholds: good >= -67, OK >= -70, weak >= -80, unusable below.

## Widget-defined (no external standard)

Stability score, drops, minutes down, lost pings, failed tests: rules of this widget, explained in the tooltips
and in `Sources/Stability.swift`.
