extends SceneTree
var snaps: Array
func snapshot(s: Dictionary, sim: SectSim) -> Dictionary:
	var ds := []
	for d in s["disciples"]:
		ds.append([d["seed"], d["rank"], d["peak"], d["realm"], d["xp"], d["secl"], d.get("away", false), d["job"], d["isl"], d.get("nb", 0)])
	return {"level": s["level"], "res": s["res"].duplicate(true), "rep": s["rep"], "buildings": s["buildings"].duplicate(true), "nextId": s["nextId"], "stats": s["stats"].duplicate(true), "sc": s["sc"].duplicate(true), "exp": s["exp"].duplicate(true) if s["exp"] != null else null, "ds": ds, "rn": sim.rng_n, "day": s["day"], "t": s["t"], "tick": s["tickN"], "wx": s["wx"], "wxT": s["wxT"], "ach": s["ach"].duplicate(true), "evT": s["evT"], "charge": s["edict"]["charge"]}
func _init() -> void:
	WorldExtended.JS_COMPAT = true  # v64：对拍 three.js 用旧规则
	var args := OS.get_cmdline_user_args()
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var results := []
	for c in cases:
		var s: Dictionary = SaveData.apply(SaveData.migrate(c["save"].duplicate(true)))
		for k in c.get("runtime", {}):
			s[k] = c["runtime"][k]
		s["_tide"] = {"on": 0, "t": 0, "next": 150}
		s["_tideMul"] = 1.0
		s["_orbs"] = 0
		var sim := SectSim.new(s, int(c["seed"]), SectSim.load_data())
		var act := SectActions.new(s, sim.rnd)
		act.bind_simulator(sim)
		snaps = []
		for op in c["ops"]:
			var kind: String = op[0]
			match kind:
				"lord": act.assign_lord(int(op[1]), int(op[2]))
				"place": act.place(op[1], int(op[2]), int(op[3]), int(op[4]) if op.size() > 4 else 0)
				"demo": act.demolish(int(op[1]))
				"upgrade": act.upgrade_building(int(op[1]))
				"level": act.upgrade_sect()
				"explore": act.explore(op[1])
				"big": act.competition()
				"comm": act.commissions()
				"deliver": act.complete_commission(int(op[1]))
				"recruit": act.recruit()
				"promote": act.promote(int(op[1]))
				"set": s[op[1]] = op[2]
				"tick":
					for i in int(op[1]):
						sim.step()
						snaps.append(snapshot(s, sim))
			if kind != "tick":
				snaps.append(snapshot(s, sim))
		results.append({"name": c["name"], "snaps": snaps})
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	f.close()
	print("OPERATIONS_GD_DONE ", results.size())
	quit()
