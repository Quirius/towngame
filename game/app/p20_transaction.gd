extends "res://app/p19_transaction.gd"
## P19 slot transaction for a P20 slot, plus the difficulty decision commit.
##
## The difficulty decision is one more immutable slot generation, written
## through exactly the Seal's, the card commit's and the Ambition's path: the
## step is computed once (P20Month.select_difficulty), kept as the pending
## state and outcome, and exposed only after the store verified the promoted
## file. A stale token, a reentrant call or a call outside READY is refused
## before anything is computed; a definite failure keeps the previous
## baseline (retry_save writes the same decision again, discard_failed_save
## drops it and the choice is still open); an uncertain promotion requires
## reconcile(); a second, different file for the same generation is a
## CONFLICT (fail closed), so a run can never hold two difficulties.
##
## Last outcome. A decision holds no month record (it comes before the first
## Seal), so the views' last sealed month stays empty after it; its own
## outcome is get_difficulty_outcome().
const P20CodecScript := preload("res://persistence/p20_generation_codec.gd")

var _difficulty_outcome: Dictionary = {}


func _init(store: StoreScript, kind: RunKindScript, io: StorageIOScript = null) -> void:
	super(store, kind, io)
	_codec = P20CodecScript.new("normal")


## The outcome of the difficulty decision that produced the baseline ({}
## otherwise).
func get_difficulty_outcome() -> Dictionary:
	return _difficulty_outcome.duplicate(true)


## Commits the difficulty decision event on the baseline shown with
## expected_token. True only when the new generation was saved and exposed.
func commit_difficulty(expected_token: int, event: Dictionary) -> bool:
	if _busy:
		_errors.append("difficulty ignored: commit in progress")
		return false
	_errors.clear()
	if _phase != Phase.READY or _baseline == null:
		_errors.append("difficulty not allowed in the current state")
		return false
	if expected_token != _baseline.generation:
		_errors.append("difficulty ignored: stale token %d (current %d)" % [expected_token, _baseline.generation])
		return false
	_busy = true
	var kind: Variant = _kind
	var step: Variant = kind.select_difficulty(_baseline, event)
	if step == null or not step.is_ok():
		if step != null:
			_errors.append_array(step.get_errors())
		else:
			_errors.append("difficulty: no step")
		_busy = false
		return false
	_pending_state = step.get_state()
	_pending_outcome = step.get_outcome()
	var committed := _save_pending()
	_busy = false
	return committed


func _expose(state: Variant, outcome: Dictionary) -> bool:
	if outcome.has("difficulty_event"):
		var ok := super._expose(state, {})
		if ok:
			_difficulty_outcome = outcome.duplicate(true)
		return ok
	var exposed := super._expose(state, outcome)
	if exposed:
		_difficulty_outcome = {}
	return exposed
