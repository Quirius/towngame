extends RefCounted
## Player-facing governing-policy text. Every number comes from the committed
## policies, the exact forecast of the current plan or a saved month: the
## stances, the next eligible month, Coin from taxes, the household top-up
## need, the food cap with the withheld, override and store shortfalls kept
## apart, the immigration limit, and the expectation, shock and grievance of
## taxes and food support kept apart from the hardship target. No roll value
## or random state is ever shown.

const Policy := preload("res://domain/p9_policy.gd")
const Politics := preload("res://domain/p7_politics.gd")

const NOUNS := {"taxation": "Taxes", "rationing": "Food support"}
const ICONS := {"taxation": "coin", "rationing": "food", "immigration": "people"}


static func stance_label(stance: String) -> String:
	return Policy.STANCE_LABELS.get(stance, stance)


## "Taxation Very high · Rationing Strict · Immigration Closed"
static func policies_line(stances: Dictionary) -> String:
	var parts := PackedStringArray()
	for family in Policy.FAMILIES:
		parts.append("%s %s" % [Policy.FAMILY_LABELS[family], stance_label(stances[family])])
	return " · ".join(parts)


## "2 steps", "1 11/12 steps", "5/12 of a step".
@warning_ignore("integer_division")
static func steps_text(twelfths: int) -> String:
	var whole := twelfths / Policy.STEP
	var part := twelfths % Policy.STEP
	if part == 0:
		return "%d step%s" % [whole, "" if whole == 1 else "s"]
	if whole == 0:
		return "%d/%d of a step" % [part, Policy.STEP]
	return "%d %d/%d steps" % [whole, part, Policy.STEP]


## What people are used to: "used to Normal" or "between Normal and High".
@warning_ignore("integer_division")
static func expectation_text(family: String, expectation: int) -> String:
	var stances: Array = Policy.STANCES[family]
	var whole := expectation / Policy.STEP
	if expectation % Policy.STEP == 0:
		return "used to %s" % stance_label(stances[whole])
	return "used to between %s and %s" % [stance_label(stances[whole]), stance_label(stances[whole + 1])]


## Cooldown and plan state of one family view (P9Policy.family_view).
static func status_line(view: Dictionary) -> String:
	var line := "In force: %s." % stance_label(view.committed)
	if view.changing:
		return line + " Planned: %s; sealing it holds %s until %s." % [stance_label(view.planned), view.label,
			Policy.date_text(view.next_change)]
	if view.available:
		return line + " Can change this month."
	return line + " Next change from %s." % Policy.date_text(view.eligible)


## Exact taxation effect of a month (P9Policy.effects).
static func tax_line(effects: Dictionary) -> String:
	var line := "Taxes bring +%d Coin this month (Normal +%d)." % [effects.coin, effects.coin_normal]
	if effects.topup_pct == 100:
		return line + " Households need %d food and %d heating wood from the store, the usual amount." % [effects.food_required, effects.heating_required]
	return line + " Households need %d food and %d heating wood from the store (%d%%; at Normal %d and %d)." % [
		effects.food_required, effects.heating_required, effects.topup_pct, effects.food_normal, effects.heating_normal]


## Exact rationing effect: the cap and the three separate shortfalls.
static func ration_line(effects: Dictionary) -> String:
	var line := "The store gives up to %d of the %d food households need (%d%%)." % [effects.food_cap, effects.food_required, effects.ration_pct]
	var parts := PackedStringArray()
	if effects.food_withheld > 0:
		parts.append("%d withheld by %s rationing" % [effects.food_withheld, stance_label(effects.rationing)])
	if effects.food_physical > 0:
		parts.append("%d more missing from the store" % effects.food_physical)
	if effects.food_override > 0:
		parts.append("%d to projects put ahead of households" % effects.food_override)
	if parts.is_empty():
		return line + " Households are fully fed."
	return line + " Short %d: %s. Every unmet unit counts as hardship." % [effects.food_unmet, ", ".join(parts)]


## Exact immigration effect: limit, spare homes and actual migration.
static func immigration_line(effects: Dictionary) -> String:
	var line := "Up to %d newcomers a month (%s), only into spare homes after a fully met month; %d spare places." % [
		effects.immigration_limit, stance_label(effects.immigration), effects.spare]
	if effects.immigrants > 0:
		line += " %d arrive after this month." % effects.immigrants
	elif effects.emigrants > 0:
		line += " %d leave after hard months; immigration policy does not change that." % effects.emigrants
	else:
		line += " Nobody arrives after this month."
	return line


static func effect_line(family: String, effects: Dictionary) -> String:
	if effects.is_empty():
		return ""
	match family:
		"taxation":
			return tax_line(effects)
		"rationing":
			return ration_line(effects)
	return immigration_line(effects)


## Expectation, shock and grievance of one graded family entry
## (P9Policy.record_schema().taxation / rationing).
@warning_ignore("integer_division")
static func grievance_line(family: String, entry: Dictionary) -> String:
	var noun: String = NOUNS[family]
	var used := expectation_text(family, entry.expectation)
	var parts := PackedStringArray()
	if entry.gap > 0:
		parts.append("%s heavier than people are %s: +%d" % [steps_text(entry.gap), used, entry.gap / Policy.GAP_DIVISOR])
	if entry.shock > 0:
		parts.append("shock of the change +%d (fades %d a month)" % [entry.shock, Policy.SHOCK_DECAY])
	if parts.is_empty():
		return "%s: no grievance; people are %s." % [noun, used]
	var line := "%s grievance +%d: %s." % [noun, entry.grievance, "; ".join(parts)]
	if entry.gap == 0:
		line += " People are %s." % used
	return line


## "Pressure target 100 = hardship 60 + taxes 20 + food support 20."
static func target_line(breakdown: Dictionary) -> String:
	var line := "Pressure target %d = hardship %d + taxes %d + food support %d" % [breakdown.target, breakdown.hardship_target,
		breakdown.taxation.grievance, breakdown.rationing.grievance]
	if breakdown.hardship_target + breakdown.grievance > Politics.VALUE_MAX:
		line += " (capped at %d)" % Politics.VALUE_MAX
	return line + "."


## Why Unrest moves under policies: the actual shortages (withheld food named
## apart), the hardship streak, the hardship target and each grievance, then
## the combined target against Unrest. Replaces the P7 reasons in P9 views.
static func pressure_reasons(month: Dictionary, breakdown: Dictionary, effects: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if month.fully_supplied:
		out.append("Food, heating and homes fully met: no hardship.")
	else:
		if month.food_unmet > 0:
			var food := "Food short by %d of %d" % [month.food_unmet, month.food_required]
			if not effects.is_empty() and effects.food_withheld > 0:
				food += " (%d withheld by %s rationing)" % [effects.food_withheld, stance_label(effects.rationing)]
			out.append(food + ".")
		if month.heating_unmet > 0:
			out.append("Heating short by %d of %d wood." % [month.heating_unmet, month.heating_required])
		if month.overcrowded > 0:
			out.append("%d of %d people without room in a home." % [month.overcrowded, month.population])
		if month.amplify_pct > 100:
			out.append("Hardship %d months running: pressure +%d%%." % [month.streak_before + 1, month.amplify_pct - 100])
	if not breakdown.is_empty():
		for family in Policy.GRADED:
			if breakdown[family].grievance > 0:
				out.append(grievance_line(family, breakdown[family]))
		out.append(target_line(breakdown))
	var target: int = month.target
	if target > month.unrest_before:
		out.append("The target pulls Unrest up, by at most %d a month." % Politics.RISE_MAX)
	elif target < month.unrest_before:
		out.append("The target is below Unrest, so Unrest eases by at most %d a month." % Politics.FALL_MAX)
	else:
		out.append("The target holds Unrest where it is.")
	return out


## Compact Overview line of the current plan.
static func overview_line(effects: Dictionary, policy: Dictionary) -> String:
	if effects.is_empty() or policy.is_empty():
		return ""
	var parts := PackedStringArray(["Taxes +%d Coin" % effects.coin])
	if effects.food_withheld > 0:
		parts.append("%d food withheld" % effects.food_withheld)
	parts.append("up to %d newcomers" % effects.immigration_limit)
	parts.append("policy grievance +%d toward Unrest" % policy.grievance if policy.grievance > 0 else "no policy grievance")
	return "This plan: " + " · ".join(parts) + "."


## Planned stances against the stances in force, with their exact results.
static func compare_line(planned: Dictionary, planned_effects: Dictionary, kept: Dictionary, kept_effects: Dictionary) -> String:
	if planned.is_empty() or kept.is_empty() or planned_effects.is_empty() or kept_effects.is_empty():
		return ""
	return "With the planned policies: Unrest %d → %d, +%d Coin, %d food withheld.\nKeeping the policies in force: Unrest %d → %d, +%d Coin, %d food withheld." % [
		planned.unrest_before, planned.unrest_after, planned_effects.coin, planned_effects.food_withheld,
		kept.unrest_before, kept.unrest_after, kept_effects.coin, kept_effects.food_withheld]


## Sealed stances with the ones replaced.
static func sealed_line(record: Dictionary) -> String:
	var parts := PackedStringArray()
	for family in Policy.FAMILIES:
		var text := "%s %s" % [Policy.FAMILY_LABELS[family], stance_label(record.plan[family])]
		if record.plan[family] != record.before[family]:
			text += " (was %s)" % stance_label(record.before[family])
		parts.append(text)
	return "Policies: " + ", ".join(parts) + "."


## Next possible change of each family after a sealed month.
static func next_changes_line(record: Dictionary, open_index: int) -> String:
	var parts := PackedStringArray()
	for family in Policy.FAMILIES:
		var at: int = record.eligible_after[family]
		parts.append("%s %s" % [Policy.FAMILY_LABELS[family], "now" if at <= open_index else "from " + Policy.date_text(at)])
	return "Next changes: " + ", ".join(parts) + "."


## Report rows [id, icon, text] of a sealed month.
static func report_rows(record: Dictionary, effects: Dictionary, breakdown: Dictionary, open_index: int) -> Array:
	var rows := [["stances", "policy", sealed_line(record)]]
	if not effects.is_empty():
		rows.append(["taxation", "coin", tax_line(effects)])
		rows.append(["rationing", "food", ration_line(effects)])
		rows.append(["immigration", "people", immigration_line(effects)])
	for family in Policy.GRADED:
		rows.append(["grievance_" + family, "warn" if record[family].grievance > 0 else "flat", grievance_line(family, record[family])])
	if not breakdown.is_empty():
		rows.append(["target", "flat", target_line(breakdown)])
	rows.append(["next", "next", next_changes_line(record, open_index)])
	return rows
