#!/usr/bin/env python3
"""Independent stdlib verification: no Apple tools used, no addon code imported."""
import hashlib, json, pathlib, plistlib, stat, struct, zipfile, sys, zlib
ROOT=pathlib.Path(__file__).resolve().parents[1]
def macho(data):
 magic,cpu,subtype,kind,ncmds,sizeofcmds,flags,reserved=struct.unpack_from('<8I',data)
 assert (magic,cpu,kind)==(0xfeedfacf,0x100000c,2)
 cursor=32; ios=False; entry=False; deps=[]
 for _ in range(ncmds):
  cmd,size=struct.unpack_from('<II',data,cursor)
  assert size>=8 and cursor+size<=32+sizeofcmds
  assert cmd!=0x1d, 'LC_CODE_SIGNATURE present'
  if cmd==0x32:
   platform,minimum,sdk=struct.unpack_from('<III',data,cursor+8)
   assert platform==2 and minimum==0x100000, (platform,minimum)
   ios=True
  if cmd==0x80000028: entry=True
  if cmd in [0xc,0x80000018,0x8000001f]:
   off=struct.unpack_from('<I',data,cursor+8)[0]
   dep=data[cursor+off:cursor+size].split(b'\0')[0].decode()
   assert dep.startswith(('/usr/lib/','/System/Library/')),dep
   deps.append(dep)
  cursor+=size
 assert ios and entry and cursor==32+sizeofcmds
 return dict(architecture='arm64',platform='iOS device',filetype='MH_EXECUTE',signed=False,minimum_os='16.0',system_dependencies=len(deps))
def pck_files(data):
 magic,version,major,minor,patch,flags=struct.unpack_from('<6I',data)
 assert magic==0x43504447 and (major,minor,patch)==(4,7,2)
 assert not flags & 1, 'Encrypted PCK not supported by this verifier'
 # Godot 4.7.2 uses PCK v4: directory offset after file_base, sparse path then reserved.
 if version==4:
  filebase,diroff=struct.unpack_from('<QQ',data,24)
  cursor=diroff
 else:
  raise AssertionError(('Unexpected PCK version',version))
 count=struct.unpack_from('<I',data,cursor)[0]; cursor+=4
 result={}
 for _ in range(count):
  length=struct.unpack_from('<I',data,cursor)[0];cursor+=4
  name=data[cursor:cursor+length].rstrip(b'\0').decode();cursor+=length
  offset,size=struct.unpack_from('<QQ',data,cursor);cursor+=16
  md5=data[cursor:cursor+16];cursor+=16
  flags=struct.unpack_from('<I',data,cursor)[0];cursor+=4
  payload=data[filebase+offset:filebase+offset+size]
  assert len(payload)==size,name
  assert hashlib.md5(payload).digest()==md5,name
  result['res://' + name.removeprefix('res://')]=payload
 return result

def main():
 output_name=sys.argv[1] if len(sys.argv)>1 else "test-output"
 report_name="verification-portable.json" if output_name=="portable-test-output" else "verification.json"
 reports=[]; hashes=[]; packs=[]
 assert not list((ROOT/'build'/output_name).glob('.ipa-export-*')), 'Temporary export files were not cleaned up'
 with zipfile.ZipFile(ROOT/'addons/ipa_exporter/runtime/godot-4.7.2-ios-arm64.runtime.zip') as runtime:
  original=runtime.read('Game.app/Game')
 files=sorted((ROOT/'build'/output_name).glob('*.ipa'))
 assert len(files)==2, files
 for path in files:
  with zipfile.ZipFile(path) as z:
   assert z.testzip() is None
   prefix='Payload/Game.app/'
   assert all(n.startswith(prefix) for n in z.namelist())
   assert not any('_CodeSignature' in n or n.endswith('.mobileprovision') for n in z.namelist())
   icon=z.read(prefix+'Icon60@3x.png')
   assert icon[:8]==b'\x89PNG\r\n\x1a\n' and struct.unpack_from('>II',icon,16)==(180,180)
   assert icon[25]==2, 'Icon must use opaque RGB'
   # Read the first pixel of the first row. Every PNG filter predicts zero
   # at that position, so this check is independent of PNG compression/filter.
   cursor=8;idat=[]
   while cursor<len(icon):
    size=struct.unpack_from('>I',icon,cursor)[0]
    if icon[cursor+4:cursor+8]==b'IDAT':idat.append(icon[cursor+8:cursor+8+size])
    cursor+=size+12
   first_pixel=zlib.decompress(b''.join(idat))[1:4]
   expected=bytes.fromhex('e17c24') if path.name.startswith('Hello') else bytes([40,140,210])
   assert first_pixel==expected, ('Project icon / explicit override mismatch',path.name,first_pixel)
   binary=z.read(prefix+'Game')
   assert binary==original
   assert stat.S_IMODE(z.getinfo(prefix+'Game').external_attr>>16)==0o755
   info=plistlib.loads(z.read(prefix+'Info.plist'))
   assert info['CFBundleExecutable']=='Game'
   assert info['CFBundleVersion']=='7' and info['CFBundleShortVersionString']=='1.2.3'
   assert info['CFBundleSupportedPlatforms']==['iPhoneOS'] and info['UIDeviceFamily']==[1,2]
   pack=z.read(prefix+'Game.pck'); entries=pck_files(pack)
   assert entries['res://assets/buildings/keep.txt']==b'REAL_GAME_RESOURCE_KEEP\n'
   assert not any(n.startswith(('res://build/','res://builds/')) or '/DerivedData/' in n or 'must_not_pack' in n or 'build_metadata' in n for n in entries), sorted(entries)
   assert 'res://project.binary' in entries
   assert any('main.tscn' in n for n in entries)
   assert any('.gdc' in n or n.endswith('main.gd') for n in entries)
   assert any('.ctex' in n for n in entries)
   assert any('.sample' in n for n in entries)
   assert not any('addons/ipa_exporter' in n or 'run_export' in n for n in entries)
   if info['CFBundleDisplayName'].startswith('Orbit'):
    assert any('triangle' in n and n.endswith('.scn') for n in entries)
    assert any('material.tres' in n for n in entries)
    # Animation contents are checked by Godot after decompressing the imported scene.
    assert info['UISupportedInterfaceOrientations']==['UIInterfaceOrientationLandscapeLeft','UIInterfaceOrientationLandscapeRight']
   else:
    assert info['CFBundleDisplayName']=='Hello & <2D>'
    assert info['UISupportedInterfaceOrientations']==['UIInterfaceOrientationPortrait']
   hashes.append(hashlib.sha256(binary).hexdigest());packs.append(hashlib.sha256(pack).hexdigest())
   reports.append(dict(ipa=path.name,bytes=path.stat().st_size,macho=macho(binary),plist=info,pck_files=sorted(entries),runtime_sha256=hashes[-1],pck_sha256=packs[-1],zip_crc='passed',unix_mode='0755',icon_source='project settings' if path.name.startswith('Hello') else 'exporter override',icon_rgb_hex=first_pixel.hex()))
 assert hashes[0]==hashes[1] and packs[0]!=packs[1]
 report=dict(verified=True,shared_runtime=True,different_game_resources=True,projects=reports)
 (ROOT/'build'/report_name).write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n')
 print(json.dumps(report,indent=2,ensure_ascii=False))
if __name__=='__main__':main()
