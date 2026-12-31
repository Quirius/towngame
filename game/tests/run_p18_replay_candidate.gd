extends SceneTree
const D := preload("res://app/p18_replay_diagnostic.gd")
func _initialize()->void:
	var r:=D.run()
	print(JSON.stringify(D.summary(r)))
	quit(0 if r.ok and r.complete and r.agree else 1)
