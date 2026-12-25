// Run with node tests/benchmark-lighting.mjs. Synthetic input only. No worker,
// socket, user data, device, wall-clock wait, or time-based pass/fail threshold.
import {keys} from '../scripts/ambient-engine.mjs';
import {animationPayload,PreviewPublisher,renderPlan,streamPayload} from '../scripts/keyboard.mjs';

const base={persistent:true,infoMap:{}};
for(const key of keys){
  const slot=key.id==='logo'?'PERKEY_BRANDING':key.slot??'PERKEY_KEYBOARD';
  const id=key.id==='logo'?1:key.slotKey??key.id;
  const info=base.infoMap[slot]??={perKeyMap:{colorCodeMap:{}}};
  info.perKeyMap.colorCodeMap[id]={rgba:{red:.2,green:.8,blue:.9,alpha:1},tag:''};
}
const idle={generatedAt:100,quotaAt:100,windows:[{bucket:'codex',remaining:55}],tasks:[],events:[]};
const running={...idle,tasks:[{status:'active'}]};
const settings=ambientPreset=>({ambientEnabled:true,ambientPreset,
  lowLight:{enabled:true,scope:'all',color:'#141426',endColor:'#241426',brightness:.2,pattern:'horizontal'}});

function payloadBytes(plan){
  const {frames,speed,length}=plan;
  const payload=frames.length===1?streamPayload('k',frames[0]):animationPayload('k',frames,speed,length);
  return Buffer.byteLength(JSON.stringify(payload));
}

// Step the planner's requested intervals, assuming zero I/O and render latency.
// Counts are planner decisions and START payload bytes, not measured OS wakeups.
function simulate(preset,snapshot){
  const options=settings(preset);
  const sample={...snapshot,ambientEvents:[{id:4,at:100}]};
  const counters={iterations:0,fastPolls:0,plans:0,startPayloadBytes:0,leaseChecks:0};
  const preview=new PreviewPublisher({viewerAt:()=>{counters.leaseChecks++;return 0;}});
  let previous=null;
  for(let ms=0;ms<=10000;){
    const now=100+ms/1000;
    const plan=renderPlan(base,sample,now,options,previous);
    counters.iterations++;
    if(plan.pollMs===64)counters.fastPolls++;
    if(plan.frames.length){
      previous=plan.key;
      counters.plans++;
      counters.startPayloadBytes+=payloadBytes(plan);
      preview.update(plan,now);
    }
    preview.publish(now);
    ms+=plan.pollMs??500;
  }
  return counters;
}

// Median process CPU time per changed plan, including RGB transport encoding
// and JSON serialization. Warm each scenario before collecting five batches.
function cpuMsPerPlan(preset,inputs,batch){
  const snapshot={...running,ambientEvents:inputs},options=settings(preset);
  function measure(){
    const start=process.cpuUsage();
    for(let i=0;i<batch;i++)payloadBytes(renderPlan(base,snapshot,100.01,options));
    const elapsed=process.cpuUsage(start);
    return (elapsed.user+elapsed.system)/(1000*batch);
  }
  measure();
  return Number(Array.from({length:5},measure).sort((a,b)=>a-b)[2].toFixed(4));
}

const burst=keys.filter(k=>!k.protected).slice(0,64).map((k,i)=>({id:k.id,at:100-i*.03}));
console.log(JSON.stringify({
  node:process.version,keys:keys.length,
  tenSeconds:{
    splash:simulate('splash',idle),splashRunning:simulate('splash',running),
    heat:simulate('heat',idle),trail:simulate('trail',idle),
    reset:simulate('splash',{...idle,events:[{kind:'reset',at:100}]}),
    switchedToStatic:simulate('warm',running)
  },
  cpuMsPerPlan:{
    staticRunning:cpuMsPerPlan('warm',[],6),loopRunning:cpuMsPerPlan('g-ladder',[],6),
    splash:cpuMsPerPlan('splash',[{id:4,at:100}],64),splash64:cpuMsPerPlan('splash',burst,64)
  }
},null,2));
