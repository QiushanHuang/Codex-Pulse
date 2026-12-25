import test from 'node:test';import assert from 'node:assert/strict';
import {renderPlan,frameFor,previewPacket,normalizeSettings} from '../scripts/keyboard.mjs';
const color={rgba:{red:.5,green:.4,blue:.3,alpha:1}};
const map=ids=>({perKeyMap:{colorCodeMap:Object.fromEntries(ids.map(id=>[id,structuredClone(color)]))}});
const base={infoMap:{PERKEY_KEYBOARD:map([4,20,58,68,83,88]),PERKEY_GKEY:map([1,2,3,4,5]),PERKEY_BRANDING:map([1]),PERKEY_CONSUMER:map([181])}};
const snapshot={generatedAt:100,quotaAt:100,windows:[{bucket:'codex',remaining:55}],tasks:[],events:[]};
const opts={ambientEnabled:true,ambientPreset:'g-ladder',ambientPalette:'glacier',ambientProfile:'balanced',ambientPeriod:12,ambientZones:{gkeys:.8}};
const lowLight={enabled:true,scope:'typing',pattern:'solid',color:'#FFD0A0',brightness:.12};
const rgb=(frame,id)=>frame.infoMap.PERKEY_KEYBOARD.perKeyMap.colorCodeMap[id].rgba;

test('low light works on typing keys without an ambient preset and preserves dedicated status lights',()=>{
 const idle=renderPlan(base,snapshot,101,{}).frames[0];
 const lamp=renderPlan(base,snapshot,101,{lowLight}).frames[0];
 assert.ok(Math.abs(rgb(lamp,4).red-.12)<1e-9);
 assert.deepEqual(rgb(lamp,58),rgb(idle,58));
 assert.deepEqual(rgb(lamp,83),rgb(idle,83));
 assert.deepEqual(lamp.infoMap.PERKEY_GKEY,idle.infoMap.PERKEY_GKEY);
});
test('reactive key frames stay exact at press, and fall back to the chosen low-light color at rest',()=>{
 const settings={...opts,ambientPreset:'splash'};
 const resting=renderPlan(base,snapshot,101,{...settings,lowLight}).frames[0];
 assert.ok(Math.abs(rgb(resting,4).red-.12)<1/255);
 const input={...snapshot,ambientEvents:[{id:4,at:101}]};
 const plain=renderPlan(base,input,101,settings),lit=renderPlan(base,input,101,{...settings,lowLight});
 assert.equal(lit.speed,plain.speed);assert.equal(lit.frames.length,plain.frames.length);
 assert.deepEqual(rgb(lit.frames[0],4),rgb(plain.frames[0],4));
 assert.deepEqual(rgb(lit.frames[0],88),rgb(plain.frames[0],88));
});
test('selected zones constrain the gradient and all-region mode includes the G bank',()=>{
 const selected={...lowLight,scope:'selected',zones:['letters'],pattern:'vertical',color:'#FF0000',endColor:'#0000FF'};
 const frame=renderPlan(base,snapshot,101,{lowLight:selected}).frames[0];
 assert.ok(rgb(frame,4).blue>rgb(frame,20).blue);
 assert.deepEqual(rgb(frame,68),rgb(renderPlan(base,snapshot,101,{}).frames[0],68));
 const global=renderPlan(base,snapshot,101,{lowLight:{...lowLight,scope:'all'}}).frames[0];
 assert.ok(Math.abs(global.infoMap.PERKEY_GKEY.perKeyMap.colorCodeMap[1].rgba.red-.12)<1e-9);
});
test('ambient selection survives normalization with safe fallback',()=>{assert.equal(normalizeSettings(opts).ambientPreset,'g-ladder');assert.equal(normalizeSettings({ambientEnabled:true,ambientPreset:'missing'}).ambientEnabled,false);});
test('idle ambient animates real G slot and preserves protected/unknown slots',()=>{
 const plan=renderPlan(base,snapshot,101,opts);assert.ok(plan.frames.length>1);
 assert.notDeepEqual(plan.frames[0].infoMap.PERKEY_GKEY,plan.frames[15].infoMap.PERKEY_GKEY);
 const old=frameFor(base,snapshot,101,0,{});
 for(const f of plan.frames){assert.deepEqual(f.infoMap.PERKEY_BRANDING,old.infoMap.PERKEY_BRANDING);assert.deepEqual(f.infoMap.PERKEY_CONSUMER,old.infoMap.PERKEY_CONSUMER);assert.deepEqual(f.infoMap.PERKEY_KEYBOARD.perKeyMap.colorCodeMap[58],old.infoMap.PERKEY_KEYBOARD.perKeyMap.colorCodeMap[58]);}
 const packet=previewPacket(plan,101);assert.ok(packet.keys.includes('G1'));assert.ok(packet.keys.includes('4'));
});
test('ambient clock is independent of task state and zero G brightness does not affect letters',()=>{
 const a=renderPlan(base,snapshot,101,opts),b=renderPlan(base,{...snapshot,tasks:[{status:'active'}]},101,opts);
 assert.deepEqual(a.frames[0].infoMap.PERKEY_GKEY,b.frames[0].infoMap.PERKEY_GKEY);
 const dark=renderPlan(base,snapshot,101,{...opts,ambientZones:{gkeys:0}});
 assert.equal(dark.frames[0].infoMap.PERKEY_GKEY.perKeyMap.colorCodeMap[1].rgba.blue,0);
 assert.deepEqual(a.frames[0].infoMap.PERKEY_KEYBOARD.perKeyMap.colorCodeMap[4],dark.frames[0].infoMap.PERKEY_KEYBOARD.perKeyMap.colorCodeMap[4]);
});
test('static ambient retains cached output and legacy config retains old path',()=>{
 const settings={...opts,ambientPreset:'g-jewels'};const a=renderPlan(base,snapshot,101,settings);
 assert.equal(a.frames.length,1);assert.equal(renderPlan(base,snapshot,102,settings,a.key).frames.length,0);
 assert.equal(renderPlan(base,snapshot,101,{}).frames.length,1);
});

test('reactive effects use short current frames rather than stale multi-second playback',()=>{
 const p=renderPlan(base,{...snapshot,ambientEvents:[{id:4,at:100.95}]},101,{...opts,ambientPreset:'splash'});
 assert.equal(p.frames.length,2);assert.equal(p.speed,64);
 const next=renderPlan(base,{...snapshot,ambientEvents:[{id:4,at:100.95}]},101.1,{...opts,ambientPreset:'splash'},p.key);
 assert.notEqual(p.key,next.key);assert.equal(next.frames.length,2);
});

test('reactive preset without recent input lets G HUB play the task animation',()=>{
 const live={...snapshot,tasks:[{status:'active'}]};
 const settings={...opts,ambientPreset:'splash'};
 const first=renderPlan(base,live,100.1,settings);
 assert.equal(first.frames.length,64);
 const unchanged=renderPlan(base,live,100.2,settings,first.key);
 assert.equal(unchanged.frames.length,0);
 const input=renderPlan(base,{...live,ambientEvents:[{id:4,at:100.21}]},100.22,settings,first.key);
 assert.equal(input.frames.length,2);
 const expired=renderPlan(base,{...live,ambientEvents:[{id:4,at:100.21}]},108.3,settings,input.key);
 assert.equal(expired.frames.length,64);
 assert.notEqual(expired.key,input.key);
});
test('nonmoving ambient does not restart an unchanged task animation on a wall-clock segment',()=>{
 const live={...snapshot,tasks:[{status:'active'}]};
 for(const ambientPreset of ['splash','g-jewels']){
  const settings={...opts,ambientPreset};const a=renderPlan(base,live,100.1,settings);
  assert.equal(renderPlan(base,live,105.1,settings,a.key).frames.length,0);
  assert.ok(renderPlan(base,live,105.1,{...settings,otherBrightness:.2},a.key).frames.length>0);
 }
});

test('resting and input playback share functional phase after many cached cycles and input expiry',()=>{
 const live={...snapshot,tasks:[{status:'active'}]};
 const settings={...opts,ambientPreset:'splash',cycleSeconds:12};
 const cached=renderPlan(base,live,100,settings);
 const dt=previewPacket(cached,100).frameSeconds;
 for(const index of [0,3,63,64,131]){
  const at=100+index*dt;
  const streaming=renderPlan(base,{...live,generatedAt:at,ambientEvents:[{id:4,at}]},at,settings,cached.key);
  for(const id of [83,88]) {
   const a=cached.frames[index%64].infoMap.PERKEY_KEYBOARD.perKeyMap.colorCodeMap[id].rgba;
   const b=streaming.frames[0].infoMap.PERKEY_KEYBOARD.perKeyMap.colorCodeMap[id].rgba;
   for(const ch of ['red','green','blue'])assert.ok(Math.abs(a[ch]-b[ch])<1e-8,`phase differs at ${index}/${id}/${ch}`);
  }
 }
 const at=109;
 const streaming=renderPlan(base,{...live,ambientEvents:[{id:4,at:108.999}]},at,settings);
 const resting=renderPlan(base,{...live,ambientEvents:[{id:4,at:100}]},at,settings,streaming.key);
 assert.deepEqual(resting.frames[0].infoMap.PERKEY_KEYBOARD.perKeyMap.colorCodeMap[83],streaming.frames[0].infoMap.PERKEY_KEYBOARD.perKeyMap.colorCodeMap[83]);
});

test('reactive functional alerts keep short-frame scheduling even without key input',()=>{
 const settings={...opts,ambientPreset:'splash'};
 for(const kind of ['reset','completed']){
  const plan=renderPlan(base,{...snapshot,events:[{kind,at:100}]},100.5,settings);
  assert.equal(plan.frames.length,2);assert.equal(plan.pollMs,64);
  const unchanged=renderPlan(base,{...snapshot,events:[{kind,at:100}]},100.501,settings,plan.key);
  assert.equal(unchanged.pollMs,64);
 }
 const resting=renderPlan(base,{...snapshot,tasks:[{status:'active'}]},101,settings);
 assert.equal(resting.pollMs,500);
});

test('reactive playback stops at the last visible response, including short periods',()=>{
 const input={...snapshot,ambientEvents:[{id:4,at:100},{id:20,at:101}]};
 for(const [ambientPreset,period,lifetime] of [
  ['splash',undefined,2.4],['echo',1,1],['g-echo',6,6],['echo',12,8],['heat',1,8],['trail',1,8]
 ]){
  const settings={ambientEnabled:true,ambientPreset,ambientPeriod:period};
  const end=101+lifetime;
  const active=renderPlan(base,input,end-.001,settings);
  assert.equal(active.pollMs,64,ambientPreset);
  const resting=renderPlan(base,input,end+.001,settings,active.key);
  assert.equal(resting.pollMs,500,ambientPreset);
  assert.deepEqual(resting.frames,renderPlan(base,snapshot,end+.001,settings).frames);
  assert.equal(renderPlan(base,input,end+.5,settings,resting.key).frames.length,0);
  const newInput=renderPlan(base,{...input,ambientEvents:[{id:4,at:end+.5}]},end+.5,settings,resting.key);
  assert.equal(newInput.pollMs,64);
  assert.equal(newInput.frames.length,2);
 }
});

test('a finished response restores cached task playback but never shortens an alert',()=>{
 const settings={ambientEnabled:true,ambientPreset:'splash',ambientPeriod:1};
 const input={...snapshot,tasks:[{status:'active'}],ambientEvents:[{id:4,at:100}]};
 const last=renderPlan(base,input,100.99,settings);
 const resting=renderPlan(base,input,101,settings,last.key);
 assert.equal(resting.frames.length,64);
 assert.equal(resting.pollMs,500);
 assert.equal(renderPlan(base,input,103,settings,resting.key).frames.length,0);
 const alert=renderPlan(base,{...input,events:[{kind:'completed',at:100}]},101,settings,last.key);
 assert.equal(alert.pollMs,64);
 assert.equal(alert.frames.length,2);
 assert.equal(alert.mode,'complete-wave');
});

test('stale input after a preset switch and non-interactive keys never start a stream',()=>{
 const running={...snapshot,tasks:[{status:'active'}]};
 for(const ambientPreset of ['warm','g-jewels','echo']){
  const settings={ambientEnabled:true,ambientPreset};
  const first=renderPlan(base,running,100,settings);
  const ambientEvents=ambientPreset==='echo'?[{id:58,at:100},{id:'unknown',at:100}]:[{id:4,at:100}];
  const next=renderPlan(base,{...running,ambientEvents},101,settings,first.key);
  assert.equal(next.pollMs,500,ambientPreset);
  assert.equal(next.frames.length,0,ambientPreset);
 }
});

test('a future input cannot displace a current key at the playback limit',()=>{
 const settings={ambientEnabled:true,ambientPreset:'echo'};
 const events=[{id:4,at:100},...Array.from({length:63},()=>({id:20,at:100}))];
 const played=ambientEvents=>renderPlan(base,{...snapshot,ambientEvents},100.1,settings);
 const expected=played(events);
 assert.deepEqual(played([...events,{id:20,at:101}]).frames,expected.frames);
});

test('an unlit background stops streaming without hiding task or quota signals',()=>{
 const input={...snapshot,tasks:[{status:'active'}],ambientEvents:[{id:4,at:100}]};
 for(const ambientPreset of ['g-ladder','splash']){
  const settings={ambientEnabled:true,ambientPreset,otherBrightness:0};
  const dark=renderPlan(base,input,100,settings);
  assert.equal(dark.pollMs,500);
  assert.equal(dark.frames.length,64);
  assert.equal(rgb(dark.frames[0],4).blue,0);
  assert.ok(rgb(dark.frames[0],58).green>0);
  assert.notDeepEqual(rgb(dark.frames[0],88),rgb(dark.frames[16],88));
  assert.equal(renderPlan(base,input,102.1,settings,dark.key).frames.length,0);
  const visible=renderPlan(base,input,100.25,{...settings,otherBrightness:1},dark.key);
  assert.ok(rgb(visible.frames[0],4).blue>0);
 }
});

test('switching physical input monitoring alone does not restart device playback',()=>{
 const running={...snapshot,tasks:[{status:'active'}]};
 const settings={ambientEnabled:true,ambientPreset:'splash'};
 const first=renderPlan(base,running,100,settings);
 const enabled=renderPlan(base,running,101,{...settings,ambientInputEnabled:true},first.key);
 assert.equal(enabled.frames.length,0);
 assert.equal(renderPlan(base,{...running,ambientEvents:[{id:4,at:101}]},101,{...settings,ambientInputEnabled:true},enabled.key).frames.length,2);
});
