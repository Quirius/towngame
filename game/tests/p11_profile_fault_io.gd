extends "res://tests/p10_record_fault_io.gd"
## TEST ONLY: the record fault IO plus faults limited to the P11 Legacy
## profile directories (".../profile/" and ".../challenge_profile/"), so a
## terminal slot and its record can be saved while the award or a purchase
## fails. Never referenced by production code.

## write_new_file of a profile file reports failure without creating it.
var fail_profile := false
## rename of a profile file succeeds, then reports failure and every read
## starts failing (an uncertain promotion; only a reopen can tell).
var profile_uncertain := false
var profile_writes := 0


func _is_profile(path: String) -> bool:
	return path.contains("/profile/") or path.contains("/challenge_profile/")


func write_new_file(path: String, text: String) -> Error:
	if _is_profile(path):
		profile_writes += 1
		if fail_profile:
			return ERR_FILE_CANT_WRITE
	return super.write_new_file(path, text)


func rename_no_replace(from: String, to: String) -> Error:
	var err := super.rename_no_replace(from, to)
	if err == OK and profile_uncertain and _is_profile(to):
		fail_reads = true
		return ERR_FILE_CANT_WRITE
	return err
