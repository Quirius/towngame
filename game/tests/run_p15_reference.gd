extends SceneTree
## Prints, from the real P15 functions, the lines of the independent Python
## reference tests/reference/p15_research_reference.py: the debt pressure of a
## closing (P15Rules.debt_block), the Infirmary relief (P15Rules.infirmary_step),
## the month's research work and Coin (P15Rules.research_step) and the
## Research challenge route sealed through the real P15 resolver. The last
## line is the SHA-256 of the lines before it.
const Rules := preload("res://domain/p15_rules.gd")
const Town := preload("res://domain/p15_town.gd")
const Slot := preload("res://domain/p15_state.gd")
const Month := preload("res://domain/p15_month.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

## The same literals as the Python reference.
const CLOSINGS := [-500, -97, -49, -25, -9, -8, -2, -1, 0, 3]
const BEFORE := [0, 1, 2, 4, 5, 10, 11, 20]
const WORKFORCES := [[40, 0], [0, 0], [12, 30], [3, 1]]


func _initialize() -> void:
	var lines := PackedStringArray()
	var failed := false
	for closing in CLOSINGS:
		for before in BEFORE:
			for wf in WORKFORCES:
				var b := Rules.debt_block(0, closing, before, wf[0], wf[1], 0, 0)
				lines.append("debt closing=%d before=%d working=%d resting=%d tax=%d pct=%d depth=%d duration=%d erosion=%d months=%d pressure=%d" % [
					closing, before, wf[0], wf[1], b["normal_tax"], b["depth_pct"], b["depth_pressure"], b["duration_pressure"], b["erosion"],
					b["debt_months_after"], b["pressure"]])
	var inputs := Town.p15_inputs()
	for count in 5:
		for sick in 13:
			var step := Rules.infirmary_step(inputs, {Rules.INFIRMARY_KIND: count}, sick)
			lines.append("infirmary n=%d sick=%d after=%d relief=%d" % [count, sick, step["after"], step["relief"]])
	var slot: Variant = Slot.open_p15("research", 0, 1, Legacy.empty_ranks())
	var ids: Array[String] = Rules.DISCOVERY_IDS.duplicate()
	ids.sort()
	for id in ids:
		var work: int = inputs["research"]["discoveries"][id]["work"]
		for before in [0, 3, work - 1]:
			for effective in [0, 1, 2, 6, 12]:
				var opening: Dictionary = slot.town.to_opening()
				opening["research"]["discoveries"][id] = {"done": 0, "funded": true, "progress": before}
				var available := {"coin": 0}
				var ledger := {"coin": {}}
				var plan := {"commission": Rules.NO_DISCOVERY, "focus": id, "scholars": effective}
				var w := Rules.research_step(opening, inputs, plan, effective, 0, 0, available, ledger)
				lines.append("research id=%s before=%d effective=%d capacity=%d points=%d lost=%d cost=%d completed=%s" % [id, before, effective,
					w["capacity"], w["points"], w["lost"], w["cost"], "yes" if w["completed"] != Rules.NO_DISCOVERY else "no"])
	var route := [{Rules.RESEARCH_COMMISSION_ID: "granaries", Rules.RESEARCH_FOCUS_ID: "granaries"}, {}, {},
		{Rules.SCHOLARS_ID: 2, Rules.COMMISSION_PREFIX + "kind": Rules.GRANARY_UPGRADE_KIND, Rules.COMMISSION_PREFIX + "workers": 4}]
	for i in route.size():
		var errors: Array[String] = []
		var plan: Variant = Month.open_plan(slot, errors)
		if plan == null or (not route[i].is_empty() and not plan.apply_edits(route[i], errors)):
			printerr("FAIL: route month %d plan: %s" % [i + 1, errors])
			failed = true
			break
		var step := Month.resolve(slot, plan.freeze())
		if not step.is_ok():
			printerr("FAIL: route month %d: %s" % [i + 1, step.get_errors()])
			failed = true
			break
		var r: Dictionary = step.get_outcome()["record"]
		slot = step.get_state()
		var c: Dictionary = r["ledger"]["coin"]
		lines.append("route month=%d coin=%d stone=%d tax=%d upfront=%d research=%d points=%d debt_months=%d pressure=%d erosion=%d status=%s" % [
			i + 1, slot.town.stocks["coin"], slot.town.stocks["stone"], c["tax_income"], int(c["research_upfront_paid"]) + int(c["project_upfront_paid"]),
			c["research_work_paid"], r["research"]["work"]["points"], r["treasury"]["debt_months_after"], r["treasury"]["pressure"],
			r["treasury"]["erosion"], slot.status])
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(1 if failed else 0)
