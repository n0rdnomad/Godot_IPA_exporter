@tool
extends RefCounted
## A runtime ZIP is immutable: all app files must be listed and hashed in runtime.json.
## No extraction, native code loading or process execution occurs here.
var archive: ZIPReader
var manifest: Dictionary
var error := ""

func open(path: String) -> bool:
	close()
	error = ""
	manifest = {}
	archive = ZIPReader.new()
	if archive.open(path) != OK:
		return _fail("Cannot open runtime ZIP: " + path)
	var parsed: Variant = JSON.parse_string(archive.read_file("runtime.json").get_string_from_utf8())
	if not parsed is Dictionary:
		return _fail("runtime.json is missing or invalid.")
	manifest = parsed
	if manifest.get("format") != 1 or manifest.get("platform") != "iOS" or manifest.get("architecture") != "arm64":
		return _fail("Unsupported runtime format/platform/architecture.")
	var version_info := Engine.get_version_info()
	var editor_version := "%d.%d.%d" % [version_info.major, version_info.minor, version_info.patch]
	if manifest.get("godot_version") != editor_version:
		return _fail("Runtime requires Godot " + str(manifest.get("godot_version")) + "; editor reports " + editor_version + ". Use the matching runtime.")
	if manifest.get("executable") != "Game" or manifest.get("pck") != "Game.pck" or manifest.get("app_directory") != "Game.app":
		return _fail("v0.1 requires the fixed Game.app/Game + Game.pck runtime contract.")
	if manifest.get("minimum_os") != "16.0" or manifest.get("native_extensions", true):
		return _fail("Unsupported deployment target or native extensions contract.")
	var hashes: Variant = manifest.get("sha256")
	if not hashes is Dictionary or not hashes.has("Game"):
		return _fail("Runtime file hashes are missing.")
	var files := archive.get_files()
	var seen := {}
	for path_in_zip in files:
		if seen.has(path_in_zip):
			return _fail("Duplicate ZIP entry: " + path_in_zip)
		seen[path_in_zip] = true
		if path_in_zip == "runtime.json":
			continue
		if not path_in_zip.begins_with("Game.app/"):
			return _fail("Unexpected runtime entry: " + path_in_zip)
		if path_in_zip == "Game.app/":
			continue
		var relative := path_in_zip.trim_prefix("Game.app/")
		if relative.is_empty() or relative.contains("..") or relative.contains("\\") or relative.begins_with("/"):
			return _fail("Unsafe runtime entry.")
		if relative.ends_with("/"):
			continue
		if relative in ["Info.plist", "Game.pck", "embedded.mobileprovision"] or relative.begins_with("_CodeSignature/"):
			return _fail("Runtime must contain no game data, profile or signature.")
		if not hashes.has(relative):
			return _fail("Unlisted runtime file: " + relative)
		var bytes := archive.read_file(path_in_zip)
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(bytes)
		if hash.finish().hex_encode() != hashes[relative]:
			return _fail("Runtime checksum mismatch: " + relative)
	for relative in hashes:
		if not seen.has("Game.app/" + str(relative)):
			return _fail("Missing runtime file: " + str(relative))
	var reason := validate_executable(archive.read_file("Game.app/Game"))
	if not reason.is_empty():
		return _fail(reason)
	return true

static func validate_executable(bytes: PackedByteArray) -> String:
	if bytes.size() < 32 or bytes.decode_u32(0) != 0xfeedfacf or bytes.decode_u32(4) != 0x0100000c or bytes.decode_u32(12) != 2:
		return "Runtime is not a thin ARM64 Mach-O executable."
	var command_end := 32 + bytes.decode_u32(20)
	if command_end > bytes.size():
		return "Truncated Mach-O header."
	var cursor := 32
	var ios := false
	var entry := false
	for index in bytes.decode_u32(16):
		if cursor + 8 > command_end:
			return "Truncated Mach-O load command."
		var command := bytes.decode_u32(cursor)
		var size := bytes.decode_u32(cursor + 4)
		if size < 8 or cursor + size > command_end:
			return "Invalid Mach-O load command size."
		if command == 0x1d:
			return "Runtime contains LC_CODE_SIGNATURE; an unsigned runtime is required."
		if command == 0x32 and size >= 24:
			ios = bytes.decode_u32(cursor + 8) == 2 # PLATFORM_IOS, never simulator (7).
		if command == 0x80000028:
			entry = true
		if command in [0xc, 0x80000018, 0x8000001f] and size >= 24:
			var offset := int(bytes.decode_u32(cursor + 8))
			if offset < 24 or offset >= size:
				return "Invalid dylib name offset."
			var name_end := cursor + offset
			while name_end < cursor + size and bytes[name_end] != 0:
				name_end += 1
			if name_end == cursor + size:
				return "Unterminated dylib name."
			var dependency := bytes.slice(cursor + offset, name_end).get_string_from_ascii()
			if not dependency.begins_with("/System/Library/") and not dependency.begins_with("/usr/lib/"):
				return "Runtime requires a non-system dependency: " + dependency
		cursor += size
	if cursor != command_end or not ios or not entry:
		return "Runtime lacks an iOS device build version or executable entry point."
	return ""

func close() -> void:
	if archive:
		archive.close()

func _fail(message: String) -> bool:
	error = message
	close()
	return false
