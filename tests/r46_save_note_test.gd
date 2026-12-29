extends SceneTree
## v122 云机实测补漏：主档变空后启动，读档提示要弹给玩家（原来只存在 runtime.note 里没人显示）。
var fails := 0


func ok(name: String, c: bool, info := "") -> void:
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	run.call_deferred()


func run() -> void:
	SaveData.dir = "/tmp/r46-note/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	for f in DirAccess.get_files_at(SaveData.dir):
		DirAccess.remove_absolute(SaveData.dir.path_join(f))
	var s := SaveData.new_state()
	s["buildings"].append({"id": 1, "type": "hall", "x": 0, "z": 0, "lvl": 1, "rot": 0})
	s["day"] = 7
	SaveData.save(s, "t", true)
	s["day"] = 8
	SaveData.save(s, "t", true)
	var f := FileAccess.open(SaveData.dir.path_join(SaveData.SAVE_KEY + ".json"), FileAccess.WRITE)
	f.close()
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	for i in 4:
		await process_frame
	ok("restored_from_backup", int(main.runtime.state["day"]) == 7, str(main.runtime.state["day"]))
	var dlg: AcceptDialog = main.ui.root.find_child("SaveNote", true, false)
	ok("note_dialog_shown", dlg != null and dlg.visible)
	if dlg != null:
		var t: Label = dlg.find_child("SaveNoteText", true, false)
		ok("note_text", t != null and t.text.contains("备份一") and t.text.contains("空文件"), t.text if t != null else "")
	ok("note_logged", ErrorLog.full_text().contains("主存档损坏"))
	ok("note_cleared", main.runtime.note == "")
	await create_timer(0.1).timeout
	main.runtime.save_game()
	ok("main_rewritten", FileAccess.get_file_as_string(SaveData.dir.path_join(SaveData.SAVE_KEY + ".json")).length() > 100)
	# 低帧率：delta 很小也要按真实时间 30 秒自动存档
	var mp := SaveData.dir.path_join(SaveData.SAVE_KEY + ".json")
	DirAccess.remove_absolute(mp)
	var rt: GameRuntime = main.runtime
	rt.running = true
	rt.autosave = 0.0
	rt._auto_ms = Time.get_ticks_msec() - 10000
	rt._process_body(0.001)
	ok("no_autosave_before_30s", not FileAccess.file_exists(mp))
	rt._auto_ms = Time.get_ticks_msec() - 31000
	rt._process_body(0.001)
	ok("autosave_by_wall_clock", FileAccess.file_exists(mp))
	print("R46_SAVE_NOTE_ALL_PASS" if fails == 0 else "R46_SAVE_NOTE_FAILS %d" % fails)
	quit(0 if fails == 0 else 1)
