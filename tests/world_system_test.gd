extends SceneTree
func _init() -> void:
	WorldExtended.JS_COMPAT = true  # v64：对拍 three.js 用旧规则
	var args := OS.get_cmdline_user_args()
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var out := []
	for c in cases:
		var core := WorldSystem.new(c["state"].duplicate(true), c["world"].duplicate(true), int(c["seed"]))
		var snaps := []
		for op in c["ops"]:
			var result: Dictionary
			if op[0] == "metrics":
				var rows := []
				for r in 9:
					for g in core.defs["GK"]:
						rows.append([r, g, core.price(r, g), core.quote(r, g, 0, false), core.quote(r, g, 1, false), core.quote(r, g, 20, false), core.quote(r, g, 20, true)])
				result = {"rows": rows, "power": core.player_power()}
			elif op[0] == "_queries":
				var regions := []
				var profiles := []
				for i in 9: regions.append(core.region_info(i))
				for d in core.S["disciples"]: profiles.append(core.profile_view(d))
				result = {"regions": regions, "profiles": profiles, "ach": core.achievement_list(), "tour": core.tour_state(), "script": core.script_state()}
			elif op[0] == "_black":
				result = core.black_buy(int(op[1]["r"]), int(op[1]["i"]))
			elif op[0] == "_siege":
				result = core.siege(int(op[1]))
			elif op[0] == "_report":
				result = core.war_report()
			elif op[0] == "_visit":
				core.visit_daily(true, op[1]["kind"], int(op[1]["f"]))
				result = {"ok": true}
			elif op[0] == "_propose":
				result = core.script_propose(op[1])
			elif op[0] == "_scriptday":
				core.script_daily()
				result = {"ok": true}
			elif op[0] == "_expstart":
				result = core.exp_start(op[1])
			elif op[0] == "_expstate":
				result = core.exp_state()
			elif op[0] == "_expchoose":
				result = core.exp_choose(op[1])
			elif op[0] == "_ach":
				core.ach_daily()
				result = {"ok": true}
			elif op[0] == "_tourday":
				core.tourney_daily()
				result = {"ok": true}
			elif op[0] == "_bonds":
				core.bonds_daily()
				result = {"ok": true}
			elif op[0] == "_track":
				core.track_wars()
				result = {"ok": true}
			elif op[0] == "_grudges":
				core.grudge_daily()
				result = {"ok": true}
			elif op[0] == "_dispatch":
				result = core.dispatch(op[1]["kind"], int(op[1]["r"]), op[1]["o"])
			elif op[0] == "_advance":
				core.advance_days(op[1])
				result = {"ok": true}
			elif op[0] == "_recall":
				result = {"ok": core.recall(int(op[1]))}
			elif op[0] == "_event":
				core.queue_event(op[1]["id"], op[1]["data"])
				result = {"ok": true}
			elif op[0] == "_resolve":
				result = core.resolve_event(int(core.W["evq"][0]["uid"]) if not core.W["evq"].is_empty() else 999, int(op[1]))
			elif op[0] == "_auction":
				result = core.auction_open()
			elif op[0] == "_bid":
				result = core.auction_bid()
			elif op[0] == "_close":
				result = core.auction_close()
			elif op[0] == "_tick":
				core.W["d"] += op[1]
				core.core_tick()
				result = {"ok": true}
			elif op[0] == "_branch":
				core.branch_daily()
				result = {"ok": true}
			elif op[0] == "_day":
				core.W["d"] = op[1]
				result = {"ok": true}
			elif op[0] == "_protect" or op[0] == "_hard":
				core.ensure()["protect" if op[0] == "_protect" else "hard"] = op[1]
				result = {"ok": true}
			else:
				result = core.act(op[0], op[1], "player")
			snaps.append({"result": result.duplicate(true), "S": core.S.duplicate(true), "W": core.W.duplicate(true), "rn": core.model.rng_n})
		out.append({"name": c["name"], "snaps": snaps})
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("WORLD_SYSTEM_DONE ", out.size())
	quit()
