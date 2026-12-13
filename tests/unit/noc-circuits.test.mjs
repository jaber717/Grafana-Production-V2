// NOC — Internet / WAN Circuits: static checks of the committed dashboard JSON (no Grafana, no Zabbix).
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const load = (n) => JSON.parse(readFileSync(new URL(`../../dashboards/noc/${n}.json`, import.meta.url), 'utf8'));

for (const [uid, match] of [['noc-internet', 'DIA'], ['noc-wan', 'MPLS|WAN']]) {
  const D = load(uid);
  const vars = Object.fromEntries(D.templating.list.map((v) => [v.name, v]));

  test(`${uid}: circuits come from the description, panels repeat per circuit`, () => {
    assert.equal(D.uid, uid); assert.equal(vars.match.query, match); assert.ok(vars.circuit.multi && vars.circuit.includeAll);
    assert.equal(D.panels.filter((p) => p.repeat === 'circuit').length, 2);
    const m = new RegExp(vars.circuit.regex.slice(1, -1)).exec('Interface GE0/0/0(** Mobily DIA **): Bits received');
    assert.equal(m.groups.value, 'GE0/0/0(** Mobily DIA **)'); assert.equal(m.groups.text, 'Mobily DIA');
  });

  test(`${uid}: nothing mirrored, peaks are never thinned, no port hardcoded`, () => {
    const txt = JSON.stringify(D);
    assert.ok(!txt.includes('negative-Y'));
    assert.ok(!/GE\d\/\d\/\d/.test(txt));
    for (const p of D.panels) assert.ok(p.maxDataPoints >= 10000, p.title);
    for (const p of D.panels.filter((x) => x.title.includes('PEAK'))) assert.deepEqual(p.options.reduceOptions.calcs, ['max']);
  });
}
