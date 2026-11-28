// Local browser regression: no live TV or registration mutations.
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
const require=createRequire(import.meta.url);
const {chromium}=require(process.env.PLAYWRIGHT_PATH||'playwright');
const base=process.env.TV_TEST_URL||'http://localhost:3100';
const wav=Buffer.alloc(44+16000);wav.write('RIFF',0);wav.writeUInt32LE(wav.length-8,4);wav.write('WAVEfmt ',8);wav.writeUInt32LE(16,16);wav.writeUInt16LE(1,20);wav.writeUInt16LE(1,22);wav.writeUInt32LE(8000,24);wav.writeUInt32LE(16000,28);wav.writeUInt16LE(2,32);wav.writeUInt16LE(16,34);wav.write('data',36);wav.writeUInt32LE(16000,40);
const browser=await chromium.launch({channel:'chrome',headless:true,args:['--autoplay-policy=no-user-gesture-required']});
try{for(const native of [false,true]){
const context=await browser.newContext();const page=await context.newPage();
await page.addInitScript(native=>{localStorage.setItem('level9.display.pairing.v1',JSON.stringify({eventId:'20000000-0000-4000-8000-000000000001',deviceId:'30000000-0000-4000-8000-000000000001',sessionToken:'x'.repeat(32)}));window.calls=[];if(native)window.Level9Native={playVideo(id,url,loop,muted){window.calls.push({id,muted});setTimeout(()=>window.dispatchEvent(new CustomEvent('level9-video',{detail:{id,type:'playing'}})),30)},updateVideo(){},stopVideo(){}}},native);
let scenes=[];const acks=[];const requests=[];
await page.route('**/tv/connect**',async route=>{if(route.request().method()==='POST'){acks.push({...route.request().postDataJSON(),at:Date.now()});await route.fulfill({json:{ok:true}})}else await route.fulfill({json:{scenes}})});
await page.route('**/test-name-*.wav',async route=>{requests.push({url:route.request().url(),at:Date.now()});await route.fulfill({contentType:'audio/wav',body:wav})});
await page.goto(`${base}/tv`);await page.getByRole('button',{name:'Habilitar audio e iniciar',exact:true}).click();
scenes=[{id:'10000000-0000-4000-8000-000000000001',event_id:'20000000-0000-4000-8000-000000000001',scene_type:'NEXUS_DETECTION',created_at:new Date().toISOString(),scheduled_at:new Date().toISOString(),status:'queued',priority:88,interrupt_policy:'force',duration_ms:5000,payload:{sessionId:'test',videoUrl:'/assets/video/desafio-robux-glitch-v2.mp4'},sound:{sequence:[1,2,3].map(i=>({kind:'audio',url:`/test-name-${i}.wav`,durationMs:1000,volume:1,label:String(i)}))},animation:{},target_device_id:null}];
while(!acks.some(a=>a.status==='started'))await page.waitForTimeout(50);
await page.evaluate(native=>{if(native){const call=window.calls.at(-1);if(!call.muted)throw Error('embedded soundtrack unmuted');window.dispatchEvent(new CustomEvent('level9-video',{detail:{id:call.id,type:'ended'}}));}else{const video=document.querySelector('video');if(!video.muted)throw Error('embedded soundtrack unmuted');video.dispatchEvent(new Event('ended'));}},native);
await page.waitForTimeout(500);assert.ok(!acks.some(a=>a.status==='completed'),'video ended before name but advanced registration');
const deadline=Date.now()+8000;while(!acks.some(a=>a.status==='completed')&&Date.now()<deadline)await page.waitForTimeout(50);
assert.deepEqual(requests.map(x=>new URL(x.url).pathname),['/test-name-1.wav','/test-name-2.wav','/test-name-3.wav']);
const completed=acks.find(a=>a.status==='completed');assert.ok(completed,'sequence did not complete');assert.ok(completed.at-requests[2].at>=900,'final narration cut off');assert.equal(acks.filter(a=>a.status==='failed').length,0);
console.log(`${native?'Android bridge':'HTML'}: correct audio order, embedded voice muted, waits for final audio PASS`);await context.close();
}}finally{await browser.close()}
