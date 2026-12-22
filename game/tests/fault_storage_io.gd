extends "res://persistence/storage_io.gd"
## TEST ONLY: StorageIO with injectable faults. Never referenced by production
## code; a "dead" instance simulates a killed process (every later operation
## fails), after which tests reopen with a fresh healthy IO to model restart.

## write_new_file reports failure without creating anything.
var fail_write := false
## write_new_file stores a truncated prefix, then reports failure (disk full).
var full_storage := false
## write_new_file stores a truncated prefix but reports success.
var silent_truncate := false
## Reads of temp files return altered text.
var corrupt_temp_readback := false
## rename_no_replace fails without renaming.
var fail_rename := false
## rename_no_replace renames, then reports failure and all reads start failing.
var rename_then_fail := false
## The next read of a final file fails (once).
var fail_final_readback_once := false
## Become dead right after the temp write / instead of renaming / right after
## the rename.
var die_after_temp_write := false
var die_before_rename := false
var die_after_rename := false
## remove_file fails (temp files are left behind).
var fail_remove := false
var fail_reads := false
var fail_list := false
var dead := false
## Called at the start of every write_new_file (reentrancy tests).
var before_write: Callable = Callable()
var write_calls := 0
var rename_calls := 0


func dir_exists(path: String) -> bool:
	if dead:
		return false
	return super.dir_exists(path)


func ensure_dir(path: String) -> Error:
	if dead:
		return ERR_UNAVAILABLE
	return super.ensure_dir(path)


func list_files(path: String) -> Dictionary:
	if dead or fail_list:
		return {"error": ERR_UNAVAILABLE, "files": PackedStringArray()}
	return super.list_files(path)


func file_exists(path: String) -> bool:
	if dead:
		return false
	return super.file_exists(path)


func write_new_file(path: String, text: String) -> Error:
	if dead:
		return ERR_UNAVAILABLE
	if before_write.is_valid():
		before_write.call()
	write_calls += 1
	if fail_write:
		return ERR_FILE_CANT_WRITE
	if full_storage:
		super.write_new_file(path, text.substr(0, text.length() / 2))
		return ERR_FILE_CANT_WRITE
	if silent_truncate:
		return super.write_new_file(path, text.substr(0, text.length() - 10))
	var err := super.write_new_file(path, text)
	if die_after_temp_write:
		dead = true
	return err


func read_text(path: String, max_bytes: int) -> Dictionary:
	if dead or fail_reads:
		return {"error": ERR_FILE_CANT_READ, "text": ""}
	if fail_final_readback_once and path.ends_with(".tgsave"):
		fail_final_readback_once = false
		return {"error": ERR_FILE_CANT_READ, "text": ""}
	var result := super.read_text(path, max_bytes)
	if corrupt_temp_readback and path.ends_with(".tmp") and result["error"] == OK:
		result["text"] = (result["text"] as String).replace("sample", "Sample")
	return result


func rename_no_replace(from: String, to: String) -> Error:
	if dead:
		return ERR_UNAVAILABLE
	rename_calls += 1
	if die_before_rename:
		dead = true
		return ERR_UNAVAILABLE
	if fail_rename:
		return ERR_FILE_CANT_WRITE
	var err := super.rename_no_replace(from, to)
	if die_after_rename:
		dead = true
		return ERR_UNAVAILABLE
	if rename_then_fail:
		fail_reads = true
		return ERR_FILE_CANT_WRITE
	return err


func remove_file(path: String) -> Error:
	if dead or fail_remove:
		return ERR_UNAVAILABLE
	return super.remove_file(path)
