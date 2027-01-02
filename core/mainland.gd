class_name Mainland
extends Node3D
## v77：云海之下的九州大地（只是画面，九州规则不变）。
## v85：地形换成真实地理（Geo：ETOPO 高程，1 单位 = 1 km，宗门正下方是豫州嵩山一带），
## 黄河、长江等按水流汇集算出；八州城池落在《禹贡》九州的真实方位，城外有田畴、林木。
## 远看为主：在宗门镜头下透过云隙看到，雾把它压进远景。

const SIZE := 2600.0         # 边长（米）
const N := 400               # 每边顶点数（v85：168 → 360；v86：400，约 6.5 km 一格，细节靠法线贴图）
const VZ := 0.045            # 真实高程（米）到场景高度的倍数（青藏高原约 200，再被软封顶压在云海下）
const BASE := -175.0         # 平原高度
const AMP := 120.0           # 群山起伏
const WATER_Y := BASE - 1.2
const CITY_R := 300.0        # （v85 起不用：城池在九州真实位置，见 Geo.zhou_km）
const CITY_FLAT := 70.0      # 城池周围压平半径
const B_K := 3.2             # 城中建筑放大（远看清楚）
const TREE_N := 2600

var runtime: GameRuntime
var cities: Dictionary = {}  # 州序号 -> {pos, flag_mat}
var terrain: MeshInstance3D
var water: MeshInstance3D
var forest: Node3D
var _city_pts: Array = []    # [Vector2 中心]
var _rivers: Array = []      # 每条河一串 Vector2
var _sync_acc := 99.0
var _forest_xf := PackedFloat32Array()


const BAKED_LAND := "res://models/mainland/land.res"
const BAKED_FOREST := "res://models/mainland/forest.res"


func _ready() -> void:
	name = "Mainland"
	_plan()
	# 地形和林木的顶点是事先烘焙好的（tools/bake_mainland.gd），现算要好几秒
	if ResourceLoader.exists(BAKED_LAND) and not OS.has_environment("MAINLAND_LIVE"):
		_use_baked()
	else:
		_build_terrain()
		_build_forest()
	_build_water()
	_build_cities()
	_build_villages()
	sync()
	if runtime != null and runtime.world != null:
		life = MainlandLife.new()
		add_child(life)
		life.setup(self, runtime)


## 城池方位：九州真实位置（不含豫州，宗门在其上空）
func _plan() -> void:
	_city_pts.clear()
	for r in Geo.ZHOU.size():
		if r == WorldIsles.HOME:
			continue
		_city_pts.append([r, Geo.zhou_km(r)])


func river_d(p: Vector2) -> float:
	# 兼容旧接口：河心距离近似（河道影响 0..1 → 0..90）
	return (1.0 - Geo.river(p.x, p.y)) * 90.0


static func fbm(x: float, z: float, oct: int, seed: float) -> float:
	var s := 0.0
	var a := 0.5
	var f := 1.0
	for i in oct:
		s += a * IslandGen.vnoise(x * f, z * f, seed + i * 13.0)
		a *= 0.5
		f *= 2.03
	return s


## 地面高度：真实高程 × VZ，加一点细碎起伏；大河下切，平原上的河道低于水面（显出水来）
func height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var hm := Geo.height_m(x, z)
	var h := 0.0
	if hm <= 0.0:
		h = -3.0 - minf(-hm * 0.01, 12.0)
	else:
		var detail := (fbm(x * 0.05, z * 0.05, 3, 51.0) - 0.5) * (1.5 + hm * 0.004)
		h = 0.6 + hm * VZ + detail
		var rv := Geo.river(x, z)
		if rv > 0.0:
			var low := 1.0 - smoothstep(12.0, 30.0, h)
			h = lerpf(h - rv * minf(h * 0.3, 14.0), lerpf(h, -3.5, smoothstep(0.3, 0.75, rv)), low)
	# 城池压平
	for c in _city_pts:
		var dd := p.distance_to(c[1] as Vector2)
		h = lerpf(6.0, h, smoothstep(CITY_FLAT, CITY_FLAT * 1.8, dd))
	# 山顶压在云海以下（软封顶，不穿出云海、不顶到小岛）
	const CAP := 128.0
	if h > CAP * 0.75:
		h = CAP * 0.75 + (CAP * 0.25) * (1.0 - exp(-(h - CAP * 0.75) / (CAP * 0.25)))
	return BASE + h


static var _land_mat: ShaderMaterial


## v101：近处叠实拍草地 / 岩石平铺贴图（core/land.gdshader），远处仍是整片九州的大图
func _mat() -> Material:
	if _land_mat == null:
		var m := ShaderMaterial.new()
		m.shader = load("res://core/land.gdshader")
		m.set_shader_parameter("macro_a", load("res://models/geo/albedo.png"))
		m.set_shader_parameter("macro_n", load("res://models/geo/normal.png"))
		for k in [["grass", "Grass004"], ["ground", "Ground037"], ["rock", "Rock051"]]:
			m.set_shader_parameter(k[0] + "_a", load("res://art/terrain/%s_diff.jpg" % k[1]))
			if k[0] != "ground":
				m.set_shader_parameter(k[0] + "_n", load("res://art/terrain/%s_nor.jpg" % k[1]))
		_land_mat = m
	return _land_mat


## 顶点色乘在真实地表贴图上：城池周围的田畴条纹，其余为白
func _col(h: float, slope: float, x: float, z: float) -> Color:
	var c := Color(1, 1, 1)
	if Geo.height_m(x, z) <= 0.0:
		return c
	for cp in _city_pts:
		var d := Vector2(x, z).distance_to(cp[1] as Vector2)
		if d > CITY_FLAT * 0.9 and d < CITY_FLAT * 2.4:
			var stripe := fmod(absf(x * 0.7 + z * 0.3) / 18.0, 1.0)
			c = c.lerp(Color(1.18, 1.06, 0.72) if stripe < 0.5 else Color(0.92, 1.08, 0.86), 0.5)
	return c


func _build_terrain() -> void:
	var step := SIZE / float(N - 1)
	var hs := PackedFloat32Array()
	hs.resize(N * N)
	for j in N:
		for i in N:
			hs[j * N + i] = height(-SIZE * 0.5 + i * step, -SIZE * 0.5 + j * step)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var tans := PackedFloat32Array()
	verts.resize(N * N)
	norms.resize(N * N)
	cols.resize(N * N)
	uvs.resize(N * N)
	tans.resize(N * N * 4)
	for j in N:
		for i in N:
			var x := -SIZE * 0.5 + i * step
			var z := -SIZE * 0.5 + j * step
			var h := hs[j * N + i]
			var hl := hs[j * N + maxi(0, i - 1)]
			var hr := hs[j * N + mini(N - 1, i + 1)]
			var hd := hs[maxi(0, j - 1) * N + i]
			var hu := hs[mini(N - 1, j + 1) * N + i]
			var nrm := Vector3(hl - hr, 2.0 * step, hd - hu).normalized()
			verts[j * N + i] = Vector3(x, h, z)
			norms[j * N + i] = nrm
			cols[j * N + i] = _col(h, 1.0 - nrm.y, x, z)
			uvs[j * N + i] = Geo.uv(x, z)
			var tg := Vector3(1, 0, 0)
			tg = (tg - nrm * nrm.dot(tg)).normalized()
			tans[(j * N + i) * 4] = tg.x
			tans[(j * N + i) * 4 + 1] = tg.y
			tans[(j * N + i) * 4 + 2] = tg.z
			tans[(j * N + i) * 4 + 3] = 1.0
	var idx := PackedInt32Array()
	for j in N - 1:
		for i in N - 1:
			var a := j * N + i
			idx.append_array([a, a + 1, a + N, a + 1, a + N + 1, a + N])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TANGENT] = tans
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, _mat())
	terrain = MeshInstance3D.new()
	terrain.name = "Land"
	terrain.mesh = m
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(terrain)


func _use_baked() -> void:
	var m: ArrayMesh = (load(BAKED_LAND) as ArrayMesh).duplicate() as ArrayMesh
	m.surface_set_material(0, _mat())
	terrain = MeshInstance3D.new()
	terrain.name = "Land"
	terrain.mesh = m
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(terrain)
	if not ResourceLoader.exists(BAKED_FOREST):
		return
	var src: Resource = load(BAKED_FOREST)
	var xf: PackedFloat32Array = src.get_meta("xf", PackedFloat32Array())
	var xs: Array = []
	for i in xf.size() / 5:
		var o := i * 5
		xs.append(Transform3D(Basis(Vector3.UP, xf[o + 3]).scaled(Vector3.ONE * xf[o + 4]), Vector3(xf[o], xf[o + 1], xf[o + 2])))
	_plant(xs)


## 烘焙：生成地形网格与林木位置存成资源（材质、树模型运行时再挂）
func bake() -> void:
	_plan()
	_build_terrain()
	_build_forest()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://models/mainland"))
	var m := (terrain.mesh as ArrayMesh).duplicate() as ArrayMesh
	m.surface_set_material(0, null)
	ResourceSaver.save(m, BAKED_LAND)
	# 林木只存 位置/朝向/大小（无头模式的 MultiMesh 不保存变换）
	var res := Resource.new()
	res.set_meta("xf", _forest_xf)
	ResourceSaver.save(res, BAKED_FOREST)


func _build_water() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(SIZE, SIZE)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.32, 0.52, 0.62)
	wm.roughness = 0.12
	wm.metallic = 0.25
	wm.metallic_specular = 0.8
	water = MeshInstance3D.new()
	water.name = "Rivers"
	water.mesh = pm
	water.material_override = wm
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.position = Vector3(0, WATER_Y, 0)
	add_child(water)


## 远景树：几百米外只看得到树冠轮廓，用低面数松树（一株约百来个三角形）；实景树一株两万面，七百株会压垮手机
static func far_tree_mesh() -> ArrayMesh:
	return ArchGen.build("mainland_tree", func():
		ArchGen.cyl(Vector3(0, 0, 0), 0.35, 2.2, Color(0.32, 0.22, 0.15), 6)
		for k in 4:
			var y := 1.6 + k * 1.5
			var r := 2.4 - k * 0.5
			ArchGen.cyl(Vector3(0, y, 0), r, 2.2, Color(0.18, 0.34, 0.22).lerp(Color(0.30, 0.46, 0.28), float(k) / 3.0), 9, 0.05)
	, true)


func _build_forest() -> void:
	var xs: Array = []
	var k := 0
	var tries := 0
	while xs.size() < TREE_N and tries < TREE_N * 8:
		tries += 1
		var x := (IslandGen.h2(tries, 1, 41.0) - 0.5) * SIZE * 0.9
		var z := (IslandGen.h2(tries, 2, 41.0) - 0.5) * SIZE * 0.9
		var h := height(x, z)
		var hm := Geo.height_m(x, z)
		if hm < 150.0 or hm > 2800.0 or h < BASE + 3.0:
			continue
		if fbm(x * 0.004, z * 0.004, 2, 77.0) < 0.62 - Geo.moisture(x, z) * 0.3:
			continue    # 成片的林，湿润的南方多、干旱的西北少
		var s := 1.6 + IslandGen.h2(tries, 3, 41.0) * 1.2
		_forest_xf.append_array([x, h - 0.5, z, IslandGen.h2(tries, 4, 41.0) * TAU, s])
		xs.append(Transform3D(Basis(Vector3.UP, IslandGen.h2(tries, 4, 41.0) * TAU).scaled(Vector3.ONE * s), Vector3(x, h - 0.5, z)))
		k += 1
	_plant(xs)


## v93：林木分块（8x8），每块近处用实景松（Scots Pine lod2，约两千面），远处换成烘焙的十字面片（4 个三角形）。
const FOREST_CH := 8
const FOREST_NEAR := 460.0
var forest_n := 0
var grove_n := 0                 # v101：村外树林株数


func _plant(xs: Array, grove := false) -> void:
	var holder := Node3D.new()
	holder.name = "VillageGrove" if grove else "Forest"
	add_child(holder)
	if grove:
		grove_n = xs.size()
	else:
		forest = holder
		forest_n = xs.size()
	var cells: Dictionary = {}
	var cw := SIZE / float(FOREST_CH)
	for t in xs:
		var o: Vector3 = (t as Transform3D).origin
		var key := Vector2i(clampi(int((o.x + SIZE * 0.5) / cw), 0, FOREST_CH - 1), clampi(int((o.z + SIZE * 0.5) / cw), 0, FOREST_CH - 1))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(t)
	var near_m: Mesh = pine_mesh(1 if grove else 0, 2)
	var far_m: Mesh = impostor_mesh(0)
	for key in cells:
		var arr: Array = cells[key]
		for far in [false, true]:
			if far and far_m == null:
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = far_m if far else near_m
			mm.instance_count = arr.size()
			for i in arr.size():
				mm.set_instance_transform(i, arr[i])
			var mi := MultiMeshInstance3D.new()
			mi.name = "%s_%d_%d" % ["Far" if far else "Near", key.x, key.y]
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if far_m != null:
				if far:
					mi.visibility_range_begin = FOREST_NEAR
				else:
					mi.visibility_range_end = FOREST_NEAR
			holder.add_child(mi)


## v93：松树（Flora.PINE：0 = Scots Pine 高松，1 = 园林迎客松）；素材缺失时退回旧的程序化松树
static func pine_mesh(variant := 0, lod := 2) -> Mesh:
	var m: ArrayMesh = Flora.real_tree(Flora.PINE, variant, lod)
	return m if m != null else far_tree_mesh()


static var _imp: Dictionary = {}


## 远景十字面片：贴图由 tools/bake_impostor.gd 从实景松树渲染；法线朝上，四面受光一致
static func impostor_mesh(variant := 0) -> ArrayMesh:
	if _imp.has(variant):
		return _imp[variant]
	var files: Array = Flora.TREE_FILES[Flora.PINE]
	var name: String = files[variant % files.size()]
	var path := "res://models/trees/%s_impostor.png" % name
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path)
	var h: float = float(Flora.FILE_H.get(name, Flora.TREE_H[Flora.PINE])) * 1.02
	var w := h * float(tex.get_width()) / float(tex.get_height())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var d := Vector3(1, 0, 0) if k == 0 else Vector3(0, 0, 1)
		var a := -d * w * 0.5
		var b := d * w * 0.5
		var q := [[a, Vector2(0, 1)], [b, Vector2(1, 1)], [b + Vector3(0, h, 0), Vector2(1, 0)], [a + Vector3(0, h, 0), Vector2(0, 0)]]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(q[idx][1])
			st.add_vertex(q[idx][0])
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.45
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.95
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mesh.surface_set_material(0, mat)
	_imp[variant] = mesh
	return mesh


## 城池：方城 + 四门 + 街巷屋舍 + 主殿（或塔）+ 旗
func _build_cities() -> void:
	var defs: Dictionary = runtime.world.defs if runtime != null and runtime.world != null else {}
	for c in _city_pts:
		var r: int = c[0]
		var p2: Vector2 = c[1]
		var root := Node3D.new()
		root.name = "City_%d" % r
		add_child(root)
		root.position = Vector3(p2.x, BASE + 6.0, p2.y)
		root.rotation.y = atan2(-p2.x, -p2.y)   # 正门朝宗门方向
		var camp := "san"
		for f in defs.get("FAC", []):
			if int(f["home"]) == r:
				camp = str(f["camp"])
		_city_walls(root)
		for side in 4:
			var a := float(side) * PI * 0.5
			_glb(root, "vn_city-gate-tower", 15.0, Vector3(sin(a) * 44.0, 0, cos(a) * 44.0), a)
		for cx in [-1, 1]:
			for cz in [-1, 1]:
				_glb(root, "g_tower", 8.0, Vector3(cx * 44.0, 10.0, cz * 44.0), 0.0)
		_city_blocks(root, r, camp)
		var fm := StandardMaterial3D.new()
		fm.albedo_color = WorldIsles.NONE_COL
		fm.emission_enabled = true
		fm.emission = WorldIsles.NONE_COL
		fm.emission_energy_multiplier = 0.3
		fm.cull_mode = BaseMaterial3D.CULL_DISABLED
		for i in 4:
			var a := float(i) / 4.0 * TAU + PI * 0.25
			var fl := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(4.0, 7.0)
			fl.mesh = qm
			fl.material_override = fm
			fl.position = Vector3(cos(a) * 44.0, 16.0, sin(a) * 44.0)
			fl.rotation.y = a
			root.add_child(fl)
		cities[r] = {"node": root, "flag_mat": fm, "owner": null}


## v86：村落顺着山势河流分布——平原河边成簇的农舍，山里的寺观楼阁；全部 MultiMesh，几次绘制
## v99：不再用茅草木屋（第 1 款），换成砖木瓦房的第 2、3 款
const VILLAGE_SET := ["sh_house_age2", "sh_farm_age2", "sh_house_age3", "sh_mill_age2", "sh_farm_age3", "sh_house_age2", "sh_lumber_camp_age2"]
const TEMPLE_SET := ["vn_hexagonal-garden-pavilion", "vn_drum-tower", "vn_chinese-teahouse", "vn_stilt-house"]
var village_count := 0
var village_pts: Array = []      # v102：村口中心（村民在此走动）
var life: MainlandLife           # v102：九州人事（行军、商队、村民、御剑往来）
var temple_count := 0


func _flat_at(x: float, z: float, r: float) -> float:
	var h0 := height(x - r, z)
	var h1 := height(x + r, z)
	var h2 := height(x, z - r)
	var h3 := height(x, z + r)
	return maxf(maxf(h0, h1), maxf(h2, h3)) - minf(minf(h0, h1), minf(h2, h3))


func _build_villages() -> void:
	var grove: Array = []
	var by_kind: Dictionary = {}
	var by_slot: Dictionary = {}
	var placed: Array = []
	var tries := 0
	while village_count < 90 and tries < 6000:
		tries += 1
		var x := (IslandGen.h2(tries, 31, 59.0) - 0.5) * SIZE * 0.92
		var z := (IslandGen.h2(tries, 32, 59.0) - 0.5) * SIZE * 0.92
		var hm := Geo.height_m(x, z)
		var rv := Geo.river(x, z)
		if hm < 15.0 or hm > 1600.0 or rv > 0.35 or (rv < 0.04 and IslandGen.h2(tries, 33, 59.0) > 0.25):
			continue
		var p := Vector2(x, z)
		if p.length() < 70.0:
			continue
		var bad := false
		for c in _city_pts:
			if p.distance_to(c[1] as Vector2) < CITY_FLAT * 2.6:
				bad = true
		for q in placed:
			if p.distance_to(q) < 34.0:
				bad = true
		if bad or _flat_at(x, z, 5.0) > 4.0:
			continue
		placed.append(p)
		var vi := village_count
		village_count += 1
		village_pts.append(Vector3(x, height(x, z), z))
		village_reg.append(_nearest_zhou(p))
		# v106：每村 14 个屋位——内圈 5~9 座、外圈留作扩建；屋位按 rank 先后建起
		var n := 5 + int(IslandGen.h2(tries, 34, 59.0) * 5.0)
		for k in VIL_SLOTS:
			var inner := k < n
			var a := (float(k) / float(n) * TAU if inner else float(k - n) / float(VIL_SLOTS - n) * TAU + 0.4) + IslandGen.h2(tries, k, 61.0)
			var rr := (2.5 + IslandGen.h2(k, tries, 62.0) * 6.0) if inner else (9.0 + IslandGen.h2(k, tries, 62.0) * 4.5)
			var hx := x + cos(a) * rr
			var hz := z + sin(a) * rr
			if not inner and (Geo.river(hx, hz) > 0.3 or _flat_at(hx, hz, 2.0) > 5.0):
				continue
			var kind: String = VILLAGE_SET[(tries + k) % VILLAGE_SET.size()]
			var xf := Transform3D(Basis(Vector3.UP, a + PI).scaled(Vector3.ONE * (3.2 + IslandGen.h2(k, tries, 63.0) * 1.4)), Vector3(hx, height(hx, hz) - 0.2, hz))
			var rank := (float(k) / float(n)) * 0.45 if inner else 0.5 + IslandGen.h2(tries, k, 64.0) * 0.5
			var slot := {"v": vi, "xf": xf, "rank": rank, "hr": IslandGen.h2(k, tries, 65.0), "hu": IslandGen.h2(tries, k, 66.0), "town": k == 0}
			for st in ["base", "up", "ruin"]:
				var kk: String = kind if st != "up" else str(VIL_UP.get(kind, kind))
				if st == "up" and k == 0:
					kk = "sh_market_age4"
				var key: String = kk + "|" + st
				if not by_slot.has(key):
					by_slot[key] = 0
				slot[st] = [key, int(by_slot[key])]
				by_slot[key] = int(by_slot[key]) + 1
			vil_slots.append(slot)
		# v101：村外一圈树林（园林松，近看实景、远处面片），村口方向留空
		for k in 9:
			var a := float(k) / 9.0 * TAU + IslandGen.h2(tries, k, 71.0) * 0.5
			if absf(angle_difference(a, IslandGen.h2(tries, 72, 71.0) * TAU)) < 0.6:
				continue
			var rr := 12.0 + IslandGen.h2(k, tries, 73.0) * 9.0
			var tx := x + cos(a) * rr
			var tz := z + sin(a) * rr
			if Geo.river(tx, tz) > 0.3:
				continue
			grove.append(Transform3D(Basis(Vector3.UP, a * 3.1).scaled(Vector3.ONE * (1.1 + IslandGen.h2(tries, k, 74.0) * 0.7)), Vector3(tx, height(tx, tz) - 0.4, tz)))
	# 山中寺观：中高山的缓处
	tries = 0
	while temple_count < 36 and tries < 8000:
		tries += 1
		var x := (IslandGen.h2(tries, 41, 67.0) - 0.5) * SIZE * 0.92
		var z := (IslandGen.h2(tries, 42, 67.0) - 0.5) * SIZE * 0.92
		var hm := Geo.height_m(x, z)
		if hm < 700.0 or hm > 3200.0 or _flat_at(x, z, 3.0) > 6.0:
			continue
		var p := Vector2(x, z)
		var bad := false
		for q in placed:
			if p.distance_to(q) < 40.0:
				bad = true
		if bad:
			continue
		placed.append(p)
		temple_count += 1
		var kind: String = TEMPLE_SET[tries % TEMPLE_SET.size()]
		if not by_kind.has(kind):
			by_kind[kind] = []
		by_kind[kind].append(Transform3D(Basis(Vector3.UP, IslandGen.h2(tries, 43, 67.0) * TAU).scaled(Vector3.ONE * 7.0), Vector3(x, height(x, z) - 0.3, z)))
		for k in 6:
			var a := float(k) / 6.0 * TAU + 0.3
			var rr := 14.0 + IslandGen.h2(k, tries, 75.0) * 6.0
			var tx := x + cos(a) * rr
			var tz := z + sin(a) * rr
			grove.append(Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * (1.2 + IslandGen.h2(tries, k, 76.0) * 0.6)), Vector3(tx, height(tx, tz) - 0.4, tz)))
	if not grove.is_empty():
		_plant(grove, true)
	for kind in by_kind:
		if not GlbKit.has(kind):
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = GlbKit.mesh(kind)
		var xs: Array = by_kind[kind]
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mi := MultiMeshInstance3D.new()
		mi.name = "Village_" + str(kind)
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	# v106：村舍按屋位建 MultiMesh（常态 / 翻新 / 焚毁 各一套），由 apply_villages 显隐
	var ruin_mat := StandardMaterial3D.new()
	ruin_mat.albedo_color = Color(0.30, 0.25, 0.21)
	ruin_mat.roughness = 1.0
	for key in by_slot:
		var kind: String = str(key).split("|")[0]
		if not GlbKit.has(kind):
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = GlbKit.mesh(kind)
		mm.instance_count = int(by_slot[key])
		for i in mm.instance_count:
			mm.set_instance_transform(i, HIDE_XF)
		var mi := MultiMeshInstance3D.new()
		mi.name = "Vil_" + str(key).replace("|", "_")
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if str(key).ends_with("|ruin"):
			mi.material_override = ruin_mat
		add_child(mi)
		vil_mm[key] = mm
	apply_villages({})


## v106：屋位常数与翻新对照
const VIL_SLOTS := 14
const VIL_UP := {"sh_house_age2": "sh_house_age3", "sh_house_age3": "sh_house_age4", "sh_farm_age2": "sh_farm_age3", "sh_farm_age3": "sh_house_age4", "sh_mill_age2": "sh_market_age3", "sh_lumber_camp_age2": "sh_house_age3"}
var HIDE_XF := Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -9999.0, 0))
var village_reg: Array = []      # 每村所属州
var vil_slots: Array = []        # 屋位
var vil_mm: Dictionary = {}      # "kind|state" -> MultiMesh
var vil_shown := {"base": 0, "up": 0, "ruin": 0}
var _vil_sig := ""


func _nearest_zhou(p: Vector2) -> int:
	var best := 0
	var bd := INF
	for r in Geo.ZHOU.size():
		var d := p.distance_to(Geo.zhou_km(r))
		if d < bd:
			bd = d
			best = r
	return best


## st: {str(r): {"h": 建成比例, "up": 翻新比例, "ru": 焚毁比例}}；缺的州按常态六成
func apply_villages(st: Dictionary) -> void:
	var sig := str(st)
	if sig == _vil_sig:
		return
	_vil_sig = sig
	vil_shown = {"base": 0, "up": 0, "ruin": 0}
	# M4 压测：只把显示的屋子排到前面，visible_instance_count 截断，藏起来的不再进顶点着色
	var packed: Dictionary = {}   # MultiMesh -> 已排数量
	for key in vil_mm:
		packed[vil_mm[key]] = 0
	for slot in vil_slots:
		var r := int(village_reg[int(slot["v"])])
		var d: Dictionary = st.get(str(r), {"h": 0.6, "up": 0.0, "ru": 0.0})
		var state := ""
		if float(slot["rank"]) < float(d.get("h", 0.6)):
			if float(slot["hr"]) < float(d.get("ru", 0.0)):
				state = "ruin"
			elif float(slot["hu"]) < float(d.get("up", 0.0)) and (not bool(slot["town"]) or float(d.get("up", 0.0)) > 0.7):
				state = "up"
			else:
				state = "base"
		for k in ["base", "up", "ruin"]:
			var ref: Array = slot[k]
			if not vil_mm.has(ref[0]):
				continue
			var mm: MultiMesh = vil_mm[ref[0]]
			if k == state:
				var xf: Transform3D = slot["xf"]
				if k == "ruin":
					xf = Transform3D(xf.basis * Basis(Vector3(1, 0, 0), 0.25).scaled(Vector3(1.0, 0.32, 1.0)), xf.origin - Vector3(0, 0.3, 0))
				var at := int(packed[mm])
				mm.set_instance_transform(at, xf)
				packed[mm] = at + 1
				vil_shown[k] = int(vil_shown[k]) + 1
	for key in vil_mm:
		var mm2: MultiMesh = vil_mm[key]
		var n := int(packed[mm2])
		for i in range(n, mm2.instance_count):
			mm2.set_instance_transform(i, HIDE_XF)
		mm2.visible_instance_count = n


## 某州的村子中心（冒烟用）
func villages_of(r: int) -> Array:
	var out: Array = []
	for i in village_pts.size():
		if int(village_reg[i]) == r:
			out.append(village_pts[i])
	return out


const WALL_C := Color(0.62, 0.58, 0.52)
const WALL_TOP := Color(0.44, 0.40, 0.36)


func _city_walls(root: Node3D) -> void:
	var mesh := ArchGen.build("mainland_wall", func():
		var L := 44.0
		for side in 4:
			var bs := Basis(Vector3.UP, side * PI * 0.5)
			ArchGen.set_xf(Transform3D(bs, Vector3.ZERO))
			# 城墙两段，中间留城门
			for seg in [-1, 1]:
				ArchGen.box(Vector3(seg * L * 0.55, 0, L), L * 0.9, 9.0, 3.2, WALL_C)
				for m in 7:
					ArchGen.box(Vector3(seg * (L * 0.12 + m * L * 0.12), 9.0, L + 1.3), 1.6, 1.4, 0.7, WALL_TOP)
			# 城门楼用实景模型（vn_city-gate-tower），见 _build_cities
			# 角台（角楼用实景箭楼模型，见 _city_corners）
			ArchGen.box(Vector3(L, 0, L), 7.0, 10.0, 7.0, WALL_C.darkened(0.05))
		ArchGen.set_xf(Transform3D.IDENTITY)
	)
	var mi := MeshInstance3D.new()
	mi.name = "Walls"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


## 城中布局：中央宫城（实景模型）、前门两座箭楼、牌坊、八个街坊的民居（吊脚楼 / 合院 / 重檐楼阁 轮换）
const HOUSE_SET := ["g_house", "g_courtyard", "g_estate", "g_house", "g_courtyard"]


func _glb(root: Node3D, kind: String, w: float, p: Vector3, yaw: float) -> MeshInstance3D:
	if not GlbKit.has(kind):
		return null
	var mi := MeshInstance3D.new()
	mi.name = kind
	mi.mesh = GlbKit.mesh(kind)
	mi.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * w), p)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


## 城里第二圈、城外关厢用的平民屋舍（Seahill 低面数，几百面一座，可以多放）
const SMALL_SET := ["sh_market_age3", "sh_house_age3", "sh_market_age2", "sh_house_age2", "sh_mill_age2", "sh_house_age4"]
const OUTSKIRT_SET := ["sh_farm_age2", "sh_house_age2", "sh_mill_age2", "sh_farm_age3", "sh_lumber_camp_age2", "sh_house_age3"]
const LANDMARK := ["vn_drum-tower", "vn_hexagonal-garden-pavilion", "vn_courtyard-house", "vn_water-town-house", "vn_chinese-teahouse", "vn_round-earthen-ring-house", "vn_stilt-house", "vn_moon-gate-garden-wall"]


func _city_blocks(root: Node3D, r: int, camp: String) -> void:
	_glb(root, "g_palace", 40.0, Vector3(0, 0, -6), 0.0)
	# 前门（+z 朝宗门）两座箭楼 + 门前牌坊
	_glb(root, "g_tower", 8.0, Vector3(-10.0, 0, 30.0), 0.0)
	_glb(root, "g_tower", 8.0, Vector3(10.0, 0, 30.0), 0.0)
	_glb(root, "vn_painted-memorial-archway", 11.0, Vector3(0, 0, 58.0), 0.0)
	_glb(root, "g_paifang", 12.0, Vector3(0, 0, 24.0), 0.0)
	# 大街坊：宫城外一圈，实景民居
	for k in 10:
		var a := float(k) / 10.0 * TAU + 0.3
		var p := Vector3(cos(a) * 33.0, 0, sin(a) * 33.0)
		if p.z > 24.0 and absf(p.x) < 16.0:
			continue    # 让出正门大街
		var kind: String = HOUSE_SET[(k + r) % HOUSE_SET.size()]
		_glb(root, kind, 8.5 + IslandGen.h2(k, r, 65.0) * 2.5, p, atan2(-p.x, -p.z))
	# 小街坊：两圈之间插低面数屋舍
	for k in 14:
		var a := (float(k) + 0.5) / 14.0 * TAU + 0.3
		var rr := 38.0 if k % 2 == 0 else 27.0
		var p := Vector3(cos(a) * rr, 0, sin(a) * rr)
		if p.z > 20.0 and absf(p.x) < 14.0:
			continue
		_glb(root, SMALL_SET[(k + r) % SMALL_SET.size()], 6.0, p, atan2(-p.x, -p.z))
	# 每城一座地标（鼓楼、园亭、土楼……按州轮换）
	_glb(root, LANDMARK[r % LANDMARK.size()], 14.0, Vector3(-24, 0, -30), 0.4)
	_glb(root, LANDMARK[(r + 3) % LANDMARK.size()], 12.0, Vector3(24, 0, -30), -0.4)
	if camp == "shang":
		_glb(root, "g_store", 10.0, Vector3(-28, 0, 20), 0.6)
		_glb(root, "g_store", 10.0, Vector3(28, 0, 20), -0.6)
	# 城外关厢：田舍、磨坊、伐木场散在城门外大道两旁
	for k in 12:
		var side := -1.0 if k % 2 == 0 else 1.0
		var d := 58.0 + float(k / 2) * 11.0
		var p := Vector3(side * (14.0 + IslandGen.h2(k, r, 71.0) * 10.0), 0, d)
		var g := _glb(root, OUTSKIRT_SET[(k + r) % OUTSKIRT_SET.size()], 6.5, p, side * 1.3)
		if g != null:
			g.position.y = _local_ground(root, p)


## 城外的地面高度（城内是平的）
func _local_ground(root: Node3D, p: Vector3) -> float:
	var w := root.transform * p
	return height(w.x, w.z) - root.position.y


func sync() -> void:
	if runtime == null or runtime.world == null:
		return
	for r in cities:
		var it: Dictionary = cities[r]
		var own: Variant = runtime.world.W["regions"][r]["own"]
		if typeof(it["owner"]) == typeof(own) and it["owner"] == own:
			continue
		it["owner"] = own
		var c := WorldIsles.owner_col(runtime.world.defs, own)
		var fm: StandardMaterial3D = it["flag_mat"]
		fm.albedo_color = c
		fm.emission = c


const GAPS := 0.9
var _gaps_set := false


func _process(dt: float) -> void:
	if not _gaps_set and get_parent() != null:
		var sky: Variant = get_parent().get("sky_look")
		if sky is SkyLook:
			(sky as SkyLook).set_gaps(GAPS)
			_gaps_set = true
	_sync_acc += dt
	if _sync_acc >= 2.0:
		_sync_acc = 0.0
		sync()
