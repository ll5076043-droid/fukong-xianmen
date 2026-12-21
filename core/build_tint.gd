class_name BuildTint
extends RefCounted
## v82：同款建筑按编号换屋顶瓦色、墙色、柱色（只改材质的底色倍数，不加贴图、不加绘制次数）
## 材质按名字认：含 roof / ridge 的算屋顶，plaster / wall / brick 算墙，pillar / red 算柱子

const ROOF := [Color(1, 1, 1), Color(0.72, 0.84, 1.0), Color(0.70, 0.98, 0.80), Color(1.12, 0.98, 0.62), Color(1.06, 0.74, 0.66)]   # 原色 / 青灰 / 墨绿 / 琉璃黄 / 赭红
const WALL := [Color(1, 1, 1), Color(1.0, 0.94, 0.84), Color(0.92, 0.90, 0.86), Color(1.02, 0.88, 0.76)]   # 原色 / 米白 / 灰白 / 土黄
const PILLAR := [Color(1, 1, 1), Color(0.62, 0.48, 0.44), Color(1.05, 0.86, 0.80)]   # 原色 / 深漆 / 浅朱

static var _cache: Dictionary = {}


static func part_of(mat_name: String) -> int:
	var n := mat_name.to_lower()
	if n.contains("roof") or n.contains("ridge"):
		return 0
	if n.contains("plaster") or n.contains("wall") or n.contains("brick"):
		return 1
	if n.contains("pillar") or n.begins_with("red"):
		return 2
	return -1


static func pick(id: int) -> Vector3i:
	var h := absi(id * 2654435761) >> 7
	return Vector3i(h % ROOF.size(), (h / 7) % WALL.size(), (h / 41) % PILLAR.size())


## v83：程序化建筑（ArchGen，一个共享着色器材质）按实例参数换色，不复制材质
static func apply_inst(gi: GeometryInstance3D, id: int) -> void:
	var p := pick(id)
	var r: Color = ROOF[p.x]
	var w: Color = WALL[p.y]
	var d: Color = PILLAR[p.z]
	gi.set_instance_shader_parameter("roof_tint", Vector3(r.r, r.g, r.b))
	gi.set_instance_shader_parameter("wall_tint", Vector3(w.r, w.g, w.b))
	gi.set_instance_shader_parameter("wood_tint", Vector3(d.r, d.g, d.b))


## 按建筑编号给 MeshInstance3D 的各个面换色；id 落到全原色时什么都不做
static func apply(mi: MeshInstance3D, id: int) -> int:
	if mi.mesh == null:
		return 0
	var p := pick(id)
	var n := 0
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s) as StandardMaterial3D
		mi.set_surface_override_material(s, null)
		if m == null:
			continue
		var part := part_of(m.resource_name)
		if part < 0:
			continue
		var idx: int = [p.x, p.y, p.z][part]
		if idx == 0:
			continue
		var key := "%d_%d_%d" % [m.get_instance_id(), part, idx]
		if not _cache.has(key):
			var c := m.duplicate() as StandardMaterial3D
			var t: Color = [ROOF, WALL, PILLAR][part][idx]
			c.albedo_color = Color(m.albedo_color.r * t.r, m.albedo_color.g * t.g, m.albedo_color.b * t.b, m.albedo_color.a)
			_cache[key] = c
		mi.set_surface_override_material(s, _cache[key])
		n += 1
	return n
