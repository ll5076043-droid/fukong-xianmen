class_name GlbKit
extends RefCounted
## R2：部分建筑用现成模型（CC BY 4.0，署名见 models/CREDITS.txt，设置页可看）。
## 载入 GLB 场景，把所有网格按材质合并成一个 ArrayMesh，缩放到占地宽度、底面 y=0、居中、正面朝 +Z。
## 找不到文件时返回 null，调用方退回程序化模型。

const SPECS := {
	"arena": {"path": "res://models/glb/arena_zhuoyi.glb", "w": 3.9, "yaw": 0.0},
	"corridor": {"path": "res://models/glb/corridor_shinesuu.glb", "w": 2.1, "yaw": 90.0},
}

static var _cache: Dictionary = {}


static func has(kind: String) -> bool:
	return SPECS.has(kind) and ResourceLoader.exists(String(SPECS[kind]["path"]))


static func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	var t: Transform3D = xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.visible:
			out.append([mi, t])
	for c in n.get_children():
		_collect(c, t, out)


static func mesh(kind: String) -> ArrayMesh:
	if _cache.has(kind):
		return _cache[kind]
	if not has(kind):
		return null
	var spec: Dictionary = SPECS[kind]
	var ps: PackedScene = load(String(spec["path"]))
	if ps == null:
		return null
	var root: Node = ps.instantiate()
	var parts: Array = []
	_collect(root, Transform3D.IDENTITY, parts)
	var rot := Basis(Vector3.UP, deg_to_rad(float(spec["yaw"])))
	# 先求合并后的包围盒
	var box := AABB()
	var first := true
	for p in parts:
		var mi: MeshInstance3D = p[0]
		var b: AABB = Transform3D(rot, Vector3.ZERO) * (p[1] as Transform3D) * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var k: float = float(spec["w"]) / maxf(0.001, maxf(box.size.x, box.size.z))
	var c: Vector3 = box.get_center()
	var fix := Transform3D(Basis().scaled(Vector3.ONE * k), Vector3(-c.x * k, -box.position.y * k, -c.z * k)) * Transform3D(rot, Vector3.ZERO)
	var by_mat: Dictionary = {}
	var order: Array = []
	for p in parts:
		var mi: MeshInstance3D = p[0]
		var xf: Transform3D = fix * (p[1] as Transform3D)
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.get_active_material(s)
			var key: Variant = mat if mat != null else "none"
			if not by_mat.has(key):
				var st := SurfaceTool.new()
				by_mat[key] = st
				order.append(key)
			(by_mat[key] as SurfaceTool).append_from(mi.mesh, s, xf)
	var out := ArrayMesh.new()
	for key in order:
		var st: SurfaceTool = by_mat[key]
		out = st.commit(out)
		if key is Material:
			out.surface_set_material(out.get_surface_count() - 1, key)
	root.free()
	_cache[kind] = out
	return out
