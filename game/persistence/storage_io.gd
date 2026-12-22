class_name StorageIO
extends RefCounted
## Thin file-system adapter used by GenerationStore (P1).
##
## Production uses this class as is. Tests substitute a subclass that injects
## faults (tests/fault_storage_io.gd); no fault switches exist in production.
##
## Durability: FileAccess.flush() hands data to the OS but is NOT a guaranteed
## durable disk sync, and directory entries are not synced either. These
## operations give process-crash safety (a killed process leaves either the old
## or the fully validated new generation), not power-loss durability.
##
## The "no replace" checks are check-then-act and assume a single writer (one
## active run, one process). Windows rename-over-existing is never relied on.


func dir_exists(path: String) -> bool:
	return DirAccess.dir_exists_absolute(path)


func ensure_dir(path: String) -> Error:
	if DirAccess.dir_exists_absolute(path):
		return OK
	return DirAccess.make_dir_recursive_absolute(path)


## Returns {"error": Error, "files": PackedStringArray (sorted)}.
func list_files(path: String) -> Dictionary:
	var dir := DirAccess.open(path)
	if dir == null:
		return {"error": DirAccess.get_open_error(), "files": PackedStringArray()}
	var files := dir.get_files()
	files.sort()
	return {"error": OK, "files": files}


func file_exists(path: String) -> bool:
	return FileAccess.file_exists(path)


## Creates path with text; refuses to touch an existing file.
func write_new_file(path: String, text: String) -> Error:
	if FileAccess.file_exists(path):
		return ERR_ALREADY_EXISTS
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_string(text)
	file.flush()
	var err := file.get_error()
	file.close()
	if not stored:
		return ERR_FILE_CANT_WRITE
	return err


## Returns {"error": Error, "text": String}. Files longer than max_bytes are
## refused with ERR_FILE_CORRUPT instead of being loaded.
func read_text(path: String, max_bytes: int) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": ERR_FILE_NOT_FOUND, "text": ""}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": FileAccess.get_open_error(), "text": ""}
	if file.get_length() > max_bytes:
		file.close()
		return {"error": ERR_FILE_CORRUPT, "text": ""}
	var text := file.get_as_text()
	file.close()
	return {"error": OK, "text": text}


## Renames from -> to only when to does not exist.
func rename_no_replace(from: String, to: String) -> Error:
	if FileAccess.file_exists(to):
		return ERR_ALREADY_EXISTS
	return DirAccess.rename_absolute(from, to)


## Used only for the store's own temporary files.
func remove_file(path: String) -> Error:
	return DirAccess.remove_absolute(path)
