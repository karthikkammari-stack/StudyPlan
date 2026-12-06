from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parent.parent
source=(root/'Ignite/StudyOnboarding.swift').read_text()
policy=source[source.index('enum StudyLaunchStage'):source.index('struct StudyLaunchView:')]
tests=r'''
func check(_ value:Bool,_ message:String){precondition(value,message)}
func stage(_ resolved:Bool=true,_ signedIn:Bool=true,_ preparing:Bool=false,_ choice:Bool=false,_ conflict:Bool=false,_ completed:Bool=false,_ timer:Bool=false)->StudyLaunchStage{
 StudyLaunchPolicy.stage(authResolved:resolved,signedIn:signedIn,preparingPlan:preparing,needsPlanChoice:choice,hasConflict:conflict,completedTour:completed,runningTimer:timer)
}
check(stage(false,false) == .restoring,"Wait for restored authentication before showing a welcome screen")
check(stage(true,false) == .signIn,"New users must see Google account creation/sign-in")
check(stage(true,true,true) == .restoring,"Wait for the initial plan load")
check(stage(true,true,false,true) == .planSetup,"Resolve existing local data before starting the tour")
check(stage(true,true,false,false,true) == .planSetup,"Account conflicts must remain reachable")
check(stage() == .walkthrough,"First sign-in starts the walkthrough")
check(stage(true,true,false,false,false,true) == .app,"Finished or skipped tours do not replay on each launch")
check(stage(true,false,false,false,false,true) == .signIn,"Signing out requires sign-in again")
check(stage(false,false,false,false,false,false,true) == .app,"An existing running timer must remain reachable during an upgrade")
check(StudyLaunchPolicy.completionKey(accountID:"one") != StudyLaunchPolicy.completionKey(accountID:"two"),"Walkthrough completion belongs to the signed-in account")
check(StudyLaunchPolicy.needsAutomaticTour(presentedBefore:false,accountCompleted:false),"New installs get an automatic tour")
check(!StudyLaunchPolicy.needsAutomaticTour(presentedBefore:true,accountCompleted:false),"Closing mid-tour must not force it again")
check(!StudyLaunchPolicy.needsAutomaticTour(presentedBefore:false,accountCompleted:true),"Existing completed tours migrate without replay")
check(!StudyLaunchPolicy.needsAutomaticTour(presentedBefore:true,accountCompleted:true),"Updates never replay a tour already shown")
check(StudyLaunchPolicy.stage(authResolved:true,signedIn:false,preparingPlan:false,needsPlanChoice:false,hasConflict:false,completedTour:true,runningTimer:false,localOnly:true) == .app,"Local-only users do not need an online account")
check(StudyLaunchPolicy.stage(authResolved:true,signedIn:false,preparingPlan:false,needsPlanChoice:false,hasConflict:false,completedTour:false,runningTimer:false,localOnly:true) == .walkthrough,"Local-only users receive the same walkthrough")
func schoolStage(_ needs: Bool, signedIn: Bool = true, choice: Bool = false, timer: Bool = false) -> StudyLaunchStage {
 StudyLaunchPolicy.stage(authResolved:true,signedIn:signedIn,preparingPlan:false,needsPlanChoice:choice,hasConflict:false,completedTour:true,runningTimer:timer,localOnly:!signedIn,needsSchoolSetup:needs)
}
check(schoolStage(true) == .schoolSetup,"Google users without a saved choice see platform setup")
check(schoolStage(false) == .app,"Saved or skipped setup does not repeat")
check(schoolStage(true,choice:true) == .planSetup,"Resolve plan ownership before connecting schoolwork")
check(schoolStage(true,timer:true) == .app,"A running timer remains reachable")
check(schoolStage(true,signedIn:false) == .app,"Local-only users are not gated")
check(StudySchoolSource.key(accountID:"one") != StudySchoolSource.key(accountID:"two"),"Platform preferences are account-specific")
print("PASS: first launch, sign-in gate, restored sessions, account setup, tour completion, account isolation, and running-timer recovery")
'''
with tempfile.TemporaryDirectory(prefix='studyplan-onboarding-') as temp:
    path=Path(temp)/'Checks.swift';path.write_text('import Foundation\n'+policy+tests)
    subprocess.run(['/usr/bin/xcrun','swift','-module-cache-path',temp+'/cache',str(path)],check=True)
