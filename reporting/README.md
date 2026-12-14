# Network reporting (v2): daily / weekly / monthly PDF + executive email

Free software only: Grafana OSS 13.2.3, Dashboard Reporter plugin 1.13.2, Grafana Image Renderer 5.12.10, ungoogled-chromium 156 (all from GitHub,
SHA-256 pinned in `install.sh`). Nothing in `main` or in the existing dashboards is changed.

Each report is one email: an HTML executive summary (availability, device health, critical incidents, Internet/WAN peaks, threshold
violations, monitoring coverage) with the detailed Grafana PDFs attached. Asia/Riyadh windows: daily = yesterday, weekly = last full
Friday-Thursday (sent Friday 06:20), monthly = previous month (1st, 06:40).

## Install (typed by hand; every command is short; `<SHA12>` = first 12 characters of the approved commit)

```
export https_proxy=http://<proxy>:8080
cd /root; curl -fL -o p.tgz https://codeload.github.com/jaber717/Grafana-Production-V2/tar.gz/<SHA12>
tar xzf p.tgz; cd Grafana-Production-V2-<SHA12>/reporting
./install.sh preflight
./install.sh stage
./install.sh install --commit <SHA12> --yes-restart
vi /etc/grafana-reporting/reporting.conf
network-report check
./install.sh test-email you@example.com
./install.sh enable
```

| Command | What it does | Touches Grafana? |
|---|---|---|
| `preflight` | read-only checks: versions, disk/inodes, port, conflicts with existing files/services/plugins, GitHub access | no |
| `stage` | download + SHA-256 verify + unpack Chromium/renderer/plugin into `/opt/grafana-reporting`, run Chromium | no |
| `install` | needs `--commit` and `--yes-restart`; asks for the Grafana admin login (hidden prompt); one Grafana restart | yes, once |
| `test-email ADDR` | a real daily report to that address only (`--quick` = summary without PDFs) | no |
| `enable` | turns on the three timers | no |
| `rollback` | removes only what the manifest says was created, verifies Grafana is healthy and equal to the pre-install snapshot | yes, once |
| `status` | manifest, services, timers | no |

`install` refuses to run from a branch or tag download (the folder name must be a commit id and must match `--commit`).

## What protects production

- **Storage:** before every job and before every dashboard, free space (`MIN_FREE_MB` 2048, `MIN_FREE_PCT` 10) and inodes (`MIN_FREE_INODE_PCT` 10) are
  checked on the report directory, `/var`, `/tmp` and the Grafana data directory; below the limits the job stops and mails a notice. Stored reports are
  capped (`MAX_STORAGE_MB` 300) and expire (`RETENTION_DAYS` 60); cleanup runs in a `finally`, so also after a failed render or a failed email.
- **CPU / memory:** jobs run in `netreporting.slice` (CPU weight 20, 2 GB cap), `Nice=19`, idle I/O class, `CPUQuota=60%`, `MemoryMax=512M`;
  the renderer has `CPUQuota=150%`, `MemoryMax=1536M`. One dashboard at a time (`maxRenderWorkers=1`). Before each dashboard the job waits for
  load per CPU <= `MAX_LOAD_PER_CPU` (1.5), `MIN_MEM_MB` (1024) free and a healthy Grafana, else it skips (never adds load to a struggling host).
- **One job at a time:** daily, weekly and monthly share one lock (`LOCK_WAIT` 3600 s); a job that cannot get it mails a notice and exits.
- **Known limit:** the plugin starts its own Chromium inside `grafana-server`'s cgroup. The plugin's remote-Chromium mode did not work in the lab, so that
  one browser is not capped by these units; the protections above (single worker, lock, load/memory gate, disk gate) are what limit it.

## Data rules (what the numbers mean)

All metrics come from Zabbix through the Grafana data source with the Viewer token (`trend.get`, `item.get`, `event.get`).
- Device availability = ICMP samples that were up / samples received. It is computed only if received >= `MIN_COVERAGE` (0.90) of expected samples
  (period / item delay). Fewer samples -> `INCOMPLETE DATA`, none -> `NO DATA`, availability `N/A`. Samples that say "down" are real downtime and are reported.
- Zabbix unreachable or a query failing -> the affected section says `N/A`, the email is marked `INCOMPLETE` (or `[FAILED]` and no report if no data at all).
- Critical incidents = Zabbix problem events with severity >= 4 (`INCIDENT_MIN_SEVERITY`); threshold violations = trigger events with severity >= 2.
  No thresholds or SLA targets are invented by the report. Health shows peaks only.
- Peak utilization is hourly maxima in Mb/s. Capacity and utilization % stay `N/A` until you set `CIRCUIT_CAPACITY=name=Mb/s;...`.
- Dashboards = everything in folder `noc` and sub-folders, minus `EXCLUDE_DASHBOARDS` (default `noc-traffic-wall`) and dashboards tagged `no-report`
  (at most `MAX_DASHBOARDS` 12). A new dashboard in that folder is in the next report with no code change.

## Install facts

- Every artifact is recorded with its SHA-256 in `/var/lib/grafana-reporting/manifest.json`. A path that already exists and is not in the manifest is a
  **conflict**: preflight fails and the installer never overwrites it. Rollback removes only manifest entries (and keeps files you edited).
- Admin login: typed at a hidden prompt, held in a 0600 file in `/dev/shm` for the run, never in arguments, environment or disk. The service account
  `svc-network-report` is Viewer; its token is reused on repeated installs (never a second one).
- Grafana restart: one on install, one on rollback (~30-60 s without dashboards).
- The managed service account `extsvc-mahendrapaipuri-dashboardreporter-app` is created by Grafana itself for the plugin and stays after rollback (inert).

## Tests

See `tests/RESULTS.md`: each result is labelled REAL or SIMULATED, and what was not tested is listed.
