import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';

const generator = 'tools/build-noc-link-capacity.py';
const fake = (i, capacity) => ({
  label: 'Example ' + i, group: 'TEST_GROUP', host: 'TEST_HOST_' + i,
  rx_item: 'Interface TEST/1 (example): Bits received',
  tx_item: 'Interface TEST/1 (example): Bits sent', capacity_bps: capacity,
});

function generate(links) {
  const dir = mkdtempSync(join(tmpdir(), 'link-capacity-'));
  try {
    const cfg = join(dir, 'links.json'), out = join(dir, 'dashboard.json');
    const args = [generator, '--output', out];
    if (links !== undefined) {
      writeFileSync(cfg, JSON.stringify({links}));
      args.push('--config', cfg);
    }
    const run = spawnSync('python3', args, {encoding: 'utf8'});
    if (run.status !== 0) return {status: run.status, stderr: run.stderr};
    return {status: 0, dashboard: JSON.parse(readFileSync(out, 'utf8')), raw: readFileSync(out, 'utf8')};
  } finally { rmSync(dir, {recursive: true, force: true}); }
}

test('public wallboard reproduces committed JSON and has no production queries or capacity', () => {
  const r = generate();
  assert.equal(r.status, 0, r.stderr);
  assert.equal(r.raw, readFileSync('dashboards/noc/noc-link-capacity.json', 'utf8'));
  assert.equal(r.dashboard.uid, 'noc-link-capacity');
  for (const p of r.dashboard.panels) for (const t of p.targets || []) {
    for (const f of ['group','host','item']) assert.equal(t[f].filter, '/^(?!)$/');
  }
});

test('per-link capacity drives gauge, history reference and utilization independently', () => {
  const r = generate([fake(1, 50e9), fake(2, 40e9)]);
  assert.equal(r.status, 0, r.stderr);
  for (const [i, cap] of [50e9, 40e9].entries()) {
    const [gauge, util, history] = r.dashboard.panels.slice(i*3,i*3+3);
    assert.equal(gauge.fieldConfig.defaults.max, cap);
    assert.equal(history.fieldConfig.defaults.custom.axisSoftMax, cap);
    assert.equal(history.fieldConfig.defaults.max, undefined);
    assert.equal(history.fieldConfig.defaults.thresholds.steps[1].value, cap);
    assert.equal(util.fieldConfig.defaults.unit, 'percentunit');
    for (const t of util.targets) {
      const scale = Number(t.functions.find(f => f.def.name === 'scale').params[0]);
      for (const fraction of [0, .5, 1, 1.25]) assert.ok(Math.abs(cap*fraction*scale-fraction)<1e-12);
      assert.equal(t.host.filter, '/^TEST_HOST_' + (i+1) + '$/');
      assert.ok(t.item.filter.startsWith('/^Interface'));
    }
  }
});

test('null capacity does not produce utilization or an auto-scaled gauge', () => {
  const r = generate([fake(1, null)]);
  assert.equal(r.status, 0, r.stderr);
  assert.equal(r.dashboard.panels[0].type, 'stat');
  assert.equal(r.dashboard.panels[1].type, 'text');
  assert.equal(r.dashboard.panels[2].fieldConfig.defaults.thresholds, undefined);
});

test('one to four slots do not overlap and invalid capacity or duplicates are refused', () => {
  for (let n=1;n<=4;n++) {
    const r=generate(Array.from({length:n},(_,i)=>fake(i+1, 50e9)));
    assert.equal(r.status,0,r.stderr);
    const ps=r.dashboard.panels;
    assert.equal(ps.length, n*3);
    assert.equal(new Set(ps.map(p=>p.id)).size,ps.length);
    for (const [i,p] of ps.entries()) {
      const a=p.gridPos;
      assert.ok(a.x+a.w<=24 && a.y+a.h<=22);
      for (const q of ps.slice(i+1)) {
        const b=q.gridPos;
        assert.ok(a.x+a.w<=b.x || b.x+b.w<=a.x || a.y+a.h<=b.y || b.y+b.h<=a.y);
      }
    }
  }
  for (const invalid of [[fake(1,0)], [fake(1,-1)], [fake(1,1),fake(1,2)], []]) assert.notEqual(generate(invalid).status,0);
});
