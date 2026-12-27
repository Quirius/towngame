class_name P15Score
extends RefCounted
## P15 Chronicle rows: the P12 score is used unchanged (P12Score.step,
## estimate, validate_rows, RULES_ID p12_score_v2), so research never changes
## how a month scores: scholar places are not P12 job places, so a Scholar's
## Hall adds no development, a discovery or an institution adds no milestone,
## and Coin (positive or negative) is never scored. A P15 row is the P14 row
## with the twelve P15 project kinds, the signed treasury in its stocks and
## two concise blocks:
##   research {coin, commissioned, discovered, points, scholars}
##   treasury {closing, debt_months, erosion, opening, pressure}
## P14Score.row cannot count a P15 kind, so it is called on the record
## without their project results and their counts are added after.
const P12Score := preload("res://domain/p12_score.gd")
const P14Score := preload("res://domain/p14_score.gd")
const P15R := preload("res://domain/p15_rules.gd")

const RULES_ID := P12Score.RULES_ID
const MAX_ROWS := P12Score.MAX_ROWS
const TOTAL_MAX := P12Score.TOTAL_MAX


static func research_schema() -> Dictionary:
	return {"coin": "nat", "commissioned": "id", "discovered": "id", "points": "nat", "scholars": "nat"}


static func treasury_schema() -> Dictionary:
	return {"closing": "int", "debt_months": "nat", "erosion": "nat", "opening": "int", "pressure": "nat"}


static func row_schema() -> Dictionary:
	var schema := P14Score.row_schema()
	schema["projects_completed"] = P15R.buildings_schema()
	schema["projects_started"] = P15R.buildings_schema()
	schema["stocks_after"] = P15R.stocks_schema()
	schema["stocks_before"] = P15R.stocks_schema()
	schema["research"] = research_schema()
	schema["treasury"] = treasury_schema()
	return schema


static func rows_schema() -> Array:
	return [row_schema(), MAX_ROWS]


static func research_of(record: Dictionary) -> Dictionary:
	var research: Dictionary = record["research"]
	var work: Dictionary = research["work"]
	return {"coin": int(record["ledger"]["coin"]["research_upfront_paid"]) + int(record["ledger"]["coin"]["research_work_paid"]),
		"commissioned": research["commission"]["id"], "discovered": work["completed"], "points": work["points"], "scholars": work["effective"]}


static func treasury_of(record: Dictionary) -> Dictionary:
	var t: Dictionary = record["treasury"]
	return {"closing": t["closing"], "debt_months": t["debt_months_after"], "erosion": t["erosion"], "opening": t["opening"],
		"pressure": t["pressure"]}


## The P15 Chronicle row of a resolved month (P12Score.row's arguments).
static func row(record: Dictionary, facts: Dictionary, s: Dictionary, previous_total: int) -> Dictionary:
	var masked := record.duplicate()
	var projects := []
	var counts := {}
	for kind in P15R.NEW_KINDS:
		counts[kind] = {"cancelled": 0, "completed": 0, "started": 0}
	for result in record["projects"]:
		if P15R.NEW_KINDS.has(result["kind"]):
			if result["status"] == P15R.STATUS_COMPLETED:
				counts[result["kind"]]["completed"] += 1
			elif result["status"] == P15R.STATUS_CANCELLED:
				counts[result["kind"]]["cancelled"] += 1
		else:
			projects.append(result)
	masked["projects"] = projects
	var commission: Dictionary = record["commission"]
	if P15R.NEW_KINDS.has(commission["kind"]):
		if commission["new"] and commission["status"] not in [P15R.STATUS_NONE, P15R.STATUS_BLOCKED]:
			counts[commission["kind"]]["started"] += 1
		if commission["status"] == P15R.STATUS_COMPLETED:
			counts[commission["kind"]]["completed"] += 1
		masked["commission"] = {"kind": P15R.NO_KIND, "new": false, "status": P15R.STATUS_NONE}
	var out := P14Score.row(masked, facts, s, previous_total)
	for kind in P15R.NEW_KINDS:
		out["projects_completed"][kind] = counts[kind]["completed"]
		out["projects_started"][kind] = counts[kind]["started"]
		out["projects_cancelled"] = int(out["projects_cancelled"]) + int(counts[kind]["cancelled"])
	out["research"] = research_of(record)
	out["treasury"] = treasury_of(record)
	return out


## P14Score.validate_rows plus the treasury: each row's treasury is its signed
## Coin stocks, the debt duration counts consecutive indebted closings and
## pressure is only charged on an indebted closing.
static func validate_rows(rows: Array, folded: Dictionary, block: Dictionary, total: int) -> Array[String]:
	var errors := P14Score.validate_rows(rows, folded, block, total)
	if not errors.is_empty():
		return errors
	for i in rows.size():
		var t: Dictionary = rows[i]["treasury"]
		var closing: int = t["closing"]
		if closing != int(rows[i]["stocks_after"]["coin"]) or int(t["opening"]) != int(rows[i]["stocks_before"]["coin"]):
			errors.append("chronicle[%d]: the treasury does not match the Coin stocks" % i)
			return errors
		if (closing < 0) != (int(t["debt_months"]) > 0) or (closing >= 0 and (int(t["pressure"]) != 0 or int(t["erosion"]) != 0)) \
				or int(t["pressure"]) > P15R.DEBT_DEPTH_MAX + P15R.DEBT_DURATION_MAX:
			errors.append("chronicle[%d]: debt pressure does not fit the closing treasury" % i)
			return errors
		if i > 0 and closing < 0 and int(rows[i - 1]["treasury"]["closing"]) < 0 \
				and int(t["debt_months"]) != int(rows[i - 1]["treasury"]["debt_months"]) + 1:
			errors.append("chronicle[%d]: the debt duration does not follow the previous month" % i)
			return errors
	return errors
