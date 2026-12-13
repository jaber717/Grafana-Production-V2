# AGENTS.md

Grafana OSS 13.2.3 + Zabbix plugin (alexanderzobnin) 6.8.0, Zabbix 7.0. Versions are pinned in `VERSIONS.env` and `plugins/plugins.txt`.
The committed dashboard JSON is what gets deployed.

## Hard rules

- Never touch the original repository `jaber717/Grafana`.
- This repository is public: no passwords, tokens, internal IPs or real host names in any new content.
- Do not deploy to production. Do not push to `main` without the owner's approval.
- Do not invent SLA targets, thresholds or circuit capacities. Ask.
- Do not change dashboards the task does not name.
- In your report, say what you ran, what failed and what you did not test (above all: production Zabbix).

## Dashboards are generated

Edit the generator, run it, commit both. Never hand-edit the JSON.

| Generator | Output in `dashboards/` |
|---|---|
| `tools/build-noc-dashboards.py` | `noc-device-health`, `noc-wan-overview` |
| `tools/build-noc-command-center.py` | `noc-command-center` |
| `tools/build-noc-network-traffic.py` | `noc-network-traffic` |
| `tools/build-noc-traffic-wall.py` | `noc-traffic-wall` |
| `tools/build-noc-circuits.py` | `noc-internet`, `noc-wan` |
| `tools/netflow/generate.mjs` | `netflow/*` |

Start a new dashboard from `tools/noc-dashboard-template.py`; `tools/build-noc-circuits.py` is a fuller example.

## Query conventions

- Datasource uid `zabbix-lab` (retargeted at deploy time).
- Host groups come from placeholders: `@@NOC_ALL@@`, `@@NOC_ROUTER@@`, `@@NOC_SWITCH@@`, `@@NOC_FIREWALL@@`.
- Select by names, never by `itemids`, `hostids` or `queryType` 3. No real device or interface names in the JSON.
- Interface traffic items: `Interface <name>(<description>): Bits received` and `...: Bits sent`.
- Use the template's `devtype` variable unless the dashboard picks devices another way (as the circuit dashboards do).
- Peaks must survive: high `maxDataPoints`, and `trendValue("max")` for long ranges.
- New dashboards draw inbound and outbound above zero (no mirrored negative graphs).

## Adding a NOC dashboard

1. `cp tools/noc-dashboard-template.py tools/build-noc-<name>.py`; set `UID` (`noc-<name>`), `TITLE` (`NOC — ...`), `DESCRIPTION`
   and `panels()`; run `python3 tools/build-noc-<name>.py`.
2. `node tools/inventory.mjs`
3. Add a `CHANGELOG.md` entry and bump the minor number in `VERSION`.
4. Run the checks, commit, open a pull request. The owner merges it.
5. Tell the owner the deploy step: download `main` on the server, then `./install.sh --dashboard noc-<name>`.

Nothing else needs editing: the generator check, the invariants test (`tests/unit/noc-generic.test.mjs`), the test counts and the
single-dashboard deploy all find `dashboards/noc/*.json` by themselves. A full `install.sh` run includes it too.

## Checks

```bash
node --test tests/unit/*.test.mjs
bash tests/check-generator.sh
bash scripts/release-gate.sh
```

All three must pass. The gate's simulated-host step needs root and `unshare -m`; where that is not available it is reported
`SKIPPED`, which is not a pass: say so in the report.

## Testing against data

No access to the production Zabbix is assumed. `tests/sim/mock-zabbix.mjs` serves synthetic data for the installer simulation; it has not
been verified for rendering dashboards in a real Grafana. Unit tests do not prove that a panel shows data.
