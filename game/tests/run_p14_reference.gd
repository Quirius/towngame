extends SceneTree
## Prints, from the real P14 functions, the lines of the independent Python
## reference tests/reference/p14_production_reference.py: Plank quotes
## (P14Market.plank_quote), the milling fixtures (P14Rules.mill_step), the
## Market upgrade tier costs (P14Rules.plank_cost_at and cost_at) and the
## Production challenge route sealed through the real P14 resolver. The last
## line is the SHA-256 of the lines before it.
const Rules := preload("res://domain/p14_rules.gd")
const PMarket := preload("res://domain/p14_market.gd")
const Town := preload("res://domain/p14_town.gd")
const Slot := preload("res://domain/p14_state.gd")
const Month := preload("res://domain/p14_month.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const KEPT := [25, 40, 60, 100]
const MOMENTA := [-120, -45, -8, -1, 0, 1, 7, 30, 120]
## The same literal as MILL_FIXTURES in the Python reference.
const MILL_FIXTURES := [
	["owner_28_24_8", 28, 24, 4, 0, 30, 0, 0, 0],
	["input_short", 5, 0, 4, 0, 30, 0, 0, 0],
	["room_short", 100, 20, 4, 26, 30, 0, 0, 0],
	["heating_short", 100, 0, 4, 0, 30, 3, 0, 0],
	["sick_two", 100, 0, 4, 0, 30, 0, 2, 0],
	["sick_covered", 100, 0, 4, 0, 30, 0, 2, 2],
	["at_reserve", 24, 24, 4, 0, 30, 0, 0, 0],
	["odd_units", 27, 20, 4, 0, 30, 0, 0, 0],
	["no_workers", 80, 0, 0, 0, 30, 0, 0, 0],
]


func _initialize() -> void:
	var lines := PackedStringArray()
	for season in SEASONS:
		for kept in KEPT:
			for m in MOMENTA:
				var q := PMarket.plank_quote(season, kept, m)
				lines.append("plank_quote %s kept=%d momentum=%d buy=%d sell=%d supply=%d demand=%d" % [season, kept, m, q["buy"], q["sell"],
					q["supply"], q["demand"]])
	var inputs := Town.p14_inputs()
	for f in MILL_FIXTURES:
		var available := {"planks": f[4], "wood": f[1]}
		var ledger := {"planks": {"produced": 0}, "wood": {}}
		var works := {"mill_cover": f[8], "mill_reserve": f[2], "mill_workers": f[3]}
		var block := Rules.mill_step(inputs, {"sawmill": 1}, works, {"sawmill": f[7]}, {"by_role": {"sawmill": f[8]}}, f[6], f[5], available, ledger)
		lines.append("mill %s made=%d wood=%d planks=%d used=%d reasons=%s" % [f[0], block["made"], available["wood"], available["planks"],
			block["workers_used"], ",".join(PackedStringArray(block["reasons"]))])
	for tier in 5:
		var planks := Rules.plank_cost_at(inputs, Rules.UPGRADE_KIND, tier)
		var cost := Rules.cost_at(inputs, Rules.UPGRADE_KIND, tier)
		lines.append("upgrade tier=%d planks_upfront=%d unit=%d coin_upfront=%d work_units=%d" % [tier, planks["upfront"], planks["unit"],
			cost["upfront"]["coin"], cost["work_units"]])
	var slot: Variant = Slot.open_p14("production", 0, 1, Legacy.empty_ranks())
	for i in Slot.PRODUCTION_MONTHS:
		var errors: Array[String] = []
		var plan: Variant = Month.open_plan(slot, errors)
		if i == 0:
			plan.apply_edits({Rules.COMMISSION_PREFIX + "kind": Rules.UPGRADE_KIND, Rules.COMMISSION_PREFIX + "workers": 3}, errors)
		if i == 1:
			plan.apply_edits({PMarket.choice_id("side"): "export", PMarket.choice_id("reserve"): 5}, errors)
		var step := Month.resolve(slot, plan.freeze())
		if not step.is_ok():
			printerr("FAIL: route month %d: %s" % [i + 1, step.get_errors()])
			quit(1)
			return
		var record: Dictionary = step.get_outcome()["record"]
		var progress := 0
		for res in [record["commission"]] + (record["projects"] as Array):
			if res.get("kind", "") == Rules.UPGRADE_KIND and res["status"] != Rules.STATUS_NONE:
				progress = res["progress_after"]
		slot = step.get_state()
		lines.append("route month=%d planks=%d wood=%d sold=%d progress=%d status=%s" % [i + 1, slot.town.works["planks"], slot.town.stocks["wood"],
			slot.objective["sold"], progress, slot.status])
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(0)
