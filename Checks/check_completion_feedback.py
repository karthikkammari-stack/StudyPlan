from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parent.parent
source = (root / "Ignite/StudyListCards.swift").read_text()
model = source[source.index("@MainActor final class StudyCompletionPresentation"):source.index("/// The same readable task layout")]
checks = """
let presentation = await MainActor.run { StudyCompletionPresentation() }
let id = UUID()
await MainActor.run {
    var commits = 0
    precondition(presentation.complete(id, reduceMotion: true) { commits += 1 })
    precondition(commits == 1, "Completion must save before the visual delay")
    precondition(presentation.pending.contains(id), "A saved completion stays visible for acknowledgement")
    precondition(!presentation.complete(id, reduceMotion: true) { commits += 1 })
    precondition(commits == 1, "Repeated taps must not toggle a completed assignment back")
}
try await Task.sleep(for: .milliseconds(650))
await MainActor.run { precondition(!presentation.pending.contains(id), "Visual acknowledgement must expire") }
print("PASS: immediate save, visible acknowledgement, duplicate protection, and expiry")
"""
with tempfile.TemporaryDirectory(prefix="studyplan-completion-") as folder:
    path = Path(folder) / "Check.swift"
    path.write_text("import Foundation\nimport SwiftUI\nimport Combine\n" + model + checks)
    subprocess.run(["/usr/bin/xcrun", "swift", "-module-cache-path", folder + "/cache", str(path)], check=True)
