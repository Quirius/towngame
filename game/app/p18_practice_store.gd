extends "res://persistence/generation_store.gd"
## P18 Guild Charter only: keep a bounded set of active, fully verified
## checkpoints. Each immutable snapshot contains its own complete state and
## previous step. Older verified checkpoints are retained byte-for-byte in an
## archive subdirectory, not deleted. The normal store and save protocol do
## not change. Only the single writer moves old verified files, after recovery
## or a confirmed commit. An interruption leaves files in one of two folders.
##
## Recovery strictly validates every active candidate. The archived names are
## enumerated cheaply; archived content is strictly decoded when needed (no
## valid active candidate, or overlapping/out-of-order generation names).
## Active conflicts/unsupported versions and read errors still fail closed.
const ARCHIVE := "verified_history"
const KEEP_GROUPS := 4
const KEEP_SEALS := 2

var _seen: Dictionary = {} # relative path -> [generation, is_seal]
var _archived: Dictionary = {} # generation -> true
var _archive_entries: Array = []
var _combine := false
var archived_moves := 0

func _init(directory: String, io: StorageIOScript = null, codec: CodecScript = null) -> void:
	super(directory, io, codec)

func archive_directory() -> String:
	return _directory + "/" + ARCHIVE

func _read_archive(errors: Array[String]) -> bool:
	_archive_entries = []
	_archived = {}
	if not _io.dir_exists(archive_directory()):
		return true
	var listing := _io.list_files(archive_directory())
	if listing["error"] != OK:
		errors.append("storage: cannot list practice archive")
		return false
	for name in listing["files"]:
		var matched := _final_pattern.search(name)
		var generation := _parse_generation(matched.get_string(1)) if matched != null else -1
		if generation < 0:
			errors.append("unrecognised practice archive file: " + name)
			return false
		_archive_entries.append([generation, ARCHIVE + "/" + name])
		_archived[generation] = true
	return true

func _scan(errors: Array[String]) -> Dictionary:
	var scan := super._scan(errors)
	if _combine and scan["ok"]:
		for item in _archive_entries:
			scan["finals"].append(item)
	return scan

func _on_recovered(valid: Array) -> void:
	_seen.clear()
	for entry in valid:
		_seen[entry[1]] = [entry[0], entry[2].get_outcome().has("record")]

func recover() -> RecoveryResultScript:
	_seen.clear()
	_combine = false
	var failed := RecoveryResultScript.new()
	if not _read_archive(failed.errors):
		return failed
	var active := super._scan(failed.errors)
	if not active["ok"]:
		return failed
	var archived_max := -1
	for generation in _archived:
		archived_max = maxi(archived_max, generation)
	# If names overlap, or archives could contain a newer valid checkpoint,
	# use the exact original conflict detection across BOTH directories.
	_combine = archived_max >= 0 and active["finals"].is_empty()
	for entry in active["finals"]:
		if entry[0] <= archived_max:
			_combine = true
	var combined := _combine
	var result := super.recover()
	_combine = false
	if not combined and not _archived.is_empty() and result.status == RecoveryResultScript.Status.FAILED \
			and result.errors.size() == 1 and result.errors[0].begins_with("no valid generation among"):
		_combine = true
		result = super.recover()
		_combine = false
	if result.status == RecoveryResultScript.Status.LOADED:
		_compact(result.diagnostics)
	return result

func lookup(generation: int, digest: String, errors: Array[String]) -> Dictionary:
	var prior := _combine
	_combine = _combine or _archived.has(generation)
	var result := super.lookup(generation, digest, errors)
	_combine = prior
	return result

func write_generation(state: Variant, outcome: Dictionary) -> WriteResultScript:
	var result := super.write_generation(state, outcome)
	if result.status == WriteResultScript.Status.COMMITTED:
		_seen[result.path.trim_prefix(_directory + "/")] = [state.generation, outcome.has("record")]
		_compact(result.diagnostics)
	return result

## Keep the latest four validated generation groups and the last two actual
## Seal snapshots (plus every intervening card commit), for last-report
## retrieval and recovery. No move of an unknown, corrupt, or newest file.
## Every renamed file was fully decoded or verified on commit. Archive write
## failures are optional maintenance failures, never save failures.
func _compact(diagnostics: Array[String]) -> void:
	var groups: Dictionary = {}
	var seals: Dictionary = {}
	for name in _seen:
		var metadata: Array = _seen[name]
		# Archived checkpoints are only considered on full fallback; leave them.
		if name.begins_with(ARCHIVE + "/"):
			continue
		groups[metadata[0]] = true
		if metadata[1]:
			seals[metadata[0]] = true
	var gens := groups.keys()
	if gens.size() <= KEEP_GROUPS:
		return
	gens.sort()
	var cutoff: int = gens[gens.size() - KEEP_GROUPS]
	var seal_gens := seals.keys()
	seal_gens.sort()
	if not seal_gens.is_empty():
		cutoff = mini(cutoff, seal_gens[maxi(0, seal_gens.size() - KEEP_SEALS)])
	if _io.ensure_dir(archive_directory()) != OK:
		diagnostics.append("practice history archive unavailable; kept all active saves")
		return
	var names := _seen.keys()
	names.sort()
	for name in names:
		if name.begins_with(ARCHIVE + "/") or _seen[name][0] >= cutoff:
			continue
		var generation: int = _seen[name][0]
		var target: String = archive_directory() + "/" + str(name)
		# Never overwrite any existing archive entry, even an identical one.
		if _io.rename_no_replace(_path(name), target) != OK:
			diagnostics.append("practice archive postponed: " + name)
			break
		archived_moves += 1
		_archived[generation] = true
		_archive_entries.append([generation, ARCHIVE + "/" + name])
		_seen.erase(name)
