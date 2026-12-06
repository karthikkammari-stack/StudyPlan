from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parent.parent
source = (root/'Ignite/ContentView.swift').read_text()
helpers = source[source.index('func minutesLabel'):source.index('struct BrandBanner')]
models = source[source.index('struct SchoolClass'):source.index('// MARK: - Widget export')]
feed = source[source.index('struct CanvasFeedItem:'):source.index('enum CanvasCalendarFeed')]
formatting = (root/'Ignite/CanvasImportFormatting.swift').read_text()
merge = (root/'Ignite/CanvasAutoSync.swift').read_text().split('@MainActor final class')[0].replace('import BackgroundTasks','')
tests = r'''
func check(_ value: Bool, _ message: String) { precondition(value, message) }
let previewNow=Date(timeIntervalSince1970:1800000000)
let previewStart=Calendar.current.startOfDay(for:previewNow)
let oldAssignment=CanvasFeedItem(id:"past",title:"Old",date:previewStart.addingTimeInterval(-3600),dateOnly:false,kind:.assignment,studyMinutes:0)
precondition(!oldAssignment.isUpcoming(on:previewNow),"Past deadlines stay out of the default preview")
let overnight=CanvasFeedItem(id:"ongoing",title:"Overnight",date:previewStart.addingTimeInterval(-3600),endDate:previewStart.addingTimeInterval(3600),dateOnly:false,kind:.event,studyMinutes:0)
precondition(overnight.isUpcoming(on:previewNow),"Events crossing into today are not lost")

var data = AppData()
let seminar = SchoolClass(name: "Seminar", color: .blue)
data.classes = [seminar]
let date = Date(timeIntervalSince1970: 1800000000)
var item = CanvasFeedItem(id: "canvas:1", title: "Potential Solutions", date: date, dateOnly: false, kind: .assignment, sourceCourse: "Independent Study English", studyMinutes: 0)
check(CanvasSyncMerge.apply([item], to: &data), "First refresh adds the event")
check(data.events.count == 1 && data.classes.count == 1, "Reuse existing Seminar calendar")
check(data.events[0].classID == seminar.id, "Correct class")
let id = data.events[0].id
data.events[0].assignmentDone = true
data.events[0].assignmentCompletedAt = date
data.events[0].studyMinutes = 90
data.records = [StudyRecord(eventID: id, date: date, minutes: 10, blockID: UUID())]
item.date = date.addingTimeInterval(86400)
item.title = "Potential Solutions — revised"
check(!CanvasSyncMerge.apply([item], to: &data), "Existing Canvas IDs are skipped even when their source date changes")
check(data.events.count == 1 && data.events[0].id == id, "Stable IDs prevent duplicates")
check(data.events[0].assignmentDone && data.events[0].studyMinutes == 90 && data.records.count == 1, "Preserve completion, goal, and records")
check(data.events[0].date == date && data.events[0].title == "Potential Solutions", "Automatic checks preserve existing event dates and titles")
CanvasReviewMerge.apply([item], to: &data)
check(data.events[0].date == item.date && data.events[0].title == item.title, "Explicit manual review still updates existing events")
check(!CanvasSyncMerge.apply([item], to: &data), "Unchanged refresh is a no-op")
check(!CanvasSyncMerge.apply([], to: &data) && data.events.count == 1, "Missing feed entries are retained")
item.id = "canvas:2"; item.sourceCourse = "New subject"
check(CanvasSyncMerge.apply([item], to: &data), "New course imports")
check(data.classes.count == 2 && data.events.count == 2, "Create the shared Canvas calendar for unmatched courses")
check(!CanvasSyncMerge.apply([item], to: &data) && data.classes.count == 2, "Repeated new course refresh does not duplicate")
let canvasCalendar = data.classes.first { $0.name == "Canvas" }!
check(data.events.last!.classID == canvasCalendar.id, "Unmatched source goes into Canvas")
item.id = "canvas:unmatched-two"; item.sourceCourse = "A completely different course"
_ = CanvasSyncMerge.apply([item], to: &data)
check(data.classes.count == 2 && data.events.last!.classID == canvasCalendar.id, "All unmatched courses share one Canvas calendar")
item.id = "canvas:deleted"
data.canvasIgnoredSourceKeys = [item.id]
let priorCount = data.events.count
_ = CanvasSyncMerge.apply([item], to: &data)
check(data.events.count == priorCount, "Automatic refresh must not resurrect a deleted Canvas item")
item.id = "canvas:3"; item.kind = .quiz
_ = CanvasSyncMerge.apply([item], to: &data)
check(data.events.last!.studyMinutes == 0, "Automatic tests do not invent study goals")
item.id = "canvas:club"; item.sourceCourse = "Mu Alpha Theta"
_ = CanvasSyncMerge.apply([item], to: &data)
let extracurricular = data.classes.first { $0.name == "Extracurriculars" }!
check(data.events.last!.classID == extracurricular.id, "Create and route club into Extracurriculars")
item.sourceCourse = "NHS"; item.id = "canvas:nhs"
_ = CanvasSyncMerge.apply([item], to: &data)
check(data.events.last!.classID == extracurricular.id, "Multiple clubs reuse Extracurriculars")
data.events[0].title = "HW6A (CHEMISTRY 1 HONORS - KARANDIKAR - 8)"
check(CanvasImportFormatting.cleanSavedTitles(in: &data), "Clean existing imports without waiting for the network")
check(data.events[0].title == "HW6A", "Remove saved section metadata")
check(data.events[0].assignmentDone && data.records.count == 1, "Saved cleanup preserves progress")
check(!CanvasImportFormatting.cleanSavedTitles(in: &data), "Saved cleanup is idempotent")
let newMatch = SchoolClass(name: "New subject", color: .blue)
data.classes.append(newMatch)
item.id = "canvas:2"; item.sourceCourse = "New subject"
let stableID = data.events.first { $0.canvasSourceKey == item.id }!.id
_ = CanvasSyncMerge.apply([item], to: &data)
check(data.events.first { $0.id == stableID }!.classID == canvasCalendar.id, "Automatic checks never move an existing event")
CanvasReviewMerge.apply([item], to: &data)
check(data.events.first { $0.id == stableID }!.classID == newMatch.id, "Manual review can move an existing event into a matching calendar")
check(data.classes.filter { $0.name == "Canvas" }.count == 1, "Keep a single shared Canvas fallback")
var reviewed = AppData(); reviewed.classes = [seminar]
var included = item; included.id = "manual:included"; included.selected = true; included.calendarID = seminar.id; included.kind = .test; included.studyMinutes = 45
var excluded = item; excluded.id = "manual:excluded"; excluded.selected = false
CanvasReviewMerge.apply([included,excluded],to:&reviewed)
check(reviewed.events.count == 1 && reviewed.events[0].canvasSourceKey == included.id,"Switch excludes unchecked events from batch import")
check(reviewed.events[0].studyReadiness == "waiting", "New reviewed assessments retain readiness hold")
let reviewedID = reviewed.events[0].id
reviewed.events[0].topics = [TestTopic(name:"Topic",confidence:2)]
CanvasReviewMerge.apply([included],to:&reviewed)
check(reviewed.events.count == 1 && reviewed.events[0].id == reviewedID,"Repeated manual import updates stable IDs")
check(reviewed.events[0].topics?.first?.name == "Topic","Manual review preserves existing study topics")
reviewed.canvasIgnoredSourceKeys = [included.id]
CanvasReviewMerge.apply([included],to:&reviewed)
check(!(reviewed.canvasIgnoredSourceKeys ?? []).contains(included.id),"Explicit selection restores a previously deleted Canvas item")
var dateOnlyEvent = CanvasFeedItem(id:"date-only-event",title:"School holiday",date:date,dateOnly:true,kind:.event,studyMinutes:0)
check(dateOnlyEvent.canImport && !dateOnlyEvent.suggestsTimeReview,"Ordinary date-only events import without review prompts")
var dateOnlyQuiz = dateOnlyEvent; dateOnlyQuiz.kind = .quiz
check(dateOnlyQuiz.canImport && dateOnlyQuiz.suggestsTimeReview,"Date-only quizzes suggest review without blocking import")
var timedQuiz = dateOnlyQuiz; timedQuiz.dateOnly = false
check(timedQuiz.canImport && timedQuiz.suggestsTimeReview,"Timed academic items may suggest review but still import immediately")
let midnight = Calendar.current.startOfDay(for: date)
var noTime = CanvasFeedItem(id:"date-only-assignment",title:"Homework",date:midnight,dateOnly:true,kind:.assignment,studyMinutes:0)
let endOfDay = Calendar.current.date(bySettingHour:23,minute:59,second:0,of:midnight)!
check(noTime.importDate == endOfDay,"Date-only assignments are due at 11:59 PM on the same day")
var legacy = AppData(); let legacyClass=SchoolClass(name:"Chemistry",color:.blue); legacy.classes=[legacyClass]
var saved=Deadline(classID:legacyClass.id,kind:.assignment,title:"Homework",date:midnight,studyMinutes:0); saved.canvasSourceKey=noTime.id; legacy.events=[saved]
check(CanvasSyncMerge.apply([noTime],to:&legacy),"Repair old midnight placeholders on refresh")
check(legacy.events[0].date == endOfDay && legacy.events[0].id == saved.id,"Repair keeps event identity")
check(!CanvasSyncMerge.apply([noTime],to:&legacy),"Repair is idempotent")
noTime.dateOnly=false
check(noTime.importDate == midnight,"Preserve an explicit midnight deadline")
noTime.dateOnly=true; noTime.timeReviewed=true
check(noTime.importDate == midnight,"Preserve a reviewed midnight time")
dateOnlyQuiz.timeReviewed = true
check(dateOnlyQuiz.canImport && !dateOnlyQuiz.suggestsTimeReview,"Review acknowledgement changes the hint, not import eligibility")
check(CanvasFeedItem.inferredKind(title:"Quiz 4",assignmentSource:true) == .quiz,"Recognize quizzes")
check(CanvasFeedItem.inferredKind(title:"HW6A",assignmentSource:false) == .assignment,"Recognize homework titles")
check(CanvasFeedItem.inferredKind(title:"School holiday",assignmentSource:false) == .event,"Keep calendar events as events")
check(CanvasFeedItem.inferredKind(title:"Programming contest",assignmentSource:false) == .event,"Do not mistake contest for a test")
check(CanvasFeedItem.inferredKind(title:"Quiz Bowl meeting",assignmentSource:false) == .event,"Do not mistake club meetings for quizzes")
print("PASS: new-only automatic imports, stable IDs, explicit manual updates, course matching, and preserved progress")
'''
with tempfile.TemporaryDirectory(prefix='studyplan-sync-') as temp:
    path = Path(temp)/'Checks.swift'
    path.write_text('import Foundation\nenum ClassColor: String, Codable, CaseIterable {case blue}\n'+helpers+models+feed+formatting+merge+tests)
    subprocess.run(['/usr/bin/xcrun','swift','-module-cache-path',temp+'/cache',str(path)],check=True)
