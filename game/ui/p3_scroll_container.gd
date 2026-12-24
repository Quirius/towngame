extends "res://ui/touch_scroll_container.gd"
## The accepted TouchScrollContainer (unchanged inertia, deadzone and
## emulated-mouse handling) plus one read-only fact for the P3 controls:
## halted_by_touch is true when the latest finger-down arrived while a fling was
## running. That touch only stops the fling; P3 buttons and sliders ignore it so
## stopping the page never edits an allocation.
##
## _input() runs for every event before any GUI handling, so the flag is already
## set when the control under the finger sees the same press.

var halted_by_touch: bool = false


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		halted_by_touch = is_inertia_active()
	super._input(event)
