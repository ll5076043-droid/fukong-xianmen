class_name Mainland
extends Node3D
## v77：云海之下的九州大地（只是画面，九州规则不变）。
## 一整片起伏的山川（脊状噪声群山 + 两条蜿蜒大河 + 河谷平原），岛下方是开阔河谷；
## 八州方位各有一座城池（城墙、城门、街巷屋舍、主殿/塔，插占据者的旗），城外有田畴、林木。
## 远看为主：在宗门镜头下透过云隙看到，雾把它压进远景。

const SIZE := 2600.0         # 边长（米）
const N := 168               # 每边顶点数
const BASE := -175.0         # 平原高度
const AMP := 120.0           # 群山起伏
const WATER_Y := BASE - 1.2
const CITY_R := 300.0        # 城池离中心的距离（各州方位，与 WorldIsles 同方位）
const CITY_FLAT := 70.0      # 城池周围压平半径
const B_K := 3.2             # 城中建筑放大（远看清楚）
const TREE_N := 1400

var runtime: GameRuntime
var cities: Dictionary = {}  # 州序号 -> {pos, flag_mat}
var terrain: MeshInstance3D
var water: MeshInstance3D
var forest: MultiMeshInstance3D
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
	sync()


## 城池方位：与 WorldIsles 一样按九州地图方位（不含豫州）
func _plan() -> void:
	_city_pts.clear()
	var reg: Array = []
	if runtime != null and runtime.world != null:
		reg = runtime.world.defs["REG"]
	for r in reg.size():
		if r == WorldIsles.HOME:
			continue
		var p := WorldIsles.isle_layout(r, reg)
		var v := Vector2(p.x, p.z).normalized() * CITY_R
		_city_pts.append([r, v.rotated(0.18)])   # 略错开，不被大岛正好挡住
	# 两条大河：自西北流向东南、自东北流向西南，蜿蜒
	_rivers = [_river(Vector2(-1250, -900), Vector2(1250, 700), 3.0, 140.0, 0.0),
		_river(Vector2(1100, -1250), Vector2(-700, 1250), 2.2, 110.0, 1.7)]


func _river(a: Vector2, b: Vector2, waves: float, amp: float, ph: float) -> Array:
	var pts: Array = []
	var side := (b - a).normalized().orthogonal()
	for i in 65:
		var u := float(i) / 64.0
		pts.append(a.lerp(b, u) + side * sin(u * TAU * waves * 0.5 + ph) * amp + side * sin(u * TAU * 3.1 + ph * 2.0) * amp * 0.25)
	return pts


static func _seg_d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func river_d(p: Vector2) -> float:
	var best := INF
	for rv in _rivers:
		for i in rv.size() - 1:
			var a: Vector2 = rv[i]
			var b: Vector2 = rv[i + 1]
			if absf(p.x - a.x) > 400.0 and absf(p.x - b.x) > 400.0:
				continue
			best = minf(best, _seg_d(p, a, b))
	return best


static func fbm(x: float, z: float, oct: int, seed: float) -> float:
	var s := 0.0
	var a := 0.5
	var f := 1.0
	for i in oct:
		s += a * IslandGen.vnoise(x * f, z * f, seed + i * 13.0)
		a *= 0.5
		f *= 2.03
	return s


## 地面高度
func height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	# 脊状群山
	var r := 0.0
	var a := 0.55
	var f := 1.0
	for i in 5:
		var n := 1.0 - absf(IslandGen.vnoise(x * 0.0021 * f, z * 0.0021 * f, 91.0 + i * 7.0) * 2.0 - 1.0)
		r += a * n * n
		a *= 0.5
		f *= 2.1
	var hills := fbm(x * 0.006, z * 0.006, 3, 51.0)
	var h := pow(r, 1.6) * AMP * 1.25 + hills * 18.0
	# 中央河谷（宗门正下方开阔）
	var dc := p.length()
	h *= smoothstep(160.0, 520.0, dc) * 0.85 + 0.15
	# 城池压平
	for c in _city_pts:
		var dd := p.distance_to(c[1] as Vector2)
		h = lerpf(6.0, h, smoothstep(CITY_FLAT, CITY_FLAT * 2.2, dd))
	# 河道
	var rd := river_d(p)
	h = lerpf(-6.0, h, smoothstep(14.0, 90.0, rd))
	# 山顶压在云海以下（软封顶，不穿出云海、不顶到小岛）
	const CAP := 128.0
	if h > CAP * 0.75:
		h = CAP * 0.75 + (CAP * 0.25) * (1.0 - exp(-(h - CAP * 0.75) / (CAP * 0.25)))
	return BASE + h


func _mat() -> ShaderMaterial:
	var src := DetailMat.island()
	var m := ShaderMaterial.new()
	m.shader = src.shader
	for k in ["grass_a", "grass_n", "rock_a", "rock_n", "ground_a", "dirt_a", "dirt_n"]:
		m.set_shader_parameter(k, src.get_shader_parameter(k))
	m.set_shader_parameter("detail_on", 1.0)
	m.set_shader_parameter("bump", 0.12)
	m.set_shader_parameter("path_rect", Vector4(90000.0, 90000.0, 1.0, 1.0))
	m.set_shader_parameter("grass_scale", 0.035)
	m.set_shader_parameter("rock_scale", 0.012)
	return m


func _col(h: float, slope: float, x: float, z: float) -> Color:
	var t := (h - BASE) / AMP
	var n := IslandGen.vnoise(x * 0.01, z * 0.01, 7.0)
	var c := Color(0.72, 0.86, 0.55).lerp(Color(0.46, 0.62, 0.40), n)     # 平原草
	# 田畴：城池附近条纹
	for cp in _city_pts:
		var d := Vector2(x, z).distance_to(cp[1] as Vector2)
		if d > CITY_FLAT * 0.9 and d < CITY_FLAT * 2.4:
			var stripe := fmod(absf(x * 0.7 + z * 0.3) / 18.0, 1.0)
			c = c.lerp(Color(0.86, 0.80, 0.46) if stripe < 0.5 else Color(0.58, 0.74, 0.36), 0.55)
	c = c.lerp(Color(0.30, 0.44, 0.30), smoothstep(0.25, 0.55, t))         # 山林
	c = c.lerp(Color(0.62, 0.60, 0.56), smoothstep(0.45, 0.85, slope + t * 0.4))   # 岩
	c = c.lerp(Color(0.97, 0.97, 1.0), smoothstep(0.92, 1.12, t + n * 0.1))  # 雪顶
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
	verts.resize(N * N)
	norms.resize(N * N)
	cols.resize(N * N)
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
	var tm := far_tree_mesh()
	if not ResourceLoader.exists(BAKED_FOREST):
		return
	var src: Resource = load(BAKED_FOREST)
	var xf: PackedFloat32Array = src.get_meta("xf", PackedFloat32Array())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tm
	mm.instance_count = xf.size() / 5
	for i in mm.instance_count:
		var o := i * 5
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, xf[o + 3]).scaled(Vector3.ONE * xf[o + 4]), Vector3(xf[o], xf[o + 1], xf[o + 2])))
	forest = MultiMeshInstance3D.new()
	forest.name = "Forest"
	forest.multimesh = mm
	forest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(forest)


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
	var tm := far_tree_mesh()
	forest = MultiMeshInstance3D.new()
	forest.name = "Forest"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tm
	var xs: Array = []
	var k := 0
	var tries := 0
	while xs.size() < TREE_N and tries < TREE_N * 8:
		tries += 1
		var x := (IslandGen.h2(tries, 1, 41.0) - 0.5) * SIZE * 0.9
		var z := (IslandGen.h2(tries, 2, 41.0) - 0.5) * SIZE * 0.9
		var h := height(x, z)
		var t := (h - BASE) / AMP
		if t < 0.06 or t > 0.6:
			continue
		if fbm(x * 0.004, z * 0.004, 2, 77.0) < 0.42:
			continue    # 成片的林，不是均匀撒
		var s := 1.6 + IslandGen.h2(tries, 3, 41.0) * 1.2
		_forest_xf.append_array([x, h - 0.5, z, IslandGen.h2(tries, 4, 41.0) * TAU, s])
		xs.append(Transform3D(Basis(Vector3.UP, IslandGen.h2(tries, 4, 41.0) * TAU).scaled(Vector3.ONE * s), Vector3(x, h - 0.5, z)))
		k += 1
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	forest.multimesh = mm
	forest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(forest)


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
const SMALL_SET := ["sh_house_age1", "sh_house_age3", "sh_market_age2", "sh_house_age2", "sh_mill_age2", "sh_house_age4"]
const OUTSKIRT_SET := ["sh_farm_age1", "sh_house_age1", "sh_mill_age1", "sh_farm_age2", "sh_lumber_camp_age1", "sh_house_age2"]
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
