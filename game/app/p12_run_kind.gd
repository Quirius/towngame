extends "res://app/p11_run_kind.gd"
## P12 rules for the shared RunTransaction: the P12 slot openings, the P12
## plan, the exact P12 forecast and the Seal of P12Month. It is a P11 kind
## subclass only so the P11 controller and transaction (runs, records,
## profile, finalization) drive it unchanged; nothing of the P4-P11
## simulation runs for a P12 slot.
##
## Construct with the P12 slot key ("normal" or "harvest") and, like P11,
## set first_serial and the talents of the next run.
const Month := preload("res://domain/p12_month.gd")
const P12Slot := preload("res://domain/p12_state.gd")

var p12_key: String = "normal"


func _init(key: String = "normal") -> void:
	super("normal")
	p12_key = key
	slot_key = "normal"
	profile = str(P12Slot.SLOT_PROFILES.get(key, "normal"))


func make_initial_state() -> Variant:
	return P12Slot.open_p12(p12_key, 0, first_serial, talents)


func make_run(token: int, run_serial: int) -> Variant:
	return P12Slot.open_p12(p12_key, token, run_serial, talents)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return Month.open_plan(baseline, errors)


func month_modifiers_for(baseline: Variant, stances: Dictionary) -> Dictionary:
	return Month.modifiers_for(baseline, stances)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return Month.project(baseline, plan)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return Month.resolve(baseline, plan)
