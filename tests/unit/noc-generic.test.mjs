// Invariants every dashboard in dashboards/noc/ must meet, so a new one is checked without writing a new test.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { join, resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const DIR = join(resolve(dirname(fileURLToPath(import.meta.url)), '../..'), 'dashboards', 'noc');
const files = readdirSync(DIR).filter((f) => f.endsWith('.json'));
const flat = (panels) => (panels || []).flatMap((p) => [p, ...flat(p.panels)]);

for (const file of files) {
  test(`noc invariants: ${file}`, () => {
    const d = JSON.parse(readFileSync(join(DIR, file), 'utf8'));
    assert.equal(`${d.uid}.json`, file, 'uid = file name');
    assert.match(d.uid, /^noc-[a-z0-9-]+$/);
    assert.match(d.title, /^NOC — /);
    assert.ok((d.tags || []).includes('noc'), 'tag "noc"');
    const panels = flat(d.panels);
    assert.equal(new Set(panels.map((p) => p.id)).size, panels.length, 'panel ids are unique');
    const boxes = d.panels.filter((p) => p.gridPos);
    for (const [i, a] of boxes.entries()) {
      assert.ok(a.gridPos.x >= 0 && a.gridPos.x + a.gridPos.w <= 24, `${a.title}: inside the 24 columns`);
      for (const b of boxes.slice(i + 1)) {
        const [p, q] = [a.gridPos, b.gridPos];
        const overlap = p.x < q.x + q.w && q.x < p.x + p.w && p.y < q.y + q.h && q.y < p.y + p.h;
        assert.ok(!overlap, `panels overlap: "${a.title}" and "${b.title}"`);
      }
    }
    const defined = new Set((d.templating?.list || []).map((v) => v.name));
    for (const p of panels) {
      for (const t of p.targets || []) {
        if (t.datasource?.type === 'alexanderzobnin-zabbix-datasource') assert.equal(t.datasource.uid, 'zabbix-lab', `${p.title}/${t.refId}: datasource uid`);
        for (const key of ['group', 'host', 'item', 'itemTag']) {
          for (const [, name] of String(t[key]?.filter ?? '').matchAll(/\$\{?([a-zA-Z]\w*)/g)) {
            assert.ok(name.startsWith('__') || defined.has(name), `${p.title}/${t.refId}: variable $${name} is not defined`);
          }
        }
      }
    }
  });
}
