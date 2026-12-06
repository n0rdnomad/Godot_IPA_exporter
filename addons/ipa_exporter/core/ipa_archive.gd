@tool
extends RefCounted
## ZIPPacker does not expose UNIX modes. Patch its central directory in GDScript.
## Standard ZIP only, deliberately fail rather than corrupt a ZIP64 archive.
static func set_unix_permissions(path: String, executable: String) -> Error:
	var file := FileAccess.open(path, FileAccess.READ_WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var length := file.get_length()
	if length < 22 or length >= 0xffffffff:
		return ERR_INVALID_DATA
	file.seek(maxi(0, length - 65557))
	var tail := file.get_buffer(mini(length, 65557))
	var end := tail.size() - 22
	while end >= 0:
		if tail.decode_u32(end) == 0x06054b50 and end + 22 + tail.decode_u16(end + 20) == tail.size():
			break
		end -= 1
	if end < 0 or tail.decode_u16(end + 4) != 0 or tail.decode_u16(end + 6) != 0:
		return ERR_INVALID_DATA
	var count := tail.decode_u16(end + 10)
	if count == 0xffff or count != tail.decode_u16(end + 8):
		return ERR_UNAVAILABLE
	var cursor := int(tail.decode_u32(end + 16))
	var central_end := cursor + int(tail.decode_u32(end + 12))
	var executable_found := false
	for index in count:
		file.seek(cursor)
		var header := file.get_buffer(46)
		if header.size() != 46 or header.decode_u32(0) != 0x02014b50:
			return ERR_INVALID_DATA
		if header.decode_u32(20) == 0xffffffff or header.decode_u32(24) == 0xffffffff:
			return ERR_UNAVAILABLE
		var name_size := header.decode_u16(28)
		var name := file.get_buffer(name_size).get_string_from_utf8()
		var mode := 0x81a4
		if name.ends_with("/"):
			mode = 0x41ed
		elif name == executable:
			mode = 0x81ed
			executable_found = true
		file.seek(cursor + 4)
		file.store_16(0x0314) # UNIX, ZIP 2.0
		file.seek(cursor + 38)
		file.store_32((mode << 16) | (0x10 if name.ends_with("/") else 0))
		cursor += 46 + name_size + header.decode_u16(30) + header.decode_u16(32)
	if not executable_found or cursor != central_end:
		return ERR_INVALID_DATA
	file.flush()
	return file.get_error()

static func add_bytes(zip: ZIPPacker, name: String, data: PackedByteArray) -> Error:
	var error := zip.start_file(name)
	if error != OK:
		return error
	error = zip.write_file(data)
	var close_error := zip.close_file()
	return error if error != OK else close_error

static func add_file(zip: ZIPPacker, name: String, path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var error := zip.start_file(name)
	if error != OK:
		return error
	while file.get_position() < file.get_length():
		var bytes := file.get_buffer(1024 * 1024)
		if bytes.is_empty():
			zip.close_file()
			return ERR_FILE_CANT_READ
		error = zip.write_file(bytes)
		if error != OK:
			zip.close_file()
			return error
	return zip.close_file()
