extends SceneTree
## Native layout probe of the P12 scene (route and layout checks plus
## screenshots for visual review).
##
##   godot --path . --script res://tests/p12_layout_probe.gd -- --size=1280x590 --scale=1
##   godot --path . --script res://tests/p12_layout_probe.gd -- --size=1600x900 --scale=1
##   godot --path . --script res://tests/p12_layout_probe.gd -- --size=2772x1280 --scale=2.166 --insets=48,20,60,24
##
## Needs a window for PNGs (NOT --headless: the dummy renderer produces no
## pixels); under --headless it still makes every check. Mounts
## ui/p12_main.tscn in a SubViewport of the given pixel size and ui scale with
## a throwaway save root (user://p12_probe_run, never the player's saves),
## visits Home, Challenges, Archive and Legacy, opens P12 Normal (one Seal)
## and the Sick harvest, walks every tab, and checks that the status bar,
## rail, Menu, Seal bar and page fit the safe area without horizontal
## clipping, that the P12 cards fit, and that touch targets keep their size.
## Writes one PNG per page to user://p12_probe/ and prints
## "p12 probe WxH: N checks, M failures".
const MainScene := preload("res://ui/p12_main.tscn")
const RUN_DIR := "user://p12_probe_run"
const OUT_DIR := "user://p12_probe"
const TABS := ["NavOverview", "NavPeople", "NavProjects", "NavEconomy", "NavGovernance", "NavChronicle", "NavDebug"]

var _checks := 0
var _failures := 0
var _shots := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _arg(prefix: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix + "="):
			return arg.substr(prefix.length() + 1)
	return fallback


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _clear(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + "/" + file)
	for sub in DirAccess.get_directories_at(path):
		_clear(path + "/" + sub)
		DirAccess.remove_absolute(path + "/" + sub)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _node(ui: Node, node_name: String) -> Control:
	return ui.find_child(node_name, true, false) as Control


func _press(ui: Node, node_name: String) -> void:
	var control := _node(ui, node_name)
	_check(control != null, "%s exists" % node_name)
	if control == null:
		return
	var scroll := _node(ui, "MenuScroll") as ScrollContainer
	if scroll != null and scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
	var page := _node(ui, "Scroll") as ScrollContainer
	if page != null and page.is_ancestor_of(control):
		page.ensure_control_visible(control)
	await _frames(2)
	control.emit_signal("activated")
	await _frames(3)


func _shot(viewport: SubViewport, label: String, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var image := viewport.get_texture().get_image()
	if image == null:
		return
	var path := "%s/%s_%s.png" % [OUT_DIR, tag, label]
	image.save_png(path)
	_shots.append(ProjectSettings.globalize_path(path))


func _fits(ui: Node, safe: Rect2, label: String) -> void:
	for fixed in ["TopBar", "NavRail", "Scenarios", "SealBar", "Scroll"]:
		var control := _node(ui, fixed)
		if control != null and control.is_visible_in_tree():
			_check(safe.encloses(control.get_global_rect()), "%s: %s inside the safe area (%s in %s)" % [label, fixed, control.get_global_rect(), safe])
	var pages := _node(ui, "Pages")
	var scroll := _node(ui, "Scroll") as ScrollContainer
	if pages != null and scroll != null and scroll.is_visible_in_tree():
		_check(pages.get_combined_minimum_size().x <= scroll.size.x + 1, "%s: no horizontal clipping" % label)


func _run() -> void:
	var parts := _arg("--size", "1280x590").split("x")
	var view := Vector2(float(parts[0]), float(parts[1]))
	var ui_scale := float(_arg("--scale", "1.0"))
	var inset_parts := _arg("--insets", "0,0,0,0").split(",")
	var insets := Vector4(float(inset_parts[0]), float(inset_parts[1]), float(inset_parts[2]), float(inset_parts[3]))
	var tag := "%dx%d" % [int(view.x), int(view.y)]
	DirAccess.make_dir_recursive_absolute(RUN_DIR)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_clear(RUN_DIR)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var ui = MainScene.instantiate()
	ui.setup(null, Callable(), ui_scale, insets)
	ui.save_root = RUN_DIR
	ui.route_handler = func(_scene: String, _entry: Dictionary) -> void: pass
	viewport.add_child(ui)
	await _frames(4)
	var safe := Rect2(insets.x * ui_scale, insets.y * ui_scale, view.x - (insets.x + insets.z) * ui_scale, view.y - (insets.y + insets.w) * ui_scale).grow(1)
	for menu in ["home", "challenges", "archive"]:
		if menu != "home":
			await _press(ui, "Home_" + menu)
		var pages := _node(ui, "MenuPages")
		var scroll := _node(ui, "MenuScroll")
		_check(pages != null and scroll != null and pages.get_combined_minimum_size().x <= scroll.size.x + 1, "%s menu: no horizontal clipping" % menu)
		for control in ["MenuTitle", "MenuBack"]:
			var node := _node(ui, control)
			if node != null and node.is_visible_in_tree():
				_check(safe.encloses(node.get_global_rect()), "%s menu: %s inside the safe area" % [menu, control])
		_shot(viewport, "menu_" + menu, tag)
		if menu != "home":
			await _press(ui, "MenuBack")
	for slot in ["normal", "harvest"]:
		if slot == "normal":
			await _press(ui, "Home_normal")
		else:
			await _press(ui, "Home_challenges")
			await _press(ui, "Challenge_harvest")
		_check(ui.get_controller() != null, "%s opens" % slot)
		if ui.get_controller() == null:
			continue
		for tab in TABS:
			await _press(ui, tab)
			_fits(ui, safe, "%s %s" % [slot, tab])
			var button := _node(ui, tab)
			_check(button != null and button.get_global_rect().size.y >= 46.0 * ui_scale - 1.0, "%s %s keeps its touch target" % [slot, tab])
			_shot(viewport, "%s_%s" % [slot, tab.trim_prefix("Nav").to_lower()], tag)
		for card in ["StoreCard", "CoverCard", "EcoStoreCard", "CatalogueCard"]:
			var node := _node(ui, card)
			var scroll := _node(ui, "Scroll") as ScrollContainer
			_check(node != null and scroll != null and node.get_combined_minimum_size().x <= scroll.size.x + 1, "%s %s fits" % [slot, card])
		await _press(ui, "NavOverview")
		ui.end_seal_debounce()
		await _press(ui, "SealButton")
		_fits(ui, safe, "%s after a Seal" % slot)
		_shot(viewport, "%s_sealed" % slot, tag)
		await _press(ui, "Scenarios")
		if slot == "harvest":
			await _press(ui, "MenuBack")
	print("p12 probe %s: %d checks, %d failures" % [tag, _checks, _failures])
	for path in _shots:
		print("p12 probe png ", path)
	_clear(RUN_DIR)
	quit(0 if _failures == 0 else 1)
