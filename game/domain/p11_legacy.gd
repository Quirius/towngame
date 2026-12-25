class_name P11Legacy
extends RefCounted
## P11 Legacy rules (owner-approved P11 packet). Pure and deterministic: no
## storage, no clock, no UI and no random draw.
##
## Legacy Points (LP). An actual overthrow of a P11 Normal run (or of a Legacy
## challenge run in its own practice profile) awards exactly once
##   LP = floor(final score / LP_DIVISOR)
## of the run's final surviving score (P10 rule set p10_score_v1, unchanged).
## Zero is a valid, recorded award; there is no minimum. Abandoned runs, P10
## records and every other scenario award nothing.
##
## Talents. Four permanent ranked talents, ranks 0..MAX_RANK, bought one rank
## at a time between runs for RANK_COSTS[rank - 1] LP (5, 10, 20, 40, 80). No
## refund, respec or loadout. A run keeps the ranks it started with
## (immutable snapshot); a purchase applies to the next run.
##   food, wood, stone  +BONUS_BP_PER_RANK bp (1 %) per rank of the month's job
##                      output of that resource after the season and the
##                      crises (P4Rules.legacy_bonus): exact fixed point with
##                      the remainder carried per resource and run, so
##                      nothing is rounded away; zero output mints nothing;
##                      background flows and household use are never scaled.
##   preparedness       +FOOD_PER_RANK Food in the run's fixed opening only.
## The forecast shows the bonus with the current carry and changes nothing;
## only an actual Seal commits the new carry, once.
const Rules := preload("res://domain/p4_rules.gd")
const P3Rules := preload("res://domain/p3_rules.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const Wire := preload("res://domain/p4_wire.gd")

const RULES_ID := "p11_legacy_v1"
## P11 slots and profiles: the real Normal profile and the practice profile
## of the Legacy challenge.
const PROFILES := {"normal": "Normal", "challenge": "Legacy challenge"}
const TALENTS := ["food", "wood", "stone", "preparedness"]
const PRODUCTION_TALENTS := ["food", "stone", "wood"]
const TALENT_LABELS := {"food": "Bountiful fields", "wood": "Woodcraft", "stone": "Masonry", "preparedness": "Preparedness"}
const TALENT_ICONS := {"food": "food", "wood": "wood", "stone": "stone", "preparedness": "home"}
const MAX_RANK := 5
const RANK_COSTS := [5, 10, 20, 40, 80]
const BONUS_BP_PER_RANK := 100
const FOOD_PER_RANK := 5
const LP_DIVISOR := 100
const UNIT := Rules.LEGACY_UNIT


# --- Schemas ----------------------------------------------------------------------

static func ranks_schema() -> Dictionary:
	return {"food": "nat", "preparedness": "nat", "stone": "nat", "wood": "nat"}


static func carry_schema() -> Dictionary:
	return {"food": "nat", "stone": "nat", "wood": "nat"}


## Legacy part of a P11 slot: the run's talent snapshot, the carried bonus
## fractions entering the open month and entering the last sealed month, and
## prepared (0, or the sealed months of a Legacy challenge's prepared start).
static func block_schema() -> Dictionary:
	return {"carry": carry_schema(), "carry_before": carry_schema(), "prepared": "nat", "talents": ranks_schema()}


static func empty_ranks() -> Dictionary:
	return {"food": 0, "preparedness": 0, "stone": 0, "wood": 0}


static func zero_carry() -> Dictionary:
	return {"food": 0, "stone": 0, "wood": 0}


# --- Pure rules -------------------------------------------------------------------

@warning_ignore("integer_division")
static func award_lp(score: int) -> int:
	return maxi(0, score) / LP_DIVISOR


## LP price of rank (1..MAX_RANK); -1 outside.
static func cost_of(rank: int) -> int:
	return RANK_COSTS[rank - 1] if rank >= 1 and rank <= MAX_RANK else -1


static func bonus_bp(rank: int) -> int:
	return rank * BONUS_BP_PER_RANK


static func start_food(ranks: Dictionary) -> int:
	return int(ranks.get("preparedness", 0)) * FOOD_PER_RANK


static func validate_ranks(ranks: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(ranks, ranks_schema(), "talents", errors)) == TYPE_NIL:
		return errors
	for talent in TALENTS:
		if ranks[talent] > MAX_RANK:
			errors.append("talents.%s: above rank %d" % [talent, MAX_RANK])
	return errors


static func validate_carry(carry: Variant, path: String) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(carry, carry_schema(), path, errors)) == TYPE_NIL:
		return errors
	for r in PRODUCTION_TALENTS:
		if carry[r] >= UNIT:
			errors.append("%s.%s: not below %d" % [path, r, UNIT])
	return errors


static func is_zero_carry(carry: Dictionary) -> bool:
	return carry.get("food", -1) == 0 and carry.get("stone", -1) == 0 and carry.get("wood", -1) == 0


static func is_zero_ranks(ranks: Dictionary) -> bool:
	for talent in TALENTS:
		if ranks.get(talent, -1) != 0:
			return false
	return true


## The P4 Legacy modifier keys of a month (P4Rules.LEGACY_MODIFIER_KEYS minus
## the policy keys): bonus per rank and the carry entering the month.
static func modifiers(ranks: Dictionary, carry: Dictionary) -> Dictionary:
	var out := {}
	for r in PRODUCTION_TALENTS:
		out[r + "_bonus_bp"] = bonus_bp(int(ranks[r]))
		out[r + "_carry"] = int(carry[r])
	return out


## The month's job output per produced resource (record.workforce.output by
## job), the base of the bonus.
static func base_output(record: Dictionary) -> Dictionary:
	var out := zero_carry()
	var made: Dictionary = record.workforce.output
	for job in P3Rules.JOB_IDS:
		var r: String = P3Rules.JOB_RESOURCES[job]
		if out.has(r):
			out[r] += int(made[job])
	return out


## {resource: {base, bonus, carry_before, carry_after}} of a resolved or
## forecast month record with the run's ranks and the carry entering it;
## {} when a value is out of range.
static func month_bonus(record: Dictionary, ranks: Dictionary, carry: Dictionary) -> Dictionary:
	if record.is_empty():
		return {}
	var base := base_output(record)
	var out := {}
	for r in PRODUCTION_TALENTS:
		var step := Rules.legacy_bonus(base[r], bonus_bp(int(ranks[r])), int(carry[r]))
		if step.is_empty():
			return {}
		out[r] = {"base": base[r], "bonus": step[0], "carry_after": step[1], "carry_before": int(carry[r])}
	return out


## The carry after a month (what an actual Seal commits); {} out of range.
static func carry_after(record: Dictionary, ranks: Dictionary, carry: Dictionary) -> Dictionary:
	var month := month_bonus(record, ranks, carry)
	if month.is_empty():
		return {}
	var out := {}
	for r in PRODUCTION_TALENTS:
		out[r] = month[r].carry_after
	return out


## Problems of a slot's Legacy block (empty = consistent). profile: P11 slot
## key; sealed: months sealed in the run.
static func block_errors(block: Dictionary, profile: String, sealed: int) -> Array[String]:
	var errors := validate_ranks(block.talents)
	errors.append_array(validate_carry(block.carry, "carry"))
	errors.append_array(validate_carry(block.carry_before, "carry_before"))
	if not errors.is_empty():
		return errors
	for r in PRODUCTION_TALENTS:
		# The ranks hold for the whole run: a resource without a rank never
		# carries a fraction.
		if block.talents[r] == 0 and (block.carry[r] != 0 or block.carry_before[r] != 0):
			errors.append("legacy: %s carries a bonus without a talent rank" % r)
			return errors
	if sealed == 0 and (not is_zero_carry(block.carry) or not is_zero_carry(block.carry_before)):
		errors.append("legacy: a run opens with no carried bonus")
	elif block.prepared > 0 and (profile != "challenge" or not is_zero_ranks(block.talents) or sealed < block.prepared):
		errors.append("legacy: a prepared start belongs to the Legacy challenge, without talents")
	elif block.prepared == 0 and sealed == 1 and not is_zero_carry(block.carry_before):
		errors.append("legacy: the first month starts with no carried bonus")
	return errors
