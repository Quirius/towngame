extends SceneTree
## Godot side of the P11 Legacy reference comparison (no UI). Prints, in the
## layout of tests/reference/p11_legacy_reference.py:
##   * the bonus table from P4Rules.legacy_bonus;
##   * the 36-month carry chain resolved by the real P4 simulation
##     (P4Rules.simulate with the exact Legacy modifier keys) on the P4 fixture,
##     reading each month's job output and ledger production;
##   * the award table from P11Legacy.award_lp;
##   * the scripted ledger through a real P11Profile in a throwaway directory
##     (user://p11_reference, removed afterwards);
##   * the Legacy challenge path: the prepared start and the Seal of its plan
##     through the P11 run kind, the award, Preparedness 1 and the next opening.
##
##   godot --headless --path . --script res://tests/run_p11_reference.gd
##
## Exit code 0 when everything resolved; the comparison itself is done by
## scripts/verify_p11.ps1 against the Python output.

const Rules := preload("res://domain/p4_rules.gd")
const P4State := preload("res://domain/p4_month_state.gd")
const P4Plan := preload("res://domain/p4_plan.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Profile := preload("res://app/p11_profile.gd")
const LegacySlot := preload("res://domain/p11_state.gd")
const Challenge := preload("res://app/p11_legacy_challenge.gd")
const Replay := preload("res://app/p11_replay_diagnostic.gd")
const RecordBook := preload("res://app/p10_record_book.gd")
const ROOT := "user://p11_reference"
const NEUTRAL := {"absent_pct": 0, "coin_flow_delta": 0, "food_crisis_pct": 100, "food_output_pct": 100, "heating_need_pct": 100,
	"immigration_pct": 100, "ration_pct": 100, "topup_pct": 100, "wood_output_pct": 100}
const CHAIN_RANKS := {"food": 3, "preparedness": 0, "stone": 5, "wood": 1}
const LEDGER_SCRIPT := [
	["award", 1, 4066], ["award", 1, 4066], ["buy", "preparedness", 0], ["buy", "food", 0], ["buy", "food", 0],
	["buy", "food", 0], ["buy", "food", 0], ["stale", "wood", 0], ["buy", "stone", 0], ["award", 2, 99],
	["award", 3, 15500], ["buy", "stone", 0], ["buy", "stone", 0], ["buy", "stone", 0], ["buy", "stone", 0],
	["buy", "stone", 0], ["buy", "stone", 0],
]

var _ok := true


func _initialize() -> void:
	_remove_tree(ROOT)
	var lines := PackedStringArray()
	lines.append(_table())
	lines.append_array(_chain())
	for score in [0, 1, 99, 100, 101, 199, 200, 4066, 4099, 4100, 99999, 1000000000000000]:
		lines.append("award score %d -> %d LP" % [score, Legacy.award_lp(score)])
	lines.append_array(_ledger())
	lines.append(_challenge_path())
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	_remove_tree(ROOT)
	quit(0 if _ok else 1)


func _remove_tree(path: String) -> void:
	assert(path == ROOT or path.begins_with(ROOT + "/"))
	if not DirAccess.dir_exists_absolute(path):
		return
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + "/" + file)
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path + "/" + sub)
	DirAccess.remove_absolute(path)


func _table() -> String:
	var rows := PackedStringArray()
	for base in [0, 1, 2, 3, 7, 10, 25, 50, 99, 100, 1000, 123456]:
		for bp in [0, 100, 200, 300, 400, 500]:
			for carry in [0, 1, 50, 4999, 5000, 9999]:
				var step := Rules.legacy_bonus(base, bp, carry)
				if step.is_empty():
					_ok = false
					continue
				rows.append("%d %d %d %d %d" % [base, bp, carry, step[0], step[1]])
	return "bonus table %d cases %s" % [rows.size(), "\n".join(rows).sha256_text()]


func _chain() -> PackedStringArray:
	var lines := PackedStringArray()
	var state := P4State.make_fixture()
	var carry := Legacy.zero_carry()
	var sums := {"food": [0, 0], "stone": [0, 0], "wood": [0, 0]}
	for month in range(1, 37):
		var errors: Array[String] = []
		var plan := P4Plan.from_baseline(state, errors)
		var edits := {"assign_food": (month * 7) % 13, "assign_stone": (month * 5) % 6, "assign_wood": (month * 3) % 5}
		if plan == null or not plan.apply_edits(edits, errors):
			printerr("reference: chain month %d plan rejected %s" % [month, errors])
			_ok = false
			return lines
		var modifiers := NEUTRAL.duplicate()
		modifiers.merge(Legacy.modifiers(CHAIN_RANKS, carry))
		var record := Rules.simulate(state.to_opening(), state.fixture_inputs, Rules.plan_from_choices(plan.get_values(), plan.get_project_ids()),
			errors, modifiers)
		if record.is_empty():
			printerr("reference: chain month %d failed %s" % [month, errors])
			_ok = false
			return lines
		var month_bonus := Legacy.month_bonus(record, CHAIN_RANKS, carry)
		var parts := PackedStringArray()
		for r in ["food", "stone", "wood"]:
			var base: int = record.workforce.output[r]
			var made: int = record.ledger[r].production
			var after: Dictionary = month_bonus[r]
			if made != base + after.bonus:
				_ok = false
			var sum: Array = sums[r]
			sum[0] += base * Legacy.bonus_bp(CHAIN_RANKS[r])
			sum[1] += made - base
			carry[r] = after.carry_after
			parts.append("%s %d+%d carry %d" % [r, base, made - base, after.carry_after])
		lines.append("chain month %d: %s" % [month, ", ".join(parts)])
	for r in ["food", "stone", "wood"]:
		var exact: bool = sums[r][0] == Legacy.UNIT * sums[r][1] + carry[r]
		lines.append("chain %s total bonus %d, final carry %d, exact %s" % [r, sums[r][1], carry[r], "yes" if exact else "no"])
	return lines


func _state_text(profile: Profile) -> String:
	var ranks := profile.ranks()
	var keys := ranks.keys()
	keys.sort()
	var parts := PackedStringArray()
	for key in keys:
		parts.append("%s=%d" % [key, ranks[key]])
	return "balance %d ranks %s" % [profile.balance(), " ".join(parts)]


func _ledger() -> PackedStringArray:
	var lines := PackedStringArray()
	var costs := PackedStringArray()
	var total := 0
	for rank in range(1, Legacy.MAX_RANK + 1):
		costs.append(str(Legacy.cost_of(rank)))
		total += Legacy.cost_of(rank)
	lines.append("costs %s total %d" % [" ".join(costs), total])
	var profile := Profile.new(ROOT + "/profile", "normal")
	if not profile.reload():
		_ok = false
		return lines
	var names := {Profile.Result.ADDED: "ADDED", Profile.Result.ALREADY: "ALREADY", Profile.Result.REFUSED: "REFUSED", Profile.Result.FAILED: "FAILED"}
	for step in LEDGER_SCRIPT:
		if step[0] == "award":
			var record := {"id": "normal_run_%06d" % step[1], "score": step[2], "serial": step[1]}
			var result := profile.claim(record)
			lines.append("ledger award run %d score %d: %s %s" % [step[1], step[2], names[result], _state_text(profile)])
			continue
		var token := profile.generation() - (1 if step[0] == "stale" else 0)
		var result := profile.purchase(step[1], token)
		var text: String = names[result]
		if result == Profile.Result.REFUSED:
			var reason: String = profile.get_errors()[0] if not profile.get_errors().is_empty() else ""
			if reason.contains("changed"):
				text += " stale"
			elif reason.begins_with("Highest rank"):
				text += " highest rank"
			elif reason.begins_with("Needs "):
				text += " needs %d" % reason.substr(6).split(" ")[0].to_int()
		lines.append("ledger buy %s: %s %s" % [step[1], text, _state_text(profile)])
	return lines


func _challenge_path() -> String:
	var kind := Replay.make_kind("challenge", Legacy.empty_ranks())
	var prepared := Challenge.prepare(kind, 0, 1)
	if not prepared.has("state"):
		_ok = false
		return "challenge path: not prepared"
	var slot: LegacySlot = prepared.state
	var errors: Array[String] = []
	var step: Variant = kind.resolve(slot, kind.open_plan(slot, errors).freeze())
	if not step.is_ok():
		_ok = false
		return "challenge path: the prepared Seal failed"
	var ended: LegacySlot = step.get_state()
	var record := RecordBook.record_of(ended)
	var profile := Profile.new(ROOT + "/challenge_profile", "challenge")
	var claimed := profile.claim(record)
	var bought := profile.purchase("preparedness", profile.generation())
	if record.is_empty() or claimed != Profile.Result.ADDED or bought != Profile.Result.ADDED:
		_ok = false
	kind.talents = profile.ranks()
	var next: LegacySlot = kind.make_run(ended.generation + 1, ended.serial + 1)
	return "challenge path: prepared %d, final score %d, award %d LP, after Preparedness 1 balance %d, next settlement Food %d" % [
		slot.prepared, ended.total, Legacy.award_lp(ended.total), profile.balance(), next.town.stocks["food"]]
