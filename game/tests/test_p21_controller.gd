extends SceneTree
## P21 controller (app/p21_month_controller.gd, p21_transaction.gd,
## p21_run_kind.gd, p21_record_book.gd, p21_profile.gd) on disposable roots:
## the P1-P20 roots and unknown keys refused before any storage access; a
## fresh profile founds Normal with no Church (Church view, refused subsidy,
## no file written by a refusal, the political views carry an empty Church
## month); a genuine Church run (its run number chosen by seeding one
## earlier record, found by a pure card-level search of the seeded hands):
## the Church card claimed through the offer view, the Church view, the
## subsidy commit (stale, unaffordable and out-of-range requests refused, one
## generation, a cold reopen keeps it and the last Seal report), the forecast
## Church month equal to the Seal's, a failed subsidy write discarded and
## another retried once; and no file under user://towngame/p20 changed.
## Writes only under user://p21_stage_a_tests.
const C := preload("res://app/p21_month_controller.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const Book := preload("res://app/p21_record_book.gd")
const S := preload("res://domain/p21_state.gd")
const K := preload("res://domain/p21_cards.gd")
const Church := preload("res://domain/p21_church.gd")
const P18 := preload("res://domain/p18_cards.gd")
const D := preload("res://domain/p20_difficulty.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Geo := preload("res://domain/p16_geography.gd")
const FaultIO := preload("res://tests/fault_storage_io.gd")
const RunTx := preload("res://app/run_transaction.gd")
const ScoreRules := preload("res://domain/p12_score.gd")

const TEST_ROOT := "user://p21_stage_a_tests"
const P20_REAL := "user://towngame/p20"
const ORDER := ["church", "chapter_house", "almshouse", "cottages", "farm", "granary", "market", "logging_camp"]
const SEARCH_SERIALS := 100
const FOUNDING_INDEX_MAX := 7

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_remove_tree(TEST_ROOT)
	var p20_before := _tree_hashes(P20_REAL)
	_test_refused_roots()
	_test_fresh()
	_test_church_run()
	_eq(_tree_hashes(P20_REAL), p20_before, "no file under user://towngame/p20 changed")
	_remove_tree(TEST_ROOT)
	print("test_p21_controller: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(JSON.stringify(actual, "", true) == JSON.stringify(expected, "", true), "%s (expected %s, got %s)" % [label, expected, actual])


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path + "/" + sub)
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + "/" + file)
	DirAccess.remove_absolute(path)


func _tree_hashes(path: String) -> Dictionary:
	var out := {}
	if not DirAccess.dir_exists_absolute(path):
		return out
	for sub in DirAccess.get_directories_at(path):
		out.merge(_tree_hashes(path + "/" + sub))
	for file in DirAccess.get_files_at(path):
		out[path + "/" + file] = FileAccess.get_sha256(path + "/" + file)
	return out


func _files(path: String) -> int:
	return DirAccess.get_files_at(path).size() if DirAccess.dir_exists_absolute(path) else 0


func _fresh(name: String) -> String:
	var path := TEST_ROOT + "/" + name
	_remove_tree(path)
	DirAccess.make_dir_recursive_absolute(path)
	return path


func _pick(view: Dictionary) -> String:
	var ids := []
	for face in view.get("cards", []):
		ids.append(face["id"])
	for id in ORDER:
		if ids.has(id):
			return id
	return str(ids[0])


func _claim_all(c: Variant) -> void:
	var guard := 0
	while c.has_pending_offer() and guard < 12:
		guard += 1
		var view: Dictionary = c.get_offer_view()
		if not c.choose_card(view["token"], _pick(view)):
			_check(false, "claim a card: %s" % [c.get_card_errors()])
			return


## A settled record of a run (no gate: 1 LP).
func _record(serial: int, base: int) -> Dictionary:
	var start := 1250 * 12 + 2
	return {"ambition": "none", "ambition_complete": false, "ambition_month": 0, "ambition_tier": 0, "base_score": base, "best_index": start,
		"best_points": mini(base, 50), "completed": 0, "crises": 0, "difficulty": "normal", "end_index": start + 9, "final_generation": 21,
		"final_population": 50, "id": "normal_run_%06d" % serial, "months": 10, "peak_development": 0, "peak_population": 60, "policy_changes": 0,
		"reason": "overthrown", "rules": ScoreRules.RULES_ID, "score": base, "serial": serial, "shortage_months": 0, "slot": "normal",
		"start_index": start, "started_generation": 0, "survived": 9}


func _founds_early(serial: int) -> bool:
	var region := Geo.region_for_run(serial)
	var block := K.open_block(serial, region, Prog.empty_ranks(), S.opening_population())
	var errors: Array[String] = []
	var month := 1
	while (block["history"] as Array).size() < FOUNDING_INDEX_MAX:
		if P18.pending(block).is_empty():
			month += 1
			block = K.after_month(block, serial, region, int(block["next_threshold"]), month)
			continue
		var hand: Array = (P18.pending(block)["hands"] as Array).back()
		var pick := str(hand[0])
		for id in ORDER:
			if hand.has(id):
				pick = id
				break
		if pick == "church":
			return true
		block = K.choose(block, serial, region, pick, month, errors)["block"]
	return false


# --- Roots ---------------------------------------------------------------------------------

func _test_refused_roots() -> void:
	for earlier in ["user://towngame/p20", "user://towngame/p19", "user://towngame/p18", "user://towngame/p11", "user://towngame/active_run"]:
		var c := C.new("normal", earlier)
		_check(not c.open(), "a P21 controller refuses the earlier root " + earlier)
	var bad := C.new("holy_patronage", _fresh("keys"))
	_check(not bad.open(), "the practice key is not in Stage A")
	_check(_files(TEST_ROOT + "/keys/holy_patronage") == 0, "nothing written for a refused key")
	_eq([C.p21_records_directory(), C.p21_profile_directory()], ["user://towngame/p21/records", "user://towngame/p21/profile"], "the P21 books")


# --- A fresh profile -----------------------------------------------------------------------------

func _test_fresh() -> void:
	var dir := _fresh("fresh")
	var c := C.new("normal", dir)
	_check(c.open(), "P21 Normal opens on a fresh profile")
	_eq(_files(dir + "/normal"), 1, "the opening is written before anything is shown")
	_eq([c.get_difficulty_view()["pending"], c.get_ambition_view()["locked"]], [false, true], "both gates closed (a fresh P21 profile)")
	var church := c.get_church_view()
	_eq([church["status"], church["token"], church["treasury"], church["forecast"]], ["none", {}, 0, {}], "no Church at the opening")
	_check(not c.has_church() and not c.church_blocker().is_empty(), "nothing to support")
	_check(not c.set_church_subsidy({"generation": c.get_seal_token()}, 3), "a subsidy without a Church is refused")
	_check(not c.get_church_errors().is_empty(), "with its reason")
	_eq(_files(dir + "/normal"), 1, "a refused subsidy writes nothing")
	_check(c.is_region_reveal_pending() and c.acknowledge_region(), "the region reveal, then Begin")
	var view := c.get_offer_view()
	_check(not view.is_empty() and not _pick(view).is_empty(), "the opening offer")
	for face in view["cards"]:
		_check(not bool(face["church"]), "no Church card at the opening milestone")
	_claim_all(c)
	var forecast := c.get_political_forecast()
	_eq(forecast.get("church", null), {}, "the forecast carries an empty Church month")
	var token: int = c.get_seal_token()
	_check(c.can_seal() and c.seal(token), "the first month seals")
	_eq(c.get_last_outcome()["church"], {}, "no Church month in the report")
	_eq(c.get_last_political_breakdown().get("church", null), {}, "nor in the last breakdown")
	_eq(c.get_cards_view()["church_claims"], {"almshouse": 0, "chapter_house": 0, "church": 0, "open_control": 0}, "no Church card claimed")


# --- A genuine Church run ----------------------------------------------------------------------

func _test_church_run() -> void:
	var serial := 0
	for s in range(1, SEARCH_SERIALS + 1):
		if _founds_early(s):
			serial = s
			break
	_check(serial > 0, "a seeded run offers the Church early")
	if serial == 0:
		return
	var dir := _fresh("church")
	if serial > 1:
		_eq(Book.new(dir + "/records").append(_record(serial - 1, 100)), Book.Append.ADDED, "seed record %d" % (serial - 1))
	var c: Variant = C.new("normal", dir)
	_check(c.open() and c.acknowledge_region(), "run %d opens" % serial)
	var founded := false
	var subsidy_done := false
	var matched := true
	var church_seals := 0
	for month in 60:
		_claim_all(c)
		if c.is_terminal():
			break
		if c.has_church() and not founded:
			founded = true
			var v: Dictionary = c.get_church_view()
			_eq([v["status"], v["credibility"], v["treasury"], v["subsidy"], v["irreversible"]], ["independent", Church.CREDIBILITY_START, 0, 0, false],
				"the founded Church in the view")
			_eq(c.get_cards_view()["church_claims"]["church"], 1, "the cards view counts the Church card")
		if founded and not subsidy_done and church_seals >= 1 and int(c.get_church_view()["lord_coin"]) >= 2:
			subsidy_done = true
			c = _test_subsidy(c, dir)
			if c == null:
				return
		# Use a real adaptive plan through guarded edits, not the static opening allocation.
		var target: Variant = Guild.suggested_plan(c._p21())
		var values: Dictionary = target.get_values()
		var current: Dictionary = c.get_plan_values()
		var edits := {}
		for key in values:
			if current.get(key) != values[key]:
				edits[key] = values[key]
		if not edits.is_empty() and not c.apply_edits(edits):
			_check(false, "adaptive controller plan")
			return
		var forecast: Dictionary = c.get_political_forecast().get("church", {})
		var token: int = c.get_seal_token()
		if not c.seal(token):
			_check(false, "a Church run Seal")
			return
		var report: Dictionary = c.get_last_outcome().get("church", {})
		if founded:
			church_seals += 1
			matched = matched and JSON.stringify(forecast, "", true) == JSON.stringify(report, "", true) and not report.is_empty()
			matched = matched and JSON.stringify(c.get_last_political_breakdown()["church"], "", true) == JSON.stringify(report, "", true)
		if subsidy_done and church_seals >= 3:
			break
	print("test_p21_controller: church run %d founded=%s church_seals=%d subsidy=%s" % [serial, str(founded), church_seals, str(subsidy_done)])
	_check(founded and church_seals > 0, "the Church is founded and sealed through the controller")
	_check(matched, "the forecast Church month equals the Seal's, and the last breakdown shows it")
	_check(subsidy_done, "the subsidy commit was exercised")
	if founded:
		_test_failed_subsidy(dir)


## The subsidy commit through the controller; returns the reopened
## controller (null on failure).
func _test_subsidy(c: Variant, dir: String) -> Variant:
	var view: Dictionary = c.get_church_view()
	var files := _files(dir + "/normal")
	_check(not c.set_church_subsidy({"generation": int(view["token"]["generation"]) + 1}, 1), "a stale subsidy change is refused")
	_check(not c.set_church_subsidy(view["token"], Church.SUBSIDY_MAX + 1), "above the bound is refused")
	var coin: int = view["lord_coin"]
	if coin < Church.SUBSIDY_MAX:
		_check(not c.subsidy_blocker(coin + 1).is_empty(), "more than the treasury holds is refused")
	_eq(_files(dir + "/normal"), files, "refusals write nothing")
	var last_before: Dictionary = c.get_last_outcome()
	_check(c.set_church_subsidy(view["token"], 1), "a subsidy of 1: %s" % [c.get_church_errors()])
	_eq(_files(dir + "/normal"), files + 1, "one generation")
	_eq(c.get_church_view()["subsidy"], 1, "the standing subsidy")
	_eq(c.get_church_outcome()["church_event"]["amount"], 1, "the subsidy outcome")
	_eq(c.get_last_outcome().get("record", {}), last_before.get("record", {}), "the last Seal report is kept across the commit")
	var reopened := C.new("normal", dir)
	if not reopened.open():
		_check(false, "a cold reopen after the subsidy")
		return null
	_eq(reopened.get_church_view()["subsidy"], 1, "the subsidy after a cold reopen")
	_check(not reopened.get_last_outcome().get("record", {}).is_empty(), "the last Seal report is read back after the commit")
	return reopened


func _test_failed_subsidy(dir: String) -> void:
	var io := FaultIO.new()
	var c := C.new("normal", dir, io)
	if not c.open() or c.is_terminal() or not c.has_church():
		return
	var view: Dictionary = c.get_church_view()
	var amount: int = 0 if int(view["subsidy"]) > 0 else 1
	if amount == 1 and int(view["lord_coin"]) < 1:
		return
	var files := _files(dir + "/normal")
	io.fail_write = true
	_check(not c.set_church_subsidy(view["token"], amount), "a failed subsidy write is not shown")
	_check(c.get_phase() == RunTx.Phase.SAVE_FAILED, "the save failure is reported")
	_eq(c.get_church_view()["subsidy"], view["subsidy"], "the subsidy is unchanged")
	io.fail_write = false
	_check(c.discard_failed_save(), "discard the failed change")
	_eq(_files(dir + "/normal"), files, "nothing written by the discarded change")
	io.fail_write = true
	_check(not c.set_church_subsidy(c.get_church_view()["token"], amount), "another failed write")
	io.fail_write = false
	_check(c.retry_save(), "retry the same change")
	_eq([c.get_church_view()["subsidy"], _files(dir + "/normal")], [amount, files + 1], "exactly one change on disk")
