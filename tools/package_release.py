#!/usr/bin/env python3
"""Package the verified addon and reproducible test sources, excluding build caches."""
import pathlib,zipfile,hashlib,json
ROOT=pathlib.Path(__file__).resolve().parents[1]
OUT=ROOT/'dist';OUT.mkdir(exist_ok=True)
artifact=OUT/'Godot-IPA-Exporter-v0.3.1.zip'
paths=[]
for name in ['README.md','LICENSE','TEST_RESULTS.md','project.godot','.gitignore']:
 paths.append(ROOT/name)
for p in (ROOT/'addons/ipa_exporter').rglob('*'):
 if p.is_file() and 'Game.app' not in p.parts: paths.append(p)
for name in ['prepare_runtime.py','runtime_hooks.mm','create_fixtures.py','package_release.py']:
 paths.append(ROOT/'tools'/name)
for p in (ROOT/'tests').rglob('*'):
 if p.is_file() and not any(part in ['addons','.godot','.test','__pycache__','build','builds','native','platform'] for part in p.relative_to(ROOT/'tests').parts): paths.append(p)
for name in ['LICENSE.txt','COPYRIGHT.txt','Swift-LICENSE.txt','MoltenVK-LICENSE.txt']:
 paths.append(ROOT/'research'/name)
for name in ['test-summary.json','verification.json','verification-portable.json','ui-verification-v0.2.1.json','ui-core-integrity.json','mobile-ui-report.json','swipe-input-report.json','swipe-core-integrity.json','runtime-privacy-report.json']:
 report=ROOT/'build'/name
 if not report.exists(): report=ROOT/'reports/v0.3.1'/name
 paths.append(report)
with zipfile.ZipFile(artifact,'w',zipfile.ZIP_DEFLATED) as z:
 for p in sorted(set(paths)):
  z.write(p,p.relative_to(ROOT).as_posix())
with zipfile.ZipFile(artifact) as z:
 assert z.testzip() is None
 assert 'addons/ipa_exporter/runtime/godot-4.7.2-ios-arm64.runtime.zip' in z.namelist()
 assert not any('/.godot/' in n or '/Game.app/' in n for n in z.namelist())
checksum=hashlib.sha256(artifact.read_bytes()).hexdigest()
(OUT/'SHA256SUMS-v0.3.1-source').write_text(checksum+'  '+artifact.name+'\n')
print(artifact,artifact.stat().st_size,'bytes',checksum)
addon=OUT/'Godot-IPA-Exporter-v0.3.1-addon.zip'
with zipfile.ZipFile(addon,'w',zipfile.ZIP_DEFLATED) as z:
 for p in sorted(set(paths)):
  if p.is_relative_to(ROOT/'addons/ipa_exporter'):
   z.write(p,p.relative_to(ROOT).as_posix())
with zipfile.ZipFile(addon) as z: assert z.testzip() is None
(OUT/'SHA256SUMS-v0.3.1').write_text(checksum+'  '+artifact.name+'\n'+hashlib.sha256(addon.read_bytes()).hexdigest()+'  '+addon.name+'\n')
print(addon,addon.stat().st_size,'bytes')
