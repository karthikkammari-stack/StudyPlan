from pathlib import Path
import subprocess, tempfile, os
root = Path(__file__).resolve().parent.parent
source = (root/'Ignite/IgniteAgeAccess.swift').read_text()
policy = source[source.index('nonisolated enum IgniteAgeAccess'):source.index('struct IgniteAccessRoot')]
with tempfile.TemporaryDirectory() as temp:
    test = Path(temp)/'main.swift'
    test.write_text('import Foundation\n'+policy+'''
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = .current
func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
}
let before = date(2026, 11, 1, 23)
let birthday = date(2013, 11, 2)
let eligibility = IgniteAgeAccess.eligibility(for: birthday, now: before)
precondition(eligibility == "2026-11-02")
precondition(!IgniteAgeAccess.isEligible(eligibility, now: before))
precondition(IgniteAgeAccess.isEligible(eligibility, now: date(2026, 11, 2)))
precondition(IgniteAgeAccess.isEligible(eligibility, now: date(2027, 11, 2)))
precondition(!IgniteAgeAccess.isEligible(nil))
precondition(!IgniteAgeAccess.isEligible("2026-02-30"))
precondition(!IgniteAgeAccess.isEligible("bad-date"))
precondition(IgniteAgeAccess.eligibility(for: date(2027, 1, 1), now: before) == nil)
precondition(IgniteAgeAccess.eligibility(for: date(1800, 1, 1), now: before) == nil)
let leap = IgniteAgeAccess.eligibility(for: date(2012, 2, 29), now: before)!
precondition(!IgniteAgeAccess.isEligible(leap, now: date(2025, 2, 27)))
precondition(IgniteAgeAccess.isEligible(leap, now: date(2025, 3, 1)))
print("Age eligibility states passed")
''')
    subprocess.run(['xcrun','swift','-module-cache-path',str(Path(temp)/'cache'),str(test)],check=True)
app=(root/'Ignite/IgniteApp.swift').read_text()
assert 'init() { StudyNotificationDelegate.configure() }' in app
assert 'guard IgniteAgeAccess.allowed else { return }' in app
assert 'StudyAccount.configure()' not in app
assert 'StudyLaunchView()' in source and 'StudyAccount.configure()' in source
assert 'eraseLocal' not in source and 'deleteCloudAccount' not in source
assert 'DatePicker' in source
assert '@AppStorage(IgniteAgeAccess.eligibilityKey)' in source
assert '@AppStorage("birthday")' not in source
print('Startup gating and non-destructive migration checks passed')
