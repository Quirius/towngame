extends "res://app/p11_transaction.gd"
## P11 slot transaction for a P18 slot, plus the two card commits.
##
## A choice or a reroll of the pending milestone offer is one more immutable
## slot generation, written through exactly the Seal's path: the step is
## computed once (P18Month.apply_event), kept as the pending state and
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
## P18 codec, never re-resolved here). The card commit outcome itself is
## get_card_outcome().
const P18SlotScript := preload("res://domain/p18_state.gd")
const P18CodecScript := preload("res://persistence/p18_generation_codec.gd")
const StorageIOScript := preload("res://persistence/storage_io.gd")
const EnvelopeFile := preload("res://persistence/generation_envelope.gd")
const PracticeStore := preload("res://app/p18_practice_store.gd")

var _io: StorageIOScript
var _codec: P18CodecScript
var _card_outcome: Dictionary = {}

## Diagnostic: completed practice preparations using the packaged checkpoint.
var guild_checkpoint_uses := 0

## View snapshot (interface refresh only; see begin_view()).
var _view_depth := 0
var _view_source: Variant = null
var _view_copy: Variant = null
var _view_outcome_source: Variant = null
var _view_outcome: Dictionary = {}
var _view_card_source: Variant = null
var _view_card: Dictionary = {}
var _view_forecast_base: Variant = null
var _view_forecast_plan: Variant = null
var _view_forecast_key := ""
var _view_forecast: Variant = null
## Tests: compare every shared copy with its source when the refresh ends.
var view_check := false
var _view_stats := {"copies": 0, "shared": 0, "forecasts": 0, "forecasts_shared": 0, "mutated": 0}


func _init(store: StoreScript, kind: RunKindScript, io: StorageIOScript = null) -> void:
	super(store, kind)
	_io = io if io != null else StorageIOScript.new()
	_codec = P18CodecScript.new("normal")


# --- View snapshot -------------------------------------------------------------------

## One interface refresh reads the committed baseline, the last outcomes and
## the forecast many times; outside a refresh each read is a fresh deep copy
## (or a fresh simulation), whose cost grows with the Chronicle and the card
## history. Between begin_view() and end_view() the reads share one copy of
## each instead. A shared copy is bound to the exact baseline (outcome, plan)
## object it was taken from: a commit, restart, reopen or plan edit in between
## replaces that object, so the next read takes a new copy and nothing stale
## is ever shown. Commands, Seals, tokens and saves never read the snapshot;
## nothing is validated, replayed or written differently.
func begin_view() -> void:
	_view_depth += 1


func end_view() -> void:
	if _view_depth == 0:
		return
	_view_depth -= 1
	if _view_depth > 0:
		return
	if view_check:
		var intact: bool = _view_copy == null or _view_copy.to_text() == _view_source.to_text()
		intact = intact and (_view_outcome_source == null or JSON.stringify(_view_outcome, "", true) == JSON.stringify(_view_outcome_source, "", true))
		intact = intact and (_view_card_source == null or JSON.stringify(_view_card, "", true) == JSON.stringify(_view_card_source, "", true))
		if not intact:
			_view_stats["mutated"] = int(_view_stats["mutated"]) + 1
	_drop_view()


func _drop_view() -> void:
	_view_source = null
	_view_copy = null
	_view_outcome_source = null
	_view_outcome = {}
	_view_card_source = null
	_view_card = {}
	_view_forecast_base = null
	_view_forecast_plan = null
	_view_forecast_key = ""
	_view_forecast = null


## {copies, shared, forecasts, forecasts_shared, mutated} since the transaction
## was made (copies and forecasts actually computed for views, reads served
## from a shared one; mutated counts refreshes whose shared copy was changed
## by a reader, checked only with view_check).
func get_view_stats() -> Dictionary:
	return _view_stats.duplicate()


func get_baseline() -> Variant:
	if _view_depth == 0 or _baseline == null:
		return super.get_baseline()
	if not is_same(_baseline, _view_source):
		_view_source = _baseline
		_view_copy = _baseline.duplicate_state()
		_view_stats["copies"] = int(_view_stats["copies"]) + 1
	else:
		_view_stats["shared"] = int(_view_stats["shared"]) + 1
	return _view_copy


func get_last_outcome() -> Dictionary:
	if _view_depth == 0:
		return super.get_last_outcome()
	if not is_same(_last_outcome, _view_outcome_source):
		_view_outcome_source = _last_outcome
		_view_outcome = _last_outcome.duplicate(true)
	return _view_outcome


func get_forecast() -> Variant:
	if _view_depth == 0 or _plan == null or _baseline == null:
		return super.get_forecast()
	var key := JSON.stringify(_plan.freeze().get_choices(), "", true)
	if is_same(_baseline, _view_forecast_base) and is_same(_plan, _view_forecast_plan) and key == _view_forecast_key:
		_view_stats["forecasts_shared"] = int(_view_stats["forecasts_shared"]) + 1
		return _view_forecast
	_view_forecast = super.get_forecast()
	_view_forecast_base = _baseline
	_view_forecast_plan = _plan
	_view_forecast_key = key
	_view_stats["forecasts"] = int(_view_stats["forecasts"]) + 1
	return _view_forecast


## The outcome of the card commit that produced the baseline ({} when the
## baseline came from a Seal or an opening).
func get_card_outcome() -> Dictionary:
	if _view_depth == 0:
		return _card_outcome.duplicate(true)
	if not is_same(_card_outcome, _view_card_source):
		_view_card_source = _card_outcome
		_view_card = _card_outcome.duplicate(true)
	return _view_card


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
		if envelope == null and _store is PracticeStore:
			var archive: String = _store.archive_directory()
			var archived := _io.list_files(archive)
			if archived["error"] == OK:
				envelope = _envelope_at(archive, archived["files"], generation)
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


## The valid P18 envelope saved for generation (first valid file), or null.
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


## Practice ONLY: load the validated pre-built history or replay the opening,
## cards and sealed months in memory, then save the last genuine Seal using
## the ordinary codec/store/retry protocol. No fabricated opening or bypass.
func prepare_guild(expected_token: int) -> bool:
	if _busy or _phase != Phase.READY or _baseline == null or expected_token != get_seal_token():
		return false
	var kind: Variant = _kind
	if int(kind.fixed_serial) != 18 or _baseline.sealed_months() != 0:
		return false
	var fixture := preload("res://app/p18_guild_fixture.gd")
	var prepared := fixture.prepare_fast(_baseline)
	if prepared.is_empty():
		_errors.assign(["Guild Charter preparation could not be verified."])
		return false
	_busy = true
	_errors.clear()
	_pending_state = prepared["state"]
	_pending_outcome = prepared["outcome"]
	var committed := _save_pending()
	if committed and bool(prepared.get("checkpoint_used", false)):
		guild_checkpoint_uses += 1
	_busy = false
	return committed
