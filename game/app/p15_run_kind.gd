extends "res://app/p14_run_kind.gd"
## P15 rules for the shared RunTransaction: the P15 slot openings, the P15
## plan, the exact P15 forecast and the Seal of P15Month. It is a P14 kind
## subclass only so the P11-P14 controller and transaction (runs, records,
## profile, finalization) drive it unchanged; nothing of the P4-P14
## simulation runs for a P15 slot.
##
## Construct with the P15 slot key ("normal" or "research") and, like
## P11-P14, set first_serial and the talents of the next run.
const P15MonthScript := preload("res://domain/p15_month.gd")
const P15Slot := preload("res://domain/p15_state.gd")

var p15_key: String = "normal"


func _init(key: String = "normal") -> void:
	super("normal")
	p15_key = key
	p14_key = "normal"
	p13_key = "normal"
	p12_key = "normal"
	slot_key = "normal"
	profile = str(P15Slot.P15_PROFILES.get(key, "normal"))


func make_initial_state() -> Variant:
	return P15Slot.open_p15(p15_key, 0, first_serial, talents)


func make_run(token: int, run_serial: int) -> Variant:
	return P15Slot.open_p15(p15_key, token, run_serial, talents)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return P15MonthScript.open_plan(baseline, errors)


func month_modifiers_for(baseline: Variant, stances: Dictionary) -> Dictionary:
	return P15MonthScript.modifiers_for(baseline, stances)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P15MonthScript.project(baseline, plan)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P15MonthScript.resolve(baseline, plan)
