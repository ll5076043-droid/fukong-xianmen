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
var green_trees: MultiMeshInstance3D   # R2：青叶灵木（不进 tree_pos，不飘花）
var green_pos: Array = []
var cliff_pines: MultiMeshInstance3D   # 重制 M1-E：崖松组（岛沿抓岩老松，向崖外倾）
var pine_rocks: MultiMeshInstance3D
var pine_pos: Array = []
var stream: MeshInstance3D          # 重制 M3：泉眼 → 溪 → 崖口瀑布（随建筑重算路线，不挡建造）
var stream_tiles: Array = []
var spring_rocks: MultiMeshInstance3D
var grass: MultiMeshInstance3D         # R2：实拍草丛 / 羊齿 / 灌木 / 苔石
var ferns: MultiMeshInstance3D
var dry: Dictionary = {}   # 重制 M3：丹霞 / 玄冰岛地块 -> 地貌号（不长羊齿；玄冰不种樱树，两岛都不种青叶灵木，改由主题景物点缀）
var shrubs: MultiMeshInstance3D
var rocks: MultiMeshInstance3D
var rock_vars: Array = []   # v95
var flora_counts: Dictionary = {}
var flora_xf: Dictionary = {}       # 每类实例变换（测试与调试用；无头模式下 MultiMesh 读不回变换）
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


## R2：樱花树换成自建枝干 + 樱花簇卡片模型（Flora）；旧的球形树冠保留为 tree_mesh_v36 备查
static func tree_mesh() -> ArrayMesh:
	return Flora.tree_mesh(Flora.BLOSSOM, 0, 1)


static func tree_mesh_v36() -> ArrayMesh:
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
	green_trees = _mmi("LingTrees", Flora.tree_mesh(Flora.GREEN, 0, 1))
	cliff_pines = _mmi("CliffPines", Flora.tree_mesh(Flora.PINE, 0, 1))
	pine_rocks = _mmi("PineRocks", Flora.rock_variants()[0] if not Flora.rock_variants().is_empty() else Flora.scan_mesh("rock_moss_set_02", "rock10"))
	grass = _mmi("GrassClumps", Flora.grass_mesh(AppSettings.get_s("quality")))
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ferns = _mmi("Ferns", Flora.scan_bundle("fern_02", Flora.FERN_PARTS, 2.4, 0.35, 5))
	shrubs = _mmi("Shrubs", Flora.lod_mesh(Flora.scan_bundle("shrub_02", Flora.SHRUB_PARTS, 1.15, 0.4, 7)))
	# 重制 M4（owner 828619e4）：小山石、灌木不投影；大石、松、树、建筑照旧
	shrubs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rocks = _mmi("MossRocks", Flora.scan_mesh("rock_moss_set_02", "rock10"))
	# v95：多种实拍山石轮换（Flora.rock_variants，归一 1 米宽）
	rock_vars.clear()
	for i in Flora.rock_variants().size():
		rock_vars.append(_mmi("Rocks_%d" % i, Flora.lod_mesh(Flora.rock_variants()[i])))
		(rock_vars[i] as MultiMeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stream = MeshInstance3D.new()
	stream.name = "Stream"
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stream)
	spring_rocks = _mmi("SpringRocks", Flora.rock_variants()[mini(1, Flora.rock_variants().size() - 1)] if not Flora.rock_variants().is_empty() else Flora.scan_mesh("rock_moss_set_02", "rock10"))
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
	flora_counts.clear()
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
	dry.clear()
	var owned: Array = runtime.state["owned"]
	for isl in sect._isl_tiles:
		if int(isl) >= owned.size() or not owned[int(isl)] or int(isl) == int(sect.rising):
			continue
		var th := SectSim.isle_theme(int(isl))
		for t in sect._isl_tiles[isl]:
			land[t] = 1
			if th == SectThemeScape.T_DANXIA or th == SectThemeScape.T_ICE:
				dry[t] = th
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
			# 重制 M1-E 入山组：主殿中轴外再一对石灯，标出来路（地块空且在岛上才放，不占建造格以外的地）
			for sx2 in [-1.0, 1.0]:
				var lp: Vector3 = c + basis * Vector3(sx2 * 1.6, 0, s + 4.6)
				var lt := tile_of(lp)
				if land.has(lt) and not occ.has(lt):
					lp.y = sect.ground(lp.x, lp.z)
					lantern_pos.append([lp, basis])
	_place_stream(land, occ)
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
		if int(dry.get(t, -1)) == SectThemeScape.T_ICE:
			continue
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
	_place_cliff_pines(land, occ, bends)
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
			pts.append(tp[0] + Vector3(cos(a) * 1.0, 3.0, sin(a) * 1.0) * tp[2])
	_place_flora(land, occ, cands)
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
	_grass_quality()
	var rim := sect.get_node_or_null("LiveSect/RimFlora") as MultiMeshInstance3D if sect != null else null
	if rim != null:
		rim.multimesh.mesh = Flora.grass_mesh(q, true)
	ferns.visible = not low
	if vines.mesh != null and vines.mesh.get_surface_count() > 0:
		(vines.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("sway", 0.0 if low else 1.0)


func _process(_d: float) -> void:
	var _p0 := Prof.t0()
	_process_body(_d)
	Prof.add("摆件", _p0)


func _process_body(_d: float) -> void:
	var q := AppSettings.get_s("quality")
	if q != _q:
		apply_quality(q)


## 重制 M3 溪流：从瀑布崖口所在的岛沿地块出发，在空地上广度优先找一条 5~9 格长的路到泉眼，
## 避开建筑及其相邻一圈；建筑一变就随 rebuild 重算（溪不占建造格，盖上去后改道或消失）。
const STREAM_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;
uniform vec3 deep : source_color = vec3(0.16, 0.30, 0.32);
uniform vec3 shallow : source_color = vec3(0.42, 0.58, 0.56);
void fragment() {
	float edge = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x);
	float f = UV.y * 3.0 - TIME * 0.55;
	float w = sin(f * 6.2831 + UV.x * 5.0) * 0.5 + sin(f * 13.0 - UV.x * 9.0 + 1.3) * 0.25;
	ALBEDO = mix(shallow, deep, edge * 0.8) + vec3(0.05) * max(w, 0.0);
	ALPHA = 0.82 * edge + 0.1;
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	NORMAL_MAP = normalize(vec3(0.5 + w * 0.12, 0.5 + cos(f * 9.0) * 0.08, 1.0)) * 0.5 + 0.5;
}
"""

func _place_stream(land: Dictionary, occ: Dictionary) -> void:
	stream_tiles.clear()
	stream.mesh = null
	spring_rocks.multimesh.instance_count = 0
	var fp: Vector3 = sect.get("fall_pt") if sect.get("fall_pt") != null else Vector3.INF
	if fp == Vector3.INF:
		return
	var block := {}
	for t in occ:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				block[Vector2i(t.x + dx, t.y + dz)] = 1
	# 崖口地块：离瀑布点最近的空地
	var mouth := Vector2i(999999, 0)
	var md := INF
	for t in land:
		if block.has(t):
			continue
		var d := Vector2(t.x * 2.0 - fp.x, t.y * 2.0 - fp.z).length()
		if d < md:
			md = d
			mouth = t
	if md > 4.0:
		return
	var prev := {mouth: mouth}
	var dist := {mouth: 0}
	var q: Array = [mouth]
	var hd := 0
	while hd < q.size():
		var c: Vector2i = q[hd]
		hd += 1
		if int(dist[c]) >= 9:
			continue
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + o
			if not land.has(n) or block.has(n) or dist.has(n):
				continue
			dist[n] = int(dist[c]) + 1
			prev[n] = c
			q.append(n)
	var src := Vector2i(999999, 0)
	var best := -INF
	for t in dist:
		var dd := int(dist[t])
		if dd < 5:
			continue
		var sc := float(dd) + hsh(t.x, t.y, 41.0) * 2.0
		if sc > best:
			best = sc
			src = t
	if src.x == 999999:
		return
	var path: Array = []
	var cur := src
	while true:
		path.append(cur)
		if cur == mouth:
			break
		cur = prev[cur]
	stream_tiles = path
	for t in path:
		tiles[t] = 1
	# 折线 → Chaikin 平滑，最后接到崖口
	var pts: Array = []
	for t in path:
		pts.append(Vector3(t.x * 2.0 + (hsh(t.x, t.y, 43.0) - 0.5) * 0.7, 0, t.y * 2.0 + (hsh(t.x, t.y, 44.0) - 0.5) * 0.7))
	pts.append(Vector3(fp.x, 0, fp.z))
	for it in 2:
		var sm: Array = [pts[0]]
		for i in pts.size() - 1:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			sm.append(a.lerp(b, 0.25))
			sm.append(a.lerp(b, 0.75))
		sm.append(pts[pts.size() - 1])
		pts = sm
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var acc := 0.0
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	for i in pts.size():
		var p: Vector3 = pts[i]
		var nx: Vector3 = pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
		nx.y = 0
		var side := Vector3(-nx.z, 0, nx.x).normalized()
		var w := lerpf(0.32, 0.55, float(i) / pts.size())
		var l := p - side * w
		var r := p + side * w
		l.y = sect.ground(l.x, l.z) + 0.05
		r.y = sect.ground(r.x, r.z) + 0.05
		if i > 0:
			acc += (pts[i] as Vector3).distance_to(pts[i - 1])
			var v0: float = (acc - (pts[i] as Vector3).distance_to(pts[i - 1])) / 2.0
			var v1 := acc / 2.0
			for v in [[prev_l, Vector2(0, v0)], [prev_r, Vector2(1, v0)], [r, Vector2(1, v1)], [prev_l, Vector2(0, v0)], [r, Vector2(1, v1)], [l, Vector2(0, v1)]]:
				st.set_normal(Vector3.UP)
				st.set_uv(v[1])
				st.add_vertex(v[0])
		prev_l = l
		prev_r = r
	var m := st.commit()
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = STREAM_SHADER
	mat.shader = sh
	m.surface_set_material(0, mat)
	stream.mesh = m
	# 泉眼：三块山石围一汪
	var sp: Vector3 = pts[0]
	var rm := spring_rocks.multimesh
	rm.instance_count = 3
	for k in 3:
		var a := TAU * k / 3.0 + hsh(src.x, src.y, 45.0) * TAU
		var rp := sp + Vector3(cos(a), 0, sin(a)) * 0.75
		rp.y = sect.ground(rp.x, rp.z) - 0.1
		rm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * (0.45 + 0.2 * k)), rp))
	flora_counts["stream_tiles"] = path.size()


## 重制 M1-E 崖松组：岛沿空地上种几株老松，树根贴真实地面、略向崖外倾，根旁压一块山石。
## 主殿正前方 ±30° 扇区不种（留出入口与看向云海的空隙）；确定性，不写存档。
func _place_cliff_pines(land: Dictionary, occ: Dictionary, bends: Array) -> void:
	pine_pos.clear()
	var hall_c := Vector3.INF
	var hall_f := Vector3.BACK
	for b in runtime.state["buildings"]:
		if str(b["type"]) == "hall":
			hall_c = _bcenter(b, float(runtime.sim.B["hall"]["s"]))
			hall_f = Basis(Vector3.UP, deg_to_rad(float(b.get("rot", 0)) * 90.0)) * Vector3.BACK
			break
	var cands: Array = []
	for t in land:
		if occ.has(t) or tiles.has(t):
			continue
		var out := Vector2.ZERO
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not land.has(t + o):
				out += Vector2(o)
		if out == Vector2.ZERO:
			continue
		var near := false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				if occ.has(Vector2i(t.x + dx, t.y + dz)):
					near = true
		if near:
			continue
		var by_bridge := false
		for bp in bends:
			if Vector2(t.x * 2.0 - bp.x, t.y * 2.0 - bp.z).length() < 5.0:
				by_bridge = true
		if by_bridge:
			continue
		if hall_c != Vector3.INF:
			var d := Vector3(t.x * 2.0 - hall_c.x, 0, t.y * 2.0 - hall_c.z)
			if d.length() > 0.1 and d.normalized().dot(hall_f) > 0.866:
				continue
		cands.append([t, out.normalized(), hsh(t.x, t.y, 31.0)])
	cands.sort_custom(func(a, b): return a[2] > b[2])
	var want := clampi(cands.size() / 8, 2, 5)
	for cd in cands:
		if pine_pos.size() >= want:
			break
		var t: Vector2i = cd[0]
		var close := false
		for pp in pine_pos:
			if tile_of(pp[0]).distance_to(t) < 3.0:
				close = true
		if close:
			continue
		var o: Vector2 = cd[1]
		var p := Vector3(t.x * 2.0 + o.x * 0.45, 0, t.y * 2.0 + o.y * 0.45)
		p.y = sect.ground(p.x, p.z) - 0.05
		var lean := Basis(Vector3(o.y, 0, -o.x).normalized(), deg_to_rad(9.0 + hsh(t.x, t.y, 33.0) * 7.0))
		var sc := 0.75 + hsh(t.x, t.y, 34.0) * 0.35
		var basis := lean * Basis(Vector3.UP, hsh(t.x, t.y, 35.0) * TAU).scaled(Vector3.ONE * sc)
		var rp := Vector3(p.x - o.x * 0.55 + o.y * 0.35, 0, p.z - o.y * 0.55 - o.x * 0.35)
		rp.y = sect.ground(rp.x, rp.z) - 0.12
		pine_pos.append([p, basis, rp, 0.55 + hsh(t.x, t.y, 36.0) * 0.4])
		tiles[t] = 1
	var pm := cliff_pines.multimesh
	pm.instance_count = pine_pos.size()
	var rm := pine_rocks.multimesh
	rm.instance_count = pine_pos.size()
	for i in pine_pos.size():
		var pp: Array = pine_pos[i]
		pm.set_instance_transform(i, Transform3D(pp[1], pp[0]))
		rm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(i) * 1.7).scaled(Vector3.ONE * float(pp[3])), pp[2]))
	flora_counts["cliff_pine"] = pine_pos.size()


## R2：青叶灵木 + 实拍草丛 / 羊齿 / 灌木 / 苔石。确定性；避开建筑、小景、石板路
func _place_flora(land: Dictionary, occ: Dictionary, cands: Array) -> void:
	green_pos.clear()
	var tm := green_trees.multimesh
	var want := clampi(land.size() / 22, 2, 8)
	for cd in cands:
		if green_pos.size() >= want:
			break
		var t: Vector2i = cd[0]
		if tiles.has(t) or hsh(t.x, t.y, 21.0) < 0.5 or dry.has(t):
			continue
		var close := false
		for q in tiles:
			if absi(q.x - t.x) <= 1 and absi(q.y - t.y) <= 1:
				close = true
				break
		if close:
			continue
		var p := Vector3(t.x * 2.0 + (hsh(t.x, t.y, 22.0) - 0.5) * 0.6, 0, t.y * 2.0 + (hsh(t.x, t.y, 23.0) - 0.5) * 0.6)
		p.y = sect.ground(p.x, p.z)
		green_pos.append([p, hsh(t.x, t.y, 24.0) * TAU, 0.8 + hsh(t.x, t.y, 25.0) * 0.4])
		tiles[t] = 1
	tm.instance_count = green_pos.size()
	for i in green_pos.size():
		var gp: Array = green_pos[i]
		tm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, gp[1]).scaled(Vector3.ONE * gp[2]), gp[0]))
	# 草丛 / 羊齿 / 灌木 / 石：每块空地按哈希决定放什么
	var g_x: Array = []
	var f_x: Array = []
	var s_x: Array = []
	var r_x: Array = []
	for t in land:
		if occ.has(t):
			continue
		var near_b := false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				if occ.has(Vector2i(t.x + dx, t.y + dz)):
					near_b = true
		var edge := false
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not land.has(t + o):
				edge = true
		var h1 := hsh(t.x, t.y, 31.0)
		var h2 := hsh(t.x, t.y, 32.0)
		var base := Vector3(t.x * 2.0, 0, t.y * 2.0)
		# 草丛：每块地 1~2 丛（靠建筑的少放，石板路上不放）
		var n_g := 0 if near_b else (2 if h1 > 0.55 else 1)
		if int(dry.get(t, -1)) == SectThemeScape.T_ICE and h1 < 0.75:
			n_g = 0   # 玄冰岛积雪地只零星露出草尖
		for k in n_g:
			var p := base + Vector3((hsh(t.x, t.y, 40.0 + k) - 0.5) * 1.7, 0, (hsh(t.x, t.y, 50.0 + k) - 0.5) * 1.7)
			if sect.has_method("path_at") and sect.path_at(p.x, p.z) > 0.3:
				continue
			g_x.append(_on_ground(p, hsh(t.x, t.y, 60.0 + k) * TAU, 0.8 + hsh(t.x, t.y, 70.0 + k) * 0.5))
		if tiles.has(t):
			continue
		if edge and h2 > 0.62:
			var p2 := base + Vector3((h1 - 0.5) * 1.2, 0, (h2 - 0.5) * 1.2)
			r_x.append(_on_ground(p2 - Vector3.UP * 0.25, h1 * TAU, 0.9 + h2 * 0.9))
			tiles[t] = 1
		elif not near_b and h2 < 0.12:
			s_x.append(_on_ground(base, h1 * TAU, 0.9 + h2 * 2.0))
			tiles[t] = 1
		elif h2 > 0.2 and h2 < 0.32 and not dry.has(t):
			f_x.append(_on_ground(base + Vector3((h1 - 0.5), 0, (h2 - 0.5)), h1 * TAU, 0.9 + h1 * 0.4))
	# 重制 M3 林下组：每棵樱树 / 灵木脚下两丛羊齿、一块半埋小石，让树和地面接上（石道上不放）
	var under: Array = tree_pos + green_pos
	for i in under.size():
		var tp: Vector3 = under[i][0]
		var a0 := hsh(tp.x, tp.z, 81.0) * TAU
		for k in 2:
			var a := a0 + k * 2.4
			var fp := Vector3(tp.x + cos(a) * (0.9 + 0.3 * k), 0, tp.z + sin(a) * (0.9 + 0.3 * k))
			if sect.path_at(fp.x, fp.z) > 0.3 or dry.has(tile_of(fp)):
				continue
			f_x.append(_on_ground(fp, a, 0.75 + 0.2 * k))
		var ra := a0 + 4.2
		var rp := Vector3(tp.x + cos(ra) * 1.1, 0, tp.z + sin(ra) * 1.1)
		if sect.path_at(rp.x, rp.z) <= 0.3:
			r_x.append(_on_ground(rp - Vector3.UP * 0.2, ra, 0.45 + hsh(tp.x, tp.z, 82.0) * 0.25))
	_fill_grass(g_x)
	_fill(ferns, f_x)
	_fill_chunked(shrubs, s_x)
	if rock_vars.is_empty():
		_fill(rocks, r_x)
	else:
		# 原 rock10 约 0.9 米宽；归一后的石头按 0.9 米乘原缩放
		_fill(rocks, [])
		var per: Array = []
		for i in rock_vars.size():
			per.append([])
		for j in r_x.size():
			var xf: Transform3D = r_x[j]
			var vi := int(hsh(float(j), xf.origin.x, 91.0) * rock_vars.size()) % rock_vars.size()
			(per[vi] as Array).append(Transform3D(xf.basis.scaled(Vector3.ONE * 0.95), xf.origin + Vector3.UP * 0.12))
		for i in rock_vars.size():
			_fill_chunked(rock_vars[i], per[i])
	flora_xf = {"grass": g_x, "fern": f_x, "shrub": s_x, "rock": r_x}
	flora_counts.merge({"grass": g_x.size(), "fern": f_x.size(), "shrub": s_x.size(), "rock": r_x.size(), "green_tree": green_pos.size(), "understory": under.size()}, true)


func _on_ground(p: Vector3, a: float, sc: float) -> Transform3D:
	p.y += sect.ground(p.x, p.z)
	return Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * sc), p)


## M4 压测：按 16 格见方分块，每块一个 MultiMeshInstance3D，
## 让引擎按块离镜头的远近挑 LOD（整岛一个包围盒时永远是最细的那层）。
const CHUNK := 16.0


func _fill_chunked(mi: MultiMeshInstance3D, xs: Array) -> void:
	for c in mi.get_children():
		mi.remove_child(c)
		c.queue_free()
	mi.multimesh.instance_count = 0
	var cells: Dictionary = {}
	for x in xs:
		var xf: Transform3D = x
		var k := Vector2i(floori(xf.origin.x / CHUNK), floori(xf.origin.z / CHUNK))
		if not cells.has(k):
			cells[k] = []
		(cells[k] as Array).append(xf)
	for k in cells:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mi.multimesh.mesh
		var arr: Array = cells[k]
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])
		var c := MultiMeshInstance3D.new()
		c.name = "c_%d_%d" % [k.x, k.y]
		c.multimesh = mm
		c.cast_shadow = mi.cast_shadow
		mi.add_child(c)


## 重制 M4（owner 828619e4）：草丛分块成近 / 远两层。精致档近处（GRASS_NEAR 内）用实拍草丛，
## 远处换流畅档那种细叶草；中档、流畅档只用细叶草（流畅再稀到三分之一）。摆放、数目不变。
const GRASS_NEAR := 45.0
var grass_near: Array = []
var grass_far: Array = []


func _fill_grass(xs: Array) -> void:
	for c in grass.get_children():
		grass.remove_child(c)
		c.queue_free()
	grass_near.clear()
	grass_far.clear()
	grass.multimesh.instance_count = 0
	var cells: Dictionary = {}
	for x in xs:
		var xf: Transform3D = x
		var k := Vector2i(floori(xf.origin.x / CHUNK), floori(xf.origin.z / CHUNK))
		if not cells.has(k):
			cells[k] = []
		(cells[k] as Array).append(xf)
	for k in cells:
		var arr: Array = cells[k]
		for layer in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = Flora.grass_mesh("high" if layer == 0 else "medium")
			mm.instance_count = arr.size()
			for i in arr.size():
				mm.set_instance_transform(i, arr[i])
			var c := MultiMeshInstance3D.new()
			c.name = ("n_%d_%d" if layer == 0 else "f_%d_%d") % [k.x, k.y]
			c.multimesh = mm
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			grass.add_child(c)
			(grass_near if layer == 0 else grass_far).append(c)
	_grass_quality()


func _grass_quality() -> void:
	var q := _q if _q != "" else AppSettings.get_s("quality")
	var high := q == "high"
	for c in grass_near:
		var n := c as MultiMeshInstance3D
		n.visible = high
		n.visibility_range_end = GRASS_NEAR
		n.visibility_range_end_margin = 3.0
	for c in grass_far:
		var f := c as MultiMeshInstance3D
		f.visibility_range_begin = GRASS_NEAR if high else 0.0
		f.visibility_range_begin_margin = 3.0 if high else 0.0
		f.multimesh.visible_instance_count = f.multimesh.instance_count / 3 if q == "low" else -1


func _fill(mi: MultiMeshInstance3D, xs: Array) -> void:
	var mm := mi.multimesh
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
