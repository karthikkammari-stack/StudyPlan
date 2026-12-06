from pathlib import Path
root=Path(__file__).resolve().parent.parent
backup=Path('/Users/karthik/Documents/Codex/Ignite-UI-Backup-2026-11-07')
old=(backup/'Ignite/ContentView.swift').read_text()
new=(root/'Ignite/ContentView.swift').read_text()
def core(text):
    return text[text.index('struct SchoolClass'):text.index('// MARK: - Main tabs')]
assert core(old)==core(new), 'Models, planner, persistence and store operations must be preserved'
for file in ['Ignite/IgniteAgeAccess.swift','Ignite/GoogleClassroomImport.swift','Ignite/StudyAccount.swift','Ignite/CanvasAutoSync.swift']:
    assert (root/file).exists()
editor=new[new.index('struct EventEditor'):new.index('struct EventEditor')+35000]
assert 'Still preparing' not in editor
assert 'Finish preparation' in editor and 'Resume preparation' in editor and 'Mark ready' in editor
assert 'Tap Save above' not in editor
workspace=(root/'Ignite/StudyWorkspace.swift').read_text()
assert '.tabViewStyle(.page(indexDisplayMode: .never))' in workspace
assert 'FocusTimerView(store: store)' in workspace
calendar=(root/'Ignite/StudyReferenceCalendar.swift').read_text()
for action in ['Google Classroom','Canvas import','Screenshot import','Weekly review','Hour-by-hour view']:
    assert action in calendar
settings=(root/'Ignite/StudyReferencePlan.swift').read_text()
for action in ['Google Classroom','Accounts & connections','Privacy policy','App walkthrough','Notifications','Study readiness']:
    assert action in settings
print('PASS: planner/models/persistence unchanged; timer, paging, imports, settings and reversible preparation retained')
