from pathlib import Path
import tempfile, subprocess
root=Path(__file__).resolve().parent.parent
source=(root/'StudyPlan/ContentView.swift').read_text()
helpers=source[source.index('func minutesLabel'):source.index('struct ClassColorChooser')]
models=source[source.index('struct SchoolClass'):source.index('// MARK: - Widget export')]
store=source[source.index('final class StudyStore:'):source.index('// MARK: - Root')]
def method(name):
    import re
    match=re.search(r'    (?:private )?func '+name+r'\(',store)
    start=match.start(); opening=store.index('{',start); depth=1; i=opening+1
    while depth:
        if store[i]=='{':depth+=1
        if store[i]=='}':depth-=1
        i+=1
    text=store[start:i]
    text='\n'.join(line for line in text.splitlines() if 'UNUserNotificationCenter.current().removePendingNotificationRequests' not in line)
    return text
functions='\n'.join(method(n) for n in ['replan','markClassFinished','sessionRemaining','startTimer','finishTimer','log','undoRecord'])
stub='''
func AudioServicesPlayAlertSound(_ sound: Int) {}
@MainActor final class SessionTestStore {
 var data=AppData()
 var presentFocusTimer=false
 var sessionFinished=false
 var lastPlanMinute:Int?
 func event(_ id:UUID)->Deadline? {data.events.first {$0.id==id}}
 func save() {}
 func scheduleTimerAlert() {}
 func captureDay(_ date:Date,blocks:[StudyBlock]) {}
 func notifyReserveIfNeeded(_ plan:StudyPlan) {}
'''+functions+'\n}\n'
tests=r'''
@MainActor func runFlow() {
 func check(_ value:Bool,_ message:String) {if !value {fatalError(message)}}
 let store=SessionTestStore()
 let calendar=SchoolClass(name:"Math",color:.blue)
 let now=Date()
 let test=Deadline(classID:calendar.id,kind:.test,title:"Test",date:dayAdding(2,to:now),studyMinutes:100)
 let old=StudyBlock(eventID:test.id,date:now,minutes:30)
 store.data.classes=[calendar];store.data.events=[test]
 store.data.weeklyMinutes=Array(repeating:1440,count:7)
 store.data.weeklyWindows=Array(repeating:[StudyWindow(startMinute:0,endMinute:1440)],count:7)
 store.data.frozenDay=FrozenDay(date:dayStart(now),blocks:[old])
 store.data.records=[StudyRecord(eventID:test.id,date:now,minutes:10,blockID:old.id)]
 var visible=old;visible.minutes=20
 store.startTimer(visible)
 check(store.data.focus?.targetMinutes==20,"Start must preserve all remaining minutes")
 check(store.data.focus?.blockID != old.id,"Fresh timer needs an independent record identity")
 let activeID=store.data.focus!.blockID
 check(store.data.frozenDay!.blocks.contains {$0.id==activeID},"Replan must retain active timer")
 check(Planner.frozenBlocks(data:store.data,now:now).first(where:{$0.id==activeID})?.minutes==20,"Active progress must not subtract earlier logs twice")
 store.data.focus?.runningSince=nil
 store.data.focus?.accumulatedSeconds=1200
 store.finishTimer()
 check(store.data.focus==nil,"Submit clears active timer")
 check(store.data.studied(test.id)==30,"Submit saves exactly the target without double counting")
 check(store.data.frozenDay!.blocks.allSatisfy {$0.eventID != test.id},"Finished class should leave today's sessions")
 let remaining=Planner.compute(data:store.data,preserveToday:true).blocks.filter {$0.eventID==test.id}.reduce(0) {$0+$1.minutes}
 check(remaining==70,"Unstudied minutes roll forward")
 let last=store.data.records.last!.id
 store.undoRecord(last)
 check(store.data.completedStudyDays?.isEmpty==true,"Undo restores today's eligibility")
 check(store.data.studied(test.id)==10,"Undo preserves unrelated recorded progress")
 print("PASS: actual store start/replan/submit flow, fresh timer IDs, no double subtraction, class completion, rollover, undo")
}
MainActor.assumeIsolated {runFlow()}
'''
with tempfile.TemporaryDirectory(prefix='studyplan-session-') as temp:
    f=Path(temp)/'Checks.swift';f.write_text('import Foundation\nenum ClassColor:String,Codable {case blue}\n'+helpers+models+stub+tests)
    subprocess.run(['/usr/bin/xcrun','swift','-module-cache-path',temp+'/cache',str(f)],check=True)
