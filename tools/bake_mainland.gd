extends SceneTree
## 烘焙九州大地地形与林木：godot --headless -s tools/bake_mainland.gd
func _init() -> void:
	run.call_deferred()
func run() -> void:
	var rt := GameRuntime.new()
	root.add_child(rt)
	rt.start(2024)
	rt.running = false
	await process_frame
	var ml := Mainland.new()
	ml.runtime = rt
	ml.bake()
	print("BAKE_MAINLAND_DONE")
	quit()
