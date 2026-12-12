class_name SectScenery
extends Node3D
## v26 宗门远景：漂浮小岛、绕飞仙鹤、低空云团，各一个 MultiMesh（各 1 次绘制），每帧只更新几十个变换。
## 位置用坐标哈希生成，不消耗随机数；画质「流畅」时数量减半。

var isles: MultiMeshInstance3D
var cranes: MultiMeshInstance3D
var clouds: MultiMeshInstance3D
var _isle_data: Array = []
var _crane_data: Array = []
var _cloud_data: Array = []
var _t := 0.0
var _crane_fit: Transform3D
var _cloud_fit: Transform3D
var _q := ""


func _ready() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	IslandGen.build_into(st, IslandGen.blob(2), 7.0, 1.4)
	var im := st.commit()
	im.surface_set_material(0, IslandGen.material())
	isles = _mm(im, 10)
	for i in 10:
		var a := float(i) / 10.0 * TAU + IslandGen.h2(i, 1, 3) * 0.5
		var r := 95.0 + IslandGen.h2(i, 2, 3) * 70.0
		_isle_data.append({"p": Vector3(cos(a) * r, -16.0 + IslandGen.h2(i, 3, 3) * 30.0, sin(a) * r), "s": 0.7 + IslandGen.h2(i, 4, 3) * 0.9,
			"rot": IslandGen.h2(i, 5, 3) * TAU, "ph": IslandGen.h2(i, 6, 3) * TAU})
	_crane_fit = Prefab.fit("crane", 2.4)
	cranes = _mm(Prefab.get_mesh("crane"), 5)
	for i in 5:
		_crane_data.append({"r": 48.0 + IslandGen.h2(i, 7, 3) * 40.0, "h": 24.0 + IslandGen.h2(i, 8, 3) * 16.0,
			"s": (0.06 + IslandGen.h2(i, 9, 3) * 0.05) * (1.0 if i % 2 else -1.0), "a": IslandGen.h2(i, 10, 3) * TAU,
			"c": Vector3((IslandGen.h2(i, 11, 3) - 0.5) * 30.0, 0, (IslandGen.h2(i, 12, 3) - 0.5) * 30.0), "ph": IslandGen.h2(i, 13, 3) * 6.0})
	_cloud_fit = Prefab.fit("fx_cloud_puff", 16.0, true)
	clouds = _mm(Prefab.get_mesh("fx_cloud_puff"), 14)
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 14:
		_cloud_data.append({"a": float(i) / 14.0 * TAU, "r": 60.0 + IslandGen.h2(i, 14, 3) * 90.0, "y": -20.0 - IslandGen.h2(i, 15, 3) * 10.0,
			"s": 0.8 + IslandGen.h2(i, 16, 3) * 1.2, "v": 0.006 + IslandGen.h2(i, 17, 3) * 0.008})
	_update(0.0)


func _mm(mesh: Mesh, n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)
	return mi


func apply_quality(q: String) -> void:
	_q = q
	var low := q == "low"
	isles.multimesh.visible_instance_count = 5 if low else -1
	clouds.multimesh.visible_instance_count = 7 if low else -1
	cranes.multimesh.visible_instance_count = 3 if low else -1


func _process(delta: float) -> void:
	_t += delta
	var q := AppSettings.get_s("quality")
	if q != _q:
		apply_quality(q)
	_update(delta)


func _update(_delta: float) -> void:
	for i in _isle_data.size():
		var d: Dictionary = _isle_data[i]
		var p: Vector3 = d["p"] + Vector3(0, sin(_t * 0.4 + d["ph"]) * 1.2, 0)
		isles.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, d["rot"] + _t * 0.01).scaled(Vector3.ONE * d["s"]), p))
	for i in _crane_data.size():
		var d: Dictionary = _crane_data[i]
		var a: float = d["a"] + d["s"] * _t
		var c: Vector3 = d["c"]
		var p := Vector3(c.x + cos(a) * d["r"], d["h"] + sin(_t * 0.5 + d["ph"]) * 2.0, c.z + sin(a) * d["r"])
		var fwd := Vector3(-sin(a), 0, cos(a)) * signf(d["s"])
		var basis := Basis.looking_at(fwd, Vector3.UP).rotated(fwd.normalized(), sin(_t * 4.0 + d["ph"]) * 0.12)
		cranes.multimesh.set_instance_transform(i, Transform3D(basis, p) * _crane_fit)
	for i in _cloud_data.size():
		var d: Dictionary = _cloud_data[i]
		var a: float = d["a"] + _t * d["v"]
		var p := Vector3(cos(a) * d["r"], d["y"], sin(a) * d["r"])
		clouds.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * d["s"]), p) * _cloud_fit)
