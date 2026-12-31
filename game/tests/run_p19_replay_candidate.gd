extends SceneTree
## The P19 replay diagnostic in its own process (no scene, no storage), for
## the cross-process digest comparison in verify_p19.ps1 before any pin.
const D := preload("res://app/p19_replay_diagnostic.gd")
func _initialize()->void:
	var r:=D.run()
	print(JSON.stringify(D.summary(r)))
	quit(0 if r.ok and r.complete and r.agree else 1)
