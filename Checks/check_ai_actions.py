"""Exercise the shared validation used by both online and Apple model proposals."""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parent.parent
ns={"__file__":str(root/'Checks/check_assistant.py')}
script=(root/'Checks/check_assistant.py').read_text()
exec(script[:script.index('with tempfile.')],ns)
s=(root/'StudyPlan/StudyAssistant.swift').read_text()
remote=s[s.index('struct AssistantRemoteResult'):s.index('@MainActor\nenum StudyAssistantOnline')]
decoder=s[s.index('    static func decode('):s.index('\n}\n\nstruct StudyAssistantView')]
extra='''
enum CanvasFeedError: Error { case message(String) }
struct OnlineAIResult: Decodable { let questions: [String] }
enum StudyPlanOnlineAI {
 static func localDate(_ raw:String?,time:String)->Date? {
  guard let raw else {return nil}; let f=DateFormatter(); f.dateFormat="yyyy-MM-dd HH:mm"; f.isLenient=false; return f.date(from:raw+" "+time)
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
 precondition(store.data.checklistTasks?.first?.done==false,"Decoding must never mutate data")
 print("PASS: shared Apple/online proposal validation, exact IDs, context consent, budgets, unsupported actions, and no mutation before confirmation")
}
try MainActor.assumeIsolated {try run()}
'''
with tempfile.TemporaryDirectory(prefix='studyplan-ai-') as folder:
 p=Path(folder)/'Checks.swift'
 p.write_text('import Foundation\nenum ClassColor: String,Codable {case blue}\n'+ns['helpers']+ns['models']+ns['voice']+ns['stub']+ns['router']+remote+extra+tests)
 subprocess.run(['/usr/bin/xcrun','swift','-module-cache-path',folder+'/cache',str(p)],check=True)
