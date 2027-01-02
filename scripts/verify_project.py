#!/usr/bin/env python3
"""Static resource and project wiring checks; does not compile Swift or run iOS."""
import hashlib, json, math, re, subprocess, sys
from pathlib import Path
from xml.etree import ElementTree
root=Path(__file__).resolve().parents[1]
masters=sorted((root/'App/Resources/Instruments').glob('*.json'))
assert len(masters)==16
overrides=0
for file in masters:
    d=json.loads(file.read_text())
    assert d['schemaVersion']==1 and d['id']==file.stem
    assert 0<=d['basePitch']<=127
    assert len({v['id'] for v in d['valves']})==len(d['valves'])
    tubes={x['id']:x for x in d['tubes']}
    main=next(x for x in d['tubes'] if not x['triggerPressed'])
    assert main['basePitch']==d['basePitch']
    shifts={v['id']:v['semitones'] for v in d['valves']}
    for entry in d['fingeringOverrides']:
        for f in entry['fingerings']:
            tube=tubes[f.get('tubeID',main['id'])]
            if d['mechanism']=='valve':
                shift=sum(shifts[v] for v in f.get('valves',[]))
            else:
                shift=next(x['semitones'] for x in tube.get('positions',d['positions']) if x['id']==f['position'])
            assert abs(tube['basePitch']+shift+12*math.log2(f['harmonic'])-entry['pitch'])<=.5, file
            overrides+=1
print(f'PASS: {len(masters)} instrument JSON files, {overrides} explicit fingering candidates')
score=json.loads((root/'App/Resources/Scores/sample_001.json').read_text())
cursor=0; tempos=[]; notes=[]; velocity=80
for e in score['tracks'][0]['notes']:
    tick=e.get('tick',cursor)
    if 'bpm' in e: tempos.append((tick,e['bpm']))
    if 'velocity' in e: velocity=e['velocity']
    if 'pitch' in e: notes.append((e['pitch'],tick,e['duration'],velocity))
    cursor=max(cursor,tick+e.get('duration',e.get('rest',0)))
def seconds(tick):
    prev=0; bpm=120; result=0
    for t,b in tempos:
        if t>tick: break
        result+=(t-prev)/score['ticksPerQuarterNote']*60/bpm
        prev=t;bpm=b
    return result+(tick-prev)/score['ticksPerQuarterNote']*60/bpm
assert [n[1] for n in notes]==[0,480,960,1200,1920,2880]
assert abs(seconds(cursor)-(3.5+60/140))<1e-9
assert notes[4][3]==95 and abs(seconds(notes[4][1])-(1.5+60/90))<1e-9
print(f'PASS: score has {len(notes)} notes, {len(tempos)} tempo changes, {seconds(cursor):.6f} s including rest')
project=root/'BrassSimulator.xcodeproj/project.pbxproj'
scheme=root/'BrassSimulator.xcodeproj/xcshareddata/xcschemes/BrassSimulator.xcscheme'
before=project.read_bytes(),scheme.read_bytes()
subprocess.run([sys.executable,str(root/'scripts/generate_xcode_project.py')],check=True)
assert before==(project.read_bytes(),scheme.read_bytes()), 'Checked-in project differs from generator'
pbx=project.read_text()
ids=set(re.findall(r'^\s*([A-F0-9]{24}) = \{',pbx,re.M))
refs=set(re.findall(r'"([A-F0-9]{24})"',pbx))
assert refs <= ids
xml=ElementTree.parse(scheme)
assert {x.attrib['BlueprintIdentifier'] for x in xml.iter('BuildableReference')} <= ids
ui_test_reference = xml.find('./TestAction/Testables/TestableReference/BuildableReference')
assert ui_test_reference is not None and ui_test_reference.get('BlueprintName') == 'BrassSimulatorUITests'
for directory in ['App', 'UITests']:
    for f in (root/directory).rglob('*.swift'):
        assert f'path = "{f.name}";' in pbx
assert 'relativePath = "Core";' in pbx and 'productName = "BrassCore";' in pbx
for name in ['Instruments','Scores','Localizable.xcstrings']:
    assert f'path = "{name}";' in pbx
catalog=json.loads((root/'App/Resources/Localizable.xcstrings').read_text())
assert len(catalog['strings'])>10
print(f'PASS: project references, scheme, resource entries, string catalog, {len(ids)} objects')
try:
    import jsonschema
except ImportError:
    print('SKIP: optional JSON Schema validator (pip install jsonschema)')
else:
    for name, pattern in [('score', 'App/Resources/Scores/*.json'), ('instrument', 'App/Resources/Instruments/*.json')]:
        schema=json.loads((root/'docs/schemas'/f'{name}.schema.json').read_text())
        jsonschema.Draft202012Validator.check_schema(schema)
        for path in root.glob(pattern):
            jsonschema.validate(json.loads(path.read_text()),schema)
    print('PASS: score and 16 instruments conform to JSON Schema Draft 2020-12')
print('NOT RUN: Swift compilation, XCTest, simulator and device audio/display synchronization')
