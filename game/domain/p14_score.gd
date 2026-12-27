class_name P14Score
extends RefCounted
## P14 Chronicle rows: the P12 score is used unchanged (P12Score.step,
## estimate, validate_rows, RULES_ID p12_score_v2), so production never
## changes how a month scores: Sawmill places are not P12 job places, so they
## add no development, and a Market upgrade adds no milestone. A P14 row is the
## P13 row (its trade block counts Food, Stone and Wood; its "used" counts
## every trade unit, Planks included) with the eight P14 project kinds and one
## concise works block:
##   works {planks_bought, planks_sold, planks_made, wood_milled, plank_paid,
##          plank_earned, mill_workers, upgrades}
## P13Score.row cannot count a Sawmill or an upgrade, so it is called on the
## record without their project results and their counts are added after.
const P12Score := preload("res://domain/p12_score.gd")
const P13Score := preload("res://domain/p13_score.gd")
const P14R := preload("res://domain/p14_rules.gd")
const Market := preload("res://domain/p13_market.gd")

const RULES_ID := P12Score.RULES_ID
const MAX_ROWS := P12Score.MAX_ROWS
const TOTAL_MAX := P12Score.TOTAL_MAX


static func works_schema() -> Dictionary:
	return {"mill_workers": "nat", "plank_earned": "nat", "plank_paid": "nat", "planks_bought": "nat", "planks_made": "nat", "planks_sold": "nat",
		"upgrades": "nat", "wood_milled": "nat"}


static func row_schema() -> Dictionary:
	var schema := P13Score.row_schema()
	schema["projects_completed"] = P14R.buildings_schema()
	schema["projects_started"] = P14R.buildings_schema()
	schema["works"] = works_schema()
	return schema


static func rows_schema() -> Array:
	return [row_schema(), MAX_ROWS]


static func works_of(record: Dictionary) -> Dictionary:
	var works: Dictionary = record["works"]
	var p: Dictionary = works["planks"]
	var entry: Dictionary = works["plank_entry"]
	return {"mill_workers": works["mill"]["workers_used"], "plank_earned": entry["coin"] if entry["side"] == "export" else 0,
		"plank_paid": entry["coin"] if entry["side"] == "import" else 0, "planks_bought": p["market_bought"], "planks_made": p["produced"],
		"planks_sold": p["market_sold"], "upgrades": record["buildings_after"][P14R.UPGRADE_KIND], "wood_milled": record["ledger"]["wood"].get("milled", 0)}


## The P14 Chronicle row of a resolved month (P12Score.row's arguments).
static func row(record: Dictionary, facts: Dictionary, s: Dictionary, previous_total: int) -> Dictionary:
	var masked := record.duplicate()
	var projects := []
	var counts := {}
	for kind in P14R.NEW_KINDS:
		counts[kind] = {"cancelled": 0, "completed": 0, "started": 0}
	for result in record["projects"]:
		if P14R.NEW_KINDS.has(result["kind"]):
			if result["status"] == P14R.STATUS_COMPLETED:
				counts[result["kind"]]["completed"] += 1
			elif result["status"] == P14R.STATUS_CANCELLED:
				counts[result["kind"]]["cancelled"] += 1
		else:
			projects.append(result)
	masked["projects"] = projects
	var commission: Dictionary = record["commission"]
	if P14R.NEW_KINDS.has(commission["kind"]):
		if commission["new"] and commission["status"] not in [P14R.STATUS_NONE, P14R.STATUS_BLOCKED]:
			counts[commission["kind"]]["started"] += 1
		if commission["status"] == P14R.STATUS_COMPLETED:
			counts[commission["kind"]]["completed"] += 1
		masked["commission"] = {"kind": P14R.NO_KIND, "new": false, "status": P14R.STATUS_NONE}
	var out := P13Score.row(masked, facts, s, previous_total)
	for kind in P14R.NEW_KINDS:
		out["projects_completed"][kind] = counts[kind]["completed"]
		out["projects_started"][kind] = counts[kind]["started"]
		out["projects_cancelled"] = int(out["projects_cancelled"]) + int(counts[kind]["cancelled"])
	out["works"] = works_of(record)
	return out


## P12Score.validate_rows plus the trade capacity with Planks.
static func validate_rows(rows: Array, folded: Dictionary, block: Dictionary, total: int) -> Array[String]:
	var errors := P12Score.validate_rows(rows, folded, block, total)
	if not errors.is_empty():
		return errors
	for i in rows.size():
		var t: Dictionary = rows[i]["trade"]
		var w: Dictionary = rows[i]["works"]
		var units: int = int(w["planks_bought"]) + int(w["planks_sold"])
		for good in Market.GOODS:
			units += int(t["bought"][good]) + int(t["sold"][good])
		if units != int(t["used"]) or int(t["used"]) > int(t["capacity"]):
			errors.append("chronicle[%d]: trade does not fit its capacity" % i)
			return errors
		if int(w["planks_bought"]) > 0 and int(w["planks_sold"]) > 0:
			errors.append("chronicle[%d]: Planks bought and sold in one month" % i)
			return errors
	return errors
