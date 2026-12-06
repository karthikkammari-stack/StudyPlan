from pathlib import Path
import tempfile, subprocess
root=Path(__file__).resolve().parent.parent
source=(root/'Ignite/GoogleClassroomImport.swift').read_text()
policy=source[source.index('nonisolated enum ClassroomImportPolicy'):source.index('private struct ClassroomReviewItem')]
with tempfile.TemporaryDirectory() as temp:
    path=Path(temp)/'main.swift'
    path.write_text('import Foundation\n'+policy+'''
NSTimeZone.default = TimeZone(identifier:"America/Chicago")!
let utc = ISO8601DateFormatter()
let day = ["year":2026,"month":11,"day":10]
precondition(ClassroomImportPolicy.dueDate(day,time:["hours":18,"minutes":30]) == utc.date(from:"2026-11-10T18:30:00Z"))
precondition(ClassroomImportPolicy.dueDate(day,time:[:]) == utc.date(from:"2026-11-10T00:00:00Z"))
precondition(ClassroomImportPolicy.dueDate(day,time:nil) == utc.date(from:"2026-11-11T05:59:00Z"))
precondition(ClassroomImportPolicy.dueDate(nil,time:nil) == nil)
precondition(ClassroomImportPolicy.dueDate(["year":2026,"month":2,"day":30],time:nil) == nil)
precondition(ClassroomImportPolicy.source(account:"a",course:"1",work:"2") != ClassroomImportPolicy.source(account:"b",course:"1",work:"2"))
print("PASS: Classroom UTC deadlines, midnight defaults, undated/invalid dates and account-scoped IDs")
''')
    subprocess.run(['xcrun','swift','-module-cache-path',temp+'/cache',str(path)],check=True)
assert 'classroom.coursework.students' not in source
assert '"studentId": "me"' in source and '"userId": "me"' in source
assert 'TURNED_IN' in source and 'seen.insert(next).inserted' in source
assert 'session.data(for: request)' in source
assert 'httpMethod = "POST"' not in source
assert 'compactMap(\\.classroomSourceKey)' in source
assert 'Auth.auth().currentUser?.uid == account.uid' in source
assert 'fields' in source and 'assignedGrade' not in source
print('PASS: read-only API scope, student-only requests, pagination guard and identity checks')

active_settings=(root/"Ignite/StudyReferencePlan.swift").read_text()
assert 'settingsRow("Google Classroom", icon: "graduationcap", utility: .classroom)' in active_settings
assert "case .classroom: NavigationStack { GoogleClassroomImportView(store: store) }" in active_settings
print("PASS: Classroom is reachable from active app settings")
