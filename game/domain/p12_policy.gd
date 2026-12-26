class_name P12Policy
extends RefCounted
## P12 taxation (owner-approved P12 packet). The P9 families, stances,
## cooldown, top-up burden, rationing, immigration limit, expectations and
## transition shock are unchanged (P9Policy). P12 changes only:
##   Revenue. No flat Coin: taxes are earned by work at closing (P12Rules),
##     per 100 adults TAX_WORK_RATE for adults who actually work and
##     TAX_IDLE_RATE for healthy adults who do not; the sick pay nothing.
##   Persistent burden. High and Very high add TAX_BURDEN to the political
##     pressure target every month they are in force, even after people's
##     expectations have adapted (P9's grievance fades; this does not):
##       target = min(100, hardship target + P9 grievance + burden)
##     Unrest still moves toward the target by at most +10 / -6.
##   Very high also erodes Legitimacy by LEGITIMACY_EROSION (2) a month, so
##     it falls by 1 even in a fully supplied month.
##   Lasting need. In a month with unmet household food or heating, the
##     earlier consecutive hardship months (the P4 hardship streak entering
##     the month, reset by a fully met month) add
##       need = min(NEED_PRESSURE_MAX, NEED_STREAK_STEP x streak_before)
##     to the hardship target, so prolonged neglect is not absorbed by a
##     shrinking town; a fully supplied month adds nothing (no time or tax
##     dependence):
##       target = min(100, hardship target + need + P9 grievance + burden)
##   Lingering hardship (calibration 2). Unrest the town carries beyond its
##     tax burden and P9 grievance is remembered household hardship:
##       memory = max(0, Unrest before - burden - grievance)
##       linger = floor(memory x LINGER_PCT / 100)
##     and the lasting need becomes max(need, linger) in every month, so one
##     prosperous month does not wipe it: a supplied month's target is the
##     linger (Unrest falls by at most 6 and gently below about 15), and a
##     shortage soon after a recovery starts from it instead of from zero.
##     It is proportional (a small shortage leaves a small memory), never
##     time-based, adds nothing to a town whose Unrest comes only from its
##     tax stance, and is reported in the saved need_pressure field:
##       target = min(100, hardship target + max(need, linger) + grievance + burden)
## The overthrow risk is P7's: exactly 0 below Unrest 80, so a tax stance
## alone never forces an overthrow (High's target is 10, Very high's 20 plus
## any fresh shock). Shortages add their own P7 pressure on top; a burdened
## town in a famine reaches the danger band sooner. Values PROVISIONAL.
const Policy := preload("res://domain/p9_policy.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const P3 := preload("res://domain/p3_rules.gd")

const TAX_WORK_RATE := {"very_low": 8, "low": 14, "normal": 20, "high": 30, "very_high": 40}
const TAX_IDLE_RATE := {"very_low": 2, "low": 3, "normal": 5, "high": 7, "very_high": 9}
const TAX_BURDEN := {"very_low": 0, "low": 0, "normal": 0, "high": 10, "very_high": 20}
## Very high erodes 2 a month, so even a fully supplied month (+1) loses 1.
const LEGITIMACY_EROSION := {"very_low": 0, "low": 0, "normal": 0, "high": 0, "very_high": 2}
## Lasting need: +5 per earlier consecutive hardship month, at most +40.
const NEED_STREAK_STEP := 5
const NEED_PRESSURE_MAX := 40
## Lingering hardship: 60 % of the remembered hardship Unrest.
const LINGER_PCT := 60


## Lasting need pressure of a month record (0 when food and heating are met).
static func need_pressure(record: Dictionary) -> int:
	if int(record["needs"]["food"]["unmet"]) == 0 and int(record["needs"]["heating"]["unmet"]) == 0:
		return 0
	return mini(NEED_PRESSURE_MAX, NEED_STREAK_STEP * int(record["migration"]["hardship_streak_before"]))


## Lingering hardship of the values before a month (0 for Unrest that only
## the tax burden and the P9 grievance explain).
@warning_ignore("integer_division")
static func linger_pressure(before: Dictionary, burden: int, grievance: int) -> int:
	return maxi(0, int(before["unrest"]) - burden - grievance) * LINGER_PCT / 100


## The month's lasting need: the streak need or the lingering hardship.
static func lasting_need(before: Dictionary, record: Dictionary, burden: int, grievance: int) -> int:
	return maxi(need_pressure(record), linger_pressure(before, burden, grievance))


## The P12 simulation modifiers of a month: the crisis modifiers, the P9
## policy keys (coin_flow_delta 0), the talent keys and the tax rates.
static func modifiers(crisis_modifiers: Dictionary, stances: Dictionary, ranks: Dictionary, carry: Dictionary) -> Dictionary:
	var out := Policy.modifiers(crisis_modifiers, stances)
	out["coin_flow_delta"] = 0
	out.merge(Legacy.modifiers(ranks, carry))
	out["tax_work_rate"] = TAX_WORK_RATE[stances["taxation"]]
	out["tax_idle_rate"] = TAX_IDLE_RATE[stances["taxation"]]
	return out


## P7 political record plus the P12 pieces.
static func politics_schema() -> Dictionary:
	var schema := Politics.record_schema()
	schema["need_pressure"] = "nat"
	schema["policy_grievance"] = "nat"
	schema["tax_burden"] = "nat"
	schema["tax_erosion"] = "nat"
	return schema


## Political month without the roll (forecast and Seal share it).
## policy_record: P9Policy.transition() of the month; stance: its taxation.
static func project_politics(before: Dictionary, record: Dictionary, policy_record: Dictionary) -> Dictionary:
	var stance: String = policy_record["plan"]["taxation"]
	var burden: int = TAX_BURDEN[stance]
	var grievance: int = policy_record["grievance"]
	var need := lasting_need(before, record, burden, grievance)
	var month := Policy.project_politics(before, record, need + grievance + burden)
	var erosion: int = mini(int(LEGITIMACY_EROSION[stance]), int(month["legitimacy_after"]))
	if erosion > 0:
		month["legitimacy_after"] = int(month["legitimacy_after"]) - erosion
		month["risk_bp"] = Politics.risk_bp(month["unrest_after"], month["legitimacy_after"])
	month["need_pressure"] = need
	month["policy_grievance"] = grievance
	month["tax_burden"] = burden
	month["tax_erosion"] = erosion
	return month


## project_politics() plus the month's single roll (rng advanced once).
static func resolve_politics(before: Dictionary, record: Dictionary, policy_record: Dictionary, rng: Variant) -> Dictionary:
	var month := project_politics(before, record, policy_record)
	month["roll"] = Politics.draw_roll(rng)
	month["overthrown"] = int(month["roll"]) < int(month["risk_bp"])
	return month


## Pressure pieces for the player: actual hardship (P7 plus the lasting need,
## also shown apart as need), the fading P9 grievance, the persistent tax
## burden and the target.
static func breakdown(before: Dictionary, record: Dictionary, policy_record: Dictionary) -> Dictionary:
	var stance: String = policy_record["plan"]["taxation"]
	var burden: int = TAX_BURDEN[stance]
	var grievance: int = policy_record["grievance"]
	var need := lasting_need(before, record, burden, grievance)
	var hardship: int = mini(Politics.VALUE_MAX, int(Politics.project(before, record)["target"]) + need)
	return {
		"burden": burden, "erosion": LEGITIMACY_EROSION[stance], "grievance": grievance, "hardship_target": hardship, "need": need,
		"linger": linger_pressure(before, burden, grievance),
		"rationing": (policy_record["rationing"] as Dictionary).duplicate(), "target": mini(Politics.VALUE_MAX, hardship + grievance + burden),
		"taxation": (policy_record["taxation"] as Dictionary).duplicate(),
	}


## Coin a P12 month record would earn under stance (same workers).
@warning_ignore("integer_division")
static func tax_at(record: Dictionary, stance: String) -> int:
	var tax: Dictionary = record["tax"]
	return (int(tax["working"]) * int(TAX_WORK_RATE[stance]) + int(tax["resting"]) * int(TAX_IDLE_RATE[stance])) / 100


## P9Policy.effects of a P12 record with P12's Coin: the actual tax and what
## Normal would give from the same work.
static func effects(record: Dictionary, stances: Dictionary, inputs: Dictionary, crisis_modifiers: Dictionary) -> Dictionary:
	var out := Policy.effects(record, stances, inputs, crisis_modifiers)
	if out.is_empty():
		return out
	out["coin"] = record["tax"]["income"]
	out["coin_normal"] = tax_at(record, "normal")
	out["coin_background"] = record["tax"]["income"]
	out["working"] = record["tax"]["working"]
	out["resting"] = record["tax"]["resting"]
	out["sick"] = record["tax"]["sick"]
	out["burden"] = TAX_BURDEN[stances["taxation"]]
	out["erosion"] = LEGITIMACY_EROSION[stances["taxation"]]
	return out


## Plain effect of a stance for the Governance tab.
static func stance_effect(family: String, stance: String) -> String:
	if family != "taxation":
		return Policy.stance_effect(family, stance)
	var text := "%d Coin per 100 working adults, %d per 100 idle; household top-ups %d%%" % [TAX_WORK_RATE[stance], TAX_IDLE_RATE[stance],
		Policy.TOPUP_PCT[stance]]
	if int(TAX_BURDEN[stance]) > 0:
		text += "; lasting unrest +%d" % TAX_BURDEN[stance]
	if int(LEGITIMACY_EROSION[stance]) > 0:
		text += ", Legitimacy -%d a month" % LEGITIMACY_EROSION[stance]
	return text


## P9Policy.family_view with the P12 taxation effects.
static func family_view(family: String, committed: Dictionary, planned: Dictionary, eligible: Dictionary, index: int) -> Dictionary:
	var view := Policy.family_view(family, committed, planned, eligible, index)
	for option in view["options"]:
		option["effect"] = stance_effect(family, option["id"])
	return view
