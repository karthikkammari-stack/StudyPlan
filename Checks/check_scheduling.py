from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parent.parent
source = (root / 'Ignite/ContentView.swift').read_text()
helpers = source[source.index('func minutesLabel'):source.index('struct BrandBanner')]
models = source[source.index('struct SchoolClass'):source.index('// MARK: - Widget export')]
tests = r'''
func check(_ value: Bool, _ message: String) { if !value { fatalError(message) } }
let today = Calendar.current.startOfDay(for: ISO8601DateFormatter().date(from: "2026-10-17T12:00:00Z")!)
let now = clockDate(480, on: today)
let math = SchoolClass(name: "Math", color: .blue)
let english = SchoolClass(name: "English", color: .blue)
func setup(_ windows: [StudyWindow], goal: Int = 60, days: Int = 0) -> AppData {
    var d = AppData(); d.classes = [math, english]
    d.weeklyMinutes = Array(repeating: 1440, count: 7)
    d.weeklyWindows = Array(repeating: windows, count: 7)
    d.events = [Deadline(classID: math.id, kind: .test, title: "Exam", date: clockDate(1380,on:dayAdding(days,to:today)), studyMinutes:goal)]
    return d
}
let focus = StudyWindow(startMinute: 600, endMinute: 630, level: .focus)
let reserve = StudyWindow(startMinute: 540, endMinute: 600, level: .reserve)
let d = setup([focus, reserve])
let fallback = Planner.compute(data:d,preserveToday:false,now:now)
check(fallback.blocks.reduce(0) {$0+$1.minutes} == 60, "Fallback must meet a feasible goal")
check(fallback.reserveMinutes == 30, "Use preferred time before earlier Reserve time")
check(fallback.warnings.contains {$0.contains("Reserve")}, "Reserve use must be disclosed")
var expired = setup([focus], goal: 60)
expired.events[0].date = now.addingTimeInterval(-1)
let expiredPlan = Planner.compute(data: expired, preserveToday: false, now: now)
check(expiredPlan.warnings.isEmpty, "Expired assessments must not produce Plan alerts")
check(expiredPlan.blocks.isEmpty, "Expired assessments must not receive new study sessions")
expired.events[0].date = now
check(Planner.compute(data: expired, preserveToday: false, now: now).warnings.isEmpty, "Alerts expire at the assessment time")
let upcomingShortfall = Planner.compute(data: setup([focus], goal: 120), preserveToday: false, now: now)
check(!upcomingShortfall.warnings.isEmpty, "Upcoming goals that cannot fit must still warn")
let small = setup([focus,reserve],goal:20)
check(Planner.compute(data:small,preserveToday:false,now:now).reserveMinutes == 0,"Don't use Reserve when preferred time fits")
let blocked = setup([StudyWindow(startMinute:480,endMinute:720,level:.focus), StudyWindow(startMinute:540,endMinute:600,level:.unavailable)],goal:120)
let blockedPlan = Planner.compute(data:blocked,preserveToday:false,now:now)
check(blockedPlan.blocks.allSatisfy {$0.end <= clockDate(540,on:today) || $0.date >= clockDate(600,on:today)},"Unavailable must override overlapping Focus")
let light = setup([StudyWindow(startMinute:360,endMinute:420,level:.light), StudyWindow(startMinute:600,endMinute:720,level:.light)],goal:60)
let lightPlan = Planner.compute(data:light,preserveToday:false,now:now)
check(lightPlan.blocks.reduce(0) {$0+$1.minutes} == 20,"Light time is capped after elapsed slots are removed")
var running = setup([StudyWindow(startMinute:0,endMinute:1440)],goal:120,days:2)
let mathEvent=running.events[0]
let active=StudyBlock(eventID:mathEvent.id,date:now,minutes:30)
running.events.append(Deadline(classID:english.id,kind:.test,title:"English",date:clockDate(1380,on:dayAdding(1,to:today)),studyMinutes:60))
running.frozenDay=FrozenDay(date:today,blocks:[active])
running.focus=FocusSession(eventID:mathEvent.id,blockID:active.id,topicID:nil,accumulatedSeconds:0,runningSince:now,targetMinutes:30,startedAt:now)
let later=now.addingTimeInterval(10*60)
let runningPlan=Planner.compute(data:running,preserveToday:false,now:later)
check(runningPlan.blocks.contains {$0.id==active.id},"Active session ID must remain pinned")
check(runningPlan.blocks.filter {$0.id != active.id && sameDay($0.date,today)}.allSatisfy {$0.date >= now.addingTimeInterval(30*60)},"Later sessions must start after active estimated finish")
running.focus?.accumulatedSeconds=600; running.focus?.runningSince=nil
let pausedPlan=Planner.compute(data:running,preserveToday:false,now:later.addingTimeInterval(600))
check(pausedPlan.blocks.filter {$0.id != active.id && sameDay($0.date,today)}.allSatisfy {$0.date >= now.addingTimeInterval(40*60)},"Paused session shifts reference point")
var finished=running; finished.focus=nil
let record=StudyRecord(eventID:mathEvent.id,date:later,minutes:30,blockID:active.id)
finished.records=[record]
finished.completedStudyDays=[CompletedStudyDay(classID:math.id,date:today,recordID:record.id)]
let after=Planner.compute(data:finished,preserveToday:false,now:later)
check(after.blocks.filter {$0.eventID==mathEvent.id}.allSatisfy {!sameDay($0.date,today)},"Completed class must not reappear today")
check(after.blocks.filter {$0.eventID==mathEvent.id}.reduce(0) {$0+$1.minutes} == 90,"Remaining goal rolls forward without losing minutes")
check(after.blocks.contains {$0.eventID != mathEvent.id && sameDay($0.date,today)},"Other classes can still use today")
let full=setup([StudyWindow(startMinute:0,endMinute:1440)],goal:1440)
check(full.budget(on:today)==1440,"24-hour budget")
var flex=full; flex.weeklyMinutes=Array(repeating:-1,count:7)
check(flex.budget(on:today)==1440,"Flexible budget must also permit 24 hours")
let personal=ChecklistTask(classID:nil,title:"Personal task")
let decoded=try JSONDecoder().decode(ChecklistTask.self,from:JSONEncoder().encode(personal))
check(decoded.classID == nil,"Personal checklist round trip")
let oldWindow=try JSONDecoder().decode(StudyWindow.self,from:Data("{\"id\":\"00000000-0000-0000-0000-000000000001\",\"startMinute\":480,\"endMinute\":600}".utf8))
check(oldWindow.level == nil,"Legacy windows decode as Focus")
var gated = setup([StudyWindow(startMinute: 600, endMinute: 720)], goal: 60, days: 5)
gated.events[0].studyReadiness = "waiting"
check(Planner.compute(data:gated,preserveToday:false,now:now).blocks.isEmpty,"Unlearned material must not receive sessions")
let decodedGate = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(gated))
check(decodedGate.events[0].studyReadiness == "waiting", "Readiness survives saving and cloud sync")
gated.events[0].studyReadiness = "date"
let ready = clockDate(630, on: dayAdding(2,to:today))
gated.events[0].studyNotBefore = ready
let gatedPlan = Planner.compute(data:gated,preserveToday:false,now:now)
check(gatedPlan.blocks.allSatisfy {$0.date >= ready},"Study never starts before material readiness, including mid-slot starts")
check(gatedPlan.blocks.reduce(0) {$0+$1.minutes} == 60,"Readiness must preserve a feasible total goal")
// A plan frozen while material was held must not hide newly ready work.
var released = setup([StudyWindow(startMinute:600,endMinute:720)],goal:90,days:2)
released.events[0].kind = .quiz
released.events[0].title = "Monday Chemistry quiz"
released.events[0].studyReadiness = "date"
released.events[0].studyNotBefore = clockDate(975,on:dayAdding(-1,to:today))
released.frozenDay = FrozenDay(date:today,blocks:[])
let releasedPlan = Planner.compute(data:released,preserveToday:true,now:now)
check(releasedPlan.blocks.contains { sameDay($0.date,today) }, "A past readiness date must unlock today's free time despite an empty saved daily plan")
check(releasedPlan.blocks.reduce(0){$0+$1.minutes} == 90, "Released quiz keeps its full study goal")
var midDay = setup([StudyWindow(startMinute:960,endMinute:1080)],goal:60)
midDay.events[0].studyReadiness = "date"
midDay.events[0].studyNotBefore = clockDate(975,on:today)
midDay.frozenDay = FrozenDay(date:today,blocks:[])
check(Planner.compute(data:midDay,preserveToday:true,now:clockDate(974,on:today)).blocks.allSatisfy {$0.date >= clockDate(975,on:today)}, "Future readiness still holds the boundary")
check(Planner.compute(data:midDay,preserveToday:true,now:clockDate(975,on:today)).blocks.reduce(0){$0+$1.minutes} == 60, "Crossing readiness must release the same-day goal without a manual replan")
var withPinned = released
let existing = Deadline(classID:english.id,kind:.test,title:"Existing session",date:dayAdding(3,to:today),studyMinutes:30)
let pinnedBlock = StudyBlock(eventID:existing.id,date:clockDate(600,on:today),minutes:30)
withPinned.events.append(existing)
withPinned.frozenDay = FrozenDay(date:today,blocks:[pinnedBlock])
withPinned.weeklyMinutes=Array(repeating:120,count:7)
let filled=Planner.compute(data:withPinned,preserveToday:true,now:now)
check(filled.blocks.contains {$0.id==pinnedBlock.id}, "Unlocking another assessment must retain existing session IDs")
check(filled.blocks.filter {sameDay($0.date,today) && $0.id != pinnedBlock.id}.allSatisfy {$0.date >= pinnedBlock.end}, "Newly released sessions cannot overlap frozen sessions")
check(filled.blocks.contains {$0.eventID==released.events[0].id && sameDay($0.date,today)}, "Other classes may use gaps around an existing session")
var previous = Deadline(classID:math.id,kind:.quiz,title:"Previous quiz",date:clockDate(660,on:dayAdding(2,to:today)),studyMinutes:0)
previous.endDate = clockDate(690,on:dayAdding(2,to:today))
gated.events.append(previous)
gated.events[0].studyReadiness = "assessment"
gated.events[0].studyNotBefore = nil
gated.events[0].prerequisiteID = previous.id
check(Planner.compute(data:gated,preserveToday:false,now:now).blocks.allSatisfy {$0.date >= previous.endDate!},"Earlier quiz end gates studying")
gated.events.removeLast()
check(Planner.compute(data:gated,preserveToday:false,now:now).blocks.isEmpty,"Deleted prerequisites fail closed")
gated.events[0].studyReadiness = "ready"
check(!Planner.compute(data:gated,preserveToday:false,now:now).blocks.isEmpty,"Marking ready releases the hold")
gated.events[0].studyReadiness = "waiting"
gated.frozenDay = FrozenDay(date:today,blocks:[StudyBlock(eventID:gated.events[0].id,date:clockDate(600,on:today),minutes:60)])
check(Planner.compute(data:gated,preserveToday:true,now:now).blocks.isEmpty,"Old frozen sessions must respect a new readiness hold")
var homework = Deadline(classID:math.id,kind:.assignment,title:"Learn chapter 4",date:clockDate(1200,on:dayAdding(1,to:today)),studyMinutes:0)
var dependent = Deadline(classID:math.id,kind:.test,title:"Chapter 4 test",date:dayAdding(5,to:today),studyMinutes:60)
dependent.studyReadiness = "assessment"; dependent.prerequisiteID = homework.id
check(dependent.availableToStudy(in:[dependent,homework]) == nil,"Incomplete prerequisite assignment holds study")
homework.assignmentDone = true; homework.assignmentCompletedAt = now
check(dependent.availableToStudy(in:[dependent,homework]) == now,"Completed assignment unlocks at actual completion time")
homework.assignmentDone = false
check(dependent.availableToStudy(in:[dependent,homework]) == nil,"Restoring assignment restores study hold")
homework.assignmentDone = true; homework.classID = english.id
check(dependent.availableToStudy(in:[dependent,homework]) == nil,"Prerequisites cannot silently cross calendars")
// Exercise the shared readiness rule for every supported assessment/source.
for kind in [DeadlineKind.test, .quiz] {
 for imported in [false,true] {
  for mode in ["ready","date","assessment","waiting"] {
   var all = setup([StudyWindow(startMinute:600,endMinute:720)],goal:60,days:2)
   all.events[0].kind=kind
   all.events[0].studyReadiness=mode
   all.events[0].canvasSourceKey=imported ? "canvas-scope-test" : nil
   all.events[0].studyNotBefore=mode=="date" ? clockDate(975,on:dayAdding(-1,to:today)) : nil
   if mode=="assessment" {
    var prerequisite=Deadline(classID:math.id,kind:.assignment,title:"Earlier coursework",date:dayAdding(-1,to:today),studyMinutes:0)
    prerequisite.assignmentDone=true; prerequisite.assignmentCompletedAt=now.addingTimeInterval(-60)
    all.events[0].prerequisiteID=prerequisite.id; all.events.append(prerequisite)
   }
   all.frozenDay=FrozenDay(date:today,blocks:[])
   for preserve in [false,true] {
    let result=Planner.compute(data:all,preserveToday:preserve,now:now)
    let planned=result.blocks.filter {$0.eventID==all.events[0].id}.reduce(0){$0+$1.minutes}
    check(planned+result.unscheduledMinutes[all.events[0].id,default:0]==60,"No goal disappears for \(kind.rawValue), \(mode), imported=\(imported)")
    if mode=="waiting" { check(planned==0 && !result.warnings.isEmpty,"An explicit readiness hold must remain explained") }
    else { check(result.blocks.contains {$0.eventID==all.events[0].id && sameDay($0.date,today)},"Every released assessment/source can use today's empty saved plan") }
   }
  }
 }
}
// Tests and quizzes can both serve as earlier coursework; unlock at their end.
for prerequisiteKind in [DeadlineKind.test,.quiz] {
 var all=setup([StudyWindow(startMinute:600,endMinute:720)],goal:30,days:2)
 var prerequisite=Deadline(classID:math.id,kind:prerequisiteKind,title:"Earlier assessment",date:clockDate(600,on:today),studyMinutes:0)
 prerequisite.endDate=clockDate(630,on:today)
 all.events[0].studyReadiness="assessment"; all.events[0].prerequisiteID=prerequisite.id
 all.events.append(prerequisite); all.frozenDay=FrozenDay(date:today,blocks:[])
 let result=Planner.compute(data:all,preserveToday:true,now:clockDate(630,on:today))
 check(result.blocks.reduce(0){$0+$1.minutes}==30 && result.blocks.allSatisfy {$0.date>=prerequisite.endDate!},"Earlier tests and quizzes release study without a manual refresh")
}
// Assignments/checklists stay to-dos; events block time instead of becoming study goals.
var kinds=setup([StudyWindow(startMinute:600,endMinute:720)],goal:60,days:2)
let homeworkOnly=Deadline(classID:math.id,kind:.assignment,title:"Homework",date:dayAdding(1,to:today),studyMinutes:0)
var club=Deadline(classID:english.id,kind:.event,title:"Club",date:clockDate(600,on:today),studyMinutes:0)
club.endDate=clockDate(630,on:today)
kinds.events += [homeworkOnly,club]; kinds.checklistTasks=[ChecklistTask(classID:nil,title:"Personal")]
kinds.frozenDay=FrozenDay(date:today,blocks:[])
let mixed=Planner.compute(data:kinds,preserveToday:true,now:now)
check(!mixed.blocks.contains {$0.eventID==homeworkOnly.id || $0.eventID==club.id},"To-dos and extracurriculars do not manufacture study goals")
check(mixed.blocks.allSatisfy {$0.end<=club.date || $0.date>=club.endDate!},"Timed events still block newly released study time")
var noGoal=kinds; noGoal.events[0].studyMinutes=0
check(Planner.compute(data:noGoal,preserveToday:true,now:now).blocks.isEmpty,"Zero-minute assessments stay calendar-only")
// Editing a deadline must never preserve a block that now ends after it.
var moved=setup([StudyWindow(startMinute:600,endMinute:720)],goal:30)
let stale=StudyBlock(eventID:moved.events[0].id,date:clockDate(690,on:today),minutes:30)
moved.frozenDay=FrozenDay(date:today,blocks:[stale]); moved.events[0].date=clockDate(660,on:today)
let repaired=Planner.compute(data:moved,preserveToday:true,now:now)
check(repaired.blocks.reduce(0){$0+$1.minutes}==30 && repaired.blocks.allSatisfy {$0.end<=moved.events[0].date},"A moved deadline must release and reschedule an invalid frozen session")
var movedReadiness=setup([StudyWindow(startMinute:600,endMinute:720)],goal:60)
movedReadiness.events[0].studyReadiness="date"
movedReadiness.events[0].studyNotBefore=clockDate(630,on:today)
movedReadiness.frozenDay=FrozenDay(date:today,blocks:[StudyBlock(eventID:movedReadiness.events[0].id,date:clockDate(600,on:today),minutes:60)])
let movedReadyPlan=Planner.compute(data:movedReadiness,preserveToday:true,now:clockDate(645,on:today))
check(movedReadyPlan.blocks.reduce(0){$0+$1.minutes}==60 && movedReadyPlan.blocks.allSatisfy {$0.date>=clockDate(645,on:today)},"Edited material readiness must reschedule stale sessions even after the ready time passes")
// Moving a test later rebalances its remaining minutes instead of retaining today's old quota.
var postponed=setup([StudyWindow(startMinute:600,endMinute:720)],goal:100)
let oldQuota=StudyBlock(eventID:postponed.events[0].id,date:clockDate(600,on:today),minutes:100)
postponed.frozenDay=FrozenDay(date:today,blocks:[oldQuota])
postponed.records=[StudyRecord(eventID:postponed.events[0].id,date:now,minutes:10,blockID:oldQuota.id)]
postponed.events[0].date=clockDate(1380,on:dayAdding(3,to:today))
postponed.replanNeeded=true
let redistributed=Planner.compute(data:postponed,preserveToday:true,now:now)
check(redistributed.blocks.reduce(0){$0+$1.minutes}==90,"Deadline edits preserve recorded work and schedule only the remaining goal")
check(redistributed.blocks.filter{sameDay($0.date,today)}.reduce(0){$0+$1.minutes}<90,"A later deadline must rebalance today's outdated quota")
// Availability edits must release intervals even when the deadline is unchanged.
var availabilityEdit=setup([StudyWindow(startMinute:600,endMinute:720)],goal:60)
availabilityEdit.frozenDay=FrozenDay(date:today,blocks:[StudyBlock(eventID:availabilityEdit.events[0].id,date:clockDate(600,on:today),minutes:60)])
availabilityEdit.weeklyWindows=Array(repeating:[StudyWindow(startMinute:660,endMinute:720)],count:7)
availabilityEdit.replanNeeded=true
let availabilityPlan=Planner.compute(data:availabilityEdit,preserveToday:true,now:now)
check(!availabilityPlan.blocks.isEmpty && availabilityPlan.blocks.allSatisfy {$0.date>=clockDate(660,on:today)},"Availability changes must immediately discard old session times")
check(availabilityPlan.blocks.reduce(0){$0+$1.minutes}==60,"Replanning keeps the complete remaining goal")
var readyGoal = setup([StudyWindow(startMinute:600,endMinute:900)], goal:90, days:2)
let readyID = readyGoal.events[0].id
readyGoal.records = [StudyRecord(eventID:readyID,date:now,minutes:20,blockID:UUID())]
let beforeReady = Planner.compute(data:readyGoal,preserveToday:false,now:now)
check(beforeReady.blocks.reduce(0){$0+$1.minutes}==70,"Original remaining preparation is scheduled")
readyGoal.frozenDay = FrozenDay(date:today,blocks:beforeReady.blocks.filter{sameDay($0.date,today)})
readyGoal.events[0].preparationReadyAt = now
readyGoal.replanNeeded = true
let afterReady = Planner.compute(data:readyGoal,preserveToday:true,now:now)
check(afterReady.blocks.allSatisfy{$0.eventID != readyID},"Ready goals have no future or frozen sessions")
check(readyGoal.studied(readyID)==20 && readyGoal.events[0].studyMinutes==90,"Readiness must not fabricate time or change the goal")
check(!readyGoal.events[0].assignmentDone,"Readiness is not submission completion")
let readyEncoded = try JSONEncoder().encode(readyGoal)
var resumedGoal = try JSONDecoder().decode(AppData.self,from:readyEncoded)
check(resumedGoal.events[0].preparationReadyAt != nil,"Readiness persists across save and sync")
resumedGoal.events[0].preparationReadyAt = nil
resumedGoal.replanNeeded = true
check(Planner.compute(data:resumedGoal,preserveToday:true,now:now).blocks.reduce(0){$0+$1.minutes}==70,"Resuming restores only real outstanding preparation")
var legacyObject = try JSONSerialization.jsonObject(with: readyEncoded) as! [String:Any]
var legacyEvents = legacyObject["events"] as! [[String:Any]]
legacyEvents[0].removeValue(forKey:"preparationReadyAt")
legacyObject["events"] = legacyEvents
let legacyReady = try JSONDecoder().decode(AppData.self,from:JSONSerialization.data(withJSONObject:legacyObject))
check(legacyReady.events[0].preparationReadyAt == nil,"Older plans remain readable")
print("PASS: Reserve fallback/preference/disclosure, Unavailable overlaps, Light limits, active/paused anchors, same-class rollover, 24-hour budgets, personal checklists, legacy windows")
'''
with tempfile.TemporaryDirectory(prefix='studyplan-scheduling-') as temp:
    path=Path(temp)/'Checks.swift'
    path.write_text('import Foundation\nenum ClassColor: String, Codable {case blue}\n'+helpers+models+tests)
    subprocess.run(['/usr/bin/xcrun','swift','-module-cache-path',temp+'/cache',str(path)],check=True)
