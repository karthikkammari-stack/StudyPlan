import { readFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const source = await readFile(new URL('../Cloudflare/worker.js', import.meta.url),'utf8');
const {default: worker} = await import(new URL('../Cloudflare/worker.js', import.meta.url));
const calendar = {id:'math',name:'Math'};
const context = {todayBudget:60,activeTimer:'running',events:[{id:'assignment',title:'Essay',calendar:'Math',kind:'Assignment',date:null}],tasks:[{id:'task',title:'Calculator',calendar:'Math',kind:'Checklist',date:null}],sessions:[{id:'session',title:'Math test',calendar:'Math',kind:'Session',date:null}]};
const body = {text:'Help plan my studies',today:'2026-10-12',timeZone:'America/Chicago',calendars:[calendar],context,history:[]};
const now = Math.floor(Date.now()/1000);
const userID = 'test-account-uid-01';
const claims = {aud:'studyplan-6332a',iss:'https://securetoken.google.com/studyplan-6332a',sub:userID,iat:now-30,auth_time:now-60,exp:now+3600};
const token = values => Buffer.from(JSON.stringify({alg:'RS256',kid:'test'})).toString('base64url')+'.'+Buffer.from(JSON.stringify(values)).toString('base64url')+'.verified-by-mocked-google';
const key = token(claims);
const accepted = new Set([key]);
let deleted = false, disabled = false, revoked = false, modelCalls = 0, lookups = 0;
globalThis.fetch = async (url, options) => {
 if (String(url).startsWith('https://identitytoolkit.googleapis.com/v1/accounts:lookup?')) {
  lookups++;
  const bearer = JSON.parse(options.body).idToken;
  return accepted.has(bearer) ? Response.json({users:[{localId:userID,email:'private@example.test',disabled,validSince:revoked?String(now):'0'}]}) : Response.json({error:'invalid signature'}, {status:400});
 }
 if (String(url).startsWith('https://firestore.googleapis.com/v1/projects/')) {
  assert.equal(new URL(url).searchParams.get('mask.fieldPaths'),'deleted','Never fetch the study payload to authenticate AI');
  return Response.json({fields:deleted?{deleted:{booleanValue:true}}:{}});
 }
 throw new Error('Unexpected network access in regression check');
};
function env(result) {return {FIREBASE_PROJECT_ID:'studyplan-6332a',FIREBASE_WEB_API_KEY:'public-client-key',NETWORK_LIMIT:{limit:async()=>({success:true})},ACCOUNT_LIMIT:{limit:async()=>({success:true})},AI:{run:async(_model,input)=>{
 modelCalls++;
 const prompt=JSON.stringify(input);
 assert(!prompt.includes(key) && !prompt.includes(userID) && !prompt.includes('private@example.test'),'Credentials and profile must not reach AI');
 return {response:JSON.stringify(result)};
}}};}
async function send(result, input=body, auth=key, environment=env(result)) {return worker.fetch(new Request('https://example.test/v3/interpret',{method:'POST',headers:{'Content-Type':'application/json','Authorization':'Bearer '+auth},body:JSON.stringify(input)}),environment);}
const base={action:'clarify',kind:null,title:null,calendarID:null,date:null,time:null,endDate:null,endTime:null,studyMinutes:null,targetID:null,answer:null,questions:[]};
assert.equal((await send(base,body,'wrong')).status,401);
assert.equal((await send({...base,action:'answer',answer:'Your next task is Essay.'})).status,200);
assert.equal((await send({...base,action:'checklist_add',calendarID:'math',title:'Bring calculator'})).status,200);
assert.equal((await send({...base,action:'checklist_add',calendarID:'invented',title:'Bring calculator'})).status,422);
assert.equal((await send({...base,action:'checklist_complete',targetID:'task'})).status,200);
assert.equal((await send({...base,action:'assignment_complete',targetID:'assignment'})).status,200);
assert.equal((await send({...base,action:'timer_start',targetID:'session'})).status,200);
assert.equal((await send({...base,action:'timer_start',targetID:'invented'})).status,422);
assert.equal((await send({...base,action:'checklist_complete',targetID:'task'},{...body,context:null})).status,422);
assert.equal((await send({...base,action:'availability',date:'2026-10-13',studyMinutes:0})).status,200);
assert.equal((await send({...base,action:'availability',date:'2026-02-30',studyMinutes:60})).status,422);
assert.equal((await send({...base,action:'availability',date:'2026-10-13',studyMinutes:1441})).status,422);
assert.equal((await send({...base,action:'add',kind:'Test',title:'Math test',calendarID:'math',date:'2026-10-15',time:'10:00',studyMinutes:0})).status,200);
assert.equal((await send(base,{...body,history:Array(5).fill({role:'user',text:'hello'})})).status,400);
assert.equal((await send(base,{...body,context:{...context,tasks:Array(31).fill(context.tasks[0])}})).status,400);
assert.equal((await send({...base,action:'availability',date:'2026-10-13',studyMinutes:1440})).status,200);
assert.equal((await send({...base,action:'checklist_add',calendarID:null,title:'Personal task'})).status,200);
const beforeInvalid=modelCalls;
assert.equal((await send(base,body,token({...claims,aud:'another-project'}))).status,401);
assert.equal((await send(base,body,token({...claims,exp:now-1}))).status,401);
const forged=token({...claims,iat:now-20});
assert.equal((await send(base,body,forged)).status,401,'A decoded but unverified token must fail Google verification');
deleted=true; assert.equal((await send(base)).status,401); deleted=false;
disabled=true; assert.equal((await send(base)).status,401); disabled=false;
revoked=true; assert.equal((await send(base)).status,401); revoked=false;
assert.equal(modelCalls,beforeInvalid,'Rejected identities must never call AI');
const limited=env(base); limited.ACCOUNT_LIMIT.limit=async()=>({success:false});
assert.equal((await send(base,body,key,limited)).status,429);
const networkLimited=env(base); networkLimited.NETWORK_LIMIT.limit=async()=>({success:false});
const beforeNetwork=lookups;
assert.equal((await send(base,body,key,networkLimited)).status,429);
assert.equal(lookups,beforeNetwork,'Network bursts must be rejected before authentication calls');
const unconfigured=env(base); delete unconfigured.ACCOUNT_LIMIT;
assert.equal((await send(base,body,key,unconfigured)).status,503,'Missing protection must fail closed');
console.log('PASS: account authentication, forged/expired/wrong-project/disabled/revoked/deleted rejection, rate limits, consent-safe masked lookup, model credential isolation, and existing assistant schema regressions');

for (const route of ['privacy','support']) {const page=await worker.fetch(new Request('https://example.test/'+route),{}); assert.equal(page.status,200); assert.match(page.headers.get('content-type'),/text\/html/); assert.match(await page.text(),/Ignite/);}

const newInput = {...body, capabilities:4, text:'Plan my week. '.repeat(250)};
const batch = {...base,action:'batch',answer:'A proposed week',actions:[{...base,action:'checklist_add',title:'Bring notes',calendarID:'math'},{...base,action:'availability',date:'2026-12-01',studyMinutes:90},{...base,action:'plan'}]};
assert.equal((await send(batch,newInput)).status,200);
assert.equal((await send(batch)).status,422,'Old clients never receive batch proposals');
assert.equal((await send(base,{...body,text:'x'.repeat(2001)})).status,400);
assert.equal((await send(base,{...newInput,text:'x'.repeat(8001)})).status,400);
assert.equal((await send({...batch,actions:[batch]},newInput)).status,422);
assert.equal((await send({...batch,actions:Array(21).fill(batch.actions[0])},newInput)).status,422);
assert.equal((await send({...batch,actions:[{...base,action:'timer_submit'}]},newInput)).status,422);
console.log('PASS: long requests, multi-change proposals, bounded actions, nested/timer rejection, old-client compatibility');
