extends RefCounted
## Bounded P11 navigation context between scenes (navigation only: it opens,
## writes, migrates or deletes no save).
##
## The P11 menus open an earlier settlement in its own unchanged scene by
## leaving one entry on the root window before the scene change:
##   {scene, key, back, view}  open settlement key of scene directly; its
##                             Back returns to scene back, menu view.
## The entry is consumed once: every scene that reads it (P5-P11 selectors in
## _ready) removes it, and only the scene it names uses it. Without an entry
## every scene behaves exactly as before.
const META := "towngame_p11_route"
const HOME_SCENE := "res://ui/p11_main.tscn"


## Leaves the entry for the next scene (replacing any unused one).
static func offer(tree: SceneTree, scene: String, key: String, back: String, view: String) -> void:
	tree.root.set_meta(META, {"back": back, "key": key, "scene": scene, "view": view})


## The entry left for node's scene, removed so it is used at most once; {}
## when there is none or it names another scene (that stale entry is dropped).
static func take(node: Node) -> Dictionary:
	if not node.is_inside_tree():
		return {}
	var root := node.get_tree().root
	if not root.has_meta(META):
		return {}
	var entry: Variant = root.get_meta(META)
	root.remove_meta(META)
	if not entry is Dictionary or entry.get("scene", "") != node.scene_file_path or node.scene_file_path.is_empty():
		return {}
	return entry


## Goes to scene with entry (or calls handler(scene, entry) instead: tests).
static func go(node: Node, handler: Callable, scene: String, key: String, back: String, view: String) -> void:
	if handler.is_valid():
		handler.call(scene, {"back": back, "key": key, "scene": scene, "view": view})
		return
	offer(node.get_tree(), scene, key, back, view)
	node.get_tree().change_scene_to_file(scene)
