extends RefCounted
## Short player texts of the P19 Ambition pages (docs/P19_AMBITIONS.md; pure:
## views in, text out). Every number comes from the controller's views
## (P19MonthController.get_ambition_view, get_ambition_timeline,
## get_trial_view, get_trial_card_hint, get_award, get_profile_view); nothing
## here decides an Ambition or derives its progress.
const Ambitions := preload("res://domain/p19_ambitions.gd")
const Cards := preload("res://domain/p18_cards.gd")
const Politics := preload("res://domain/p7_politics.gd")
const P16Text := preload("res://ui/p16_feedback.gd")
const LegacyFeedback := preload("res://ui/p11_feedback.gd")
const ChronicleFeedback := preload("res://ui/p10_feedback.gd")

const FAMILY_ICONS := {"thriving": "people", "local": "build", "trade": "coin", "specialization": "scales"}
## The regional effect rows ([kind, key]) each goal depends on most, so every
## goal shows its own short, factual hint of the revealed region (P16 rows).
const HINT_ROWS := {
	"thriving": [["production", "food"], ["crisis", "drought"], ["crisis", "epidemic"]],
	"local": [["production", "wood"], ["production", "stone"], ["crisis", "storms"]],
	"trade": [["capacity", "capacity"], ["demand", "food"], ["demand", "planks"], ["demand", "stone"], ["demand", "wood"]],
}
const HINT_NONE := {
	"thriving": "Here: no regional effect on food output, droughts or epidemics.",
	"local": "Here: no regional effect on wood or stone output, or storms.",
	"trade": "Here: no regional effect on trade capacity or market buyers.",
}
const TRIAL_FAMILY := "thriving"


static func label_of(family: String) -> String:
	return str(Ambitions.LABELS.get(family, ""))


static func tier_label(tier: int) -> String:
	return Ambitions.TIER_LABELS[tier - 1] if tier >= 1 and tier <= Ambitions.MAX_TIER else ""


static func signed(value: int) -> String:
	return ("+" if value > 0 else "") + ChronicleFeedback.number(value)


## "Thriving population I", "No Ambition" or "Not chosen yet".
static func title_line(view: Dictionary) -> String:
	match str(view.get("status", "")):
		"chosen":
			return "%s %s" % [view["label"], view["tier_label"]]
		"declined":
			return "No Ambition"
	return "Not chosen yet"


## The goal's progress from the derived view (one line).
static func progress_line(view: Dictionary) -> String:
	match str(view.get("status", "")):
		"pending":
			return "Choose one Ambition, or No Ambition, before the first card."
		"declined":
			return "No Ambition this run: the score and Legacy Points work as in P18."
	if bool(view.get("complete", false)):
		return "Complete in month %d: secured, whatever happens later." % int(view["complete_month"])
	var p: Dictionary = view["progress"]
	var t: Dictionary = view["target"]
	if str(view["family"]) == "trade":
		return "Net trade %s of %s Coin · %s to go." % [ChronicleFeedback.number(int(p["value"])), ChronicleFeedback.number(int(t["coin"])),
			ChronicleFeedback.number(int(view["remaining"]))]
	return "Streak %d of %d months · best %d." % [int(p["value"]), int(t["months"]), int(p["best"])]


## "3/6 months" or "80/150 Coin" (the Trial line).
static func progress_short(view: Dictionary) -> String:
	if str(view.get("status", "")) != "chosen":
		return title_line(view)
	var p: Dictionary = view["progress"]
	var t: Dictionary = view["target"]
	if str(view["family"]) == "trade":
		return "%s/%s Coin" % [ChronicleFeedback.number(int(p["value"])), ChronicleFeedback.number(int(t["coin"]))]
	return "%d/%d months" % [int(p["value"]), int(t["months"])]


## [filled, total] pips of the Overview bar (streak months, or tenths of the
## trade target).
@warning_ignore("integer_division")
static func pips(view: Dictionary) -> Array:
	if str(view.get("status", "")) != "chosen":
		return [0, 0]
	var p: Dictionary = view["progress"]
	var t: Dictionary = view["target"]
	if str(view["family"]) == "trade":
		var coin := maxi(1, int(t["coin"]))
		return [10 if bool(view["complete"]) else clampi(int(p["value"]) * 10 / coin, 0, 10), 10]
	var need := int(t["months"])
	return [clampi(int(p["value"]), 0, need), need]


## The secured line once complete ("" before).
static func secured_line(view: Dictionary, practice: bool) -> String:
	if not bool(view.get("complete", false)):
		return ""
	if practice:
		return "Secured in month %d (practice: no Legacy Points or unlock)." % int(view["complete_month"])
	var text := "Secured in month %d: +%s when this run ends in an overthrow" % [int(view["complete_month"]), LegacyFeedback.lp(int(view["reward_lp"]))]
	return text + (", and the next tier opens." if int(view["tier"]) < Ambitions.MAX_TIER else ".")


static func reward_line(view: Dictionary, practice: bool) -> String:
	if str(view.get("status", "")) != "chosen":
		return ""
	if practice:
		return "Practice: no Legacy Points and no tier unlock."
	var text := "Reward: +%s once when this run ends in an overthrow, on top of floor(score / 100). Abandoning forfeits it." % LegacyFeedback.lp(int(view["reward_lp"]))
	if int(view["tier"]) < Ambitions.MAX_TIER:
		text += " Completing it opens Tier %s of %s for later runs." % [tier_label(int(view["tier"]) + 1), view["label"]]
	return text


static func tradeoff_line(view: Dictionary) -> String:
	var family := str(view.get("family", ""))
	return ("Trade-off: " + str(Ambitions.TRADEOFFS[family])) if Ambitions.is_family(family) else ""


static func rule_line() -> String:
	return "Ambitions: progress counts only survived sealed months and is read from the Chronicle. Once complete it is secured; a later decline changes nothing. The same targets and rewards hold in every region."


# --- Selection ---------------------------------------------------------------------

## The region name; the relevant quantified trade-offs are on each goal card.
static func region_line(view: Dictionary) -> String:
	var region: Dictionary = view.get("region", {})
	return "%s · Regional effects on each goal below." % P16Text.title(region)


## A short, factual hint of the revealed region for one goal (never a promise).
static func region_hint(family: String, view: Dictionary) -> String:
	if family == "specialization":
		var names := PackedStringArray()
		for a in view.get("region_affinities", []):
			names.append(str(Cards.AFFINITY_LABELS.get(a, a)))
		if names.is_empty():
			return "Here: no identity is favoured; any can be recognized."
		return "Here: %s cards come a little more often." % " and ".join(names)
	var region: Dictionary = view.get("region", {})
	var parts := PackedStringArray()
	for row in (region.get("pros", []) as Array) + (region.get("cons", []) as Array):
		for want in HINT_ROWS.get(family, []):
			if str(row["kind"]) == str(want[0]) and str(row["key"]) == str(want[1]):
				parts.append(str(row["text"]))
	if parts.is_empty():
		return str(HINT_NONE.get(family, ""))
	return "Here: %s." % ", ".join(parts)


static func modal_intro(practice: bool, tight: bool) -> String:
	if practice:
		return "Practice: Tier I only, no Legacy Points or unlocks. Complete it before the Trial's deadline." if tight else \
			"Choose a Tier I goal and complete it before the deadline. Practice only; no Legacy rewards."
	if tight:
		return "One optional goal for this run; it cannot be changed or rerolled."
	return "Choose one optional goal. Locked for the run; completing it before defeat earns bonus LP and unlocks the next tier."


static func tier_text(tier: Dictionary, practice: bool) -> String:
	if practice:
		return "Tier %s: %s" % [tier["label"], tier["text"]]
	return "Tier %s · +%s: %s" % [tier["label"], LegacyFeedback.lp(int(tier["reward_lp"])), tier["text"]]


## The first locked tier of an option ("" when every tier is open).
static func locked_line(option: Dictionary, practice: bool) -> String:
	var open := int(option["unlocked"])
	if open >= Ambitions.MAX_TIER:
		return ""
	if practice:
		return "The Trial offers Tier I only."
	return "Tier %s opens after you complete Tier %s in a Normal run that ends in an overthrow." % [tier_label(open + 1), tier_label(open)]


static func trial_badge() -> String:
	return "Suggested: the Trial's plan and cards are tuned to this goal."


static func decline_note(practice: bool) -> String:
	if practice:
		return "No Ambition ends the Trial as failed."
	return "No Ambition plays this run exactly as P18."


static func choose_question(option: Dictionary, tier: int, practice: bool) -> String:
	var t: Dictionary = option["tiers"][tier - 1]
	var text := "Commit to %s %s for this run? %s Trade-off: %s" % [option["label"], tier_label(tier), t["text"], option["tradeoff"]]
	if practice:
		return text + " Practice only: no Legacy Points or unlock. This cannot be changed for this attempt; Restart challenge opens the choice again."
	text += " Reward: +%s when this run ends in an overthrow, on top of floor(score / 100)" % LegacyFeedback.lp(int(t["reward_lp"]))
	if tier < Ambitions.MAX_TIER:
		text += ", and Tier %s opens" % tier_label(tier + 1)
	return text + ". Abandoning the run forfeits both. This cannot be changed or rerolled for this run."


static func decline_question(practice: bool) -> String:
	if practice:
		return "Play the Trial with No Ambition? The Trial needs an Ambition, so this attempt ends as failed. This cannot be changed for this attempt; Restart challenge opens the choice again."
	return "Play this run with No Ambition? No Ambition reward and no tier unlock this run; the score and Legacy Points work exactly as in P18. This cannot be changed for this run."


static func decided_line(view: Dictionary) -> String:
	if str(view.get("status", "")) == "chosen":
		return "Ambition chosen: %s. %s" % [title_line(view), view["text"]]
	return "No Ambition for this run."


static func seal_hint_pending() -> String:
	return "Choose this run's Ambition, or No Ambition, then claim the first card."


# --- Chronicle and report -------------------------------------------------------------

## One counted month of the timeline (row: its Chronicle row for the date).
static func timeline_line(entry: Dictionary, row: Dictionary, view: Dictionary) -> String:
	var when: String = ChronicleFeedback.short_date(int(row["index"])) if row.has("index") else "Month %d" % int(entry["month"])
	var t: Dictionary = view["target"]
	var text := ""
	if str(view["family"]) == "trade":
		text = "%s: net trade %s Coin, total %s of %s" % [when, signed(int(entry["net"])), ChronicleFeedback.number(int(entry["value_after"])),
			ChronicleFeedback.number(int(t["coin"]))]
	else:
		text = "%s: %s, streak %d of %d" % [when, "counts" if bool(entry["qualifies"]) else "does not count", int(entry["value_after"]), int(t["months"])]
	if bool(entry["complete"]):
		text += " · complete, secured"
	return text


## The Ambition row of a Seal report from its outcome (before and after).
static func report_line(outcome: Dictionary, view: Dictionary) -> String:
	if str(view.get("status", "")) != "chosen" or not outcome.has("before") or not outcome.has("after"):
		return ""
	var before: Dictionary = outcome["before"]
	var after: Dictionary = outcome["after"]
	if int(before["complete_month"]) > 0:
		return "%s: already complete and secured." % title_line(view)
	if int(after["complete_month"]) > 0:
		return "%s complete this month: secured." % title_line(view)
	var t: Dictionary = view["target"]
	if str(view["family"]) == "trade":
		return "%s: net trade %s → %s of %s Coin." % [title_line(view), ChronicleFeedback.number(int(before["value"])), ChronicleFeedback.number(int(after["value"])),
			ChronicleFeedback.number(int(t["coin"]))]
	return "%s: streak %d → %d of %d months." % [title_line(view), int(before["value"]), int(after["value"]), int(t["months"])]


# --- Run end and Legacy ---------------------------------------------------------------

## What the ended run's Ambition did (complete: the tier it opens).
static func outcome_line(view: Dictionary) -> String:
	match str(view.get("status", "")):
		"declined":
			return "No Ambition this run."
		"chosen":
			if bool(view["complete"]):
				if int(view["tier"]) < Ambitions.MAX_TIER:
					return "%s was complete in month %d: Tier %s of %s is now open." % [title_line(view), int(view["complete_month"]), tier_label(int(view["tier"]) + 1),
						view["label"]]
				return "%s was complete in month %d (the highest tier)." % [title_line(view), int(view["complete_month"])]
			return "%s was not complete: no Ambition reward and no new tier." % title_line(view)
	return ""


## The final result: floor(score / 100) plus the Ambition reward, once.
static func award_line(award: Dictionary, view: Dictionary, preview: int, final_state: String, balance: int) -> String:
	if final_state == "saved" and not award.is_empty():
		var total := int(award["lp"])
		var bonus := int(award.get("ambition_lp", 0))
		var text := "Final score %s earned %s once: %s from the score" % [ChronicleFeedback.number(int(award["score"])), LegacyFeedback.lp(total),
			LegacyFeedback.lp(total - bonus)]
		if bonus > 0:
			text += " + %s for %s %s" % [LegacyFeedback.lp(bonus), label_of(str(award["ambition"])), tier_label(int(award["ambition_tier"]))]
		return text + " (balance %s). %s Spend it on talents before your next settlement." % [LegacyFeedback.lp(balance), outcome_line(view)]
	if final_state == "pending":
		return "The final score is saved, but its %s (Ambition reward included) are not saved yet. Save them again before the next settlement." % LegacyFeedback.lp(maxi(0, preview))
	return ""


static func practice_record_line() -> String:
	return "Practice only: no record, no Legacy Points and no Ambition tier."


static func abandon_question(serial: int, total: int, view: Dictionary) -> String:
	var ambition := ""
	if str(view.get("status", "")) == "chosen":
		ambition = " It also forfeits %s: no Ambition reward and no tier unlock, even if it is already complete." % title_line(view)
	return "Abandon Normal run %d? An abandoned run earns no record and no Legacy Points, and its %s are not kept.%s The next settlement starts in March 1250 with your current talents. Closing the game, Back or another menu never abandons a run." % [
		serial, ChronicleFeedback.points(total), ambition]


## The open tiers of one goal (Legacy screen).
static func tier_status(family: String, open: int) -> String:
	if open >= Ambitions.MAX_TIER:
		return "%s: all three tiers open (+1, +2, +3 LP)." % label_of(family)
	var tiers: String = "Tier I" if open <= 1 else "Tiers I-%s" % tier_label(open)
	return "%s: %s open. Complete Tier %s in a Normal run that ends in an overthrow to open Tier %s." % [label_of(family), tiers, tier_label(open), tier_label(open + 1)]


static func legacy_total(view: Dictionary) -> String:
	return "Ambition rewards: %s of the %s earned. Tiers open only from completed Ambitions of saved run records; abandoned and practice runs open none." % [
		LegacyFeedback.lp(int(view.get("ambition_lp", 0))), LegacyFeedback.lp(int(view.get("earned", 0)))]


static func last_run_line(award: Dictionary) -> String:
	var total := int(award["lp"])
	var bonus := int(award.get("ambition_lp", 0))
	var text := "Last finished run %d: final score %s, earned %s" % [int(award["serial"]), ChronicleFeedback.number(int(award["score"])), LegacyFeedback.lp(total)]
	if bonus > 0:
		text += " (%s from the score + %s for %s %s)" % [LegacyFeedback.lp(total - bonus), LegacyFeedback.lp(bonus), label_of(str(award["ambition"])),
			tier_label(int(award["ambition_tier"]))]
	return text + "."


static func objective(region: Dictionary) -> String:
	return "Endless P19 run in %s: the P18 rules (milestone cards, specializations, the P16 economy, region and crises) plus one optional Ambition chosen after the region reveal. Milestones and survived years score; an overthrow ends the run, is recorded and earns floor(score / 100) Legacy Points plus a completed Ambition's reward once in your P19 profile. Abandoning forfeits both. At Unrest %d or more every Seal carries a chance of overthrow." % [
		region.get("label", "your region"), Politics.SAFE_BELOW]


static func objective_short() -> String:
	return "Grow, claim cards, pursue your Ambition, survive. Overthrow awards Legacy Points."


# --- Ambition Trial (practice) ----------------------------------------------------------

static func trial_short(trial: Dictionary, view: Dictionary) -> String:
	var family := label_of(str(trial.get("family", "")))
	match str(trial.get("status", "")):
		"complete":
			return "Trial complete: %s I secured in month %d." % [family, int((trial["progress"] as Dictionary)["complete_month"])]
		"overthrown":
			return "Trial over: you were overthrown. Restart to try again."
		"failed":
			if str(view.get("status", "")) == "declined":
				return "Trial failed: No Ambition was chosen. Restart to try again."
			return "Trial failed: month %d came before %s I was complete. Restart to try again." % [int(trial["deadline"]), family]
	if bool(trial.get("pending", false)):
		return "Choose a Tier I Ambition to start; complete it before month %d." % int(trial["deadline"])
	return "%s I · %s · %d months left." % [family, progress_short(view), int(trial["months_left"])]


static func trial_goal(trial: Dictionary, view: Dictionary) -> String:
	return "Ambition Trial (practice): run %d in %s, the same region and hands every attempt. Choose one Tier I Ambition and complete it before month %d. The suggested plan and suggested cards are tuned to %s I only; other Ambitions can be chosen but have no tuned route. No Legacy Points, records or tier unlocks." % [
		int(trial["serial"]), (view.get("region", {}) as Dictionary).get("label", "its region"), int(trial["deadline"]), label_of(str(trial["recommended"]))]


## The suggested route line ("" before a choice or without an Ambition).
static func trial_guide(trial: Dictionary) -> String:
	var family := str(trial.get("family", ""))
	if not Ambitions.is_family(family) or str(trial.get("status", "")) != "active":
		return ""
	if family == str(trial["recommended"]):
		return "Suggested route (tuned to %s I): prepare the suggested plan each month and claim the suggested card when it is in the hand." % label_of(family)
	return "No suggested route for %s: the Trial's plan and cards are tuned to %s I only. Plan this goal yourself." % [label_of(family), label_of(str(trial["recommended"]))]


static func trial_end(trial: Dictionary) -> String:
	match str(trial.get("status", "")):
		"complete":
			return "The Ambition Trial is complete. Restart challenge to play it again."
		"failed":
			return "The Ambition Trial has ended (failed). Restart challenge to try again."
		"overthrown":
			return "You were overthrown in the Ambition Trial. Practice only: Restart challenge or Try again."
	return ""


## The card dialog's suggested card ("" when none is suggested).
static func card_hint_line(hint: Dictionary) -> String:
	var card := str(hint.get("card", ""))
	if card.is_empty():
		return ""
	return "Suggested for the %s I route: %s." % [label_of(TRIAL_FAMILY), hint["label"]]


static func trial_restart_question() -> String:
	return "Restart the Ambition Trial? This attempt is discarded; the same region and hands return and the Ambition is open again. Practice only: your Normal settlement and Legacy are not touched."


static func trial_again_question() -> String:
	return "Start the Ambition Trial again from its first month? Practice only: nothing is recorded."
