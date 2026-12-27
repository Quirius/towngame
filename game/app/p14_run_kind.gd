extends "res://app/p13_run_kind.gd"
## P14 rules for the shared RunTransaction: the P14 slot openings, the P14
## plan, the exact P14 forecast and the Seal of P14Month. It is a P13 kind
## subclass only so the P11-P13 controller and transaction (runs, records,
## profile, finalization) drive it unchanged; nothing of the P4-P13
## simulation runs for a P14 slot.
##
## Construct with the P14 slot key ("normal" or "production") and, like
## P11-P13, set first_serial and the talents of the next run.
const P14MonthScript := preload("res://domain/p14_month.gd")
const P14Slot := preload("res://domain/p14_state.gd")

var p14_key: String = "normal"


func _init(key: String = "normal") -> void:
	super("normal")
	p14_key = key
	p13_key = "normal"
	p12_key = "normal"
	slot_key = "normal"
	profile = str(P14Slot.P14_PROFILES.get(key, "normal"))


func make_initial_state() -> Variant:
	return P14Slot.open_p14(p14_key, 0, first_serial, talents)


func make_run(token: int, run_serial: int) -> Variant:
	return P14Slot.open_p14(p14_key, token, run_serial, talents)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return P14MonthScript.open_plan(baseline, errors)


func month_modifiers_for(baseline: Variant, stances: Dictionary) -> Dictionary:
	return P14MonthScript.modifiers_for(baseline, stances)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P14MonthScript.project(baseline, plan)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P14MonthScript.resolve(baseline, plan)
