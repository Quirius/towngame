class_name P11State
extends "res://domain/p10_state.gd"
## One P11 slot: an unchanged P10 Normal slot (the nested P9 Normal
## settlement, its run, Chronicle and score; slot_key is always "normal") plus
## the run's Legacy facts:
##   profile      P11 slot and profile ("normal" or "challenge"; P11Legacy.PROFILES)
##   talents      the ranks this run started with (immutable snapshot)
##   carry        bonus fractions carried into the open month
##   carry_before bonus fractions carried into the last sealed month (zero at
##                an opening)
##   prepared     0, or the sealed months of the Legacy challenge's prepared
##                near-defeat start (its next Seal opens with the prepared plan)
## Preparedness is part of the fixed opening: the run's first stores hold
## P11Legacy.start_food(talents) more Food, once.
const Legacy := preload("res://domain/p11_legacy.gd")

var profile: String = "normal"
var talents: Dictionary = {}
var carry: Dictionary = {}
var carry_before: Dictionary = {}
var prepared: int = 0


## Fixed opening of run number run_serial of profile at slot generation token
## with the given talent ranks.
static func open_run(profile_key: String, token: int, run_serial: int, ranks: Dictionary) -> P11State:
	var state := P11State.new()
	state._copy_chronicle(P10State.begin("normal", token, run_serial))
	state.profile = profile_key
	state.talents = ranks.duplicate()
	state.carry = Legacy.zero_carry()
	state.carry_before = Legacy.zero_carry()
	state.prepared = 0
	state.town.stocks["food"] += Legacy.start_food(ranks)
	return state


## P11 slot around a decoded P10 slot (fields deep-copied).
static func from_chronicle(slot: P10State, profile_key: String, block: Dictionary) -> P11State:
	var state := P11State.new()
	state._copy_chronicle(slot)
	state.profile = profile_key
	state.talents = (block.talents as Dictionary).duplicate()
	state.carry = (block.carry as Dictionary).duplicate()
	state.carry_before = (block.carry_before as Dictionary).duplicate()
	state.prepared = block.prepared
	return state


func _copy_chronicle(other: P10State) -> void:
	_copy_from(other)
	slot_key = other.slot_key
	serial = other.serial
	started = other.started
	status = other.status
	total = other.total
	chronicle = other.chronicle.duplicate(true)
	folded = other.folded.duplicate(true)


func duplicate_state() -> P6State:
	var copy := P11State.new()
	copy._copy_chronicle(self)
	copy.profile = profile
	copy.talents = talents.duplicate()
	copy.carry = carry.duplicate()
	copy.carry_before = carry_before.duplicate()
	copy.prepared = prepared
	return copy


## The Legacy block saved with the slot (P11Legacy.block_schema()).
func legacy_block() -> Dictionary:
	return {"carry": carry.duplicate(), "carry_before": carry_before.duplicate(), "prepared": prepared, "talents": talents.duplicate()}


## The fixed opening facts include the Preparedness Food.
func opening_facts() -> Dictionary:
	var facts := super.opening_facts()
	facts.stocks["food"] += Legacy.start_food(talents)
	return facts


## True while the Legacy challenge waits for the Seal of its prepared plan.
func is_prepared_turn() -> bool:
	return prepared > 0 and not is_finished() and sealed_months() == prepared
