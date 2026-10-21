"""Exercise actual Swift scheduler against independent accounting and feasibility rules."""
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parent.parent
source=(root/'StudyPlan/ContentView.swift').read_text()
helpers=source[source.index('func minutesLabel'):source.index('struct BrandBanner')]
models=source[source.index('struct SchoolClass'):source.index('// MARK: - Widget export')]
tests=r'''
func check(_ condition:Bool,_ message:String) { precondition(condition,message) }
let monday=Calendar.current.startOfDay(for:ISO8601DateFormatter().date(from:"2026-10-19T12:00:00Z")!)
let morning=clockDate(480,on:monday)
let math=SchoolClass(name:"Math",color:.blue)
func base(_ budget:Int=60)->AppData {
 var data=AppData();data.classes=[math]
 data.weeklyMinutes=Array(repeating:budget,count:7)
 data.weeklyWindows=Array(repeating:[StudyWindow(startMinute:960,endMinute:1080)],count:7)
 return data
}
func total(_ plan:StudyPlan,_ id:UUID)->Int {plan.blocks.filter{$0.eventID==id}.reduce(0){$0+$1.minutes}}
func verify(_ data:AppData,_ now:Date,_ message:String,preserve:Bool=false) {
 let plan=Planner.compute(data:data,preserveToday:preserve,now:now)
 for event in data.events where event.kind.needsStudy && event.date>now {
  let scheduled=total(plan,event.id), missing=plan.unscheduledMinutes[event.id,default:0]
  check(scheduled+missing==data.remaining(event),"\(message): every remaining minute must be scheduled or explicitly reported for \(event.title)")
  if missing>0 {check(plan.warnings.contains{$0.contains(event.title)},"Missing work must be explained")}
 }
 let ordered=plan.blocks.sorted{$0.date<$1.date}
 for block in ordered {
  check(block.minutes>0,"Positive session lengths")
  guard let event=data.events.first(where:{$0.id==block.eventID}) else {preconditionFailure("Unknown event")}
  if block.id != data.focus?.blockID {
   check(block.date>=now,"New sessions cannot start in the past")
   check(block.end<=event.date,"Sessions must finish before their own deadlines")
   check(event.availableToStudy(in:data.events).map{block.date >= $0}==true,"Readiness must be respected")
   let slots=Planner.freeSlots(data:data,on:block.date,limitLight:false)
   check(slots.contains{$0.start<=block.date && $0.end>=block.end},"Sessions must fit actual free windows")
  }
 }
 for index in ordered.indices.dropFirst() {check(ordered[index-1].end<=ordered[index].date,"\(message): overlapping sessions")}
 for day in Set(ordered.map{dayStart($0.date)}) {
  let planned=ordered.filter{sameDay($0.date,day)}.reduce(0){$0+$1.minutes}
  let recorded=data.records.filter{sameDay($0.date,day)}.reduce(0){$0+$1.minutes}
  check(planned+recorded<=data.budget(on:day),"\(message): daily budget exceeded")
 }
}
// The user's actual general scenario: Tuesday quiz and Thursday test, same class.
var week=base(90)
let quiz=Deadline(classID:math.id,kind:.quiz,title:"Tuesday quiz",date:clockDate(540,on:dayAdding(1,to:monday)),studyMinutes:60)
let test=Deadline(classID:math.id,kind:.test,title:"Thursday test",date:clockDate(540,on:dayAdding(3,to:monday)),studyMinutes:180)
week.events=[quiz,test]
let initial=Planner.compute(data:week,preserveToday:false,now:morning)
check(total(initial,quiz.id)==60 && total(initial,test.id)==180,"Both competing goals must fit in full")
check(initial.blocks.filter{$0.eventID==test.id}.contains{sameDay($0.date,dayAdding(1,to:monday))},"Thursday goal must be spread across available days")
verify(week,morning,"Tuesday/Thursday")
// Finishing the quiz must never ban the test merely because they share a calendar.
let quizBlock=initial.blocks.first{$0.eventID==quiz.id}!
week.frozenDay=FrozenDay(date:monday,blocks:initial.blocks.filter{sameDay($0.date,monday)})
let done=StudyRecord(eventID:quiz.id,date:clockDate(1020,on:monday),minutes:60,blockID:quizBlock.id)
week.records=[done];week.completedStudyDays=[CompletedStudyDay(classID:math.id,date:monday,recordID:done.id)]
let after=Planner.compute(data:week,preserveToday:false,now:clockDate(1020,on:monday))
check(total(after,test.id)==180,"Same-class completion cannot erase another assessment")
check(after.blocks.contains{$0.eventID==test.id && sameDay($0.date,monday)},"Other assessment's unfinished daily amount remains today")
verify(week,clockDate(1020,on:monday),"Shared-calendar completion")
// Miss the whole first day. All minutes move forward or are reported, never vanish.
verify(week,clockDate(480,on:dayAdding(1,to:monday)),"Missed day")
// A later readiness window must remain usable even if the day's budget is small.
var late=base(30)
late.events=[Deadline(classID:math.id,kind:.test,title:"Late readiness",date:clockDate(1200,on:monday),studyMinutes:30)]
late.events[0].studyReadiness="date";late.events[0].studyNotBefore=clockDate(1050,on:monday)
check(total(Planner.compute(data:late,preserveToday:false,now:morning),late.events[0].id)==30,"Do not spend the budget on inaccessible early minutes")
verify(late,morning,"Late readiness")
// Residual reassignment: the flexible test must yield the only usable window to a restricted quiz.
var collision=base(60)
collision.weeklyWindows=Array(repeating:[StudyWindow(startMinute:960,endMinute:1080)],count:7)
let flexible=Deadline(classID:math.id,kind:.test,title:"Flexible earlier deadline",date:clockDate(1100,on:monday),studyMinutes:30)
var restricted=Deadline(classID:math.id,kind:.quiz,title:"Restricted later deadline",date:clockDate(1150,on:monday),studyMinutes:30)
restricted.studyReadiness="date";restricted.studyNotBefore=clockDate(1050,on:monday)
collision.events=[flexible,restricted]
let repair=Planner.compute(data:collision,preserveToday:false,now:morning)
check(repair.warnings.isEmpty && total(repair,restricted.id)==30 && total(repair,flexible.id)==30,"All feasible work must survive competing constraints")
verify(collision,morning,"Capacity reassignment")
var impossible=base(20);impossible.events=[quiz,test]
verify(impossible,morning,"Insufficient time")
let impossiblePlan=Planner.compute(data:impossible,preserveToday:false,now:morning)
check(impossiblePlan.unscheduledMinutes.values.reduce(0,+)>0,"Shortfalls must be retained explicitly")
var held=base();held.events=[test];held.events[0].studyReadiness="waiting"
verify(held,morning,"Not learned yet")
check(Planner.compute(data:held,preserveToday:false,now:morning).unscheduledMinutes[test.id]==180,"Held work remains accounted for")
// Independently brute-force all tiny one-day cases to verify maximum feasible minutes.
struct TinyJob {var release:Int;var deadline:Int;var goal:Int}
func brute(_ jobs:[TinyJob],_ minute:Int,_ used:[Int],_ budget:Int)->Int {
 if minute==6 || budget==0 {return 0}
 var best=brute(jobs,minute+1,used,budget)
 for i in jobs.indices where minute>=jobs[i].release && minute<jobs[i].deadline && used[i]<jobs[i].goal {
  var next=used;next[i]+=1
  best=max(best,1+brute(jobs,minute+1,next,budget-1))
 }
 return best
}
var seed:UInt64=42
func rand(_ n:Int)->Int {seed=seed &* 6364136223846793005 &+ 1;return Int((seed>>32)%UInt64(n))}
for scenario in 0..<120 {
 var d=base(1+rand(6));d.weeklyWindows=Array(repeating:[StudyWindow(startMinute:960,endMinute:966)],count:7)
 var jobs:[TinyJob]=[]
 for index in 0..<3 {
  let release=rand(5), deadline=release+1+rand(6-release), goal=1+rand(4)
  jobs.append(TinyJob(release:release,deadline:deadline,goal:goal))
  var e=Deadline(classID:math.id,kind:index%2==0 ? .test:.quiz,title:"Case \(scenario)-\(index)",date:clockDate(960+deadline,on:monday),studyMinutes:goal)
  e.studyReadiness="date";e.studyNotBefore=clockDate(960+release,on:monday);d.events.append(e)
 }
 let plan=Planner.compute(data:d,preserveToday:false,now:morning)
 let possible=brute(jobs,0,[0,0,0],d.budget(on:monday))
 check(plan.blocks.reduce(0){$0+$1.minutes}==possible,"Scenario \(scenario): scheduler must find maximum feasible minutes")
 verify(d,morning,"Generated case \(scenario)")
}
// Many interruptions/logged minutes, competing deadlines, zero budgets, and changed windows.
for scenario in 0..<80 {
 var d=base(rand(121))
 for index in 0..<4 {
  let day=rand(5), goal=rand(181)
  let e=Deadline(classID:math.id,kind:.test,title:"Mixed \(scenario)-\(index)",date:clockDate(1100,on:dayAdding(day,to:monday)),studyMinutes:goal)
  d.events.append(e)
  if goal>0 && index%2==0 {
   let block=StudyBlock(eventID:e.id,date:clockDate(960,on:monday),minutes:min(goal,30))
   let amount=min(block.minutes,rand(25))
   d.records.append(StudyRecord(eventID:e.id,date:morning,minutes:amount,blockID:block.id))
   if d.frozenDay==nil {d.frozenDay=FrozenDay(date:monday,blocks:[])}
   d.frozenDay?.blocks.append(block)
  }
 }
 // Keep test input valid even when randomly recorded study exceeds the chosen budget.
 d.weeklyMinutes=Array(repeating:max(d.budget(on:monday),d.records.reduce(0){$0+$1.minutes}),count:7)
 verify(d,morning,"Mixed progress \(scenario)")
}
// Late Light windows remain available while the whole day's Light cap stays twenty.
var lightLate=base(60)
lightLate.weeklyWindows=Array(repeating:[StudyWindow(startMinute:960,endMinute:1080,level:.light)],count:7)
var lightExam=Deadline(classID:math.id,kind:.test,title:"Late Light review",date:clockDate(1080,on:monday),studyMinutes:20)
lightExam.studyReadiness="date";lightExam.studyNotBefore=clockDate(1050,on:monday)
lightLate.events=[lightExam]
check(total(Planner.compute(data:lightLate,preserveToday:false,now:morning),lightExam.id)==20,"Light cap must not hide late ready time")
verify(lightLate,morning,"Late Light review")
// Exercise a realistic imported workload and measure the actual scheduler only.
var workload=base(120)
for index in 0..<100 {
 var event=Deadline(classID:math.id,kind:index%2==0 ? .quiz:.test,title:"Imported \(index)",date:clockDate(1100,on:dayAdding(1+index%30,to:monday)),studyMinutes:30+index%90)
 if index%4==0 {event.studyReadiness="date";event.studyNotBefore=clockDate(960,on:dayAdding(index%10,to:monday))}
 workload.events.append(event)
}
let started=Date()
let workloadPlan=Planner.compute(data:workload,preserveToday:false,now:morning)
let elapsed=Date().timeIntervalSince(started)
for event in workload.events {check(total(workloadPlan,event.id)+workloadPlan.unscheduledMinutes[event.id,default:0]==workload.remaining(event),"Imported workload accounting")}
print(String(format:"Scheduler workload: 100 assessments across 30 days in %.3f seconds",elapsed))
print("PASS: Tuesday/Thursday distribution, shared calendars, missed days, readiness, collisions, explicit shortfalls, 120 brute-force feasibility cases, 80 progress cases")
'''
with tempfile.TemporaryDirectory(prefix='studyplan-integrity-') as temp:
 p=Path(temp)/'Checks.swift';p.write_text('import Foundation\nenum ClassColor:String,Codable {case blue}\n'+helpers+models+tests)
 subprocess.run(['/usr/bin/xcrun','swift','-module-cache-path',temp+'/cache',str(p)],check=True)
