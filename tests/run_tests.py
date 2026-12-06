#!/usr/bin/env python3
"""Developer test runner; never included in the addon and never invoked by export."""
import argparse, hashlib, json, pathlib, shutil, subprocess, sys, zipfile
ROOT=pathlib.Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('--godot',default='/Applications/Godot.app/Contents/MacOS/Godot')
args=parser.parse_args()
GODOT=str(pathlib.Path(args.godot).resolve())
LOGS=ROOT/'build/test-logs';LOGS.mkdir(parents=True,exist_ok=True)
PORTABLE=ROOT/'build/portable-test-output';PORTABLE.mkdir(parents=True,exist_ok=True)
OUT=ROOT/'build/test-output';OUT.mkdir(parents=True,exist_ok=True)
# Do not delete outputs from a previous test run. Move them into a separate directory.
if list(OUT.glob('*.ipa')) or list(PORTABLE.glob('*.ipa')):
 import time
 previous=ROOT/'build'/('previous-test-output-'+str(time.time_ns()))
 previous.mkdir()
 for directory in [OUT,PORTABLE]:
  for path in directory.glob('*.ipa'):
   destination=previous/directory.name;destination.mkdir(exist_ok=True)
   shutil.move(str(path),destination/path.name)
def run(command,log,expected=None):
 result=subprocess.run(command,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=180)
 output=result.stdout.decode(errors='replace')
 (LOGS/log).write_text(output)
 if result.returncode or 'SCRIPT ERROR:' in output or (expected and expected not in output):
  raise RuntimeError(f'{log} failed ({result.returncode}):\n{output}')
 print(log, 'PASS',flush=True)
 return output
run([GODOT,'--headless','--editor','--path',str(ROOT),'--script','tests/check_panel_layout.gd'],'panel-layout.log','PANEL_LAYOUT_CHECKS_OK')
run([GODOT,'--headless','--editor','--path',str(ROOT),'--script','tests/check_project_filters.gd'],'project-filters.log','PROJECT_FILTER_CHECKS_OK')
run([GODOT,'--headless','--editor','--path',str(ROOT),'--script','tests/check_project_icon.gd'],'project-icon.log','PROJECT_ICON_CHECKS_OK')
run([GODOT,'--headless','--editor','--path',str(ROOT),'--script','tests/check_mobile_ui.gd'],'mobile-ui.log','MOBILE_UI_CHECKS_OK')
run([GODOT,'--headless','--editor','--path',str(ROOT),'--script','tests/check_swipe_scroll.gd'],'swipe-input.log','SWIPE_INPUT_CHECKS_OK')
run([sys.executable,'tools/create_fixtures.py'],'fixtures.log')
for name in ['hello_2d','orbit_3d']:
 project=ROOT/'tests'/name
 (project/'.test').mkdir(exist_ok=True)
 for script in ['run_export.gd','portable_service.gd','check_portable_errors.gd']:
  shutil.copy2(ROOT/'tests'/script,project/'.test'/script)
 # Exercise real platform-compressed textures in the 3D fixture.
 if name=='orbit_3d':
  importer=project/'texture.png.import'
  if importer.exists(): importer.write_text(importer.read_text().replace('compress/mode=0','compress/mode=2'))
 run([GODOT,'--headless','--editor','--path',str(project),'--import','--quit'],name+'-import.log')
 run([sys.executable,'tests/create_old_builds.py',str(project)],name+'-old-build-fixture.log','OLD_BUILD_FIXTURE_READY')
 # Native sandbox blocks process creation/exec, networking, Apple developer directories.
 profile=(ROOT/'tests/no_processes.sb').read_text().replace('/Applications/Godot.app/Contents/MacOS/Godot',GODOT)
 active=LOGS/'no_processes.sb';active.write_text(profile)
 run(['/usr/bin/sandbox-exec','-f',str(active),GODOT,'--headless','--editor','--path',str(project),'--script','.test/run_export.gd','--',str(OUT)],name+'-export.log','IPA_RESULT=')
 # Exercise the real mobile PCK implementation via a host-profile test harness.
 # This intentionally does not claim that macOS is an iOS device.
 for old in (project/'build').glob('*.ipa'):
  archived=ROOT/'build/previous-portable-fixture-output'/name;archived.mkdir(parents=True,exist_ok=True)
  import time
  shutil.move(str(old),archived/(str(time.time_ns())+'-'+old.name))
 run(['/usr/bin/sandbox-exec','-f',str(active),GODOT,'--headless','--editor','--path',str(project),'--script','.test/run_export.gd','--','res://build','portable'],name+'-portable-export.log','IPA_RESULT=')
 for artifact in (project/'build').glob('*.ipa'): shutil.copy2(artifact,PORTABLE/artifact.name)
 if name=='hello_2d':
  run([GODOT,'--headless','--editor','--path',str(project),'--script','.test/check_portable_errors.gd'],name+'-portable-errors.log','PORTABLE_ERROR_CHECKS_OK')
run([GODOT,'--headless','--editor','--path',str(ROOT),'--script','tests/check_core.gd'],'core.log','CORE_CHECKS_OK')
run([sys.executable,'tests/verify_ipa.py'],'verification.log','"verified": true')
run([sys.executable,'tests/verify_ipa.py','portable-test-output'],'verification-portable.log','"verified": true')
run([GODOT,'--headless','--editor','--path',str(ROOT),'--script','tests/check_host.gd'],'host.log','HOST_CHECKS_OK')
PACKS=ROOT/'build/extracted-packs';PACKS.mkdir(exist_ok=True)
for ipa in list(OUT.glob('*.ipa'))+list(PORTABLE.glob('*.ipa')):
 name='orbit_3d' if ipa.name.startswith('Orbit') else 'hello_2d'
 suffix='-portable' if ipa.parent==PORTABLE else ''
 pack=PACKS/(name+suffix+'.pck')
 with zipfile.ZipFile(ipa) as z: pack.write_bytes(z.read('Payload/Game.app/Game.pck'))
 run([GODOT,'--headless','--main-pack',str(pack),'--script',str(ROOT/'tests/check_pck.gd')],name+suffix+'-pck.log','PCK_LOAD_OK: '+name)
# Demonstrate that the sandbox rejects a separate executable.
negative=subprocess.run(['/usr/bin/sandbox-exec','-f',str(active),'/usr/bin/true'],capture_output=True)
assert negative.returncode != 0
(LOGS/'sandbox-negative.log').write_bytes(negative.stdout+negative.stderr)
# Audit every executable addon script; preparation/test tools are outside the addon.
for script in (ROOT/'addons/ipa_exporter').rglob('*.gd'):
 code='\n'.join(line.split('#',1)[0] for line in script.read_text().splitlines())
 for forbidden in ['OS.execute','OS.create_process','OS.create_instance','OS.shell_open',
                   'execute_with_pipe','export_project(', 'ssh_run', 'ssh_push','HTTPRequest','JavaScriptBridge']:
  assert forbidden not in code,(script,forbidden)
summary={'passed':True,'godot':GODOT,'sandbox':{'process_fork':'denied','other_executables':'denied','network':'denied','xcode_reads':'denied','negative_control':'passed'},
         'core_checks':'passed','ipa_verification':'passed','pck_resource_loads':['hello_2d','orbit_3d'],'addon_process_api_audit':'passed','portable_backend_exports':['hello_2d','orbit_3d'],'portable_backend_host':'macOS with explicit iOS capability test harness','actual_xogot_device_test':'not performed','panel_container_layout':'passed','old_apple_build_exclusions':'passed','real_game_asset_retention':'passed','mobile_ui_layout_and_controls':'passed'}
(ROOT/'build/test-summary.json').write_text(json.dumps(summary,indent=2)+'\n')
print('ALL_CHECKS_PASSED')
