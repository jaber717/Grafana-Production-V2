# NOC — Internet Circuits / NOC — WAN Circuits (release 2.8.0)

Folder **NOC**, uids `noc-internet` and `noc-wan`. Per dashboard: class PEAK inbound/outbound (peak of the sum), value now, class total, then
each circuit with its own PEAK and graph. Nothing is drawn below zero. Default range 24 h.

Circuits = router interfaces (host name contains `RTR` or `ROUTER`) whose **description** matches the *Match description* box
(Internet `DIA`, WAN `MPLS|WAN`). Untick an unwanted one under *Circuits*, or change the box if your descriptions use other words.

Totals add the circuits sample-for-sample inside the same poll window. Ranges over 7 days use Zabbix trends: each circuit's peak is the hourly
maximum, and the total peak is then an upper bound.

## Deploy (these two dashboards only)

```bash
curl -fsSL -x http://172.20.129.10:8080 https://codeload.github.com/jaber717/Grafana-Production-V2/tar.gz/refs/heads/main | tar xzC /root
/root/Grafana-Production-V2-main/install.sh --circuits
```

## Checked

Grafana 13.2.3 + Zabbix plugin 6.8.0 against the test Zabbix API with made-up traffic: peaks equal the raw samples over 24 h. The long-range
test needed the test API to accept `sortfield` on `trend.get`. **Not** checked against the production Zabbix.
