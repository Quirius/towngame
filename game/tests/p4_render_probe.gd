extends SceneTree
## Rendering endpoint / probe for the P4 game UI (for the layout and visual review).
##
##   godot --path . --script res://tests/p4_render_probe.gd -- --size=1280x590 --scale=1 --scenario=start
##
## Needs a window (NOT --headless: the dummy renderer produces no pixels). Mounts
## ui/p4_main.tscn in a SubViewport of the given pixel size with the given ui scale
## (POCO: --size=2772x1280 --scale=2.166, logical 1280x591), walks the five tabs and
## writes one PNG per tab plus a JSON layout report to user://p4_probe/ (the absolute
## paths are printed). The report lists layout facts, the rect of every visible
## interactive control and of the fixed chrome, and the fixed controls that are off
## screen (must be empty), so overlaps can be checked without looking at pixels.
## Under --headless it still prints the report (no PNGs).
##
## Options (after "--"):
##   --size=WxH       viewport pixels (default 1280x590)
##   --scale=F        ui scale (default 1.0; logical size = size / scale)
##   --insets=l,t,r,b logical safe-area insets (default 0,0,0,0)
##   --scenario=NAME  start     fixture month 1, no projects
##                    planned   Farm planned with 2 workers (action point reserved)
##                    blocked   short start: Farm eligible at the opening but blocked
##                    hardship  wood 12 start: high Farm, 4 workers, ahead of households
##                    sealed    month 2 with Farm #1 under way
##                    complete  month 2 with Farm #1 finishing (+6 food places next month)
##                    long      12 committed projects (month 13), one staffed
##   --raw            show the raw month trace on the Debug page
## Uses a throwaway save directory; never opens the P1-P4 production saves.

const MainScene := preload("res://ui/p4_main.tscn")
const ControllerScript := preload("res://app/p4_month_controller.gd")
const StateScript := preload("res://domain/p4_month_state.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const CodecScript := preload("res://persistence/p4_generation_codec.gd")

const RUN_DIR := "user://p4_probe_run"
const OUT_DIR := "user://p4_probe"
const TABS := ["Overview", "People", "Projects", "Economy", "Debug"]


func _initialize() -> void:
	_run.call_deferred()


func _arg(prefix: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix + "="):
			return arg.substr(prefix.length() + 1)
	return fallback


func _initial(stocks: Dictionary, assignments: Dictionary = {}) -> void:
	var state := StateScript.make_fixture()
	for r in stocks:
		state.stocks[r] = stocks[r]
	for job in assignments:
		state.assignments[job] = assignments[job]
	StoreScript.new(RUN_DIR, null, CodecScript.new()).write_generation(state, {})


## Prepares the scenario's saved months before the UI opens (throwaway directory).
func _prepare(scenario: String) -> void:
	match scenario:
		"blocked":
			_initial({"coin": 10, "stone": 2, "wood": 6}, {"wood": 0})
		"hardship":
			_initial({"wood": 12}, {"wood": 0})
		"long":
			_initial({"coin": 5000, "food": 5000, "stone": 5000, "wood": 5000})
			var c := ControllerScript.new(RUN_DIR)
			c.open()
			for i in 12:
				c.commission_project("farm" if i % 2 == 0 else "quarry", 0, "normal")
				c.seal(c.get_seal_token())
		"sealed", "complete":
			var c := ControllerScript.new(RUN_DIR)
			c.open()
			c.commission_project("farm", 4 if scenario == "complete" else 2, "high" if scenario == "complete" else "normal")
			c.seal(c.get_seal_token())


## Plan edits shown in the opened UI (not sealed).
func _plan(controller: ControllerScript, scenario: String) -> void:
	match scenario:
		"planned":
			controller.commission_project("farm", 2, "normal")
		"blocked":
			controller.commission_project("farm", 2, "normal")
		"hardship":
			controller.commission_project("farm", 4, "high")
			controller.set_commission_override(true)
		"long":
			controller.set_project_workers("project_000012", 2)


func _run() -> void:
	var size_parts := _arg("--size", "1280x590").split("x")
	var view := Vector2(float(size_parts[0]), float(size_parts[1]))
	var ui_scale := float(_arg("--scale", "1.0"))
	var inset_parts := _arg("--insets", "0,0,0,0").split(",")
	var insets := Vector4(float(inset_parts[0]), float(inset_parts[1]), float(inset_parts[2]), float(inset_parts[3]))
	var scenario := _arg("--scenario", "start")
	var show_raw := OS.get_cmdline_user_args().has("--raw")

	DirAccess.make_dir_recursive_absolute(RUN_DIR)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_clear(RUN_DIR)
	_prepare(scenario)
	var controller := ControllerScript.new(RUN_DIR)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var ui = MainScene.instantiate()
	ui.setup(controller, Callable(), ui_scale, insets)
	viewport.add_child(ui)
	for i in 4:
		await process_frame
	_plan(controller, scenario)
	ui.show_tab(0)

	var report := {"scenario": scenario, "pixels": view, "tabs": {}}
	var written := PackedStringArray()
	for tab in TABS.size():
		ui.show_tab(tab)
		if tab == 4:
			if show_raw:
				ui.call("_on_raw_toggle_pressed")
			await process_frame
			ui.call("_on_replay_pressed")
		for i in 6:
			await process_frame
		report["tabs"][TABS[tab]] = _tab_report(ui, view, ui_scale)
		if DisplayServer.get_name() != "headless":
			var image := viewport.get_texture().get_image()
			var path := "%s/%s_%dx%d_%s.png" % [OUT_DIR, scenario, int(view.x), int(view.y), TABS[tab].to_lower()]
			if image != null and image.save_png(path) == OK:
				written.append(ProjectSettings.globalize_path(path))
	report["layout"] = _jsonable(ui.layout_report())
	report["png"] = written
	print("p4_render_probe: ", JSON.stringify(report, "  "))
	_clear(RUN_DIR)
	DirAccess.remove_absolute(RUN_DIR)
	quit(0)


func _tab_report(ui: Node, view: Vector2, ui_scale: float) -> Dictionary:
	var chrome := {}
	for node_name in ["TopBar", "APChip", "NavRail", "Scroll", "SealBar", "StatusBanner"]:
		var control := ui.find_child(node_name, true, false) as Control
		if control != null and control.is_visible_in_tree():
			chrome[node_name] = _rect(control.get_global_rect(), ui_scale)
	var controls := {}
	var off_screen := PackedStringArray()
	var scroll := ui.find_child("Scroll", true, false) as ScrollContainer
	for node in _descendants(ui):
		if node is Control and (node as Control).has_meta("p3_interactive") and (node as Control).is_visible_in_tree():
			var rect := (node as Control).get_global_rect()
			controls[node.name] = _rect(rect, ui_scale)
			var in_page: bool = scroll.is_ancestor_of(node)
			if not in_page and not Rect2(Vector2.ZERO, view).grow(1.0).encloses(rect):
				off_screen.append(str(node.name))
	var max_scroll := 0
	if scroll != null:
		var bar := scroll.get_v_scroll_bar()
		max_scroll = maxi(0, int(bar.max_value - bar.page))
	var pages := ui.find_child("Pages", true, false) as Control
	return {
		"chrome_logical_rects": chrome, "interactive_logical_rects": controls, "fixed_controls_off_screen": off_screen,
		"scroll_range": max_scroll, "page_min_width": pages.get_combined_minimum_size().x / ui_scale,
		"scroll_width": scroll.size.x / ui_scale, "warnings": ui.visible_lines("WarningsList"),
	}


func _rect(rect: Rect2, ui_scale: float) -> Array:
	return [snappedf(rect.position.x / ui_scale, 0.1), snappedf(rect.position.y / ui_scale, 0.1),
		snappedf(rect.size.x / ui_scale, 0.1), snappedf(rect.size.y / ui_scale, 0.1)]


func _jsonable(report: Dictionary) -> Dictionary:
	var out := {}
	for key in report:
		var value: Variant = report[key]
		out[key] = str(value) if typeof(value) in [TYPE_VECTOR2, TYPE_VECTOR4] else value
	return out


func _descendants(node: Node) -> Array:
	var out := []
	for child in node.get_children():
		out.append(child)
		out.append_array(_descendants(child))
	return out


func _clear(path: String) -> void:
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + "/" + file)
