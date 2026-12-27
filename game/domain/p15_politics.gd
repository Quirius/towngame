class_name P15Politics
extends RefCounted
## P15 politics: P12Policy (P9 grievance, P12 tax burden and erosion, lasting
## need and lingering hardship, P7 steps and risk) plus the debt pressure of
## the month's closing treasury (P15Rules.debt_block, in record["treasury"]).
## Pure and deterministic; the only draw is the existing single political
## roll of an actual Seal, after the whole month is resolved.
##
##   target = min(100, hardship target + max(need, linger) + grievance
##                     + tax burden + debt pressure)
##   linger = floor(max(0, Unrest before - burden - grievance - debt) x 60 / 100)
## The month's debt pressure is left out of the remembered hardship, like the
## tax burden, so it does not compound while the debt lasts; once the closing
## is at or above zero the pressure is 0 and Unrest falls by the P7 steps
## (at most 6 a month), so trust never returns at once. Legitimacy then loses
## the P12 tax erosion and the debt erosion (each at most what is left).
## With no debt this is exactly P12Policy.project_politics (P14 parity) and
## the overthrow risk is still exactly 0 below Unrest 80.
const Tax := preload("res://domain/p12_policy.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Politics := preload("res://domain/p7_politics.gd")


## P12's political record plus the debt pieces.
static func politics_schema() -> Dictionary:
	var schema := Tax.politics_schema()
	schema["debt_erosion"] = "nat"
	schema["debt_months"] = "nat"
	schema["debt_pressure"] = "nat"
	return schema


## Political month without the roll (forecast and Seal share it).
static func project_politics(before: Dictionary, record: Dictionary, policy_record: Dictionary) -> Dictionary:
	var treasury: Dictionary = record["treasury"]
	var debt: int = treasury["pressure"]
	var stance: String = policy_record["plan"]["taxation"]
	var burden: int = Tax.TAX_BURDEN[stance]
	var grievance: int = policy_record["grievance"]
	var need := Tax.lasting_need(before, record, burden + debt, grievance)
	var month := Policy.project_politics(before, record, need + grievance + burden + debt)
	var erosion: int = mini(int(Tax.LEGITIMACY_EROSION[stance]), int(month["legitimacy_after"]))
	if erosion > 0:
		month["legitimacy_after"] = int(month["legitimacy_after"]) - erosion
	var debt_loss: int = mini(int(treasury["erosion"]), int(month["legitimacy_after"]))
	if debt_loss > 0:
		month["legitimacy_after"] = int(month["legitimacy_after"]) - debt_loss
	if erosion > 0 or debt_loss > 0:
		month["risk_bp"] = Politics.risk_bp(month["unrest_after"], month["legitimacy_after"])
	month["need_pressure"] = need
	month["policy_grievance"] = grievance
	month["tax_burden"] = burden
	month["tax_erosion"] = erosion
	month["debt_erosion"] = debt_loss
	month["debt_months"] = treasury["debt_months_after"]
	month["debt_pressure"] = debt
	return month


## project_politics() plus the month's single roll (rng advanced once).
static func resolve_politics(before: Dictionary, record: Dictionary, policy_record: Dictionary, rng: Variant) -> Dictionary:
	var month := project_politics(before, record, policy_record)
	month["roll"] = Politics.draw_roll(rng)
	month["overthrown"] = int(month["roll"]) < int(month["risk_bp"])
	return month


## P12Policy.breakdown plus the debt pieces (the target includes the debt).
static func breakdown(before: Dictionary, record: Dictionary, policy_record: Dictionary) -> Dictionary:
	var treasury: Dictionary = record["treasury"]
	var debt: int = treasury["pressure"]
	var stance: String = policy_record["plan"]["taxation"]
	var burden: int = Tax.TAX_BURDEN[stance]
	var grievance: int = policy_record["grievance"]
	var need := Tax.lasting_need(before, record, burden + debt, grievance)
	var hardship: int = mini(Politics.VALUE_MAX, int(Politics.project(before, record)["target"]) + need)
	return {
		"burden": burden, "erosion": Tax.LEGITIMACY_EROSION[stance], "grievance": grievance, "hardship_target": hardship, "need": need,
		"linger": Tax.linger_pressure(before, burden + debt, grievance), "debt": debt, "debt_depth": treasury["depth_pressure"],
		"debt_duration": treasury["duration_pressure"], "debt_erosion": treasury["erosion"], "debt_months": treasury["debt_months_after"],
		"rationing": (policy_record["rationing"] as Dictionary).duplicate(), "target": mini(Politics.VALUE_MAX, hardship + grievance + burden + debt),
		"taxation": (policy_record["taxation"] as Dictionary).duplicate(),
	}
