class_name Prefab
extends RefCounted
## 把 GLB 模型展开成按材质合并的 ArrayMesh，并缓存。材质按属性去重，跨模型共享。

static var _cache: Dictionary = {}
static var _mats: Dictionary = {}


static func mat_key(m: Material) -> String:
	if m == null:
		return "null"
	if m is BaseMaterial3D:
		var b: BaseMaterial3D = m
		var tex: String = b.albedo_texture.resource_path if b.albedo_texture else ""
		return "%s|%s|%.2f|%.2f|%d|%s|%s" % [b.vertex_color_use_as_albedo, b.albedo_color.to_html(), b.roughness, b.metallic, b.transparency, b.emission_enabled, tex]
	return "id%d" % m.get_instance_id()


static func shared(m: Material) -> Material:
	var k := mat_key(m)
	if not _mats.has(k):
		var s: Material
		if m == null:
			var d := StandardMaterial3D.new()
			d.vertex_color_use_as_albedo = true
			s = d
		else:
			s = m.duplicate()
			if s is BaseMaterial3D:
				# 素材全部是顶点色（见 LICENSE-ASSETS.md），导入后要显式打开
				(s as BaseMaterial3D).vertex_color_use_as_albedo = true
		_mats[k] = s
	return _mats[k]


static func get_mesh(model: String) -> ArrayMesh:
	if _cache.has(model):
		return _cache[model]
	var ps: PackedScene = load("res://models/%s.glb" % model)
	var root: Node = ps.instantiate()
	var c := Composer.new()
	for ch in root.get_children():
		c.collect(ch, Transform3D.IDENTITY)
	var am := c.build_mesh()
	root.free()
	if is_figure(model):
		am = Face.apply(am)
	_cache[model] = am
	return am


## 任务9：人物模型（弟子/长老/掌门/各势力首领）统一做五官修整。
static func is_figure(model: String) -> bool:
	return model.begins_with("disciple_") or model.begins_with("leader_") or model in ["elder", "sect_master"]


## 缩放到指定高度（或宽度），底部贴 y=0，水平居中。
static func fit(model: String, size: float, by_width := false) -> Transform3D:
	var aabb := get_mesh(model).get_aabb()
	var dim: float = maxf(aabb.size.x, aabb.size.z) if by_width else aabb.size.y
	var s: float = size / maxf(dim, 0.001)
	var c := aabb.get_center()
	var off := Vector3(-c.x, -aabb.position.y, -c.z)
	return Transform3D(Basis().scaled(Vector3.ONE * s), off * s)


static func place(model: String, size: float, pos: Vector3, rot_deg := 0.0, by_width := false) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(rot_deg)), pos) * fit(model, size, by_width)
