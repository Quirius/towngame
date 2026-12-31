class_name GenerationStore
extends RefCounted
## Local generation storage for the single active run (P1 contract).
##
## Layout (one directory per active run, default under app-private user://):
##   gen_<generation, 20 digits>.tgsave        final generation
##   gen_<generation>.r<k>.tgsave              final written when the plain
##                                             name was already taken
##   gen_<generation>.<unique>.tmp             in-progress write (ignored)
##
## Write protocol: encode + self-validate -> write a uniquely named temp file
## (flush, close) -> re-read and compare exactly -> rename into a final name
## that has never existed -> re-read the final and compare. Existing files are
## never overwritten (corrupt ones included) and final files are never
## deleted; only this store's own temp files are removed after a failed write.
##
## Recovery: newest valid compatible generation of one run, chosen
## deterministically; temp, unrecognised and corrupt files are ignored with
## diagnostics. Fails closed on storage errors, unsupported versions,
## conflicting same-generation content, mixed runs, or when files exist but
## none is valid. EMPTY only when there are no generation files at all and no
## unrecognised files (an interrupted generation-0 temp may be retried).
##
## Guarantees cover process crashes/kills between any two steps. Power-loss
## durability is NOT guaranteed: FileAccess.flush() is not a durable sync and
## directory entries are not synced (see StorageIO). Single writer assumed.
##
## The file text belongs to a GenerationCodec (default: the P1 codec). Each run
## kind has its own codec and directory; a codec reports files of any other
## envelope version or run kind as unsupported, so recovery fails closed.

const EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const CodecScript := preload("res://persistence/generation_codec.gd")
const StorageIOScript := preload("res://persistence/storage_io.gd")
const WriteResultScript := preload("res://persistence/write_result.gd")
const RecoveryResultScript := preload("res://persistence/recovery_result.gd")
const MonthStateScript := preload("res://domain/month_state.gd")

const DEFAULT_DIRECTORY := "user://towngame/active_run"

enum Lookup { ABSENT, MATCH, CONFLICT, ERROR }

var _directory: String
var _io: StorageIOScript
var _codec: CodecScript
var _temp_counter: int = 0
var _final_pattern := RegEx.new()
var _temp_pattern := RegEx.new()


## directory is injectable for tests; io defaults to the real file system and
## codec to the P1 envelope.
func _init(directory: String = DEFAULT_DIRECTORY, io: StorageIOScript = null, codec: CodecScript = null) -> void:
	_directory = directory.trim_suffix("/")
	_io = io if io != null else StorageIOScript.new()
	_codec = codec if codec != null else CodecScript.new()
	_final_pattern.compile("^gen_(\\d{20})(\\.r[1-9]\\d{0,5})?\\.tgsave$")
	_temp_pattern.compile("^gen_(\\d{20})\\.[0-9a-z_]+\\.tmp$")


func get_directory() -> String:
	return _directory


func get_run_kind() -> String:
	return _codec.get_run_kind()


static func final_name(generation: int) -> String:
	return "gen_%020d.tgsave" % generation


func recover() -> RecoveryResultScript:
	var result := RecoveryResultScript.new()
	var scan := _scan(result.errors)
	if not scan["ok"]:
		return result
	for name in scan["others"]:
		result.diagnostics.append("ignored unrecognised file %s" % name)
	var max_temp_generation := -1
	for entry in scan["temps"]:
		result.diagnostics.append("ignored incomplete temporary file %s" % entry[1])
		max_temp_generation = maxi(max_temp_generation, entry[0])
	if scan["finals"].is_empty():
		if max_temp_generation > 0:
			result.errors.append("only incomplete files exist (generation %d); refusing to start a new run" % max_temp_generation)
			return result
		if not scan["others"].is_empty():
			result.errors.append("unrecognised files exist and no generation file; refusing to start a new run")
			return result
		# Truly empty, or only an interrupted initial (generation 0) write.
		result.status = RecoveryResultScript.Status.EMPTY
		return result

	var valid := []
	var unsupported := false
	for entry in scan["finals"]:
		var generation: int = entry[0]
		var name: String = entry[1]
		var read := _io.read_text(_path(name), EnvelopeScript.MAX_FILE_BYTES)
		if read["error"] == ERR_FILE_CORRUPT:
			result.diagnostics.append("ignored corrupt generation file %s: file too large" % name)
			continue
		if read["error"] != OK:
			result.errors.append("storage: cannot read %s (%s)" % [name, error_string(read["error"])])
			return result
		var envelope: Variant = _codec.decode(read["text"])
		if envelope.is_unsupported():
			result.errors.append("%s: %s" % [name, envelope.get_errors()[0]])
			unsupported = true
		elif not envelope.is_valid():
			result.diagnostics.append("ignored corrupt generation file %s: %s" % [name, envelope.get_errors()[0]])
		elif envelope.get_state().generation != generation:
			result.diagnostics.append("ignored generation file %s: content generation does not match name" % name)
		else:
			valid.append([generation, name, envelope])
	if unsupported:
		result.errors.append("refusing to load: generation files of an unsupported version exist")
		return result
	if valid.is_empty():
		result.errors.append("no valid generation among %d generation files; refusing to start a new run" % scan["finals"].size())
		return result

	var first: Variant = valid[0][2]
	var run_id: String = first.get_state().run_id
	var digests := {}
	var best: Array = valid[0]
	for entry in valid:
		var envelope: Variant = entry[2]
		if envelope.get_state().run_id != run_id:
			result.errors.append("generation files from different runs exist; refusing to choose")
			return result
		var generation: int = entry[0]
		if digests.has(generation):
			if digests[generation] != envelope.get_digest():
				result.errors.append("conflicting valid files for generation %d; refusing to choose" % generation)
				return result
			result.diagnostics.append("identical duplicate generation file %s" % entry[1])
		else:
			digests[generation] = envelope.get_digest()
		if generation > best[0]:
			best = entry
	result.status = RecoveryResultScript.Status.LOADED
	result.envelope = best[2]
	result.path = _path(best[1])
	_on_recovered(valid)
	return result


## Optional observer of the fully validated, conflict-free recovery set.
## The base store keeps all generations exactly as before.
func _on_recovered(_valid: Array) -> void:
	pass


## Looks for a valid final file of generation. Returns
## {"status": Lookup, "path": String}; MATCH when one holds exactly digest,
## CONFLICT when a valid (or unsupported) file holds anything else. ERROR when
## the run directory is not positively visible: lookup is only used once the
## directory exists (write_generation creates it; reconcile follows a save), so
## a missing directory means storage is unavailable, never "absent".
func lookup(generation: int, digest: String, errors: Array[String]) -> Dictionary:
	if not _io.dir_exists(_directory):
		errors.append("storage: run directory %s is not visible" % _directory)
		return {"status": Lookup.ERROR, "path": ""}
	var scan := _scan(errors)
	if not scan["ok"]:
		return {"status": Lookup.ERROR, "path": ""}
	var match_path := ""
	var conflict := false
	for entry in scan["finals"]:
		if entry[0] != generation:
			continue
		var read := _io.read_text(_path(entry[1]), EnvelopeScript.MAX_FILE_BYTES)
		if read["error"] == ERR_FILE_CORRUPT:
			continue
		if read["error"] != OK:
			errors.append("storage: cannot read %s (%s)" % [entry[1], error_string(read["error"])])
			return {"status": Lookup.ERROR, "path": ""}
		var envelope: Variant = _codec.decode(read["text"])
		if envelope.is_valid() and envelope.get_digest() == digest:
			if match_path.is_empty():
				match_path = _path(entry[1])
		elif envelope.is_valid() or envelope.is_unsupported():
			conflict = true
	if conflict:
		errors.append("a different generation %d is already saved" % generation)
		return {"status": Lookup.CONFLICT, "path": ""}
	if not match_path.is_empty():
		return {"status": Lookup.MATCH, "path": match_path}
	return {"status": Lookup.ABSENT, "path": ""}


## Saves state (with the outcome that produced it; empty for generation 0) as
## a new final generation following the write protocol above.
func write_generation(state: Variant, outcome: Dictionary) -> WriteResultScript:
	var result := WriteResultScript.new()
	var text := _codec.encode(state, outcome, result.errors)
	if text.is_empty():
		return result
	result.digest = _codec.decode(text).get_digest()
	var generation: int = state.generation

	var err := _io.ensure_dir(_directory)
	if err != OK:
		result.errors.append("storage: cannot create directory (%s)" % error_string(err))
		return result
	var found := lookup(generation, result.digest, result.errors)
	if found["status"] == Lookup.ERROR:
		return result
	if found["status"] == Lookup.CONFLICT:
		result.status = WriteResultScript.Status.CONFLICT
		return result
	if found["status"] == Lookup.MATCH:
		result.diagnostics.append("generation %d already saved with identical content" % generation)
		result.path = found["path"]
		result.status = WriteResultScript.Status.COMMITTED
		return result

	var scan := _scan(result.errors)
	if not scan["ok"]:
		return result
	var names: PackedStringArray = scan["names"]
	var final_path := _path(_unused_final_name(generation, names))
	var temp_path := _path(_unused_temp_name(generation, names))

	err = _io.write_new_file(temp_path, text)
	if err != OK:
		_io.remove_file(temp_path)
		result.errors.append("storage: writing temporary file failed (%s)" % error_string(err))
		return result
	var read := _io.read_text(temp_path, EnvelopeScript.MAX_FILE_BYTES)
	if read["error"] != OK or read["text"] != text:
		_io.remove_file(temp_path)
		result.errors.append("storage: temporary file read-back did not match")
		return result

	result.path = final_path
	err = _io.rename_no_replace(temp_path, final_path)
	if err != OK:
		return _after_failed_promotion(result, temp_path, final_path, text, err)
	read = _io.read_text(final_path, EnvelopeScript.MAX_FILE_BYTES)
	if read["error"] != OK:
		result.status = WriteResultScript.Status.UNCERTAIN
		result.errors.append("storage: promoted file could not be re-read (%s)" % error_string(read["error"]))
		return result
	if read["text"] != text:
		result.status = WriteResultScript.Status.UNCERTAIN
		result.errors.append("storage: promoted file content differs from what was written")
		return result
	result.status = WriteResultScript.Status.COMMITTED
	return result


func _after_failed_promotion(result: WriteResultScript, temp_path: String, final_path: String, text: String, err: Error) -> WriteResultScript:
	if _io.file_exists(final_path):
		var read := _io.read_text(final_path, EnvelopeScript.MAX_FILE_BYTES)
		if read["error"] == OK and read["text"] == text:
			result.diagnostics.append("rename reported %s but the promoted file verified" % error_string(err))
			result.status = WriteResultScript.Status.COMMITTED
			return result
		result.status = WriteResultScript.Status.UNCERTAIN
		result.errors.append("storage: promotion reported %s; destination could not be verified" % error_string(err))
		return result
	if _io.file_exists(temp_path):
		_io.remove_file(temp_path)
		result.errors.append("storage: promotion failed (%s); generation not saved" % error_string(err))
		return result
	result.status = WriteResultScript.Status.UNCERTAIN
	result.errors.append("storage: promotion reported %s and neither file is visible" % error_string(err))
	return result


## {"ok", "names", "finals": [[generation, name]], "temps": [[generation, name]],
## "others": [name]}; a missing directory is an empty listing.
func _scan(errors: Array[String]) -> Dictionary:
	var scan := {"ok": false, "names": PackedStringArray(), "finals": [], "temps": [], "others": []}
	if not _io.dir_exists(_directory):
		scan["ok"] = true
		return scan
	var listing := _io.list_files(_directory)
	if listing["error"] != OK:
		errors.append("storage: cannot list %s (%s)" % [_directory, error_string(listing["error"])])
		return scan
	var names: PackedStringArray = listing["files"]
	scan["names"] = names
	for name in names:
		var final_match := _final_pattern.search(name)
		var temp_match := _temp_pattern.search(name)
		var generation := -1
		if final_match != null:
			generation = _parse_generation(final_match.get_string(1))
		elif temp_match != null:
			generation = _parse_generation(temp_match.get_string(1))
		if generation < 0:
			scan["others"].append(name)
		elif final_match != null:
			scan["finals"].append([generation, name])
		else:
			scan["temps"].append([generation, name])
	scan["ok"] = true
	return scan


## 20-digit zero-padded generation -> int, or -1 beyond int64.
static func _parse_generation(digits: String) -> int:
	var trimmed := digits.lstrip("0")
	if trimmed.is_empty():
		return 0
	var parsed := MonthStateScript.parse_int64(trimmed)
	return parsed[0] if not parsed.is_empty() else -1


func _unused_final_name(generation: int, names: PackedStringArray) -> String:
	var name := final_name(generation)
	var k := 1
	while names.has(name) or _io.file_exists(_path(name)):
		name = "gen_%020d.r%d.tgsave" % [generation, k]
		k += 1
	return name


func _unused_temp_name(generation: int, names: PackedStringArray) -> String:
	while true:
		_temp_counter += 1
		var name := "gen_%020d.%d_%d.tmp" % [generation, Time.get_ticks_usec(), _temp_counter]
		if not names.has(name) and not _io.file_exists(_path(name)):
			return name
	return ""


func _path(name: String) -> String:
	return _directory + "/" + name
