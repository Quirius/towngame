extends "res://app/p11_transaction.gd"
## P11 slot transaction for a P17 slot, plus the two card commits.
##
## A choice or a reroll of the pending milestone offer is one more immutable
## slot generation, written through exactly the Seal's path: the step is
## computed once (P17Month.apply_event), kept as the pending state and
## outcome, and exposed only after the store verified the promoted file. A
## definite failure keeps the previous baseline (retry_save writes the same
## step again, discard_failed_save drops it); an uncertain promotion requires
## reconcile(); a second, different file for the same generation is a
## CONFLICT (fail closed), so a card can never be claimed twice.
##
## Last outcome. A card commit outcome holds no month record, so the views'
## "last sealed month" stays the Seal outcome of the open month: in a session
## it is kept across card commits; on a cold open after card commits it is
## read back from the slot's own Seal generation (decoded and verified by the
## P17 codec, never re-resolved here). The card commit outcome itself is
## get_card_outcome().
const P17SlotScript := preload("res://domain/p17_state.gd")
const P17CodecScript := preload("res://persistence/p17_generation_codec.gd")
const StorageIOScript := preload("res://persistence/storage_io.gd")
const EnvelopeFile := preload("res://persistence/generation_envelope.gd")

var _io: StorageIOScript
var _codec: P17CodecScript
var _card_outcome: Dictionary = {}


func _init(store: StoreScript, kind: RunKindScript, io: StorageIOScript = null) -> void:
	super(store, kind)
	_io = io if io != null else StorageIOScript.new()
	_codec = P17CodecScript.new("normal")


## The outcome of the card commit that produced the baseline ({} when the
## baseline came from a Seal or an opening).
func get_card_outcome() -> Dictionary:
	return _card_outcome.duplicate(true)


## Commits one card event on the baseline shown with expected_token. Stale
## tokens, reentrant calls and calls outside READY are refused without
## computing anything. True only when the new generation was saved and
## exposed.
func commit_card(expected_token: int, event: Dictionary) -> bool:
	if _busy:
		_errors.append("card ignored: commit in progress")
		return false
	_errors.clear()
	if _phase != Phase.READY or _baseline == null:
		_errors.append("card not allowed in the current state")
		return false
	if expected_token != _baseline.generation:
		_errors.append("card ignored: stale token %d (current %d)" % [expected_token, _baseline.generation])
		return false
	_busy = true
	var kind: Variant = _kind
	var step: Variant = kind.apply_card(_baseline, event)
	if step == null or not step.is_ok():
		if step != null:
			_errors.append_array(step.get_errors())
		else:
			_errors.append("cards: no step")
		_busy = false
		return false
	_pending_state = step.get_state()
	_pending_outcome = step.get_outcome()
	var committed := _save_pending()
	_busy = false
	return committed


func _expose(state: Variant, outcome: Dictionary) -> bool:
	if not outcome.has("card_event"):
		var exposed := super._expose(state, outcome)
		if exposed:
			_card_outcome = {}
		return exposed
	var sealed := {}
	if state.sealed_months() > 0:
		var same_month: bool = _baseline != null and _baseline.started == state.started and _baseline.sealed_months() == state.sealed_months() \
				and not _last_outcome.is_empty()
		sealed = _last_outcome.duplicate(true) if same_month else _read_seal_outcome(state)
	var ok := super._expose(state, sealed)
	if ok:
		_card_outcome = outcome.duplicate(true)
	return ok


## The Seal outcome of state's open month, read from the slot's own files:
## the newest earlier generation of the same run that is a Seal ({} when it
## cannot be read; the views then show no report until the next Seal).
func _read_seal_outcome(state: Variant) -> Dictionary:
	var directory := _store.get_directory()
	var listing := _io.list_files(directory)
	if listing["error"] != OK:
		_diagnostics.append("the last Seal could not be listed")
		return {}
	var names: PackedStringArray = listing["files"]
	var generation: int = int(state.generation) - 1
	while generation >= int(state.started):
		var envelope: Variant = _envelope_at(directory, names, generation)
		if envelope == null:
			_diagnostics.append("the Seal before generation %d could not be read" % state.generation)
			return {}
		var earlier: Variant = envelope.get_state()
		if earlier.started != state.started or earlier.serial != state.serial:
			return {}
		var outcome: Dictionary = envelope.get_outcome()
		if outcome.is_empty():
			return {}
		if outcome.has("record"):
			return outcome
		generation -= 1
	return {}


## The valid P17 envelope saved for generation (first valid file), or null.
func _envelope_at(directory: String, names: PackedStringArray, generation: int) -> Variant:
	var prefix := "gen_%020d." % generation
	for name in names:
		if not name.begins_with(prefix) or not name.ends_with(".tgsave"):
			continue
		var read := _io.read_text(directory + "/" + name, EnvelopeFile.MAX_FILE_BYTES)
		if read["error"] != OK:
			continue
		var envelope: Variant = _codec.decode(read["text"])
		if envelope.is_valid() and envelope.get_state().generation == generation:
			return envelope
	return null
