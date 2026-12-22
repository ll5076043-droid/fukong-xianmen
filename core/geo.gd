class_name Geo
extends RefCounted
## v85：九州真实地理（NOAA ETOPO1 高程，公有领域），大地图和云海下的大地共用。
## 以豫州（嵩山一带 113.6E 34.7N）为原点，东西南北各 1300 km；x 向东、z 向南，单位 km。
## 数据由 tools/geo/build_geo.py 生成：height.bin（米）、river.bin（河道 0..1）、rivers.json（河道折线）。

const LON0 := 113.6
const LAT0 := 34.7
const HALF := 1300.0
const G := 1024
const KX := 91.54     # 111.32 * cos(34.7°)，每经度公里数
const KZ := 110.57
## 《禹贡》九州的大致中心（经度、纬度），顺序同 world_data REG：雍 冀 青 梁 豫 徐 荆 扬 兖
const ZHOU := [Vector2(108.3, 35.0), Vector2(114.6, 38.0), Vector2(118.6, 36.5), Vector2(104.2, 30.6),
	Vector2(113.6, 34.7), Vector2(117.6, 33.9), Vector2(112.3, 30.0), Vector2(119.3, 31.9), Vector2(116.2, 35.6)]

static var _h := PackedFloat32Array()
static var _r := PackedFloat32Array()
static var _rivers: Array = []


static func _load() -> void:
	if _h.size() > 0:
		return
	var f := FileAccess.open("res://models/geo/height.bin", FileAccess.READ)
	if f != null:
		_h = f.get_buffer(f.get_length()).to_float32_array()
	f = FileAccess.open("res://models/geo/river.bin", FileAccess.READ)
	if f != null:
		_r = f.get_buffer(f.get_length()).to_float32_array()
	if _h.size() != G * G:
		_h.resize(G * G)
	if _r.size() != G * G:
		_r.resize(G * G)


static func lonlat_to_km(ll: Vector2) -> Vector2:
	return Vector2((ll.x - LON0) * KX, -(ll.y - LAT0) * KZ)


## 某州中心（km）
static func zhou_km(r: int) -> Vector2:
	return lonlat_to_km(ZHOU[r])


static func _sample(a: PackedFloat32Array, x: float, z: float) -> float:
	var cell := 2.0 * HALF / float(G)
	var fx := clampf((x + HALF) / cell - 0.5, 0.0, float(G) - 1.001)
	var fz := clampf((z + HALF) / cell - 0.5, 0.0, float(G) - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var i0 := iz * G + ix
	var a0 := lerpf(a[i0], a[i0 + 1], tx)
	var a1 := lerpf(a[i0 + G], a[i0 + G + 1], tx)
	return lerpf(a0, a1, tz)


## 高程（米，海面以下为负）
static func height_m(x: float, z: float) -> float:
	_load()
	return _sample(_h, x, z)


## 河道（0..1，河心 1）
static func river(x: float, z: float) -> float:
	_load()
	return _sample(_r, x, z)


## 湿润度：东南沿海湿、西北黄土高原与草原干（按经纬度粗分，配合高程）
static func moisture(x: float, z: float) -> float:
	var lat := LAT0 - z / KZ
	var lon := LON0 + x / KX
	return clampf(0.5 + (33.0 - lat) * 0.09 + (lon - 110.0) * 0.035, 0.0, 1.0)


## 地表颜色（按高程、坡度、湿润度、纬度）
static func color(hm: float, slope: float, x: float, z: float, n: float) -> Color:
	if hm <= 0.0:
		return Color(0.24, 0.46, 0.60).lerp(Color(0.10, 0.26, 0.42), clampf(-hm / 120.0, 0.0, 1.0))
	var m := moisture(x, z)
	var lat := LAT0 - z / KZ
	# 平原：湿润处稻田草地，干处黄土
	var plain := Color(0.80, 0.70, 0.46).lerp(Color(0.46, 0.64, 0.34), m)
	plain = plain.lerp(Color(0.62, 0.70, 0.40), clampf((lat - 38.0) * 0.12, 0.0, 0.4) * (1.0 - m))
	var c := plain
	# 山地林带
	c = c.lerp(Color(0.24, 0.40, 0.24).lerp(Color(0.48, 0.46, 0.34), 1.0 - m), smoothstep(400.0, 1400.0, hm) * 0.85)
	# 高原：草甸、荒原
	c = c.lerp(Color(0.56, 0.54, 0.40), smoothstep(2600.0, 3600.0, hm))
	# 陡坡露岩
	c = c.lerp(Color(0.52, 0.50, 0.47), smoothstep(0.35, 0.75, slope))
	# 雪线
	c = c.lerp(Color(0.95, 0.96, 0.99), smoothstep(4600.0, 5300.0, hm + n * 300.0))
	c = c.lightened(n * 0.06) if n > 0.0 else c.darkened(-n * 0.06)
	return c


## 河道折线（km），按干流在前；min_acc 过滤小河
static func rivers(min_acc := 0.0) -> Array:
	if _rivers.is_empty():
		var txt := FileAccess.get_file_as_string("res://models/geo/rivers.json")
		var d: Variant = JSON.parse_string(txt)
		if d is Dictionary:
			for rv in (d as Dictionary)["rivers"]:
				var pts := PackedVector2Array()
				var acc := PackedFloat32Array()
				for p in rv["p"]:
					pts.append(Vector2(float(p[0]), float(p[1])))
				for a in rv["a"]:
					acc.append(float(a))
				_rivers.append({"p": pts, "a": acc})
	if min_acc <= 0.0:
		return _rivers
	return _rivers.filter(func(r: Dictionary) -> bool: return (r["a"] as PackedFloat32Array)[-1] >= min_acc)


## 地表贴图坐标（km → 0..1）
static func uv(x: float, z: float) -> Vector2:
	return Vector2((x + HALF) / (2.0 * HALF), (z + HALF) / (2.0 * HALF))


static var _mats: Dictionary = {}


## v86：真实地表材质（4096² 地表颜色 + 由 ETOPO 高程算出的法线贴图）；顶点色乘在上面（州色、田畴）
static func land_material(normal_strength: float) -> StandardMaterial3D:
	var key := str(normal_strength)
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://models/geo/albedo.png") as Texture2D
	m.normal_enabled = true
	m.normal_texture = load("res://models/geo/normal.png") as Texture2D
	m.normal_scale = normal_strength
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.93
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m
