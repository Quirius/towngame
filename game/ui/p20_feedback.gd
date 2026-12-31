extends RefCounted
## Short player texts of the P20 difficulty pages (docs/P20_DIFFICULTY.md;
## pure: views in, text out). Every number comes from the controller's views
## (P20MonthController.get_difficulty_view, get_score_view, get_world_pressure,
## get_political_forecast, the Seal outcome's difficulty report, get_records,
## get_award, get_profile_view, get_trial_view); nothing here decides a
## difficulty, applies a factor or derives a score. The only score multiplier
## shown is the difficulty's (Normal x1, Hard x1.5): since P12 the score has
## no World Pressure multiplier.
const Difficulty := preload("res://domain/p20_difficulty.gd")
const Ambitions := preload("res://domain/p19_ambitions.gd")
const Politics := preload("res://domain/p7_politics.gd")
const P19Text := preload("res://ui/p19_feedback.gd")
const LegacyFeedback := preload("res://ui/p11_feedback.gd")
const ChronicleFeedback := preload("res://ui/p10_feedback.gd")

const LEVEL_ICONS := {"normal": "check", "hard": "warn"}
const GATE_ICONS := {"ambitions": "laurel", "hard": "warn"}
const TRIAL_FAMILY := "thriving"


static func level_label(level: String) -> String:
	return str(Difficulty.LABELS.get(Difficulty.applied(level), "Normal"))


## "x1.5" or "x1" from basis points.
@warning_ignore("integer_division")
static func factor_text(score_bp: int) -> String:
	var whole := score_bp / 10000
	var rest := score_bp % 10000
	if rest == 0:
		return "×%d" % whole
	return "×%d.%s" % [whole, str(rest).pad_zeros(4).rstrip("0")]


static func is_hard(view: Dictionary) -> bool:
	return str(view.get("applied", Difficulty.NORMAL)) == Difficulty.HARD and not bool(view.get("pending", false))


# --- The difficulty dialog ---------------------------------------------------------------

static func modal_kicker(practice: bool) -> String:
	return "Practice · Proving Ground" if practice else "Before the region · once per run"


static func modal_intro(practice: bool, tight: bool) -> String:
	if practice:
		return "Practice: choose Hard, then the region and a Tier I Ambition follow." if tight else \
			"The Proving Ground is played on Hard. Choose it here; the region and a Tier I Ambition follow. Practice only; no Legacy rewards."
	if tight:
		return "Fixed for the whole run; the region is revealed next."
	return "Choose how hard this settlement is. It is fixed for the whole run and saved with it; the random region is revealed next."


static func face_summary(level: String) -> String:
	if level == Difficulty.HARD:
		return "A harsher world for a higher score: crises come sooner and the town angers faster."
	return "The standard settlement: the rules you know."


## The exact rule lines of one option (DifficultyRules.options()).
static func face_facts(option: Dictionary) -> String:
	if str(option.get("level", "")) == Difficulty.HARD:
		return "World Pressure %d %% of the standard (builds faster).\nUnrest rises and Legitimacy losses %d %% of the standard.\nFinal score %s once at the end; Legacy Points from the final score; Ambition rewards unchanged." % [
			int(option["pressure_pct"]), int(option["politics_pct"]), factor_text(int(option["score_bp"]))]
	return "Standard World Pressure, Unrest and Legitimacy.\nFinal score %s: the Chronicle total." % factor_text(int(option["score_bp"]))


## The face badge ("" when none): the Proving Ground's route is Hard.
static func face_badge(level: String, practice: bool) -> String:
	if not practice:
		return ""
	if level == Difficulty.HARD:
		return "Suggested: the Proving Ground is played on Hard."
	return "Choosing Normal ends this attempt as failed."


static func modal_note(practice: bool) -> String:
	if practice:
		return "Restart challenge opens this choice again."
	return "Back to the menu keeps this choice open."


static func choose_question(option: Dictionary, practice: bool) -> String:
	var level := str(option["level"])
	var text := ""
	if level == Difficulty.HARD:
		text = "Play this run on Hard? World Pressure builds 25 %% faster and the existing causes of Unrest and Legitimacy loss hit 15 %% harder. The run's total is multiplied by %s once when it ends; Legacy Points come from that final score and Ambition rewards stay fixed." % factor_text(int(option["score_bp"]))
	else:
		text = "Play this run on Normal? The standard rules; the final score is the Chronicle total."
	if practice:
		if level != Difficulty.HARD:
			text += " The Proving Ground is played on Hard, so this attempt ends as failed."
		return text + " Practice only: no Legacy Points. This cannot be changed for this attempt; Restart challenge opens the choice again."
	return text + " This cannot be changed for this run."


static func decided_line(view: Dictionary) -> String:
	if is_hard(view):
		return "Difficulty: Hard for this run (final score %s). Read your region, then press Begin." % factor_text(int(view["score_bp"]))
	return "Difficulty: Normal for this run. Read your region, then press Begin."


static func seal_hint_pending() -> String:
	return "Choose this run's difficulty first; the region is revealed next."


# --- Overview, report and Chronicle ------------------------------------------------------

## The compact chip ("Hard · score x1.5" or "Normal").
static func chip_text(view: Dictionary) -> String:
	if is_hard(view):
		return "Hard · score %s" % factor_text(int(view["score_bp"]))
	return "Normal"


## The Hard score headline; Normal keeps the P12 line.
static func score_title(score: Dictionary, serial: int, ended: bool, practice: bool) -> String:
	var base := ChronicleFeedback.number(int(score["base_total"]))
	var final := ChronicleFeedback.number(int(score["final"]))
	var factor := factor_text(int(score["score_bp"]))
	if ended:
		return "Final score %s (base %s %s) · Hard run %d" % [final, base, factor, serial]
	var text := "Score %s → final %s (Hard %s) · run %d" % [base, final, factor, serial]
	if not practice:
		text += " · %s if it ended now" % LegacyFeedback.lp(int(score["lp"]))
	return text


## The World Pressure chip on Hard ("" on Normal: the P11 chip is unchanged).
static func pressure_chip(outlook: Dictionary) -> String:
	if outlook.is_empty() or str(outlook.get("difficulty", Difficulty.NORMAL)) != Difficulty.HARD:
		return ""
	return "World pressure %d · Hard (base %d) · %s" % [int(outlook["pressure"]), int(outlook["base_pressure"]), outlook["label"]]


## The month's Hard political extras as one chip ("" when Hard adds nothing).
static func politics_chip(month: Dictionary) -> String:
	var unrest := int(month.get("hard_unrest", 0))
	var legitimacy := int(month.get("hard_legitimacy", 0))
	if unrest <= 0 and legitimacy <= 0:
		return ""
	var parts := PackedStringArray()
	if unrest > 0:
		parts.append("+%d Unrest" % unrest)
	if legitimacy > 0:
		parts.append("-%d Legitimacy" % legitimacy)
	return "Hard: %s" % ", ".join(parts)


static func politics_note(month: Dictionary) -> String:
	if politics_chip(month).is_empty():
		return ""
	return "Hard adds 15 %% (rounded) to this month's Unrest rise and Legitimacy loss from existing causes: +%d Unrest, -%d Legitimacy, already in the values above. A month without a rise or a loss is unchanged." % [
		int(month.get("hard_unrest", 0)), int(month.get("hard_legitimacy", 0))]


## The sealed Hard month (Seal outcome "difficulty"); "" on Normal.
static func report_line(report: Dictionary) -> String:
	if str(report.get("level", Difficulty.NORMAL)) != Difficulty.HARD:
		return ""
	var text := "Hard: World Pressure %d (base %d)." % [int(report["effective"]), int(report["pressure"])]
	var unrest := int(report.get("unrest_extra", 0))
	var legitimacy := int(report.get("legitimacy_extra", 0))
	if unrest > 0 or legitimacy > 0:
		text += " Hard added %d Unrest and took %d Legitimacy." % [unrest, legitimacy]
	return text + " Run total %s → final %s (%s)." % [ChronicleFeedback.number(int(report["base_total"])), ChronicleFeedback.number(int(report["final_score"])),
		factor_text(int(report["score_bp"]))]


static func chronicle_line(view: Dictionary) -> String:
	if bool(view.get("pending", false)):
		return "Difficulty not chosen yet."
	if is_hard(view):
		return "Hard: Chronicle rows show the Hard World Pressure. Total %s → final %s: the total is multiplied by %s once, at the end, never per month." % [
			ChronicleFeedback.number(int(view["base_total"])), ChronicleFeedback.number(int(view["final_score"])), factor_text(int(view["score_bp"]))]
	return "Normal: the final score is the Chronicle total %s." % ChronicleFeedback.number(int(view["base_total"]))


## One saved run record with its difficulty and base and final score.
static func record_line(record: Dictionary) -> String:
	var level := str(record.get("difficulty", Difficulty.NORMAL))
	var score := ChronicleFeedback.points(int(record["score"]))
	if level == Difficulty.HARD:
		score = "base %s → final %s" % [ChronicleFeedback.number(int(record.get("base_score", 0))), score]
	return "Run %d · %s · %s · %d month%s (%d survived) · ended %s · peak %d people" % [int(record["serial"]), level_label(level), score, int(record["months"]),
		"" if int(record["months"]) == 1 else "s", int(record["survived"]), ChronicleFeedback.date(int(record["end_index"])), int(record["peak_population"])]


static func records_text(records: Array) -> String:
	if records.is_empty():
		return ChronicleFeedback.records_text([], 0)
	var lines := PackedStringArray()
	for i in range(records.size() - 1, -1, -1):
		lines.append(record_line(records[i]))
	return "\n".join(lines)


# --- Run end and Legacy ---------------------------------------------------------------

static func end_title(status: String, base: int, final: int, level: String) -> String:
	if status == "overthrown" and level == Difficulty.HARD:
		return "Overthrown · final score %s (base %s %s)" % [ChronicleFeedback.number(final), ChronicleFeedback.number(base),
			factor_text(Difficulty.score_bp(level))]
	return ChronicleFeedback.end_title("normal", status, final)


## The achievements the award of this run opened ("" when none).
static func achievement_notice(award: Dictionary, achievements: Dictionary) -> String:
	var serial := int(award.get("serial", 0))
	if serial <= 0:
		return ""
	var parts := PackedStringArray()
	if bool(achievements.get("ambitions", false)) and int(achievements.get("ambitions_by", 0)) == serial:
		parts.append("Achievement unlocked: Ambitions. From your next settlement you choose an optional Ambition after the region reveal.")
	if bool(achievements.get("hard", false)) and int(achievements.get("hard_by", 0)) == serial:
		parts.append("Achievement unlocked: Hard difficulty. From your next settlement you choose Normal or Hard before the region.")
	return " ".join(parts)


## The final result: base and final score, the score LP and the fixed
## Ambition reward, each named once.
static func award_line(award: Dictionary, ambition_view: Dictionary, preview: int, final_state: String, balance: int, achievements: Dictionary) -> String:
	if final_state == "saved" and not award.is_empty():
		var total := int(award["lp"])
		var bonus := int(award.get("ambition_lp", 0))
		var text := ""
		if str(award.get("difficulty", Difficulty.NORMAL)) == Difficulty.HARD:
			text = "Base score %s %s (Hard) = final score %s." % [ChronicleFeedback.number(int(award["base_score"])),
				factor_text(Difficulty.score_bp(Difficulty.HARD)), ChronicleFeedback.number(int(award["score"]))]
		else:
			text = "Final score %s (Normal)." % ChronicleFeedback.number(int(award["score"]))
		text += " Earned %s once: %s from the final score" % [LegacyFeedback.lp(total), LegacyFeedback.lp(total - bonus)]
		if bonus > 0:
			text += " + %s for %s %s (fixed, never multiplied)" % [LegacyFeedback.lp(bonus), P19Text.label_of(str(award["ambition"])),
				P19Text.tier_label(int(award["ambition_tier"]))]
		text += " (balance %s)." % LegacyFeedback.lp(balance)
		if not bool(ambition_view.get("locked", false)):
			text += " " + P19Text.outcome_line(ambition_view)
		var notice := achievement_notice(award, achievements)
		if not notice.is_empty():
			text += " " + notice
		return text + " Spend Legacy Points on talents before your next settlement."
	if final_state == "pending":
		return "The final score is saved, but its %s are not saved yet. Save them again before the next settlement." % LegacyFeedback.lp(maxi(0, preview))
	return ""


static func practice_record_line() -> String:
	return "Practice only: no record, no Legacy Points, no Ambition tier and no achievement."


static func last_run_line(award: Dictionary) -> String:
	var total := int(award["lp"])
	var bonus := int(award.get("ambition_lp", 0))
	var level := str(award.get("difficulty", Difficulty.NORMAL))
	var score := ChronicleFeedback.number(int(award["score"]))
	if level == Difficulty.HARD:
		score = "%s (base %s %s)" % [score, ChronicleFeedback.number(int(award["base_score"])), factor_text(Difficulty.score_bp(level))]
	var text := "Last finished run %d (%s): final score %s, earned %s" % [int(award["serial"]), level_label(level), score, LegacyFeedback.lp(total)]
	if bonus > 0:
		text += " (%s from the score + %s for %s %s)" % [LegacyFeedback.lp(total - bonus), LegacyFeedback.lp(bonus), P19Text.label_of(str(award["ambition"])),
			P19Text.tier_label(int(award["ambition_tier"]))]
	return text + "."


static func achievements_intro() -> String:
	return "Free and permanent: earned by play in this profile, never bought with Legacy Points. Practice runs never count."


## The best score LP of any award (floor(final score / 100), the Ambition
## reward excluded).
static func best_score_lp(awards: Array) -> int:
	var best := 0
	for award in awards:
		best = maxi(best, int(award.get("lp", 0)) - int(award.get("ambition_lp", 0)))
	return best


## One Legacy Achievements row: its state, how it was opened or its
## requirement with the progress so far.
static func achievement_row(entry: Dictionary, awards: Array, achievements: Dictionary) -> String:
	var label := str(entry["label"])
	if bool(entry["unlocked"]):
		var what := "you choose an optional Ambition after the region reveal" if str(entry["id"]) == "ambitions" else "you choose Normal or Hard before the region"
		return "%s: unlocked by run %d. Every new settlement: %s." % [label, int(entry["by"]), what]
	var text := "%s: locked. %s" % [label, entry["requirement"]]
	if str(entry["id"]) == "ambitions":
		text += " Best so far: %s of %d from a run's score." % [LegacyFeedback.lp(mini(best_score_lp(awards), Difficulty.AMBITIONS_LP)), Difficulty.AMBITIONS_LP]
	elif not bool(achievements.get("ambitions", false)):
		text += " Ambitions open first."
	else:
		text += " No Ambition completed in a scored run yet."
	return text


static func abandon_question(serial: int, total: int, ambition_view: Dictionary, view: Dictionary) -> String:
	var ambition := ""
	if str(ambition_view.get("status", "")) == "chosen":
		ambition = " It also forfeits %s: no Ambition reward and no tier unlock, even if it is already complete." % P19Text.title_line(ambition_view)
	var level := " on Hard" if is_hard(view) else ""
	return "Abandon run %d%s? An abandoned run earns no record, no Legacy Points and no achievement, and its %s are not kept.%s The next settlement starts in March 1250 with your current talents. Closing the game, Back or another menu never abandons a run." % [
		serial, level, ChronicleFeedback.points(total), ambition]


static func objective(region: Dictionary, view: Dictionary) -> String:
	var text := "Endless P20 run in %s on %s: the P19 rules (milestone cards, specializations, the region and crises)" % [region.get("label", "your region"),
		level_label(str(view.get("applied", Difficulty.NORMAL)))]
	if bool(view.get("ambitions_open", false)):
		text += " with one optional Ambition"
	text += ". Milestones and survived years score; an overthrow ends the run, is recorded and earns floor(final score / 100) Legacy Points"
	if bool(view.get("ambitions_open", false)):
		text += " plus a completed Ambition's fixed reward"
	text += " once in your P20 profile."
	if is_hard(view):
		text += " Hard: World Pressure builds 25 %% faster, existing Unrest and Legitimacy losses hit 15 %% harder, and the total is multiplied by %s once at the end." % factor_text(int(view["score_bp"]))
	return text + " At Unrest %d or more every Seal carries a chance of overthrow." % Politics.SAFE_BELOW


static func objective_short(view: Dictionary) -> String:
	if bool(view.get("ambitions_open", false)):
		return "Grow, claim cards, pursue your Ambition, survive. Overthrow awards Legacy Points."
	return "Grow, claim cards, survive. Overthrow awards Legacy Points."


# --- Proving Ground (practice) --------------------------------------------------------------

static func trial_kicker() -> String:
	return "Proving Ground · practice"


static func trial_short(trial: Dictionary, view: Dictionary) -> String:
	var family := P19Text.label_of(str(trial.get("family", "")))
	match str(trial.get("status", "")):
		"complete":
			return "Proving Ground complete: Hard, %s I secured in month %d." % [family, int((trial["progress"] as Dictionary)["complete_month"])]
		"overthrown":
			return "Proving Ground over: you were overthrown. Restart to try again."
		"failed":
			return "Proving Ground failed: %s Restart to try again." % trial.get("reason", "")
	if bool(trial.get("difficulty_pending", false)):
		return "Step 1 of 3: choose Hard."
	if bool(trial.get("pending", false)):
		return "Step 2 of 3: choose a Tier I Ambition (%s I suggested)." % P19Text.label_of(str(trial["recommended"]))
	return "Step 3 of 3 · %s I · %s · %d months left." % [family, P19Text.progress_short(view), int(trial["months_left"])]


## The three objectives, one per line.
static func trial_objectives(trial: Dictionary) -> String:
	var lines := PackedStringArray()
	var i := 0
	for item in trial.get("objectives", []):
		i += 1
		lines.append("%s %d. %s" % ["Done ·" if bool(item["done"]) else "To do ·", i, item["label"]])
	return "\n".join(lines)


static func trial_goal(trial: Dictionary, view: Dictionary) -> String:
	var gates := PackedStringArray()
	for entry in trial.get("gates", []):
		gates.append("%s: %s" % [entry["label"], entry["requirement"]])
	return "Proving Ground (practice): run %d in %s, the same region and hands every attempt, with both choices open. Choose Hard, then a Tier I Ambition, and secure it before month %d. The suggested plan and cards are tuned to Hard and %s I only. No Legacy Points, records, tiers or achievements. In your real profile these choices open as achievements: %s" % [
		int(trial["serial"]), (view.get("region", {}) as Dictionary).get("label", "its region"), int(trial["deadline"]), P19Text.label_of(str(trial["recommended"])),
		" ".join(gates)]


## The suggested route line ("" before the Ambition or once ended).
static func trial_guide(trial: Dictionary) -> String:
	var family := str(trial.get("family", ""))
	if not Ambitions.is_family(family) or str(trial.get("status", "")) != "active":
		return ""
	if family == str(trial["recommended"]):
		return "Suggested route (Hard, %s I): before each Seal tap Prepare suggested plan, and claim the suggested card when the dialog names it." % P19Text.label_of(family)
	return "No suggested route for %s: the plan and cards are tuned to %s I only. Plan this goal yourself." % [P19Text.label_of(family), P19Text.label_of(str(trial["recommended"]))]


static func trial_end(trial: Dictionary) -> String:
	match str(trial.get("status", "")):
		"complete":
			return "The Proving Ground is complete. Restart challenge to play it again."
		"failed":
			return "The Proving Ground has ended (failed). Restart challenge to try again."
		"overthrown":
			return "You were overthrown in the Proving Ground. Practice only: Restart challenge or Try again."
	return ""


static func trial_restart_question() -> String:
	return "Restart the Proving Ground? This attempt is kept in the practice archive, not deleted; the same region and hands return and the difficulty and Ambition are open again. Practice only: your Normal settlement and Legacy are not touched."


static func trial_again_question() -> String:
	return "Start the Proving Ground again from its first month? Practice only: nothing is recorded."


static func ambition_intro(tight: bool) -> String:
	if tight:
		return "Practice: Tier I only, no Legacy Points or unlocks. Secure it before the deadline."
	return "Choose a Tier I goal and secure it before the deadline on Hard. Practice only; no Legacy rewards."


static func ambition_locked_line() -> String:
	return "The Proving Ground offers Tier I only."


static func ambition_decline_note() -> String:
	return "No Ambition ends the Proving Ground as failed."


static func ambition_choose_question(option: Dictionary, tier: int) -> String:
	var t: Dictionary = option["tiers"][tier - 1]
	return "Commit to %s %s for this attempt? %s Trade-off: %s Practice only: no Legacy Points or unlock. This cannot be changed for this attempt; Restart challenge opens the choice again." % [
		option["label"], P19Text.tier_label(tier), t["text"], option["tradeoff"]]


static func ambition_decline_question() -> String:
	return "Play the Proving Ground with No Ambition? It needs an Ambition, so this attempt ends as failed. This cannot be changed for this attempt; Restart challenge opens the choice again."
