extends SceneTree
## Godot side of the P8 crisis reference comparison (no storage, no UI).
## Prints, in the layout of tests/reference/p8_crises_reference.py, the
## chance, severity and duration table digests, the first draws of the fixed
## event stream, the Compound crisis March figures of both documented plans
## and both Compound crisis routes resolved by the P8 run kind on the real P4
## months.
##
##   godot --headless --path . --script res://tests/run_p8_reference.gd
##
## Exit code 0 when both routes resolved; the comparison itself is done by
## scripts/verify_p8.ps1 against the Python output.

const Crises := preload("res://domain/p8_crises.gd")
const Kind := preload("res://app/p8_run_kind.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const PREPARED := {"assign_food": 18, "assign_stone": 0, "assign_wood": 6}
const SEASONS := ["spring", "summer", "autumn", "winter"]


func _initialize() -> void:
	var chances := PackedStringArray()
	var severities := PackedStringArray()
	var durations := PackedStringArray()
	for p in 241:
		for kind in Crises.KINDS:
			for season in SEASONS:
				for vulnerability in [0, 25, 50]:
					chances.append("%d,%s,%s,%d,%d" % [p, kind, season, vulnerability, Crises.chance_bp(kind, p, season, vulnerability)])
		severities.append("%d,%d,%d" % [p, Crises.severe_bp(p), Crises.extreme_bp(p)])
		for kind in Crises.KINDS:
			var span := Crises.duration_range(kind, p)
			durations.append("%d,%s,%d,%d" % [p, kind, span[0], span[1]])
	var events := RngScript.from_seed(Crises.EVENT_SEED, Crises.EVENT_STREAM)
	var rolls := PackedStringArray()
	for i in 27:
		rolls.append(str(events.next_int_range(0, Crises.ROLL_MAX)))
	var lines := PackedStringArray([
		"chance table " + "\n".join(chances).sha256_text(),
		"severity table " + "\n".join(severities).sha256_text(),
		"duration table " + "\n".join(durations).sha256_text(),
		"event rolls " + ",".join(rolls),
	])
	var ok := _march("prepared", PREPARED, lines) and _march("unchanged", {}, lines)
	ok = ok and _route("prepared", PREPARED, lines) and _route("unchanged", {}, lines)
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(0 if ok else 1)


## The real P4 record of the Compound crisis March for a plan.
func _march(name: String, edits: Dictionary, lines: PackedStringArray) -> bool:
	var kind := Kind.new("compound")
	var slot: Variant = kind.make_initial_state()
	var errors: Array[String] = []
	var plan: Variant = kind.open_plan(slot, errors)
	if not edits.is_empty() and not plan.apply_edits(edits, errors):
		printerr("reference: %s plan rejected %s" % [name, errors])
		return false
	var record: Dictionary = kind.project(slot, plan.freeze()).get_record()
	var effects := Crises.effects(record, Kind.month_modifiers(slot), slot.town.fixture_inputs)
	if effects.is_empty():
		return false
	var absent := {}
	for role in effects.roles:
		absent[role.id] = role.absent
	lines.append("compound march %s absent=%d food:%d,stone:%d,wood:%d,idle:%d food=%d wood=%d stone=%d" % [
		name, effects.absent, absent.food, absent.stone, absent.wood, absent.idle,
		record.workforce.output.food, record.workforce.output.wood, record.workforce.output.stone])
	return true


func _route(name: String, first: Dictionary, lines: PackedStringArray) -> bool:
	var kind := Kind.new("compound")
	var slot: Variant = kind.make_initial_state()
	var errors: Array[String] = []
	for i in 24:
		if slot.objective.status != "active":
			return true
		var plan: Variant = kind.open_plan(slot, errors)
		if i == 0 and not first.is_empty() and not plan.apply_edits(first, errors):
			printerr("reference: %s plan rejected %s" % [name, errors])
			return false
		var step: Variant = kind.resolve(slot, plan.freeze())
		if not step.is_ok():
			printerr("reference: %s month failed %s" % [name, step.get_errors()])
			return false
		slot = step.get_state()
		var month: Dictionary = slot.politics
		lines.append("%s month=%d unrest=%d legitimacy=%d risk=%d roll=%d overthrown=%s met=%d status=%s" % [
			name, i + 1, month.unrest_after, month.legitimacy_after, month.risk_bp, month.roll,
			"true" if month.overthrown else "false", slot.objective.met, slot.objective.status])
	return slot.objective.status != "active"
