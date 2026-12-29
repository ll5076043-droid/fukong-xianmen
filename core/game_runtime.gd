class_name GameRuntime
extends Node
## Shared live simulation, independent of visual scene switching. UI binds to these APIs.
signal state_changed
var state: Dictionary
var sim: SectSim
var actions: SectActions
var world: WorldSystem
var note := ""
var seconds := 0.0
var autosave := 0.0
var _auto_ms := 0
var running := true
var ai: AiController
var realms: Realms
var ai_transport: AiTransport
var ai_gen := 0
var offline_summary := {}
## R5：灵光连击与晶簇冷却（不进存档）
var combo := {"n": 0, "t": -9.0}
var crystal_cd: Dictionary = {}
func ensure_ai() -> void:
	if ai_transport == null:
		ai_transport = AiTransport.new()
		ai_transport.name = "AiTransport"
		add_child(ai_transport)
	if ai == null:
		ai = AiController.new()
		ai.setup(self, ai_transport)
		ai.load_stats()
func start(seed := 2024, supplied: Dictionary = {}) -> void:
	var saved_at := 0
	if supplied.is_empty():
		var loaded := SaveData.load_game()
		note = loaded["note"]
		saved_at = int(loaded.get("savedAt", 0))
		state = loaded["state"] if loaded["state"] != null else SaveData.new_state()
	else: state = supplied
	if state["disciples"].is_empty() and state["buildings"].is_empty():
		state["buildings"].append({"id": state["nextId"], "type": "hall", "x": 0, "z": 0, "lvl": 1, "rot": 0})
		state["nextId"] += 1
		for value in [0.125, 0.375, 0.625]: state["disciples"].append(SaveData.make_disciple(value))
	state["_tide"] = {"on": 0, "t": 0, "next": 150}
	state["_tideMul"] = 1.0
	state["_orbs"] = 0
	sim = SectSim.new(state, seed, SectSim.load_data())
	actions = SectActions.new(state, sim.rnd)
	actions.bind_simulator(sim)
	world = WorldSystem.new(state, {}, seed)
	world.model.rng = sim.rng
	var restored: Variant = world.model.sanitize(state.get("_world")) if state.get("_world") != null else null
	world.W = restored if restored != null else world.model.new_world()
	world.restore_departures()
	state["_world"] = world.W
	# v103：两界人事（凡人武者与修士 NPC、天道派事）；对拍旧版规则时不挂
	realms = null
	world.realms = null
	if Realms.enabled():
		realms = Realms.new(self)
		world.realms = realms
		realms.st()
		realms.ensure_defs()
	ensure_ai()
	ai_gen += 1
	seconds = 0
	autosave = 0
	_auto_ms = 0
	offline_summary = {}
	if saved_at > 0:
		offline_summary = OfflineSettle.settle(self, saved_at)
func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("模拟", _p0)


func _process_body(delta: float) -> void:
	if not running or world == null: return
	var speed: float = state.get("speed", 1)
	seconds += delta * speed
	var dirty := false
	while seconds >= 1.0:
		seconds -= 1.0
		var _s0 := Prof.t0()
		sim.step()
		Prof.add("宗门结算", _s0)
		if not WorldExtended.JS_COMPAT and state.has("steward"):
			Steward.tick(self)   # v122 执事代管（在线才跑；离线结算不代管）
		dirty = true
	var expired := false
	for orb in sim.orb_payloads:
		orb["ttl"] -= delta
		if orb["ttl"] <= 0:
			expired = true
	if expired:
		for orb in sim.orb_payloads.duplicate():
			if orb["ttl"] <= 0:
				sim.orb_payloads.erase(orb)
				state["_orbs"] = maxi(0, int(state["_orbs"]) - 1)
		dirty = true
	var _w0 := Prof.t0()
	var d_before: float = float(world.W["d"])
	world.frame(delta, speed)
	if realms != null:
		realms.frame(float(world.W["d"]) - d_before)
	Prof.add("九州世界", _w0)
	if ai != null: ai.tick()
	# v122 云机实测：低帧率时引擎会压小每帧 delta，按 delta 累计的 30 秒要好几分钟才到，期间一直没自动存档。
	# 改成两者取先：累计 30 游戏秒，或距上次自动存档已过 30 秒真实时间。
	autosave += delta
	var now_ms := Time.get_ticks_msec()
	if _auto_ms == 0:
		_auto_ms = now_ms
	if autosave >= 30 or now_ms - _auto_ms >= 30000:
		autosave = 0
		_auto_ms = now_ms
		var _v0 := Prof.t0()
		save_game()
		Prof.add("自动存档", _v0)
	# v31：只在模拟真的推进了（每游戏秒一次）或灵光过期时通知界面；原来每帧都发，界面每帧重排一次中文文字
	if dirty:
		var _e0 := Prof.t0()
		state_changed.emit()
		Prof.add("刷新通知", _e0)
## v114：结局弹窗只弹一次。界面只问「要不要弹」，标记由运行时改（界面不直接写存档）
func take_popup(key: String) -> bool:
	var v: Variant = state.get(key)
	if v is Dictionary and not bool(v.get("shown", false)):
		v["shown"] = true
		return true
	return false


var _cmds: GameCommands = null
## 执事代管用的命令入口（与界面同一套规则，费用、成就一致）
func commands() -> GameCommands:
	if _cmds == null or _cmds.runtime != self:
		_cmds = GameCommands.new(self)
	return _cmds


func save_game() -> bool:
	if world == null: return false
	state["_world"] = world.serialize()
	var result := SaveData.save(state, "godot-2d")
	state["_world"] = world.W
	if not result:
		ErrorLog.push("save", "save_game 写入失败")
	return result
## 重置存档：开一局新宗门并立即覆盖槽1（其他存档位不动）
func reset_game(seed := 2024) -> void:
	start(seed, SaveData.new_state())
	save_game()
	state_changed.emit()
func export_game() -> String:
	return JSON.stringify(SaveData.serialize(state, "godot-2d", world.serialize()))
func import_game(raw: String, seed := 2024) -> bool:
	var parsed: Variant = SaveData.parse(raw)
	if parsed == null:
		ErrorLog.push("import", "导入失败：JSON/版本校验未通过")
		return false
	start(seed, SaveData.apply(parsed))
	state_changed.emit()
	return true
