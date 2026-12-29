extends SceneTree
## 场景生命周期测量（不进 run_all）：反复 宗门 <-> 九州、开关界面页，看节点 / 对象 / 孤儿节点是否一直涨。
func _init() -> void:
	run.call_deferred()


func snap(tag: String) -> void:
	print("BENCH_LIFE %s nodes=%d objects=%d orphans=%d resources=%d mem_static_mb=%.1f" % [tag,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT),
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])


func run() -> void:
	SaveData.dir = "/tmp/bench-life/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	for i in 5: await process_frame
	snap("start_sect")
	var pages := ["overview", "build", "disciples", "world", "market", "events", "records", "settings", "talk", "ai"]
	for cyc in 6:
		main.go("map")
		for i in 5: await process_frame
		main.go("sect")
		for i in 5: await process_frame
		for p in pages:
			main.ui.open_page(p)
			await process_frame
		main.ui.close()
		for i in 5: await process_frame
		snap("cycle_%d" % (cyc + 1))
	quit()
