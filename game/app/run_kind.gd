class_name RunKind
extends RefCounted
## Rules dispatch for RunTransaction: one subclass per run kind
## (app/p1_run_kind.gd, app/p2_run_kind.gd).
##
## Implementations are pure: no storage, no UI, no hidden state. The resolver
## must be deterministic so retries/reconciliation reuse one resolution and a
## reopened run never rerolls. The returned objects follow the P1 shapes:
##   plan        freeze() -> FrozenPlan, plus kind-specific edit commands
##   forecast    is_ok(), get_errors(), equals()
##   resolution  is_ok(), get_errors(), get_state(), get_outcome()

const FrozenPlanScript := preload("res://domain/frozen_plan.gd")


## Generation-0 state of a new run.
func make_initial_state() -> Variant:
	push_error("RunKind.make_initial_state() is not implemented")
	return null


## Plan opened from baseline, or null after appending to errors.
func open_plan(_baseline: Variant, errors: Array[String]) -> Variant:
	errors.append("run kind: open_plan() is not implemented")
	return null


func project(_baseline: Variant, _plan: FrozenPlanScript) -> Variant:
	push_error("RunKind.project() is not implemented")
	return null


func resolve(_baseline: Variant, _plan: FrozenPlanScript) -> Variant:
	push_error("RunKind.resolve() is not implemented")
	return null
