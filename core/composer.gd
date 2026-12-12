class_name Composer
extends RefCounted
## 静态合批：同材质的所有表面合成一个 surface，一个材质 = 一次绘制。

var _tools: Dictionary = {}
var _mats: Dictionary = {}


func add_surface(mesh: Mesh, s: int, mat: Material, xf: Transform3D) -> void:
	var sm := Prefab.shared(mat)
	var k := Prefab.mat_key(sm)
	if not _tools.has(k):
		_tools[k] = SurfaceTool.new()
		_mats[k] = sm
	var st: SurfaceTool = _tools[k]
	st.append_from(mesh, s, xf)


func collect(n: Node, xf: Transform3D) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		if mi.visible and mi.mesh:
			for s in mi.mesh.get_surface_count():
				add_surface(mi.mesh, s, mi.get_active_material(s), t)
	for c in n.get_children():
		collect(c, t)


func add(model: String, xf: Transform3D) -> void:
	var am := Prefab.get_mesh(model)
	for s in am.get_surface_count():
		add_surface(am, s, am.surface_get_material(s), xf)


func build_mesh() -> ArrayMesh:
	var am := ArrayMesh.new()
	for k in _tools:
		var st: SurfaceTool = _tools[k]
		st.commit(am)
		am.surface_set_material(am.get_surface_count() - 1, _mats[k])
	return am


func build(node_name := "Batched") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = build_mesh()
	return mi
