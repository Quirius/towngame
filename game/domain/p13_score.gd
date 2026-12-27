class_name P13Score
extends RefCounted
## P13 Chronicle rows: the P12 score is used unchanged (P12Score.step,
## estimate, validate_rows, RULES_ID p12_score_v2), so trade never changes
## how a month scores. A P13 row is the P12 row with the six P13 project
## kinds and one concise trade block:
##   trade {bought {food, stone, wood}, sold {...}, paid, earned, capacity,
##          used}
## P12Score.row cannot count a Market, so it is called on the record without
## the Market's project results and the Market counts are added afterwards.
const P12Score := preload("res://domain/p12_score.gd")
const P13R := preload("res://domain/p13_rules.gd")
const Market := preload("res://domain/p13_market.gd")

const RULES_ID := P12Score.RULES_ID
const MAX_ROWS := P12Score.MAX_ROWS
const TOTAL_MAX := P12Score.TOTAL_MAX


static func trade_schema() -> Dictionary:
	return {"bought": {"food": "nat", "stone": "nat", "wood": "nat"}, "capacity": "nat", "earned": "nat", "paid": "nat",
		"sold": {"food": "nat", "stone": "nat", "wood": "nat"}, "used": "nat"}


static func row_schema() -> Dictionary:
	var schema := P12Score.row_schema()
	schema["projects_completed"] = P13R.buildings_schema()
	schema["projects_started"] = P13R.buildings_schema()
	schema["trade"] = trade_schema()
	return schema


static func rows_schema() -> Array:
	return [row_schema(), MAX_ROWS]


static func trade_of(record: Dictionary) -> Dictionary:
	var market: Dictionary = record["market"]
	return {"bought": (market["bought"] as Dictionary).duplicate(), "capacity": market["capacity"], "earned": market["earned"],
		"paid": market["paid"], "sold": (market["sold"] as Dictionary).duplicate(), "used": market["used"]}


## The P13 Chronicle row of a resolved month (P12Score.row's arguments).
static func row(record: Dictionary, facts: Dictionary, s: Dictionary, previous_total: int) -> Dictionary:
	var masked := record.duplicate()
	var projects := []
	var cancelled := 0
	var completed := 0
	for result in record["projects"]:
		if result["kind"] == P13R.MARKET_KIND:
			if result["status"] == P13R.STATUS_COMPLETED:
				completed += 1
			elif result["status"] == P13R.STATUS_CANCELLED:
				cancelled += 1
		else:
			projects.append(result)
	masked["projects"] = projects
	var commission: Dictionary = record["commission"]
	var started := 0
	if commission["kind"] == P13R.MARKET_KIND:
		if commission["new"] and commission["status"] not in [P13R.STATUS_NONE, P13R.STATUS_BLOCKED]:
			started += 1
		if commission["status"] == P13R.STATUS_COMPLETED:
			completed += 1
		masked["commission"] = {"kind": P13R.NO_KIND, "new": false, "status": P13R.STATUS_NONE}
	var out := P12Score.row(masked, facts, s, previous_total)
	out["projects_completed"]["market"] = completed
	out["projects_started"]["market"] = started
	out["projects_cancelled"] = int(out["projects_cancelled"]) + cancelled
	out["trade"] = trade_of(record)
	return out


static func validate_rows(rows: Array, folded: Dictionary, block: Dictionary, total: int) -> Array[String]:
	var errors := P12Score.validate_rows(rows, folded, block, total)
	if not errors.is_empty():
		return errors
	for i in rows.size():
		var t: Dictionary = rows[i]["trade"]
		var units := 0
		for good in Market.GOODS:
			units += int(t["bought"][good]) + int(t["sold"][good])
		if units != int(t["used"]) or int(t["used"]) > int(t["capacity"]):
			errors.append("chronicle[%d]: trade does not fit its capacity" % i)
			return errors
	return errors
