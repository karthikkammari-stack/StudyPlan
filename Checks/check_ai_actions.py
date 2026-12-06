"""Exercise the shared validation used by both online and Apple model proposals."""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parent.parent
ns={"__file__":str(root/'Checks/check_assistant.py')}
script=(root/'Checks/check_assistant.py').read_text()
exec(script[:script.index('with tempfile.')],ns)
s=(root/'Ignite/StudyAssistant.swift').read_text()
remote=s[s.index('struct AssistantRemoteResult'):s.index('@MainActor\nenum StudyAssistantOnline')]
decoder=s[s.index('    static func decode('):s.index('\n}\n\nstruct StudyAssistantView')]
proposal=(root/'Ignite/StudyAssistantProposal.swift').read_text().replace('import Foundation','')
extra='''
enum CanvasFeedError: Error { case message(String) }
struct OnlineAIResult: Decodable { let questions: [String] }
enum StudyPlanOnlineAI {
 static func localDate(_ raw:String?,time:String?)->Date? {
  guard let raw, let time else {return nil}; let f=DateFormatter(); f.dateFormat="yyyy-MM-dd HH:mm"; f.isLenient=false; return f.date(from:raw+" "+time)
 }
 static func command(_ result:OnlineAIResult,text:String,calendars:[SchoolClass]) throws -> VoiceCommand { throw CanvasFeedError.message("Unsupported action") }
}
@MainActor enum SharedDecoder {
'''+decoder+'\n}\n'
tests=r'''
@MainActor func run() throws {
 let store=StudyStore();let math=SchoolClass(name:"Math",color:.blue);store.data.classes=[math]
 func decode(_ payload:[String:Any],context:Bool=true) throws -> StudyAssistantAction {
  try SharedDecoder.decode(JSONSerialization.data(withJSONObject:payload),text:"request",store:store,shareContext:context)
 }
 func rejected(_ payload:[String:Any],context:Bool=true) {
  do {_ = try decode(payload,context:context); fatalError("Accepted invalid proposal: \(payload)")} catch {}
 }
 let task=ChecklistTask(classID:math.id,title:"Calculator"); store.data.checklistTasks=[task]
 if case .checklist(let id,let title)=try decode(["action":"checklist_add","title":"Pencil","calendarID":math.id.uuidString]) {precondition(id==math.id && title=="Pencil")} else {fatalError("Valid checklist")}
 if case .completeTask(let id)=try decode(["action":"checklist_complete","targetID":task.id.uuidString]) {precondition(id==task.id)} else {fatalError("Valid completion")}
 rejected(["action":"checklist_add","title":"x","calendarID":UUID().uuidString])
 rejected(["action":"checklist_add","title":"  "])
 rejected(["action":"checklist_complete","targetID":task.id.uuidString],context:false)
 rejected(["action":"checklist_complete","targetID":UUID().uuidString])
 rejected(["action":"timer_start","targetID":UUID().uuidString])
 rejected(["action":"availability","studyMinutes":1441,"date":"2030-01-01"])
 rejected(["action":"availability","studyMinutes":-1,"date":"2030-01-01"])
 rejected(["action":"answer","answer":""])
 rejected(["action":"delete_all_data"])

 let tomorrow = dayAdding(1,to:Date()); let f=DateFormatter(); f.dateFormat="yyyy-MM-dd"; let date=f.string(from:tomorrow)
 let event:[String:Any] = ["action":"add","kind":"Event","title":"Library","calendarID":math.id.uuidString,"date":date,"time":"15:00","endDate":date,"endTime":"16:00"]
 let budget:[String:Any] = ["action":"availability","date":date,"studyMinutes":90]
 let batch:[String:Any] = ["action":"batch","answer":"Tomorrow’s plan","actions":[event,budget,["action":"checklist_add","title":"Bring notes"],["action":"plan"]]]
 let before=store.data.events.count
 guard case .proposal(let proposal)=try decode(batch) else {fatalError("Expected preview")}
 precondition(proposal.changes.count==4 && store.data.events.count==before,"Preview must not mutate")
 rejected(["action":"batch","actions":[]])
 rejected(["action":"batch","actions":[budget,budget]])
 rejected(["action":"batch","actions":[event,event]])
 rejected(["action":"batch","actions":[["action":"timer_submit"]]])
 rejected(["action":"batch","actions":[["action":"batch","actions":[budget]]]])
 rejected(["action":"batch","actions":Array(repeating:budget,count:21)])
 rejected(["action":"batch","actions":[["action":"add","kind":"Event","title":"Incomplete","calendarID":math.id.uuidString,"date":date,"time":"15:00"]]])
 try proposal.apply(store:store)
 precondition(store.data.events.count==before+1 && store.data.overrides.contains {$0.minutes==90},"All changes applied")
 precondition(store.data.checklistTasks?.contains {$0.title=="Bring notes"}==true,"Personal task applied")
 let countAfter=store.data.events.count
 do { try proposal.apply(store:store); fatalError("Duplicate application") } catch {}
 precondition(store.data.events.count==countAfter,"Failure must not partly apply")
 rejected(batch) // Now overlaps/duplicates an existing event.
 print("PASS: multi-change preview, explicit blocks, personal tasks, budgets, no partial writes, duplicate/overlap rejection, bounded and non-nested proposals")
 precondition(store.data.checklistTasks?.first?.done==false,"Decoding must never mutate data")
 print("PASS: shared Apple/online proposal validation, exact IDs, context consent, budgets, unsupported actions, and no mutation before confirmation")
}
try MainActor.assumeIsolated {try run()}
'''
with tempfile.TemporaryDirectory(prefix='studyplan-ai-') as folder:
 p=Path(folder)/'Checks.swift'
 p.write_text('import Foundation\nenum ClassColor: String,Codable {case blue}\n'+ns['helpers']+ns['models']+ns['voice']+ns['stub'].replace(' func event(', ' func replan() {}\n func event(')+ns['router']+remote+extra+proposal+tests)
 subprocess.run(['/usr/bin/xcrun','swift','-module-cache-path',folder+'/cache',str(p)],check=True)
