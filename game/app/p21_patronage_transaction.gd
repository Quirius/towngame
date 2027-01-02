extends "res://app/p21_transaction.gd"
## The P21 transaction of the Holy Patronage practice slot: the P21 one, plus
## the warm-up commit. Practice ONLY: the validated packaged checkpoint or the
## deterministic replay of the opening, the route's cards and sealed months in
## memory (P21PatronageFixture), then the last genuine Seal saved through the
## ordinary codec, store and retry protocol. No fabricated opening, no offer
## injection and no bypass of the on-disk generation check.
const PatronageFixture := preload("res://app/p21_patronage_fixture.gd")

## Diagnostic: completed preparations that used the packaged checkpoint.
var patronage_checkpoint_uses := 0
## Diagnostic: milliseconds of the last preparation (in memory and the save).
var patronage_prepare_ms := -1


func _init(store: StoreScript, kind: RunKindScript, io: StorageIOScript = null) -> void:
	super(store, kind, io)


func prepare_patronage(expected_token: int) -> bool:
	if _busy or _phase != Phase.READY or _baseline == null or expected_token != get_seal_token():
		return false
	var kind: Variant = _kind
	if not PatronageFixture.has_route() or int(kind.fixed_serial) != PatronageFixture.SERIAL or _baseline.sealed_months() != 0:
		_errors.assign(["Holy Patronage has no verified route in this build."])
		return false
	var started := Time.get_ticks_msec()
	var prepared := PatronageFixture.prepare_fast(_baseline)
	if prepared.is_empty():
		_errors.assign(["Holy Patronage preparation could not be verified."])
		return false
	_busy = true
	_errors.clear()
	_pending_state = prepared["state"]
	_pending_outcome = prepared["outcome"]
	var committed := _save_pending()
	if committed and bool(prepared.get("checkpoint_used", false)):
		patronage_checkpoint_uses += 1
	patronage_prepare_ms = Time.get_ticks_msec() - started
	_busy = false
	return committed
