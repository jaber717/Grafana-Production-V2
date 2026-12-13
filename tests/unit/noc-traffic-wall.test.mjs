// NOC — Traffic Wall: static checks of the committed dashboard JSON (no Grafana, no Zabbix).
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const D = JSON.parse(readFileSync(new URL('../../dashboards/noc/noc-traffic-wall.json', import.meta.url), 'utf8'));

test('identity and layout: one block per device, unique ids', () => {
  assert.equal(D.uid, 'noc-traffic-wall');
  assert.equal(new Set(D.panels.map((p) => p.id)).size, D.panels.length);
  const row = D.panels.find((p) => p.type === 'row');
  assert.equal(row.repeat, 'device'); assert.equal(row.collapsed, false);
});

test('traffic only, every query follows the variables', () => {
  for (const p of D.panels) for (const t of p.targets || []) {
    assert.equal(t.host.filter, '$device'); assert.equal(t.group.filter, '${devtype:raw}'); assert.equal(t.itemTag.filter, '$interface');
    assert.match(t.item.filter, /Bits (received|sent)/);
  }
});

test('outbound is drawn downwards on every graph', () => {
  for (const p of D.panels.filter((x) => x.type === 'timeseries')) {
    const o = p.fieldConfig.overrides.find((x) => x.properties.some((q) => q.id === 'custom.transform' && q.value === 'negative-Y'));
    const re = new RegExp(o.matcher.options.slice(1, -1));
    assert.ok(re.test('Outbound') && re.test('OUT Gi0/1(WAN)')); assert.ok(!re.test('Inbound') && !re.test('IN  Gi0/1(WAN)'));
  }
});
