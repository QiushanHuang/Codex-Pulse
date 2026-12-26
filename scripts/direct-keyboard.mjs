// The native helper only understands LIGHTSPEED discovery and complete G913
// frames. A separate namespace prevents reuse of a G HUB runtime identifier.
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {execFile, spawn} from 'node:child_process';
import {createInterface} from 'node:readline';
import {promisify} from 'node:util';
import {keys} from './ambient-engine.mjs';

const folder=path.dirname(fileURLToPath(import.meta.url));
const binary=path.basename(path.dirname(folder))==='backend'
  ? path.resolve(folder,'../../../Helpers/PulseHID')
  : path.resolve(folder,'../build/Codex Pulse.app/Contents/Helpers/PulseHID');
const execute=promisify(execFile);
const validKey=key=>typeof key==='string' && /^hidpp:[0-9a-f]{32}$/.test(key);
const recoveryHint='无法确认直连灯光已归还。请退出其他灯控软件，将原键盘关机再开机，唤醒后重新查找。';
const reasons={
  absent:'未找到 G913。请插入 LIGHTSPEED 接收器并切换到无线模式。',
  asleep:'已识别 G913 接收器，键盘未回应。请打开电源、选择 LIGHTSPEED 并轻按 Shift。',
  access:'无法访问接收器。请检查 USB 连接和 macOS 设备访问权限。',
  identity:'G913 身份未核实，已停止直连。请唤醒原键盘后重新查找。',
  multiple:'检测到多台 G913。请只保留目标键盘的接收器后再试。',
  unsupported:'当前键盘的固件或键位不匹配，未接管灯光。',
  conflict:'请退出 G HUB 或其他灯控软件后重新查找。无需卸载。',
  busy:'键盘当前由其他软件控制或未在板载模式。请退出其他灯控软件，必要时将键盘关机再开机。',
  ready:'已核对 G913 全尺寸键位。只临时控制灯光，保留板载模式、宏键及硬件省电设置。',
  unavailable:'直连助手不可用，请检查本机应用是否完整。'
};

export function directAddress(id) {
  if(id==='logo')return 210;
  if(typeof id==='string' && /^G[1-5]$/.test(id))return 179+Number(id[1]);
  if(Number.isInteger(id) && id>=4 && id<=101 && id!==50 && id!==100)return id-3;
  if(Number.isInteger(id) && id>=224 && id<=231)return id-120;
  throw Error('G913 键位不匹配');
}

const slots=keys.map(key=>({
  address:directAddress(key.id),slot:key.id==='logo'?'PERKEY_BRANDING':key.slot??'PERKEY_KEYBOARD',
  index:key.id==='logo'?'1':key.slotKey??String(key.id)
}));

export function directBase(){
  const base={infoMap:{}};
  for(const {slot,index} of slots){
    base.infoMap[slot]??={perKeyMap:{colorCodeMap:{}}};
    base.infoMap[slot].perKeyMap.colorCodeMap[index]={rgba:{red:0,green:0,blue:0,alpha:1}};
  }
  return base;
}

const layoutValid=slots.length===110&&new Set(slots.map(s=>s.address)).size===110;
export function directPacket(frame){
  if(!layoutValid)throw Error('G913 键位表不完整');
  const bytes=Buffer.alloc(440);
  let cursor=0;
  for(const {slot,index,address} of slots){
    const rgba=frame?.infoMap?.[slot]?.perKeyMap?.colorCodeMap?.[index]?.rgba;
    bytes[cursor++]=address;
    for(const channel of ['red','green','blue']){
      const value=rgba?.[channel];
      if(!Number.isFinite(value))throw Error('灯光帧不完整，已停止直连');
      bytes[cursor++]=Math.round(Math.max(0,Math.min(1,value))*255);
    }
  }
  return bytes.toString('hex');
}

export function directInventory(result,selectedKey,activeKey=null,at=Date.now()/1000) {
  let state=Object.hasOwn(reasons,result?.state)?result.state:'unavailable';
  if(state==='ready'&&!validKey(result.key))state='identity';
  const ready=state==='ready',reason=reasons[state];
  const show=ready||['asleep','busy','unsupported','identity'].includes(state);
  const key=ready?result.key:'';
  const devices=show?[{id:key||'hidpp:pending',key,name:'Logitech G913',model:'g913',provider:'hidpp',
    connection:'LIGHTSPEED',state:ready?'ACTIVE':'INACTIVE',
    support:ready?'verified':'unverified',reason,selectable:ready,layoutId:ready?'g913-full':null,
    capabilities:ready?['per-key-rgb','quota-keys','numpad','logo','g-keys','ambient','reactive','temporary-hid']:[]}]:[];
  return {provider:'hidpp',at,status:ready?'ready':'unavailable',message:reason,devices,
    selectedKey:selectedKey??null,activeKey:ready && selectedKey===key && activeKey===key?key:null};
}

export async function scanDirect(){
  try {
    const {stdout}=await execute(binary,['scan'],{timeout:8500,maxBuffer:4096});
    return JSON.parse(stdout);
  } catch {return {state:'unavailable'};}
}

// No pipelining: there is always one response per request, and STOP is
// acknowledged only after control and onboard mode have been read back.
export class DirectBridge {
  constructor(key,launch=spawn){
    if(!validKey(key))throw Error(reasons.identity);
    const child=this.child=launch(binary,['stream',key],{stdio:['pipe','pipe','ignore']});
    this.waiter=null;
    this.closed=new Promise(resolve=>{
      const finish=()=>{this.ended=true;this.waiter?.(null);resolve();};
      child.once('close',finish);
      child.once('error',finish);
    });
    child.stdin.on('error',()=>this.waiter?.(null));
    this.lines=createInterface({input:child.stdout,crlfDelay:Infinity});
    this.lines.on('line',line=>{
      if(line.startsWith('RELEASED ')||line.startsWith('REFUSED ')||line.startsWith('UNCONFIRMED '))this.final=line;
      this.waiter?.(line);
    });
  }
  async request(command,expected,timeout=4500){
    if(this.ended||this.final||this.waiter)throw Error('直连会话已结束');
    const answer=await new Promise(resolve=>{
      const timer=setTimeout(()=>{this.waiter=null;resolve(null);},timeout);
      this.waiter=line=>{clearTimeout(timer);this.waiter=null;resolve(line);};
      if(command!==null)this.child.stdin.write(command+'\n');
    });
    if(answer!==expected){
      if(answer?.startsWith('REFUSED '))throw Error(reasons[answer.slice(8)]??reasons.identity);
      throw Error('键盘未确认灯光指令，已停止发送。请检查连接和灯控软件。');
    }
  }
  async open(){await this.request(null,'READY',9000);}
  async close(){
    if(!this.ended&&!this.final&&!this.child.stdin.destroyed)this.child.stdin.end('STOP\n');
    // An EOF is also a release request. Never force-kill a helper during cleanup.
    if(!this.ended){
      const timer=setTimeout(()=>this.child.kill('SIGTERM'),4500);
      try {await this.closed;} finally {clearTimeout(timer);}
    }
    return this.final?.startsWith('RELEASED ')===true;
  }
}

export class DirectSession {
  constructor(directory,{scan=scanDirect,bridge=key=>new DirectBridge(key),write,clock=()=>Date.now()/1000}={}){
    this.file=path.join(directory,'hidpp-session.json');
    this.scan=scan;this.bridge=bridge;this.write=write;this.clock=clock;
    this.activeKey=null;this.next=0;this.nextCheck=0;
  }
  get pending(){return fs.existsSync(this.file);}
  get started(){return Boolean(this.worker);}
  record(key){
    fs.writeFileSync(this.file,JSON.stringify({version:1,key}),{flag:'wx',mode:0o600});
  }
  clear(key){
    if(!this.pending)return;
    const old=JSON.parse(fs.readFileSync(this.file,'utf8'));
    if(!validKey(key)||old.version!==1||old.key!==key)throw Error(recoveryHint);
    fs.unlinkSync(this.file);
  }
  async recover(){
    if(!this.pending)return;
    // After an unexpected shutdown the helper normally releases on pipe EOF.
    // If we cannot positively verify that, retain the marker and refuse writes.
    const current=await this.scan();
    if(current?.state!=='ready'||!validKey(current.key))throw Error(recoveryHint);
    try {this.clear(current.key);} catch {throw Error(recoveryHint);}
  }
  inventory(){
    return directInventory(this.result,this.selection,this.activeKey,this.clock());
  }
  publish(){this.write(this.inventory());}
  async refresh(config){
    const now=this.clock(),key=config.selectedDeviceKey??null;
    if(this.started&&this.selection!==key)throw Error(reasons.identity);
    if(this.activeKey && now>=this.nextCheck){
      await this.worker.request('CHECK','OK');
      this.nextCheck=now+2;
    }
    if(now<this.next && now>=this.last && this.scanID===config.deviceScanRequest && this.selection===key)return;
    this.selection=key;this.scanID=config.deviceScanRequest;
    if(!this.started)this.result=await this.scan();
    this.last=this.clock();
    this.next=this.last+(['asleep','busy','conflict'].includes(this.result?.state)?5:15);
    this.publish();
  }
  async start(key){
    if(this.started || this.pending || !validKey(key) || key!==this.selection ||
       !this.inventory().devices.some(d=>d.key===key && d.selectable))throw Error(reasons.identity);
    this.worker=this.bridge(key);
    await this.worker.open();
    this.lastPacket=null;
  }
  async send(frame){
    if(!this.worker)throw Error('G913 尚未连接');
    const packet=directPacket(frame);
    if(packet===this.lastPacket)return false;
    if(!this.activeKey)this.record(this.selection);
    this.attempted=true;
    await this.worker.request(packet,'OK');
    this.lastPacket=packet;
    if(!this.activeKey){
      this.activeKey=this.selection;
      this.nextCheck=this.clock()+2;
      this.publish();
    }
    return true;
  }
  async release(){
    const {worker,selection,attempted}=this;
    this.worker=null;this.activeKey=null;this.lastPacket=null;this.attempted=false;this.next=0;
    if(!worker)return;
    let restored=false;
    try {restored=await worker.close();}
    finally {this.publish();}
    if(attempted){
      if(!restored)throw Error(recoveryHint);
      this.clear(selection);
    }
  }
}
