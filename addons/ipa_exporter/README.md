# Godot IPA Exporter v0.3.2 - macOS and Xogot

[Download the ready-to-use v0.3.2 plugin](https://github.com/n0rdnomad/Godot_IPA_exporter/releases/download/v0.3.2/Godot-IPA-Exporter-v0.3.2-addon.zip) from [GitHub Releases](https://github.com/n0rdnomad/Godot_IPA_exporter/releases/tag/v0.3.2). Extract the archive into your project so that it contains `addons/ipa_exporter/`, then enable the plugin in Godot/Xogot settings. The prelinked runtime is included; Xcode is not required for export.

Published, anonymized test reports are available in [reports/v0.3.2](https://github.com/n0rdnomad/Godot_IPA_exporter/tree/main/reports/v0.3.2/), including the [runtime personal-data audit](https://github.com/n0rdnomad/Godot_IPA_exporter/blob/main/reports/v0.3.2/runtime-privacy-report.json). Running the tests again writes local results to `build/`.

Version **0.3.2** uses **Project Settings > Application > Config > Icon** automatically when the exporter's App Icon field is empty. A file selected explicitly in IPA Exporter takes priority. Tap **Use Project Icon** in Xogot, or clear the App Icon field on macOS, to return to automatic mode. The project setting is read on every export, so later icon changes are picked up without restarting. SVG and PNG icons are converted to the required opaque iOS PNG sizes. If neither setting specifies an icon, the built-in default is used; an invalid configured icon produces an error instead of silently replacing it.

Version **0.3.1** added swipe scrolling to the Xogot mobile interface. Swipe up or down anywhere on the form, including over buttons and input fields; you do not need to grab the scrollbar. Short taps still activate buttons. Version 0.3.2 changes icon selection and logging; resource packing, plist generation, IPA archive handling, and the prelinked runtime remain unchanged. macOS retains its existing form, orientation dropdown, and standard file dialog.

Fix **0.2.2**: the mobile packager no longer scans old Xcode build output. Root-level `build/` and `builds/`, all `DerivedData` directories, Apple app/framework/archive/project/workspace/asset-catalog bundles, and intermediate `.build` directories are excluded before resource validation. This fixes `No iOS-compatible import` errors for files such as `AppIcon60x60@2x.png` under `builds/ios/DerivedData/...`. Such an error does not require changing your game textures' compression settings. These directories remain untouched on disk; the log explains why they were skipped.

Fix **0.2.1**: the blank tab on macOS and in mobile layouts was fixed. The panel and ScrollContainer now receive the editor container's available height. Desktop and narrow layouts were checked, along with a real IPA export through the macOS interface. Fully reload the project after updating.

This GDScript plugin creates a real **unsigned IPA** from a prelinked iOS ARM64 runtime and your project's resources. A separate mobile backend supports **Xogot on iPhone/iPad with Godot 4.7.2**. Standard Godot on macOS retains native PCK export.

Workflow: **Xogot -> `<project>/build/*.ipa` -> sign separately with SideStore -> test manually on your device**. The plugin does not sign or install the app. Export uses no Xcode, xcodebuild, codesign, compilers, shell commands, external executables, network, or cloud services.

The user has confirmed that the previous version successfully creates IPAs directly in Xogot on an iPhone. Version 0.3.1 changes only mobile input handling and the interface version label. The new interface was tested in Godot on macOS at mobile sizes, with rotation and 2x scaling; this interface revision was not tested here on a physical iPhone/iPad. The full export test suite also passed.

## Installation and updates

1. Disable the old IPA Exporter in Plugins settings.
2. Replace the **entire** `addons/ipa_exporter/` directory, including the `core/` files and prebuilt `runtime/`. Replacing only `export_service.gd` is not sufficient.
3. Reload the project and enable the plugin. On macOS, the tab shows **Godot IPA Exporter 0.3.2**. In Xogot, the **IPA Exporter** form opens with three inline orientation buttons.
4. In Xogot, wait for resource imports to finish. Set your project's main scene.
5. Fill in App Name, Bundle Identifier, Version, and Build Number. Leave App Icon empty to use the project icon, or choose a file to override it. Choose the orientation in the panel.
6. Keep Output Directory set to **`res://build`**, or tap **Use Project build Folder**.
7. Tap **Export Unsigned IPA**.

Output:

```text
<project>/
  build/
    MyGame-1.0.0-1-unsigned.ipa
    ipa-export-<number>.log
```

On iOS, the plugin automatically selects `portable_pck`; standard Godot on macOS uses `native_ios`. Both backends use the same ARM64 executable. Existing IPAs are not overwritten: increase Build Number to export again. Temporary PCK and `.part` files are removed after completion or failure. The final filename appears only after successful packaging and archive validation.

If you still see `v0.1 supports the standard macOS Godot editor`, an old copy of the scripts is loaded. Check the addon path, replace the entire directory, and close and reopen the project in Xogot.

## Xogot mobile interface

On iPhone/iPad, the mobile form uses built-in Godot Control components without separate PopupMenu, OptionButton, or EditorFileDialog windows. Rounded groups, a blue accent, and light/dark colors follow the host theme. At base scale, input fields are 48 units high, selection buttons are at least 44 units high, and the primary button is 54 units high; theme scaling is applied separately.

Choose the orientation directly in the **Screen Orientation** group:

- **Portrait**: saved index `0`.
- **Landscape**: index `1`.
- **Device Orientation**: index `2`, equivalent to the previous `Sensor (all orientations)` setting. Export behavior is unchanged.

Buttons stack vertically on narrow screens and share a row when enough width is available. App fields switch between one and two columns based on available width, rather than the device model. Rotation does not recreate or reset the fields or selected orientation. The form width is limited on larger iPads; input fields and long paths do not force horizontal overflow.

Swipe scrolling uses a local handler for raw touch events and mouse events forwarded by Xogot. It does not depend on the project's global input-emulation settings. A vertical swipe beyond a 10-unit scaled threshold cancels the button press under the finger; short taps and horizontal text editing remain available. Scrolling decelerates smoothly after release. The inline file list and export log scroll independently; at their boundaries, remaining movement passes to the main form. The native scrollbar remains available. This handler is not created on macOS.

The **Export Unsigned IPA** button, progress bar, and status are fixed below the scrolling form. The footer becomes more compact in short landscape viewports. The log stays inside the scrolling form and wraps long lines. File selection and settings are disabled during export.

**Choose** buttons open an inline browser directly below the field, without a separate window:

- **Project** opens `res://`; **App Storage** opens `user://`.
- Tap a folder to enter it; **Parent Folder** moves up one level.
- Icon selection shows PNG/JPEG/WebP/SVG files; runtime selection shows ZIP files.
- For the output directory, tap **Use This Folder**.
- **Cancel** closes the browser and preserves the field's previous value.
- Large lists load in batches through **Show More**.

You can also type paths manually. **Use Included Runtime**, **Use Project Icon**, and **Use Project build Folder** restore their respective defaults. The browser does not gain permission to access additional iOS containers: the existing `res://`/`user://` boundary still applies.

All existing `.godot/ipa_exporter.cfg` keys are preserved, including the three orientation indices, App Name, Bundle Identifier, Version, Build Number, App Icon, Runtime Template, and Output Directory. The desktop interface and saved macOS settings are preserved.

Components: `ui/mobile_view.gd`, `ui/orientation_selector.gd`, `ui/inline_path_picker.gd`, and `ui/swipe_scroll.gd`. Shared option collection remains in `ui/export_panel.gd`. Mutually exclusive selection uses Godot's standard [ButtonGroup](https://docs.godotengine.org/en/stable/classes/class_buttongroup.html); scrolling and focus use [ScrollContainer](https://docs.godotengine.org/en/stable/classes/class_scrollcontainer.html).

## Why the earlier version failed in Xogot

`core/export_service.gd` previously rejected any host where `OS.get_name() != "macOS"`. In addition, `ios_resources.gd` directly instantiated `EditorExportPlatformIOS`, and resource filtering depended on `EditorExportPlugin`. Removing the first condition alone did not remove the other dependencies.

In the inspected public Xogot branch, `EditorExportPlatformIOS` is registered through `GDREGISTER_VIRTUAL_CLASS`: the class name being present does not mean GDScript can instantiate it. The plugin now checks the editor's actual capabilities through `ClassDB.class_exists()` and `ClassDB.can_instantiate()`. The desktop adapter also accesses the class dynamically. [Xogot fork source](https://github.com/xibbon/godot/blob/d68d1cc4a12ca355602f6a7a5f9b751c0b7e775a/platform/ios/export/export.cpp).

Platform detection lives in `host_environment.gd`:

| Environment | Backend |
|---|---|
| Standard Godot/macOS with an instantiable iOS exporter | `native_ios`: native `export_pack()` |
| Xogot/iOS or iPadOS | `portable_pck`: built-in `PCKPacker` |
| macOS build without an instantiable iOS exporter | `portable_pck` |
| Required built-in PCK/ZIP API unavailable | Clear error naming the missing API |

Xogot 1.7.17 and engine version 4.7.2 were reported by the user. The inspected public branch is not assumed to be the exact source tree of that installed binary release, so the plugin checks API availability at runtime.

## Mobile PCK export

`core/portable_resources.gd` uses only core Godot APIs: `DirAccess`, `FileAccess`, `ConfigFile`, `ResourceLoader`, `ResourceUID`, `ProjectSettings`, and `PCKPacker`. It does not call `EditorExportPlatformIOS`, register export callbacks, or launch other programs. [PCKPacker API](https://docs.godotengine.org/en/stable/classes/class_pckpacker.html).

The backend prepares game data as follows:

- Saves GDScript as `.gd`; the prebuilt Godot runtime parses it into VM bytecode at startup. No platform-specific or private Xogot compiler is used.
- Includes text scenes and resources, plus already imported models, animations, textures, audio, and fonts.
- Reads `.import` files and selects an iOS-compatible result, preferring ASTC/ETC2. References to desktop S3TC/BPTC variants are removed. The selected path is written as a single `remap/path`.
- Traverses dependencies, including UID references and references inside imported binary resources. A missing dependency causes an error.
- Rebuilds the UID cache and global GDScript class list for the included game resources.
- Serializes current settings to `project.binary`, including existing `.ios`/`.mobile` overrides. The selected orientation is applied to settings and the plist. Editor plugins are disabled only in the saved copy; editor settings are restored immediately after serialization.
- Also includes data files with these extensions: `.json`, `.csv`, `.txt`, `.cfg`, `.ini`, `.bin`, `.dat`, and `.xml`.

Resources are processed before being packed. If a required iOS import is unavailable, export stops and identifies the source file and reason. Enable ETC2/ASTC in import settings and reimport textures in Xogot. Import handling does not launch Blender or other tools.

Common exclusions include `addons/ipa_exporter` itself; root-level `tests`, `tools`, `research`, `dist`, `build`, and `builds`; old Apple builds and the output directory; old IPA/PCK files; logs; hidden directories; and `.gdignore` directories. Do not store game resources in these reserved locations. Names are compared as complete path components: `assets/buildings` and `building_icons` remain valid game resources. The filter applies to project preflight checks and both packaging backends. Settings from other export presets are neither applied nor modified.

## iOS sandbox and Files

By default, the IPA and log are created **in the current project's `build` directory**. Xogot must have write access to the project. Before export, the plugin actually tests creating, writing, renaming, and deleting a temporary file. It does not silently redirect output to another directory.

On iOS, paths must be inside the current project's `res://` or the app's `user://`. Mac paths such as `/Users/...` are automatically replaced with `res://build` in mobile panel settings. If a project from an external file provider is read-only or has lost access, copy the whole project into Xogot's local storage and export there.

Copy icons and additional runtime templates into the project through Files before selecting them. The mobile Choose button opens the inline project/app-storage browser. Typing an absolute iCloud Drive path or another app's container path does not grant read permission.

Accessing arbitrary external documents requires the host app to provide `UIDocumentPicker`, security-scoped URLs, and file coordination. A pure GDScript plugin cannot grant itself these permissions. An automatic system Share/Save picker would require a documented Xogot-to-UIKit bridge; the current exporter saves directly into the project. [Apple document-access documentation](https://developer.apple.com/library/archive/documentation/FileManagement/Conceptual/DocumentPickerProgrammingGuide/AccessingDocuments/AccessingDocuments.html).

## Runtime and IPA

The plugin includes the same prebuilt runtime used by the working macOS version:

- Godot **4.7.2**, standard release, single precision.
- A real ARM64 Mach-O `MH_EXECUTE` for an **iOS device**, not the simulator.
- Minimum iOS version: **16.0**, with iPhone and iPad support.
- Executable SHA-256: `172a615c845fbac4a9be6f6f940a0451c4819d8a37ab78d044c608856658bbec`.

The runtime is checked for engine version, file hashes, Mach-O load commands, device platform, and dependencies. The engine version must match: this runtime does not provide private Xogot classes or additional native modules.

```text
Payload/Game.app/
  Game                     # prelinked runtime, mode 0755 inside the ZIP
  Game.pck                 # current project's game data
  Info.plist
  PrivacyInfo.xcprivacy
  Icon*.png
  *LICENSE.txt
  Godot-COPYRIGHT.txt
```

The names `Game`, `Game.pck`, and `Game.app` are fixed; the user-facing app name is set in the plist. Godot searches for the PCK next to the executable and in the app bundle's resources. [PCK lookup implementation](https://github.com/godotengine/godot/blob/4.7.2-stable/core/config/project_settings.cpp).

`ZIPPacker` creates the archive. GDScript code sets UNIX permissions in the central directory without chmod/zip/unzip. The IPA contains no `_CodeSignature`, `embedded.mobileprovision`, or `LC_CODE_SIGNATURE`. Creating it requires no certificates. Installation and execution on standard iOS require separate signing, which you perform through SideStore. The plugin does not bypass Apple's signing requirements. [Apple code-signing requirements](https://support.apple.com/guide/security/app-code-signing-process-sec7c917bf14/web).

## Logs and errors

`build/ipa-export-*.log` records timestamps, stages, OS, engine version, selected backend, API availability, absolute project/runtime/output paths, executable SHA-256, `.import` mappings, included files, and PCK size/version. The log is appended throughout export, not only after success. Messages appear in the panel before a writable output directory is opened.

Clear errors cover inaccessible output directories, runtime version mismatches, unfinished imports, missing iOS textures or dependencies, invalid options, and existing IPAs. ZIP write failures and failure to finalize the output are reported as errors. If export fails on a device, save the log from the `build` directory.

Disable other editor plugins before exporting. Standard GDScript projects using built-in Godot features are supported. C#/.NET, GDExtension, additional native iOS plugins, and `.blend` files are unsupported; convert `.blend` files to glTF beforehand. The camera module is not included in the prebuilt runtime. ZIP64 is unsupported: the PCK and archive must each be smaller than 4 GiB.

## Tests and source

Run the reproducible test suite:

```sh
# Developer checks on macOS; these commands are not run by the plugin:
python3 tests/run_tests.py
```

The suite creates real IPAs through both backends for independent 2D and 3D projects. It checks Mach-O, signature absence, ZIP CRC, plist, mode 0755, hashes, PCK/MD5, and loading of packaged scenes, GDScript, a global class, material, model, animation, audio, and an ETC2 texture. It also checks missing/incompatible imports and sandbox path boundaries. Exports run with process creation, network access, and Xcode reads blocked. The mobile host profile is explicitly supplied by the test harness; it does not emulate a physical device or constitute an on-device Xogot test.

See `TEST_RESULTS.md` for the test report. Published snapshots are in [reports/v0.3.2](https://github.com/n0rdnomad/Godot_IPA_exporter/tree/main/reports/v0.3.2/). New machine-readable results are written to `build/test-summary.json`, `build/verification.json`, and `build/verification-portable.json`. Generated IPAs are in `build/test-output/` and `build/portable-test-output/`. During mobile-backend tests, the originals are created directly in `tests/<project>/build/`.

The addon contains only GDScript and data. `tools/prepare_runtime.py` and `tools/runtime_hooks.mm` live outside the addon and are used only for one-time runtime preparation by a maintainer with the Apple toolchain. Export never invokes them. The runtime is already prepared and does not need to be rebuilt for Xogot. The source `ios.zip`, hashes, and link command are documented in `addons/ipa_exporter/runtime/provenance.json`. Project source is MIT-licensed; component notices are included in the runtime and every exported app.
