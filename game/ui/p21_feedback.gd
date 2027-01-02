extends RefCounted
## P21 player texts (docs/P21_CHURCH.md): the Church card, the subsidy, the
## Church cards' faces, the report rows and the Holy Patronage practice.
## Every number comes from the controller's views. Charity is always named as
## political relief paid from the Church's own coin: it never delivers food,
## wood or homes, and never meets a need.
const Church := preload("res://domain/p21_church.gd")
const K := preload("res://domain/p21_cards.gd")

const ICON := "policy"
const CONTROL_ICON := "warn"
const TRADEOFFS := {
	"church": "Trade-off: an independent voice. It backs good rule and opposes hardship, heavy taxes and debt, weighted by its credibility.",
	"almshouse": "Trade-off: hard months cost the Church more of its own coin; relief stays political (no food, wood or homes).",
	"chapter_house": "Trade-off: a more credible Church also weighs more when it opposes you.",
	"open_control": "Trade-off: steady backing (+2, or 0 when you fail) but credibility -20, ceiling 60, Legitimacy -2 at each of the next 2 Seals. It can never be undone.",
}


static func signed(n: int) -> String:
	return ("+%d" % n) if n > 0 else str(n)


# --- Overview: the Church card -------------------------------------------------------

static func title(view: Dictionary) -> String:
	return str(view.get("label", ""))


static func credibility_chip(view: Dictionary) -> String:
	return "Credibility %d/%d" % [int(view["credibility"]), int(view["ceiling"])]


static func treasury_chip(view: Dictionary) -> String:
	return "Church coin %d" % int(view["treasury"])


static func subsidy_chip(view: Dictionary) -> String:
	return "Subsidy %d/month" % int(view["subsidy"]) if int(view["subsidy"]) > 0 else "No subsidy"


static func transition_chip(view: Dictionary) -> String:
	return "Transition: %d Seal%s" % [int(view["transition"]), "" if int(view["transition"]) == 1 else "s"] if int(view["transition"]) > 0 else ""


## The open month if sealed with the current plan (the forecast Church month).
static func forecast_line(view: Dictionary) -> String:
	var f: Dictionary = view.get("forecast", {})
	if f.is_empty():
		return ""
	var parts := PackedStringArray(["Tithe ~%d" % int(f["tithe"])])
	match str(f["subsidy_status"]):
		"paid":
			parts.append("subsidy +%d" % int(f["subsidy"]))
		"unaffordable":
			parts.append("subsidy %d not paid (your treasury would not cover it)" % int(f["planned"]))
		"full":
			parts.append("subsidy %d not paid (Church coin full)" % int(f["planned"]))
	parts.append("support %s" % signed(int(f["support"])))
	return "This month: " + ", ".join(parts) + "."


## The politics of the forecast Church month ("" when it changes nothing).
static func relief_line(view: Dictionary) -> String:
	var f: Dictionary = view.get("forecast", {})
	if f.is_empty():
		return ""
	var parts := PackedStringArray()
	if int(f["relief_unrest"]) + int(f["relief_legitimacy"]) > 0:
		parts.append("charity eases Unrest -%d, Legitimacy +%d for %d Church coin" % [int(f["relief_unrest"]), int(f["relief_legitimacy"]), int(f["charity"])])
	elif int(f["wanted_unrest"]) + int(f["wanted_legitimacy"]) > 0:
		parts.append("charity wanted but the Church has too little coin")
	if int(f["support_legitimacy"]) != 0:
		parts.append("support %s Legitimacy" % signed(int(f["support_legitimacy"])))
	if int(f["transition_legitimacy"]) > 0:
		parts.append("transition -%d Legitimacy" % int(f["transition_legitimacy"]))
	if parts.is_empty():
		return ""
	return "Forecast: " + "; ".join(parts) + "."


static func last_line(view: Dictionary) -> String:
	var r: Dictionary = view.get("last", {})
	if r.is_empty():
		return "No month sealed with the Church yet."
	return "Last month: %d + tithe %d + subsidy %d - charity %d = %d Church coin; credibility %d -> %d; support %s (Legitimacy %s)." % [
		int(r["opening"]), int(r["tithe"]), int(r["subsidy"]), int(r["charity"]), int(r["closing"]), int(r["credibility_before"]),
		int(r["credibility_after"]), signed(int(r["support"])), signed(int(r["support_legitimacy"]))]


static func tithe_line(r: Dictionary) -> String:
	if r.is_empty():
		return ""
	return "Tithe: households' means %d - basic needs %d - your tax %d = %d; %d%% of it%s = %d (never your coin or goods)." % [int(r["means"]),
		int(r["subsistence"]), int(r["tax"]), int(r["residual"]), Church.TITHE_PCT,
		(" at %d%% for hardship" % (int(r["tithe_factor_bp"]) / 100)) if int(r["tithe_factor_bp"]) < Church.BP_ONE else "", int(r["tithe"])]


static func rules_lines(view: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	out.append("The Church's coin is its own: you may add a voluntary subsidy (0-%d a month, paid only if your closing treasury covers it), never withdraw it." % Church.SUBSIDY_MAX)
	out.append("Charity is political relief only: in a hardship month it eases Unrest and Legitimacy for %d Church coin a point; food, wood and homes are unchanged." % Church.CHARITY_COST)
	if bool(view.get("irreversible", false)):
		out.append("Openly controlled (irreversible): it backs you predictably but shares your failures, with lower credibility.")
	else:
		out.append("Independent: support follows hardship, taxation and your conduct, scaled by credibility; a subsidy never buys it.")
	return out


static func subsidy_note(blocker: String) -> String:
	return blocker


# --- Treasury and report -----------------------------------------------------------------

## The Lord's treasury chip with the forecast subsidy paid after the month.
static func treasury_chip_after(coin: int, closing: int, f: Dictionary) -> String:
	if f.is_empty() or int(f["subsidy"]) <= 0:
		return ""
	return "Coin %d → %d after %d to the Church" % [coin, closing - int(f["subsidy"]), int(f["subsidy"])]


static func treasury_note(closing: int, f: Dictionary) -> String:
	if f.is_empty():
		return ""
	if int(f["subsidy"]) > 0:
		return "Your Coin closes at %d after the %d Coin Church subsidy (%d before it)." % [closing - int(f["subsidy"]), int(f["subsidy"]), closing]
	if str(f["subsidy_status"]) == "unaffordable":
		return "The %d Coin Church subsidy is not paid this month: your closing treasury would not cover it." % int(f["planned"])
	return ""


static func report_rows(r: Dictionary) -> Array:
	var rows := []
	if r.is_empty():
		return rows
	rows.append(["church_coin", "coin", "muted", "Church coin %d → %d: tithe +%d, subsidy +%d, charity -%d." % [int(r["opening"]), int(r["closing"]), int(r["tithe"]),
		int(r["subsidy"]), int(r["charity"])]])
	if int(r["subsidy"]) > 0:
		rows.append(["church_lord", "coin", "muted", "Your treasury closed at %d after paying the %d Coin subsidy (the month's record shows %d before it)." % [
			int(r["lord_closing"]) - int(r["subsidy"]), int(r["subsidy"]), int(r["lord_closing"])]])
	elif str(r["subsidy_status"]) != "none":
		rows.append(["church_lord", "warn", "warn", "The %d Coin subsidy was not paid (%s)." % [int(r["planned"]),
			"your closing treasury did not cover it" if str(r["subsidy_status"]) == "unaffordable" else "Church coin was full"]])
	if int(r["relief_unrest"]) + int(r["relief_legitimacy"]) > 0:
		rows.append(["church_charity", "scales", "gain", "Charity (political relief, not goods): Unrest -%d, Legitimacy +%d for %d Church coin." % [
			int(r["relief_unrest"]), int(r["relief_legitimacy"]), int(r["charity"])]])
	if int(r["wanted_unrest"]) + int(r["wanted_legitimacy"]) > int(r["relief_unrest"]) + int(r["relief_legitimacy"]):
		rows.append(["church_short", "warn", "warn", "The Church could not pay all the relief it wanted."])
	var support := "Support %s at credibility %d: Legitimacy %s." % [signed(int(r["support"])), int(r["credibility_before"]), signed(int(r["support_legitimacy"]))]
	if int(r["transition_legitimacy"]) > 0:
		support += " Transition of control: Legitimacy -%d." % int(r["transition_legitimacy"])
	rows.append(["church_support", "scales", "gain" if int(r["support_legitimacy"]) > 0 else ("warn" if int(r["support_legitimacy"]) < 0 else "muted"), support])
	rows.append(["church_credibility", "policy", "muted", "Credibility %d → %d." % [int(r["credibility_before"]), int(r["credibility_after"])]])
	return rows


static func detail_subsidy_row(subsidy: int, closing: int) -> String:
	return "Church subsidy paid after this month: -%d Coin; your treasury closed at %d." % [subsidy, closing - subsidy]


## The politics chip of the forecast Church month ("" when nothing moves).
static func politics_chip(f: Dictionary) -> String:
	if f.is_empty():
		return ""
	var legitimacy := int(f["relief_legitimacy"]) + int(f["support_legitimacy"]) - int(f["transition_legitimacy"])
	var parts := PackedStringArray()
	if legitimacy != 0:
		parts.append("Legitimacy %s" % signed(legitimacy))
	if int(f["relief_unrest"]) > 0:
		parts.append("Unrest -%d" % int(f["relief_unrest"]))
	return ("Church: " + ", ".join(parts)) if not parts.is_empty() else ""


# --- Card faces ----------------------------------------------------------------------------

static func face_tier(face: Dictionary) -> String:
	if bool(face.get("irreversible", false)):
		return "%s · rare · irreversible" % face["tier_label"]
	return "%s · institution" % face["tier_label"]


static func face_kind(face: Dictionary) -> String:
	return "Institution · %s · no building, no goods" % face["affinity_label"]


static func face_text(face: Dictionary) -> String:
	return "%s\n%s" % [face["text"], TRADEOFFS.get(str(face["id"]), "")]


static func choose_question(face: Dictionary) -> String:
	if bool(face.get("irreversible", false)):
		return "Take open control of the Church? %s\nThe other two cards are forfeited. This cannot be undone: no card, month or reload returns the Church to independence." % TRADEOFFS["open_control"]
	return "Claim %s? %s\n%s\nThe other two cards are forfeited. This cannot be undone." % [face["label"], face["text"], TRADEOFFS.get(str(face["id"]), "")]


static func choose_ok(face: Dictionary) -> String:
	return "Take control" if bool(face.get("irreversible", false)) else "Claim " + str(face["label"])


static func claimed_line(label: String, text: String) -> String:
	return "Claimed %s: %s" % [label, text]


# --- Holy Patronage ------------------------------------------------------------------------

static func kicker() -> String:
	return "Holy Patronage · practice"


static func short(view: Dictionary) -> String:
	match str(view.get("status", "")):
		"complete":
			return "Complete: Church founded, supported, charitable, then openly controlled."
		"overthrown":
			return "Overthrown: the town removed its Lord."
		"unprepared":
			return "Not prepared yet: Retry or reopen the challenge."
	var left := 0
	for o in view.get("objectives", []):
		if not bool(o["done"]):
			left += 1
	return "%d of 5 steps left · month %d" % [left, int(view.get("open_month", 0))]


static func objectives(view: Dictionary) -> String:
	var lines := PackedStringArray()
	for o in view.get("objectives", []):
		lines.append("%s %s" % ["Done ·" if bool(o["done"]) else "To do ·", o["label"]])
	return "\n".join(lines)


## The next step before the Seal (suggested, never forced).
static func guide(view: Dictionary) -> String:
	if str(view.get("status", "")) != "active":
		return ""
	if not bool(view.get("on_route", false)):
		return "%s Other choices stay valid, but no route to Open Control is promised; Restart returns to it." % view.get("deviation", "")
	var next: Dictionary = view.get("next", {})
	if not next.is_empty():
		return "Suggested card: %s at %d residents." % [next["label"], int(next["threshold"])]
	var subsidy: Dictionary = view.get("subsidy", {})
	if bool(view.get("founded", false)) and int(subsidy.get("current", 0)) == 0:
		return "Suggested: set a subsidy of %d Coin, then Prepare suggested plan and Seal." % int(subsidy.get("suggested", 0))
	if bool(view.get("controlled", false)) and int(view.get("transition", 0)) > 0:
		return "Seal the transition: -2 Legitimacy at each of the next %d Seals." % int(view["transition"])
	return "Before each Seal: Prepare suggested plan. The route meets Open Control at %d residents (rare; only in these seeded hands)." % int(view.get("control_threshold", 0))


static func goal(view: Dictionary) -> String:
	return ("A fixed Normal run warmed to %d residents by real Seals and seeded cards. Found the independent Church, pay a voluntary subsidy, let its charity ease a hardship month, then claim the rare Open Control card (the seeded hands offer it at %d residents) and seal its two transition months. Charity eases Unrest and Legitimacy only; it never delivers goods. " +
		"Practice only: no Legacy Points, records or achievements.") % [int(view.get("church_threshold", 0)), int(view.get("control_threshold", 0))]


static func end_line(view: Dictionary) -> String:
	match str(view.get("status", "")):
		"complete":
			return "Holy Patronage complete. The Church stays openly controlled for good; Restart to play it again."
		"overthrown":
			return "The Holy Patronage ended in an overthrow. Restart to try again."
	return ""


static func card_guide(view: Dictionary) -> String:
	var next: Dictionary = view.get("next", {})
	if next.is_empty():
		return ""
	if bool(next["in_hand"]):
		return "Practice route: claim %s (the route never rerolls)." % next["label"]
	return "%s is not in this hand; the verified route is left." % next["label"]


static func restart_question() -> String:
	return "Restart the Holy Patronage from its prepared start? This attempt is archived, not deleted; the region and hands are the same. Practice only: your Normal settlement and Legacy are not touched."


static func again_question() -> String:
	return "Start the Holy Patronage again from its prepared start? The same region and hands. Practice only: nothing is recorded."


static func practice_record_line() -> String:
	return "Practice only: no record, no Legacy Points and no achievement."


static func challenge_entry() -> Array:
	return ["holy_patronage", "Holy Patronage", "P21 · CHURCH", "", "holy_patronage", "crown",
		"A fixed Normal run warmed to the Church milestone by real Seals and seeded cards. Found the Church, fund it, see its charity in a hard month, then claim the rare Open Control card and live through its transition. Suggested plan, subsidy and cards are optional. Practice only: no Legacy Points, records or achievements.",
		"Found, fund and finally control the Church (practice)."]
