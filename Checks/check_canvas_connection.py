from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parent.parent
source=(root/'Ignite/ContentView.swift').read_text()
error=source[source.index('enum CanvasFeedError:'):source.index('final class FeedRedirectPolicy:')]
def method(name):
    start=source.index('static func '+name+'(')
    if source[start-12:start].endswith('nonisolated '): start-=12
    opening=source.index('{',start);depth=1;i=opening+1
    while depth:
        depth += (source[i]=='{')-(source[i]=='}');i+=1
    return source[start:i]
methods='\n'.join(method(n) for n in ['validatedURL','failureMessage','responseError'])
tests=r'''
let good=try CanvasCalendarFeed.validatedURL("webcal://eanes.instructure.com/feeds/calendars/fake.ics")
precondition(good.scheme=="https")
for bad in ["https://eanes.instructure.com.evil.test/feeds/calendars/x", "https://user:secret@eanes.instructure.com/feeds/calendars/x", "https://eanes.instructure.com/login/saml"] {
    do { _=try CanvasCalendarFeed.validatedURL(bad);fatalError("Unsafe feed accepted") } catch { }
}
for code in [301,401,403,404,410,429,500,503] {
    let text=CanvasCalendarFeed.failureMessage(CanvasCalendarFeed.responseError(status:code))
    precondition(!text.isEmpty && !text.contains("fake.ics"))
}
let privateURL="https://eanes.instructure.com/feeds/calendars/private-secret.ics"
let network=URLError(.timedOut,userInfo:[NSURLErrorFailingURLErrorKey:URL(string:privateURL)!])
let message=CanvasCalendarFeed.failureMessage(network)
precondition(message.contains("too long") && !message.contains("private-secret"))
precondition(CanvasCalendarFeed.failureMessage(URLError(.notConnectedToInternet)).contains("network"))
print("PASS: feed host/credential restrictions, webcal normalization, specific response errors, and private-link redaction")
'''
with tempfile.TemporaryDirectory(prefix='ignite-connection-') as temp:
    f=Path(temp)/'Checks.swift'
    f.write_text('import Foundation\n'+error+'\nenum CanvasCalendarFeed {\n'+methods+'\n}\n'+tests)
    subprocess.run(['/usr/bin/xcrun','swift','-module-cache-path',temp+'/cache',str(f)],check=True)
