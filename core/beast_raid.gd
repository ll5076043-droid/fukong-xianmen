class_name BeastRaid
extends Node3D
## v30 妖兽袭山画面：黑蛟沿曲线 35 秒飞向目标浮岛，可点击迎战；到达时按规则结算（GameCommands.raid_arrive）。
## 计时只在宗门场景、游戏运行时推进；切到大地图或暂停时停住。进行中的袭山不存档。

signal resolved(text: String, good: bool)

var runtime: GameRuntime
var commands: GameCommands
var ground_of: Callable
var dragon: Node3D
var _ap: AnimationPlayer
var _uid := -1
var _start := Vector3.ZERO
var _end := Vector3.ZERO


func _ready() -> void:
	# v119：黑蛟换成 BeastKit 带骨架游动动画的蛟龙（原来是不会动的静态模型）
	var bk := BeastKit.make("jiao", Color(0.55, 0.35, 1.0), 0.6)
	dragon = bk["node"]
	dragon.name = "Dragon"
	dragon.visible = false
	add_child(dragon)
	_ap = bk["ap"]
	BeastKit.play("jiao", _ap, "run")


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
	# BeastKit 外壳 +Z 朝前；looking_at 让 -Z 对准方向，所以反向看
	dragon.transform = Transform3D(Basis.looking_at(-fwd, Vector3.UP), p)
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
