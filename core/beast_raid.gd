class_name BeastRaid
extends Node3D
## v30 妖兽袭山画面：黑蛟沿曲线 35 秒飞向目标浮岛，可点击迎战；到达时按规则结算（GameCommands.raid_arrive）。
## 计时只在宗门场景、游戏运行时推进；切到大地图或暂停时停住。进行中的袭山不存档。

signal resolved(text: String, good: bool)

var runtime: GameRuntime
var commands: GameCommands
var ground_of: Callable
var dragon: MeshInstance3D
var _uid := -1
var _start := Vector3.ZERO
var _end := Vector3.ZERO
var _fit: Transform3D


func _ready() -> void:
	_fit = Prefab.fit("beast_jiao_dragon", 11.0, true)
	dragon = MeshInstance3D.new()
	dragon.name = "Dragon"
	dragon.mesh = Prefab.get_mesh("beast_jiao_dragon")
	dragon.visible = false
	add_child(dragon)


func current() -> Dictionary:
	if runtime == null:
		return {}
	for e in runtime.sim.event_payloads:
		if e.get("id") == "beast":
			return e
	return {}


func progress(e: Dictionary) -> float:
	return clampf(float(e.get("raid_t", 0.0)) / GameCommands.RAID_TIME, 0.0, 1.0)


func _setup(e: Dictionary) -> void:
	_uid = int(e["uid"])
	var data := SectSim.load_data()
	var t := commands.raid_target(e)
	var isl: Dictionary = data["islands"][t]
	var c := Vector3(float(isl["cx"]) * 2.0, 0, float(isl["cz"]) * 2.0)
	var a := GameCommands._h(float(_uid), 5.0) * TAU
	_start = c + Vector3(cos(a) * 140.0, 40.0, sin(a) * 140.0)
	var g: float = ground_of.call(c.x, c.z) if ground_of.is_valid() else 0.0
	if g == -INF:
		g = 0.0
	_end = c + Vector3(cos(a) * 6.0, g + 6.0, sin(a) * 6.0)


func step(delta: float) -> void:
	var e := current()
	if e.is_empty() or commands == null:
		dragon.visible = false
		_uid = -1
		return
	if int(e["uid"]) != _uid:
		_setup(e)
	if runtime.running:
		e["raid_t"] = float(e.get("raid_t", 0.0)) + delta
	var k := progress(e)
	var p := _start.lerp(_end, k) + Vector3(0, sin(k * PI) * 10.0 + sin(Time.get_ticks_msec() / 400.0) * 0.8, 0)
	var fwd := (_end - _start)
	fwd.y = 0.0
	fwd = fwd.normalized()
	dragon.visible = true
	# 模型长轴是 +X（头部在 +X 端），looking_at 只把 -Z 对准飞行方向，
	# 所以再绕 Y 偏航 +90°，把 +X 转到 -Z，让黑蛟头朝前飞。
	dragon.transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), p) * Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3.ZERO) * _fit
	if k >= 1.0:
		var r: Dictionary = commands.raid_arrive(e)
		resolved.emit(str(r.get("txt", "")), bool(r.get("ok", false)))
		dragon.visible = false
		_uid = -1


func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("兽潮", _p0)


func _process_body(delta: float) -> void:
	step(delta)


func screen_hit(cam: Camera3D, pos: Vector2) -> bool:
	if not dragon.visible or cam.is_position_behind(dragon.global_position):
		return false
	return cam.unproject_position(dragon.global_position).distance_to(pos) < 70.0
