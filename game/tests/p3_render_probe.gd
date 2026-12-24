extends SceneTree
## Rendering endpoint / probe for the P3 game UI (for the root layout review).
##
##   godot --path . --script res://tests/p3_render_probe.gd -- --size=1280x590 --scale=1 --scenario=start
##
## Needs a window (NOT --headless: the dummy renderer produces no pixels). Mounts
## ui/p3_main.tscn in a SubViewport of the given pixel size with the given ui scale
## (POCO: --size=2772x1280 --scale=2.166, logical 1280x591), walks the four tabs and
## writes one PNG per tab plus a JSON layout report to user://p3_probe/ (the absolute
## path is printed). The report lists layout facts and the rect of every visible
## interactive control and of the fixed chrome, so overlaps and off-screen controls
## can be checked without looking at pixels. Under --headless it still prints the
## report (no PNGs).
##
## Options (after "--"):
##   --size=WxH       viewport pixels (default 1280x590)
##   --scale=F        ui scale (default 1.0; logical size = size / scale)
##   --insets=l,t,r,b logical safe-area insets (default 0,0,0,0)
##   --scenario=NAME  start | edited | hardship | sealed
##                    edited: food 12 (typed value path), hardship: debug request 40 wood
##                    with the household override (warnings, unmet need), sealed: month 1
##                    sealed (last month card, month 2 planning)
##   --claims         show the fixture request controls on the Debug page
##   --raw            show the raw ledgers on the Debug page
## Uses a throwaway save directory; never opens the P1/P2/P3 production saves.

const MainScene := preload("res://ui/p3_main.tscn")
const ControllerScript := preload("res://app/p3_month_controller.gd")

const RUN_DIR := "user://p3_probe_run"
const OUT_DIR := "user://p3_probe"
const TABS := ["Overview", "People", "Economy", "Debug"]


func _initialize() -> void:
	_run.call_deferred()


func _arg(prefix: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix + "="):
			return arg.substr(prefix.length() + 1)
	return fallback


func _run() -> void:
	var size_parts := _arg("--size", "1280x590").split("x")
	var view := Vector2(float(size_parts[0]), float(size_parts[1]))
	var ui_scale := float(_arg("--scale", "1.0"))
	var inset_parts := _arg("--insets", "0,0,0,0").split(",")
	var insets := Vector4(float(inset_parts[0]), float(inset_parts[1]), float(inset_parts[2]), float(inset_parts[3]))
	var scenario := _arg("--scenario", "start")
	var show_claims := OS.get_cmdline_user_args().has("--claims")
	var show_raw := OS.get_cmdline_user_args().has("--raw")

	DirAccess.make_dir_recursive_absolute(RUN_DIR)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_clear(RUN_DIR)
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

	match scenario:
		"edited":
			controller.set_assignment("food", 12)
		"hardship":
			controller.apply_edits({"claim_a_amount": 40, "claim_a_reserve": true})
		"sealed":
			controller.seal(controller.get_seal_token())
	var report := {"scenario": scenario, "pixels": view, "tabs": {}}
	var written := PackedStringArray()
	for tab in TABS.size():
		ui.show_tab(tab)
		if tab == 3:
			if show_claims:
				ui.call("_on_claims_toggle_pressed")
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
	print("p3_render_probe: ", JSON.stringify(report, "  "))
	_clear(RUN_DIR)
	DirAccess.remove_absolute(RUN_DIR)
	quit(0)


func _tab_report(ui: Node, view: Vector2, ui_scale: float) -> Dictionary:
	var chrome := {}
	for node_name in ["TopBar", "NavRail", "Scroll", "SealBar", "StatusBanner"]:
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
			var area := scroll.get_global_rect() if in_page else Rect2(Vector2.ZERO, view)
			if not area.grow(1.0).encloses(rect) and not in_page:
				off_screen.append(str(node.name))
	var max_scroll := 0
	if scroll != null:
		var bar := scroll.get_v_scroll_bar()
		max_scroll = maxi(0, int(bar.max_value - bar.page))
	var pages := ui.find_child("Pages", true, false) as Control
	return {
		"chrome_logical_rects": chrome, "interactive_logical_rects": controls, "fixed_controls_off_screen": off_screen,
		"scroll_range": max_scroll, "page_min_width": pages.get_combined_minimum_size().x / ui_scale,
		"scroll_width": scroll.size.x / ui_scale,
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
