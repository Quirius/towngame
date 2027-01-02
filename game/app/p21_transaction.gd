extends "res://app/p20_transaction.gd"
## P20 slot transaction for a P21 slot, plus the Church subsidy commit.
##
## A subsidy change is one more immutable slot generation, written through
## exactly the Seal's, the card commit's and the decisions' path: the step is
## computed once (P21Month.set_subsidy), kept as the pending state and
## outcome, and exposed only after the store verified the promoted file. A
## stale token, a reentrant call or a call outside READY is refused before
## anything is computed; a definite failure keeps the previous baseline
## (retry_save writes the same change again, discard_failed_save drops it); an
## uncertain promotion requires reconcile(); a second, different file for the
## same generation is a CONFLICT (fail closed).
##
## Last outcome. Like a card commit, a subsidy change holds no month record:
## the views' last sealed month stays the open month's Seal outcome (kept in
## the session, else read back from the slot's own Seal file). Its own outcome
## is get_church_outcome().
const P21CodecScript := preload("res://persistence/p21_generation_codec.gd")

var _church_outcome: Dictionary = {}


func _init(store: StoreScript, kind: RunKindScript, io: StorageIOScript = null) -> void:
	super(store, kind, io)
	_codec = P21CodecScript.new("normal")


## The outcome of the subsidy change that produced the baseline ({}
## otherwise).
func get_church_outcome() -> Dictionary:
	return _church_outcome.duplicate(true)


## Commits the subsidy change event on the baseline shown with
## expected_token. True only when the new generation was saved and exposed.
func commit_church(expected_token: int, event: Dictionary) -> bool:
	if _busy:
		_errors.append("church ignored: commit in progress")
		return false
	_errors.clear()
	if _phase != Phase.READY or _baseline == null:
		_errors.append("church not allowed in the current state")
		return false
	if expected_token != _baseline.generation:
		_errors.append("church ignored: stale token %d (current %d)" % [expected_token, _baseline.generation])
		return false
	_busy = true
	var kind: Variant = _kind
	var step: Variant = kind.set_subsidy(_baseline, event)
	if step == null or not step.is_ok():
		if step != null:
			_errors.append_array(step.get_errors())
		else:
			_errors.append("church: no step")
		_busy = false
		return false
	_pending_state = step.get_state()
	_pending_outcome = step.get_outcome()
	var committed := _save_pending()
	_busy = false
	return committed


func _expose(state: Variant, outcome: Dictionary) -> bool:
	if not outcome.has("church_event"):
		var exposed := super._expose(state, outcome)
		if exposed:
			_church_outcome = {}
		return exposed
	var sealed := {}
	if state.sealed_months() > 0:
		var same_month: bool = _baseline != null and _baseline.started == state.started and _baseline.sealed_months() == state.sealed_months() \
				and not _last_outcome.is_empty()
		sealed = _last_outcome.duplicate(true) if same_month else _read_seal_outcome(state)
	var ok := super._expose(state, sealed)
	if ok:
		_church_outcome = outcome.duplicate(true)
	return ok
