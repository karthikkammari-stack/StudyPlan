import { readFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const source = await readFile(new URL('../Cloudflare/worker.js', import.meta.url),'utf8');
const {default: worker} = await import('data:text/javascript;base64,'+Buffer.from(source).toString('base64'));
const calendar = {id:'math',name:'Math'};
const context = {todayBudget:60,activeTimer:'running',events:[{id:'assignment',title:'Essay',calendar:'Math',kind:'Assignment',date:null}],tasks:[{id:'task',title:'Calculator',calendar:'Math',kind:'Checklist',date:null}],sessions:[{id:'session',title:'Math test',calendar:'Math',kind:'Session',date:null}]};
const body = {text:'Help plan my studies',today:'2026-10-12',timeZone:'America/Chicago',calendars:[calendar],context,history:[]};
const key = 'a'.repeat(32);
function env(result) {return {STUDYPLAN_ACCESS_KEY:key,AI:{run:async()=>({response:JSON.stringify(result)})}};}
async function send(result, input=body, auth=key) {return worker.fetch(new Request('https://example.test/interpret',{method:'POST',headers:{'Content-Type':'application/json','Authorization':'Bearer '+auth},body:JSON.stringify(input)}),env(result));}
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
console.log('PASS: assistant auth, answers, tasks, timer IDs, optional context, dates, budgets, zero-minute tests, history/context limits');
