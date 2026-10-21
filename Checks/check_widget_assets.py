"""Check actual extension assets for the oversized-image grey-box regression."""
from pathlib import Path
import json,struct,re
root=Path(__file__).resolve().parent.parent
catalog=root/'StudyPlanWidget/Assets.xcassets'
asset=catalog/'StudyPlanBrand.imageset'
images=json.loads((asset/'Contents.json').read_text())['images']
assert {i['scale'] for i in images} == {'1x','2x','3x'}, 'Need explicit device-scale renditions'
for entry in images:
 data=(asset/entry['filename']).read_bytes()
 assert data[:8]==b'\x89PNG\r\n\x1a\n'
 width,height=struct.unpack('>II',data[16:24]);scale=int(entry['scale'][0])
 assert width/scale == height/scale == 28, 'Source dimensions must fit minimal Live Activity, not merely be resized in SwiftUI'
 assert len(data)<50000, 'Keep ActivityKit image assets lightweight'
app=json.loads((root/'StudyPlan/Assets.xcassets/AccentColor.colorset/Contents.json').read_text())['colors']
widget=json.loads((catalog/'AccentColor.colorset/Contents.json').read_text())['colors']
assert app==widget, 'App and widget system accents must match'
appStyle=(root/'StudyPlan/StudyReferenceStyle.swift').read_text()
widgetStyle=(root/'StudyPlanWidget/StudyActivityStyle.swift').read_text()
for appName,widgetName in [('canvas','canvas'),('sheet','sheet'),('raised','raised'),('orange','peach')]:
 pattern=lambda name:r'static let '+name+r' = Color\(red: ([\d.]+), green: ([\d.]+), blue: ([\d.]+)\)'
 assert re.search(pattern(appName),appStyle).groups()==re.search(pattern(widgetName),widgetStyle).groups(), 'Match app palette: '+appName
for folder in ['StudyPlan','StudyPlanWidget','StudyPlan.xcodeproj']:
 for p in (root/folder).rglob('*'):
  if p.is_file() and p.suffix in ['.swift','.pbxproj','.plist','.entitlements']:
   text=p.read_text(errors='ignore')
   assert not any(term in text for term in ['StudyFocusMode','StudyPlanFocusMonitor','OPTIONAL STUDYPLAN FOCUS MODE']), 'Removed feature reference in '+str(p)
print('PASS: scale-correct 28pt logo assets, small image payloads, consistent app/widget palette, and optional Focus feature removal')
