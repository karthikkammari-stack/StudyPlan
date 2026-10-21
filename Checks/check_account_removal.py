from pathlib import Path
import tempfile,subprocess
root=Path(__file__).resolve().parent.parent
storage=(root/'StudyPlan/StudyAccountStorage.swift').read_text()
apple=(root/'StudyPlan/StudyAppleSignIn.swift').read_text()
def extract(marker):
 a=apple.index(marker);b=apple.index('{',a);depth=1;i=b+1
 while depth:
  if apple[i]=='{':depth+=1
  if apple[i]=='}':depth-=1
  i+=1
 return apple[a:i]
nonce='enum NonceChecks {\n'+extract('    static func freshNonce()')+'\n'+extract('    static func hash(')+'\n}\n'
tests=r'''
func check(_ condition:Bool,_ message:String) {precondition(condition,message)}
let directory=URL(fileURLWithPath:CommandLine.arguments[1])
let names=["studyplan-account-one.json","studyplan-account-one.recovery.json","studyplan-account-two.json","studyplan-account-two.recovery.json","studyplan-v3.json"]
for name in names {try Data("private study plan".utf8).write(to:directory.appending(path:name))}
try StudyAccountStorage.eraseFiles(for:"one",directory:directory)
check(!FileManager.default.fileExists(atPath:directory.appending(path:names[0]).path),"Delete the requested account's primary save")
check(!FileManager.default.fileExists(atPath:directory.appending(path:names[1]).path),"Delete the recovery copy too")
for name in names.dropFirst(2) {check(FileManager.default.fileExists(atPath:directory.appending(path:name).path),"Other accounts and guest data must survive")}
try StudyAccountStorage.eraseFiles(for:"one",directory:directory)
do {try StudyAccountStorage.eraseFiles(for:"../",directory:directory);fatalError("Invalid account IDs must not select other files")} catch {}
var nonces=Set<String>()
for _ in 0..<64 {
 let nonce=try NonceChecks.freshNonce()
 check(nonce.count==43 && nonce.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0=="-" || $0=="_") },"Nonce must encode 256 secure random bits without URL-unsafe characters")
 check(nonces.insert(nonce).inserted,"Every authorization uses a fresh nonce")
}
check(NonceChecks.hash("abc")=="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad","Apple nonce hashing uses SHA-256")
print("PASS: account-owned file deletion, recovery deletion, other-account/guest isolation, retry idempotence, path protection, fresh secure nonces and SHA-256")
'''
with tempfile.TemporaryDirectory(prefix='studyplan-account-removal-') as temp:
 p=Path(temp)/'Checks.swift';p.write_text('import Security\nimport CryptoKit\n'+storage+nonce+tests)
 subprocess.run(['/usr/bin/xcrun','swift','-module-cache-path',temp+'/cache',str(p),temp],check=True)
