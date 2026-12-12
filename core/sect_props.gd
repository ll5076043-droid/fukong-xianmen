class_name SectProps
extends Node3D
## v36 小景：大殿前香炉（带烟）、殿门两侧石灯、空地上的樱花树（飘花瓣）、岛沿垂下的藤蔓。
## 全部按地块确定性摆放（同一存档每次一样），每类一个 MultiMesh / 网格，合计约 8 次绘制。
## 只在地形或建筑变化时重建；不改存档、不用游戏随机数。

var sect: Node
var runtime: GameRuntime
var tiles: Dictionary = {}          # 被小景占用的地块（弟子不会走进去）
var lantern_pos: Array = []
var tree_pos: Array = []
var censer_pos := Vector3.INF
var vine_count := 0
var lanterns: MultiMeshInstance3D
var trees: MultiMeshInstance3D
var censer: MeshInstance3D
var vines: MeshInstance3D
var smoke: CPUParticles3D
var petals: CPUParticles3D
var _q := ""

const LANTERN_AT := ["hall", "ancestor", "shanmen", "lingguan", "chuangong", "library"]
const C_PINK := Color(0.93, 0.56, 0.68)
const C_PINK_L := Color(0.97, 0.70, 0.79)
const C_PINK_D := Color(0.80, 0.40, 0.55)
const C_BARK := Color(0.36, 0.24, 0.18)


static func hsh(x: float, y: float, k: float) -> float:
	var v := sin(x * 12.9898 + y * 78.233 + k * 37.719) * 43758.5453
	return v - floor(v)


# ------------------------------------------------------------------ 模型 ----
static func lantern_mesh() -> ArrayMesh:
	return ArchGen.build("prop_lantern", func():
		var s := ArchGen.C_STONE
		ArchGen.box(Vector3.ZERO, 0.24, 0.12, 0.24, s.darkened(0.08))
		ArchGen.cyl(Vector3(0, 0.12, 0), 0.08, 0.5, s, 6)
		ArchGen.box(Vector3(0, 0.62, 0), 0.2, 0.06, 0.2, s)
		ArchGen.box(Vector3(0, 0.68, 0), 0.15, 0.26, 0.15, s.lightened(0.05))
		ArchGen.box(Vector3(0, 0.71, 0), 0.155, 0.2, 0.09, Color(1.0, 0.78, 0.42), true)
		ArchGen.box(Vector3(0, 0.71, 0), 0.09, 0.2, 0.155, Color(1.0, 0.78, 0.42), true)
		ArchGen.cyl(Vector3(0, 0.94, 0), 0.28, 0.2, ArchGen.C_TILE, 4, 0.02)
		ArchGen.sphere(Vector3(0, 1.17, 0), 0.06, s, Vector3.ONE, 4, 6))


static func censer_mesh() -> ArrayMesh:
	return ArchGen.build("prop_censer", func():
		var b := Color(0.30, 0.27, 0.22)
		ArchGen.box(Vector3.ZERO, 0.55, 0.1, 0.55, ArchGen.C_STONE)
		for i in 3:
			var a := TAU * i / 3.0
			ArchGen.cyl(Vector3(cos(a) * 0.26, 0.1, sin(a) * 0.26), 0.05, 0.3, b.darkened(0.2), 5, 0.04)
		ArchGen.sphere(Vector3(0, 0.55, 0), 0.4, b, Vector3(1.0, 0.62, 1.0), 5, 10)
		ArchGen.cyl(Vector3(0, 0.74, 0), 0.36, 0.05, b.lightened(0.1), 10)
		ArchGen.hoop(Vector3(0.42, 0.68, 0), 0.08, 0.02, Basis(Vector3.UP, 0.0), ArchGen.C_GOLD, 8)
		ArchGen.hoop(Vector3(-0.42, 0.68, 0), 0.08, 0.02, Basis(Vector3.UP, 0.0), ArchGen.C_GOLD, 8)
		ArchGen.ring(Vector3(0, 0.80, 0), 0.16, 0.08, ArchGen.C_FIRE, 12, true)
		for i in 3:
			ArchGen.cyl(Vector3((i - 1) * 0.08, 0.8, 0.02), 0.012, 0.28, Color(0.75, 0.4, 0.25), 4))


static func tree_mesh() -> ArrayMesh:
	return ArchGen.build("prop_sakura", func():
		ArchGen.cyl(Vector3.ZERO, 0.16, 1.3, C_BARK, 7, 0.11)
		ArchGen.set_xf(Transform3D(Basis(Vector3.BACK, 0.55), Vector3(0, 1.2, 0)))
		ArchGen.cyl(Vector3.ZERO, 0.09, 0.9, C_BARK, 6, 0.05)
		ArchGen.set_xf(Transform3D(Basis(Vector3.BACK, -0.6).rotated(Vector3.UP, 0.7), Vector3(0, 1.1, 0)))
		ArchGen.cyl(Vector3.ZERO, 0.08, 0.85, C_BARK, 6, 0.05)
		ArchGen.set_xf(Transform3D.IDENTITY)
		var blobs := [[Vector3(0, 2.25, 0), 0.95, C_PINK], [Vector3(-0.75, 1.95, 0.2), 0.7, C_PINK_L], [Vector3(0.7, 1.9, -0.25), 0.72, C_PINK],
			[Vector3(0.2, 2.05, 0.7), 0.6, C_PINK_D], [Vector3(-0.25, 2.0, -0.7), 0.62, C_PINK_L], [Vector3(0.35, 2.75, 0.1), 0.55, C_PINK_L]]
		for bl in blobs:
			ArchGen.sphere(bl[0], bl[1], bl[2], Vector3(1.0, 0.78, 1.0), 6, 10)
		# 树下落花
		ArchGen.ring(Vector3(0, 0.03, 0), 0.75, 0.6, C_PINK_L.darkened(0.05), 12, false, 0.01), true)


static func vine_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
uniform float sway = 1.0;
void vertex() {
	float k = UV.y * UV.y;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.1 + w.x * 0.7 + w.z * 0.5) * 0.12 * k * sway;
	VERTEX.z += cos(TIME * 0.9 + w.z * 0.6) * 0.08 * k * sway;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
}
"""
	m.shader = sh
	return m


## 藤蔓：从岛沿外缘点垂下的细带，带交错叶片
static func vine_mesh(rims: Array, cens: Array) -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	var greens := [Color(0.22, 0.42, 0.18), Color(0.30, 0.50, 0.22), Color(0.18, 0.36, 0.20)]
	for i in rims.size():
		var rim: PackedVector3Array = rims[i]
		var c: Vector3 = cens[i]
		for j in rim.size():
			var p: Vector3 = rim[j]
			if hsh(p.x, p.z, 3.0) > 0.5:
				continue
			var out := Vector3(p.x - c.x, 0, p.z - c.z).normalized()
			var side := out.cross(Vector3.UP).normalized()
			var L := 1.4 + hsh(p.x, p.z, 5.0) * 3.2
			var segs := 6
			var col: Color = greens[int(hsh(p.x, p.z, 7.0) * 3.0) % 3]
			var top := p + out * 0.05 + Vector3.UP * 0.02
			for k in segs:
				var f0 := float(k) / segs
				var f1 := float(k + 1) / segs
				var a := top + out * (0.12 * f0) + Vector3.DOWN * L * f0 + side * sin(f0 * 5.0 + j) * 0.08
				var b := top + out * (0.12 * f1) + Vector3.DOWN * L * f1 + side * sin(f1 * 5.0 + j) * 0.08
				var w := 0.09 * (1.0 - f0 * 0.5)
				_v(st, a - side * w, col, f0, out)
				_v(st, a + side * w, col, f0, out)
				_v(st, b + side * w, col, f1, out)
				_v(st, a - side * w, col, f0, out)
				_v(st, b + side * w, col, f1, out)
				_v(st, b - side * w, col, f1, out)
				# 叶片（左右交错）
				var sd := side * (1.0 if k % 2 == 0 else -1.0)
				var lc := col.lightened(0.12)
				_v(st, b, lc, f1, out)
				_v(st, b + sd * 0.32 + Vector3.UP * 0.08 + out * 0.05, lc, f1, out)
				_v(st, b + sd * 0.16 + Vector3.DOWN * 0.18 + out * 0.08, lc, f1, out)
			n += 1
	var am := ArrayMesh.new()
	if n > 0:
		am = st.commit()
		am.surface_set_material(0, vine_material())
	return {"mesh": am, "n": n}


static func _v(st: SurfaceTool, p: Vector3, col: Color, f: float, nrm: Vector3) -> void:
	st.set_color(col)
	st.set_uv(Vector2(0, f))
	st.set_normal(nrm)
	st.add_vertex(p)


static func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t


static func _pmat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if tex != null:
		m.albedo_texture = tex
	return m


# ------------------------------------------------------------------ 摆放 ----
func _ready() -> void:
	lanterns = _mmi("Lanterns", lantern_mesh())
	trees = _mmi("SakuraTrees", tree_mesh())
	censer = MeshInstance3D.new()
	censer.name = "Censer"
	censer.mesh = censer_mesh()
	censer.visible = false
	add_child(censer)
	vines = MeshInstance3D.new()
	vines.name = "Vines"
	vines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(vines)
	smoke = CPUParticles3D.new()
	smoke.name = "IncenseSmoke"
	smoke.amount = 16
	smoke.lifetime = 3.6
	smoke.local_coords = false
	var sq := QuadMesh.new()
	sq.size = Vector2(0.5, 0.5)
	sq.material = _pmat(_soft_dot())
	smoke.mesh = sq
	smoke.direction = Vector3.UP
	smoke.spread = 8.0
	smoke.initial_velocity_min = 0.35
	smoke.initial_velocity_max = 0.55
	smoke.gravity = Vector3(0.12, 0.08, 0.04)
	smoke.scale_amount_min = 0.5
	smoke.scale_amount_max = 0.8
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.4))
	sc.add_point(Vector2(1, 2.2))
	smoke.scale_amount_curve = sc
	var sg := Gradient.new()
	sg.set_color(0, Color(0.95, 0.95, 0.92, 0.0))
	sg.add_point(0.15, Color(0.92, 0.92, 0.9, 0.5))
	sg.set_color(sg.get_point_count() - 1, Color(0.9, 0.9, 0.9, 0.0))
	smoke.color_ramp = sg
	smoke.emitting = false
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smoke)
	petals = CPUParticles3D.new()
	petals.name = "Petals"
	petals.amount = 40
	petals.lifetime = 7.0
	petals.local_coords = false
	var pq := QuadMesh.new()
	pq.size = Vector2(0.13, 0.1)
	pq.material = _pmat(null)
	petals.mesh = pq
	petals.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	petals.direction = Vector3(1, 0, 0.4)
	petals.spread = 180.0
	petals.initial_velocity_min = 0.1
	petals.initial_velocity_max = 0.4
	petals.gravity = Vector3(0.18, -0.32, 0.08)
	petals.angle_min = 0.0
	petals.angle_max = 360.0
	petals.angular_velocity_min = -90.0
	petals.angular_velocity_max = 90.0
	petals.color = C_PINK_L
	petals.emitting = false
	petals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(petals)


func _mmi(nm: String, mesh: Mesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	add_child(mi)
	return mi


func _bcenter(b: Dictionary, s: float) -> Vector3:
	return Vector3((float(b["x"]) + (s - 1.0) * 0.5) * 2.0, 0, (float(b["z"]) + (s - 1.0) * 0.5) * 2.0)


static func tile_of(p: Vector3) -> Vector2i:
	return Vector2i(int(round(p.x / 2.0)), int(round(p.z / 2.0)))


## 地形或建筑变了就重摆。rims/cens 是已拥有浮岛（不含正在升起的）的外沿与中心
func rebuild(rims: Array, cens: Array) -> void:
	if runtime == null or sect == null:
		return
	tiles.clear()
	lantern_pos.clear()
	tree_pos.clear()
	censer_pos = Vector3.INF
	var B: Dictionary = runtime.sim.B
	var occ := {}
	for b in runtime.state["buildings"]:
		var s := int(B.get(b["type"], {}).get("s", 1))
		for i in s:
			for j in s:
				occ[Vector2i(int(b["x"]) + i, int(b["z"]) + j)] = 1
	var land := {}
	var owned: Array = runtime.state["owned"]
	for isl in sect._isl_tiles:
		if int(isl) >= owned.size() or not owned[int(isl)] or int(isl) == int(sect.rising):
			continue
		for t in sect._isl_tiles[isl]:
			land[t] = 1
	# 殿门两侧石灯 + 大殿前香炉
	var hall_done := false
	for b in runtime.state["buildings"]:
		if not (b["type"] in LANTERN_AT):
			continue
		var s := float(B.get(b["type"], {}).get("s", 1))
		var c := _bcenter(b, s)
		var basis := Basis(Vector3.UP, deg_to_rad(float(b.get("rot", 0)) * 90.0))
		for sx in [-1.0, 1.0]:
			var p: Vector3 = c + basis * Vector3(sx * (s + 0.35), 0, s + 0.45)
			var t := tile_of(p)
			if land.has(t) and not occ.has(t):
				p.y = sect.ground(p.x, p.z)
				lantern_pos.append([p, basis])
		if b["type"] == "hall" and not hall_done:
			hall_done = true
			var cp: Vector3 = c + basis * Vector3(0, 0, s + 2.4)
			var ct := tile_of(cp)
			if land.has(ct) and not occ.has(ct):
				cp.y = sect.ground(cp.x, cp.z)
				censer_pos = cp
				tiles[ct] = 1
				censer.transform = Transform3D(basis, cp)
	# 樱花树：离建筑至少隔一格的空地，靠岛边的优先，确定性挑选；桥头附近不种
	var bends: Array = sect.get("_bridge_pts") if sect.get("_bridge_pts") != null else []
	var cands: Array = []
	for t in land:
		if occ.has(t) or tiles.has(t):
			continue
		var by_bridge := false
		for bp in bends:
			if Vector2(t.x * 2.0 - bp.x, t.y * 2.0 - bp.z).length() < 4.5:
				by_bridge = true
		if by_bridge:
			continue
		var near := false
		var edge := false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var q := Vector2i(t.x + dx, t.y + dz)
				if occ.has(q) or tiles.has(q):
					near = true
				if not land.has(q):
					edge = true
		if near:
			continue
		cands.append([t, hsh(t.x, t.y, 11.0) + (0.35 if edge else 0.0)])
	cands.sort_custom(func(a, b): return a[1] > b[1])
	var want := clampi(land.size() / 14, 3, 12)
	for cd in cands:
		if tree_pos.size() >= want:
			break
		var t: Vector2i = cd[0]
		var close := false
		for tp in tree_pos:
			if absi(tile_of(tp[0]).x - t.x) <= 1 and absi(tile_of(tp[0]).y - t.y) <= 1:
				close = true
		if close:
			continue
		var p := Vector3(t.x * 2.0 + (hsh(t.x, t.y, 2.0) - 0.5) * 0.5, 0, t.y * 2.0 + (hsh(t.x, t.y, 4.0) - 0.5) * 0.5)
		p.y = sect.ground(p.x, p.z)
		tree_pos.append([p, hsh(t.x, t.y, 6.0) * TAU, 0.85 + hsh(t.x, t.y, 8.0) * 0.45])
		tiles[t] = 1
	# 写进 MultiMesh
	var lm := lanterns.multimesh
	lm.instance_count = lantern_pos.size()
	for i in lantern_pos.size():
		lm.set_instance_transform(i, Transform3D(lantern_pos[i][1], lantern_pos[i][0]))
	var tm := trees.multimesh
	tm.instance_count = tree_pos.size()
	var pts := PackedVector3Array()
	for i in tree_pos.size():
		var tp: Array = tree_pos[i]
		tm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, tp[1]).scaled(Vector3.ONE * tp[2]), tp[0]))
		for k in 3:
			var a: float = TAU * k / 3.0 + float(tp[1])
			pts.append(tp[0] + Vector3(cos(a) * 0.7, 2.0, sin(a) * 0.7) * tp[2])
	censer.visible = censer_pos != Vector3.INF
	smoke.position = (censer_pos + Vector3.UP * 0.85) if censer.visible else Vector3.ZERO
	petals.emission_points = pts
	var vd := vine_mesh(rims, cens)
	vines.mesh = vd["mesh"]
	vine_count = int(vd["n"])
	_q = ""
	apply_quality(AppSettings.get_s("quality"))


func apply_quality(q: String) -> void:
	if q == _q:
		return
	_q = q
	var low := q == "low"
	smoke.emitting = censer.visible and not low
	smoke.visible = smoke.emitting
	petals.emitting = not low and not tree_pos.is_empty()
	petals.visible = petals.emitting
	petals.amount = clampi(tree_pos.size() * 5, 8, 48)
	trees.multimesh.visible_instance_count = mini(4, tree_pos.size()) if low else -1
	if vines.mesh != null and vines.mesh.get_surface_count() > 0:
		(vines.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("sway", 0.0 if low else 1.0)


func _process(_d: float) -> void:
	var q := AppSettings.get_s("quality")
	if q != _q:
		apply_quality(q)
