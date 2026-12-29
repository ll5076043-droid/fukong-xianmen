extends SceneTree
## 自动存档耗时测量（不进 run_all）：godot --headless --path . --script res://tests/bench_save.gd
## 读 s2_full 存档，先跑一段模拟让九州 / 编年史长起来，再把弟子、建筑放大到后期规模，分段计时 10 次取中位数。
func _init() -> void:
	run.call_deferred()


func med(a: Array) -> float:
	a.sort()
	return float(a[a.size() / 2])


func run() -> void:
	SaveData.dir = "/tmp/bench-save/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var rt := GameRuntime.new()
	root.add_child(rt)
	rt.start()
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.state["speed"] = 1
	for i in 3600:
		rt._process_body(1.0)
	_measure(rt, "s2_full+3600s")
	var S := rt.state
	var ds: Array = S["disciples"]
	var base := ds.size()
	while ds.size() < 60:
		var d: Dictionary = (ds[ds.size() % base] as Dictionary).duplicate(true)
		d["seed"] = float(ds.size()) / 61.0
		ds.append(d)
	var bs: Array = S["buildings"]
	var bn := bs.size()
	while bs.size() < 160:
		var b: Dictionary = (bs[bs.size() % bn] as Dictionary).duplicate(true)
		b["id"] = int(S["nextId"])
		S["nextId"] = int(S["nextId"]) + 1
		bs.append(b)
	for i in 3600:
		rt._process_body(1.0)
	_measure(rt, "late_60disc_160bld+7200s")
	quit(0)


func _measure(rt: GameRuntime, tag: String) -> void:
	var ser: Array = []
	var enc: Array = []
	var bak: Array = []
	var wr: Array = []
	var tot: Array = []
	var size := 0
	for i in 10:
		var t0 := Time.get_ticks_usec()
		var wser: Variant = rt.world.serialize()
		rt.state["_world"] = wser
		var data := SaveData.serialize(rt.state, "bench")
		var t1 := Time.get_ticks_usec()
		var js := JSON.stringify(data)
		var t2 := Time.get_ticks_usec()
		rt.state["_world"] = rt.world.W
		var o := SaveData._read(SaveData.SAVE_KEY + ".bak1")
		if (SaveData.diagnose(o) == "") if OS.has_environment("OLD") else SaveData._good(SaveData.SAVE_KEY + ".bak1", o):
			SaveData._copy_ok(SaveData.SAVE_KEY + ".bak2", o)
		var cur := SaveData._read(SaveData.SAVE_KEY)
		if (SaveData.diagnose(cur) == "") if OS.has_environment("OLD") else SaveData._good(SaveData.SAVE_KEY, cur):
			SaveData._copy_ok(SaveData.SAVE_KEY + ".bak1", cur)
		var t3 := Time.get_ticks_usec()
		SaveData._copy_ok(SaveData.SAVE_KEY, js)
		var t4 := Time.get_ticks_usec()
		size = js.length()
		ser.append(t1 - t0)
		enc.append(t2 - t1)
		bak.append(t3 - t2)
		wr.append(t4 - t3)
		var s0 := Time.get_ticks_usec()
		rt.save_game()
		tot.append(Time.get_ticks_usec() - s0)
	print("BENCH_SAVE %s bytes=%d disc=%d bld=%d | serialize %.2f ms | stringify %.2f ms | backup rotate %.2f ms | write main %.2f ms | save_game (no rotate) %.2f ms" % [tag, size, rt.state["disciples"].size(), rt.state["buildings"].size(), med(ser) / 1000.0, med(enc) / 1000.0, med(bak) / 1000.0, med(wr) / 1000.0, med(tot) / 1000.0])
