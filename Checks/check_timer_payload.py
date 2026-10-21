from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parent.parent
source=(root/'StudyTimerShared.swift').read_text()
snapshot=source[source.index('nonisolated struct StudyTimerSnapshot'):source.index('nonisolated struct StudyTimerAttributes')]
tests=r'''
func check(_ v:Bool,_ m:String) {precondition(v,m)}
let now=Date(timeIntervalSince1970:1000)
let legacy="""
{"sessionID":"04C535C1-59A7-41DA-BF58-16C264E1D9C7","title":"Unit 3 test","targetMinutes":45,"accumulatedSeconds":300}
"""
let old=try JSONDecoder().decode(StudyTimerSnapshot.self,from:Data(legacy.utf8))
check(old.calendarName==nil && old.isGeneralStudy==nil,"Old timer payloads must keep loading after update")
check(old.title=="Unit 3 test" && old.elapsed(at:now)==300,"Migration preserves title and studied time")
let session=StudyTimerSnapshot(sessionID:UUID(),title:"Unit 3 test",targetMinutes:45,accumulatedSeconds:300,runningSince:now,calendarName:"Calculus BC",isGeneralStudy:false)
let payload=try JSONEncoder().encode(session)
let restored=try JSONDecoder().decode(StudyTimerSnapshot.self,from:payload)
check(restored.calendarName=="Calculus BC" && restored.isGeneralStudy==false,"Deadline sessions pass calendar and event identity to Lock Screen")
let general=StudyTimerSnapshot(sessionID:UUID(),title:"General study · Chemistry",targetMinutes:25,accumulatedSeconds:0,runningSince:now,calendarName:"Chemistry",isGeneralStudy:true)
check(try JSONDecoder().decode(StudyTimerSnapshot.self,from:JSONEncoder().encode(general)).isGeneralStudy==true,"General study remains distinguishable")
check(session.elapsed(at:now.addingTimeInterval(60))==360,"Adding labels cannot change timer accounting")
check(session.finishDate==now.addingTimeInterval(2400),"Adding labels cannot change session expiry")
check(payload.count<4096,"ActivityKit state stays comfortably under its 4KB limit")
print("PASS: old/new timer payloads, class labels, general study identity, unchanged elapsed/expiry, and payload size")
'''
with tempfile.TemporaryDirectory(prefix='studyplan-timer-payload-') as tmp:
 p=Path(tmp)/'Checks.swift';p.write_text('import Foundation\nnonisolated let studyTimerGroup="group.test"\n'+snapshot+tests)
 subprocess.run(['/usr/bin/xcrun','swift','-module-cache-path',tmp+'/cache',str(p)],check=True)
