from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parent.parent
source=(root/'Ignite/ContentView.swift').read_text()
helpers=source[source.index('func minutesLabel'):source.index('struct BrandBanner')]
models=source[source.index('struct SchoolClass'):source.index('// MARK: - Widget export')]
def method(name):
 start=source.index('    func '+name+'(');opening=source.index('{',start);depth=1;i=opening+1
 while depth:
  if source[i]=='{':depth+=1
  if source[i]=='}':depth-=1
  i+=1
 return source[start:i]
stub='''
final class RepeatStore {
 var data=AppData()
 var saves=0
 func replan() {saves+=1;data.replanNeeded=true}
 func save() {saves+=1}
'''+ '\n'.join(method(n) for n in ['saveRepeatingEvent','deleteFollowingEvents','deleteEvent'])+'\n}\n'
tests=r'''
func check(_ value:Bool,_ message:String) {precondition(value,message)}
var cal=Calendar(identifier:.gregorian);cal.timeZone=TimeZone(identifier:"America/Chicago")!
func date(_ year:Int,_ month:Int,_ day:Int,_ hour:Int=9)->Date {cal.date(from:DateComponents(year:year,month:month,day:day,hour:hour))!}
let jan31=date(2026,1,31)
let monthlyTask=ChecklistTask(classID:nil,title:"Monthly",repeatFrequency:.monthly,repeatAnchor:jan31)
let feb=monthlyTask.nextOccurrence(after:jan31)!
precondition(Calendar.current.component(.day,from:feb.scheduledDate!)==28)
let march=feb.nextOccurrence(after:feb.scheduledDate!)!
precondition(Calendar.current.component(.day,from:march.scheduledDate!)==31,"Monthly recurrence retains the original anchor")
let friday=date(2026,10,30)
let weekdayTask=ChecklistTask(classID:nil,title:"Weekday",repeatFrequency:.weekdays,repeatAnchor:friday)
let nextWeekdayTask=weekdayTask.nextOccurrence(after:friday)!
precondition(!Calendar.current.isDateInWeekend(nextWeekdayTask.scheduledDate!))
precondition(Calendar.current.component(.weekday,from:nextWeekdayTask.scheduledDate!)==2)
precondition(ChecklistTask(classID:nil,title:"One off").nextOccurrence(after:friday)==nil)
let late=monthlyTask.nextOccurrence(after:date(2026,5,5))!
precondition(late.scheduledDate! > date(2026,5,5),"Missed occurrences must not flood the checklist")

let monday=date(2026,10,19)
let daily=try EventRepeater.dates(start:monday,frequency:.daily,until:date(2026,10,21,0),calendar:cal)
check(daily.count==3,"End date is inclusive even when picker carries midnight")
let weekday=try EventRepeater.dates(start:monday,frequency:.weekdays,until:date(2026,10,26),calendar:cal)
check(weekday.count==6 && weekday.allSatisfy{!cal.isDateInWeekend($0)},"Weekdays exclude both weekend days")
let weekly=try EventRepeater.dates(start:monday,frequency:.weekly,until:date(2026,11,2),calendar:cal)
check(weekly.count==3 && weekly.allSatisfy{cal.component(.hour,from:$0)==9},"Weekly events preserve wall-clock time across DST")
check(weekly[2].timeIntervalSince(weekly[1])==Double(7*24*3600+3600),"DST transition changes elapsed interval, not the meeting time")
let fortnight=try EventRepeater.dates(start:monday,frequency:.biweekly,until:date(2026,11,16),calendar:cal)
check(fortnight.count==3 && fortnight[1]==date(2026,11,2),"Every-two-week spacing")
let monthly=try EventRepeater.dates(start:date(2027,1,31),frequency:.monthly,until:date(2027,3,31),calendar:cal)
check(monthly==[date(2027,1,31),date(2027,2,28),date(2027,3,31)],"Month-end repeats must return to the original day instead of drifting")
let yearly=try EventRepeater.dates(start:date(2024,2,29),frequency:.yearly,until:date(2028,2,29),calendar:cal)
check(yearly.count==5 && yearly.last==date(2028,2,29),"Leap-day repeats return on the next leap year")
do {_ = try EventRepeater.dates(start:monday,frequency:.daily,until:date(2026,10,18),calendar:cal);preconditionFailure("Invalid end accepted")} catch {}
do {_ = try EventRepeater.dates(start:monday,frequency:.daily,until:date(2030,1,1),calendar:cal);preconditionFailure("Unbounded series accepted")} catch {}
do {_ = try EventRepeater.dates(start:date(2026,10,24),frequency:.weekdays,until:date(2026,10,30),calendar:cal);preconditionFailure("Weekend first event accepted")} catch {}
let classID=UUID()
var meeting=Deadline(classID:classID,kind:.event,title:"Club",date:monday,studyMinutes:0)
meeting.endDate=monday.addingTimeInterval(3600)
meeting.canvasSourceKey="canvas:first"
let copies=try EventRepeater.events(from:meeting,frequency:.weekly,until:date(2026,11,2),calendar:cal)
check(copies.count==3 && Set(copies.map(\.id)).count==3,"Each occurrence gets a unique stable identity")
check(copies[0].id==meeting.id && copies[0].canvasSourceKey==meeting.canvasSourceKey,"First occurrence preserves its original identity")
check(copies.dropFirst().allSatisfy{$0.canvasSourceKey==nil},"Repeated copies cannot impersonate imported Canvas events")
check(copies.allSatisfy{$0.endDate!.timeIntervalSince($0.date)==3600 && $0.classID==classID},"Duration and calendar retained")
check(Set(copies.compactMap{$0.repeatRule?.seriesID}).count==1,"Occurrences share series identity")
let reopened=try JSONDecoder().decode([Deadline].self,from:JSONEncoder().encode(copies))
check(reopened.map(\.id)==copies.map(\.id) && reopened[1].repeatRule==copies[1].repeatRule,"Rules and IDs survive persistence")
// Each generated timed event must really block study availability.
var busy=AppData();busy.weeklyMinutes=Array(repeating:1440,count:7)
busy.weeklyWindows=Array(repeating:[StudyWindow(startMinute:0,endMinute:1440)],count:7);busy.events=copies
for event in copies {
 let slots=Planner.freeSlots(data:busy,on:event.date)
 check(slots.allSatisfy{$0.end<=event.date || $0.start>=event.endDate!},"Every repeat blocks study time")
}
let store=RepeatStore();store.data.events=[meeting]
check(store.saveRepeatingEvent(meeting,frequency:.weekly,until:date(2026,11,2)),"Save repeat series")
check(store.data.events.count==3 && store.saves==1,"Series saved and replanned once, not occurrence by occurrence")
let original=store.data.events.sorted{$0.date<$1.date}
// Save only one occurrence using the normal upsert behavior: metadata stays intact.
var moved=original[1];moved.date=moved.date.addingTimeInterval(3600);moved.endDate=moved.endDate!.addingTimeInterval(3600)
store.data.events[store.data.events.firstIndex{$0.id==moved.id}!]=moved
check(store.data.events.first{$0.id==original[2].id}?.date==original[2].date,"One-occurrence edits leave other dates alone")
var changed=moved;changed.title="New club name"
check(store.saveRepeatingEvent(changed,frequency:.weekly,until:date(2026,11,9),replacingFutureOf:moved),"Update following occurrences")
check(store.data.events.first{$0.id==original[0].id}?.title=="Club","Earlier occurrence is retained")
check(store.data.events.filter{$0.title=="New club name"}.count==3,"Future changes generate the intended occurrences")
let tail=store.data.events.filter{$0.title=="New club name"}.sorted{$0.date<$1.date}
store.deleteEvent(tail[1].id)
check(!store.data.events.contains{$0.id==tail[1].id} && store.data.events.contains{$0.id==tail[2].id},"Single deletion does not remove the series")
store.deleteFollowingEvents(tail[0])
check(store.data.events.count==1 && store.data.events[0].id==original[0].id,"Delete following keeps the past and does not regenerate removed occurrences")
let snapshot=store.data.events.map(\.id)
check(!store.saveRepeatingEvent(meeting,frequency:.daily,until:date(2030,1,1)),"Oversized series rejected")
check(store.data.events.map(\.id)==snapshot,"Failed validation cannot destroy the original plan")
let stop=try EventRepeater.events(from:copies[1],frequency:.none,until:copies[1].date,calendar:cal)
check(stop.count==1 && stop[0].repeatRule==nil && stop[0].seriesOccurrenceDate==nil,"Stopping repetition produces an ordinary event")
let editingDuringStudy=RepeatStore()
let busyClass=UUID()
let otherGoal=Deadline(classID:busyClass,kind:.test,title:"Running test",date:date(2026,11,5),studyMinutes:30)
editingDuringStudy.data.events=[otherGoal]
editingDuringStudy.data.focus=FocusSession(eventID:otherGoal.id,blockID:UUID(),topicID:nil,targetMinutes:30)
let club=Deadline(classID:busyClass,kind:.event,title:"Club meeting",date:date(2026,11,2),studyMinutes:0)
check(editingDuringStudy.saveRepeatingEvent(club,frequency:.weekly,until:date(2026,11,16)),"An unrelated running timer must not block calendar series editing")
check(editingDuringStudy.data.focus?.eventID==otherGoal.id,"Calendar edits must retain the active timer")
print("PASS: daily/weekday/weekly/biweekly/monthly/yearly repeats, DST, month-end and leap-year rules, inclusive ends, limits, unique IDs, persistence, study blocking, occurrence/future edits and deletion, atomic validation")
'''
with tempfile.TemporaryDirectory(prefix='studyplan-repeat-') as temp:
 p=Path(temp)/'Checks.swift';p.write_text('import Foundation\nenum ClassColor:String,Codable {case blue}\n'+helpers+models+stub+tests)
 subprocess.run(['/usr/bin/xcrun','swift','-module-cache-path',temp+'/cache',str(p)],check=True)
