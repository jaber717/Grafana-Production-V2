# Network reporting (PDF by email)

Renders EXISTING NOC dashboards to PDF with the Dashboard Reporter plugin and emails them. Daily (yesterday), weekly (full Friday-Thursday, produced Friday), monthly (previous month on the 1st), all in Asia/Riyadh.

Steps on the Grafana host (as root):
1. `export https_proxy=http://PROXY:PORT`
2. fetch this branch: `curl -fsSL https://codeload.github.com/jaber717/Grafana-Production-V2/tar.gz/refs/heads/reporting-lab | tar xzC /root`
3. `bash /root/Grafana-Production-V2-reporting-lab/reporting/install.sh --check`   (read-only)
4. `... install.sh --stage`   (downloads, verifies SHA-256, tests Chromium; no Grafana change)
5. put one line `user:password` of a Grafana admin in /root/.grafana-admin (chmod 600), then `... install.sh --install --yes-restart` (ONE Grafana restart)
6. edit /etc/grafana-reporting/reporting.conf (MAIL_FROM, MAIL_TO, SMTP_HOST), `network-report check`, `... install.sh --test-send ADDR`, then `... install.sh --enable-timers`

Undo: `rollback.sh --yes-restart` (one Grafana restart). Existing dashboards, data sources and alerts are never modified; install.sh saves a before/after snapshot to prove it.

Rules built in: Viewer-only service account; Zabbix canary (no data = report not sent, failure notice instead); a dashboard that cannot be read or rendered is named in the email as N/A, never dropped silently; SLA targets and circuit capacities stay N/A until verified; TLS is never disabled.
Not covered: US Letter landscape (plugin fixed), first render after a Grafana restart can fail once (retried), Chromium is one major behind Chrome stable.
