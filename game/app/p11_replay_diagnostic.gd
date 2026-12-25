class_name P11ReplayDiagnostic
extends RefCounted
## In-memory, repeatable P11 Legacy replay (no storage access, no UI).
##
## Runs, twice and independently, through the P11 run kind and codecs:
##   * challenge: the Legacy challenge's prepared start (the P9 Normal
##     schedule sealed until the month before its overthrow), then the Seal of
##     the prefilled plan (expected: overthrown, the same final score as the
##     P10 scheduled route, so P11 without talents is P10 exactly), its
##     record, the award floor(score / 100) once (a second claim of the same
##     record adds nothing), the purchase of Preparedness rank 1 for 5 LP and
##     the next run, which must open with 5 more Food, sealed STEADY for
##     NEXT_MONTHS months;
##   * talented: a Normal run with TALENTED ranks from March 1250 (opening
##     Food +10), STEADY for TALENTED_MONTHS months.
## Every month the forecast must equal the Seal, draw nothing and leave the
## carry unchanged; the sealed carry must be P11Legacy.carry_after of the
## month; the ledger's production must be job output plus the exact bonus;
## and over the run nothing is rounded away (sum of base x bp = 10000 x sum
## of bonuses + final carry, per resource). The slot round-trips through the
## P11 codec every ROUND_TRIP_EVERY months and at the end; the ledger through
## the profile codec. The digest covers every row, carry, status, total and
## ledger entry. PINNED_SHA256 stays empty until the orchestrator pins an
## independently observed digest; until then the best status is SELF-MATCH.
const LegacySlot := preload("res://domain/p11_state.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const Rules := preload("res://domain/p4_rules.gd")
const Kind := preload("res://app/p11_run_kind.gd")
const Codec := preload("res://persistence/p11_generation_codec.gd")
const ProfileCodec := preload("res://persistence/p11_profile_codec.gd")
const RecordBook := preload("res://app/p10_record_book.gd")
const RecordsCodec := preload("res://persistence/p10_records_codec.gd")
const Challenge := preload("res://app/p11_legacy_challenge.gd")
const ChronicleReplay := preload("res://app/p10_replay_diagnostic.gd")

const TALENTED := {"food": 3, "preparedness": 2, "stone": 2, "wood": 1}
const TALENTED_MONTHS := 36
const NEXT_MONTHS := 3
const ROUND_TRIP_EVERY := 12
const PINNED_SHA256 := "b5e85ffad163b684c4007364abc41aaf240bc501daa0ad217c7b029cd949dab5"


static func make_kind(profile: String, ranks: Dictionary) -> Kind:
	var kind := Kind.new("normal")
	kind.slot_key = "normal"
	kind.profile = profile
	kind.talents = ranks.duplicate()
	return kind


## Seals one month of slot with edits (none: the opened plan); checks the
## Legacy facts and appends its digest line. Returns the next slot or null.
static func _seal(kind: Kind, codec: Codec, slot: LegacySlot, edits: Dictionary, sums: Dictionary, lines: PackedStringArray,
		errors: Array[String]) -> LegacySlot:
	var label := "%s run %d month %d" % [slot.profile, slot.serial, slot.town.month]
	var plan: Variant = kind.open_plan(slot, errors)
	if plan == null or (not edits.is_empty() and not plan.apply_edits(edits, errors)):
		errors.append(label + " choices rejected")
		return null
	var frozen: Variant = plan.freeze()
	var carry := JSON.stringify(slot.carry, "", true)
	var draws := [slot.rng.get_draw_count(), slot.events.get_draw_count()]
	var forecast: Variant = kind.project(slot, frozen)
	var bonus := Legacy.month_bonus(forecast.get_record() if forecast != null and forecast.is_ok() else {}, slot.talents, slot.carry)
	if bonus.is_empty() or [slot.rng.get_draw_count(), slot.events.get_draw_count()] != draws or JSON.stringify(slot.carry, "", true) != carry:
		errors.append(label + " forecast drew, changed the carry or has no bonus")
		return null
	var step: Variant = kind.resolve(slot, frozen)
	if not step.is_ok():
		errors.append_array(step.get_errors())
		return null
	var next: LegacySlot = step.get_state()
	var record: Dictionary = step.get_outcome().record
	if Rules.record_text(forecast.get_record()) != Rules.record_text(record):
		errors.append(label + " forecast differs from its Seal")
		return null
	for r in Legacy.PRODUCTION_TALENTS:
		var month: Dictionary = bonus[r]
		if next.carry[r] != month.carry_after or next.carry_before[r] != slot.carry[r] or record.ledger[r].production != month.base + month.bonus:
			errors.append("%s %s bonus or carry does not follow" % [label, r])
			return null
		var sum: Dictionary = sums[r]
		sum.units += month.base * Legacy.bonus_bp(int(slot.talents[r]))
		sum.bonus += month.bonus
	if next.sealed_months() % ROUND_TRIP_EVERY == 0 or next.is_finished():
		var encode_errors: Array[String] = []
		var text := codec.encode(next, step.get_outcome(), encode_errors)
		var back: Variant = codec.decode(text) if not text.is_empty() else null
		if back == null or not back.is_valid() or JSON.stringify(back.get_state().legacy_block(), "", true) != JSON.stringify(next.legacy_block(), "", true):
			errors.append("%s does not round-trip: %s" % [label, encode_errors])
			return null
	lines.append(Chronicle.canonical(next.chronicle.back(), Chronicle.row_schema()) + JSON.stringify(next.legacy_block(), "", true)
		+ next.status + str(next.total))
	return next


static func _new_sums() -> Dictionary:
	var sums := {}
	for r in Legacy.PRODUCTION_TALENTS:
		sums[r] = {"bonus": 0, "units": 0}
	return sums


## Nothing rounded away: sum of base x bp = 10000 x sum of bonuses + carry.
static func _check_sums(slot: LegacySlot, sums: Dictionary, label: String, errors: Array[String]) -> void:
	for r in Legacy.PRODUCTION_TALENTS:
		if sums[r].units != Legacy.UNIT * sums[r].bonus + int(slot.carry[r]):
			errors.append("%s %s: a bonus fraction was lost" % [label, r])


static func _challenge(lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var kind := make_kind("challenge", Legacy.empty_ranks())
	var codec := Codec.new("challenge")
	var prepared := Challenge.prepare(kind, 0, 1)
	if not prepared.has("state"):
		errors.append_array(prepared.get("errors", ["challenge not prepared"]))
		return {}
	var slot: LegacySlot = prepared.state
	var text := codec.encode(slot, prepared.outcome, errors)
	if text.is_empty() or not codec.decode(text).is_valid():
		errors.append("the prepared start does not round-trip")
		return {}
	# The prepared turn opens with exactly the schedule's plan for the month.
	var prefilled: Variant = kind.open_plan(slot, errors)
	var plain_slot: LegacySlot = slot.duplicate_state()
	plain_slot.prepared = 0
	var scheduled: Variant = kind.open_plan(plain_slot, errors)
	if prefilled == null or scheduled == null or not slot.is_prepared_turn() or not scheduled.apply_edits(Challenge.schedule_edits(slot), errors) \
			or JSON.stringify(prefilled.get_values(), "", true) != JSON.stringify(scheduled.get_values(), "", true):
		errors.append("the prepared turn does not open with the scheduled plan")
		return {}
	var sums := _new_sums()
	var next := _seal(kind, codec, slot, {}, sums, lines, errors)
	if next == null:
		return {}
	var record := RecordBook.record_of(next)
	if next.status != "overthrown" or record.is_empty() or not RecordsCodec.record_errors(record).is_empty():
		errors.append("the prepared Seal did not end the run with a valid record (%s)" % next.status)
		return {}
	# The award, once; a repeated claim of the same record adds nothing.
	var book := ProfileCodec.new_book("challenge")
	book.entries.append(ProfileCodec.award_entry(record, 0))
	book.generation = 1
	var folded := ProfileCodec.fold(book.entries, "challenge")
	var lp := Legacy.award_lp(record.score)
	if folded.balance != lp or lp < Legacy.cost_of(1):
		errors.append("the award is not floor(score / 100) or is below one rank")
		return {}
	book.entries.append(ProfileCodec.purchase_entry(book.entries.size(), "preparedness", 1, folded.balance))
	book.generation = 2
	folded = ProfileCodec.fold(book.entries, "challenge")
	var profile_codec := ProfileCodec.new("challenge")
	var profile_errors: Array[String] = []
	var profile_text := profile_codec.encode(book, {}, profile_errors)
	if profile_text.is_empty() or not profile_codec.decode(profile_text).is_valid() or folded.balance != lp - 5 or folded.ranks.preparedness != 1:
		errors.append("the purchase does not spend exactly 5 LP: %s" % [profile_errors])
		return {}
	for entry in book.entries:
		lines.append(JSON.stringify(entry, "", true))
	# The next settlement opens with the bought rank: Food +5, once.
	kind.talents = folded.ranks
	var run: LegacySlot = kind.make_run(next.generation + 1, next.serial + 1)
	var plain := LegacySlot.open_run("challenge", 0, 1, Legacy.empty_ranks())
	if run.town.stocks["food"] != plain.town.stocks["food"] + Legacy.FOOD_PER_RANK or run.opening_facts().stocks.food != run.town.stocks["food"]:
		errors.append("the next settlement does not start with 5 more Food")
		return {}
	var next_sums := _new_sums()
	var current := run
	for i in NEXT_MONTHS:
		var sealed := _seal(kind, codec, current, ChronicleReplay.STEADY if i == 0 else {}, next_sums, lines, errors)
		if sealed == null:
			return {}
		current = sealed
	return {"status": next.status, "total": next.total, "months": next.sealed_months(), "prepared": slot.prepared, "lp": lp,
		"balance": folded.balance, "next_food": run.town.stocks["food"], "next_months": current.sealed_months()}


static func _talented(lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var kind := make_kind("normal", TALENTED)
	var codec := Codec.new("normal")
	var slot: LegacySlot = kind.make_initial_state()
	var sums := _new_sums()
	for i in TALENTED_MONTHS:
		if slot.is_finished():
			break
		var next := _seal(kind, codec, slot, ChronicleReplay.STEADY if i == 0 else {}, sums, lines, errors)
		if next == null:
			return {}
		slot = next
	_check_sums(slot, sums, "talented", errors)
	var bonus := {}
	for r in Legacy.PRODUCTION_TALENTS:
		bonus[r] = sums[r].bonus
	return {"status": slot.status, "total": slot.total, "months": slot.sealed_months(), "food": slot.opening_facts().stocks.food,
		"bonus": bonus, "carry": slot.carry.duplicate()}


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var routes := {"challenge": _challenge(lines, errors), "talented": _talented(lines, errors)}
	if errors.is_empty():
		# P11 without talents is P10 exactly: the challenge's final score is the
		# P10 scheduled route's.
		var p10_lines := PackedStringArray()
		var p10_errors: Array[String] = []
		var p10 := ChronicleReplay._route("normal", {}, ChronicleReplay.SCHEDULE_LIMIT, true, p10_lines, p10_errors)
		if not p10_errors.is_empty() or p10.status != routes.challenge.status or p10.total != routes.challenge.total \
				or p10.months != routes.challenge.months:
			errors.append("the Legacy challenge differs from the P10 scheduled route (%s %d)" % [p10.status, p10.total])
	var months := 0
	for key in routes:
		months += int(routes[key].get("months", 0)) + int(routes[key].get("next_months", 0))
	return {"complete": errors.is_empty(), "months": months, "sha256": "\n".join(lines).sha256_text(), "routes": routes, "errors": errors}


## Two independent replays. ok: both complete, equal and, once pinned, equal
## to the pin.
static func run() -> Dictionary:
	var first := replay()
	var second := replay()
	var agree: bool = first.complete and second.complete and first.sha256 == second.sha256
	var pinned := not PINNED_SHA256.is_empty()
	var errors: Array[String] = []
	errors.append_array(first.errors)
	if not agree and first.complete:
		errors.append("independent replays differ")
	return {
		"ok": agree and (not pinned or first.sha256 == PINNED_SHA256),
		"complete": first.complete and second.complete, "agree": agree, "pinned": pinned,
		"months": first.months, "sha256": first.sha256, "expected": PINNED_SHA256,
		"routes": first.routes, "errors": errors,
	}


static func format_status(result: Dictionary) -> String:
	var digest: String = result.sha256
	if not result.complete:
		return "P11 legacy replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P11 legacy replay: FAIL (independent runs differ)"
	if not result.pinned:
		return "P11 legacy replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P11 legacy replay: MATCH (%s)" % digest.left(8)
	return "P11 legacy replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p11_legacy", "ok": result.ok, "complete": result.complete, "agree": result.agree,
		"pinned": result.pinned, "months": result.months, "sha256": result.sha256, "expected": result.expected,
		"routes": result.routes, "errors": result.errors, "status": format_status(result),
	}
