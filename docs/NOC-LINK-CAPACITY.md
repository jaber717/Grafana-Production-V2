# NOC — Link Capacity

Independent dashboard UID: `noc-link-capacity`. No existing dashboard is changed.

The public default is intentionally unconfigured (N/A, no host matches). Configure one to four independent links in a private JSON file **outside** this repository, in the isolated environment. All names must exactly match the Zabbix group, host and two actual item names (copy them from Zabbix). Traffic items must already be bit/s. No capacity is inferred from interface speed. Example only:

```json
{
  "links": [
    {"label":"Link A","group":"EXAMPLE_GROUP","host":"EXAMPLE_HOST_A","rx_item":"Interface EXAMPLE_A: Bits received","tx_item":"Interface EXAMPLE_A: Bits sent","capacity_bps":50000000000},
    {"label":"Link B","group":"EXAMPLE_GROUP","host":"EXAMPLE_HOST_B","rx_item":"Interface EXAMPLE_B: Bits received","tx_item":"Interface EXAMPLE_B: Bits sent","capacity_bps":40000000000}
  ]
}
```

Capacity is symmetric per link and expressed in bit/s (50 Gbps = 50000000000). Null means unknown and displays N/A without calculating utilization. Each direction uses its own traffic rate; never add RX and TX to determine utilization. No aggregate totals (avoids counting the same packet multiple times).

Use a **non-Git unpacked deployment copy** of this branch/release; do not commit the personalized generated JSON. Save the private config locally, then from that copy:

```bash
python3 tools/build-noc-link-capacity.py --config /path/outside/repo/link-capacity.json
sudo ./install.sh --link-capacity
```

The targeted installer updates only `noc-link-capacity`, using the existing Zabbix datasource and NOC folder. Re-run these two commands after changing capacities. Keep the config across releases. The normal all-dashboard apply/upgrade can replace the personalized dashboard with the public template unless you first regenerate the personalized JSON in that deployment copy; after a full apply, re-run the two targeted commands if needed. For a public reproducibility check, run the generator with no arguments, without any private data. Use Grafana Kiosk mode, 16:9, 3-hour default and 30-second refresh (actual updates follow Zabbix polling). Layout is designed for 1–4 links; actual screen fit and panel rendering must be checked in Grafana. The history legend shows maximum returned sample, not the configured capacity; long-range trends can obscure true peaks. The reference line is capacity, not an alert. Above-capacity percentages remain visible in the separate stat; history uses a soft maximum.

Before production deployment: run the repository unit tests and generator check, then verify the exact items, current rates, zero versus no data, utilization at 0/50/100/>100%, reference line, and 1920x1080 Kiosk rendering on the isolated Grafana instance. Do not give external agents Zabbix credentials.
