extends "res://tests/fault_storage_io.gd"
## TEST ONLY: the fault IO with faults limited to the P10 records directory
## (".../records/"), so a slot generation can be saved while its record write
## fails. Never referenced by production code.

## write_new_file of a records file reports failure without creating it.
var fail_records := false
## rename of a records file succeeds, then reports failure (the promoted file
## exists and must be verified, never written twice).
var records_rename_error := false
var record_writes := 0


func write_new_file(path: String, text: String) -> Error:
	if path.contains("/records/"):
		record_writes += 1
		if fail_records:
			return ERR_FILE_CANT_WRITE
	return super.write_new_file(path, text)


func rename_no_replace(from: String, to: String) -> Error:
	var err := super.rename_no_replace(from, to)
	if err == OK and records_rename_error and to.contains("/records/"):
		return ERR_FILE_CANT_WRITE
	return err
