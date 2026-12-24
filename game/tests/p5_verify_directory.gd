extends SceneTree
## Abort the verification script before any suite can create a save elsewhere.
func _initialize() -> void:
	var target := OS.get_environment("TOWNGAME_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	if target.is_empty() or not actual.to_lower().begins_with(target.to_lower() + "/"):
		printerr("Godot user data is outside the disposable directory. Tests refused.")
		quit(1)
		return
	print("Disposable user data confirmed: ", actual)
	quit(0)
