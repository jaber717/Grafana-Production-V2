# NOC — Traffic Wall (release 2.7.0)

Folder **NOC**, uid `noc-traffic-wall`. One long page, traffic only: grand totals, then every device with its total and all its interfaces.
Inbound is drawn up, outbound down. Pickers: Device Type, Devices, Interfaces (same convention as NOC — Network Traffic).

Totals add the **selected** interfaces. With Interfaces = All, traffic crossing several interfaces is counted on each; select the WAN/ISP
interfaces for site traffic.

## Deploy (this dashboard only)

```bash
curl -fsSL -x http://172.20.129.10:8080 https://codeload.github.com/jaber717/Grafana-Production-V2/tar.gz/refs/heads/main | tar xzC /root
/root/Grafana-Production-V2-main/install.sh --traffic-wall
```

## Checked

Grafana 13.2.3 + Zabbix plugin 6.8.0 against the test Zabbix API (`tests/noc/zabbix7-api.mjs`): rendering, pickers, 55 devices, totals within
0.7 % of the raw samples with 3-minute polling. **Not** checked against the production Zabbix.
