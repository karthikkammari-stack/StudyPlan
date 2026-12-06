from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parent.parent
source=(root/'Ignite/GoogleCalendarAwait.swift').read_text()
tests='''
@main struct Check {
 @MainActor static func main() async throws {
  let success = try await GoogleCalendarAwait.run(seconds: 1, message: "timeout") { 42 }
  precondition(success == 42)
  let start = Date()
  do {
   let _:Int = try await GoogleCalendarAwait.run(seconds: 0.02, message: "expected timeout") {
    await withCheckedContinuation { continuation in
     Task { try? await Task.sleep(for: .milliseconds(120)); continuation.resume(returning: 7) }
    }
   }
   fatalError("Expected a timeout")
  } catch { precondition(error.localizedDescription == "expected timeout") }
  precondition(Date().timeIntervalSince(start) < 0.1, "A late SDK callback must not hold the caller open")
  try await Task.sleep(for: .milliseconds(150)) // late completion must not resume twice
  let cancelled = Task { @MainActor in
   try await GoogleCalendarAwait.run(seconds: 5, message: "wrong timeout") { try await Task.sleep(for: .seconds(4)); return 1 }
  }
  cancelled.cancel()
  do { _ = try await cancelled.value; fatalError("Expected cancellation") } catch is CancellationError {} 
  print("PASS: successful response, bounded SDK wait, ignored late callback, cancellation")
 }
}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d);(p/'Check.swift').write_text(source+tests)
 subprocess.run(['/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc','-sdk','/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk','-parse-as-library','-module-cache-path','/private/tmp/ignite-google-timeout-cache',str(p/'Check.swift'),'-o',str(p/'check')],check=True)
 subprocess.run([str(p/'check')],check=True)
