extends SceneTree
## P16 saves: the version 16 slot codec (both openings with their fixed
## region, a sealed regional month recomputed on decode with its production
## carry, tampered regions, traits, carries and coefficients refused, P15
## files unsupported and P16 files unsupported for the P15 codec, wrong
## scenario), the P16 records codec, and the P16 controller: refused
## locations (P5-P15 roots), the region written with the opening generation
## before the reveal can show it, the same region and pending reveal after a
## cold reopen, no Seal before Begin, a stale token refused, no new run (and
## so no new region) without confirmed abandonment, abandonment earning
## nothing, and the Timber Road challenge recording nothing.
## Runs only in a disposable user directory (scripts/verify_p16.ps1).
const Slot := preload("res://domain/p16_state.gd")
const Month := preload("res://domain/p16_month.gd")
const Rules := preload("res://domain/p16_rules.gd")
const Geo := preload("res://domain/p16_geography.gd")
const Codec := preload("res://persistence/p16_generation_codec.gd")
const RecordsCodec := preload("res://persistence/p16_records_codec.gd")
const P15Codec := preload("res://persistence/p15_generation_codec.gd")
const P15RecordsCodec := preload("res://persistence/p15_records_codec.gd")
const P15Slot := preload("res://domain/p15_state.gd")
const Envelope := preload("res://persistence/generation_envelope.gd")
const Controller := preload("res://app/p16_month_controller.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const P3 := preload("res://domain/p3_rules.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_openings()
	_test_sealed_month()
	_test_tampering()
	_test_foreign_files()
	_test_records()
	_test_controller()
	_test_challenge_controller()
	print("test_p16_persistence: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [label, expected, actual])


## The text of envelope data after the tamper case on its slot dictionary,
## re-sealed with a correct checksum (so only the P16 checks can refuse it).
func _resealed(text: String, case: String, region: Dictionary, carry: Dictionary = {}) -> String:
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return ""
	var s: Dictionary = data["state"]
	var g: Dictionary = s["town"]["geography"]
	var other_trait := ""
	for t in Geo.TRAITS[region["archetype"]]:
		if t != region["trait"]:
			other_trait = t
	var other: String = Geo.ARCHETYPES[(Geo.ARCHETYPES.find(region["archetype"]) + 1) % Geo.ARCHETYPES.size()]
	match case:
		"another compatible trait (a reroll)":
			g["trait"] = other_trait
		"another archetype with its own trait":
			g["archetype"] = other
			g["trait"] = Geo.TRAITS[other][0]
		"an incompatible trait":
			g["trait"] = Geo.TRAITS[other][0]
		"an unknown archetype":
			g["archetype"] = "tundra"
		"the neutral fixture":
			g["archetype"] = Geo.NEUTRAL_ARCHETYPE
			g["trait"] = Geo.NEUTRAL_TRAIT
		"a saved coefficient":
			g["food_pct"] = "125"
		"a carry at the opening":
			g["carry"]["food"] = "40"
		"a carry of a whole unit":
			g["carry"]["food"] = "100"
		"a missing geography":
			(s["town"] as Dictionary).erase("geography")
		"a shifted carry":
			for r in Geo.RESOURCES:
				g["carry"][r] = str((int(carry[r]) + 1) % Geo.CARRY_UNIT)
		"more food":
			s["town"]["stocks"]["food"] = str(int(str(s["town"]["stocks"]["food"])) + 1)
	return Envelope.seal_payload(data)


## Month 1 of P16 Normal run serial with the default plan: [slot, step].
func _sealed(serial: int) -> Array:
	var slot: Variant = Slot.open_p16("normal", 0, serial, Legacy.empty_ranks())
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	var step := Month.resolve(slot, plan.freeze())
	return [slot, step]


func _test_openings() -> void:
	for key in ["normal", "geography"]:
		var slot: Variant = Slot.open_p16(key, 0, 1, Legacy.empty_ranks())
		var errors: Array[String] = []
		var text: String = Codec.new(key).encode(slot, {}, errors)
		_check(not text.is_empty(), key + ": the opening encodes: %s" % [errors])
		var back: Variant = Codec.new(key).decode(text)
		_check(back.is_valid() and back.get_state().to_text() == slot.to_text(), key + ": the opening decodes exactly")
		_check(back.is_valid() and back.get_state().region() == Slot.region_of_run(key, 1), key + ": the saved region is the run's region")
		var other: Variant = Codec.new("geography" if key == "normal" else "normal").decode(text)
		_check(not other.is_valid() and other.is_unsupported(), key + ": another slot's codec refuses it")
		_check(text.contains("\"envelope_version\":\"16\""), key + ": save version 16")
		_check(text.contains("\"geography\":") and not text.contains("\"coefficients\""), key + ": the region identity is saved, never a coefficient")
	# Every region is a valid, savable opening of the run number that draws it.
	for region in Geo.all_regions():
		var serial := 0
		for s in range(1, 513):
			if Geo.region_for_run(s) == region:
				serial = s
				break
		var slot: Variant = Slot.open_p16("normal", 0, maxi(1, serial), Legacy.empty_ranks())
		var errors: Array[String] = []
		var text: String = Codec.new("normal").encode(slot, {}, errors)
		var back: Variant = Codec.new("normal").decode(text)
		_check(serial > 0 and back.is_valid() and back.get_state().region() == region, Geo.region_key(region) + ": saved and loaded at run %d" % serial)


func _test_sealed_month() -> void:
	var pair := _sealed(1)
	var step: Variant = pair[1]
	_check(step.is_ok(), "March of run 1 seals")
	if not step.is_ok():
		return
	var next: Variant = step.get_state()
	var errors: Array[String] = []
	var text: String = Codec.new("normal").encode(next, step.get_outcome(), errors)
	_check(not text.is_empty(), "the regional month encodes: %s" % [errors])
	var back: Variant = Codec.new("normal").decode(text)
	_check(back.is_valid(), "the regional month decodes: %s" % [back.get_errors()])
	if not back.is_valid():
		return
	_eq(back.get_state().to_text(), next.to_text(), "the slot is reproduced byte for byte")
	var record: Dictionary = back.get_outcome()["record"]
	_eq(record["geography"]["carry_after"], next.town.geo_carry(), "the regional carry is recomputed on decode")
	_eq(back.get_state().region(), Geo.region_for_run(1), "the region survives the Seal")
	_eq(record["geography"]["coefficients"], Geo.coefficients(Geo.region_for_run(1)), "the coefficients derive from the rules")


func _test_tampering() -> void:
	var slot: Variant = Slot.open_p16("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var text: String = Codec.new("normal").encode(slot, {}, errors)
	var region: Dictionary = slot.region()
	_check(Codec.new("normal").decode(_resealed(text, "none", region)).is_valid(), "an untouched re-sealed opening still decodes")
	for label in ["another compatible trait (a reroll)", "another archetype with its own trait", "an incompatible trait", "an unknown archetype",
			"the neutral fixture", "a saved coefficient", "a carry at the opening", "a carry of a whole unit", "a missing geography"]:
		var forged := _resealed(text, label, region)
		_check(not forged.is_empty() and not Codec.new("normal").decode(forged).is_valid(), "the opening with %s is refused" % label)
	var pair := _sealed(1)
	var step: Variant = pair[1]
	if not step.is_ok():
		_check(false, "seal for tampering")
		return
	var next: Variant = step.get_state()
	errors.clear()
	var sealed_text: String = Codec.new("normal").encode(next, step.get_outcome(), errors)
	_check(Codec.new("normal").decode(_resealed(sealed_text, "none", region)).is_valid(), "an untouched re-sealed month still decodes")
	var shifted := _resealed(sealed_text, "a shifted carry", region, next.town.geo_carry())
	_check(not shifted.is_empty() and not Codec.new("normal").decode(shifted).is_valid(), "a changed regional carry of a sealed month is refused")
	var stocked := _resealed(sealed_text, "more food", region)
	_check(not Codec.new("normal").decode(stocked).is_valid(), "a sealed month that does not follow from its plan is refused")
	_check(not Codec.new("normal").decode(sealed_text.substr(0, sealed_text.length() - 3)).is_valid(), "a truncated file fails")
	var moved: Variant = next.duplicate_state()
	moved.town.geography = Rules.default_geography(Geo.region(Geo.ARCHETYPES[(Geo.ARCHETYPES.find(region["archetype"]) + 1) % 3],
		Geo.TRAITS[Geo.ARCHETYPES[(Geo.ARCHETYPES.find(region["archetype"]) + 1) % 3]][0]))
	errors.clear()
	_eq(Codec.new("normal").encode(moved, step.get_outcome(), errors), "", "a slot moved to another region never encodes")


func _test_foreign_files() -> void:
	var p15: Variant = P15Slot.open_p15("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var p15_text: String = P15Codec.new("normal").encode(p15, {}, errors)
	_check(not p15_text.is_empty(), "a P15 opening encodes under P15")
	var read: Variant = Codec.new("normal").decode(p15_text)
	_check(not read.is_valid() and read.is_unsupported(), "a P15 file is unsupported for P16 (never read or migrated)")
	var p16: Variant = Slot.open_p16("normal", 0, 1, Legacy.empty_ranks())
	var p16_text: String = Codec.new("normal").encode(p16, {}, errors)
	var old: Variant = P15Codec.new("normal").decode(p16_text)
	_check(not old.is_valid() and old.is_unsupported(), "a P16 file is unsupported for P15")
	_check(not Codec.new("normal").decode(p16_text.replace("\"envelope_version\":\"16\"", "\"envelope_version\":\"15\"")).is_valid(), "a changed version fails")


func _test_records() -> void:
	var errors: Array[String] = []
	var book: Variant = RecordsCodec.new_book()
	var text: String = RecordsCodec.new().encode(book, {}, errors)
	_check(not text.is_empty(), "an empty P16 records book encodes: %s" % [errors])
	_check(RecordsCodec.new().decode(text).is_valid(), "and decodes")
	var p15_text: String = P15RecordsCodec.new().encode(P15RecordsCodec.new_book(), {}, errors)
	_check(not RecordsCodec.new().decode(p15_text).is_valid() and RecordsCodec.new().decode(p15_text).is_unsupported(), "P15 records are unsupported for P16")
	_check(not P15RecordsCodec.new().decode(text).is_valid(), "P16 records are unsupported for P15")
	_check(not RecordsCodec.p16_record_errors({"id": "x"}).is_empty(), "a malformed record is refused")


func _test_controller() -> void:
	for root in ["user://towngame/p15", "user://towngame/p14", "user://towngame/p13", "user://towngame/p12", "user://towngame/p11", "user://towngame/p5",
			"user://towngame"]:
		var refused := Controller.new("normal", root)
		_check(not refused.open(), "P16 refuses the earlier root " + root)
	var root := "user://p16_persistence_%d" % Time.get_ticks_usec()
	var desk := Controller.new("normal", root)
	_check(desk.open() and not desk.is_practice(), "P16 Normal opens in a disposable root")
	_eq(desk.get_directory(), root + "/normal", "its own slot directory")
	var serial: int = desk.get_run()["serial"]
	var region := Geo.region_for_run(serial)
	var view := desk.get_region_view()
	_check(view["pending"], "the region is revealed before the first month")
	_eq([view["archetype"], view["trait"]], [region["archetype"], region["trait"]], "the reveal shows the run's region")
	# The opening generation (region included) is already on disk before any view showed it.
	var saved := Controller.new("normal", root)
	_check(saved.open() and saved.get_region_view()["archetype"] == region["archetype"] and saved.get_region_view()["trait"] == region["trait"],
		"the region was written with the opening, before the reveal")
	var token: int = desk.get_seal_token()
	_check(not desk.can_seal() and not desk.seal(token), "no Seal before Begin")
	_eq(desk.get_run()["months"], 0, "nothing was sealed")
	# Exit before Begin: a cold reopen shows the same region, still pending.
	var reopened := Controller.new("normal", root)
	_check(reopened.open(), "a cold reopen before Begin")
	_eq(JSON.stringify(reopened.get_region_view(), "", true), JSON.stringify(desk.get_region_view(), "", true), "the same region and reveal after the reopen")
	# Backing out never starts a new run, so never a new region.
	_check(not reopened.start_new_run(reopened.get_seal_token(), false), "a new run needs confirmed abandonment")
	_eq(reopened.get_run()["serial"], serial, "the run number is unchanged")
	_check(not reopened.start_new_run(reopened.get_seal_token(), true), "confirmed abandonment cannot reroll the unrevealed run")
	_eq(reopened.get_run()["serial"], serial, "refused reroll preserves serial")
	_check(reopened.acknowledge_region() and not reopened.is_region_reveal_pending(), "Begin hides the reveal")
	_check(not reopened.start_new_run(reopened.get_seal_token(), true), "Begin alone cannot unlock an unplayed reroll")
	_eq(reopened.get_run()["serial"], serial, "confirmed month-zero abandonment preserves serial")
	_check(not reopened.seal(reopened.get_seal_token() + 1), "a stale token is refused")
	_check(reopened.get_region_view()["archetype"] == region["archetype"], "the region holds after a refused Seal")
	_check(reopened.seal(reopened.get_seal_token()), "March seals after Begin")
	_check(not reopened.is_region_reveal_pending(), "no reveal once a month is sealed")
	var carry: Dictionary = reopened.get_region_view()["carry"]
	var after_seal := JSON.stringify(reopened.get_region_view(), "", true)
	var cold := Controller.new("normal", root)
	_check(cold.open(), "a cold reopen after the Seal")
	_check(not cold.is_region_reveal_pending(), "no reveal after a reopen of a sealed run")
	_eq(JSON.stringify(cold.get_region_view(), "", true), after_seal, "the same region and carry after the reopen")
	_eq(cold.get_region_view()["carry"], carry, "the production carry is saved")
	_eq(cold.get_last_geography().get("archetype", ""), region["archetype"], "the sealed month's geography is shown after a reopen")
	# Confirmed abandonment: a new run number with its own region; the abandoned run earns nothing.
	_check(cold.start_new_run(cold.get_seal_token(), true), "abandon and start a new run")
	_eq(cold.get_run()["serial"], serial + 1, "the next run number")
	_eq(cold.get_region_view()["archetype"], Geo.region_for_run(serial + 1)["archetype"], "the new run's region is its own draw")
	_check(cold.is_region_reveal_pending(), "the new run is revealed again")
	_check(cold.get_records().is_empty() and int(cold.get_profile_view()["earned"]) == 0, "the abandoned run left no record and no Legacy Points")
	var last := Controller.new("normal", root)
	_check(last.open() and int(last.get_run()["serial"]) == serial + 1 and last.is_region_reveal_pending(), "the new run and its pending reveal survive a reopen")


func _test_challenge_controller() -> void:
	var root := "user://p16_challenge_%d" % Time.get_ticks_usec()
	var desk := Controller.new("geography", root)
	_check(desk.open() and desk.is_practice(), "Timber Road opens as practice")
	_eq(desk.get_directory(), root + "/geography", "its own slot directory")
	var view := desk.get_region_view()
	_eq([view["archetype"], view["trait"], view["challenge"], view["trade_capacity"]], ["uplands", "dense_forest", true, 16],
		"the fixed region, capacity 16")
	_check(desk.acknowledge_region(), "Begin")
	var values := {P3.ASSIGN_PREFIX + "food": 9, P3.ASSIGN_PREFIX + "stone": 8, P3.ASSIGN_PREFIX + "wood": 8}
	_check(desk.apply_edits(values), "nine field hands, eight quarrymen, eight woodcutters")
	_check(desk.apply_edits({Month.MarketRules.choice_id("wood", "side"): "export"}), "a Wood export order")
	_check(desk.apply_edits({Month.MarketRules.choice_id("stone", "side"): "export"}), "a Stone export order")
	_check(desk.seal(desk.get_seal_token()), "June seals")
	_eq([desk.get_objective()["exported"], desk.get_objective()["coin"]], [16, 15], "16 exported, 15 Coin after June")
	var reopened := Controller.new("geography", root)
	_check(reopened.open() and int(reopened.get_objective()["exported"]) == 16, "the challenge survives a reopen")
	_check(reopened.get_records().is_empty() and reopened.get_award_preview() == -1, "the challenge has no records and no Legacy award")
