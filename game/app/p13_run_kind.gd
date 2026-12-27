extends "res://app/p12_run_kind.gd"
## P13 rules for the shared RunTransaction: the P13 slot openings, the P13
## plan, the exact P13 forecast and the Seal of P13Month. It is a P12 kind
## subclass only so the P11/P12 controller and transaction (runs, records,
## profile, finalization) drive it unchanged; nothing of the P4-P12
## simulation runs for a P13 slot.
##
## Construct with the P13 slot key ("normal" or "trade") and, like P11/P12,
## set first_serial and the talents of the next run.
const P13MonthScript := preload("res://domain/p13_month.gd")
const P13Slot := preload("res://domain/p13_state.gd")

var p13_key: String = "normal"


func _init(key: String = "normal") -> void:
	super("normal")
	p13_key = key
	p12_key = "normal"
	slot_key = "normal"
	profile = str(P13Slot.P13_PROFILES.get(key, "normal"))


func make_initial_state() -> Variant:
	return P13Slot.open_p13(p13_key, 0, first_serial, talents)


func make_run(token: int, run_serial: int) -> Variant:
	return P13Slot.open_p13(p13_key, token, run_serial, talents)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return P13MonthScript.open_plan(baseline, errors)


func month_modifiers_for(baseline: Variant, stances: Dictionary) -> Dictionary:
	return P13MonthScript.modifiers_for(baseline, stances)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P13MonthScript.project(baseline, plan)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P13MonthScript.resolve(baseline, plan)
