class_name P18Progression
extends RefCounted
## P18 Progression talents (owner-approved P18 scope, 2026-12-28). Pure and
## deterministic: no storage, no clock, no UI and no random draw.
##
## The fresh P18 profile keeps the four P11 talents with their P11 ranks,
## prices and effects (P11Legacy, unchanged) and adds three bounded
## Progression talents, ranks 0..MAX_RANK, bought one rank at a time for
## RANK_COSTS[rank - 1] LP (5, 10, 20: the P11 doubling). A run keeps the
## ranks it started with (snapshot in the slot's card block); a purchase
## applies to the next run. None of them adds score or Legacy Points.
##   pace     milestone spacing -PACE_PER_RANK resident per rank (never below
##            P18Cards.SPACING_MIN)
##   rerolls  +REROLLS_PER_RANK starting reroll per rank (P18Cards caps the
##            held rerolls at REROLL_HELD_MAX)
##   fortune  +FORTUNE_ADVANCED_PER_RANK / +FORTUNE_EXCEPTIONAL_PER_RANK
##            percentage points on the Advanced / Exceptional tier odds per
##            rank; a tier stays locked below its population gate and every
##            odd is capped (P18Cards.ODDS_CAP)
## Every value is PROVISIONAL.
const Legacy := preload("res://domain/p11_legacy.gd")
const Wire := preload("res://domain/p4_wire.gd")

const RULES_ID := "p18_progression_v1"
const TALENTS: Array[String] = ["pace", "rerolls", "fortune"]
const TALENT_LABELS := {"pace": "Swift counsel", "rerolls": "Second survey", "fortune": "Fortune's favour"}
const TALENT_TEXT := {
	"pace": "Milestone cards come 1 resident sooner per rank.",
	"rerolls": "+1 starting reroll per rank.",
	"fortune": "+2 pp Advanced and +1 pp Exceptional card odds per rank (gated, capped).",
}
const TALENT_ICONS := {"pace": "people", "rerolls": "research", "fortune": "coin"}
const MAX_RANK := 3
const RANK_COSTS := [5, 10, 20]
const PACE_PER_RANK := 1
const REROLLS_PER_RANK := 1
const FORTUNE_ADVANCED_PER_RANK := 2
const FORTUNE_EXCEPTIONAL_PER_RANK := 1


# --- Progression ranks ------------------------------------------------------------

static func ranks_schema() -> Dictionary:
	return {"fortune": "nat", "pace": "nat", "rerolls": "nat"}


static func empty_ranks() -> Dictionary:
	return {"fortune": 0, "pace": 0, "rerolls": 0}


## LP price of rank (1..MAX_RANK); -1 outside.
static func cost_of(rank: int) -> int:
	return RANK_COSTS[rank - 1] if rank >= 1 and rank <= MAX_RANK else -1


static func validate_ranks(ranks: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(ranks, ranks_schema(), "progression", errors)) == TYPE_NIL:
		return errors
	for talent in TALENTS:
		if int(ranks[talent]) > MAX_RANK:
			errors.append("progression.%s: above rank %d" % [talent, MAX_RANK])
	return errors


static func is_zero(ranks: Dictionary) -> bool:
	for talent in TALENTS:
		if ranks.get(talent, -1) != 0:
			return false
	return true


# --- The P18 profile: P11's four talents plus the three -----------------------------

static func profile_talents() -> Array[String]:
	var out: Array[String] = []
	for t in Legacy.TALENTS:
		out.append(str(t))
	out.append_array(TALENTS)
	return out


static func profile_ranks_schema() -> Dictionary:
	var schema := Legacy.ranks_schema()
	for t in TALENTS:
		schema[t] = "nat"
	return schema


static func empty_profile_ranks() -> Dictionary:
	var out := Legacy.empty_ranks()
	for t in TALENTS:
		out[t] = 0
	return out


static func is_progression(talent: String) -> bool:
	return TALENTS.has(talent)


static func max_rank_of(talent: String) -> int:
	if is_progression(talent):
		return MAX_RANK
	return Legacy.MAX_RANK if Legacy.TALENTS.has(talent) else -1


## LP price of rank of any P18 profile talent; -1 outside.
static func cost_for(talent: String, rank: int) -> int:
	if is_progression(talent):
		return cost_of(rank)
	return Legacy.cost_of(rank) if Legacy.TALENTS.has(talent) else -1


## [the four P11 ranks (the slot's legacy talents), the three Progression
## ranks (the slot's card-block snapshot)] of a P18 profile rank set.
static func split_profile_ranks(all: Dictionary) -> Array:
	var p11 := Legacy.empty_ranks()
	for t in Legacy.TALENTS:
		p11[t] = int(all.get(t, 0))
	var prog := empty_ranks()
	for t in TALENTS:
		prog[t] = int(all.get(t, 0))
	return [p11, prog]
