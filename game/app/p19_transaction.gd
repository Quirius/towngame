extends "res://app/p18_transaction.gd"
## P18 slot transaction for a P19 slot, plus the Ambition decision commit.
##
## The decision is one more immutable slot generation, written through
## exactly the Seal's and the card commit's path: the step is computed once
## (P19Month.select), kept as the pending state and outcome, and exposed only
## after the store verified the promoted file. A stale token, a reentrant call
## or a call outside READY is refused before anything is computed; a definite
## failure keeps the previous baseline (retry_save writes the same decision
## again, discard_failed_save drops it and the choice is still open); an
## uncertain promotion requires reconcile(); a second, different file for the
## same generation is a CONFLICT (fail closed), so a run can never hold two
## decisions.
##
## Last outcome. A decision holds no month record (it is made before the
## first Seal), so the views' last sealed month stays empty after it; its own
## outcome is get_ambition_outcome().
const P19CodecScript := preload("res://persistence/p19_generation_codec.gd")

var _ambition_outcome: Dictionary = {}


func _init(store: StoreScript, kind: RunKindScript, io: StorageIOScript = null) -> void:
	super(store, kind, io)
	_codec = P19CodecScript.new("normal")


## The outcome of the decision that produced the baseline ({} otherwise).
func get_ambition_outcome() -> Dictionary:
	return _ambition_outcome.duplicate(true)


## Commits the Ambition decision event on the baseline shown with
## expected_token. True only when the new generation was saved and exposed.
func commit_ambition(expected_token: int, event: Dictionary) -> bool:
	if _busy:
		_errors.append("ambition ignored: commit in progress")
		return false
	_errors.clear()
	if _phase != Phase.READY or _baseline == null:
		_errors.append("ambition not allowed in the current state")
		return false
	if expected_token != _baseline.generation:
		_errors.append("ambition ignored: stale token %d (current %d)" % [expected_token, _baseline.generation])
		return false
	_busy = true
	var kind: Variant = _kind
	var step: Variant = kind.select_ambition(_baseline, event)
	if step == null or not step.is_ok():
		if step != null:
			_errors.append_array(step.get_errors())
		else:
			_errors.append("ambition: no step")
		_busy = false
		return false
	_pending_state = step.get_state()
	_pending_outcome = step.get_outcome()
	var committed := _save_pending()
	_busy = false
	return committed


func _expose(state: Variant, outcome: Dictionary) -> bool:
	if outcome.has("ambition_event"):
		var ok := super._expose(state, {})
		if ok:
			_ambition_outcome = outcome.duplicate(true)
		return ok
	var exposed := super._expose(state, outcome)
	if exposed:
		_ambition_outcome = {}
	return exposed


## The Guild Charter preparation is P18-only.
func prepare_guild(_expected_token: int) -> bool:
	return false
