extends "res://app/p15_run_kind.gd"
## P16 rules for the shared RunTransaction: the P16 slot openings (each run's
## fixed region included, so the opening generation that the transaction
## writes before anything is shown already holds the region), the P15 plan
## over the P16 town, the exact P16 forecast and the Seal of P16Month. It is
## a P15 kind subclass only so the P11-P15 controller and transaction (runs,
## records, profile, finalization) drive it unchanged; nothing of the P4-P15
## simulation runs for a P16 slot.
##
## Construct with the P16 slot key ("normal" or "geography") and, like
## P11-P15, set first_serial and the talents of the next run.
const P16MonthScript := preload("res://domain/p16_month.gd")
const P16Slot := preload("res://domain/p16_state.gd")

var p16_key: String = "normal"


func _init(key: String = "normal") -> void:
	super("normal")
	p16_key = key
	p15_key = "normal"
	p14_key = "normal"
	p13_key = "normal"
	p12_key = "normal"
	slot_key = "normal"
	profile = str(P16Slot.P16_PROFILES.get(key, "normal"))


func make_initial_state() -> Variant:
	return P16Slot.open_p16(p16_key, 0, first_serial, talents)


func make_run(token: int, run_serial: int) -> Variant:
	return P16Slot.open_p16(p16_key, token, run_serial, talents)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return P16MonthScript.open_plan(baseline, errors)


func month_modifiers_for(baseline: Variant, stances: Dictionary) -> Dictionary:
	return P16MonthScript.modifiers_for(baseline, stances)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P16MonthScript.project(baseline, plan)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P16MonthScript.resolve(baseline, plan)
