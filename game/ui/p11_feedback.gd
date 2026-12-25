extends RefCounted
## Player-facing P11 Legacy text: balances, talents, prices, disabled reasons,
## the talent bonus of a month and the award of an ended run. Report style,
## exact numbers, no raw data.
const Legacy := preload("res://domain/p11_legacy.gd")
const ChronicleFeedback := preload("res://ui/p10_feedback.gd")

const RESOURCE_NAMES := {"food": "Food", "stone": "Stone", "wood": "Wood"}


static func lp(value: int) -> String:
	return "%s LP" % ChronicleFeedback.number(value)


static func is_production(talent: String) -> bool:
	return Legacy.PRODUCTION_TALENTS.has(talent)


## What rank of talent gives ("+2% Food from work every month").
@warning_ignore("integer_division")
static func effect(talent: String, rank: int) -> String:
	if is_production(talent):
		return "+%d%% %s from work every month" % [rank * Legacy.BONUS_BP_PER_RANK / 100, RESOURCE_NAMES[talent]]
	return "+%d Food when a settlement starts" % (rank * Legacy.FOOD_PER_RANK)


static func rank_line(rank: int) -> String:
	return "Rank %d of %d" % [rank, Legacy.MAX_RANK]


## Current and next benefit with the exact price.
static func benefit_line(talent: String, rank: int) -> String:
	var now := "Now: " + (effect(talent, rank) if rank > 0 else "nothing yet") + "."
	if rank >= Legacy.MAX_RANK:
		return now + " Highest rank reached."
	return now + " Next rank: %s for %s." % [effect(talent, rank + 1), lp(Legacy.cost_of(rank + 1))]


static func buy_text(rank: int) -> String:
	if rank >= Legacy.MAX_RANK:
		return "Highest rank"
	return "Buy rank %d · %s" % [rank + 1, lp(Legacy.cost_of(rank + 1))]


## The talents of a run in one line.
static func ranks_line(ranks: Dictionary) -> String:
	if ranks.is_empty() or Legacy.is_zero_ranks(ranks):
		return "No talents in this run."
	var parts := PackedStringArray()
	for talent in Legacy.TALENTS:
		var rank: int = ranks.get(talent, 0)
		if rank > 0:
			parts.append("%s %d (%s)" % [Legacy.TALENT_LABELS[talent], rank, effect(talent, rank)])
	return "Talents of this run: " + ", ".join(parts) + "."


## "0.36" of a carried fraction in 1/10000 of a unit.
@warning_ignore("integer_division")
static func fraction(units: int) -> String:
	return "0.%02d" % (units * 100 / Legacy.UNIT)


## The talent bonus of a month (P11Legacy.month_bonus); "" without ranks.
static func bonus_line(bonus: Dictionary, ranks: Dictionary, sealed: bool) -> String:
	if bonus.is_empty() or ranks.is_empty():
		return ""
	var parts := PackedStringArray()
	for r in ["food", "wood", "stone"]:
		if int(ranks.get(r, 0)) == 0:
			continue
		var month: Dictionary = bonus[r]
		parts.append("%s +%d (%s carried to next month)" % [RESOURCE_NAMES[r], month.bonus, fraction(month.carry_after)])
	if parts.is_empty():
		return ""
	return ("Talent bonus last month: " if sealed else "Talent bonus if sealed: ") + ", ".join(parts) + \
		". Only work output counts; fractions are kept, never rounded away."


static func profile_name(profile: String) -> String:
	return "Legacy challenge · practice profile" if profile == "challenge" else "Legacy"


## The end-of-run award line.
static func award_line(profile: String, award: Dictionary, preview: int, final_state: String, balance: int) -> String:
	var practice := profile == "challenge"
	if final_state == "saved" and not award.is_empty():
		var text := "Final score %s earned %s once" % [ChronicleFeedback.number(award.score), lp(award.lp)]
		if practice:
			return text + " in the practice profile (balance %s). Real Legacy is never changed by the challenge." % lp(balance)
		return text + " (balance %s). Spend it on talents before your next settlement." % lp(balance)
	if final_state == "pending":
		return "The final score is saved, but its %s are not saved yet. Save them again before the next settlement." % lp(maxi(0, preview))
	return ""


## Status of a profile's settlement on the Legacy screen.
static func slot_line(profile: String, status: String, final_state: String) -> String:
	var name := "The Legacy challenge" if profile == "challenge" else "Your Normal settlement"
	match status:
		"none":
			return "%s has not started yet. Talents you buy now apply from its first month." % name
		"active":
			return "%s is running. Talents are bought between settlements; the current one keeps the talents it started with." % name
		"ended":
			if final_state == "saved":
				return "%s has ended and its Legacy Points are saved. Buy talents, then start the next settlement." % name
			return "%s has ended, but its Legacy Points are not saved yet." % name
	return "%s cannot be read right now." % name


static func rules_line() -> String:
	return "An overthrow earns floor(final score / 100) Legacy Points, once. Abandoning earns nothing. Each talent has five ranks for 5, 10, 20, 40 and 80 LP; ranks are permanent (no refund or respec) and apply automatically to every later settlement."
