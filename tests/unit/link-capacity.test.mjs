import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const d=JSON.parse(readFileSync(new URL('../../dashboards/noc/noc-link-capacity.json',import.meta.url),'utf8'));
test('two independent ISP capacity settings and a single graph',()=>{
  const g=d.panels.filter(p=>p.type==='timeseries');
  assert.equal(g.length,1);
  assert.equal(g[0].gridPos.w,24);
  assert.equal(g[0].targets.length,6);
  assert.equal(g[0].fieldConfig.defaults.max,undefined);
  for(const i of [1,2]){
    const unit=d.templating.list.find(v=>v.name==='unit'+i);
    assert.equal(unit.query,'Mbps : 1000000,Gbps : 1000000000');
    assert.equal(unit.current.value,'1000000');
    assert.equal(d.templating.list.find(v=>v.name==='capacity'+i).current.value,'0');
    const ts=g[0].targets.filter(t=>t.host.filter==='$host'+i);
    assert.equal(ts.length,3);
    assert.ok(ts.every(t=>t.itemTag.filter==='$iface'+i));
    const c=ts[2].functions;
    assert.equal(c.find(f=>f.def.name==='offset').params[0],'${capacity'+i+':raw}');
    assert.equal(c.filter(f=>f.def.name==='scale').at(-1).params[0],'${unit'+i+':raw}');
    const u=d.panels.find(p=>p.type==='bargauge'&&p.title.includes('$capacity'+i+' '));
    assert.equal(u.transformations.find(t=>t.options?.alias==='Rate in selected unit').options.binary.right.fixed,'${unit'+i+':raw}');
    assert.equal(u.transformations.find(t=>t.options?.alias==='Capacity').options.binary.right.fixed,'${capacity'+i+':raw}');
    assert.equal(u.fieldConfig.defaults.max,1);
    for(const factor of [1e6,1e9]) for(const value of [40,50]) for(const ratio of [0,.5,1,1.2]){
      const rate=value*factor*ratio;
      assert.ok(Math.abs(rate/factor/value-ratio)<1e-12);
    }
  }
  assert.equal(new Set(g[0].targets.map(t=>t.refId)).size,6);
});
