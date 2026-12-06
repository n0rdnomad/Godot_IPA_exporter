#!/usr/bin/env python3
"""MAINTAINER ONLY: link official iOS static engine once, with Apple tools.
The distributed addon never imports or runs this script.
"""
import pathlib, subprocess, zipfile, hashlib, json, shutil, sys
ROOT = pathlib.Path(__file__).resolve().parents[1]
SOURCE = pathlib.Path.home() / 'Library/Application Support/Godot/export_templates/4.7.2.stable/ios.zip'
WORK = ROOT / 'research/ios_template'
OUT = ROOT / 'addons/ipa_exporter/runtime'
XCODE = pathlib.Path('/Applications/Xcode.app/Contents/Developer')
SDK = XCODE / 'Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk'
CLANG = XCODE / 'Toolchains/XcodeDefault.xctoolchain/usr/bin/clang++'

def public_command(command):
    """Keep preparation reproducible without publishing the maintainer's home path."""
    return [argument.replace(str(ROOT), '${PROJECT_DIR}').replace(str(pathlib.Path.home()), '${HOME_DIR}')
            for argument in command]

def main():
    WORK.mkdir(parents=True, exist_ok=True)
    if not (WORK / 'libgodot.ios.release.xcframework').exists():
        with zipfile.ZipFile(SOURCE) as z: z.extractall(WORK)
    app = OUT / 'Game.app'
    app.mkdir(parents=True, exist_ok=True)
    command = [str(CLANG), '-target', 'arm64-apple-ios16.0', '-isysroot', str(SDK),
               '-std=c++17', '-O2', '-Wl,-ObjC', '-Wl,-no_adhoc_codesign', '-Wl,-dead_strip',
               str(ROOT / 'tools/runtime_hooks.mm'),
               str(WORK / 'libgodot.ios.release.xcframework/ios-arm64/libgodot.a'),
               str(WORK / 'MoltenVK.xcframework/ios-arm64/libMoltenVK.a'),
               '-lc++', '-lz', '-liconv', '-lbz2', '-lresolv', '-L' + str(XCODE / 'Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/iphoneos'), '-L/usr/lib/swift', '-Wl,-rpath,/usr/lib/swift']
    for framework in ['UIKit', 'Foundation', 'CoreFoundation', 'CoreGraphics', 'QuartzCore',
                      'Metal', 'MetalKit', 'MetalFX', 'OpenGLES', 'AVFoundation', 'AudioToolbox',
                      'CoreAudio', 'CoreMotion', 'GameController', 'GameKit', 'CoreHaptics',
                      'Security', 'SystemConfiguration', 'CoreMedia', 'CoreVideo', 'MediaPlayer',
                      'UniformTypeIdentifiers', 'CoreText']:
        command += ['-framework', framework]
    command += ['-o', str(app / 'Game')]
    print('Preparing runtime (one time):', flush=True)
    if '--repack' not in sys.argv:
        subprocess.run(command, check=True)
    shutil.copy2(WORK / 'PrivacyInfo.xcprivacy', app)
    shutil.copy2(ROOT / 'research/LICENSE.txt', app / 'Godot-LICENSE.txt')
    shutil.copy2(ROOT / 'research/COPYRIGHT.txt', app / 'Godot-COPYRIGHT.txt')
    for notice in ['Swift-LICENSE.txt', 'MoltenVK-LICENSE.txt']:
        shutil.copy2(ROOT / 'research' / notice, app / notice)
    manifest = dict(format=1, godot_version='4.7.2', platform='iOS', architecture='arm64',
                    minimum_os='16.0', executable='Game', pck='Game.pck',
                    app_directory='Game.app', native_extensions=False, sha256={})
    for p in sorted(app.rglob('*')):
        if p.is_file(): manifest['sha256'][p.relative_to(app).as_posix()] = hashlib.sha256(p.read_bytes()).hexdigest()
    (OUT / 'runtime.json').write_text(json.dumps(manifest, indent=2) + '\n')
    with zipfile.ZipFile(OUT / 'godot-4.7.2-ios-arm64.runtime.zip', 'w', zipfile.ZIP_DEFLATED) as z:
        z.write(OUT / 'runtime.json', 'runtime.json')
        for p in sorted(app.rglob('*')):
            if p.is_file(): z.write(p, 'Game.app/' + p.relative_to(app).as_posix())
    (OUT / 'provenance.json').write_text(json.dumps(dict(
        source=str(SOURCE.name), source_sha256=hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
        command=public_command(command), note='One-time preparation, no signing, camera module disabled.'), indent=2) + '\n')
    print(OUT / 'godot-4.7.2-ios-arm64.runtime.zip')
if __name__ == '__main__': main()
