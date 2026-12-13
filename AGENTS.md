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

`tools/build-noc-circuits.py` is the most recent example to copy.

## Query conventions

- Datasource uid `zabbix-lab` (retargeted at deploy time).
- Host groups come from placeholders: `@@NOC_ALL@@`, `@@NOC_ROUTER@@`, `@@NOC_SWITCH@@`, `@@NOC_FIREWALL@@`.
- Select by names, never by `itemids`, `hostids` or `queryType` 3. No real device or interface names in the JSON.
- Interface traffic items: `Interface <name>(<description>): Bits received` and `...: Bits sent`.
- NOC dashboards have a `devtype` variable (`tests/unit/v2-config.test.mjs` checks it; the two circuit dashboards are exempt).
- Peaks must survive: high `maxDataPoints`, and `trendValue("max")` for long ranges.
- New dashboards draw inbound and outbound above zero (no mirrored negative graphs).

## Adding a dashboard `noc-<name>`

1. `tools/build-noc-<name>.py` and `dashboards/noc/noc-<name>.json`.
2. `tests/check-generator.sh`: add the generator to the copy list and the loop.
3. `tests/unit/noc-<name>.test.mjs` (new); add the uid to the list of other NOC dashboards in `tests/unit/v2-config.test.mjs`.
4. `tests/rhel/acceptance-grafana.sh`: dashboard count and uid list.
5. Single-dashboard deploy: `ALLOWED` in `scripts/update-command-center.mjs`, and a `--<name>` option in `lib/setup.sh`.
6. `docs/NOC-<NAME>.md`, `CHANGELOG.md`, `VERSION`.
7. `node tools/inventory.mjs` to refresh `docs/dashboard-inventory.md`.

## Checks

```bash
node --test tests/unit/*.test.mjs
bash tests/check-generator.sh
bash scripts/release-gate.sh
```

`release-gate.sh` does **not** pass at release 2.8.0: the dashboard inventory is out of date, and the simulated-host step
(`tests/sim/run-sim.sh`) has failing checks, some with old hardcoded dashboard counts. Report the result; do not call it a pass.

## Testing against data

No access to the production Zabbix is assumed. `tests/sim/mock-zabbix.mjs` serves synthetic data for the installer simulation; it has not
been verified for rendering dashboards in a real Grafana. Unit tests do not prove that a panel shows data.
