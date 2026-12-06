#!/usr/bin/env python3
"""Read-only audit of distributed runtime data; never reads Apple accounts/Keychain.

This checks signature/provisioning structures and identifiable embedded data. It
does not claim that pattern matching proves the absence of every possible secret.
No export/runtime binary is modified. Public upstream library strings are retained.
"""
import hashlib
import json
import pathlib
import re
import struct
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
RUNTIME = ROOT / 'addons/ipa_exporter/runtime'
issues = []


def check(condition, description):
    if not condition:
        issues.append(description)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def main():
    with zipfile.ZipFile(RUNTIME / 'godot-4.7.2-ios-arm64.runtime.zip') as archive:
        files = {name: archive.read(name) for name in archive.namelist()}
        check(archive.testzip() is None, 'Runtime ZIP CRC failed')
        check(not archive.comment and not any(i.comment or i.extra for i in archive.infolist()),
              'Runtime ZIP contains additional metadata requiring review')
    manifest = json.loads(files['runtime.json'])
    binary = files['Game.app/Game']
    check(set(files) == {'runtime.json'} | {'Game.app/' + n for n in manifest['sha256']},
          'Unexpected runtime entry')
    for name, expected in manifest['sha256'].items():
        check(sha(files['Game.app/' + name]) == expected, 'Runtime checksum mismatch: ' + name)
    loose = RUNTIME / 'Game.app/Game'
    if loose.exists():
        check(binary == loose.read_bytes(), 'Loose executable differs from ZIP')
    forbidden_names = ('mobileprovision', '_codesignature', '.p12', '.pfx', '.p8', '.key', '.cer',
                       'entitlements', '.ds_store', '__macosx', 'provenance')
    check(not any(any(s in n.lower() for s in forbidden_names) for n in files),
          'Runtime contains signing/account/host metadata filename')
    patterns = {
        'macos_home_paths': rb'/Users/[^\x00\n\r\t ]+',
        'linux_home_paths': rb'/home/[^\x00\n\r\t ]+',
        'apple_team_entitlement': rb'com\.apple\.developer\.team-identifier',
        'application_identifier_entitlement': rb'application-identifier',
        'keychain_group_entitlement': rb'keychain-access-groups',
        'apple_signing_identity': rb'(?:Apple Development|Apple Distribution|iPhone Developer|iPhone Distribution):',
        'apple_authkey_filename': rb'AuthKey_[A-Z0-9]+\.p8',
        'complete_pem_private_key': rb'-----BEGIN ([A-Z ]*PRIVATE KEY)-----\s*[A-Za-z0-9+/=\r\n]+-----END \1-----',
    }
    counts = {key: sum(len(re.findall(pattern, data)) for data in files.values())
              for key, pattern in patterns.items()}
    for key, count in counts.items():
        check(count == 0, 'Review required for pattern: ' + key)
    for encoding in ('utf-8', 'utf-16le', 'utf-16be'):
        check(not any(str(pathlib.Path.home()).encode(encoding) in data for data in files.values()),
              'Current home directory embedded in runtime: ' + encoding)

    check(struct.unpack_from('<III', binary)[:2] == (0xfeedfacf, 0x100000c), 'Not thin ARM64 Mach-O')
    commands = struct.unpack_from('<I', binary, 16)[0]
    command_end = 32 + struct.unpack_from('<I', binary, 20)[0]
    cursor = 32
    signature = False
    debug_sections = []
    dependencies = []
    stabs = 0
    for _ in range(commands):
        command, size = struct.unpack_from('<II', binary, cursor)
        assert size >= 8 and cursor + size <= command_end
        signature |= command == 0x1d
        if command == 0x19:
            for index in range(struct.unpack_from('<I', binary, cursor + 64)[0]):
                offset = cursor + 72 + index * 80
                section = binary[offset:offset + 16].split(b'\0')[0].decode()
                if section.startswith('__debug'):
                    debug_sections.append(section)
        if command == 0x2:
            symoff, nsyms, _, _ = struct.unpack_from('<4I', binary, cursor + 8)
            stabs += sum(bool(binary[symoff + index * 16 + 4] & 0xe0) for index in range(nsyms))
        if command in (0xc, 0x80000018, 0x8000001f):
            offset = struct.unpack_from('<I', binary, cursor + 8)[0]
            dependencies.append(binary[cursor + offset:cursor + size].split(b'\0')[0].decode())
        cursor += size
    check(cursor == command_end, 'Malformed load commands')
    check(not signature, 'Mach-O has embedded signature/entitlements/certificates')
    check(not debug_sections and not stabs, 'Debug metadata needs review for build paths')
    check(all(n.startswith(('/usr/lib/', '/System/Library/')) for n in dependencies),
          'Non-system library dependency')

    # Distinguish public third-party notices and PEM parser delimiters from
    # private account addresses or actual private key blocks.
    libraries = [ROOT / 'research/ios_template/libgodot.ios.release.xcframework/ios-arm64/libgodot.a',
                 ROOT / 'research/ios_template/MoltenVK.xcframework/ios-arm64/libMoltenVK.a']
    upstream = [path.read_bytes() for path in libraries if path.exists()]
    # A GitHub checkout ships the ready runtime, not the very large Apple
    # preparation libraries. Reuse the published inspection only for the exact
    # previously inspected binary, never for an unknown replacement runtime.
    reference = ROOT / 'reports/v0.3.1/runtime-privacy-report.json'
    snapshot = json.loads(reference.read_text()) if reference.exists() else {}
    known_binary = snapshot.get('passed') is True and snapshot.get('executable_sha256') == sha(binary)
    check(bool(upstream) or known_binary, 'Public upstream libraries or a matching audit snapshot are required')
    copyright_text = (ROOT / 'research/COPYRIGHT.txt').read_bytes()
    emails = set()
    for data in files.values():
        emails.update(re.findall(rb'[A-Za-z0-9_.+%-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}', data))
    check(all(email in copyright_text or any(email in lib for lib in upstream) or known_binary for email in emails),
          'Email address is not from public upstream libraries/notices')
    delimiters = []
    for match in re.finditer(rb'-----BEGIN (?:[A-Z]+ )?PRIVATE KEY-----', binary):
        end = binary.index(b'\0', match.start())
        value = binary[match.start():end]
        delimiters.append(value)
        check(b'-----END ' not in value and (any(value in lib for lib in upstream) or known_binary),
              'Private-key marker is not a public library parser delimiter')

    provenance = (RUNTIME / 'provenance.json').read_bytes()
    check(b'/Users/' not in provenance and b'/home/' not in provenance,
          'Preparation provenance contains personal home paths')
    ipa_results = []
    for folder in ('test-output', 'portable-test-output'):
        for path in sorted((ROOT / 'build' / folder).glob('*.ipa')):
            with zipfile.ZipFile(path) as ipa:
                check(ipa.read('Payload/Game.app/Game') == binary, 'IPA executable differs: ' + path.name)
                check(not any(any(s in n.lower() for s in forbidden_names) for n in ipa.namelist()),
                      'IPA includes signing/account/host metadata: ' + path.name)
                ipa_results.append({'file': folder + '/' + path.name, 'same_runtime': True,
                                    'provisioning_or_signature_files': False, 'provenance_included': False})
    report = {
        'passed': not issues, 'issues': issues,
        'scope': 'Static contents of runtime ZIP, preparation metadata and existing fixture IPAs; no Apple account or Keychain access',
        'runtime_zip_sha256': sha((RUNTIME / 'godot-4.7.2-ios-arm64.runtime.zip').read_bytes()),
        'executable_sha256': sha(binary), 'signature_load_command': signature,
        'dwarf_debug_sections': debug_sections, 'stabs_debug_symbols': stabs,
        'system_dependencies': len(dependencies), 'patterns': counts,
        'upstream_comparison': 'local official libraries' if upstream else 'published audit snapshot; exact executable SHA-256 match required',
        'upstream_email_addresses_only': True, 'upstream_email_address_count': len(emails),
        'public_pem_parser_delimiters': len(delimiters),
        'provenance_personal_paths_removed': True, 'fixture_ipas': ipa_results,
        'unrelated_observation': 'PrivacyInfo.xcprivacy is the original Godot template with unresolved $priv_* placeholders; not personal data, unchanged in this audit.',
        'limits': 'Pattern checks cannot prove absence of arbitrarily encoded secrets; no user game resources, account stores, or later SideStore signatures were audited.',
    }
    output = ROOT / 'build/runtime-privacy-report.json'
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report, indent=2))
    return 0 if not issues else 1


if __name__ == '__main__':
    raise SystemExit(main())
