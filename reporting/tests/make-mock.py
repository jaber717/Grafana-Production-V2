#!/usr/bin/env python3
"""Builds a TEST-ONLY copy of tests/noc/zabbix7-api.mjs: 45-day history, event.get, and data holes. SIMULATED data, labelled as such in the reports.
usage: make-mock.py ORIGINAL OUT.mjs"""
import sys
src = open(sys.argv[1]).read()
src = src.replace("Math.max(from, till - 7 * 86400)", "Math.max(from, till - 45 * 86400)")
src = src.replace("const OUTPUT_ONLY =", "ALLOWED['event.get'] = ['eventids','groupids','hostids','objectids','source','object','value','severities','time_from','time_till','selectHosts','select_acknowledges','limit','sortfield','sortorder'];\nconst OUTPUT_ONLY =")
extra = r"""
// ---- TEST-ONLY additions (simulated) ----
const NOWS = Math.floor(Date.now() / 1000), DAY0 = NOWS - (NOWS + 10800) % 86400;     // today 00:00 Riyadh
const evs = [];
const hostOf = (n) => hosts.find((h) => h.name === n);
const addEv = (hn, name, sev, start, mins) => { const h = hostOf(hn); if (!h) return; const id = 5000 + evs.length * 2; evs.push({ eventid: String(id), clock: String(start), name, severity: String(sev), r_eventid: mins ? String(id + 1) : '0', hosts: [{ hostid: h.hostid, name: hn }] });
  if (mins) evs.push({ eventid: String(id + 1), clock: String(start + mins * 60), name: 'recovery', severity: '0', r_eventid: '0', hosts: [] }); };
addEv('JED-RTR-04', 'Unavailable by ICMP ping', 4, DAY0 - 86400 + 10 * 3600, 95);
addEv('JED-RTR-03', 'High CPU utilization (over 90% for 5m)', 3, DAY0 - 86400 + 14 * 3600, 20);
addEv('JED-RTR-03', 'High CPU utilization (over 90% for 5m)', 3, DAY0 - 86400 + 15 * 3600, 10);
addEv('JED-FW-05', 'High memory utilization', 2, DAY0 - 86400 + 3600, 30);
addEv('JED-FW-02', 'Link down on WAN1', 5, DAY0 - 3 * 86400 + 5000, 0);
addEv('JED-CORE-SW-01', 'Fan failure', 4, DAY0 - 5 * 86400, 120);
// data holes (icmpping): half-day gap on SW-02 and total absence on SW-05 and intermittent loss on RTR-03
const setGen = (hn, f) => { const it = items.find((i) => i.hostid === hostOf(hn)?.hostid && i.key_ === 'icmpping'); if (it) it.gen = f; };
setGen('JED-ACC-SW-02', (c) => (((c + 10800) % 86400) < 43200 ? null : 1));
setGen('JED-ACC-SW-05', () => null);
setGen('JED-RTR-03', (c) => (Math.floor(c / 3600) % 6 === 0 ? 0 : 1));
"""
src = src.replace("const sessions = new Set();", extra + "\nconst sessions = new Set();", 1)
handler = r"""      if (q.method === 'event.get') {
        let r = evs.filter((x) => (!p.eventids || [].concat(p.eventids).includes(x.eventid)) && (p.time_from === undefined || Number(x.clock) >= Number(p.time_from)) && (p.time_till === undefined || Number(x.clock) <= Number(p.time_till)) && (!p.eventids ? x.severity !== '0' || x.name !== 'recovery' : true));
        r = r.sort((a, c) => Number(c.clock) - Number(a.clock)); if (p.limit) r = r.slice(0, Number(p.limit));
        return ok(r.map((x) => ({ ...pick(x, p.output), ...(p.selectHosts ? { hosts: x.hosts } : {}) })));
      }
      if (q.method === 'problem.get') {"""
assert "      if (q.method === 'problem.get') {" in src
src = src.replace("      if (q.method === 'problem.get') {", handler, 1)
open(sys.argv[2], "w").write(src)
