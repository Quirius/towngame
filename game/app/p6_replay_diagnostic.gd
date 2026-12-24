class_name P6ReplayDiagnostic
extends RefCounted
## In-memory P6 seasonal replay (no storage access, no UI).
##
## Replays MONTHS months of the P6 Normal slot (March 1250 onward) through
## P4Plan and the P6 run kind with the deterministic P4 replay choices
## (P4ReplayDiagnostic.choices_for_month), twice and independently. Every
## month the exact forecast must equal the resolved record and the revealed
## severity must lie inside its season's outlook band. The digest covers each
## month's climate view and record plus the final town and objective.
## PINNED_SHA256 stays empty until the orchestrator pins an independently
## observed digest; until then the best status is SELF-MATCH, never MATCH.

const Slot := preload("res://domain/p6_state.gd")
const Kind := preload("res://app/p6_run_kind.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Wire := preload("res://domain/p4_wire.gd")
const Rules := preload("res://domain/p4_rules.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")

const MONTHS := 120
const PINNED_SHA256 := "8c603b11100f3eb1a58dd7d5946ff61fc09dd06b2f84f426abbf055d9c917e57"


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var kind := Kind.new("normal")
	var slot: Slot = kind.make_initial_state()
	var lines := PackedStringArray()
	var counts := {
		"mild": 0, "normal": 0, "severe": 0, "outlook_mild": 0, "outlook_typical": 0, "outlook_harsh": 0,
		"spring": 0, "summer": 0, "autumn": 0, "winter": 0, "unmet_needs": 0, "zero_heating": 0, "outside_band": 0,
		"new_years": 0,
	}
	var completed := 0
	for i in MONTHS:
		var view := slot.climate()
		var plan: Variant = kind.open_plan(slot, errors)
		if plan == null or not plan.apply_edits(P4Diagnostic.choices_for_month(slot.town.month, slot.town), errors):
			errors.append("month %d choices rejected" % slot.town.month)
			break
		var frozen: Variant = plan.freeze()
		var forecast: Variant = kind.project(slot, frozen)
		var step: Variant = kind.resolve(slot, frozen)
		if not step.is_ok():
			errors.append_array(step.get_errors())
			break
		var outcome: Dictionary = step.get_outcome()
		if not forecast.is_ok() or Rules.record_text(forecast.get_record()) != Rules.record_text(outcome.record):
			errors.append("month %d forecast differs from its Seal" % slot.town.month)
			break
		counts[view.severity] += 1
		counts["outlook_" + view.outlook] += 1
		counts[view.season] += 1
		counts.outside_band += 0 if (Climate.BANDS[view.outlook] as Array).has(view.severity) else 1
		counts.unmet_needs += 0 if outcome.record.migration.needs_met else 1
		counts.zero_heating += 1 if outcome.record.needs.heating.required == 0 else 0
		counts.new_years += 1 if view.month == 1 else 0
		lines.append(Wire.canonical_text(view, Climate.view_schema()) + Rules.record_text(outcome.record))
		slot = step.get_state()
		completed += 1
	lines.append(slot.town.to_json_text())
	lines.append(JSON.stringify(slot.objective, "", true))
	return {
		"complete": completed == MONTHS and errors.is_empty() and counts.outside_band == 0,
		"months": completed, "sha256": "\n".join(lines).sha256_text(), "coverage": counts, "errors": errors,
		"final_date": Climate.date_label(slot.climate()) if not slot.climate().is_empty() else "",
		"final_town": slot.town.to_json_text(),
	}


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
		"coverage": first.coverage, "final_date": first.final_date, "errors": errors,
	}


static func format_status(result: Dictionary) -> String:
	var digest: String = result.sha256
	if not result.complete:
		return "P6 seasonal replay: FAIL (stopped after %d months)" % int(result.months)
	if not result.agree:
		return "P6 seasonal replay: FAIL (independent runs differ)"
	if not result.pinned:
		return "P6 seasonal replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P6 seasonal replay: MATCH (%s)" % digest.left(8)
	return "P6 seasonal replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p6_seasonal", "ok": result.ok, "complete": result.complete, "agree": result.agree,
		"pinned": result.pinned, "months": result.months, "sha256": result.sha256, "expected": result.expected,
		"final_date": result.final_date, "coverage": result.coverage, "errors": result.errors,
		"status": format_status(result),
	}
