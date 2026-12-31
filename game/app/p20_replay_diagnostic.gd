extends RefCounted
## In-memory P20 replay diagnostic candidate (no controller, no storage, no
## user data), played twice; every slot is a real P20 (or P19) slot advanced
## only by the real resolvers, and no defeat is forced:
##   closed    a fresh profile's P20 Normal run CLOSED_SERIAL (both gates
##             closed: no difficulty or Ambition screen, no commit) next to
##             P19 run CLOSED_SERIAL with No Ambition, both with the Guild
##             warm-up card preference and the suggested plan, to the natural
##             end or RUN_CAP Seals. Both decisions are refused on the P20
##             slot; every month the same hand, month record, score,
##             milestones, streams and every state field but the identity,
##             the difficulty block and the generations (P20 one generation
##             behind: no Ambition commit); at the end the P20 record's P19
##             part is the P19 record;
##   hard      run HARD_SERIAL with both gates open: the Seal, the card and
##             the Ambition refused before the difficulty, stale, missing and
##             unknown requests refused, Hard chosen (no card drawn, no number
##             drawn), irrevocable, No Ambition, the unsealed slot rebuilt
##             from its opening; then the natural Hard run checked against
##             independent formulas every month (floor(5p/4) in every row
##             and crisis record, crisis chance, severity, duration and
##             effect at it, the Hard political month from P15's projection,
##             risk at most P7's cap, one political and nine event draws,
##             final = floor(total x 3/2), rows at multiplier_bp 10000); its
##             record, award and the gate order of the profile fold;
##   trial     the Proving Ground (TRIAL_SERIAL, both gates open, all Tier I,
##             no talents): Hard, Thriving population I, the controller's
##             card hint (the run's genuine Guild warm-up card when it is in
##             the shown hand, else PREFERRED) and the suggested plan, until
##             the Ambition is secured (before TRIAL_DEADLINE), then
##             SECURED_MONTHS more Seals that must not change it; every
##             generation is encoded and the route continues from the decoded
##             slot (a cold reopen at every commit);
##   ladder    a fresh in-memory Legacy profile: run 1 is the closed route's
##             run; each ended run is recorded and awarded through the real
##             P20 records and profile codecs and the next run is founded with
##             the gates and tiers the fold opened (Hard chosen once open,
##             Thriving population I once the Ambitions are open), up to
##             LADDER_RUNS runs. Which gates open is reported, not required;
##             the books must round-trip and the fold must accept them.
## Codec round trips: the openings, the decisions, the first card commits,
## sampled Seals (closed, hard) and every trial generation. The digest of
## every line must match between the two replays and, once pinned after
## independent review, PINNED_SHA256 (empty: SELF-MATCH, never a self-made
## pin; Stage C2 pins it).
const P20Slot := preload("res://domain/p20_state.gd")
const P20M := preload("res://domain/p20_month.gd")
const D := preload("res://domain/p20_difficulty.gd")
const PR := preload("res://domain/p20_pressure.gd")
const P19Slot := preload("res://domain/p19_state.gd")
const P19M := preload("res://domain/p19_month.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Crises := preload("res://domain/p12_crises.gd")
const Politics := preload("res://domain/p7_politics.gd")
const PoliticsRules := preload("res://domain/p15_politics.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Geo := preload("res://domain/p16_geography.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Prog := preload("res://domain/p18_progression.gd")
const P3 := preload("res://domain/p3_rules.gd")
const Codec := preload("res://persistence/p20_generation_codec.gd")
const RecordsCodec := preload("res://persistence/p20_records_codec.gd")
const ProfileCodec := preload("res://persistence/p20_profile_codec.gd")
const P20Book := preload("res://app/p20_record_book.gd")
const P19Book := preload("res://app/p19_record_book.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const CLOSED_SERIAL := 1
const HARD_SERIAL := 1
## The Proving Ground (P20MonthController.P20_TRIAL_SERIAL, P20_TRIAL_DEADLINE,
## P20_TRIAL_RECOMMENDED; restated so the diagnostic loads no controller).
const TRIAL_SERIAL := 18
const TRIAL_DEADLINE := 31
const TRIAL_FAMILY := "thriving"
const PREFERRED := ["cottages", "farm", "granary", "market", "logging_camp"]
const SECURED_MONTHS := 2
const ROUND_TRIP_EVERY := 6
const RUN_CAP := 144
const LADDER_RUNS := 3
const PINNED_SHA256 := ""


static func _j(value: Variant) -> String:
	return JSON.stringify(value, "", true)


## The slot decoded from its encoded generation (the cold reopen), or null
## with an error when the codec refuses it or the round trip differs.
static func _reopen(codec: Variant, state: Variant, outcome: Dictionary, label: String, errors: Array[String]) -> Variant:
	var problems: Array[String] = []
	var text: String = codec.encode(state, outcome, problems)
	if text.is_empty():
		errors.append("%s: encode failed: %s" % [label, problems[0] if not problems.is_empty() else "?"])
		return null
	var back: Variant = codec.decode(text)
	if not back.is_valid() or back.get_state().to_text() != state.to_text():
		errors.append("%s: the codec round trip differs" % label)
		return null
	return back.get_state()


## The state without the identity, the difficulty block and the generations.
static func _normal(state: Variant) -> String:
	var errors: Array[String] = []
	var d: Dictionary = state.to_dict_checked(errors)
	if d.is_empty():
		return "invalid"
	for key in ["format", "schema_version", "run_id", "generation", "difficulty"]:
		d.erase(key)
	var town: Dictionary = d["town"]
	town.erase("run_id")
	town.erase("generation")
	for row in d["chronicle"]:
		row.erase("generation")
	return _j(d)


static func _ids(view: Dictionary) -> Array:
	var out := []
	for face in view.get("cards", []):
		out.append(face["id"])
	return out


static func _pick(ids: Array, preferred: String) -> String:
	if not preferred.is_empty() and ids.has(preferred):
		return preferred
	for id in PREFERRED:
		if ids.has(id):
			return id
	return str(ids[0])


## Every waiting card of slot claimed with the Guild warm-up preference (M:
## P20Month or P19Month); each commit round-trips codec (when given) and play
## continues from the decoded slot. null on failure.
static func _claim(slot: Variant, M: Variant, codec: Variant, tag: String, lines: Array, errors: Array[String]) -> Variant:
	var guard := 0
	while not M.offer_view(slot).is_empty():
		guard += 1
		if guard > 12:
			errors.append("%s: the offers do not end" % tag)
			return null
		var view: Dictionary = M.offer_view(slot)
		var index: int = (slot.cards["history"] as Array).size()
		var card := _pick(_ids(view), Guild.WARMUP[index] if index < Guild.WARMUP.size() else "")
		var step: Variant = M.choose(slot, view["token"], card)
		if not step.is_ok():
			errors.append("%s: card %s failed: %s" % [tag, card, step.get_errors()[0]])
			return null
		var next: Variant = step.get_state()
		if codec != null:
			next = _reopen(codec, next, step.get_outcome(), "%s card %d" % [tag, next.generation], errors)
			if next == null:
				return null
		slot = next
		lines.append(_j([tag + "-card", slot.generation, slot.cards["history"].back()["month"], card, slot.to_text().sha256_text()]))
	return slot


## The record checks shared by every ended run: a consistent P20 record whose
## score is the final score of its base at its difficulty.
static func _record_errors(slot: Variant, label: String, errors: Array[String]) -> Dictionary:
	var record := P20Book.record_of_p20(slot)
	if record.is_empty():
		errors.append("%s: no record of an ended run" % label)
		return {}
	var problems := RecordsCodec.p20_record_errors(record)
	if not problems.is_empty():
		errors.append("%s: %s" % [label, problems[0]])
		return {}
	if int(record["base_score"]) != int(slot.total) or int(record["score"]) != D.final_score(slot.applied_level(), slot.total) \
			or str(record["difficulty"]) != slot.applied_level():
		errors.append("%s: the record's difficulty, base or final score is not the run's" % label)
		return {}
	return record


# --- closed -------------------------------------------------------------------------------

## A fresh profile's P20 Normal run next to P19 with No Ambition. Returns
## [summary, record ({} when capped)].
static func play_closed(lines: Array, errors: Array[String]) -> Array:
	var start := errors.size()
	var codec := Codec.new("normal")
	var slot: Variant = P20Slot.open_p20(0, CLOSED_SERIAL, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), D.closed_gates())
	var twin: Variant = P19Slot.open_p19(0, CLOSED_SERIAL, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one())
	if slot == null or twin == null or not slot.validate().is_empty():
		errors.append("closed: the openings are invalid")
		return [{}, {}]
	var declined: Variant = P19M.select(twin, P19M.decline_event(P19M.ambition_token(twin)))
	if not declined.is_ok():
		errors.append("closed: the P19 decision failed")
		return [{}, {}]
	twin = declined.get_state()
	if slot.difficulty_level() != D.NORMAL or slot.difficulty_pending() or slot.ambition_pending() or str(slot.ambition["status"]) != "declined" \
			or slot.generation != 0 or not P20M.difficulty_token(slot).is_empty() or not P20M.ambition_token(slot).is_empty():
		errors.append("closed: a fresh profile's run is not Normal with No Ambition at its opening")
		return [{}, {}]
	for level in D.LEVELS:
		if P20M.select_difficulty(slot, P20M.difficulty_event({"generation": slot.generation}, level)).is_ok():
			errors.append("closed: a difficulty commit was accepted with Hard locked")
	if P20M.select_ambition(slot, P20M.choose_ambition_event({"generation": slot.generation}, TRIAL_FAMILY, 1)).is_ok() \
			or P20M.select_ambition(slot, P20M.decline_event({"generation": slot.generation})).is_ok():
		errors.append("closed: an Ambition commit was accepted with the Ambitions locked")
	if _normal(slot) != _normal(twin):
		errors.append("closed: the opening differs from P19's decided opening")
		return [{}, {}]
	slot = _reopen(codec, slot, {}, "closed opening", errors)
	if slot == null:
		return [{}, {}]
	var scratch := []
	lines.append(_j(["closed-open", slot.serial, Geo.region_key(slot.region()), slot.difficulty, slot.ambition, slot.to_text().sha256_text()]))
	for i in RUN_CAP:
		slot = _claim(slot, P20M, codec if i < 2 else null, "closed", lines, errors)
		twin = _claim(twin, P19M, null, "p19", scratch, errors)
		if slot == null or twin == null:
			return [{}, {}]
		if _j([slot.cards["history"], slot.cards["ledger"]]) != _j([twin.cards["history"], twin.cards["ledger"]]):
			errors.append("closed: the hands or picks differ from P19 in month %d" % slot.town.month)
			return [{}, {}]
		if slot.is_finished() or twin.is_finished():
			break
		var plan: Variant = Guild.suggested_plan(slot)
		var plan19: Variant = Guild.suggested_plan(twin)
		if plan == null or plan19 == null or _j(plan.get_values()) != _j(plan19.get_values()):
			errors.append("closed: the suggested plans differ in month %d" % slot.town.month)
			return [{}, {}]
		var step: Variant = P20M.resolve(slot, plan.freeze())
		var s19: Variant = P19M.resolve(twin, plan19.freeze())
		if not step.is_ok() or not s19.is_ok():
			errors.append("closed: the Seal of month %d failed" % slot.town.month)
			return [{}, {}]
		var o: Dictionary = step.get_outcome()
		var o19: Dictionary = s19.get_outcome()
		if _j([o["record"], o["score"], o["cards"], o["ambition"]]) != _j([o19["record"], o19["score"], o19["cards"], o19["ambition"]]):
			errors.append("closed: month %d record, score, milestones or Ambition progress differ" % slot.town.month)
			return [{}, {}]
		var report: Dictionary = o["difficulty"]
		if str(report["level"]) != D.NORMAL or int(report["unrest_extra"]) != 0 or int(report["legitimacy_extra"]) != 0 \
				or int(report["effective"]) != int(report["pressure"]) or int(report["final_score"]) != int(step.get_state().total):
			errors.append("closed: the Normal report of month %d is not P19's rules" % slot.town.month)
			return [{}, {}]
		slot = step.get_state()
		twin = s19.get_state()
		if _normal(slot) != _normal(twin) or int(slot.generation) + 1 != int(twin.generation) \
				or _j([slot.rng.to_dict(), slot.events.to_dict(), slot.total, slot.status]) != _j([twin.rng.to_dict(), twin.events.to_dict(), twin.total, twin.status]):
			errors.append("closed: the state, streams or generations differ after month %d" % slot.sealed_months())
			return [{}, {}]
		if i % ROUND_TRIP_EVERY == 0:
			slot = _reopen(codec, slot, o, "closed seal %d" % slot.generation, errors)
			if slot == null:
				return [{}, {}]
		lines.append(_j(["closed-seal", slot.generation, slot.town.month, P3.population_total(slot.town.population), slot.cards["peak"], slot.total,
			slot.final_score(), slot.status, slot.political, slot.rng.to_dict(), slot.events.to_dict(), slot.to_text().sha256_text(), twin.to_text().sha256_text()]))
	var record := {}
	if slot.is_finished():
		record = _record_errors(slot, "closed record", errors)
		if not record.is_empty() and not _same_normal_record(slot, twin):
			errors.append("closed: the P20 record's P19 part is not the P19 record")
		lines.append(_j(["closed-record", record]))
	var summary := {"status": slot.status, "capped": not slot.is_finished(), "months": slot.sealed_months(), "base_score": slot.total,
		"final_score": slot.final_score(), "cards": (slot.cards["history"] as Array).size(), "population": P3.population_total(slot.town.population),
		"region": Geo.region_key(slot.region()), "serial": slot.serial, "identical": errors.size() == start}
	return [summary, record]


# --- hard ---------------------------------------------------------------------------------

@warning_ignore("integer_division")
static func _hard_p(index: int) -> int:
	var p := Crises.pressure(index)
	return p + p / 4


## The Hard decision gates, then the natural Hard run with the independent
## checks.
@warning_ignore("integer_division")
static func play_hard(lines: Array, errors: Array[String]) -> Dictionary:
	var start := errors.size()
	var codec := Codec.new("normal")
	var slot: Variant = P20Slot.open_p20(0, HARD_SERIAL, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), D.open_gates())
	if slot == null or not slot.validate().is_empty() or not slot.difficulty_pending() or not slot.ambition_pending():
		errors.append("hard: the open-gate opening is invalid or not pending")
		return {}
	slot = _reopen(codec, slot, {}, "hard opening", errors)
	if slot == null:
		return {}
	var offer := P20M.offer_view(slot)
	var plan: Variant = Guild.suggested_plan(slot)
	if plan == null or P20M.resolve(slot, plan.freeze()).is_ok():
		errors.append("hard: a Seal was accepted before the difficulty")
	if not offer.is_empty() and P20M.choose(slot, offer["token"], _ids(offer)[0]).is_ok():
		errors.append("hard: a card was accepted before the difficulty")
	if P20M.select_ambition(slot, P20M.decline_event({"generation": slot.generation})).is_ok() or not P20M.ambition_token(slot).is_empty():
		errors.append("hard: an Ambition was offered or accepted before the difficulty")
	if P20M.select_difficulty(slot, P20M.difficulty_event({"generation": slot.generation + 1}, D.HARD)).is_ok() \
			or P20M.select_difficulty(slot, P20M.difficulty_event({}, D.HARD)).is_ok() \
			or P20M.select_difficulty(slot, P20M.difficulty_event(P20M.difficulty_token(slot), "extreme")).is_ok():
		errors.append("hard: a stale, missing or unknown difficulty request was accepted")
	var event := P20M.difficulty_event(P20M.difficulty_token(slot), D.HARD)
	var chosen: Variant = P20M.select_difficulty(slot, event)
	if not chosen.is_ok():
		errors.append("hard: choosing Hard failed: %s" % chosen.get_errors()[0])
		return {}
	var hard: Variant = _reopen(codec, chosen.get_state(), chosen.get_outcome(), "hard decision", errors)
	if hard == null:
		return {}
	if hard.difficulty_level() != D.HARD or hard.generation != 1 or hard.town.generation != 1 or hard.difficulty_commits() != 1 \
			or _j(_ids(P20M.offer_view(hard))) != _j(_ids(offer)) or hard.rng.get_draw_count() != slot.rng.get_draw_count() \
			or hard.events.get_draw_count() != slot.events.get_draw_count():
		errors.append("hard: the decision changed more than the difficulty block and one generation")
	if P20M.select_difficulty(hard, event).is_ok() or P20M.select_difficulty(hard, P20M.difficulty_event({"generation": hard.generation}, D.NORMAL)).is_ok():
		errors.append("hard: the difficulty was not irrevocable")
	if plan != null and P20M.resolve(hard, plan.freeze()).is_ok():
		errors.append("hard: a plan frozen before the decision was accepted")
	lines.append(_j(["hard-decision", hard.generation, hard.difficulty, Geo.region_key(hard.region()), _ids(offer), hard.to_text().sha256_text()]))
	var decided: Variant = P20M.select_ambition(hard, P20M.decline_event(P20M.ambition_token(hard)))
	if not decided.is_ok():
		errors.append("hard: No Ambition failed: %s" % decided.get_errors()[0])
		return {}
	slot = _reopen(codec, decided.get_state(), decided.get_outcome(), "hard ambition", errors)
	if slot == null:
		return {}
	var rebuilt: Variant = P20M.rebuild_unsealed(slot)
	if rebuilt == null or rebuilt.to_text() != slot.to_text():
		errors.append("hard: the decided slot is not rebuilt from its opening")
	lines.append(_j(["hard-ambition", slot.generation, slot.ambition, slot.to_text().sha256_text()]))
	var spawned := 0
	var extras := 0
	var crisis_months := 0
	var unrest_extra := 0
	var legitimacy_extra := 0
	for i in RUN_CAP:
		slot = _claim(slot, P20M, codec if i < 2 else null, "hard", lines, errors)
		if slot == null:
			return {}
		if slot.is_finished():
			break
		var before: Variant = slot
		var frozen: Variant = Guild.suggested_plan(before).freeze()
		var step: Variant = P20M.resolve(before, frozen)
		if not step.is_ok():
			errors.append("hard: the Seal of month %d failed: %s" % [before.town.month, step.get_errors()[0]])
			return {}
		var state: Variant = step.get_state()
		var outcome: Dictionary = step.get_outcome()
		var index: int = before.month_index()
		var row: Dictionary = state.chronicle.back()
		var label := "hard month %d" % before.town.month
		if int(row["pressure"]) != _hard_p(index) or int(state.crisis["pressure_next"]) != _hard_p(index + 1) or int(row["multiplier_bp"]) != 10000:
			errors.append(label + ": the row or crisis record is not at floor(5p/4), or a row has a score multiplier")
		var world := _hard_p(index + 1)
		var season := Climate.season_kind(Climate.season_index(index + 1))
		for entry in state.crisis["generation"]:
			if entry["reason"] == Crises.REASON_OPEN and int(entry["chance_bp"]) != Crises.chance_bp(entry["kind"], world, season, int(entry["vulnerability_pct"])):
				errors.append(label + ": a crisis chance is not at the effective pressure")
			if entry["spawned"]:
				spawned += 1
				var span := Crises.duration_range(entry["kind"], world)
				if entry["severity"] != Crises.severity_for(world, int(entry["severity_roll"])) or int(entry["duration"]) < int(span[0]) \
						or int(entry["duration"]) > int(span[1]):
					errors.append(label + ": a crisis severity or duration is not at the effective pressure")
		for c in state.crises:
			if PR.crisis_effect_pct(D.HARD, c) != Crises.effect_pct(c["kind"], c["severity"], _hard_p(int(c["started"]))):
				errors.append(label + ": a crisis effect is not fixed at its effective start pressure")
		crisis_months += 1 if not (before.crises as Array).is_empty() else 0
		# The Hard political month: P15's projection, then the rule inline.
		var projected := PoliticsRules.project_politics(before.political, outcome["record"], state.policy_record)
		var ua: int = projected["unrest_after"]
		var rise := maxi(0, ua - int(projected["unrest_before"]))
		var hu := mini(Politics.VALUE_MAX, ua + (rise * 15 + 50) / 100) if rise > 0 else ua
		if int(projected["target"]) < Politics.SAFE_BELOW:
			hu = mini(hu, maxi(ua, Politics.SAFE_BELOW - 1))
		var la: int = projected["legitimacy_after"]
		var loss := maxi(0, int(projected["legitimacy_before"]) + int(projected["legitimacy_gain"]) - la)
		var hl := maxi(0, la - ((loss * 15 + 50) / 100 if loss > 0 else 0))
		var politics: Dictionary = state.politics
		var report: Dictionary = outcome["difficulty"]
		if int(politics["unrest_after"]) != hu or int(politics["legitimacy_after"]) != hl or int(politics["risk_bp"]) != Politics.risk_bp(hu, hl) \
				or int(politics["risk_bp"]) > Politics.RISK_CAP_BP or bool(politics["overthrown"]) != (int(politics["roll"]) < int(politics["risk_bp"])) \
				or int(report["unrest_extra"]) != hu - ua or int(report["legitimacy_extra"]) != la - hl:
			errors.append(label + ": the political month is not P15's projection plus the Hard rule")
		extras += 1 if hu != ua or hl != la else 0
		unrest_extra += hu - ua
		legitimacy_extra += la - hl
		if state.rng.get_draw_count() != before.rng.get_draw_count() + 1 or state.events.get_draw_count() != before.events.get_draw_count() + Crises.GENERATION_CALLS:
			errors.append(label + ": not one political and nine event draws")
		if state.final_score() != int(state.total) * 3 / 2 or int(report["final_score"]) != state.final_score() or int(report["score_bp"]) != 15000 \
				or int(report["effective"]) != _hard_p(index) or int(report["base_total"]) != int(state.total) or str(report["level"]) != D.HARD:
			errors.append(label + ": the Hard score or report is not floor(total x 3/2) at the effective pressure")
		if _j(outcome["ambition"]) != _j({"after": A.zero_progress(), "before": A.zero_progress()}):
			errors.append(label + ": No Ambition reported progress")
		slot = state
		if i % ROUND_TRIP_EVERY == 0:
			slot = _reopen(codec, slot, outcome, "hard seal %d" % slot.generation, errors)
			if slot == null:
				return {}
		lines.append(_j(["hard-seal", slot.generation, slot.town.month, P3.population_total(slot.town.population), row["pressure"], slot.crisis["pressure_next"],
			slot.crises, slot.political, report["unrest_extra"], report["legitimacy_extra"], slot.total, slot.final_score(), slot.status, slot.to_text().sha256_text()]))
	if not slot.validate().is_empty():
		errors.append("hard: the final slot does not validate")
	var record := {}
	var award := {}
	if slot.is_finished():
		record = _record_errors(slot, "hard record", errors)
		if not record.is_empty():
			award = P20Book.p20_award_of(record)
			if int(award["lp"]) != Legacy.award_lp(slot.final_score()) or int(award["ambition_lp"]) != 0 or str(award["difficulty"]) != D.HARD:
				errors.append("hard: the award is not floor(final / 100) LP")
			var folded := ProfileCodec.p20_fold([ProfileCodec.p20_award_entry(record, 0)], "normal")
			if (folded["errors"] as Array).is_empty() or not str(folded["errors"][0]).contains("Hard"):
				errors.append("hard: a Hard award was folded into a profile that never opened Hard")
		lines.append(_j(["hard-record", record, award]))
	return {"status": slot.status, "capped": not slot.is_finished(), "months": slot.sealed_months(), "spawned": spawned, "crisis_months": crisis_months,
		"political_extras": extras, "unrest_extra": unrest_extra, "legitimacy_extra": legitimacy_extra, "base_score": slot.total,
		"final_score": slot.final_score(), "lp": int(award.get("lp", 0)), "region": Geo.region_key(slot.region()), "serial": slot.serial,
		"ok": errors.size() == start}


# --- trial -------------------------------------------------------------------------------

## The controller's Proving Ground card hint (P19MonthController.
## get_trial_card_hint): the next genuine Guild warm-up card when it is in
## the shown hand, else "".
static func _hint(slot: Variant) -> String:
	var pending: Dictionary = slot.pending_offer()
	var index: int = (slot.cards["history"] as Array).size()
	if not pending.is_empty() and index < Guild.WARMUP.size() and ((pending["hands"] as Array).back() as Array).has(Guild.WARMUP[index]):
		return Guild.WARMUP[index]
	return ""


static func play_trial(lines: Array, errors: Array[String]) -> Dictionary:
	var start := errors.size()
	var codec := Codec.new("normal")
	var slot: Variant = P20Slot.open_p20(0, TRIAL_SERIAL, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), D.open_gates())
	if slot == null:
		errors.append("trial: the Proving Ground opening is invalid")
		return {}
	slot = _reopen(codec, slot, {}, "trial opening", errors)
	if slot == null:
		return {}
	var as_normal: Variant = P20M.select_difficulty(slot, P20M.difficulty_event(P20M.difficulty_token(slot), D.NORMAL))
	if not as_normal.is_ok() or as_normal.get_state().is_hard():
		errors.append("trial: Normal could not be chosen (the Proving Ground marks it as failing)")
	var chosen: Variant = P20M.select_difficulty(slot, P20M.difficulty_event(P20M.difficulty_token(slot), D.HARD))
	if not chosen.is_ok():
		errors.append("trial: choosing Hard failed")
		return {}
	slot = _reopen(codec, chosen.get_state(), chosen.get_outcome(), "trial difficulty", errors)
	if slot == null:
		return {}
	var decided: Variant = P20M.select_ambition(slot, P20M.choose_ambition_event(P20M.ambition_token(slot), TRIAL_FAMILY, 1))
	if not decided.is_ok():
		errors.append("trial: choosing %s I failed" % TRIAL_FAMILY)
		return {}
	slot = _reopen(codec, decided.get_state(), decided.get_outcome(), "trial ambition", errors)
	if slot == null:
		return {}
	lines.append(_j(["trial-open", slot.serial, Geo.region_key(slot.region()), slot.difficulty, slot.ambition, slot.to_text().sha256_text()]))
	var route := []
	var extra := []
	var done := 0
	var after_done := 0
	var seals := 0
	while not slot.is_finished() and slot.town.month < TRIAL_DEADLINE and after_done < SECURED_MONTHS:
		var guard := 0
		while not slot.pending_offer().is_empty():
			guard += 1
			var view := P20M.offer_view(slot)
			var card := _pick(_ids(view), _hint(slot))
			var step: Variant = P20M.choose(slot, view["token"], card)
			if guard > 12 or not step.is_ok():
				errors.append("trial: card %s failed" % card)
				return {}
			slot = _reopen(codec, step.get_state(), step.get_outcome(), "trial card %d" % step.get_state().generation, errors)
			if slot == null:
				return {}
			(route if done == 0 else extra).append(card)
			lines.append(_j(["trial-card", slot.generation, slot.cards["history"].back()["month"], card, slot.to_text().sha256_text()]))
		var plan: Variant = Guild.suggested_plan(slot)
		var step: Variant = P20M.resolve(slot, plan.freeze()) if plan != null else null
		if step == null or not step.is_ok():
			errors.append("trial: the plan or Seal failed in month %d" % slot.town.month)
			return {}
		var before: Dictionary = slot.ambition_progress()
		var next: Variant = step.get_state()
		var reported: Dictionary = step.get_outcome()["ambition"]
		var month: int = int(next.folded.get("months", 0)) + (next.chronicle as Array).size()
		var fact := A.fact_of(next.chronicle.back(), month, A.spec_tier_at(A.spec_steps(next.cards["history"]), month))
		var stepped := A.step(before, TRIAL_FAMILY, 1, fact)
		if _j(reported["before"]) != _j(before) or _j(reported["after"]) != _j(next.ambition_progress()) or _j(stepped) != _j(next.ambition_progress()):
			errors.append("trial: the reported progress of month %d is not the derived progress" % month)
			return {}
		if done > 0 and int(stepped["complete_month"]) != done:
			errors.append("trial: a secured Ambition changed")
			return {}
		var report: Dictionary = step.get_outcome()["difficulty"]
		slot = _reopen(codec, next, step.get_outcome(), "trial seal %d" % next.generation, errors)
		if slot == null:
			return {}
		if done > 0:
			after_done += 1
		else:
			seals += 1
		done = int(stepped["complete_month"])
		lines.append(_j(["trial-seal", slot.generation, slot.town.month, P3.population_total(slot.town.population), stepped, report["effective"],
			report["unrest_extra"], report["legitimacy_extra"], slot.total, slot.final_score(), slot.to_text().sha256_text()]))
	var fields := A.record_fields(slot.ambition, slot.ambition_progress())
	var award := A.award_fields(fields)
	if done == 0 or done >= TRIAL_DEADLINE or not slot.is_hard() or after_done != SECURED_MONTHS or int(award["ambition_lp"]) != A.reward_lp(TRIAL_FAMILY, 1):
		errors.append("trial: Thriving population I was not secured on Hard before month %d" % TRIAL_DEADLINE)
	return {"status": "complete" if errors.size() == start else "failed", "level": slot.difficulty_level(), "family": TRIAL_FAMILY, "tier": 1,
		"complete_month": done, "seals": seals, "secured": after_done, "cards": route, "after_cards": extra, "award_lp": award["ambition_lp"],
		"base_score": slot.total, "final_score": slot.final_score(), "serial": slot.serial}


# --- ladder ------------------------------------------------------------------------------

## One natural run of serial founded with gates and tiers: Hard when open,
## Thriving population I when the Ambitions are open: the slot at its natural
## end or after RUN_CAP Seals, null (with an error) on a failed step.
static func _ladder_run(serial: int, gates: Dictionary, unlocked: Dictionary, lines: Array, errors: Array[String]) -> Variant:
	var codec := Codec.new("normal")
	var slot: Variant = P20Slot.open_p20(0, serial, Legacy.empty_ranks(), Prog.empty_ranks(), unlocked, gates)
	if slot == null:
		errors.append("ladder: run %d cannot be founded with %s" % [serial, _j(gates)])
		return null
	if slot.difficulty_pending():
		var chosen: Variant = P20M.select_difficulty(slot, P20M.difficulty_event(P20M.difficulty_token(slot), D.HARD))
		if not chosen.is_ok():
			errors.append("ladder: run %d could not choose Hard" % serial)
			return null
		slot = _reopen(codec, chosen.get_state(), chosen.get_outcome(), "ladder %d difficulty" % serial, errors)
		if slot == null:
			return null
	if slot.ambition_pending():
		var decided: Variant = P20M.select_ambition(slot, P20M.choose_ambition_event(P20M.ambition_token(slot), TRIAL_FAMILY, 1))
		if not decided.is_ok():
			errors.append("ladder: run %d could not choose %s I" % [serial, TRIAL_FAMILY])
			return null
		slot = _reopen(codec, decided.get_state(), decided.get_outcome(), "ladder %d ambition" % serial, errors)
		if slot == null:
			return null
	var tag := "ladder%d" % serial
	lines.append(_j([tag + "-open", serial, Geo.region_key(slot.region()), slot.difficulty, slot.ambition, slot.to_text().sha256_text()]))
	for i in RUN_CAP:
		slot = _claim(slot, P20M, null, tag, lines, errors)
		if slot == null or slot.is_finished():
			break
		var step: Variant = P20M.resolve(slot, Guild.suggested_plan(slot).freeze())
		if not step.is_ok():
			errors.append("%s: the Seal of month %d failed" % [tag, slot.town.month])
			return null
		slot = step.get_state()
		if (i + 1) % (ROUND_TRIP_EVERY * 2) == 0:
			slot = _reopen(codec, slot, step.get_outcome(), "%s seal %d" % [tag, slot.generation], errors)
			if slot == null:
				return null
		lines.append(_j([tag + "-seal", slot.generation, slot.town.month, P3.population_total(slot.town.population), slot.total, slot.final_score(),
			slot.ambition_progress(), slot.status, slot.to_text().sha256_text()]))
	return slot


static func play_ladder(first: Dictionary, lines: Array, errors: Array[String]) -> Dictionary:
	var start := errors.size()
	var records := []
	var entries := []
	var runs := []
	var balance := 0
	var fold := {}
	var record := first
	var serial := CLOSED_SERIAL
	while true:
		if record.is_empty():
			runs.append({"serial": serial, "status": "capped"})
			break
		var entry := ProfileCodec.p20_award_entry(record, balance)
		entries.append(entry)
		fold = ProfileCodec.p20_fold(entries, "normal")
		if not (fold["errors"] as Array).is_empty():
			errors.append("ladder: the award of run %d was refused: %s" % [serial, fold["errors"][0]])
			break
		balance = int(entry["balance"])
		records.append(record)
		runs.append({"serial": serial, "difficulty": record["difficulty"], "ambition": record["ambition"], "complete": record["ambition_complete"],
			"months": record["months"], "base_score": record["base_score"], "score": record["score"], "lp": entry["lp"], "achievements": fold["achievements"]})
		lines.append(_j(["ladder-award", serial, entry, fold["achievements"], fold["unlocked"]]))
		if serial - CLOSED_SERIAL + 1 >= LADDER_RUNS:
			break
		serial += 1
		var slot: Variant = _ladder_run(serial, D.gates_of(fold["achievements"]), fold["unlocked"], lines, errors)
		if slot == null:
			break
		record = _record_errors(slot, "ladder %d record" % serial, errors) if slot.is_finished() else {}
	if errors.size() == start and not records.is_empty():
		var rec_codec := RecordsCodec.new()
		var book: Variant = RecordsCodec.new_book()
		book.records = records.duplicate(true)
		book.generation = records.size()
		var problems: Array[String] = []
		var text: String = rec_codec.encode(book, {}, problems)
		var back: Variant = rec_codec.decode(text) if not text.is_empty() else null
		if back == null or not back.is_valid() or _j(back.get_state().records) != _j(records):
			errors.append("ladder: the records book does not round-trip")
		var prof_codec := ProfileCodec.new("normal")
		var ledger: Variant = ProfileCodec.p20_new_book("normal")
		ledger.entries = entries.duplicate(true)
		ledger.generation = entries.size()
		problems.clear()
		var ptext: String = prof_codec.encode(ledger, {}, problems)
		var pback: Variant = prof_codec.decode(ptext) if not ptext.is_empty() else null
		if pback == null or not pback.is_valid() or _j(ProfileCodec.p20_fold(pback.get_state().entries, "normal")["achievements"]) != _j(fold["achievements"]):
			errors.append("ladder: the profile ledger does not round-trip to the same achievements")
		lines.append(_j(["ladder-books", text.sha256_text(), ptext.sha256_text()]))
	var achieved: Dictionary = fold.get("achievements", D.no_achievements())
	var hard_run := false
	for r in runs:
		hard_run = hard_run or str(r.get("difficulty", "")) == D.HARD
	return {"runs": runs, "ambitions_by": achieved["ambitions_by"], "hard_by": achieved["hard_by"], "hard_run": hard_run, "balance": balance,
		"ok": errors.size() == start}


# --- Replay -------------------------------------------------------------------------------

static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := []
	var closed := play_closed(lines, errors)
	var routes := {"closed": closed[0], "hard": play_hard(lines, errors), "trial": play_trial(lines, errors)}
	routes["ladder"] = play_ladder(closed[1], lines, errors)
	var months := int(routes["closed"].get("months", 0)) + int(routes["hard"].get("months", 0)) + int(routes["trial"].get("seals", 0)) \
		+ int(routes["trial"].get("secured", 0))
	return {"complete": errors.is_empty(), "months": months, "sha256": "\n".join(PackedStringArray(lines)).sha256_text(), "lines": lines.size(),
		"routes": routes, "errors": errors}


static func run() -> Dictionary:
	var first := replay()
	var second := replay()
	var agree: bool = first.complete and second.complete and first.sha256 == second.sha256
	var pinned := not PINNED_SHA256.is_empty()
	var errors: Array[String] = []
	errors.append_array(first.errors)
	if not agree and first.complete:
		errors.append("independent replays differ")
	var closed: bool = bool(first.routes["closed"].get("identical", false))
	var hard: bool = bool(first.routes["hard"].get("ok", false))
	var trial: bool = str(first.routes["trial"].get("status", "")) == "complete"
	var ladder: bool = bool(first.routes["ladder"].get("ok", false))
	return {
		"ok": agree and closed and hard and trial and ladder and (not pinned or first.sha256 == PINNED_SHA256), "complete": first.complete and second.complete,
		"agree": agree, "pinned": pinned, "closed": closed, "hard": hard, "trial": trial, "ladder": ladder, "months": first.months, "lines": first.lines,
		"sha256": first.sha256, "expected": PINNED_SHA256, "routes": first.routes, "errors": errors,
	}


static func format_status(result: Dictionary) -> String:
	var digest: String = result.sha256
	if not result.complete:
		return "P20 difficulty replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P20 difficulty replay: FAIL (independent runs differ)"
	if not result.closed or not result.hard or not result.trial or not result.ladder:
		return "P20 difficulty replay: FAIL (closed parity, Hard, Proving Ground or ladder route)"
	if not result.pinned:
		return "P20 difficulty replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P20 difficulty replay: MATCH (%s)" % digest.left(8)
	return "P20 difficulty replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p20_difficulty", "ok": result.ok, "complete": result.complete, "agree": result.agree, "pinned": result.pinned,
		"closed": result.closed, "hard": result.hard, "trial": result.trial, "ladder": result.ladder, "months": result.months, "lines": result.lines,
		"sha256": result.sha256, "expected": result.expected, "routes": result.routes, "errors": result.errors, "status": format_status(result),
	}

## Normal records differ only by actual founding decisions and slot identity.
static func _same_normal_record(p20: Variant, p19: Variant) -> bool:
	var current: Dictionary = P20Book.P20Codec.p19_part(P20Book.record_of_p20(p20))
	var earlier: Dictionary = P19Book.record_of_p19(p19)
	if current.is_empty() or earlier.is_empty():
		return false
	var offset: int = p20.difficulty_commits() + p20.ambition_commits() - p19.ambition_commits()
	if current["id"] != p20.run_name() or earlier["id"] != p19.run_name() or int(current["final_generation"]) != int(earlier["final_generation"]) + offset:
		return false
	current["final_generation"] = earlier["final_generation"]
	current["id"] = earlier["id"]
	return _j(current) == _j(earlier)
