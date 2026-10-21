from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parent.parent
s=(root/'StudyPlan/ContentView.swift').read_text()
helpers=s[s.index('func minutesLabel'):s.index('struct BrandBanner')]
models=s[s.index('struct SchoolClass'):s.index('// MARK: - Widget export')]
a=s.index('    @Published var data = AppData()');b=s.index('\n',s.index('    private var cachedDisplayPlan:',a))
properties=s[a:b].replace('@Published ','')
a=s.index('    func plan(now:');b=s.index('\n    func ',a+10)
method=s[a:b].replace('Planner.compute','CountingPlanner.compute')
tests=r'''
enum CountingPlanner {
 static var calls=0
 static func compute(data:AppData,preserveToday:Bool,now:Date)->StudyPlan {calls+=1;return Planner.compute(data:data,preserveToday:preserveToday,now:now)}
}
func check(_ value:Bool,_ message:String){precondition(value,message)}
let store=CacheStore()
let now=Date(timeIntervalSince1970:1800000000)
_ = store.plan(now:now)
_ = store.plan(now:now.addingTimeInterval(0.4))
check(CountingPlanner.calls==1,"Rendering multiple parts of one screen must reuse the same calculation")
store.data.weeklyMinutes[0]=90
_ = store.plan(now:now)
check(CountingPlanner.calls==2,"Nested plan data changes must invalidate the cache immediately")
store.data=AppData()
_ = store.plan(now:now)
check(CountingPlanner.calls==3,"Account or whole-plan replacement must invalidate cached results")
_ = store.plan(now:now.addingTimeInterval(1))
check(CountingPlanner.calls==3,"Second-by-second timer rendering must reuse the plan between minute boundaries")
_ = store.plan(now:now.addingTimeInterval(60))
check(CountingPlanner.calls==4,"Minute advances refresh session anchors")
let test=Deadline(classID:UUID(),kind:.test,title:"Expires between ticks",date:now.addingTimeInterval(5),studyMinutes:10)
store.data.events=[test]
_ = store.plan(now:now)
check(CountingPlanner.calls==5,"Adding a deadline invalidates the plan")
_ = store.plan(now:now.addingTimeInterval(4))
check(CountingPlanner.calls==5,"Cache remains valid before the deadline")
_ = store.plan(now:now.addingTimeInterval(5))
check(CountingPlanner.calls==6,"Deadline expiry must refresh at the exact second")
_ = store.plan(now:now.addingTimeInterval(-1))
check(CountingPlanner.calls==7,"Clock rollback cannot reuse a future plan")
print("PASS: reuse during rendering, nested mutation invalidation, account replacement, and time-sensitive plan refresh")
'''
with tempfile.TemporaryDirectory(prefix='studyplan-cache-') as temp:
 p=Path(temp)/'Checks.swift'
 p.write_text('import Foundation\nenum ClassColor:String,Codable {case blue}\n'+helpers+models+'\nfinal class CacheStore {\n'+properties+'\n'+method+'\n}\n'+tests)
 subprocess.run(['/usr/bin/xcrun','swift','-module-cache-path',temp+'/cache',str(p)],check=True)
