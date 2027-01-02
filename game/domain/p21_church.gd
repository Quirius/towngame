class_name P21Church
extends RefCounted
## P21 Church and institutional credibility (docs/P21_CHURCH.md). Pure and
## deterministic: no storage, no random number, no UI. Every number here is
## PROVISIONAL (Stage C calibrates it).
##
## Religion is implicit in every settlement; there is no Faith or Piety value.
## A run has no Church until the optional founding card (P21Cards "church") is
## claimed; until then this block is the empty block and the month is exactly
## P20's. The block is never spent by the Lord: the Church's coin is its own.
##
## Status. none -> independent (the Church card) -> controlled (the rare
## Open Control card, irreversible). The status, the Almshouse and the Chapter
## house are a function of the canonical card history (P21State checks it).
##
## Credibility (0..100, persistent, separate from support): the founding sets
## CREDIBILITY_START. Each Seal moves it by at most CREDIBILITY_STEP_MAX:
##   +1 in a fully supplied month, +1 when the Church gave relief;
##   -1 when hardship asked for relief the Church could not pay in full;
##   -1 for a controlled Church in a month of the Lord's failure (hardship,
##      household diversion, debt or a burdensome tax);
## never rising above the ceiling (independent 80, controlled 60, Chapter
## house +10); above it (after Open Control) it erodes 1 a month toward it.
##
## Support (derived each month, never stored or spent):
##   independent  +1 fully supplied and nothing diverted, -1 hardship, -1 more
##                when the hardship recurs, the tax stance (very low/low +1,
##                high -1, very high -2), -2 diversion, -1 debt; within -3..3;
##   controlled   +2 (predictable alignment), 0 in a month of the Lord's
##                failure (it shares the blame; it never opposes).
## Its Legitimacy effect is in proportion to credibility, truncated toward 0:
##   effect = sign(support) x floor(|support| x credibility / 100)
## A positive effect never lifts Legitimacy above LEGITIMACY_CEILING (no
## passive Legitimacy farm); a negative one never below 0.
##
## Tithe (an abstract private economy; never the Lord's treasury, never a
## good): from the month's own record,
##   means       = floor((working x 80 + resting x 20) / 100)
##   subsistence = floor(means x 40 / 100)                (basic needs first)
##   residual    = max(0, means - subsistence - Lord's tax income)
##   factor_bp   = max(0, 10000 - 4 x hardship_bp)    (0 from 25 % unmet)
##   tithe       = min(TITHE_MAX, floor(floor(residual x 25 / 100) x
##                 factor_bp / 10000), TREASURY_MAX - opening)
## hardship_bp is the largest of the political month's food, heating and
## housing fractions. The households pay it from their residual means: it is
## recorded (means, subsistence, tax, residual, tithe) and never charged to
## the Lord or created from stock.
##
## Subsidy (voluntary, the Lord's): a standing monthly amount 0..SUBSIDY_MAX
## set by its own commit. At a Seal it is paid in full from the Lord's
## closing treasury only when that closing covers it (never into debt) and the
## Church treasury has room; otherwise nothing is paid ("unaffordable" or
## "full"). It is paid after the whole month (opening stock, housing,
## materials and import order untouched) and never buys support.
##
## Charity (automatic, only in a hardship month, political relief only):
##   wanted Unrest relief     = min(cap, round half up(rise x pct / 100))
##   wanted Legitimacy relief = min(1,   round half up(loss x pct / 100))
##   pct 25, cap 2; with the Almshouse pct 40, cap 3
## where rise and loss are the political month's own (after the Hard extras),
## so relief never undoes more than the month's change. Each relief point
## costs CHARITY_COST Coin of the Church's own funds (opening + tithe +
## subsidy); Unrest relief is bought first. No food, wood, housing, migration,
## production or score changes.
##
## Ledger: opening + tithe + subsidy - charity = closing, never below 0; the
## block's treasury is tithes + subsidies - charity over the run.
##
## Politics. The Church acts on the political month after the existing
## hardship, policy, debt and Hard effects and before the one overthrow roll:
## Unrest relief (never below the month's opening Unrest), Legitimacy relief,
## the support effect and, for TRANSITION_MONTHS Seals after Open Control,
## -TRANSITION_LEGITIMACY. It never raises Unrest, so the safe band (risk 0
## below Unrest 80) and the 50 % cap of P7 hold; the risk is P7's risk of the
## result. Without a Church the month is returned unchanged.
const Politics := preload("res://domain/p7_politics.gd")
const Tax := preload("res://domain/p12_policy.gd")
const Wire := preload("res://domain/p4_wire.gd")

const RULES_ID := "p21_church_v1"
const NONE := "none"
const INDEPENDENT := "independent"
const CONTROLLED := "controlled"
const STATUSES: Array[String] = ["none", "independent", "controlled"]
const STATUS_LABELS := {"none": "No Church", "independent": "Independent Church", "controlled": "Openly controlled Church"}
const BP_ONE := 10000

const CREDIBILITY_MAX := 100
const CREDIBILITY_START := 50
const CREDIBILITY_CEILING := {"independent": 80, "controlled": 60}
const CHAPTER_CEILING_BONUS := 10
const CHAPTER_CREDIBILITY_GAIN := 5
const CONTROL_CREDIBILITY_LOSS := 20
const CREDIBILITY_STEP_MAX := 2
const CREDIBILITY_EROSION := 1

const TRANSITION_MONTHS := 2
const TRANSITION_LEGITIMACY := 2

const SUPPORT_MAX := 3
const SUPPORT_SUPPLIED := 1
const SUPPORT_HARDSHIP := 1
const SUPPORT_RECURRING := 1
const SUPPORT_DIVERTED := 2
const SUPPORT_DEBT := 1
const SUPPORT_TAX := {"very_low": 1, "low": 1, "normal": 0, "high": -1, "very_high": -2}
const CONTROLLED_SUPPORT := 2
const LEGITIMACY_CEILING := 60

const MEANS_WORK_PER_100 := 80
const MEANS_IDLE_PER_100 := 20
const SUBSISTENCE_PCT := 40
const TITHE_PCT := 25
const TITHE_MAX := 40
const HARDSHIP_TITHE_SLOPE := 4

const TREASURY_MAX := 999
const SUBSIDY_MAX := 20
const SUBSIDY_COMMITS_MAX := 1000

const CHARITY_COST := 4
const RELIEF_PCT := 25
const ALMSHOUSE_RELIEF_PCT := 40
const RELIEF_UNREST_MAX := 2
const ALMSHOUSE_RELIEF_UNREST_MAX := 3
const RELIEF_LEGITIMACY_MAX := 1

const SUBSIDY_STATES: Array[String] = ["none", "paid", "unaffordable", "full"]
const ACTIONS: Array[String] = ["subsidy"]


# --- Schemas ----------------------------------------------------------------------

## One sealed month of the Church (the report and the saved last month).
static func report_schema() -> Dictionary:
	return {
		"charity": "nat", "closing": "nat", "credibility_after": "nat", "credibility_before": "nat", "hardship": "bool", "lord_closing": "int",
		"lord_failure": "bool", "means": "nat", "month": "nat", "opening": "nat", "planned": "nat", "relief_legitimacy": "nat", "relief_unrest": "nat",
		"residual": "nat", "status": "id", "subsidy": "nat", "subsidy_status": "id", "subsistence": "nat", "support": "int",
		"support_legitimacy": "int", "tax": "nat", "tithe": "nat", "tithe_factor_bp": "nat", "transition_legitimacy": "nat",
		"wanted_legitimacy": "nat", "wanted_unrest": "nat",
	}


static func totals_schema() -> Dictionary:
	return {"charity": "nat", "subsidies": "nat", "tithes": "nat"}


## founded / controlled: the town month of the card (0 = not yet); last: the
## last sealed month of the Church (0 or 1 entry); commits: subsidy commits.
static func block_schema() -> Dictionary:
	return {"almshouse": "bool", "chapter_house": "bool", "commits": "nat", "controlled": "nat", "credibility": "nat", "founded": "nat",
		"last": [report_schema(), 1], "rules": "id", "status": "id", "subsidy": "nat", "totals": totals_schema(), "transition": "nat",
		"treasury": "nat"}


static func event_schema() -> Dictionary:
	return {"action": "id", "amount": "nat", "generation": "nat"}


static func empty_block() -> Dictionary:
	return {"almshouse": false, "chapter_house": false, "commits": 0, "controlled": 0, "credibility": 0, "founded": 0, "last": [], "rules": RULES_ID,
		"status": NONE, "subsidy": 0, "totals": {"charity": 0, "subsidies": 0, "tithes": 0}, "transition": 0, "treasury": 0}


static func is_founded(block: Dictionary) -> bool:
	return str(block.get("status", NONE)) != NONE


static func is_controlled(block: Dictionary) -> bool:
	return str(block.get("status", NONE)) == CONTROLLED


static func last_of(block: Dictionary) -> Dictionary:
	var last: Array = block.get("last", [])
	return last[0] if not last.is_empty() else {}


static func ceiling_of(status: String, chapter_house: bool) -> int:
	if status == NONE:
		return 0
	return int(CREDIBILITY_CEILING[status]) + (CHAPTER_CEILING_BONUS if chapter_house else 0)


static func ceiling(block: Dictionary) -> int:
	return ceiling_of(str(block["status"]), bool(block["chapter_house"]))


# --- Card effects -----------------------------------------------------------------

## The block after claiming Church card id in town month ({} with errors when
## the card does not fit the block: the card rules refuse it first).
static func after_card(block: Dictionary, id: String, month: int, errors: Array[String]) -> Dictionary:
	var out := block.duplicate(true)
	match id:
		"church":
			if is_founded(block):
				errors.append("church: a Church is already founded")
				return {}
			out["status"] = INDEPENDENT
			out["founded"] = month
			out["credibility"] = CREDIBILITY_START
		"almshouse":
			if not is_founded(block) or bool(block["almshouse"]):
				errors.append("church: the Almshouse needs a founded Church and is claimed once")
				return {}
			out["almshouse"] = true
		"chapter_house":
			if not is_founded(block) or bool(block["chapter_house"]):
				errors.append("church: the Chapter house needs a founded Church and is claimed once")
				return {}
			out["chapter_house"] = true
			var c: int = block["credibility"]
			out["credibility"] = maxi(c, mini(ceiling_of(str(block["status"]), true), c + CHAPTER_CREDIBILITY_GAIN))
		"open_control":
			if str(block["status"]) != INDEPENDENT:
				errors.append("church: Open Control needs an independent Church")
				return {}
			out["status"] = CONTROLLED
			out["controlled"] = month
			out["credibility"] = maxi(0, int(block["credibility"]) - CONTROL_CREDIBILITY_LOSS)
			out["transition"] = TRANSITION_MONTHS
		_:
			errors.append("church: unknown Church card '%s'" % id)
			return {}
	return out


# --- Subsidy plan -----------------------------------------------------------------

## Why the standing subsidy cannot be set to amount now ("" when it can).
## lord_coin: the Lord's treasury of the open month.
static func subsidy_blocker(block: Dictionary, amount: int, lord_coin: int) -> String:
	if not is_founded(block):
		return "There is no Church to support yet."
	if amount < 0 or amount > SUBSIDY_MAX:
		return "The subsidy is 0 to %d Coin a month." % SUBSIDY_MAX
	if amount == int(block["subsidy"]):
		return "The subsidy is already %d Coin a month." % amount
	if int(block["commits"]) >= SUBSIDY_COMMITS_MAX:
		return "The subsidy cannot be changed again in this run."
	if amount > 0 and lord_coin < amount:
		return "The treasury holds %d Coin; a subsidy of %d is not affordable." % [lord_coin, amount]
	return ""


static func set_subsidy(block: Dictionary, amount: int, lord_coin: int, errors: Array[String]) -> Dictionary:
	var reason := subsidy_blocker(block, amount, lord_coin)
	if not reason.is_empty():
		errors.append("church: " + reason)
		return {}
	var out := block.duplicate(true)
	out["subsidy"] = amount
	out["commits"] = int(block["commits"]) + 1
	return out


# --- Month ------------------------------------------------------------------------

@warning_ignore("integer_division")
static func means_of(working: int, resting: int) -> int:
	return (maxi(0, working) * MEANS_WORK_PER_100 + maxi(0, resting) * MEANS_IDLE_PER_100) / 100


## The tithe pieces of a month: {means, subsistence, tax, residual,
## factor_bp, tithe} with opening the Church treasury before it.
@warning_ignore("integer_division")
static func tithe_of(working: int, resting: int, tax: int, hardship_bp: int, opening: int) -> Dictionary:
	var means := means_of(working, resting)
	var subsistence := means * SUBSISTENCE_PCT / 100
	var residual := maxi(0, means - subsistence - maxi(0, tax))
	var factor := maxi(0, BP_ONE - HARDSHIP_TITHE_SLOPE * maxi(0, hardship_bp))
	var tithe := mini(TITHE_MAX, (residual * TITHE_PCT / 100) * factor / BP_ONE)
	tithe = maxi(0, mini(tithe, TREASURY_MAX - opening))
	return {"factor_bp": factor, "means": means, "residual": residual, "subsistence": subsistence, "tax": maxi(0, tax), "tithe": tithe}


## The Legitimacy effect of support at credibility (truncated toward 0).
@warning_ignore("integer_division")
static func support_legitimacy(support: int, credibility: int) -> int:
	var amount := absi(support) * clampi(credibility, 0, CREDIBILITY_MAX) / 100
	return amount if support >= 0 else -amount


@warning_ignore("integer_division")
static func relief_wanted(amount: int, pct: int, cap: int) -> int:
	if amount <= 0:
		return 0
	return mini(cap, (amount * pct + 50) / 100)


## The facts of a political month the Church reads.
static func facts_of(record: Dictionary, policy_record: Dictionary, month: Dictionary) -> Dictionary:
	var stance: String = policy_record["plan"]["taxation"]
	var hardship: bool = not bool(month["fully_supplied"])
	var diverted: bool = int(month["diverted"]) > 0
	var indebted: bool = bool(record["treasury"]["indebted"])
	return {
		"diverted": diverted, "hardship": hardship,
		"hardship_bp": maxi(int(month["food_bp"]), maxi(int(month["heating_bp"]), int(month["housing_bp"]))),
		"indebted": indebted, "lord_closing": int(record["treasury"]["closing"]),
		"lord_failure": hardship or diverted or indebted or int(Tax.TAX_BURDEN[stance]) > 0,
		"recurring": hardship and int(month["streak_before"]) >= 1, "resting": int(record["tax"]["resting"]), "stance": stance,
		"tax": int(record["tax"]["income"]), "working": int(record["tax"]["working"]),
	}


static func support_of(status: String, facts: Dictionary) -> int:
	if status == CONTROLLED:
		return 0 if bool(facts["lord_failure"]) else CONTROLLED_SUPPORT
	if status != INDEPENDENT:
		return 0
	var s := 0
	if not bool(facts["hardship"]) and not bool(facts["diverted"]):
		s += SUPPORT_SUPPLIED
	if bool(facts["hardship"]):
		s -= SUPPORT_HARDSHIP
	if bool(facts["recurring"]):
		s -= SUPPORT_RECURRING
	s += int(SUPPORT_TAX[str(facts["stance"])])
	if bool(facts["diverted"]):
		s -= SUPPORT_DIVERTED
	if bool(facts["indebted"]):
		s -= SUPPORT_DEBT
	return clampi(s, -SUPPORT_MAX, SUPPORT_MAX)


## The Church's month on top of the political month (the P15 projection with
## the Hard extras, without the roll): {block (after the month), month (a copy
## with unrest_after, legitimacy_after and risk_bp of the result; no key added
## or removed), report ({} without a Church)}. town_month: the month sealed.
static func turn(block: Dictionary, record: Dictionary, policy_record: Dictionary, month: Dictionary, town_month: int) -> Dictionary:
	if not is_founded(block):
		return {"block": block.duplicate(true), "month": month.duplicate(true), "report": {}}
	var facts := facts_of(record, policy_record, month)
	return turn_with(block, facts, month, town_month)


## turn() from the facts (the reference and the tests drive it directly).
@warning_ignore("integer_division")
static func turn_with(block: Dictionary, facts: Dictionary, month: Dictionary, town_month: int) -> Dictionary:
	var status: String = block["status"]
	var hardship: bool = facts["hardship"]
	var opening: int = block["treasury"]
	var tithe := tithe_of(int(facts["working"]), int(facts["resting"]), int(facts["tax"]), int(facts["hardship_bp"]), opening)
	var planned: int = block["subsidy"]
	var lord_closing: int = facts["lord_closing"]
	var subsidy := 0
	var subsidy_status := "none"
	if planned > 0:
		if lord_closing < planned:
			subsidy_status = "unaffordable"
		elif opening + int(tithe["tithe"]) + planned > TREASURY_MAX:
			subsidy_status = "full"
		else:
			subsidy = planned
			subsidy_status = "paid"
	var available: int = opening + int(tithe["tithe"]) + subsidy
	var support := support_of(status, facts)
	var credibility: int = block["credibility"]
	var weighted := support_legitimacy(support, credibility)
	var rise := maxi(0, int(month["unrest_after"]) - int(month["unrest_before"]))
	var loss := maxi(0, int(month["legitimacy_before"]) + int(month["legitimacy_gain"]) - int(month["legitimacy_after"]))
	var want_u := 0
	var want_l := 0
	if hardship:
		var almshouse: bool = block["almshouse"]
		var pct := ALMSHOUSE_RELIEF_PCT if almshouse else RELIEF_PCT
		want_u = relief_wanted(rise, pct, ALMSHOUSE_RELIEF_UNREST_MAX if almshouse else RELIEF_UNREST_MAX)
		want_l = relief_wanted(loss, pct, RELIEF_LEGITIMACY_MAX)
	var points := available / CHARITY_COST
	var relief_u := mini(want_u, points)
	var relief_l := mini(want_l, points - relief_u)
	var charity := (relief_u + relief_l) * CHARITY_COST
	var closing := available - charity
	var unrest: int = int(month["unrest_after"]) - relief_u
	var legitimacy: int = mini(Politics.VALUE_MAX, int(month["legitimacy_after"]) + relief_l)
	var applied := 0
	if weighted > 0:
		applied = mini(weighted, maxi(0, LEGITIMACY_CEILING - legitimacy))
	elif weighted < 0:
		applied = -mini(-weighted, legitimacy)
	legitimacy += applied
	var transition := mini(TRANSITION_LEGITIMACY, legitimacy) if int(block["transition"]) > 0 else 0
	legitimacy -= transition
	var out := month.duplicate(true)
	if unrest != int(month["unrest_after"]) or legitimacy != int(month["legitimacy_after"]):
		out["unrest_after"] = unrest
		out["legitimacy_after"] = legitimacy
		out["risk_bp"] = Politics.risk_bp(unrest, legitimacy)
	var top := ceiling(block)
	var gain := 0
	var lost := 0
	if not hardship:
		gain += 1
	if relief_u + relief_l > 0:
		gain += 1
	if want_u + want_l > relief_u + relief_l:
		lost += 1
	if status == CONTROLLED and bool(facts["lord_failure"]):
		lost += 1
	var step := clampi(gain - lost, -CREDIBILITY_STEP_MAX, CREDIBILITY_STEP_MAX)
	var c := credibility
	if step > 0 and c < top:
		c = mini(top, c + step)
	elif step < 0:
		c = maxi(0, c + step)
	elif c > top:
		c = maxi(top, c - CREDIBILITY_EROSION)
	var report := {
		"charity": charity, "closing": closing, "credibility_after": c, "credibility_before": credibility, "hardship": hardship,
		"lord_closing": lord_closing, "lord_failure": bool(facts["lord_failure"]), "means": tithe["means"], "month": town_month, "opening": opening,
		"planned": planned, "relief_legitimacy": relief_l, "relief_unrest": relief_u, "residual": tithe["residual"], "status": status,
		"subsidy": subsidy, "subsidy_status": subsidy_status, "subsistence": tithe["subsistence"], "support": support, "support_legitimacy": applied,
		"tax": tithe["tax"], "tithe": tithe["tithe"], "tithe_factor_bp": tithe["factor_bp"], "transition_legitimacy": transition,
		"wanted_legitimacy": want_l, "wanted_unrest": want_u,
	}
	var next := block.duplicate(true)
	next["treasury"] = closing
	next["credibility"] = c
	next["transition"] = maxi(0, int(block["transition"]) - 1)
	next["totals"] = {"charity": int(block["totals"]["charity"]) + charity, "subsidies": int(block["totals"]["subsidies"]) + subsidy,
		"tithes": int(block["totals"]["tithes"]) + int(tithe["tithe"])}
	next["last"] = [report]
	return {"block": next, "month": out, "report": report}


# --- Validation -------------------------------------------------------------------

## Problems of one saved Church month (empty = consistent): its own ledger,
## the tithe re-derived from its pieces, the subsidy state, the charity cost
## and the relief bounds.
@warning_ignore("integer_division")
static func report_errors(r: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(r, report_schema(), "church.last", errors)) == TYPE_NIL:
		return errors
	if not [INDEPENDENT, CONTROLLED].has(r["status"]) or not SUBSIDY_STATES.has(r["subsidy_status"]):
		errors.append("church.last: unknown status")
		return errors
	if int(r["opening"]) + int(r["tithe"]) + int(r["subsidy"]) - int(r["charity"]) != int(r["closing"]) or int(r["closing"]) > TREASURY_MAX:
		errors.append("church.last: the Church ledger does not add up")
		return errors
	var means := int(r["means"])
	if int(r["subsistence"]) != means * SUBSISTENCE_PCT / 100 or int(r["residual"]) != maxi(0, means - int(r["subsistence"]) - int(r["tax"])) \
			or int(r["tithe_factor_bp"]) > BP_ONE:
		errors.append("church.last: the households' means do not add up")
		return errors
	var tithe := mini(TITHE_MAX, (int(r["residual"]) * TITHE_PCT / 100) * int(r["tithe_factor_bp"]) / BP_ONE)
	if int(r["tithe"]) != maxi(0, mini(tithe, TREASURY_MAX - int(r["opening"]))):
		errors.append("church.last: the tithe is not the households' tithe")
		return errors
	var paid := int(r["subsidy"])
	var planned := int(r["planned"])
	var state: String = r["subsidy_status"]
	var room: bool = int(r["opening"]) + int(r["tithe"]) + planned <= TREASURY_MAX
	var subsidy_ok: bool = (state == "paid" and paid == planned and planned > 0 and int(r["lord_closing"]) >= planned and room) \
		or (state == "none" and paid == 0 and planned == 0) \
		or (state == "unaffordable" and paid == 0 and planned > 0 and int(r["lord_closing"]) < planned) \
		or (state == "full" and paid == 0 and planned > 0 and int(r["lord_closing"]) >= planned and not room)
	if not subsidy_ok or planned > SUBSIDY_MAX:
		errors.append("church.last: the subsidy does not follow from the plan and the treasury")
		return errors
	var points := int(r["relief_unrest"]) + int(r["relief_legitimacy"])
	if int(r["charity"]) != points * CHARITY_COST or int(r["relief_unrest"]) > int(r["wanted_unrest"]) \
			or int(r["relief_legitimacy"]) > int(r["wanted_legitimacy"]) or int(r["wanted_unrest"]) > ALMSHOUSE_RELIEF_UNREST_MAX \
			or int(r["wanted_legitimacy"]) > RELIEF_LEGITIMACY_MAX or (not bool(r["hardship"]) and int(r["wanted_unrest"]) + int(r["wanted_legitimacy"]) > 0):
		errors.append("church.last: the charity does not fit its relief")
		return errors
	if absi(int(r["support"])) > SUPPORT_MAX or absi(int(r["support_legitimacy"])) > SUPPORT_MAX \
			or int(r["transition_legitimacy"]) > TRANSITION_LEGITIMACY or int(r["credibility_before"]) > CREDIBILITY_MAX \
			or int(r["credibility_after"]) > CREDIBILITY_MAX or absi(int(r["credibility_after"]) - int(r["credibility_before"])) > CREDIBILITY_STEP_MAX:
		errors.append("church.last: support, transition or credibility out of range")
	return errors


## Structural problems of a Church block (empty = consistent). The card
## history and the town are checked by P21State.
static func validate_block(block: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(block, block_schema(), "church", errors)) == TYPE_NIL:
		return errors
	var b: Dictionary = block
	if b["rules"] != RULES_ID:
		errors.append("church: unknown rules '%s'" % b["rules"])
		return errors
	if not STATUSES.has(b["status"]):
		errors.append("church: unknown status '%s'" % b["status"])
		return errors
	if b["status"] == NONE:
		if JSON.stringify(b, "", true) != JSON.stringify(empty_block(), "", true):
			errors.append("church: no Church was founded, so the Church holds nothing")
		return errors
	var totals: Dictionary = b["totals"]
	if int(b["founded"]) < 1 or int(b["credibility"]) > CREDIBILITY_MAX or int(b["treasury"]) > TREASURY_MAX or int(b["subsidy"]) > SUBSIDY_MAX \
			or int(b["commits"]) > SUBSIDY_COMMITS_MAX or int(b["transition"]) > TRANSITION_MONTHS:
		errors.append("church: values out of range")
		return errors
	if (b["status"] == CONTROLLED) != (int(b["controlled"]) > 0) or (int(b["controlled"]) > 0 and int(b["controlled"]) < int(b["founded"])) \
			or (int(b["transition"]) > 0 and b["status"] != CONTROLLED):
		errors.append("church: the control of the Church does not fit its status")
		return errors
	if int(b["treasury"]) != int(totals["tithes"]) + int(totals["subsidies"]) - int(totals["charity"]) or int(totals["charity"]) % CHARITY_COST != 0:
		errors.append("church: the treasury is not its tithes and subsidies less its charity")
		return errors
	var last := last_of(b)
	if not last.is_empty():
		errors.append_array(report_errors(last))
		if not errors.is_empty():
			return errors
		if int(last["closing"]) != int(b["treasury"]):
			errors.append("church: the treasury is not the last month's closing")
			return errors
		if int(last["month"]) < int(b["founded"]):
			errors.append("church: a Church month before its founding")
			return errors
	return errors


# --- Views ------------------------------------------------------------------------

## The interface view of a block: status, label, credibility and its ceiling,
## treasury, subsidy and its bounds, institutions, totals and the last month.
static func view(block: Dictionary) -> Dictionary:
	var status: String = block.get("status", NONE)
	return {"status": status, "label": str(STATUS_LABELS.get(status, "")), "founded": int(block.get("founded", 0)),
		"controlled": int(block.get("controlled", 0)), "credibility": int(block.get("credibility", 0)),
		"ceiling": ceiling_of(status, bool(block.get("chapter_house", false))), "treasury": int(block.get("treasury", 0)),
		"treasury_max": TREASURY_MAX, "subsidy": int(block.get("subsidy", 0)), "subsidy_max": SUBSIDY_MAX, "almshouse": bool(block.get("almshouse", false)),
		"chapter_house": bool(block.get("chapter_house", false)), "transition": int(block.get("transition", 0)),
		"totals": (block.get("totals", {}) as Dictionary).duplicate(), "last": last_of(block).duplicate(), "irreversible": status == CONTROLLED}
