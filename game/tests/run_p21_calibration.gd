extends SceneTree
## P21 Church fixed-seed calibration (docs/P21_CHURCH.md, Stage C1), in memory
## through the real P21 slot and resolver (P21State, P21Month: P20Month's
## economy, the Church month before the one roll, the P21 card draw) and the
## real P20 slot for the no-Church pairs. No save, no storage, no controller,
## no profile, no mocked outcome, no injected hand and no forced defeat: every
## run is played to its natural end (an overthrow) or the --months bound
## (reported as capped, never awarded). Nothing here writes a rule: every
## P21Church / P21Cards value is only read, so the report measures the
## PROVISIONAL Stage A coefficients as they are (Stage C1 does not tune).
##
## Matrix (deterministic): the first --serials run numbers (default 1) of each
## of the first --regions regions (default 6), scanning 1..999 exactly as
## run_p20_calibration.gd (the second serial of a region reseeded 1300), or the
## explicit --only-serials list. Founded with both gates open, the level by
## its real commit (Normal; Hard twins for the --hard styles, fresh Legacy),
## No Ambition. Styles (the plan is the P20 calibration player, Church-blind):
##   players  (fresh, maxed)
##     adaptive  P20 adaptive ranks; the Church 9, Almshouse 8 in hardship
##               (else 6), Chapter house 7, Open Control only when the town is
##               politically stressed (Unrest >= 45, Legitimacy <= 35 or a
##               hardship streak of 2), else declined; no subsidy;
##     church    Church-biased: every Church card first whenever shown,
##               standing subsidy 4;
##     nochurch  never a Church card; paired with a P20 slot of the same cell
##               (the honest P20 control, --pair);
##   controls (fresh)
##     fish      Church-biased with subsidy 20, rerolling every shown hand
##               without Open Control while it is eligible (the rarity exploit);
##     taxfarm   P20 taxfarm plan (high/very high tax, closed immigration after
##               24), Church-biased, subsidy 20 (tax the town, buy charity);
##     dumping   P20 dumping plan (Food and Wood sold every month),
##               Church-biased, subsidy 4 (manufactured hardship for charity);
##     lowgrowth the adaptive plan with immigration always closed,
##               Church-biased, subsidy 4 (a stagnant town below the gate).
## Checks every Seal (each a failure when broken):
##   one political and nine event draws; risk = P7 risk of the result, 0
##   below Unrest 80, at most the 50 % cap, the roll decides the overthrow;
##   no Church: the political month is the P15 projection with the P20 Hard
##   extras exactly, no Church report, the Lord's coin the closing;
##   a Church month: the month record equals the record simulated from the
##   same slot with the Church block removed (the Church never touches food,
##   wood, needs, migration, production, housing or the market); the report
##   valid and from the Church's own treasury; tithes + subsidies - charity =
##   treasury; the Lord's coin = closing - subsidy paid, never negative; the
##   political month differs from the Church-free projection only in Unrest,
##   Legitimacy and the risk; Unrest never raised and never relieved below
##   the month's opening; positive support never lifts Legitimacy above 60.
##   The same roll is compared with the Church-free risk: "saved" (the roll
##   would have overthrown without the Church) and "doomed" (the Church's
##   opposition made the difference) are counted exactly.
## Pairs (nochurch): P21 and P20 with the same chooser on their own hands.
##   A hand may differ only at a milestone where a Church card is eligible
##   (a legitimate new draw, counted); identical hands, then identical state
##   (but the identity, the card rules id and the Church block), record,
##   score, streams and end record. If the chooser then takes a different
##   card the pair ends as "draw_diverged" (reported, not a failure).
## Card frequency, per run and per hand: hands shown, hands with the Church /
## Open Control eligible, shown, the month and milestone of the first offer
## and of the claim, and the approximate per-hand chance (tier odds x pool
## share over the weighted slots) summed over the eligible hands, so the
## weighted draw and the per-run frequency are reported separately.
## Branches: from a real pending hand holding Open Control (the first one of
## a matrix run, --branches budget; and the focused Holy Patronage run
## F.SERIAL/F.POLICY and the Stage A run 82 with its reroll chooser), two
## branches: Open Control claimed vs the chooser's best other card of the
## same hand (independence kept; Open Control declined thereafter). Same plan
## algorithm, subsidy and single political stream (the rolls must be equal
## while both stand); --branch-months compared month by month (Church effect
## in Lord-failure and good months, transition, credibility, support,
## relief), then (--branch-end=1) both to their natural end or --months.
## Card level: a pure scan of the seeded hands (--card-serials) with a
## Church-first chooser, with and without reroll fishing, fresh and maxed
## Progression: how many runs would be offered the Church / Open Control by
## each population, conditional on the town reaching it (not a per-run chance).
##
## Options (after --): --months=N (1..240, default 240), --serials=1|2,
## --only-serials=a,b, --regions=N (1..6), --styles=a,b, --legacy=fresh,maxed,
## --hard=a,b|none (default church,nochurch), --pair=all|none, --branches=N
## (0..24, default 8), --branch-months=N (12..120, default 36),
## --branch-end=0|1 (default 1), --focused=patronage,rules82|none (236 and
## 82 accepted), --card-serials=A-B|none (default 1-300), --smoke (36 months,
## two regions, church/nochurch/fish fresh, 2 branches of 12 months, the
## Holy Patronage fork, card scan 1-60), --repeat (the whole pass twice in
## this process; the digests must match).
## Output: one JSON line per run and per branch, summaries, then the digest of
## every result line (timing lines are separate and not in the digest).
const S := preload("res://domain/p21_state.gd")
const M := preload("res://domain/p21_month.gd")
const K := preload("res://domain/p21_cards.gd")
const C := preload("res://domain/p21_church.gd")
const P20Slot := preload("res://domain/p20_state.gd")
const P20M := preload("res://domain/p20_month.gd")
const D := preload("res://domain/p20_difficulty.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Cards := preload("res://domain/p18_cards.gd")
const Spec := preload("res://domain/p18_specialization.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Geo := preload("res://domain/p16_geography.gd")
const P3 := preload("res://domain/p3_rules.gd")
const P13S := preload("res://app/p13_strategy.gd")
const P14 := preload("res://domain/p14_rules.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Politics := preload("res://domain/p7_politics.gd")
const PoliticsRules := preload("res://domain/p15_politics.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const P13Slot := preload("res://domain/p13_state.gd")
const P20Book := preload("res://app/p20_record_book.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const F := preload("res://app/p21_patronage_fixture.gd")

const PLAYERS: Array[String] = ["adaptive", "church", "nochurch"]
const CONTROLS: Array[String] = ["fish", "taxfarm", "dumping", "lowgrowth"]
const CHURCH_BIASED: Array[String] = ["church", "fish", "taxfarm", "dumping", "lowgrowth"]
const SUBSIDY := {"adaptive": 0, "church": 4, "nochurch": 0, "fish": 20, "taxfarm": 20, "dumping": 4, "lowgrowth": 4}
const BIASED_RANK := 150
const LEVELS: Array[String] = ["normal", "hard"]
const DEFAULT_SEED := 1250
const SECOND_SEED := 1300
const FIRST_SERIAL := 1
const MONTHS_MAX := 240
## The Stage A genuine Open Control run (test_p21_rules.gd: the first run of
## its card-level search, played with its reroll chooser, the Guild suggested
## plan and a subsidy of 2).
const RULES82_SERIAL := 82
const RULES82_SUBSIDY := 2
const RULES82_ORDER := ["open_control", "church", "chapter_house", "almshouse", "cottages", "farm", "granary", "market", "logging_camp"]
const CONTROL_MIN := 120
const RARITY_CAPS := [120, 160, 200, 300]
const RARITY_ORDER := ["open_control", "church", "almshouse", "chapter_house", "cottages", "farm", "granary", "market", "logging_camp"]

var options := {"months": MONTHS_MAX, "serials": 1, "only": [], "regions": 6, "styles": [], "legacy": ["fresh", "maxed"],
	"hard": ["church", "nochurch"], "pair": true, "branches": 8, "branch_months": 36, "branch_end": true, "focused": ["patronage", "rules82"],
	"card_first": 1, "card_last": 300, "repeat": false, "smoke": false}
var failures := 0
var fork_budget := 0
var verbose := true
var lines := PackedStringArray()
var counts := {}


func _emit(text: String) -> void:
	lines.append(text)
	if verbose:
		print(text)


func _j(value: Variant) -> String:
	return JSON.stringify(value, "", true)


func _ints(value: String) -> Array:
	var out := []
	for part in value.split(",", false):
		out.append(int(part))
	return out


func _parse_options() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.has("--smoke"):
		options.merge({"months": 36, "regions": 2, "styles": ["church", "nochurch", "fish"], "legacy": ["fresh"], "hard": [], "branches": 2,
			"branch_months": 12, "branch_end": false, "focused": ["patronage"], "card_last": 60, "smoke": true}, true)
	for arg in args:
		var parts := arg.split("=", true, 1)
		var key := parts[0]
		var value := parts[1] if parts.size() > 1 else ""
		match key:
			"--smoke":
				pass
			"--repeat":
				options["repeat"] = true
			"--months":
				options["months"] = clampi(int(value), 1, MONTHS_MAX)
			"--serials":
				options["serials"] = clampi(int(value), 1, 2)
			"--only-serials":
				options["only"] = _ints(value)
				for s in options["only"]:
					if int(s) < 1 or int(s) > 999:
						printerr("FAIL: --only-serials out of 1..999")
						return false
			"--regions":
				options["regions"] = clampi(int(value), 1, 6)
			"--styles", "--hard":
				var names := [] if value == "none" else Array(value.split(",", false))
				for s in names:
					if not PLAYERS.has(s) and not CONTROLS.has(s):
						printerr("FAIL: unknown style " + str(s))
						return false
				options[key.trim_prefix("--")] = names
			"--legacy":
				options["legacy"] = Array(value.split(",", false))
				for l in options["legacy"]:
					if not ["fresh", "maxed"].has(l):
						printerr("FAIL: unknown Legacy " + str(l))
						return false
			"--pair":
				if not ["all", "none"].has(value):
					printerr("FAIL: --pair must be all or none")
					return false
				options["pair"] = value == "all"
			"--branches":
				options["branches"] = clampi(int(value), 0, 24)
			"--branch-months":
				options["branch_months"] = clampi(int(value), 12, 120)
			"--branch-end":
				options["branch_end"] = value == "1"
			"--focused":
				var routes := []
				if value != "none":
					for name in value.split(",", false):
						var route := "patronage" if (name == "patronage" or (name.is_valid_int() and int(name) == F.SERIAL)) else \
							("rules82" if (name == "rules82" or (name.is_valid_int() and int(name) == RULES82_SERIAL)) else "")
						if route.is_empty():
							printerr("FAIL: --focused knows patronage (%d) and rules82 (%d)" % [F.SERIAL, RULES82_SERIAL])
							return false
						if not routes.has(route):
							routes.append(route)
				options["focused"] = routes
			"--card-serials":
				if value == "none":
					options["card_last"] = 0
				else:
					var span := value.split("-")
					options["card_first"] = maxi(1, int(span[0]))
					options["card_last"] = clampi(int(span[1]) if span.size() > 1 else int(span[0]), 0, 999)
			_:
				printerr("FAIL: unknown option " + arg)
				return false
	return true


# --- The P20 calibration player (run_p20_calibration.gd; M is the resolver of
# the slot it plays: P21Month or P20Month) ----------------------------------------

func _try(plan: Variant, edits: Dictionary) -> bool:
	var errors: Array[String] = []
	return edits.is_empty() or plan.apply_edits(edits, errors)


func _forecast(Mx: Variant, slot: Variant, plan: Variant) -> Dictionary:
	var errors: Array[String] = []
	return Mx.simulate(slot, plan.freeze(), errors)


## run_p20_calibration.gd _rank for the P18 cards (style: the base style).
@warning_ignore("integer_division")
func _p20_rank(slot: Variant, face: Dictionary, style: String) -> int:
	var id := str(face["id"])
	var p := P3.population_total(slot.town.population)
	var cap: Dictionary = slot.town.job_capacity()
	var storage: Dictionary = slot.town.storage_capacity()
	var stocks: Dictionary = slot.town.stocks
	var b: Dictionary = slot.town.buildings
	var food_need := P3.ceil_div(p * 45, 100)
	var v := 3
	match id:
		"farm": v = 12 + maxi(0, p - int(cap["food"]) * 3)
		"logging_camp": v = 9 + maxi(0, p - int(cap["wood"]) * 4)
		"quarry": v = 8 if int(stocks["stone"]) < 18 else 2
		"granary": v = 17 if int(storage["food"]) < food_need * 2 else 4
		"stockyard": v = 10 if int(storage["wood"]) < p else 3
		"market": v = 14 if int(b["market"]) < 1 else 5
		"cottages": v = 11 if int(slot.town.housing_units) * 4 < p + 8 else 1
		"sawmill": v = 10 if int(stocks["wood"]) > p / 2 and int(b["market"]) > 0 else 2
		"crop_rotation", "irrigation_canals", "irrigation_works": v = 19
		"felling_saws", "coppice_rights": v = 14
		"granary_vaults", "granary_upgrade", "root_cellars": v = 16
		"infirmary", "field_hospital": v = 15
		"builders_guild", "timber_framing", "rubble_footings": v = 11
		"market_upgrade", "merchant_league", "toll_charter", "master_millwright": v = 10
		"surveyors", "royal_charter", "patronage": v = 9
		"field_boundaries", "harvest_sheds", "water_meadows": v = 18
		"woodland_survey", "forest_stewardship", "foresters_guild": v = 15
		"vein_survey", "quarry_teams", "stonecutters_guild": v = 12
		"merchant_charter", "caravan_yard", "regional_fair": v = 13
		"shelterbelts", "stone_granaries", "grain_exchange", "timbered_quarries", "timber_merchants", "masons_exchange": v = 14
	if style.begins_with("spec_") and face["affinity"] == style.trim_prefix("spec_"):
		v += 16
	if style == "trade" and face["affinity"] == "trade_craft":
		v += 15
	if style == "taxfarm":
		v = 100 if id == "farm" else (20 if id == "logging_camp" else v)
	if style == "naive":
		return 0
	return v


func _stressed(slot: Variant) -> bool:
	return int(slot.political["unrest"]) >= 45 or int(slot.political["legitimacy"]) <= 35 or int(slot.town.hardship_streak) >= 2


func _church_rank(slot: Variant, id: String, ctx: Dictionary) -> int:
	if bool(ctx["no_control"]) and id == "open_control":
		return -100
	var style: String = ctx["style"]
	if style == "nochurch":
		return -100
	if style == "adaptive":
		match id:
			"church":
				return 9
			"almshouse":
				return 8 if int(slot.town.hardship_streak) > 0 else 6
			"chapter_house":
				return 7
			"open_control":
				return 12 if _stressed(slot) else -100
	return BIASED_RANK


func _rank(slot: Variant, face: Dictionary, ctx: Dictionary) -> int:
	var id := str(face["id"])
	if K.is_church(id):
		return _church_rank(slot, id, ctx)
	return _p20_rank(slot, face, str(ctx["base"]))


func _ids(view: Dictionary) -> Array:
	var out := []
	for face in view.get("cards", []):
		out.append(str(face["id"]))
	return out


func _best(slot: Variant, faces: Array, ctx: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	for face in faces:
		if bool(ctx["no_control"]) and str(face["id"]) == "open_control":
			continue
		if best.is_empty() or _rank(slot, face, ctx) > _rank(slot, best, ctx):
			best = face
	return best


func _first_of(hand: Array, order: Array) -> String:
	for id in order:
		if hand.has(id):
			return str(id)
	return str(hand[0])


func _oc_eligible(slot: Variant, threshold: int) -> bool:
	return K.blocker("open_control", slot.cards["ledger"], threshold, K.claims_of(slot.cards["history"])).is_empty()


## The chooser's decision on the shown hand: ["reroll"] or ["choose", id].
func _decision(slot: Variant, view: Dictionary, ctx: Dictionary) -> Array:
	var ids := _ids(view)
	var no_control: bool = ctx["no_control"]
	var can_reroll: bool = bool(view.get("can_reroll", false))
	var threshold: int = int(view["threshold"])
	match str(ctx["kind"]):
		"policy":
			var shown := ids.duplicate()
			if no_control:
				shown.erase("open_control")
			return ["choose", F.pick(shown, int(ctx["policy"]))]
		"rules82":
			# test_p21_rules.gd _decide: reroll for Open Control while it is eligible.
			var claims := K.claims_of(slot.cards["history"])
			if not no_control and int(claims["church"]) == 1 and int(claims["open_control"]) == 0 and threshold >= CONTROL_MIN \
					and not ids.has("open_control") and can_reroll:
				return ["reroll"]
			for id in RULES82_ORDER:
				if ids.has(id) and not (no_control and id == "open_control"):
					return ["choose", str(id)]
			return ["choose", str(ids[0])]
	var best := _best(slot, view["cards"], ctx)
	if can_reroll and str(ctx["base"]) == "adaptive" and _rank(slot, best, ctx) < 8:
		return ["reroll"]
	if can_reroll and bool(ctx["fish"]) and not no_control and _oc_eligible(slot, threshold) and not ids.has("open_control"):
		return ["reroll"]
	return ["choose", str(best["id"])]


## The card the independent branch takes from the same shown hand.
func _alternative(slot: Variant, view: Dictionary, ctx: Dictionary) -> String:
	var ids := _ids(view)
	ids.erase("open_control")
	match str(ctx["kind"]):
		"policy":
			return F.pick(ids, int(ctx["policy"]))
		"rules82":
			return _first_of(ids, RULES82_ORDER)
	return str(_best(slot, view["cards"], ctx)["id"])


## The approximate chance (parts per million) that a hand at threshold shows
## id of tier: 1 - (1 - tier odds x pool share) ^ weighted slots. An estimate
## (the exclusion of cards already in the hand and the tier fallbacks are
## ignored), summed over eligible hands to compare with the actual offers.
func _hand_ppm(id: String, tier: String, ledger: Dictionary, progression: Dictionary, threshold: int, claims: Dictionary, region: Dictionary) -> int:
	var odds: Dictionary = Cards.tier_odds(threshold, ledger, progression)
	var exc: int = int(odds["exceptional"])
	var adv: int = int(odds["advanced"])
	var pct: int = exc if tier == "exceptional" else (adv if tier == "advanced" else 100 - exc - adv)
	var share: int = K.pool_share_bp(id, tier, ledger, threshold, claims, region)
	var slots: int = Cards.HAND_SIZE - 1 - (0 if Cards.guaranteed_card(ledger, threshold).is_empty() else 1)
	var p: float = float(pct) / 100.0 * float(share) / 10000.0
	return int(round(1000000.0 * (1.0 - pow(1.0 - p, slots))))


func _new_hands() -> Dictionary:
	return {"hands": 0, "church_eligible": 0, "church_shown": 0, "church_ppm": 0, "church_first_month": 0, "church_first_threshold": 0,
		"oc_eligible": 0, "oc_shown": 0, "oc_ppm": 0, "oc_first_month": 0, "oc_first_threshold": 0, "any_eligible": 0}


## The card facts of one shown hand (and the fork point of a branch).
func _observe(slot: Variant, view: Dictionary, ctx: Dictionary) -> void:
	var h: Dictionary = ctx["hands"]
	var offer: Dictionary = Cards.pending(slot.cards)
	var threshold: int = int(offer["threshold"])
	var ledger: Dictionary = slot.cards["ledger"]
	var progression: Dictionary = slot.cards["progression"]
	var claims := K.claims_of(slot.cards["history"])
	var ids := _ids(view)
	var any := false
	for id in K.CHURCH_IDS:
		any = any or K.blocker(id, ledger, threshold, claims).is_empty()
	(ctx["eligible_at"] as Dictionary)["%d/%d" % [int(offer["index"]), (offer["hands"] as Array).size() - 1]] = any
	h["hands"] += 1
	h["any_eligible"] += 1 if any else 0
	if K.blocker("church", ledger, threshold, claims).is_empty():
		h["church_eligible"] += 1
		h["church_ppm"] += _hand_ppm("church", "common", ledger, progression, threshold, claims, slot.region())
	if ids.has("church"):
		h["church_shown"] += 1
		if int(h["church_first_month"]) == 0:
			h["church_first_month"] = int(slot.town.month)
			h["church_first_threshold"] = threshold
	if K.blocker("open_control", ledger, threshold, claims).is_empty():
		h["oc_eligible"] += 1
		h["oc_ppm"] += _hand_ppm("open_control", "exceptional", ledger, progression, threshold, claims, slot.region())
	if ids.has("open_control"):
		h["oc_shown"] += 1
		if int(h["oc_first_month"]) == 0:
			h["oc_first_month"] = int(slot.town.month)
			h["oc_first_threshold"] = threshold
		var mode: String = ctx["fork"]
		if (ctx["fork_point"] as Dictionary).is_empty() and (mode == "always" or (mode == "budget" and fork_budget > 0)):
			if mode == "budget":
				fork_budget -= 1
			ctx["fork_point"] = {"slot": slot, "month": int(slot.town.month), "threshold": threshold}


## Every waiting card of slot claimed by the chooser (Mx: P21Month or
## P20Month); null on a failed step.
func _choose(Mx: Variant, slot: Variant, ctx: Dictionary, observe: bool) -> Variant:
	var guard := 0
	while not Mx.offer_view(slot).is_empty():
		guard += 1
		if guard > 64:
			printerr("the offers do not end")
			return null
		var view: Dictionary = Mx.offer_view(slot)
		if observe:
			_observe(slot, view, ctx)
		var d := _decision(slot, view, ctx)
		var step: Variant = Mx.reroll(slot, view["token"]) if str(d[0]) == "reroll" else Mx.choose(slot, view["token"], str(d[1]))
		if not step.is_ok():
			printerr("card step failed ", step.get_errors())
			return null
		slot = step.get_state()
	return slot


## base: the P20 base style; goal: the plan delta (dumping, lowgrowth).
@warning_ignore("integer_division")
func _plan(Mx: Variant, slot: Variant, style: String, goal: String) -> Variant:
	var errors: Array[String] = []
	var plan: Variant = Mx.open_plan(slot, errors)
	if plan == null:
		return null
	if style == "naive":
		return plan
	var town: Variant = slot.town
	var p := P3.population_total(town.population)
	var stock: Dictionary = town.stocks
	var storage: Dictionary = town.storage_capacity()
	var m: Dictionary = slot.climate()
	var food_need := P3.ceil_div(p * 45, 100)
	var heat_need := P3.ceil_div(p * 10 * int(m["heating_pct"]), 10000)
	var heat_winter := P3.ceil_div(p * 20, 100)
	var winter := P13S._months_to_winter(int(m["month"]))
	var food_target := food_need * 115 / 100
	if winter > 0 and winter <= 4:
		food_target += maxi(0, mini(int(storage["food"]) * 9 / 10, food_need * 2) - int(stock["food"])) / winter
	var food_rate := maxi(1, P13S._food_rate(slot) * Geo.production_pct(slot.region(), "food") / 100)
	var wood_rate := maxi(1, P13S._wood_rate(slot) * Geo.production_pct(slot.region(), "wood") / 100)
	var fw := P3.ceil_div(food_target * 100, food_rate)
	if winter == 0 or int(stock["food"]) < food_need:
		fw = 1000
	var wood_target := heat_need + 10
	if winter > 0 and winter <= 4:
		wood_target += maxi(0, mini(int(storage["wood"]) * 9 / 10, heat_winter * 3) - int(stock["wood"])) / winter
	var ww := P3.ceil_div(wood_target * 100, wood_rate)
	var sw := 4 if int(stock["stone"]) < 40 else 2
	var tight: bool = int(stock["food"]) * 10 < food_need * 12 or int(town.hardship_streak) > 0
	var comfortable: bool = int(stock["food"]) >= food_need * 3 and int(stock["wood"]) >= heat_winter * 2 and int(slot.political["unrest"]) < 30
	P13S._stance(plan, "taxation", "normal" if style != "taxfarm" else ("high" if town.month < 13 else "very_high"))
	var immigration := ("closed" if tight else ("welcoming" if comfortable else "controlled")) if style != "taxfarm" else ("welcoming" if town.month <= 24 else "closed")
	if goal == "lowgrowth":
		# Control: a stagnant town (immigration always closed).
		immigration = "closed"
	P13S._stance(plan, "immigration", immigration)
	_try(plan, {P14.MILL_WORKERS_ID: 0, P14.MILL_COVER_ID: 0})
	P13S._staff(plan, slot, {"food": fw if style != "taxfarm" else 1000, "wood": ww, "stone": sw}, 6 if plan.get_policies()["immigration"] != "closed" else 3, 0)
	var edits := {}
	var first := _forecast(Mx, slot, plan)
	if not first.is_empty():
		for role in first["cover"]["roles"]:
			if int(role["absent"]) > 0:
				edits[P13S.PlanScript.cover_id(role["id"])] = int(role["absent"])
	_try(plan, edits)
	var trade := {}
	for good in ["food", "wood", "stone", "planks"]:
		trade.merge(P13S._order(good, "off", 0, 0, "normal", 0))
	if style != "taxfarm":
		if int(stock["food"]) < food_need * 2:
			trade.merge(P13S._order("food", "import", food_need * 2, 16, "high", 0), true)
		elif int(stock["food"]) > int(storage["food"]) * 8 / 10:
			trade.merge(P13S._order("food", "export", food_need * 2, 12, "normal", 0), true)
		if int(stock["wood"]) < heat_winter:
			trade.merge(P13S._order("wood", "import", heat_winter * 2 + 8, 12, "high", 0), true)
		elif int(stock["wood"]) > int(storage["wood"]) * 8 / 10:
			trade.merge(P13S._order("wood", "export", heat_winter * 2 + 8, 12, "normal", 0), true)
		if int(stock["stone"]) < 8:
			trade.merge(P13S._order("stone", "import", 20, 8, "normal", 0), true)
		elif int(stock["stone"]) > 40:
			trade.merge(P13S._order("stone", "export", 40, 12, "normal", 0), true)
	if goal == "dumping":
		# Control: sell the town's Food and Wood every month.
		trade.merge(P13S._order("food", "export", 0, 20, "high", 0), true)
		trade.merge(P13S._order("wood", "export", 0, 20, "high", 0), true)
	_try(plan, trade)
	return plan


# --- Contexts and openings -------------------------------------------------------------

func _ctx(kind: String, style: String, fork: String) -> Dictionary:
	var base := "taxfarm" if style == "taxfarm" else "adaptive"
	var goal := style if ["dumping", "lowgrowth"].has(style) else ""
	return {"kind": kind, "style": style, "base": base, "goal": goal, "plan": "calibration", "subsidy": int(SUBSIDY.get(style, 0)),
		"no_control": false, "fish": style == "fish", "policy": 0, "hands": _new_hands(), "eligible_at": {}, "fork": fork, "fork_point": {}}


func _focused_ctx(route: String) -> Dictionary:
	var ctx := _ctx("policy" if route == "patronage" else "rules82", route, "always")
	ctx["base"] = "adaptive"
	ctx["goal"] = ""
	ctx["plan"] = "guild"
	ctx["policy"] = F.POLICY
	ctx["subsidy"] = F.SUGGESTED_SUBSIDY if route == "patronage" else RULES82_SUBSIDY
	return ctx


## The same chooser, plan and subsidy with fresh counters (no fork).
func _branch_ctx(ctx: Dictionary, no_control: bool) -> Dictionary:
	var out := ctx.duplicate()
	out["no_control"] = no_control
	out["hands"] = _new_hands()
	out["eligible_at"] = {}
	out["fork"] = "none"
	out["fork_point"] = {}
	return out


func _unlocked(legacy: String) -> Dictionary:
	var unlocked := A.all_tier_one()
	if legacy == "maxed":
		for f in A.FAMILIES:
			unlocked[f] = A.MAX_TIER
	return unlocked


func _ranks(legacy: String) -> Array:
	var talents := Legacy.empty_ranks()
	var progression := Prog.empty_ranks()
	if legacy == "maxed":
		for k in talents:
			talents[k] = Legacy.MAX_RANK
		for k in progression:
			progression[k] = Prog.MAX_RANK
	return [talents, progression]


## The opening of serial (kind p21 or p20) with the Legacy, reseeded as the
## P20 calibration, both gates open, the level chosen and No Ambition by
## their real commits.
func _open(kind: String, serial: int, seed_value: int, legacy: String, level: String) -> Variant:
	var r := _ranks(legacy)
	var slot: Variant = S.open_p21(0, serial, r[0], r[1], _unlocked(legacy), D.open_gates()) if kind == "p21" \
		else P20Slot.open_p20(0, serial, r[0], r[1], _unlocked(legacy), D.open_gates())
	if slot == null:
		return null
	if seed_value != DEFAULT_SEED:
		slot.calendar["seed"] = seed_value
		slot.events = RngScript.from_seed(seed_value, CrisisRules.EVENT_STREAM)
		slot.rng = RngScript.from_seed(seed_value, P13Slot.POLITICAL_STREAM)
	var Mx: Variant = M if kind == "p21" else P20M
	var chosen: Variant = Mx.select_difficulty(slot, Mx.difficulty_event(Mx.difficulty_token(slot), level))
	if not chosen.is_ok():
		return null
	slot = chosen.get_state()
	var decided: Variant = Mx.select_ambition(slot, Mx.decline_event(Mx.ambition_token(slot)))
	if not decided.is_ok():
		return null
	slot = decided.get_state()
	return slot if slot.difficulty_level() == level else null


## The standing subsidy set once (its own commit) when affordable after the
## founding; null on a refused commit that the blocker allowed.
func _tend(slot: Variant, amount: int) -> Variant:
	if amount <= 0 or not slot.church_founded() or int(slot.church["subsidy"]) == amount or not M.subsidy_blocker(slot, amount).is_empty():
		return slot
	var changed: Variant = M.set_subsidy(slot, M.subsidy_event(M.church_token(slot), amount))
	if not changed.is_ok():
		printerr("subsidy commit failed ", changed.get_errors())
		return null
	return changed.get_state()


# --- One Seal and its checks -------------------------------------------------------------

func _new_stats() -> Dictionary:
	return {"shortages": 0, "hardship_peak": 0, "peak_pop": 0, "unrest_sum": 0, "peak_unrest": 0, "legitimacy_sum": 0, "min_legitimacy": Politics.VALUE_MAX,
		"risk_months": 0, "risk_sum": 0, "max_risk": 0, "high_unrest_months": 0, "church_months": 0, "hardship_months": 0, "failure_months": 0,
		"good_months": 0, "tithes": 0, "subsidies": 0, "charity": 0, "relief_unrest": 0, "relief_legitimacy": 0, "unpaid": 0, "support_sum": 0,
		"effect_good": 0, "effect_fail": 0, "unrest_relief": 0, "transition": 0, "saved": 0, "doomed": 0, "risk_delta": 0, "unaffordable": 0,
		"full": 0, "cred_min": -1, "cred_max": 0}


func _without_roll(month: Dictionary) -> Dictionary:
	var out := month.duplicate(true)
	out.erase("roll")
	out.erase("overthrown")
	return out


## The independent checks and measurements of one Seal (before: the slot
## that was sealed with frozen; state and outcome: the Seal's). Returns the
## month's facts for the branch series.
func _month_checks(before: Variant, frozen: Variant, state: Variant, outcome: Dictionary, stats: Dictionary, errors: Array[String]) -> Dictionary:
	var level: String = before.applied_level()
	var label := "run %d month %d" % [int(before.serial), int(before.town.month)]
	var record: Dictionary = outcome["record"]
	var politics: Dictionary = state.politics
	var report: Dictionary = outcome["church"]
	var hardened: Dictionary = D.politics_of(level, PoliticsRules.project_politics(before.political, record, state.policy_record))
	var shadow: Dictionary = _without_roll(hardened["month"])
	var roll: int = int(politics["roll"])
	var risk: int = int(politics["risk_bp"])
	var u: int = int(politics["unrest_after"])
	var l: int = int(politics["legitimacy_after"])
	if state.rng.get_draw_count() != before.rng.get_draw_count() + 1 or state.events.get_draw_count() != before.events.get_draw_count() + CrisisRules.GENERATION_CALLS:
		errors.append(label + ": not one political and nine event draws")
	if risk > Politics.RISK_CAP_BP or risk != Politics.risk_bp(u, l) or (u < Politics.SAFE_BELOW and risk != 0) or bool(politics["overthrown"]) != (roll < risk):
		errors.append(label + ": the risk is not P7's of the month (safe band, 50 % cap) or the roll does not decide it")
	if int(record["needs"]["food"]["unmet"]) > 0 or int(record["needs"]["heating"]["unmet"]) > 0:
		stats["shortages"] += 1
	stats["hardship_peak"] = maxi(int(stats["hardship_peak"]), int(state.town.hardship_streak))
	stats["peak_pop"] = maxi(int(stats["peak_pop"]), P3.population_total(state.town.population))
	stats["unrest_sum"] += u
	stats["legitimacy_sum"] += l
	stats["peak_unrest"] = maxi(int(stats["peak_unrest"]), u)
	stats["min_legitimacy"] = mini(int(stats["min_legitimacy"]), l)
	stats["high_unrest_months"] += 1 if u >= Politics.SAFE_BELOW else 0
	stats["max_risk"] = maxi(int(stats["max_risk"]), risk)
	if risk > 0:
		stats["risk_months"] += 1
		stats["risk_sum"] += risk
	var facts := {"roll": roll, "risk": risk, "shadow_risk": int(shadow["risk_bp"]), "unrest": u, "legitimacy": l, "overthrown": bool(politics["overthrown"]),
		"record": _j(record).sha256_text(), "church": not report.is_empty(), "failure": false, "effect": 0, "relief": 0, "support": 0, "transition": 0,
		"credibility": int(state.church["credibility"]), "status": str(state.church["status"])}
	if not before.church_founded():
		if not report.is_empty() or _j(_without_roll(politics)) != _j(shadow) or int(state.town.stocks["coin"]) != int(record["treasury"]["closing"]):
			errors.append(label + ": without a Church the month is not the P20 month")
		return facts
	stats["church_months"] += 1
	var stripped: Variant = before.duplicate_state()
	stripped.church = C.empty_block()
	var problems: Array[String] = []
	var economy: Dictionary = P20M._simulate(stripped, frozen, level, problems)
	if economy.is_empty() or _j(economy) != _j(record):
		errors.append(label + ": the month record is not the record of the same slot without its Church")
	if report.is_empty() or not C.report_errors(report).is_empty() or int(report["opening"]) != int(before.church["treasury"]) \
			or int(state.church["treasury"]) != int(report["closing"]):
		errors.append(label + ": the Church month is not a valid report from the Church's own treasury")
		return facts
	var totals: Dictionary = state.church["totals"]
	var coin: int = int(state.town.stocks["coin"])
	if int(state.church["treasury"]) != int(totals["tithes"]) + int(totals["subsidies"]) - int(totals["charity"]) \
			or coin != int(record["treasury"]["closing"]) - int(report["subsidy"]) or coin < 0:
		errors.append(label + ": the Church or the Lord's treasury does not balance")
	var now := _without_roll(politics)
	if now.size() != shadow.size():
		errors.append(label + ": the Church added or removed a political field")
	for key in shadow:
		if not ["unrest_after", "legitimacy_after", "risk_bp"].has(key) and _j(shadow[key]) != _j(now.get(key)):
			errors.append(label + ": the Church changed %s" % key)
			break
	var su: int = int(shadow["unrest_after"])
	if u > su or u < mini(int(shadow["unrest_before"]), su):
		errors.append(label + ": the Church raised Unrest or relieved it below the month's opening")
	if int(report["support_legitimacy"]) > 0 and l + int(report["transition_legitimacy"]) > C.LEGITIMACY_CEILING:
		errors.append(label + ": positive support lifted Legitimacy above the ceiling")
	var shadow_risk: int = int(shadow["risk_bp"])
	var effect: int = l - int(shadow["legitimacy_after"])
	var failure: bool = bool(report["lord_failure"])
	stats["saved"] += 1 if roll < shadow_risk and roll >= risk else 0
	stats["doomed"] += 1 if roll < risk and roll >= shadow_risk else 0
	stats["risk_delta"] += shadow_risk - risk
	stats["hardship_months"] += 1 if bool(report["hardship"]) else 0
	stats["failure_months" if failure else "good_months"] += 1
	stats["effect_fail" if failure else "effect_good"] += effect
	stats["tithes"] += int(report["tithe"])
	stats["subsidies"] += int(report["subsidy"])
	stats["charity"] += int(report["charity"])
	stats["relief_unrest"] += int(report["relief_unrest"])
	stats["relief_legitimacy"] += int(report["relief_legitimacy"])
	stats["unpaid"] += int(report["wanted_unrest"]) + int(report["wanted_legitimacy"]) - int(report["relief_unrest"]) - int(report["relief_legitimacy"])
	stats["support_sum"] += int(report["support"])
	stats["unrest_relief"] += su - u
	stats["transition"] += int(report["transition_legitimacy"])
	stats["unaffordable"] += 1 if str(report["subsidy_status"]) == "unaffordable" else 0
	stats["full"] += 1 if str(report["subsidy_status"]) == "full" else 0
	var cred: int = int(report["credibility_after"])
	stats["cred_min"] = cred if int(stats["cred_min"]) < 0 else mini(int(stats["cred_min"]), cred)
	stats["cred_max"] = maxi(int(stats["cred_max"]), cred)
	facts.merge({"failure": failure, "effect": effect, "relief": su - u, "support": int(report["support"]), "transition": int(report["transition_legitimacy"])}, true)
	return facts


## One Seal of slot with the context's plan: {state, outcome, values, facts}
## or {} (with an error).
func _seal(slot: Variant, ctx: Dictionary, stats: Dictionary, errors: Array[String]) -> Dictionary:
	var plan: Variant = Guild.suggested_plan(slot) if str(ctx["plan"]) == "guild" else _plan(M, slot, str(ctx["base"]), str(ctx["goal"]))
	if plan == null:
		errors.append("run %d: no plan in month %d" % [int(slot.serial), int(slot.town.month)])
		return {}
	var frozen: Variant = plan.freeze()
	var step: Variant = M.resolve(slot, frozen)
	if not step.is_ok():
		errors.append("run %d: Seal %d: %s" % [int(slot.serial), int(slot.town.month), step.get_errors()])
		return {}
	var state: Variant = step.get_state()
	var outcome: Dictionary = step.get_outcome()
	var facts := _month_checks(slot, frozen, state, outcome, stats, errors)
	return {"state": state, "outcome": outcome, "values": _j(plan.get_values()), "facts": facts}


# --- The no-Church pair ------------------------------------------------------------------

## The state of a P21 slot (or a P20 slot) without the identity, the card
## rules id and the Church; reduced: the card block only as its choices,
## ledger and milestones (after a legitimately different hand).
## The first offer is allocated during Seal, before _pair_cards compares
## resolved history. Check it now, and normalize only its legitimate draw.
func _pending_draw_diff(main: Variant, follower: Variant) -> int:
	var a: Array = main.cards["offer"]
	var b: Array = follower.cards["offer"]
	if _j(a) == _j(b):
		return 0
	if a.size() != b.size() or a.size() != 1:
		return -1
	var x: Dictionary = a[0]
	var y: Dictionary = b[0]
	if _j([x["index"], x["month"], x["threshold"]]) != _j([y["index"], y["month"], y["threshold"]]):
		return -1
	var hx: Array = x["hands"]
	var hy: Array = y["hands"]
	if hx.size() != 1 or hy.size() != 1 or hx[0].is_empty() or hy[0].is_empty():
		return -1
	var claims := K.claims_of(main.cards["history"])
	var ledger: Dictionary = main.cards["ledger"]
	var threshold := int(x["threshold"])
	var eligible := false
	for id in K.CHURCH_IDS:
		eligible = eligible or K.blocker(id, ledger, threshold, claims).is_empty()
	if not eligible:
		return -1
	# Hands are catalogue-ordered, not draw-ordered. Reproduce both exact
	# seeded draws with only the Church pool switched on/off.
	var on := K.draw_hand(main.serial, int(x["index"]), 0, threshold, ledger, main.region(), main.cards["progression"], [], claims, true)
	var off := K.draw_hand(main.serial, int(x["index"]), 0, threshold, ledger, main.region(), main.cards["progression"], [], claims, false)
	return 1 if _j(hx[0]) == _j(on) and _j(hy[0]) == _j(off) else -1


func _pair_norm(state: Variant, reduced: bool) -> String:
	var errors: Array[String] = []
	var d: Dictionary = state.to_dict_checked(errors)
	if d.is_empty():
		return "invalid: " + (errors[0] if not errors.is_empty() else "?")
	for key in ["format", "schema_version", "run_id", "church"]:
		d.erase(key)
	(d["town"] as Dictionary).erase("run_id")
	var cards: Dictionary = d["cards"]
	cards.erase("rules")
	if reduced:
		var chosen := []
		for e in cards["history"]:
			chosen.append([e["chosen"], e["month"], e["threshold"], e["target"]])
		d["cards"] = {"chosen": chosen, "ledger": cards["ledger"], "next_threshold": cards["next_threshold"], "peak": cards["peak"],
			"progression": cards["progression"], "queue": cards["queue"], "pending": (cards["offer"] as Array).size()}
	return _j(d)


## The card histories of the pair after both choosers: "" (same choices),
## "diverged: ..." (a legitimately different draw led the chooser to another
## card) or "fail: ..." (a hand differs where no Church card is eligible, or
## the same hands gave different decisions).
func _pair_cards(main: Variant, follower: Variant, ctx: Dictionary, pair: Dictionary) -> String:
	var hm: Array = main.cards["history"]
	var hf: Array = follower.cards["history"]
	var eligible: Dictionary = ctx["eligible_at"]
	for i in maxi(hm.size(), hf.size()):
		if i >= hm.size() or i >= hf.size():
			return "fail: the pair allocated a different number of milestones"
		var em: Dictionary = hm[i]
		var ef: Dictionary = hf[i]
		if int(em["threshold"]) != int(ef["threshold"]) or int(em["month"]) != int(ef["month"]):
			return "fail: milestone %d differs in threshold or month" % i
		var hands_m: Array = em["hands"]
		var hands_f: Array = ef["hands"]
		var differs := false
		for h in mini(hands_m.size(), hands_f.size()):
			if _j(hands_m[h]) != _j(hands_f[h]):
				if not bool(eligible.get("%d/%d" % [i, h], false)):
					return "fail: hand %d/%d differs where no Church card is eligible" % [i, h]
				differs = true
				var seen: Dictionary = pair["seen"]
				if not seen.has(i):
					seen[i] = true
					pair["hands_differed"] = int(pair["hands_differed"]) + 1
				break
		if differs and hands_m.size() != hands_f.size():
			return "diverged: at milestone %d (threshold %d) the eligible draw changed reroll decisions (%d vs %d hands)" % [i, int(em["threshold"]), hands_m.size(), hands_f.size()]
		if not differs and hands_m.size() != hands_f.size():
			return "fail: the same hands at milestone %d were decided differently" % i
		if str(em["chosen"]) != str(ef["chosen"]):
			if not differs:
				return "fail: the same hands at milestone %d led to different cards" % i
			return "diverged: at milestone %d (threshold %d, month %d) the new draw led to %s instead of %s" % [i, int(em["threshold"]), int(em["month"]),
				em["chosen"], ef["chosen"]]
	return ""


# --- One run ----------------------------------------------------------------------------------

func _card_row(slot: Variant, ctx: Dictionary) -> Dictionary:
	var history: Array = slot.cards["history"]
	var claims := K.claims_of(history)
	var founded_threshold := 0
	var control_threshold := 0
	for e in history:
		if str(e["chosen"]) == "church":
			founded_threshold = int(e["threshold"])
		elif str(e["chosen"]) == "open_control":
			control_threshold = int(e["threshold"])
	var row: Dictionary = (ctx["hands"] as Dictionary).duplicate()
	row.merge({"founded_month": K.month_of(history, "church"), "founded_threshold": founded_threshold, "controlled_month": K.month_of(history, "open_control"),
		"controlled_threshold": control_threshold, "claims": claims, "status_end": str(slot.church["status"]), "credibility_end": int(slot.church["credibility"]),
		"treasury_end": int(slot.church["treasury"]), "subsidy_commits": slot.church_commits()})
	return row


func _play(level: String, serial: int, seed_value: int, style: String, legacy: String) -> Dictionary:
	var head := {"level": level, "legacy": legacy, "seed": seed_value, "serial": serial, "style": style}
	var ctx := _ctx("style", style, "budget" if style != "nochurch" else "none")
	var main: Variant = _open("p21", serial, seed_value, legacy, level)
	var pair := {}
	if style in ["nochurch", "lowgrowth"] and bool(options["pair"]):
		pair = {"slot": _open("p20", serial, seed_value, legacy, level), "verdict": "identical", "hands_differed": 0, "seen": {}, "months": 0}
	if main == null or (not pair.is_empty() and pair["slot"] == null):
		failures += 1
		head["errors"] = ["opening or decision failed"]
		return head
	var errors: Array[String] = []
	var stats := _new_stats()
	var follower_ctx := _branch_ctx(ctx, false)
	for i in int(options["months"]):
		if main.is_finished():
			break
		main = _choose(M, main, ctx, true)
		if main == null:
			errors.append("card choice failed in month %d" % (i + 1))
			break
		var follow: bool = not pair.is_empty() and pair["slot"] != null
		if follow:
			pair["slot"] = _choose(P20M, pair["slot"], follower_ctx, false)
			var verdict := "fail: the P20 card choice failed" if pair["slot"] == null else _pair_cards(main, pair["slot"], ctx, pair)
			if verdict.begins_with("fail"):
				errors.append("pair: " + verdict)
				pair["verdict"] = "differs: " + verdict
				pair["slot"] = null
				follow = false
			elif verdict.begins_with("diverged"):
				pair["verdict"] = "draw_diverged " + verdict.trim_prefix("diverged: ")
				pair["slot"] = null
				follow = false
		main = _tend(main, int(ctx["subsidy"]))
		if main == null:
			errors.append("subsidy commit failed in month %d" % (i + 1))
			break
		var sealed := _seal(main, ctx, stats, errors)
		if sealed.is_empty():
			break
		if follow:
			var fs: Variant = pair["slot"]
			var fplan: Variant = _plan(P20M, fs, str(ctx["base"]), str(ctx["goal"]))
			var fstep: Variant = P20M.resolve(fs, fplan.freeze()) if fplan != null else null
			var o: Dictionary = sealed["outcome"]
			var state: Variant = sealed["state"]
			var reduced: bool = int(pair["hands_differed"]) > 0
			var reason := ""
			if fplan == null or _j(fplan.get_values()) != str(sealed["values"]):
				reason = "the plans differ"
			elif fstep == null or not fstep.is_ok():
				reason = "the P20 Seal failed"
			else:
				var fo: Dictionary = fstep.get_outcome()
				var next: Variant = fstep.get_state()
				if _j([o["record"], o["score"], o["difficulty"], o["ambition"]]) != _j([fo["record"], fo["score"], fo["difficulty"], fo["ambition"]]):
					reason = "the record, score, difficulty report or Ambition differ"
				elif not (o["church"] as Dictionary).is_empty():
					reason = "a Church report without a Church"
				elif _j([next.rng.to_dict(), next.events.to_dict(), next.total, next.status, next.final_score()]) != _j([state.rng.to_dict(), state.events.to_dict(),
						state.total, state.status, state.final_score()]):
					reason = "the streams, score or status differ"
				elif _pending_draw_diff(state, next) < 0:
					reason = "pending offer differs outside Church eligibility"
				elif _pair_norm(next, reduced or _pending_draw_diff(state, next) == 1) != _pair_norm(state, reduced or _pending_draw_diff(state, next) == 1):
					reason = "the state differs"
					var dp: Dictionary = JSON.parse_string(_pair_norm(next, reduced or _pending_draw_diff(state, next) == 1))
					var dm: Dictionary = JSON.parse_string(_pair_norm(state, reduced or _pending_draw_diff(state, next) == 1))
					for k in dm:
						if _j(dp.get(k)) != _j(dm[k]):
							reason += "; key " + str(k)
				else:
					pair["slot"] = next
					pair["months"] = int(pair["months"]) + 1
			if not reason.is_empty():
				errors.append("pair month %d: %s" % [int(main.town.month), reason])
				pair["verdict"] = "differs: month %d %s" % [int(main.town.month), reason]
				pair["slot"] = null
		main = sealed["state"]
	if main == null:
		failures += 1
		head["errors"] = errors
		return head
	if not pair.is_empty() and pair["slot"] != null:
		var fs: Variant = pair["slot"]
		var reduced: bool = int(pair["hands_differed"]) > 0
		if fs.status != main.status or fs.total != main.total or fs.sealed_months() != main.sealed_months() or _pair_norm(fs, reduced) != _pair_norm(main, reduced):
			errors.append("pair: the end state differs")
			pair["verdict"] = "differs: end state"
		elif main.is_finished() and _j(P20Book.record_of_p20(main)) != _j(P20Book.record_of_p20(fs)):
			errors.append("pair: the P21 record is not the P20 record")
			pair["verdict"] = "differs: record"
		elif int(pair["hands_differed"]) > 0:
			pair["verdict"] = "same_choices"
	var problems: Array[String] = main.validate()
	if not problems.is_empty():
		errors.append("the final slot does not validate: %s" % problems[0])
	if not errors.is_empty():
		failures += 1
	var eligible: bool = main.status == "overthrown"
	var row := head.duplicate()
	row.merge({"region": Geo.region_key(main.region()), "status": main.status, "capped": not eligible, "months": main.sealed_months(), "base_score": main.total,
		"final_score": main.final_score(), "lp": Legacy.award_lp(main.final_score()), "realized_lp": Legacy.award_lp(main.final_score()) if eligible else 0,
		"pop": P3.population_total(main.town.population), "peak": main.cards["peak"], "coin_end": int(main.town.stocks["coin"]),
		"cards": (main.cards["history"] as Array).size(), "chosen": _chosen(main), "pair": str(pair.get("verdict", "none")),
		"pair_months": int(pair.get("months", 0)), "pair_hands_differed": int(pair.get("hands_differed", 0)), "church": _card_row(main, ctx), "errors": errors})
	row.merge(stats)
	var point: Dictionary = ctx["fork_point"]
	if not point.is_empty():
		row["fork"] = {"month": point["month"], "threshold": point["threshold"]}
		row["_fork"] = {"point": point, "ctx": ctx}
	return row


func _chosen(slot: Variant) -> Array:
	var out := []
	for e in slot.cards["history"]:
		out.append(str(e["chosen"]))
	return out


# --- Branches from a real pending Open Control hand -----------------------------------------

## The town without its generation (did the alternative card change it?).
func _town_key(slot: Variant) -> String:
	var errors: Array[String] = []
	var d: Dictionary = slot.to_dict_checked(errors)
	var town: Dictionary = d.get("town", {})
	town.erase("generation")
	return _j(town)


## Play a branch on from slot: {series (the first --branch-months facts),
## state, stats, months, hands}.
func _follow(slot: Variant, ctx: Dictionary, errors: Array[String]) -> Dictionary:
	var series := []
	var stats := _new_stats()
	var i := 0
	while slot.sealed_months() < int(options["months"]) and not slot.is_finished():
		if i >= int(options["branch_months"]) and not bool(options["branch_end"]):
			break
		slot = _choose(M, slot, ctx, true)
		if slot == null:
			errors.append("branch: card choice failed")
			return {}
		slot = _tend(slot, int(ctx["subsidy"]))
		if slot == null:
			errors.append("branch: subsidy commit failed")
			return {}
		var sealed := _seal(slot, ctx, stats, errors)
		if sealed.is_empty():
			return {}
		if i < int(options["branch_months"]):
			series.append(sealed["facts"])
		slot = sealed["state"]
		i += 1
	return {"series": series, "state": slot, "stats": stats, "months": i, "hands": ctx["hands"]}


func _sum_series(series: Array, n: int) -> Dictionary:
	var out := {"good_months": 0, "fail_months": 0, "effect_good": 0, "effect_fail": 0, "transition": 0, "support": 0, "relief": 0, "risk_sum": 0,
		"risk_months": 0, "cred_end": 0, "legitimacy_end": 0, "unrest_end": 0}
	for k in mini(n, series.size()):
		var f: Dictionary = series[k]
		if bool(f["failure"]):
			out["fail_months"] += 1
			out["effect_fail"] += int(f["effect"])
		else:
			out["good_months"] += 1
			out["effect_good"] += int(f["effect"])
		out["transition"] += int(f["transition"])
		out["support"] += int(f["support"])
		out["relief"] += int(f["relief"])
		out["risk_sum"] += int(f["risk"])
		out["risk_months"] += 1 if int(f["risk"]) > 0 else 0
		out["cred_end"] = int(f["credibility"])
		out["legitimacy_end"] = int(f["legitimacy"])
		out["unrest_end"] = int(f["unrest"])
	return out


func _branch(point: Dictionary, ctx: Dictionary, head: Dictionary) -> Dictionary:
	var slot: Variant = point["slot"]
	var view: Dictionary = M.offer_view(slot)
	var errors: Array[String] = []
	var row := head.duplicate()
	var c_ctx := _branch_ctx(ctx, false)
	var i_ctx := _branch_ctx(ctx, true)
	var alt := _alternative(slot, view, i_ctx)
	var cred_before: int = int(slot.church["credibility"])
	var c_step: Variant = M.choose(slot, view["token"], "open_control")
	var i_step: Variant = M.choose(slot, view["token"], alt)
	if not c_step.is_ok() or not i_step.is_ok():
		failures += 1
		row["errors"] = ["the fork claims failed"]
		return row
	var c0: Variant = c_step.get_state()
	var i0: Variant = i_step.get_state()
	if not c0.church_controlled() or int(c0.church["credibility"]) != maxi(0, cred_before - C.CONTROL_CREDIBILITY_LOSS) \
			or int(c0.church["transition"]) != C.TRANSITION_MONTHS or i0.church_controlled():
		errors.append("fork: Open Control did not give control, -%d credibility and the transition, or the alternative did" % C.CONTROL_CREDIBILITY_LOSS)
	if K.blocker("open_control", c0.cards["ledger"], 400, c0.church_claims()).is_empty():
		errors.append("fork: Open Control is still claimable after it was claimed")
	var c_run := _follow(c0, c_ctx, errors)
	var i_run := _follow(i0, i_ctx, errors)
	if c_run.is_empty() or i_run.is_empty():
		failures += 1
		row["errors"] = errors
		return row
	var cs: Array = c_run["series"]
	var iss: Array = i_run["series"]
	var n := mini(cs.size(), iss.size())
	var rolls_same := true
	var diverged := 0
	for k in n:
		if int(cs[k]["roll"]) != int(iss[k]["roll"]):
			rolls_same = false
		if diverged == 0 and str(cs[k]["record"]) != str(iss[k]["record"]):
			diverged = k + 1
	if not rolls_same:
		errors.append("branch: the political rolls differ while both towns stand (not one shared stream)")
	var c_end: Variant = c_run["state"]
	var i_end: Variant = i_run["state"]
	if not c_end.church_controlled() or int((c_run["hands"] as Dictionary)["oc_shown"]) != 0:
		errors.append("branch: the controlled Church reverted or Open Control was offered again")
	if i_end.church_controlled():
		errors.append("branch: the independent branch became controlled")
	for s in [c_end, i_end]:
		var problems: Array[String] = s.validate()
		if not problems.is_empty():
			errors.append("branch: a final slot does not validate: %s" % problems[0])
	var out := {}
	for name in ["control", "independent"]:
		var run: Dictionary = c_run if name == "control" else i_run
		var end: Variant = run["state"]
		var finished: bool = end.status == "overthrown"
		var summary := _sum_series(run["series"], n)
		summary.merge({"months_after": int(run["months"]), "status": end.status, "capped": not finished, "sealed": end.sealed_months(),
			"base_score": end.total, "final_score": end.final_score(), "realized_lp": Legacy.award_lp(end.final_score()) if finished else 0,
			"credibility": int(end.church["credibility"]), "pop": P3.population_total(end.town.population), "saved": (run["stats"] as Dictionary)["saved"],
			"doomed": (run["stats"] as Dictionary)["doomed"], "oc_shown_after": int((run["hands"] as Dictionary)["oc_shown"])}, true)
		out[name] = summary
	row.merge({"fork_month": point["month"], "fork_threshold": point["threshold"], "credibility_before": cred_before, "alternative": alt,
		"alternative_changes_town": _town_key(i0) != _town_key(slot), "compared_months": n, "economy_diverged_month": diverged, "rolls_same": rolls_same,
		"control": out["control"], "independent": out["independent"], "errors": errors}, true)
	if not errors.is_empty():
		failures += 1
	return row


## A focused route walked from its practice opening (fresh, both gates
## closed) until the first shown hand holding Open Control: that slot and the
## context, or {} with the reason.
func _focused(route: String) -> Dictionary:
	var ctx := _focused_ctx(route)
	var serial: int = F.SERIAL if route == "patronage" else RULES82_SERIAL
	var slot: Variant = F.opening(0, serial)
	var errors: Array[String] = []
	var stats := _new_stats()
	for i in int(options["months"]):
		if slot == null or slot.is_finished():
			break
		slot = _choose(M, slot, ctx, true)
		if slot == null:
			break
		if not (ctx["fork_point"] as Dictionary).is_empty():
			return {"ctx": ctx, "serial": serial, "stats": stats, "errors": errors}
		slot = _tend(slot, int(ctx["subsidy"]))
		if slot == null:
			break
		var sealed := _seal(slot, ctx, stats, errors)
		if sealed.is_empty():
			break
		slot = sealed["state"]
	return {"reason": "no shown hand held Open Control before the town fell or --months", "serial": serial, "errors": errors}


# --- Card-level rarity -------------------------------------------------------------------------

func _rarity_walk(serial: int, legacy: String, fish: bool) -> Dictionary:
	var region := Geo.region_for_run(serial)
	var progression: Dictionary = _ranks(legacy)[1]
	var block := K.open_block(serial, region, progression, S.opening_population())
	if block.is_empty():
		return {}
	var errors: Array[String] = []
	var month := 1
	var cap: int = int(RARITY_CAPS.back())
	var out := {"church": 0, "founded": 0, "oc_eligible_hands": 0, "oc": 0, "hands": 0, "oc_ppm": 0, "rerolls": 0}
	var guard := 0
	while guard < 1000:
		guard += 1
		var offer := Cards.pending(block)
		if offer.is_empty():
			if int(block["next_threshold"]) > cap:
				break
			month += 1
			block = K.after_month(block, serial, region, int(block["next_threshold"]), month)
			if block.is_empty():
				return {}
			continue
		var threshold: int = int(offer["threshold"])
		if threshold > cap:
			break
		var hand: Array = (offer["hands"] as Array).back()
		var claims := K.claims_of(block["history"])
		out["hands"] += 1
		var oc_ok := K.blocker("open_control", block["ledger"], threshold, claims).is_empty()
		if oc_ok:
			out["oc_eligible_hands"] += 1
			out["oc_ppm"] += _hand_ppm("open_control", "exceptional", block["ledger"], progression, threshold, claims, region)
		if hand.has("church") and int(out["church"]) == 0:
			out["church"] = threshold
		if hand.has("open_control") and int(out["oc"]) == 0:
			out["oc"] = threshold
		if fish and oc_ok and not hand.has("open_control") and int(block["ledger"]["rerolls"]) > 0 and (offer["hands"] as Array).size() < Cards.HANDS_MAX:
			block = K.reroll(block, serial, region, errors)
			if block.is_empty():
				return {}
			out["rerolls"] += 1
			continue
		var card := _first_of(hand, RARITY_ORDER)
		var chosen := K.choose(block, serial, region, card, month, errors)
		if chosen.is_empty():
			return {}
		block = chosen["block"]
		if card == "church":
			out["founded"] = threshold
	return out


func _rarity() -> void:
	var first: int = options["card_first"]
	var last: int = options["card_last"]
	if last < first:
		return
	for legacy in ["fresh", "maxed"]:
		for fish in [false, true]:
			var walks := []
			for serial in range(first, last + 1):
				var w := _rarity_walk(serial, legacy, fish)
				if w.is_empty():
					failures += 1
					_emit("p21 rarity FAIL run=%d legacy=%s fish=%s: a draw failed" % [serial, legacy, str(fish)])
					return
				walks.append(w)
			var parts := PackedStringArray()
			for cap in RARITY_CAPS:
				var church := 0
				var founded := 0
				var oc := 0
				for w in walks:
					church += 1 if int(w["church"]) > 0 and int(w["church"]) <= int(cap) else 0
					founded += 1 if int(w["founded"]) > 0 and int(w["founded"]) <= int(cap) else 0
					oc += 1 if int(w["oc"]) > 0 and int(w["oc"]) <= int(cap) else 0
				parts.append("reach<=%d church_shown=%d founded=%d open_control_shown=%d" % [cap, church, founded, oc])
			var hands := 0
			var eligible := 0
			var ppm := 0
			var rerolls := 0
			for w in walks:
				hands += int(w["hands"])
				eligible += int(w["oc_eligible_hands"])
				ppm += int(w["oc_ppm"])
				rerolls += int(w["rerolls"])
			_emit("p21 rarity card-level legacy=%s fish=%s runs=%d (%d-%d) %s | hands=%d oc_eligible_hands=%d oc_expected_offers=%.2f rerolls=%d (conditional on the town reaching each milestone; not a per-run chance)" % [
				legacy, str(fish), walks.size(), first, last, " | ".join(parts), hands, eligible, ppm / 1000000.0, rerolls])


# --- Summaries ----------------------------------------------------------------------------------

@warning_ignore("integer_division")
func _stats(values: Array) -> String:
	if values.is_empty():
		return "n=0"
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0
	for v in sorted:
		total += int(v)
	var n := sorted.size()
	var median: float = float(sorted[n / 2]) if n % 2 == 1 else (float(sorted[n / 2 - 1]) + float(sorted[n / 2])) / 2.0
	return "n=%d mean=%.2f median=%.1f min=%d max=%d" % [n, float(total) / n, median, int(sorted[0]), int(sorted[n - 1])]


func _histogram(values: Array) -> String:
	var hist := {}
	for v in values:
		hist[int(v)] = int(hist.get(int(v), 0)) + 1
	var keys := hist.keys()
	keys.sort()
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%d:%d" % [k, hist[k]])
	return "{" + ",".join(parts) + "}"


func _ratio(a: int, b: int) -> float:
	return float(a) / float(b) if b != 0 else 0.0


func _sum(group: Array, key: String) -> int:
	var total := 0
	for r in group:
		total += int(r[key])
	return total


func _col(group: Array, key: String) -> Array:
	var out := []
	for r in group:
		out.append(int(r[key]))
	return out


func _church_col(group: Array, key: String, nonzero: bool) -> Array:
	var out := []
	for r in group:
		var v: int = int(r["church"][key])
		if not nonzero or v > 0:
			out.append(v)
	return out


func _church_sum(group: Array, key: String) -> int:
	var total := 0
	for r in group:
		total += int(r["church"][key])
	return total


func _select(rows: Array, style: String, legacy: String, level: String) -> Array:
	var out := []
	for r in rows:
		if (style.is_empty() or r.get("style") == style) and r.get("legacy") == legacy and r.get("level") == level and r.has("base_score"):
			out.append(r)
	return out


func _group_lines(style: String, legacy: String, level: String, group: Array) -> void:
	var tag := "style=%s legacy=%s level=%s" % [style, legacy, level]
	var capped := 0
	for r in group:
		capped += 1 if bool(r["capped"]) else 0
	var months := _sum(group, "months")
	_emit("p21 summary %s runs=%d capped=%d months %s base_score %s final_score %s realized_lp %s dist=%s" % [tag, group.size(), capped,
		_stats(_col(group, "months")), _stats(_col(group, "base_score")), _stats(_col(group, "final_score")), _stats(_col(group, "realized_lp")),
		_histogram(_col(group, "realized_lp"))])
	_emit("p21 economy %s shortage_months_per_100=%.2f hardship_peak %s peak_pop %s coin_end %s" % [tag, 100.0 * _ratio(_sum(group, "shortages"), months),
		_stats(_col(group, "hardship_peak")), _stats(_col(group, "peak_pop")), _stats(_col(group, "coin_end"))])
	_emit("p21 politics %s mean_unrest=%.2f mean_legitimacy=%.2f peak_unrest %s min_legitimacy %s risk_months=%d mean_risk_bp=%.1f max_risk_bp=%d high_unrest_months=%d" % [
		tag, _ratio(_sum(group, "unrest_sum"), months), _ratio(_sum(group, "legitimacy_sum"), months), _stats(_col(group, "peak_unrest")),
		_stats(_col(group, "min_legitimacy")), _sum(group, "risk_months"), _ratio(_sum(group, "risk_sum"), _sum(group, "risk_months")),
		_col(group, "max_risk").max() if not group.is_empty() else 0, _sum(group, "high_unrest_months")])
	var runs_church_shown := _church_col(group, "church_shown", true).size()
	var runs_oc_eligible := _church_col(group, "oc_eligible", true).size()
	var runs_oc_shown := _church_col(group, "oc_shown", true).size()
	_emit("p21 frequency %s runs=%d church_shown_runs=%d founded_runs=%d founded_month %s founded_threshold %s oc_eligible_runs=%d oc_shown_runs=%d controlled_runs=%d controlled_month %s controlled_threshold %s" % [
		tag, group.size(), runs_church_shown, _church_col(group, "founded_month", true).size(), _stats(_church_col(group, "founded_month", true)),
		_stats(_church_col(group, "founded_threshold", true)), runs_oc_eligible, runs_oc_shown, _church_col(group, "controlled_month", true).size(),
		_stats(_church_col(group, "controlled_month", true)), _stats(_church_col(group, "controlled_threshold", true))])
	_emit("p21 hands %s hands=%d any_church_eligible=%d church_eligible=%d church_shown=%d church_expected=%.2f oc_eligible=%d oc_shown=%d oc_expected=%.2f (expected: tier odds x pool share per eligible hand, approximate)" % [
		tag, _church_sum(group, "hands"), _church_sum(group, "any_eligible"), _church_sum(group, "church_eligible"), _church_sum(group, "church_shown"),
		_church_sum(group, "church_ppm") / 1000000.0, _church_sum(group, "oc_eligible"), _church_sum(group, "oc_shown"), _church_sum(group, "oc_ppm") / 1000000.0])
	var cm := _sum(group, "church_months")
	_emit("p21 church %s church_months=%d hardship=%d failure_months=%d good_months=%d tithes=%d subsidies=%d charity=%d relief_unrest=%d relief_legitimacy=%d unpaid=%d unrest_relief=%d support_per_month=%.3f effect_good=%d effect_fail=%d transition=%d saved=%d doomed=%d risk_delta_bp=%d unaffordable=%d full=%d credibility_end %s" % [
		tag, cm, _sum(group, "hardship_months"), _sum(group, "failure_months"), _sum(group, "good_months"), _sum(group, "tithes"), _sum(group, "subsidies"),
		_sum(group, "charity"), _sum(group, "relief_unrest"), _sum(group, "relief_legitimacy"), _sum(group, "unpaid"), _sum(group, "unrest_relief"),
		_ratio(_sum(group, "support_sum"), cm), _sum(group, "effect_good"), _sum(group, "effect_fail"), _sum(group, "transition"), _sum(group, "saved"),
		_sum(group, "doomed"), _sum(group, "risk_delta"), _sum(group, "unaffordable"), _sum(group, "full"), _stats(_church_col(group, "credibility_end", false))])


## style against nochurch on the same cells (serial, seed, Legacy, level).
## Their card choices differ by construction (a Church claim replaces another
## card), so the economy may differ; the in-month checks above isolate it.
func _compare(rows: Array, style: String, legacy: String, level: String) -> void:
	var mine := _select(rows, style, legacy, level)
	var base := _select(rows, "nochurch", legacy, level)
	var by := {}
	for r in base:
		by["%d/%d" % [r["serial"], r["seed"]]] = r
	var pairs := 0
	var longer := 0
	var shorter := 0
	var more_lp := 0
	var less_lp := 0
	var same_cards := 0
	var months := [0, 0]
	var lp := [0, 0]
	var shortages := [0, 0]
	var unrest := [0, 0]
	for r in mine:
		var key := "%d/%d" % [r["serial"], r["seed"]]
		if not by.has(key):
			continue
		var b: Dictionary = by[key]
		pairs += 1
		longer += 1 if int(r["months"]) > int(b["months"]) else 0
		shorter += 1 if int(r["months"]) < int(b["months"]) else 0
		more_lp += 1 if int(r["realized_lp"]) > int(b["realized_lp"]) else 0
		less_lp += 1 if int(r["realized_lp"]) < int(b["realized_lp"]) else 0
		same_cards += 1 if _j(r["chosen"]) == _j(b["chosen"]) else 0
		months[0] += int(r["months"])
		months[1] += int(b["months"])
		lp[0] += int(r["realized_lp"])
		lp[1] += int(b["realized_lp"])
		shortages[0] += int(r["shortages"])
		shortages[1] += int(b["shortages"])
		unrest[0] += int(r["unrest_sum"])
		unrest[1] += int(b["unrest_sum"])
	if pairs == 0:
		return
	_emit("p21 compare style=%s vs=nochurch legacy=%s level=%s cells=%d same_cards=%d months_ratio=%.3f realized_lp_ratio=%.3f lp_per_100_months %.2f/%.2f longer=%d shorter=%d more_lp=%d less_lp=%d shortages_per_100 %.2f/%.2f mean_unrest %.2f/%.2f" % [
		style, legacy, level, pairs, same_cards, _ratio(months[0], months[1]), _ratio(lp[0], lp[1]), 100.0 * _ratio(lp[0], months[0]),
		100.0 * _ratio(lp[1], months[1]), longer, shorter, more_lp, less_lp, 100.0 * _ratio(shortages[0], months[0]), 100.0 * _ratio(shortages[1], months[1]),
		_ratio(unrest[0], months[0]), _ratio(unrest[1], months[1])])


func _branch_summary(branches: Array) -> void:
	var tally := {"forks": 0, "control_longer": 0, "independent_longer": 0, "equal_months": 0, "control_more_lp": 0, "independent_more_lp": 0,
		"control_capped": 0, "independent_capped": 0, "rolls_same": 0}
	var sums := {"control": {}, "independent": {}}
	for b in branches:
		if not b.has("control"):
			continue
		tally["forks"] += 1
		var c: Dictionary = b["control"]
		var i: Dictionary = b["independent"]
		tally["control_longer"] += 1 if int(c["sealed"]) > int(i["sealed"]) else 0
		tally["independent_longer"] += 1 if int(c["sealed"]) < int(i["sealed"]) else 0
		tally["equal_months"] += 1 if int(c["sealed"]) == int(i["sealed"]) else 0
		tally["control_more_lp"] += 1 if int(c["realized_lp"]) > int(i["realized_lp"]) else 0
		tally["independent_more_lp"] += 1 if int(c["realized_lp"]) < int(i["realized_lp"]) else 0
		tally["control_capped"] += 1 if bool(c["capped"]) else 0
		tally["independent_capped"] += 1 if bool(i["capped"]) else 0
		tally["rolls_same"] += 1 if bool(b["rolls_same"]) else 0
		for name in ["control", "independent"]:
			var s: Dictionary = sums[name]
			var v: Dictionary = b[name]
			for key in ["good_months", "fail_months", "effect_good", "effect_fail", "transition", "support", "relief", "risk_sum", "saved", "doomed", "realized_lp"]:
				s[key] = int(s.get(key, 0)) + int(v[key])
	_emit("p21 branches %s" % _j(tally))
	for name in ["control", "independent"]:
		_emit("p21 branches %s totals %s" % [name, _j(sums[name])])


# --- The pass ---------------------------------------------------------------------------------

func _pass() -> Dictionary:
	lines = PackedStringArray()
	failures = 0
	fork_budget = int(options["branches"])
	var groups: Dictionary = {}
	var order: Array[String] = []
	if (options["only"] as Array).is_empty():
		for serial in range(1, 1000):
			var key := Geo.region_key(Geo.region_for_run(serial))
			if not groups.has(key):
				groups[key] = []
				order.append(key)
			if (groups[key] as Array).size() < int(options["serials"]):
				groups[key].append(serial)
			var ready := groups.size() == 6
			for g in groups.values():
				if (g as Array).size() < int(options["serials"]):
					ready = false
			if ready:
				break
		if groups.size() != 6 or not (groups[order[0]] as Array).has(FIRST_SERIAL):
			failures += 1
			_emit("p21 calibration FAIL: six region variants were not found")
			return {"digest": "", "failures": failures, "runs": 0, "branches": 0}
		order = order.slice(0, int(options["regions"]))
	else:
		for serial in options["only"]:
			var key := Geo.region_key(Geo.region_for_run(int(serial)))
			if not groups.has(key):
				groups[key] = []
				order.append(key)
			groups[key].append(int(serial))
	var matrix := {}
	for key in order:
		matrix[key] = groups[key]
	_emit("p21 calibration matrix months=%d serials=%d regions=%s church=%s cards=%s weights=%s gate=%d credibility=%d ceilings=%s control_loss=%d transition=%dx%d tithe_pct=%d charity_cost=%d relief=%d/%d/%d/%d subsidy_max=%d legitimacy_ceiling=%d branches=%d branch_months=%d branch_end=%s focused=%s pair=%s hard=%s" % [
		options["months"], options["serials"], _j(matrix), C.RULES_ID, K.RULES_ID, _j(_weights()), K.CHURCH_GATE, C.CREDIBILITY_START,
		_j(C.CREDIBILITY_CEILING), C.CONTROL_CREDIBILITY_LOSS, C.TRANSITION_MONTHS, C.TRANSITION_LEGITIMACY, C.TITHE_PCT, C.CHARITY_COST, C.RELIEF_PCT,
		C.RELIEF_UNREST_MAX, C.ALMSHOUSE_RELIEF_PCT, C.ALMSHOUSE_RELIEF_UNREST_MAX, C.SUBSIDY_MAX, C.LEGITIMACY_CEILING, options["branches"],
		options["branch_months"], str(options["branch_end"]), _j(options["focused"]), str(options["pair"]), _j(options["hard"])])
	var configs := []
	for style in PLAYERS:
		for legacy in ["fresh", "maxed"]:
			if (options["legacy"] as Array).has(legacy):
				configs.append([style, legacy])
	for style in CONTROLS:
		if (options["legacy"] as Array).has("fresh"):
			configs.append([style, "fresh"])
	if not (options["styles"] as Array).is_empty():
		var kept := []
		for c in configs:
			if (options["styles"] as Array).has(c[0]):
				kept.append(c)
		configs = kept
	var rows := []
	var branches := []
	var fork_rows := []
	for c in configs:
		for key in order:
			var serials: Array = matrix[key]
			for index in serials.size():
				var serial: int = serials[index]
				var seed_value := DEFAULT_SEED if index == 0 or not (options["only"] as Array).is_empty() else SECOND_SEED
				for level in LEVELS:
					if level == "hard" and (c[1] != "fresh" or not (options["hard"] as Array).has(c[0])):
						continue
					var t0 := Time.get_ticks_msec()
					var row := _play(level, serial, seed_value, c[0], c[1])
					if row.has("_fork"):
						fork_rows.append([row["_fork"], {"source": "matrix", "style": c[0], "legacy": c[1], "level": level, "serial": serial, "seed": seed_value}])
						row.erase("_fork")
					rows.append(row)
					_emit("p21 calibration run " + _j(row))
					if verbose:
						print("p21 timing style=%s legacy=%s level=%s serial=%d months=%d ms=%d" % [c[0], c[1], level, serial, int(row.get("months", 0)),
							Time.get_ticks_msec() - t0])
	for f in fork_rows:
		var t0 := Time.get_ticks_msec()
		var b := _branch(f[0]["point"], f[0]["ctx"], f[1])
		branches.append(b)
		_emit("p21 branch " + _j(b))
		if verbose:
			print("p21 timing branch serial=%d ms=%d" % [int(f[1]["serial"]), Time.get_ticks_msec() - t0])
	for route in options["focused"]:
		var t0 := Time.get_ticks_msec()
		var found := _focused(str(route))
		var head := {"source": "focused", "route": route, "serial": found["serial"], "style": route, "legacy": "fresh", "level": "normal"}
		if not found.has("ctx"):
			failures += 1
			head["errors"] = found.get("errors", [])
			head["reason"] = found.get("reason", "")
			_emit("p21 branch " + _j(head))
			continue
		var ctx: Dictionary = found["ctx"]
		var point: Dictionary = ctx["fork_point"]
		head["hands_before_fork"] = (ctx["hands"] as Dictionary).duplicate()
		if route == "patronage":
			var sim := F.simulate_route()
			head["practice_route"] = {"ok": sim["ok"], "controlled_month": sim["controlled_month"], "control_threshold": sim["control_threshold"],
				"guided_seals": sim["guided_seals"], "checkpoint_month": sim["checkpoint_month"], "checkpoint_population": sim["checkpoint_population"]}
			if int(sim["controlled_month"]) != int(point["month"]) or int(sim["control_threshold"]) != int(point["threshold"]):
				failures += 1
				head["errors"] = ["the fork is not the practice route's Open Control hand (month %d threshold %d vs %d %d)" % [int(point["month"]),
					int(point["threshold"]), int(sim["controlled_month"]), int(sim["control_threshold"])]]
		var b := _branch(point, ctx, head)
		branches.append(b)
		_emit("p21 branch " + _j(b))
		if verbose:
			print("p21 timing focused %s ms=%d" % [route, Time.get_ticks_msec() - t0])
	_rarity()
	for c in configs:
		for level in LEVELS:
			var group := _select(rows, c[0], c[1], level)
			if not group.is_empty():
				_group_lines(c[0], c[1], level, group)
	for legacy in ["fresh", "maxed"]:
		for level in LEVELS:
			for style in ["adaptive", "church", "fish", "taxfarm", "dumping", "lowgrowth"]:
				_compare(rows, style, legacy, level)
	var pairs := {"pairs": 0, "identical": 0, "same_choices": 0, "draw_diverged": 0, "differs": 0, "hands_differed": 0, "paired_months": 0}
	for r in rows:
		var v := str(r.get("pair", "none"))
		if v == "none":
			continue
		pairs["pairs"] += 1
		pairs["hands_differed"] += int(r["pair_hands_differed"])
		pairs["paired_months"] += int(r["pair_months"])
		for k in ["identical", "same_choices", "draw_diverged", "differs"]:
			if v.begins_with(k):
				pairs[k] += 1
	_emit("p21 pairs %s" % _j(pairs))
	_branch_summary(branches)
	var surviving := []
	for r in rows:
		if r.has("capped") and bool(r["capped"]):
			surviving.append("%s/%s/%s/%d" % [r["style"], r["legacy"], r["level"], int(r["serial"])])
	_emit("p21 surviving at the %d-month cap: %d %s" % [int(options["months"]), surviving.size(), _j(surviving)])
	var digest := "\n".join(lines).sha256_text()
	return {"digest": digest, "failures": failures, "runs": rows.size(), "branches": branches.size()}


func _weights() -> Dictionary:
	var out := {}
	for c in K.CHURCH_CARDS:
		out[c["id"]] = [c["tier"], c["weight"]]
	return out


func _initialize() -> void:
	var started := Time.get_ticks_msec()
	if not _parse_options():
		quit(1)
		return
	verbose = true
	var first := _pass()
	print("p21 calibration digest " + str(first["digest"]))
	var ok: bool = int(first["failures"]) == 0 and not str(first["digest"]).is_empty()
	if bool(options["repeat"]):
		verbose = false
		var second := _pass()
		var same: bool = str(second["digest"]) == str(first["digest"])
		print("p21 calibration repeat digest %s %s" % [second["digest"], "MATCH" if same else "DIFFERS"])
		ok = ok and same and int(second["failures"]) == 0
	print("p21 timing total ms=%d" % (Time.get_ticks_msec() - started))
	print("p21 calibration: %d runs, %d branches, %d failures" % [int(first["runs"]), int(first["branches"]), int(first["failures"])])
	quit(0 if ok else 1)
