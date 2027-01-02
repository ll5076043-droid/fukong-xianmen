class_name SectDefense
extends Node3D
## R4 守山实战（对照 three.js v6.9.6 的 DF，规则一致）：
##   灵兽分 2～3 波自云海跃上主峰，奔向大殿，围着山门撕咬；山门血量见顶部。
##   玩家：点灵兽附近落下金剑（剑气）；底部技能 天雷（30 灵气，8 秒）、万剑归宗（80 灵气，20 秒）、
##   护山阵（需护山阵柱或护山大阵，25 秒：震退灵兽、山门回血 15%）、撤阵（放弃）。
##   弟子自动御剑出剑（境界越高越快越狠），护山阵柱每 1.8 秒放电。最后一波（宗门 2 阶起）有妖王赤焰狼。
## 画面：v119 起用 BeastKit 的 Sketchfab 骨架动画妖兽（狼妖、火鸦、石甲兽，妖王赤焰狼、山魈、石甲兽王），边缘妖气 + 受击泛白叠加层，
##   GPU 粒子拖尾、天雷焦痕贴花、重击命中停顿、震屏。
## 随机数用自己的，不碰游戏随机数。

signal ended(result: Dictionary)

var tel_count := 0   # 测试读数：攻击预警圈亮过几次

const SKILLS := [
	{"id": "thunder", "nm": "天雷", "qi": 30, "cd": 8.0},
	{"id": "swords", "nm": "万剑归宗", "qi": 80, "cd": 20.0},
	{"id": "array", "nm": "护山阵", "qi": 0, "cd": 25.0},
	{"id": "flee", "nm": "撤阵", "qi": 0, "cd": 0.0},
]
const WOLF := "res://models/beasts/wolf.glb"   # 旧 Quaternius 狼，v119 起守山战不再用
## v119：各类妖兽的妖气颜色（边缘光）与妖王名
const RIM := {"wolf": Color(0.63, 0.48, 1.0), "wolf_boss": Color(1.0, 0.45, 0.18), "crow": Color(1.0, 0.5, 0.15),
	"golem": Color(0.3, 0.7, 0.9), "golem_boss": Color(0.35, 0.8, 1.0), "ape_boss": Color(1.0, 0.3, 0.2)}
const LUNGE := {"wolf": 0.45, "crow": 0.25}
const BOSS_NM := {"wolf": "赤焰狼", "ape": "山魈", "golem": "石甲兽王"}
const WOLF_LEN := 1.85          # 模型原始身长（米）
const TILE := 2.0

var sect: Node3D
var runtime: GameRuntime
var commands: GameCommands
var ui: GameUI
var vfx: SectVfx

var active := false
var paused := false               # 测试用：只手动 step
var wave := 0
var waves := 2
var to_spawn := 0
var spawn_t := 0.0
var gate_hp := 100.0
var gate_max := 100.0
var kills := 0
var boss := false
var beasts: Array = []            # Dictionary
var projs: Array = []
var drops: Array = []
var sk_cd := {}
var tap_cd := 0.0
var pillar_t := 0.0
var result: Dictionary = {}
var rng := RandomNumberGenerator.new()
var _fire_t := {}                 # 弟子 seed -> 下次出剑倒计时
var _hitstop := 0.0
var _shake := 0.0
var _edge: Array = []             # 主峰边缘格子的世界坐标
var _center := Vector3.ZERO
var _trail_mat: ParticleProcessMaterial
var _trail_mesh: QuadMesh
var _scorch: Texture2D
var _hp_mat: Array = []
var ui_layer: CanvasLayer
var _lbl_t: Label
var _lbl_s: Label
var _hp_fill: ColorRect
var _sk_btn := {}
var _sk_cover := {}
var _tip: Label
var _res_panel: PanelContainer


func _ready() -> void:
	rng.seed = 6969
	for s in SKILLS:
		sk_cd[s["id"]] = 0.0


# ---------------------------------------------------------------- 开始 / 结束 ----
func start() -> void:
	if active or runtime == null:
		return
	active = true
	runtime.set_meta("defend_active", true)
	result = {}
	wave = 0
	kills = 0
	boss = false
	_clear()
	gate_max = float(commands.defend_gate_max())
	gate_hp = gate_max
	waves = commands.defend_waves()
	for k in sk_cd:
		sk_cd[k] = 0.0
	_fire_t = {}
	_collect_edge()
	_build_ui()
	if ui != null:
		if ui.sheet.visible:
			ui.close()
		if ui.hud != null:
			ui.hud.visible = false
	var cam := _cam()
	if cam != null:
		(cam as Orbit).focus_at(target() + Vector3(0, 0.5, 0), 26.0)
	var anim: DiscipleAnim = sect.get("anim")
	if anim != null:
		anim.combat = self
	_next_wave()
	AudioKit.sfx("war")
	_shake = 0.4


func _clear() -> void:
	for e in beasts:
		(e["node"] as Node).queue_free()
	beasts.clear()
	for p in projs:
		(p["node"] as Node).queue_free()
	projs.clear()


func finish(win: bool, fled := false) -> void:
	if not active:
		return
	active = false
	runtime.set_meta("defend_active", false)
	var left := 0
	for e in beasts:
		if float(e["hp"]) > 0.0:
			left += 1
			if vfx != null:
				vfx.burst((e["node"] as Node3D).global_position + Vector3(0, 0.6, 0), Color(0.63, 0.48, 1.0), 20, 2.0, 0.2, 0.8)
	left += to_spawn
	_clear()
	var anim: DiscipleAnim = sect.get("anim")
	if anim != null:
		anim.combat = null
		for k in anim.brains:
			(anim.brains[k] as Dictionary).erase("shoot_t")
			(anim.brains[k] as Dictionary).erase("aim")
	result = commands.defend_result(win, fled, kills, boss, left, clampf(gate_hp / maxf(1.0, gate_max), 0.0, 1.0))
	if win and vfx != null:
		var t := target()
		vfx.pillar(t, 2.6, 18.0, Color(1.0, 0.91, 0.63), 1.6)
		vfx.ring(t, 6.0, Color(1.0, 0.83, 0.42), 1.2)
		vfx.burst(t + Vector3(0, 1, 0), Color(1.0, 0.91, 0.69), 120, 6.0, 0.24, 2.4, 6.0)
	AudioKit.sfx("ach" if win else "error")
	_show_result()
	ended.emit(result)


# ---------------------------------------------------------------- 地形 ----
func _collect_edge() -> void:
	_edge.clear()
	var tiles: Array = sect._isl_tiles.get(0, [])
	var set := {}
	for t in tiles:
		set[t] = true
	var c := Vector3.ZERO
	for t in tiles:
		c += Vector3(t.x * TILE, 0, t.y * TILE)
	if not tiles.is_empty():
		c /= float(tiles.size())
	_center = c
	for t in tiles:
		var tv: Vector2i = t
		var n := 0
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if set.has(tv + d):
				n += 1
		if n < 4:
			_edge.append(Vector3(tv.x * TILE, 0, tv.y * TILE))


func target() -> Vector3:
	for b in runtime.state["buildings"]:
		if b["type"] == "hall":
			var info: Dictionary = sect.building_info(int(b["id"]))
			if not info.is_empty():
				var p: Vector3 = info["pos"]
				return Vector3(p.x, sect.ground(p.x, p.z), p.z)
	return Vector3(_center.x, sect.ground(_center.x, _center.z), _center.z)


func _lvl() -> int:
	return int(runtime.state["level"])


# ---------------------------------------------------------------- 灵兽 ----
func _next_wave() -> void:
	wave += 1
	to_spawn = mini(14, 2 + _lvl() + wave * 2)
	spawn_t = 0.6
	if wave == waves and _lvl() >= 2:
		boss = true
	_toast("第 %d/%d 波灵兽自云海杀来%s" % [wave, waves, "，妖王亲至！" if wave == waves and _lvl() >= 2 else ""])
	AudioKit.sfx("event")


func _toast(t: String) -> void:
	if ui != null and ui.hud != null:
		ui.hud.show_toast(t)
	if _tip != null:
		_tip.text = t
		_tip.modulate.a = 1.0


func _spawn(is_boss: bool) -> void:
	if _edge.is_empty():
		return
	var land: Vector3 = _edge[rng.randi() % _edge.size()]
	var out := Vector3(land.x - _center.x, 0, land.z - _center.z)
	out = out.normalized() if out.length() > 0.1 else Vector3.FORWARD
	land -= out * 1.2
	land.y = sect.ground(land.x, land.z)
	var from := land + out * 9.0 + Vector3(0, -9.0, 0)
	var sc := (2.2 if is_boss else 0.75 + rng.randf() * 0.15)
	# v119：妖兽分种（只换模样，血量、速度、伤害和以前一样）
	var kind := pick_kind(is_boss)
	var bk := BeastKit.make(kind, RIM.get(kind + ("_boss" if is_boss else ""), RIM["wolf"]), (0.85 if is_boss else 0.55) * (0.6 if kind == "golem" else 1.0))
	var node: Node3D = bk["node"]
	add_child(node)
	node.scale = Vector3.ONE * sc
	node.global_position = from
	var mis: Array = bk["mis"]
	var ap: AnimationPlayer = bk["ap"]
	BeastKit.play(kind, ap, "run")
	var hp := roundf((320.0 if is_boss else 34.0) * (1.0 + 0.32 * (_lvl() - 1)) * (1.0 + wave * 0.18))
	var bar := _hp_bar(node, is_boss)
	var e := {"node": node, "ap": ap, "mis": mis, "boss": is_boss, "kind": kind, "body": bk["body"], "ov": bk["ov"], "jolt": 0.0, "sc": sc, "hp": hp, "mh": hp, "stage": 0, "t": 0.0,
		"sp": (1.5 if is_boss else 2.3 + rng.randf() * 0.8) * (1.0 + wave * 0.06), "dmg": 20.0 if is_boss else 4.0 + _lvl(),
		"atk": 0.0, "st": 0.0, "from": from, "land": land, "off": (rng.randf() - 0.5) * 1.6, "kb": Vector3.ZERO, "flash": 0.0,
		"dead": 0.0, "bar": bar, "clip": ""}
	beasts.append(e)
	if vfx != null:
		vfx.ring(land + Vector3(0, 0.05, 0), 5.0 if is_boss else 2.2, Color(1.0, 0.48, 0.23) if is_boss else Color(0.69, 0.49, 1.0), 1.1)
		vfx.burst(from + Vector3(0, 2, 0), Color(1.0, 0.54, 0.29) if is_boss else Color(0.63, 0.48, 1.0), 40 if is_boss else 12, 4.0, 0.22, 1.2)
	if is_boss:
		_shake = 0.7
		if vfx != null:
			vfx.shock(land, 1.3, 1.1)
		AudioKit.sfx("breakthrough")
		_toast("妖王 · " + BOSS_NM.get(kind, "赤焰狼"))
		frame_boss(land)


## v60：妖王出场时把镜头拉到妖王落点与山门之间，两者都在画面里（妖王偏上方，留出血条）
func frame_boss(land: Vector3) -> Dictionary:
	var cam := _cam()
	if cam == null or not (cam is Orbit):
		return {}
	var tg := target()
	var mid := land.lerp(tg, 0.4) + Vector3(0, 1.2, 0)
	var span := Vector2(land.x - tg.x, land.z - tg.z).length()
	var d := clampf(span * 1.35 + 8.0, 16.0, 40.0)
	var yaw := rad_to_deg(atan2(tg.x - land.x, tg.z - land.z))
	(cam as Orbit).set_goal(mid, d, yaw)
	(cam as Orbit).follow = Callable()
	return {"mid": mid, "d": d, "yaw": yaw}


func _play(e: Dictionary, role: String) -> bool:
	return BeastKit.play(str(e["kind"]), e["ap"], role)


## v119：普通妖兽按宗门阶数混编（1 阶只有狼妖，2 阶起有火鸦，3 阶起有石甲兽）；妖王按阶数换模样
func pick_kind(is_boss: bool) -> String:
	var lv := _lvl()
	if is_boss:
		return "wolf" if lv < 3 else ("ape" if lv < 5 else "golem")
	var r := rng.randf()
	if lv >= 3 and r < 0.2:
		return "golem"
	if lv >= 2 and r < 0.45:
		return "crow"
	return "wolf"


func _hp_bar(node: Node3D, is_boss: bool) -> Node3D:
	if _hp_mat.is_empty():
		for c in [Color(0, 0, 0, 0.55), Color(1.0, 0.29, 0.29), Color(1.0, 0.48, 0.23)]:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.no_depth_test = true
			m.render_priority = 10
			m.albedo_color = c
			m.fixed_size = false
			_hp_mat.append(m)
	var root := Node3D.new()
	root.name = "Hp"
	node.add_child(root)
	root.position = Vector3(0, 1.25, 0)
	var bg := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.08)
	bg.mesh = q
	bg.material_override = _hp_mat[0]
	root.add_child(bg)
	var fg := MeshInstance3D.new()
	var q2 := QuadMesh.new()
	q2.size = Vector2(0.86, 0.05)
	q2.center_offset = Vector3(0.43, 0, 0)
	fg.mesh = q2
	fg.material_override = _hp_mat[2 if is_boss else 1]
	fg.name = "Fill"
	fg.position = Vector3(-0.43, 0, 0.001)
	root.add_child(fg)
	root.visible = false
	return root


func hurt(e: Dictionary, dmg: float, col := Color(1.0, 0.91, 0.63), big := false) -> void:
	if float(e["hp"]) <= 0.0:
		return
	e["hp"] = float(e["hp"]) - dmg
	e["flash"] = 0.12
	(e["bar"] as Node3D).visible = true
	var p: Vector3 = (e["node"] as Node3D).global_position + Vector3(0, 1.1 * float(e["sc"]), 0)
	_float_text(p, "-%d" % int(round(dmg)), col, big or dmg >= 60.0)
	if float(e["hp"]) <= 0.0:
		_die(e)
	elif rng.randf() < 0.3 and int(e["stage"]) >= 1:
		e["jolt"] = 0.3
		if _play(e, "hit"):
			e["react"] = 0.35


func _die(e: Dictionary) -> void:
	kills += 1
	e["dead"] = 0.0001
	if not _play(e, "die"):
		var ap: AnimationPlayer = e["ap"]
		if ap != null:
			ap.speed_scale = 0.35
	(e["bar"] as Node3D).visible = false
	var p: Vector3 = (e["node"] as Node3D).global_position + Vector3(0, 0.5 * float(e["sc"]), 0)
	if vfx != null:
		var is_b: bool = e["boss"]
		vfx.burst(p, Color(1.0, 0.6, 0.35) if is_b else Color(0.56, 0.91, 1.0), 120 if is_b else 36, 6.0 if is_b else 3.2, 0.3 if is_b else 0.18, 1.1)
		vfx.ring(p - Vector3(0, 0.4, 0), 8.0 if is_b else 2.6, Color(1.0, 0.69, 0.44) if is_b else Color(0.62, 0.95, 1.0), 0.9)
	var q := (60 + 20 * _lvl()) if e["boss"] else (4 + _lvl())
	var res: Dictionary = runtime.state["res"]
	res["qi"] = minf(runtime.sim.qi_cap(), float(res["qi"]) + q)
	if e["boss"]:
		_hitstop = 0.18
		_shake = 0.8
		if vfx != null:
			vfx.shock((e["node"] as Node3D).global_position, 1.5, 1.2)
		AudioKit.sfx("breakthrough")
	else:
		AudioKit.sfx("upgrade")


# ---------------------------------------------------------------- 飞剑 ----
func fire(from: Vector3, e: Dictionary, dmg: float, gold: bool, spd := 16.0) -> void:
	var g := Node3D.new()
	add_child(g)
	g.global_position = from
	var mi := MeshInstance3D.new()
	mi.mesh = DiscipleAnim.sword_mesh()
	mi.scale = Vector3.ONE * 0.9
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.88, 0.54) if gold else Color(0.75, 0.94, 1.0)
	m.emission_enabled = true
	m.emission = m.albedo_color
	m.emission_energy_multiplier = 2.5
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(mi)
	g.add_child(_trail(Color(1.0, 0.85, 0.54) if gold else Color(0.62, 0.9, 1.0)))
	projs.append({"node": g, "e": e, "dmg": dmg, "gold": gold, "sp": spd, "t": 0.0})


## GPU 粒子拖尾（世界坐标，飞剑飞过留下一道光）
func _trail(col: Color) -> GPUParticles3D:
	if _trail_mat == null:
		_trail_mat = ParticleProcessMaterial.new()
		_trail_mat.direction = Vector3(0, 1, 0)
		_trail_mat.spread = 180.0
		_trail_mat.initial_velocity_min = 0.1
		_trail_mat.initial_velocity_max = 0.4
		_trail_mat.gravity = Vector3.ZERO
		_trail_mat.scale_min = 0.6
		_trail_mat.scale_max = 1.0
		var curve := CurveTexture.new()
		var c := Curve.new()
		c.add_point(Vector2(0, 1))
		c.add_point(Vector2(1, 0))
		curve.curve = c
		_trail_mat.scale_curve = curve
		_trail_mesh = QuadMesh.new()
		_trail_mesh.size = Vector2(0.22, 0.22)
		var dm := StandardMaterial3D.new()
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		dm.vertex_color_use_as_albedo = true
		dm.albedo_texture = SectVfx._dot_tex()
		_trail_mesh.material = dm
	var p := GPUParticles3D.new()
	p.amount = 28
	p.lifetime = 0.35
	p.local_coords = false
	p.process_material = _trail_mat
	p.draw_pass_1 = _trail_mesh
	# 颜色用 draw pass 材质的顶点色：给每条拖尾一份颜色
	var mat2 := _trail_mat.duplicate() as ParticleProcessMaterial
	mat2.color = col
	p.process_material = mat2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _upd_projs(dt: float) -> void:
	for i in range(projs.size() - 1, -1, -1):
		var p: Dictionary = projs[i]
		p["t"] = float(p["t"]) + dt
		var g: Node3D = p["node"]
		var e: Dictionary = p["e"]
		if e.is_empty() or float(e["hp"]) <= 0.0:
			var alt := nearest(g.global_position, 99.0)
			if alt.is_empty():
				g.queue_free()
				projs.remove_at(i)
				continue
			p["e"] = alt
			e = alt
		var tp: Vector3 = (e["node"] as Node3D).global_position + Vector3(0, 0.6 * float(e["sc"]), 0)
		var dv := tp - g.global_position
		var d := dv.length()
		if d < 0.35 + 0.2 * float(e["sc"]) or float(p["t"]) > 3.0:
			hurt(e, float(p["dmg"]), Color(1.0, 0.88, 0.54) if p["gold"] else Color(0.75, 0.94, 1.0))
			if vfx != null and projs.size() < 40:
				vfx.burst(g.global_position, Color(1.0, 0.88, 0.54) if p["gold"] else Color(0.75, 0.95, 1.0), 10, 2.4, 0.12, 0.4)
			g.queue_free()
			projs.remove_at(i)
			continue
		var mv := minf(d, float(p["sp"]) * dt)
		g.global_position += dv / d * mv
		# 移动后可能已经与目标重合，保留上一帧的朝向。
		if d - mv > 0.01:
			g.look_at(tp, Vector3.UP if absf(dv.normalized().y) < 0.98 else Vector3.RIGHT)
			g.rotate_object_local(Vector3.UP, PI)


func nearest(p: Vector3, maxd: float) -> Dictionary:
	var best: Dictionary = {}
	var bd := maxd * maxd
	for e in beasts:
		if float(e["hp"]) <= 0.0 or int(e["stage"]) < 1:
			continue
		var d := (e["node"] as Node3D).global_position.distance_squared_to(p)
		if d < bd:
			bd = d
			best = e
	return best


func front() -> Dictionary:
	return nearest(target(), 999.0)


func aoe(p: Vector3, r: float, dmg: float, col: Color) -> int:
	var n := 0
	for e in beasts.duplicate():
		if float(e["hp"]) <= 0.0:
			continue
		var q: Vector3 = (e["node"] as Node3D).global_position
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d < r + 0.3 * float(e["sc"]):
			hurt(e, dmg * (1.0 if d < r * 0.5 else 0.7), col, true)
			n += 1
	return n


# ---------------------------------------------------------------- 技能 ----
func skill_ready(id: String) -> bool:
	var s: Dictionary = _skill(id)
	if float(sk_cd.get(id, 0.0)) > 0.0:
		return false
	if id == "array" and not _has_array():
		return false
	if int(s.get("qi", 0)) > 0 and float(runtime.state["res"]["qi"]) < int(s["qi"]):
		return false
	return true


func _skill(id: String) -> Dictionary:
	for s in SKILLS:
		if s["id"] == id:
			return s
	return {}


func _has_array() -> bool:
	return runtime.actions.count_building("pillar") > 0 or runtime.actions.count_building("shield") > 0


func cast(id: String) -> bool:
	if not active:
		return false
	if id == "flee":
		finish(false, true)
		return true
	var s := _skill(id)
	if float(sk_cd[id]) > 0.0:
		return false
	if id == "array" and not _has_array():
		_toast("需先建造护山阵柱或护山大阵")
		return false
	var qi := int(s["qi"])
	var res: Dictionary = runtime.state["res"]
	if qi > 0 and float(res["qi"]) < qi:
		_toast("灵气不足（需 %d）" % qi)
		return false
	if id == "thunder":
		var e := front()
		if e.is_empty():
			_toast("暂无灵兽")
			return false
		var p: Vector3 = (e["node"] as Node3D).global_position
		p.y = sect.ground(p.x, p.z)
		if vfx != null:
			vfx.bolt(p + Vector3(0, 22, 0), p, Color(0.81, 0.89, 1.0), 0.45, 0.45)
			vfx.bolt(p + Vector3(rng.randf_range(-1, 1), 20, rng.randf_range(-1, 1)), p + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)), Color(0.88, 0.93, 1.0), 0.35, 0.3)
			vfx.flash(p + Vector3(0, 3, 0), Color(0.75, 0.85, 1.0), 10.0, 26.0, 0.4)
			vfx.ring(p + Vector3(0, 0.05, 0), 3.6, Color(0.74, 0.85, 1.0), 1.2)
			vfx.burst(p + Vector3(0, 0.3, 0), Color(0.85, 0.92, 1.0), 40, 5.0, 0.2, 0.8)
		_scorch_at(p, 2.6)
		aoe(p, 3.6, 70.0 + 25.0 * _lvl(), Color(0.85, 0.93, 1.0))
		_hitstop = maxf(_hitstop, 0.09)
		_shake = maxf(_shake, 0.5)
		AudioKit.sfx("breakthrough")
	elif id == "swords":
		var t := target()
		if vfx != null:
			vfx.ring(t + Vector3(0, 0.05, 0), 5.0, Color(1.0, 0.88, 0.54), 1.5)
			vfx.pillar(t, 1.6, 14.0, Color(1.0, 0.88, 0.54), 1.0)
		for e in beasts:
			if float(e["hp"]) <= 0.0 or int(e["stage"]) < 1:
				continue
			for k in 4:
				var from: Vector3 = (e["node"] as Node3D).global_position + Vector3(rng.randf_range(-1.5, 1.5), 9.0 + k * 1.5, rng.randf_range(-1.5, 1.5))
				_queue_fire(k * 0.11, from, e, 30.0 + 12.0 * _lvl())
		_shake = maxf(_shake, 0.3)
		AudioKit.sfx("breakthrough")
	elif id == "array":
		var t2 := target()
		if vfx != null:
			vfx.ring(t2 + Vector3(0, 0.1, 0), 16.0, Color(0.56, 0.85, 1.0), 1.6)
			vfx.pillar(t2, 10.0, 3.0, Color(0.56, 0.85, 1.0), 0.8)
			vfx.flash(t2 + Vector3(0, 4, 0), Color(0.8, 0.94, 1.0), 8.0, 40.0, 0.5)
		for e in beasts.duplicate():
			if float(e["hp"]) <= 0.0 or int(e["stage"]) < 1:
				continue
			var q: Vector3 = (e["node"] as Node3D).global_position
			var dv := Vector3(q.x - t2.x, 0, q.z - t2.z)
			var d := maxf(dv.length(), 0.01)
			if d < 16.0:
				e["kb"] = dv / d * 9.0
				e["st"] = 3.0
				hurt(e, 25.0 + 8.0 * _lvl(), Color(0.75, 0.91, 1.0))
		gate_hp = minf(gate_max, gate_hp + gate_max * 0.15)
		_shake = maxf(_shake, 0.5)
		AudioKit.sfx("war")
	if qi > 0:
		res["qi"] = float(res["qi"]) - qi
	sk_cd[id] = float(s["cd"])
	return true


var _pending: Array = []
func _queue_fire(delay: float, from: Vector3, e: Dictionary, dmg: float) -> void:
	_pending.append({"t": delay, "from": from, "e": e, "dmg": dmg})


## 天雷焦痕：贴花，几秒后淡出
func _scorch_at(p: Vector3, r: float) -> void:
	if _scorch == null:
		var img := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var d := Vector2(x - 63.5, y - 63.5).length() / 63.5
				var n := 0.75 + 0.25 * sin(atan2(y - 63.5, x - 63.5) * 7.0 + d * 9.0)
				var a := clampf((1.0 - d) * 1.6 * n, 0.0, 0.85)
				img.set_pixel(x, y, Color(0.06, 0.05, 0.05, a))
		_scorch = ImageTexture.create_from_image(img)
	var dc := Decal.new()
	dc.texture_albedo = _scorch
	dc.size = Vector3(r * 2.0, 3.0, r * 2.0)
	dc.upper_fade = 0.4
	dc.lower_fade = 0.4
	add_child(dc)
	dc.global_position = p + Vector3(0, 0.5, 0)
	var tw := create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(dc, "modulate:a", 0.0, 1.5)
	tw.tween_callback(dc.queue_free)


## 点屏出剑：点到的灵兽（屏幕 40 像素内或地面 2.4 格内）受剑气伤害，天上落下一柄金剑
func tap(pos: Vector2) -> bool:
	if not active:
		return false
	if tap_cd > 0.0:
		return true
	var cam := _cam()
	if cam == null:
		return true
	var g: Vector3 = sect.screen_to_ground(pos)
	tap_cd = 0.3
	var hit := 0
	for e in beasts.duplicate():
		if float(e["hp"]) <= 0.0 or int(e["stage"]) < 1:
			continue
		var q: Vector3 = (e["node"] as Node3D).global_position + Vector3(0, 0.5 * float(e["sc"]), 0)
		var dd := 99.0
		if not cam.is_position_behind(q):
			dd = cam.unproject_position(q).distance_to(pos) / (40.0 * _ui_scale())
		if g != Vector3.INF:
			dd = minf(dd, Vector2(q.x - g.x, q.z - g.z).length() / 2.4)
		if dd < 1.0:
			hurt(e, (16.0 + 7.0 * _lvl()) * (1.3 if dd < 0.5 else 1.0), Color(1.0, 0.95, 0.75))
			hit += 1
	if g != Vector3.INF:
		# v60：飞剑剑尖朝下从天而降（原来剑尖朝上），带一道剑光拖尾，插进地里停一下再散去；落地那一刻才炸开光环
		var sw := MeshInstance3D.new()
		sw.name = "DropSword"
		sw.mesh = DiscipleAnim.sword_mesh()
		add_child(sw)
		sw.global_position = g + Vector3(0, DROP_H, 0)
		sw.rotation = Vector3(PI / 2, rng.randf() * TAU, 0)
		sw.scale = Vector3.ONE * DROP_SC
		var trail := MeshInstance3D.new()
		trail.name = "Trail"
		var qm := QuadMesh.new()
		qm.size = Vector2(0.09, 1.0)
		trail.mesh = qm
		var tm := StandardMaterial3D.new()
		tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		tm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		tm.albedo_color = Color(1.0, 0.9, 0.6, 0.85)
		tm.cull_mode = BaseMaterial3D.CULL_DISABLED
		trail.material_override = tm
		add_child(trail)
		drops.append({"node": sw, "trail": trail, "y": g.y, "t": 0.0, "v": 18.0, "stuck": -1.0, "hit": hit})
	AudioKit.sfx("upgrade" if hit > 0 else "click")
	if AppSettings.get_b("vibrate") and OS.has_feature("mobile"):
		Input.vibrate_handheld(18 if hit > 0 else 6)
	if hit > 0:
		_hitstop = maxf(_hitstop, 0.04)
		_shake = maxf(_shake, 0.25)
	return true


func _ui_scale() -> float:
	var vp := get_viewport()
	return maxf(1.0, vp.get_visible_rect().size.x / 540.0) if vp != null else 1.0


func _cam() -> Camera3D:
	var it: Variant = sect.get("interact") if sect != null else null
	if it != null and (it as SectInteract).cam != null:
		return (it as SectInteract).cam
	var vp := get_viewport()
	return vp.get_camera_3d() if vp != null else null


# ---------------------------------------------------------------- 每帧 ----
func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("守山", _p0)


func _process_body(delta: float) -> void:
	if paused:
		return
	# 命中停顿：真实时间里冻结一小会儿
	if _hitstop > 0.0:
		_hitstop -= delta
		_apply_shake(delta)
		return
	step(delta)
	_apply_shake(delta)


func _apply_shake(delta: float) -> void:
	var cam := _cam()
	if cam == null:
		return
	if _shake > 0.0 and not AppSettings.get_b("shake"):
		_shake = 0.0   # R5b：设置里关了震屏
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 1.6)
		var a := _shake * _shake * 0.35
		cam.h_offset = rng.randf_range(-a, a)
		cam.v_offset = rng.randf_range(-a, a)
	elif cam.h_offset != 0.0 or cam.v_offset != 0.0:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


const DROP_H := 7.0
const DROP_SC := 2.0
const DROP_TIP := 0.67       # 剑尖到剑心（模型单位）
const DROP_STUCK := 0.45


## 一把落剑走一帧；返回 false 表示结束并已释放
func tick_drop(s: Dictionary, dt: float) -> bool:
	s["t"] = float(s["t"]) + dt
	var n: Node3D = s["node"]
	var tr: MeshInstance3D = s.get("trail")
	if not is_instance_valid(n):
		return false
	var floor_y := float(s["y"]) + DROP_TIP * DROP_SC * 0.45
	if float(s["stuck"]) < 0.0:
		s["v"] = float(s["v"]) + 90.0 * dt
		n.global_position.y = maxf(floor_y, n.global_position.y - float(s["v"]) * dt)
		if tr != null and is_instance_valid(tr):
			var top := minf(float(s["y"]) + DROP_H + 2.0, n.global_position.y + 0.6 + float(s["v"]) * 0.08)
			var bot := n.global_position.y + DROP_TIP * DROP_SC * 0.4
			tr.global_position = Vector3(n.global_position.x, (top + bot) * 0.5, n.global_position.z)
			tr.scale = Vector3(1, maxf(0.01, top - bot), 1)
		if n.global_position.y <= floor_y + 0.001 or float(s["t"]) > 1.0:
			s["stuck"] = 0.0
			var g := Vector3(n.global_position.x, float(s["y"]), n.global_position.z)
			if vfx != null:
				var col := Color(1.0, 0.94, 0.75)
				vfx.ring(g + Vector3(0, 0.05, 0), 2.4, col, 0.5)
				vfx.burst(g + Vector3(0, 0.3, 0), col, 24 if int(s.get("hit", 0)) > 0 else 10, 2.6, 0.14, 0.5)
			if tr != null and is_instance_valid(tr):
				tr.queue_free()
				s.erase("trail")
	else:
		s["stuck"] = float(s["stuck"]) + dt
		var k := float(s["stuck"]) / DROP_STUCK
		# 插地后微颤，最后缩回化光
		n.rotation.z = sin(float(s["stuck"]) * 60.0) * 0.06 * (1.0 - k)
		if k > 0.6:
			n.scale = Vector3.ONE * DROP_SC * maxf(0.01, 1.0 - (k - 0.6) / 0.4)
		if k >= 1.0:
			n.queue_free()
			return false
	return true


func step(dt: float) -> void:
	for i in range(drops.size() - 1, -1, -1):
		var s: Dictionary = drops[i]
		if not tick_drop(s, dt):
			drops.remove_at(i)
	if not active:
		return
	if ui != null and ui.sheet.visible:
		return
	tap_cd -= dt
	for k in sk_cd:
		sk_cd[k] = maxf(0.0, float(sk_cd[k]) - dt)
	for i in range(_pending.size() - 1, -1, -1):
		var q: Dictionary = _pending[i]
		q["t"] = float(q["t"]) - dt
		if float(q["t"]) <= 0.0:
			_pending.remove_at(i)
			fire(q["from"], q["e"], float(q["dmg"]), true, 22.0)
	if to_spawn > 0:
		spawn_t -= dt
		if spawn_t <= 0.0:
			spawn_t = 0.7 + rng.randf() * 0.6
			to_spawn -= 1
			_spawn(boss and to_spawn == 0 and wave == waves)
	var t := target()
	for e in beasts:
		_tick_beast(e, dt, t)
		if not active:
			return
	for i in range(beasts.size() - 1, -1, -1):
		var e: Dictionary = beasts[i]
		if float(e["dead"]) > 1.4:
			(e["node"] as Node).queue_free()
			beasts.remove_at(i)
	_disciples_fire(dt)
	pillar_t -= dt
	if pillar_t <= 0.0:
		pillar_t = 1.8
		_pillars()
	_upd_projs(dt)
	_upd_ui()
	var alive := false
	for e in beasts:
		if float(e["hp"]) > 0.0:
			alive = true
	if to_spawn == 0 and not alive:
		if wave >= waves:
			if beasts.is_empty() and projs.is_empty():
				finish(true)
		elif beasts.is_empty():
			_next_wave()


func _tick_beast(e: Dictionary, dt: float, t: Vector3) -> void:
	var g: Node3D = e["node"]
	e["t"] = float(e["t"]) + dt
	var body: Node3D = e["body"]
	var kind := str(e["kind"])
	var fly: bool = BeastKit.KINDS[kind]["fly"]
	if float(e["dead"]) > 0.0:
		e["dead"] = float(e["dead"]) + dt
		var dk := minf(1.0, float(e["dead"]) / 0.55)
		if not BeastKit.has_role(kind, "die"):
			# 没有倒地动作：侧翻倒下（火鸦直接坠地）
			body.rotation.z = lerpf(body.rotation.z, PI * 0.5, dk)
			if fly:
				body.position.y = maxf(0.0, body.position.y - dt * 6.0)
		if float(e["dead"]) > 0.9:
			g.position.y -= dt * 0.8
		return
	var flash := float(e["flash"])
	if flash > 0.0:
		e["flash"] = flash - dt
	var hv := clampf(flash / 0.12, 0.0, 1.0)
	if absf(hv - float(e.get("hv", -1.0))) > 0.001:
		e["hv"] = hv
		(e["ov"] as ShaderMaterial).set_shader_parameter("hit", hv)
	var fill: Node3D = (e["bar"] as Node3D).get_node("Fill")
	fill.scale.x = maxf(0.001, float(e["hp"]) / float(e["mh"]))
	if e.has("react"):
		e["react"] = float(e["react"]) - dt
		if float(e["react"]) <= 0.0:
			e.erase("react")
			e["clip"] = ""
	if int(e["stage"]) == 0:
		var k := minf(1.0, float(e["t"]) / 1.3)
		var a: Vector3 = e["from"]
		var b: Vector3 = e["land"]
		var p := a.lerp(b, k)
		p.y = lerpf(a.y, b.y, k) + sin(k * PI) * 7.0
		g.global_position = p
		var dir := Vector3(b.x - a.x, 0, b.z - a.z)
		if dir.length() > 0.01:
			g.rotation.y = atan2(dir.x, dir.z)
		if k >= 1.0:
			e["stage"] = 1
			if vfx != null:
				vfx.burst(b + Vector3(0, 0.2, 0), Color(0.75, 0.69, 0.56), 14, 2.0, 0.16, 0.6)
				vfx.ring(b + Vector3(0, 0.05, 0), 1.6, Color(0.63, 0.56, 1.0), 0.5)
		return
	var kb: Vector3 = e["kb"]
	if kb.length_squared() > 0.01:
		g.global_position += kb * dt
		e["kb"] = kb * exp(-dt * 4.0)
	var clip := "idle"
	if float(e["st"]) > 0.0:
		e["st"] = float(e["st"]) - dt
		clip = "hit" if BeastKit.has_role(kind, "hit") else "idle"
	else:
		var pos := g.global_position
		var dx := t.x - pos.x
		var dz := t.z - pos.z
		var d := Vector2(dx, dz).length()
		var stop_r := (4.2 if e["boss"] else 3.2 + absf(float(e["off"])))
		if d > stop_r:
			var ang := atan2(dx, dz) + float(e["off"]) * 0.35 * minf(1.0, d / 10.0)
			var mv := float(e["sp"]) * dt
			g.global_position += Vector3(sin(ang), 0, cos(ang)) * mv
			g.rotation.y = lerp_angle(g.rotation.y, ang, minf(1.0, dt * 8.0))
			clip = "run"
		else:
			g.rotation.y = lerp_angle(g.rotation.y, atan2(dx, dz), minf(1.0, dt * 8.0))
			clip = "atk"
			e["atk"] = float(e["atk"]) - dt
			# 重制 M4 攻击预警：扑咬落下前 0.45 秒，在它扑向的地面亮一圈红光（每次扑咬一次）
			if float(e["atk"]) <= 0.45 and not e.get("tel", false):
				e["tel"] = true
				tel_count += 1
				if vfx != null and beasts.size() <= 14 and d > 0.01:
					vfx.ring(Vector3(pos.x + dx / d * 1.1, sect.ground(pos.x, pos.z) + 0.05, pos.z + dz / d * 1.1), 1.7 if e["boss"] else 0.9, Color(1.0, 0.3, 0.2), 0.45)
			if float(e["atk"]) <= 0.0:
				e["atk"] = 1.6 if e["boss"] else 1.2
				e["tel"] = false
				gate_hp -= float(e["dmg"])
				if vfx != null:
					vfx.burst(pos + Vector3(dx / d * 1.2, 0.6, dz / d * 1.2), Color(1.0, 0.42, 0.29), 12, 2.0, 0.14, 0.5)
				_shake = maxf(_shake, 0.4 if e["boss"] else 0.15)
				if gate_hp <= 0.0:
					finish(false)
					return
	var gp := g.global_position
	g.global_position = Vector3(gp.x, sect.ground(gp.x, gp.z), gp.z)
	if not e.has("react") and str(e["clip"]) != clip:
		e["clip"] = clip
		_play(e, clip)
	_pose(e, body, clip, fly, dt)


## v119 程序动作：飞的悬在半空上下起伏、扑咬前冲（火鸦俯冲）、受击后仰
func _pose(e: Dictionary, body: Node3D, clip: String, fly: bool, dt: float) -> void:
	var t := float(e["t"])
	var lunge := 0.0
	if clip == "atk":
		var per := 1.6 if e["boss"] else 1.2
		var ph := 1.0 - clampf(float(e["atk"]) / per, 0.0, 1.0)
		lunge = pow(maxf(0.0, sin(ph * PI)), 2.0)
	var jolt := float(e["jolt"])
	if jolt > 0.0:
		e["jolt"] = maxf(0.0, jolt - dt)
	var y := 0.0
	if fly:
		y = 1.9 + sin(t * 2.6 + float(e["off"]) * 5.0) * 0.25 - lunge * 1.3
	var z := lunge * float(LUNGE.get(str(e["kind"]), 0.0)) - jolt * 0.9
	body.position = body.position.lerp(Vector3(0, y, z), minf(1.0, dt * 12.0))
	body.rotation.x = lerpf(body.rotation.x, -jolt * 0.8 + (lunge * 0.35 if fly else 0.0), minf(1.0, dt * 12.0))


## 弟子御剑：主峰上的弟子按境界定出剑间隔和伤害；角色转向灵兽、做出剑动作
func _disciples_fire(dt: float) -> void:
	var anim: DiscipleAnim = sect.get("anim")
	for d in runtime.state["disciples"]:
		if d.get("away", false) or int(d.get("isl", 0)) != 0:
			continue
		var key := float(d["seed"])
		var br: Dictionary = anim.brains.get(key, {}) if anim != null else {}
		if br.has("shoot_t"):
			br["shoot_t"] = float(br["shoot_t"]) - dt
			if float(br["shoot_t"]) <= 0.0:
				br.erase("shoot_t")
		var f := float(_fire_t.get(key, rng.randf())) - dt
		_fire_t[key] = f
		if f > 0.0:
			continue
		var from: Vector3 = (br["pos"] as Vector3) + Vector3(0, 0.9, 0) if not br.is_empty() else sect.disciple_pos(d) + Vector3(0, 0.9, 0)
		var e := nearest(from, 26.0)
		if e.is_empty():
			_fire_t[key] = 0.5
			continue
		var realm := int(d.get("realm", 0))
		_fire_t[key] = maxf(0.55, 1.9 - realm * 0.25) * (0.8 + rng.randf() * 0.4)
		fire(from, e, (9.0 + realm * 7.0) * (1.0 + 0.1 * _lvl()), realm >= 3, 14.0 + realm * 2.0)
		if not br.is_empty():
			br["shoot_t"] = 0.6
			br["aim"] = (e["node"] as Node3D).global_position


func _pillars() -> void:
	for b in runtime.state["buildings"]:
		if b["type"] != "pillar":
			continue
		var info: Dictionary = sect.building_info(int(b["id"]))
		if info.is_empty():
			continue
		var top: Vector3 = (info["pos"] as Vector3) + Vector3(0, 2.2, 0)
		var e := nearest(top, 13.0)
		if e.is_empty():
			continue
		var q: Vector3 = (e["node"] as Node3D).global_position + Vector3(0, 0.5 * float(e["sc"]), 0)
		if vfx != null:
			vfx.bolt(top, q, Color(0.62, 0.91, 1.0), 0.3, 0.18)
		hurt(e, (20.0 + 6.0 * _lvl()) * SectSim.mult(float(b["lvl"])), Color(0.62, 0.88, 1.0))


# ---------------------------------------------------------------- 飘字 ----
func _float_text(p: Vector3, t: String, col: Color, big: bool) -> void:
	var l := Label3D.new()
	l.text = t
	l.modulate = col
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.outline_size = 10
	l.font_size = 64 if big else 44
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	add_child(l)
	l.global_position = p
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 1.2, 0.8)
	tw.tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


# ---------------------------------------------------------------- 界面 ----
func _build_ui() -> void:
	if ui_layer != null:
		ui_layer.queue_free()
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 12
	ui_layer.name = "DefenseUI"
	add_child(ui_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(root)
	var top := PanelContainer.new()
	top.name = "Top"
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.anchor_left = 0.12
	top.anchor_right = 0.88
	top.offset_top = 64
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_stylebox_override("panel", _box(Color(0.06, 0.05, 0.04, 0.82), Color(0.78, 0.62, 0.32)))
	root.add_child(top)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(v)
	_lbl_t = Label.new()
	_lbl_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_t.add_theme_color_override("font_color", Color(1.0, 0.85, 0.54))
	_lbl_t.add_theme_font_size_override("font_size", 22)
	v.add_child(_lbl_t)
	_lbl_s = Label.new()
	_lbl_s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_s.add_theme_font_size_override("font_size", 15)
	_lbl_s.add_theme_color_override("font_color", Color(0.9, 0.88, 0.82))
	v.add_child(_lbl_s)
	var hpb := ColorRect.new()
	hpb.color = Color(0, 0, 0, 0.55)
	hpb.custom_minimum_size = Vector2(0, 12)
	v.add_child(hpb)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.31, 0.82, 1.0)
	_hp_fill.anchor_bottom = 1.0
	_hp_fill.anchor_right = 1.0
	hpb.add_child(_hp_fill)
	var bar := HBoxContainer.new()
	bar.name = "Bar"
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.offset_top = -120
	bar.offset_bottom = -24
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 10)
	root.add_child(bar)
	for s in SKILLS:
		var b := Button.new()
		b.name = "Sk_" + str(s["id"])
		b.custom_minimum_size = Vector2(108, 92)
		var sub := ""
		if int(s["qi"]) > 0:
			sub = "%d 灵气" % int(s["qi"])
		elif s["id"] == "array":
			sub = "需阵柱"
		elif s["id"] == "flee":
			sub = "放弃"
		b.text = str(s["nm"]) + "\n" + sub
		b.add_theme_font_size_override("font_size", 17)
		b.add_theme_stylebox_override("normal", _box(Color(0.10, 0.08, 0.06, 0.88), Color(0.78, 0.62, 0.32)))
		b.add_theme_stylebox_override("hover", _box(Color(0.16, 0.12, 0.08, 0.92), Color(1.0, 0.82, 0.45)))
		b.add_theme_stylebox_override("pressed", _box(Color(0.22, 0.16, 0.08, 0.95), Color(1.0, 0.9, 0.6)))
		b.add_theme_stylebox_override("disabled", _box(Color(0.08, 0.07, 0.06, 0.7), Color(0.4, 0.34, 0.24)))
		var sid := str(s["id"])
		b.pressed.connect(func(): cast(sid))
		bar.add_child(b)
		var cover := ColorRect.new()
		cover.color = Color(0, 0, 0, 0.55)
		cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cover.anchor_left = 0.0
		cover.anchor_right = 1.0
		cover.anchor_bottom = 1.0
		cover.anchor_top = 1.0
		b.add_child(cover)
		_sk_btn[sid] = b
		_sk_cover[sid] = cover
	_tip = Label.new()
	_tip.text = "点击灵兽附近施放剑气 · 弟子会自动御剑迎敌"
	_tip.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_tip.anchor_left = 0.0
	_tip.anchor_right = 1.0
	_tip.offset_top = -160
	_tip.offset_bottom = -128
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.add_theme_color_override("font_color", Color(0.81, 0.91, 1.0))
	_tip.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_tip.add_theme_constant_override("outline_size", 6)
	_tip.add_theme_font_size_override("font_size", 16)
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_tip)
	_upd_ui()


func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _upd_ui() -> void:
	if _lbl_t == null:
		return
	var left := to_spawn
	for e in beasts:
		if float(e["hp"]) > 0.0:
			left += 1
	_lbl_t.text = "守山之战 · 第 %d/%d 波" % [wave, waves]
	_lbl_s.text = "剩余灵兽 %d · 已斩 %d · 山门 %d/%d · 灵气 %d" % [left, kills, maxi(0, int(round(gate_hp))), int(gate_max), int(floor(float(runtime.state["res"]["qi"])))]
	var k := clampf(gate_hp / maxf(1.0, gate_max), 0.0, 1.0)
	_hp_fill.anchor_right = k
	_hp_fill.color = Color(0.31, 0.82, 1.0) if k > 0.5 else (Color(1.0, 0.69, 0.29) if k > 0.25 else Color(1.0, 0.29, 0.29))
	for s in SKILLS:
		var sid := str(s["id"])
		var c := float(sk_cd[sid])
		var m := maxf(0.001, float(s["cd"]))
		var cover: ColorRect = _sk_cover[sid]
		cover.anchor_top = 1.0 - (c / m if c > 0.0 else 0.0)
		(_sk_btn[sid] as Button).disabled = sid != "flee" and not skill_ready(sid) and c <= 0.0
	if _tip != null and _tip.modulate.a > 0.0:
		_tip.modulate.a = maxf(0.0, _tip.modulate.a - 0.004)


func _show_result() -> void:
	if _lbl_t != null:
		var bar: Node = ui_layer.get_child(0).get_node_or_null("Bar")
		if bar != null:
			bar.queue_free()
	_res_panel = PanelContainer.new()
	_res_panel.name = "Result"
	_res_panel.add_theme_stylebox_override("panel", _box(Color(0.07, 0.05, 0.04, 0.94), Color(0.9, 0.72, 0.38)))
	_res_panel.set_anchors_preset(Control.PRESET_CENTER)
	_res_panel.anchor_left = 0.08
	_res_panel.anchor_right = 0.92
	_res_panel.anchor_top = 0.36
	_res_panel.anchor_bottom = 0.36
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_res_panel.add_child(v)
	var t := Label.new()
	t.text = str(result.get("title", ""))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5) if result.get("win", false) else Color(1.0, 0.6, 0.5))
	v.add_child(t)
	var body := Label.new()
	body.text = str(result.get("text", ""))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 17)
	v.add_child(body)
	var ok := Button.new()
	ok.name = "Ok"
	ok.text = "收下战利品" if result.get("win", false) else "重整旗鼓"
	ok.custom_minimum_size = Vector2(0, 56)
	ok.add_theme_font_size_override("font_size", 19)
	ok.pressed.connect(close_result)
	v.add_child(ok)
	ui_layer.get_child(0).add_child(_res_panel)


func close_result() -> void:
	if ui_layer != null:
		ui_layer.queue_free()
		ui_layer = null
	_lbl_t = null
	_sk_btn = {}
	_sk_cover = {}
	if ui != null:
		if ui.hud != null:
			ui.hud.visible = true
		ui.render()
