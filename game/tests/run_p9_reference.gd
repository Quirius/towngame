extends SceneTree
## Godot side of the P9 policy reference comparison (no storage, no UI).
## Prints, in the layout of tests/reference/p9_policies_reference.py, the
## need and ration table digests from real P4 month records under the policy
## modifiers, the Coin of each tax stance, the immigration limits against
## spare homes, the memory schedule digest from P9Policy.transition and the
## four documented Governance routes resolved by the P9 run kind.
##
##   godot --headless --path . --script res://tests/run_p9_reference.gd
##
## Exit code 0 when every month resolved; the comparison itself is done by
## scripts/verify_p9.ps1 against the Python output.

const Policy := preload("res://domain/p9_policy.gd")
const Crises := preload("res://domain/p8_crises.gd")
const Rules := preload("res://domain/p4_rules.gd")
const Town := preload("res://domain/p4_month_state.gd")
const Kind := preload("res://app/p9_run_kind.gd")
const P8Kind := preload("res://app/p8_run_kind.gd")
## Month (1-based) -> [taxation, rationing] changes ("" = unchanged); as the Python schedule.
const SCHEDULE := {1: ["high", ""], 4: ["very_high", "cautious"], 9: ["", "strict"], 13: ["normal", ""],
	16: ["very_low", "full"], 22: ["very_high", ""], 30: ["low", "cautious"], 36: ["normal", "full"]}

var _ok := true


func _initialize() -> void:
	var lines := PackedStringArray()
	_tables(lines)
	lines.append(_memory_schedule())
	_governance("unchanged", [], 24, lines)
	_governance("prepared", ["normal", "full", 5], 24, lines)
	_governance("stalled", ["very_low", "full", 4], 3, lines)
	_governance("alternative", ["high", "full", 6], 24, lines)
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(0 if _ok else 1)


func _stances(taxation: String, rationing: String, immigration: String) -> Dictionary:
	return {"immigration": immigration, "rationing": rationing, "taxation": taxation}


func _month(town: Variant, heating_pct: int, stances: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var plan := Rules.plan_from_choices(Rules.baseline_choices(town.assignments, town.projects), town.project_ids())
	var modifiers := Policy.modifiers(Crises.modifiers({"food_output_pct": 100, "heating_need_pct": heating_pct}, []), stances)
	var record := Rules.simulate(town.to_opening(), town.fixture_inputs, plan, errors, modifiers)
	if record.is_empty():
		printerr("reference: month failed %s" % [errors])
		_ok = false
	return record


func _tables(lines: PackedStringArray) -> void:
	var needs := PackedStringArray()
	var rations := PackedStringArray()
	for people in range(14, 135, 4):
		var town := Town.make_fixture()
		town.population = {"adults": people, "children": 0, "elderly": 0}
		town.housing_units = 40
		town.stocks.food = 1000
		town.stocks.wood = 1000
		for tax in Policy.STANCES.taxation:
			for heat in [0, 100, 200, 300]:
				var record := _month(town, heat, _stances(tax, "full", "controlled"))
				if record.is_empty():
					return
				needs.append("%d,%s,%d,%d,%d" % [people, tax, heat, record.needs.food.required, record.needs.heating.required])
			for ration in Policy.STANCES.rationing:
				var record := _month(town, 100, _stances(tax, ration, "controlled"))
				if record.is_empty():
					return
				rations.append("%d,%s,%s,%d" % [people, tax, ration, record.needs.food.supplied])
	var coin := PackedStringArray()
	for tax in Policy.STANCES.taxation:
		coin.append("%s:%d" % [tax, _month(Town.make_fixture(), 100, _stances(tax, "full", "controlled")).ledger.coin.background_applied])
	var immigration := PackedStringArray()
	for units in [10, 11, 12, 13]:
		var town := Town.make_fixture()
		town.housing_units = units
		town.stocks.stone = 0
		town.assignments.stone = 0
		for stance in Policy.STANCES.immigration:
			immigration.append("%d:%s:%d" % [units, stance, _month(town, 100, _stances("normal", "full", stance)).migration.immigrants])
	lines.append("need table " + "\n".join(needs).sha256_text())
	lines.append("ration table " + "\n".join(rations).sha256_text())
	lines.append("tax coin " + ",".join(coin))
	lines.append("immigration " + ",".join(immigration))


func _memory_schedule() -> String:
	var stances := _stances("normal", "full", "controlled")
	var memory := Policy.default_memory()
	var eligible := Policy.open_eligibility(0)
	var rows := PackedStringArray()
	for month in range(1, 41):
		var planned := stances.duplicate()
		var change: Array = SCHEDULE.get(month, ["", ""])
		if not (change[0] as String).is_empty():
			planned.taxation = change[0]
		if not (change[1] as String).is_empty():
			planned.rationing = change[1]
		var record := Policy.transition(stances, eligible, memory, planned, month)
		var parts := PackedStringArray()
		for family in ["taxation", "rationing"]:
			var entry: Dictionary = record[family]
			parts.append("%d/%d/%d/%d" % [entry.grievance, entry.gap, entry.shock, entry.expectation])
		rows.append("%d:%s" % [month, ";".join(parts)])
		memory = Policy.memory_after(record)
		eligible = record.eligible_after
		stances = planned
	return "memory schedule " + "\n".join(rows).sha256_text()


func _governance(name: String, plan: Array, months: int, lines: PackedStringArray) -> void:
	var kind := Kind.new("governance")
	var slot: Variant = kind.make_initial_state()
	var errors: Array[String] = []
	for month in range(1, months + 1):
		if slot.objective.status != "active":
			return
		var draft: Variant = kind.open_plan(slot, errors)
		if month == 1 and not plan.is_empty():
			if not draft.apply_edits({"assign_food": plan[2], "policy_rationing": plan[1], "policy_taxation": plan[0]}, errors):
				printerr("reference: %s plan rejected %s" % [name, errors])
				_ok = false
				return
		var step: Variant = kind.resolve(slot, draft.freeze())
		if not step.is_ok():
			printerr("reference: %s month failed %s" % [name, step.get_errors()])
			_ok = false
			return
		var record: Dictionary = step.get_outcome().record
		var effects := Policy.effects(record, draft.get_policies(), slot.town.fixture_inputs, P8Kind.month_modifiers(slot))
		slot = step.get_state()
		var politics: Dictionary = slot.politics
		lines.append("governance %s month=%d food=%d/%d/%d coin=%d grievance=%d+%d target=%d unrest=%d legitimacy=%d risk=%d roll=%d met=%d status=%s" % [
			name, month, record.needs.food.required, effects.food_cap, record.needs.food.supplied, slot.town.stocks.coin,
			slot.policy_record.taxation.grievance, slot.policy_record.rationing.grievance, politics.target, politics.unrest_after,
			politics.legitimacy_after, politics.risk_bp, politics.roll, slot.objective.met, slot.objective.status])
