extends Node3D
## v101：传送观摩他方势力（owner 2026-12-26：在我的势力范围不用看到其他势力，要去其他势力可以通过地图传送，
## 跟随弟子的视角去看其他势力的建筑布局）。
## 从九州地图选一州 →「传送观摩」：本宗一名弟子从传送阵光柱里落在该势力浮岛的山门前，沿中轴走过广场、
## 绕配殿、到主殿前，镜头一直跟在弟子身后（可拖动旋转、捏合缩放）。只是观看，不改任何存档数据。
## 浮岛按该州原主势力的 FactionLook 布局：山门、中轴石径、广场镇物、左右配殿、楼塔、偏殿、主殿；
## 岛上是该势力服饰的弟子（守门、巡视、闲立）。

signal leave_requested

var runtime: GameRuntime
var region := 1
var fac := 0
var sky_look: SkyLook
var cam: Orbit
var walker: Node3D
var walker_ap: AnimationPlayer
var npcs: Array = []             # [{node, ap, a, b, t, walk}]
var route: Array = []            # 弟子巡游路线（世界坐标）
var route_i := 0
var arrive_t := 0.0              # 落地光柱倒计时
var beam: MeshInstance3D
var title: Label
var _tris := PackedVector3Array()
var buildings: Array = []        # 测试用：[{kind, slot}]
const R_TILES := 26              # 岛半径（格，一格 2 米）
const WALK := 2.2                # 米/秒
const ARRIVE := 1.6


func _ready() -> void:
	sky_look = SkyLook.create(self, "sect", -40.0, 110.0)
	if runtime != null and runtime.world != null:
		fac = home_faction(runtime, region)
	_build_isle()
	_build_layout()
	_spawn_npcs()
	_spawn_walker()
	_build_ui()


## 州 r 的原主势力（建筑风格归它）；没有就按州序号挑一个
static func home_faction(rt: GameRuntime, r: int) -> int:
	for f in rt.world.defs["FAC"]:
		if int(f["home"]) == r:
			return int(f["id"])
	return r % FactionLook.LOOKS.size()


func ground(x: float, z: float) -> float:
	var g := IslandGen.ground_at(_tris, x, z)
	return 0.0 if g == -INF else g


func _build_isle() -> void:
	var tiles: Array = []
	for t in IslandGen.blob(R_TILES):
		var d := Vector2(t).length()
		if d > float(R_TILES) - 2.5 and IslandGen.h2(t.x + region * 17, t.y, 5.0) > 0.55:
			continue
		tiles.append(t)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var L := FactionLook.of(fac)
	var r: Dictionary = IslandGen.build_into(st, tiles, 40.0 + region * 7.0, 1.3, int(L["theme"]))
	var m := st.commit()
	m.surface_set_material(0, IslandGen.material())
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = m
	add_child(mi)
	_tris = r["top_tris"]
	var deco := SectIsleDecor.new()
	deco.name = "IsleDecor"
	add_child(deco)
	deco.setup_theme({0: r["rim"]}, {0: r["centroid"]}, int(L["theme"]))
	# 石径：山门 → 广场 → 主殿，一条中轴，广场一圈
	var path := MeshInstance3D.new()
	path.name = "Path"
	var ps := SurfaceTool.new()
	ps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var R := float(R_TILES) * IslandGen.TILE
	var col := Color(0.44, 0.43, 0.41)
	_slab(ps, Vector3(0, 0, R * 0.95), Vector3(0, 0, R * 0.27), 4.6, col)
	_slab(ps, Vector3(0, 0, -R * 0.33), Vector3(0, 0, -R * 0.42), 4.6, col)
	for k in 20:
		var a0 := float(k) / 20.0 * TAU
		var a1 := float(k + 1) / 20.0 * TAU
		_slab(ps, Vector3(cos(a0) * R * 0.3, 0, sin(a0) * R * 0.3), Vector3(cos(a1) * R * 0.3, 0, sin(a1) * R * 0.3), 3.6, col)
	ps.generate_normals()
	var pm := ps.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	pm.surface_set_material(0, mat)
	path.mesh = pm
	add_child(path)


func _slab(st: SurfaceTool, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var d := b - a
	var n := maxi(1, int(d.length() / 1.6))
	var side := Vector3(-d.z, 0, d.x).normalized() * w * 0.5
	for i in n:
		var p0 := a + d * (float(i) / n)
		var p1 := a + d * (float(i + 1) / n)
		var c := col.darkened((IslandGen.h2(float(i), a.x + a.z, 3.0) - 0.5) * 0.18)
		var q := [p0 - side, p0 + side, p1 + side, p1 - side]
		for j in 4:
			q[j].y = ground(q[j].x, q[j].z) + 0.04
		st.set_color(c)
		for k in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(q[k])


func _place(kind: String, w: float, p: Vector3, yaw: float, slot: String) -> void:
	if not GlbKit.has(kind):
		return
	var mi := MeshInstance3D.new()
	mi.name = "B_%s_%s" % [slot, kind]
	mi.mesh = FactionLook.tinted_mesh(kind, fac)
	mi.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * w), Vector3(p.x, ground(p.x, p.z) - 0.05, p.z))
	add_child(mi)
	buildings.append({"kind": kind, "slot": slot})


func _build_layout() -> void:
	var L := FactionLook.of(fac)
	var R := float(R_TILES) * IslandGen.TILE
	_place(L["main"][0], L["main"][1], Vector3(0, 0, -R * 0.55), 0.0, "main")
	_place(L["gate"][0], L["gate"][1], Vector3(0, 0, R * 0.72), 0.0, "gate")
	_place(L["feature"][0], L["feature"][1], Vector3(0, 0, 0), 0.0, "feature")
	for sx in [-1.0, 1.0]:
		_place(L["side"][0], L["side"][1], Vector3(sx * R * 0.5, 0, -R * 0.05), -sx * PI * 0.5, "side")
		_place(L["tower"][0], L["tower"][1], Vector3(sx * R * 0.34, 0, R * 0.42), -sx * PI * 0.5, "tower")
		_place(L["wing"][0], L["wing"][1], Vector3(sx * R * 0.58, 0, -R * 0.5), -sx * PI * 0.35, "wing")
	# 势力旗：中轴两侧各三面，旗色取势力本色
	var fc := Color(0.8, 0.8, 0.8)
	if runtime != null and runtime.world != null:
		fc = Color(str(runtime.world.defs["FAC"][fac]["col"]))
	var fm := StandardMaterial3D.new()
	fm.albedo_color = fc
	fm.emission_enabled = true
	fm.emission = fc
	fm.emission_energy_multiplier = 0.25
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.28, 0.2, 0.15)
	for k in 3:
		for sx in [-1.0, 1.0]:
			var bp := Vector3(sx * 9.5, 0, R * (0.62 - 0.12 * float(k)))
			bp.y = ground(bp.x, bp.z)
			var pole := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.08
			cm.bottom_radius = 0.11
			cm.height = 6.5
			cm.radial_segments = 6
			pole.mesh = cm
			pole.material_override = pm
			pole.position = bp + Vector3(0, 3.25, 0)
			add_child(pole)
			var cloth := MeshInstance3D.new()
			cloth.name = "Flag"
			var qm := QuadMesh.new()
			qm.size = Vector2(1.1, 2.6)
			cloth.mesh = qm
			cloth.material_override = fm
			cloth.position = bp + Vector3(sx * -0.6, 5.0, 0)
			cloth.rotation.y = PI * 0.5
			add_child(cloth)
	# 中轴两侧的镇物 / 旗 / 灯
	var deco: String = L["deco"]
	for k in 4:
		for sx in [-1.0, 1.0]:
			var z := R * (0.62 - 0.22 * float(k))
			if absf(z) < R * 0.2:
				continue
			_place(deco, 1.6 if deco.begins_with("cz_") else (2.2 if deco == "x_lantern" else 3.0), Vector3(sx * 3.4, 0, z), 0.0 if sx < 0 else PI, "deco")


func _dress_char(ch: Node3D, f: int, key: float, g: int) -> void:
	FactionLook.dress(ch, f, key, g)
	for gi in ch.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _new_char(g: int) -> Array:
	var ch: Node3D = DiscipleAnim.instantiate_character(g)
	var ap := AnimationPlayer.new()
	ap.name = "AP"
	ch.add_child(ap)
	ap.add_animation_library("", DiscipleAnim._char_lib)
	ch.scale = Vector3.ONE * 1.25
	add_child(ch)
	return [ch, ap]


func _spawn_npcs() -> void:
	if not DiscipleAnim.char_assets():
		return
	var R := float(R_TILES) * IslandGen.TILE
	var L := FactionLook.of(fac)
	var female := bool(L.get("female", false))
	# 守门四人、主殿前二人、广场巡视四人
	var spots := [[Vector3(-4.5, 0, R * 0.66), false], [Vector3(4.5, 0, R * 0.66), false], [Vector3(-2.8, 0, -R * 0.36), false], [Vector3(2.8, 0, -R * 0.36), false],
		[Vector3(-R * 0.22, 0, R * 0.2), true], [Vector3(R * 0.22, 0, -R * 0.15), true], [Vector3(-R * 0.3, 0, -R * 0.2), true], [Vector3(R * 0.28, 0, R * 0.25), true],
		[Vector3(-R * 0.42, 0, R * 0.12), false], [Vector3(R * 0.44, 0, R * 0.1), false]]
	for i in spots.size():
		var g := 1 if female or (i % 3 == 1) else 0
		var pair := _new_char(g)
		var ch: Node3D = pair[0]
		var ap: AnimationPlayer = pair[1]
		ch.name = "Npc_%d" % i
		_dress_char(ch, fac, 7.3 + float(i) * 1.37 + float(region), g)
		var p: Vector3 = spots[i][0]
		var walk: bool = spots[i][1]
		var b := p + Vector3(cos(float(i)) * 7.0, 0, sin(float(i)) * 7.0)
		ch.position = Vector3(p.x, ground(p.x, p.z), p.z)
		ch.rotation.y = atan2(-p.x, -p.z) if not walk else 0.0
		if i < 4:
			ch.rotation.y = 0.0     # 守卫面朝山门外（+Z）
		var clip := "Walk_Loop" if walk else ("Idle_FoldArms_Loop" if i < 4 else "Idle_Loop")
		if ap.has_animation(clip):
			ap.play(clip)
			ap.seek(float(i) * 0.41, true)
		npcs.append({"node": ch, "ap": ap, "a": p, "b": b, "t": float(i) * 0.9, "walk": walk})


func _spawn_walker() -> void:
	var R := float(R_TILES) * IslandGen.TILE
	# 山门外 → 中轴 → 绕广场镇物左侧 → 左配殿前 → 主殿前 → 右配殿前 → 绕回广场右侧 → 中轴
	route = [Vector3(0, 0, R * 0.9), Vector3(0, 0, R * 0.5), Vector3(0, 0, R * 0.27), Vector3(-R * 0.22, 0, R * 0.14), Vector3(-R * 0.3, 0, -R * 0.06),
		Vector3(-R * 0.16, 0, -R * 0.27), Vector3(0, 0, -R * 0.33), Vector3(R * 0.16, 0, -R * 0.27), Vector3(R * 0.3, 0, -R * 0.06), Vector3(R * 0.22, 0, R * 0.14),
		Vector3(0, 0, R * 0.27), Vector3(0, 0, R * 0.5)]
	for i in route.size():
		var p: Vector3 = route[i]
		route[i] = Vector3(p.x, ground(p.x, p.z), p.z)
	var start: Vector3 = route[0]
	if DiscipleAnim.char_assets():
		var d := visitor_disciple()
		var g := int(d.get("g", 0))
		var pair := _new_char(g)
		walker = pair[0]
		walker_ap = pair[1]
		walker.name = "Visitor"
		if d.is_empty():
			CharDress.dress(walker, 1.0, g, 1)
		else:
			CharDress.dress(walker, float(d["seed"]), g, int(d["rank"]))
		for gi in walker.find_children("*", "GeometryInstance3D", true, false):
			(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		walker.position = start
		walker.rotation.y = PI
		if walker_ap.has_animation("Idle_Loop"):
			walker_ap.play("Idle_Loop")
	else:
		walker = Node3D.new()
		walker.position = start
		add_child(walker)
	route_i = 1
	arrive_t = ARRIVE
	# 传送光柱
	beam = MeshInstance3D.new()
	beam.name = "Beam"
	var cm := CylinderMesh.new()
	cm.top_radius = 1.1
	cm.bottom_radius = 1.4
	cm.height = 24.0
	beam.mesh = cm
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_color = Color(0.6, 0.9, 1.0, 0.45)
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = bm
	beam.position = start + Vector3(0, 12.0, 0)
	add_child(beam)
	cam = Orbit.new()
	cam.name = "VisitCam"
	cam.target = start + Vector3(0, 1.4, 0)
	cam.dist = 11.0
	cam.min_d = 4.0
	cam.max_d = 70.0
	cam.yaw = 0.0
	cam.pitch = -18.0
	cam.tilt = true
	cam.follow = _follow_pt
	add_child(cam)


func _follow_pt() -> Vector3:
	return walker.global_position + Vector3(0, 1.5, 0)


## 跟随的弟子：本宗第一位不在外的弟子（没有就用一位外门弟子的样子）
func visitor_disciple() -> Dictionary:
	if runtime == null:
		return {}
	for d in runtime.state["disciples"]:
		if not bool(d.get("away", false)):
			return d
	return {}


func _build_ui() -> void:
	var cl := CanvasLayer.new()
	cl.name = "VisitUI"
	cl.layer = 30
	add_child(cl)
	var font: Font = load("res://fonts/wenkai.ttf") as Font
	title = Label.new()
	title.name = "Title"
	var reg_name := ""
	if runtime != null and runtime.world != null:
		reg_name = str(runtime.world.defs["REG"][region]["name"])
	title.text = "%s · %s" % [reg_name, FactionLook.of(fac)["name"]]
	if font != null:
		title.add_theme_font_override("font", font)
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.72))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	title.add_theme_constant_override("outline_size", 10)
	title.anchor_left = 0.05
	title.anchor_top = 0.06
	cl.add_child(title)
	var back := Button.new()
	back.name = "BackToMap"
	back.text = "返回九州"
	if font != null:
		back.add_theme_font_override("font", font)
	back.add_theme_font_size_override("font_size", 26)
	back.anchor_left = 0.62
	back.anchor_right = 0.95
	back.anchor_top = 0.06
	back.anchor_bottom = 0.11
	back.pressed.connect(func() -> void: leave_requested.emit())
	cl.add_child(back)


func refresh_state() -> void:
	pass


func _process(dt: float) -> void:
	# 拖动旋转镜头时 Orbit 会暂停跟随，松手后接着跟
	if cam != null and not cam.follow.is_valid() and not cam.dragging:
		cam.follow = _follow_pt
	if arrive_t > 0.0:
		arrive_t -= dt
		if beam != null:
			(beam.material_override as StandardMaterial3D).albedo_color.a = 0.45 * clampf(arrive_t / ARRIVE, 0.0, 1.0)
			if arrive_t <= 0.0:
				beam.visible = false
				if walker_ap != null and walker_ap.has_animation("Walk_Loop"):
					walker_ap.play("Walk_Loop")
		return
	_walk(dt)
	for n in npcs:
		if not n["walk"]:
			continue
		var a: Vector3 = n["a"]
		var b: Vector3 = n["b"]
		var span := maxf(0.5, a.distance_to(b) / 1.4)
		n["t"] = fmod(float(n["t"]) + dt, span * 2.0)
		var u := float(n["t"]) / span
		var back := u > 1.0
		var k := 2.0 - u if back else u
		var p := a.lerp(b, k)
		var ch: Node3D = n["node"]
		ch.position = Vector3(p.x, ground(p.x, p.z), p.z)
		var dir := (a - b) if back else (b - a)
		ch.rotation.y = atan2(dir.x, dir.z)


func _walk(dt: float) -> void:
	if walker == null or route.is_empty():
		return
	var goal: Vector3 = route[route_i]
	var p := walker.position
	var to := Vector3(goal.x - p.x, 0, goal.z - p.z)
	var step := WALK * dt
	if to.length() <= step:
		route_i += 1
		if route_i >= route.size():
			route_i = 2          # 绕完一圈回到广场再绕
		return
	var dir := to.normalized()
	p += dir * step
	p.y = ground(p.x, p.z)
	walker.position = p
	var want := atan2(dir.x, dir.z)
	walker.rotation.y = lerp_angle(walker.rotation.y, want, clampf(dt * 6.0, 0.0, 1.0))
