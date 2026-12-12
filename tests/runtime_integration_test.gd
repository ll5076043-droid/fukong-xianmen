extends SceneTree
var good := 0
func check(label: String, condition: bool) -> void:
	assert(condition, label)
	good += 1
	print("PASS ", label)
func _init() -> void:
	SaveData.dir = "/tmp/world-integration-2d/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var runtime := GameRuntime.new()
	root.add_child(runtime)
	runtime.set_process(false)
	runtime.start(7, SaveData.new_state())
	check("new_world", runtime.world.W["regions"].size() == 9)
	check("shared_state", is_same(runtime.world.S, runtime.state) and is_same(runtime.sim.S, runtime.state))
	check("shared_rng", is_same(runtime.world.model.rng, runtime.sim.rng))
	var state: Dictionary = runtime.state
	state["res"]["stone"] = 9000
	var r := runtime.world.dispatch("train", 0, {"seed": state["disciples"][0]["seed"]})
	check("dispatch_live", r.get("ok", false) and state["disciples"][0]["away"])
	runtime.world.queue_event("cave")
	var snapshot := runtime.world.serialize()
	var raw := runtime.export_game()
	check("export_world", JSON.parse_string(raw)["world"] == JSON.parse_string(JSON.stringify(snapshot)))
	check("import_live", runtime.import_game(raw, 7))
	check("world_round_trip", JSON.parse_string(JSON.stringify(runtime.world.W)) == JSON.parse_string(JSON.stringify(snapshot)))
	check("restore_mission_away", runtime.state["disciples"][0]["away"])
	var uid: int = int(runtime.world.W["evq"][0]["uid"])
	check("restore_event_body", runtime.world.resolve_event(uid, 0).get("ok", false))
	check("event_chain_saved", runtime.world.W["chain"].size() == 1)
	var prior := runtime.export_game()
	check("reject_bad_import", not runtime.import_game("{bad json") and runtime.export_game().length() == prior.length())
	for i in 100: runtime._process(0.1)
	check("live_ticks", runtime.state["tickN"] >= 9 and runtime.world.W["d"] > 1)
	check("save_file", runtime.save_game())
	var loaded := SaveData.load_game()
	check("saved_world", loaded["state"]["_world"] == JSON.parse_string(JSON.stringify(runtime.world.serialize())))
	check("state_world_reference", is_same(runtime.state["_world"], runtime.world.W))
	print("RUNTIME_INTEGRATION_ALL_PASS ", good)
	for file in DirAccess.get_files_at(SaveData.dir): DirAccess.remove_absolute(SaveData.dir + file)
	DirAccess.remove_absolute(SaveData.dir)
	quit()
