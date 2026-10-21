import Foundation

/// Keeps Canvas course labels separate from the student-facing assignment title.
enum CanvasImportFormatting {
    static func details(_ summary: String) -> (title: String, course: String?) {
        var title = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        var course: String?
        if let range = title.range(of: #"\s*\[([^\[\]]+)\]\s*$"#, options: .regularExpression) {
            course = String(title[range]).trimmingCharacters(in: CharacterSet(charactersIn: " []\n\t"))
            title.removeSubrange(range)
        }
        if let range = title.range(of: #"\s*\([^()]+\)\s*$"#, options: .regularExpression) {
            let label = String(title[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                .dropFirst().dropLast().trimmingCharacters(in: .whitespacesAndNewlines)
            if isCanvasCourseLabel(label) {
                if course == nil { course = label }
                title.removeSubrange(range)
            }
        }
        // Keep useful bracketed content, such as [HW], while removing visual clutter.
        title = title.replacingOccurrences(of: #"[\[\]]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        title = cleanTitle(title, course: course)
        return (title.isEmpty ? summary : title, course)
    }

    private static func isCanvasCourseLabel(_ text: String) -> Bool {
        // Canvas course suffix: subject - teacher - section. This is metadata,
        // unlike parenthetical assignment instructions or mathematical expressions.
        let structure = text.range(of: #"^.+\s+[-–—]\s+[^–—]+\s+[-–—]\s*\d+[A-Za-z]?\s*$"#, options: .regularExpression) != nil
        let subject = text.range(of: #"(?i)\b(chemistry|chem|biology|bio|physics|calculus|calc|statistics|stats|english|engl|history|geography|algebra|geometry|precalculus|computer|csii|seminar|government|economics|spanish|french|latin|chinese|art|music|robotics)\b"#, options: .regularExpression) != nil
        return structure && subject
    }

    static func cleanSavedTitles(in data: inout AppData) -> Bool {
        var changed = false
        for index in data.events.indices where data.events[index].canvasSourceKey != nil {
            let event = data.events[index]
            let parsed = details(event.title)
            let calendarName = data.classes.first { $0.id == event.classID }?.name
            let clean = cleanTitle(parsed.title, course: parsed.course ?? calendarName)
            if !clean.isEmpty && clean != event.title {
                data.events[index].title = clean
                changed = true
            }
        }
        return changed
    }

    static func cleanTitle(_ title: String, course: String?) -> String {
        var result = title
        guard let expression = try? NSRegularExpression(pattern: #"\([^()]*\)"#) else { return title }
        let matches = expression.matches(in: title, range: NSRange(title.startIndex..., in: title))
        let courseWords = Set(courseKey(course ?? "").split(separator: " ").map(String.init))
        for match in matches.reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            let content = String(result[range].dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            let key = courseKey(content)
            let words = Set(key.split(separator: " ").map(String.init))
            let outside = result.replacingCharacters(in: range, with: "")
            let necessary = content.range(of: #"(?i)\b(pages?|pp|chapters?|ch|problems?|questions?|exercises?|odd|even|parts?|show|work|submit|bring|read|write|optional|required|draft|final|revised|revision|correction|retake)\b"#, options: .regularExpression) != nil
            let courseMetadata = !words.isEmpty && words.isSubset(of: courseWords)
            let administrative = content.range(of: #"(?i)^(period|section|course|class|assignment id|canvas id|id)\s*[:#-]?\s*[a-z0-9 -]+$"#, options: .regularExpression) != nil
            let emptyOrID = content.isEmpty || content.range(of: #"^\d{5,}$"#, options: .regularExpression) != nil
            let duplicate = !key.isEmpty && key == courseKey(outside)
            if !necessary && (courseMetadata || isCanvasCourseLabel(content) || administrative || emptyOrID || duplicate) {
                result.removeSubrange(range)
            }
        }
        return result.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func tokens(_ name: String) -> Set<String> {
        let aliases = ["calc": "calculus", "stats": "statistics", "stat": "statistics", "chem": "chemistry", "bio": "biology", "precalc": "precalculus", "eng": "english", "engl": "english", "phys": "physics", "gov": "government", "econ": "economics", "comp": "computer", "sci": "science", "lit": "literature", "lang": "language", "hist": "history", "geog": "geography", "psych": "psychology"]
        let ignored: Set<String> = ["ap", "honors", "hon", "course", "class", "period", "section", "semester", "the", "and"]
        let words = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        var result = Set(words.map { aliases[$0] ?? $0 }.filter { !ignored.contains($0) && Int($0) == nil })
        let isComputerScience = result.contains("cs") || (result.contains("computer") && result.contains("science")) || words.contains(where: { ["csi", "csii", "csiii", "cs1", "cs2", "cs3"].contains($0) })
        if isComputerScience {
            result.subtract(["cs", "csi", "csii", "csiii", "cs1", "cs2", "cs3", "i", "ii", "iii"])
            result.formUnion(["computer", "science"])
            if words.contains("ii") || words.contains("2") || words.contains("csii") || words.contains("cs2") { result.insert("level2") }
            else if words.contains("iii") || words.contains("3") || words.contains("csiii") || words.contains("cs3") { result.insert("level3") }
            else if words.contains("i") || words.contains("1") || words.contains("csi") || words.contains("cs1") { result.insert("level1") }
        }
        // School-specific equivalence supplied by the student.
        if result.contains("seminar") || (result.contains("english") && (result.contains("independent") || result.contains("ind") || result.contains("indep")) && (result.contains("study") || result.contains("stud"))) {
            result.subtract(["independent", "ind", "indep", "study", "stud", "english"])
            result.insert("seminar")
        }
        if result.contains("csa") { result.remove("csa"); result.formUnion(["computer", "science", "a"]) }
        if result.contains("csp") { result.remove("csp"); result.formUnion(["computer", "science", "principles"]) }
        if result.contains("ush") || result.contains("apush") { result.subtract(["ush", "apush"]); result.formUnion(["us", "history"]) }
        return result
    }

    static func isClub(course: String?, title: String = "") -> Bool {
        // Classify from the Canvas course, not words in an ordinary assignment title.
        let name = (course?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? course! : title)
        let words = Set(courseKey(name).split(separator: " ").map(String.init))
        if !words.isDisjoint(with: ["club", "clubs", "extracurricular", "extracurriculars", "nhs", "deca", "fbla", "hosa", "bpa"]) { return true }
        let phrase = " " + courseKey(name) + " "
        return ["mu alpha theta", "national honor society", "national honors society", "student council", "science olympiad", "model un", "model united nations"].contains { phrase.contains(" " + $0 + " ") }
    }

    static func suggestedCalendarName(course: String?, title: String = "") -> String {
        isClub(course: course, title: title) ? "Extracurriculars" : "Canvas"
    }

    private static let mappingKey = "canvasReviewedCalendarMappings"
    private static func courseKey(_ course: String) -> String {
        course.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func remember(course: String?, calendarID: UUID) {
        guard let course else { return }
        var mappings = UserDefaults.standard.dictionary(forKey: mappingKey) as? [String: String] ?? [:]
        mappings[courseKey(course)] = calendarID.uuidString
        UserDefaults.standard.set(mappings, forKey: mappingKey)
    }

    static func matchingCalendar(course: String?, calendars: [SchoolClass], title: String = "") -> UUID? {
        if isClub(course: course, title: title) {
            return calendars.first { ["extracurriculars", "extracurricular", "ecs", "clubs"].contains(courseKey($0.name)) }?.id
        }
        guard let course else { return nil }
        if let mappings = UserDefaults.standard.dictionary(forKey: mappingKey) as? [String: String],
           let saved = mappings[courseKey(course)], let id = UUID(uuidString: saved),
           calendars.contains(where: { $0.id == id && $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != "canvas" }) { return id }
        let target = tokens(course)
        // Prefer the student's concise Seminar calendar over a previously auto-created Canvas course.
        if target.contains("seminar") {
            let seminar = calendars.filter { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "seminar" }
            if seminar.count == 1 { return seminar[0].id }
        }
        let exact = calendars.filter { $0.name.compare(course.trimmingCharacters(in: .whitespacesAndNewlines), options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        if exact.count == 1 { return exact[0].id }
        guard !target.isEmpty else { return nil }
        let matches = calendars.compactMap { calendar -> (UUID, Double)? in
            let candidate = tokens(calendar.name)
            guard !candidate.isEmpty else { return nil }
            let levels: Set<String> = ["level1", "level2", "level3"]
            let targetLevel = target.intersection(levels), candidateLevel = candidate.intersection(levels)
            if !targetLevel.isEmpty && !candidateLevel.isEmpty && targetLevel != candidateLevel { return nil }
            // Whole words only: Chemistry must never match Chemistry's unrelated title text.
            guard candidate.isSubset(of: target) || target.isSubset(of: candidate) else { return nil }
            return (calendar.id, Double(candidate.intersection(target).count) / Double(candidate.union(target).count))
        }.sorted { $0.1 > $1.1 }
        guard let best = matches.first else { return nil }
        // Ambiguous matches remain visible for manual review rather than guessing.
        if matches.count > 1 && abs(best.1 - matches[1].1) < 0.001 { return nil }
        return best.0
    }
}
