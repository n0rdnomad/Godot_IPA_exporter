#!/usr/bin/env python3
"""Regression fixture: old Apple build artifacts must never be treated as game assets."""
from pathlib import Path
import sys
project=Path(sys.argv[1]).resolve()
relative_directories=[
 'builds/ios/DerivedData/Build/Intermediates.noindex/AFTERLIGHT.build/Debug-iphoneos/AFTERLIGHT.build/assetcatalog_output/thinned',
 'build/old-ios',
 'platform/ios/DerivedData/Build/Products',
 'native/OldGame.app',
 'native/Engine.xcframework/ios-arm64',
 'native/OldGame.xcodeproj',
 'native/OldGame.xcworkspace',
 'native/OldGame.xcarchive',
 'native/Images.xcassets/AppIcon.appiconset',
]
for relative in relative_directories:
 directory=project/relative;directory.mkdir(parents=True,exist_ok=True)
 image=directory/'AppIcon60x60@2x.png'
 image.write_bytes((project/'texture.png').read_bytes())
 # This is deliberately invalid for iOS, reproducing the screenshot's failure.
 Path(str(image)+'.import').write_text('[remap]\nimporter="texture"\ntype="CompressedTexture2D"\npath.s3tc="res://.godot/imported/old-build-only.s3tc.ctex"\n')
 (directory/'must_not_pack.gd').write_text('extends Node\n')
 (directory/'build_metadata.json').write_text('{"old_build_fixture": true}\n')
 (directory/'old_native_sources.cs').write_text('// Old build artifact, never a game script.\n')
keep=project/'assets/buildings/keep.txt';keep.parent.mkdir(parents=True,exist_ok=True)
keep.write_text('REAL_GAME_RESOURCE_KEEP\n')
print('OLD_BUILD_FIXTURE_READY:',project)
