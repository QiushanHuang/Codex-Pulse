import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import {setTimeout as delay} from 'node:timers/promises';
import {DirectSession,directAddress,directBase,directInventory,directPacket} from '../scripts/direct-keyboard.mjs';
import {directPlan,previewPacket} from '../scripts/keyboard.mjs';
import {keys,presets} from '../scripts/ambient-engine.mjs';

const key='hidpp:'+'1'.repeat(32),other='hidpp:'+'2'.repeat(32);
const ready={state:'ready',key},base=directBase();
const sample={generatedAt:101,quotaAt:100,windows:[{bucket:'codex',remaining:62}],tasks:[],events:[]};
const config={keyboardProvider:'hidpp',selectedDeviceKey:key,lighting:false};

function directory(t){
  const dir=fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(),'pulse-hid-')));
  t.after(()=>fs.rmSync(dir,{recursive:true,force:true}));return dir;
}

test('full G913 frame has 110 unique validated addresses with quota, modifiers, numpad, G bank and logo',()=>{
  assert.equal(new Set(keys.map(k=>directAddress(k.id))).size,110);
  for(const [id,expected] of [[49,46],[58,55],[67,64],[83,80],[99,96],[224,104],[231,111],['G1',180],['G5',184],['logo',210]])
    assert.equal(directAddress(id),expected);
  for(const id of [0,3,50,100,135,210,232,'G6','x'])assert.throws(()=>directAddress(id));
  const frame=directPlan(base,sample,101).frames[0];
  const packet=directPacket(frame);
  assert.equal(packet.length,880);
  const colors=new Map(packet.match(/.{8}/g).map(v=>[parseInt(v.slice(0,2),16),v.slice(2)]));
  assert.equal(colors.size,110);assert.equal(colors.get(55),'1affbf');
  assert.equal(colors.get(1),'000000');assert.notEqual(colors.get(210),'000000');
  assert.equal(directPlan(base,sample,101).pollMs,500);
  frame.infoMap.PERKEY_KEYBOARD.perKeyMap.colorCodeMap[58].rgba.green=NaN;
  assert.throws(()=>directPacket(frame));assert.throws(()=>directPacket({}));
});

test('direct plan uses one current frame, all presets, low light, and the shared event priority',()=>{
  for(const preset of presets){
    const plan=directPlan(base,{...sample,tasks:[{status:'active'}],ambientEvents:[{id:4,at:100.8}]},101,
      {ambientEnabled:true,ambientPreset:preset.id});
    assert.equal(plan.frames.length,1);assert.equal(plan.mode,'running');
    assert.equal(directPacket(plan.frames[0]).length,880);assert.equal(previewPacket(plan,101).keys.length,110);
  }
  assert.equal(directPlan(base,{...sample,events:[{kind:'reset',at:100}]},101).mode,'reset-flash');
  const low=directPlan(base,sample,101,{lowLight:{enabled:true}});
  assert.notEqual(directPacket(low.frames[0]),directPacket(directPlan(base,sample,101).frames[0]));
});

test('receiver alone, asleep, ambiguous, foreign and busy devices never become active',()=>{
  for(const state of ['absent','asleep','multiple','unsupported','busy','identity','conflict','access','unexpected']){
    const inv=directInventory({state,key},key,key);
    assert.equal(inv.activeKey,null);
    assert.ok(inv.devices.every(d=>!d.selectable));
  }
  for (const invalid of ['ghub:fixture','hidpp:','invalid',null]) {
    assert.notEqual(directInventory({state:'ready',key:invalid},invalid,invalid).status,'ready');
  }
  assert.equal(directInventory(ready,key).devices[0].selectable,true);
  assert.equal(directInventory(ready,other,key).activeKey,null);
  assert.equal(directInventory(ready,key,key).activeKey,key);
});

test('selection, first ACK, identical frames, watchdog, release and ambiguous recovery are guarded',async t=>{
  const dir=directory(t),calls=[],updates=[];
  let clock=101,ok=false,scanned=ready,fail=false;
  const worker={open:async()=>{},close:async()=>ok,request:async cmd=>{
    if(cmd!=='CHECK')assert.ok(fs.existsSync(path.join(dir,'hidpp-session.json')));
    calls.push(cmd);if(fail)throw Error('no ACK');
  }};
  const session=new DirectSession(dir,{scan:async()=>scanned,clock:()=>clock,write:v=>updates.push(v),bridge:()=>worker});
  await session.refresh(config);await assert.rejects(session.start(other));
  await session.start(key);assert.equal(session.activeKey,null);
  const frame=directPlan(base,sample,101).frames[0];
  assert.equal(await session.send(frame),true);
  assert.equal(updates.at(-1).activeKey,key);assert.equal(await session.send(frame),false);
  clock+=3;await session.refresh(config);assert.equal(calls.length,2);assert.equal(calls[1],'CHECK');
  await assert.rejects(session.release());assert.ok(session.pending);assert.equal(session.activeKey,null);
  scanned={...ready,key:other};await assert.rejects(session.recover());assert.ok(session.pending);
  scanned={state:'busy'};await assert.rejects(session.recover());assert.ok(session.pending);
  scanned=ready;await session.recover();assert.ok(!session.pending);
  await session.refresh(config);await session.start(key);fail=true;
  await assert.rejects(session.send(frame));assert.ok(session.pending);assert.equal(session.activeKey,null);
  ok=true;await session.release();assert.ok(!session.pending);
});

async function waitFor(fn){
  const until=Date.now()+6500;
  while(Date.now()<until){if(fn())return;await delay(50);}
  assert.fail('timed out waiting for simulated worker');
}

test('real Node worker against fake helper: starts off, requires selected keyboard, handles stale data, switch and shutdown',async t=>{
  const dir=directory(t),root=path.join(dir,'Contents'),scripts=path.join(root,'Resources/backend/scripts');
  fs.mkdirSync(scripts,{recursive:true});fs.mkdirSync(path.join(root,'Helpers'));
  const source=fileURLToPath(new URL('../scripts/',import.meta.url));
  for(const file of ['keyboard','ambient-engine','device-adapters','direct-keyboard','runtime-efficiency'])
    fs.copyFileSync(path.join(source,file+'.mjs'),path.join(scripts,file+'.mjs'));
  const file=name=>path.join(dir,name);
  const read=name=>{try{return JSON.parse(fs.readFileSync(file(name+'.json')));}catch{return {};}};
  const write=(name,obj)=>{fs.writeFileSync(file('tmp'),JSON.stringify(obj));fs.renameSync(file('tmp'),file(name+'.json'));};
  fs.writeFileSync(path.join(root,'Helpers/PulseHID'),`#!/usr/bin/env node
const fs=require("node:fs");
const log=s=>fs.appendFileSync(${JSON.stringify(file('calls'))},s+"\\n");
if(process.argv[2]==='scan'){console.log(JSON.stringify(${JSON.stringify(ready)}));process.exit(0);}
log("open");console.log("READY");
require('node:readline').createInterface({input:process.stdin}).on("line",l=>{
 if(l==="STOP"){log("released");console.log("RELEASED END");process.exit(0);}
 if(l!=="CHECK"&&!/^[0-9a-f]{880}$/.test(l))process.exit(2);
 log(l==="CHECK"?"check":"frame");console.log("OK");
});
`,{mode:0o700});
  write('config',config);write('snapshot',{...sample,generatedAt:Date.now()/1000});
  fs.writeFileSync(file('offline.cjs'),`globalThis.WebSocket=class {constructor(){throw Error('Mock G HUB offline')}};`);
  const child=spawn(process.execPath,['--require',file('offline.cjs'),path.join(scripts,'keyboard.mjs'),'run',dir],{stdio:['ignore','ignore','inherit']});
  const end=once(child,'exit');t.after(()=>{if(child.exitCode===null)child.kill('SIGTERM');});
  const events=()=>fs.existsSync(file('calls'))?fs.readFileSync(file('calls'),'utf8'):'';
  await waitFor(()=>{assert.equal(child.exitCode,null);const data=read('keyboard');if(data.status==='error')assert.fail(data.message);return data.status==='off';});
  assert.equal(read('devices').provider,'hidpp');assert.equal(events(),'');
  write('config',{...config,lighting:true,selectedDeviceKey:other});
  await waitFor(()=>read('keyboard').status==='error');assert.equal(events(),'');
  write('config',{...config,lighting:true});
  await waitFor(()=>read('devices').activeKey===key&&read('keyboard').status==='connected');
  assert.equal(read('keyboard').provider,'hidpp');assert.equal(events(),'open\nframe\n');
  write('snapshot',{...sample,generatedAt:1});
  await waitFor(()=>read('keyboard').status==='stale');assert.ok(events().endsWith('released\n'));
  assert.ok(!fs.existsSync(file('hidpp-session.json')));
  write('snapshot',{...sample,generatedAt:Date.now()/1000});
  await waitFor(()=>read('devices').activeKey===key);
  write('config',{...config,keyboardProvider:'ghub',selectedDeviceKey:null});
  // The helper records STOP before the parent has consumed its reply. Only the
  // provider change is published after the parent has finished releasing the lock.
  await waitFor(()=>read('keyboard').provider==='ghub');
  assert.equal(events().split('released').length,3);
  assert.ok(!fs.existsSync(file('keyboard.lock')));
  assert.ok(!fs.existsSync(file('hidpp-session.json')));
  write('config',{...config,lighting:true});
  await waitFor(()=>read('devices').activeKey===key);
  child.kill('SIGTERM');assert.equal((await end)[0],0);
  assert.equal(events().split('released').length,4);
  assert.ok(!fs.existsSync(file('hidpp-session.json'))&&!fs.existsSync(file('keyboard.lock')));
});
