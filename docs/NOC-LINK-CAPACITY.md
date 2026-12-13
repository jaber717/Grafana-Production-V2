# NOC — Link Capacity

Independent dashboard UID: `noc-link-capacity`. Two links side by side, 16:9 wallboard, 3-hour default, 30-second refresh. No other dashboard is changed.

After installing this dashboard alone, select Device Type, then the Device and Interface for each link independently. The dropdowns use the repository's Zabbix host and interface-tag discovery; traffic names match the existing template (`Interface …: Bits received`, `Interface …: Bits sent`). The selected interface must expose these two items in bit/s.

In **Max (Gbps)** enter the real provisioned capacity for each link, e.g. 50 and 40 (illustrative only), or 0.5 for 500 Mbps. Use positive decimals without unit suffixes, commas, or expressions. Zero means not configured. Do not use a negative or nonnumeric value. No physical speed or actual capacity is assumed. Select independent links deliberately; no aggregate is calculated. Save the dashboard with current variable values if Grafana offers that option, or bookmark the URL after selecting the values. A repository reimport may reset saved variables; keep the bookmarked configuration in the private environment, not GitHub.

Current values use the latest non-negative sample in the last 15 minutes. Utilization is the current rate divided by the entered capacity for each direction independently; the normalized bars use a fixed 0–100% scale. History shows both directions above zero, peak in the legend, and a dashed capacity reference derived from the RX series. The reference is unavailable without RX samples, not a fabricated measurement. The graph has no hard upper bound.

After review and merge, use the existing single-dashboard installation:
```bash
sudo ./install.sh --dashboard noc-link-capacity
```

Use Kiosk Mode for the display. Verify on Grafana/Zabbix: the dropdowns resolve the exact real items; current zero is different from no data; the two independent capacity textboxes update the percentage and reference; 0 capacity yields N/A for utilization; >100% remains visible; and the 1920×1080 layout fits. The Zabbix plugin variable-in-function interpolation and Grafana transformations must be checked with the deployed versions. Do not deploy to production until validated.
