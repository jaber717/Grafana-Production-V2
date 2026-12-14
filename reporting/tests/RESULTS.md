# Test results (lab, 14 Dec 2026)

REAL = the real component ran. SIMULATED = a stand-in ran. Nothing here ran against production Zabbix or production Grafana.

Lab: Grafana OSS 13.2.3 (real, RPM from the project's own release bundle) + real Dashboard Reporter 1.13.2 + real Image Renderer 5.12.10 +
real ungoogled-chromium 156 + the repository's 7 NOC dashboards; **Zabbix is a mock** (`tests/noc/zabbix7-api.mjs`, extended by `tests/make-mock.py` with
event.get, history beyond 7 days and deliberate data gaps); SMTP is a local sink (real SMTP protocol); host = Ubuntu 24.04 sandbox, not RHEL 9.

| # | Test | Result | Label |
|---|---|---|---|
| 1 | Installer preflight / stage / install / repeat install / rollback / reinstall | pass | REAL installer, SIMULATED host layout (files under a prefix, `systemctl` stubbed) |
| 2 | Rollback leaves Grafana healthy and dashboards, data sources, plugins, alert rules, users, service accounts equal to the pre-install snapshot; negative test (snapshot taken after install) is detected | pass | REAL |
| 3 | Pre-existing plugin, service account, unsigned-plugin setting, drop-in, `/usr/local/bin/chromium`, provisioning file untouched (sha256 before/after) | pass | REAL |
| 4 | Pre-existing path of ours is reported as CONFLICT and never overwritten; pre-existing user grafana-report detected | pass | REAL |
| 5 | Admin password and token never in any process argument (~30,000 samples of /proc/*/cmdline during install) | pass | REAL |
| 6 | Repeat install reuses the token (no new token) | pass | REAL |
| 7 | Install refuses a branch-named folder, a wrong `--commit`, a missing `--commit`, and a missing `--yes-restart` | pass | REAL |
| 8 | systemd 255 as PID 1 (namespace): `systemd-analyze verify` of units, `calendar` of the three timers (Asia/Riyadh) | pass | REAL systemd |
| 9 | `network-report@daily.service` run by real systemd as user grafana-report: slice, `CPUQuota=60%`, `MemoryMax=512M`, `Nice=19`, journal lines | pass (exit 2 = INCOMPLETE because the simulated data has gaps) | REAL systemd, lab-only `ProtectHome=read-only` drop-in |
| 10 | `kill -9` of the service mid-render: lock released, next run succeeds; `systemctl stop` (SIGTERM): lock released, no `.part` left | pass | REAL |
| 11 | Storage guard on a REAL full tmpfs (20 MB): job stops before rendering, failure notice mailed; inode exhaustion guard; filesystem filling DURING a run: remaining dashboards skipped, mail sent, no crash | pass (found + fixed a start-up guard bug) | REAL |
| 12 | Report cap and retention cleanup (13 sets, 345 MB -> 86 MB; 100-day-old set removed) | pass | REAL |
| 13 | Load gate and memory gate (real /proc values): job skipped, notice mailed | pass | REAL |
| 14 | Shared lock: second job gives up after `LOCK_WAIT`; another waits and then runs | pass | REAL |
| 15 | Grafana down: job waits for the gate, then SKIPPED with notice | pass | REAL |
| 16 | Image renderer down: per-render timeout, `[INCOMPLETE]` mail without that PDF | pass (found + fixed a 15-minute hang) | REAL |
| 17 | SMTP down: PDF kept, FAILED, exit 1; next run fine | pass | REAL |
| 18 | Zabbix down: no PDFs, `[FAILED]` notice naming the data-source failure | pass | SIMULATED Zabbix |
| 19 | Daily (13 Dec), weekly (4-10 Dec, produced Fri 11 Dec), monthly (Nov) runs: 6 real PDFs each + executive HTML, mailed | pass; marked `[INCOMPLETE]` as designed because the simulated data holds 1 device with no data and 1 with 50% coverage | REAL rendering, SIMULATED data |
| 20 | Coverage logic: 100% down device -> availability 0%; intermittent -> 83.33%; 50% coverage -> `INCOMPLETE DATA`, availability N/A; no samples -> `NO DATA` | pass | SIMULATED data |
| 21 | Dashboard auto-discovery: a new dashboard in folder `noc` appears in the next report; tag `no-report` excludes it; a nested folder is included | pass | REAL Grafana |
| 22 | Executive HTML rendered in Chromium and inspected | pass | REAL render |
| 23 | Python 3.9 syntax of the scripts; IP/secret scan of `reporting/` | pass | REAL |
| 24 | Repo checks: `node --test tests/unit/*.test.mjs` 61/61, `tests/check-generator.sh` pass | pass | REAL |

## Not tested

- **SELinux** (no SELinux in the sandbox kernel). After the first `test-email` on RHEL with Enforcing: `ausearch -m avc -ts recent`.
- **RHEL 9.7**: real Chromium shared-library set, RPM-managed Grafana, `systemctl restart grafana-server`, FortiProxy SSL inspection and its 190 MiB limit (resume logic exists, not exercised).
- **Production Zabbix**: item names (ICMP item key `icmpping`, CPU/memory item names, interface descriptions `DIA` / `MPLS|WAN`), whether the Grafana Zabbix data source forwards
  `event.get` and `trend.get` for a Viewer token, trend retention, event volume. Sections that cannot be read show N/A and mark the mail INCOMPLETE.
- **Real SMTP relay** (auth/TLS).
- **Remote Chromium** for the plugin: tried, failed in the lab ("no dashboard data"); the plugin's own Chromium therefore stays in grafana-server's cgroup.
- `scripts/release-gate.sh` fails in this sandbox (also with `reporting/` removed); cause not diagnosed.
