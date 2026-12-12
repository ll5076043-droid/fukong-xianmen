class_name Face
extends RefCounted
## 任务9：人物五官修整（程序化，零新增贴图/零新增 draw call）。
## 素材里人物头部是低面数球（肤色顶点），发髻是一个偏前下方的深色球；
## 低模平面让发髻前沿穿出脸部，远看像一条黑色「面罩」。这里：
##   1. 把头部前半区的发髻顶点抬到眉线以上并收进头部轮廓（露出额头与眼部）；
##   2. 在脸前方合并进眼睛、眉毛、嘴（有胡须的长老/掌门不加嘴）三组小方块，用顶点色，
##      与原模型同一材质 → 合批后仍是同一个 surface。
## 素材朝向：+Z 为正面（披风在 -Z 一侧）。

const SKIN := "cf8f5b"
const BEARD := "d7cbad"
const EYE := Color(0.03, 0.025, 0.02)
const BROW := Color(0.02, 0.016, 0.012)
const LIP := Color(0.55, 0.16, 0.14)


static func _is_hair(c: Color) -> bool:
	return c.r < 0.06 and c.g < 0.06 and c.b < 0.06


## 返回 {center, r}；找不到肤色头部时返回空字典（非人物模型原样返回）。
static func head_of(V: PackedVector3Array, C: PackedColorArray) -> Dictionary:
	var box := AABB()
	var found := false
	for k in V.size():
		if C[k].to_html(false) == SKIN:
			if not found:
				box = AABB(V[k], Vector3.ZERO)
				found = true
			else:
				box = box.expand(V[k])
	if not found:
		return {}
	var r: float = maxf(box.size.x, box.size.z) * 0.5
	var top: float = box.end.y
	var c := Vector3(box.get_center().x, top - r, box.get_center().z)
	return {"center": c, "r": r}


static func apply(src: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arr: Array = src.surface_get_arrays(s)
		var mat := src.surface_get_material(s)
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var C = arr[Mesh.ARRAY_COLOR]
		if C == null or (C as PackedColorArray).size() != V.size():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(out.get_surface_count() - 1, mat)
			continue
		var head := head_of(V, C)
		if head.is_empty():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(out.get_surface_count() - 1, mat)
			continue
		var c: Vector3 = head["center"]
		var r: float = head["r"]
		var bearded := false
		# 1. 发髻前沿抬到眉线以上、收进头部轮廓
		var brow_y: float = c.y + r * 0.34
		for k in V.size():
			var v: Vector3 = V[k]
			var col: Color = C[k]
			if col.to_html(false) == BEARD and v.z > c.z + r * 0.3 and v.y < c.y:
				bearded = true
			if not _is_hair(col):
				continue
			var d := v - c
			if d.length() > r * 1.8 or d.z < -r * 0.6:
				continue
			var nv := v
			if nv.y < brow_y:
				nv.y = brow_y + (nv.y - (c.y - r)) * 0.15
			var h := Vector2(nv.x - c.x, nv.z - c.z)
			var lim: float = r * 1.04
			if h.length() > lim:
				h = h.normalized() * lim
			nv.x = c.x + h.x
			nv.z = c.z + h.y
			V[k] = nv
		arr[Mesh.ARRAY_VERTEX] = V
		# 2. 五官
		var add := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray()}
		for sx in [-1.0, 1.0]:
			var ex: float = c.x + sx * r * 0.36
			_box(add, _on_face(c, r, ex, c.y + r * 0.04), Vector3(r * 0.17, r * 0.22, r * 0.12), EYE)
			_box(add, _on_face(c, r, ex, c.y + r * 0.3), Vector3(r * 0.3, r * 0.07, r * 0.1), BROW)
		if not bearded:
			_box(add, _on_face(c, r, c.x, c.y - r * 0.42), Vector3(r * 0.3, r * 0.07, r * 0.1), LIP)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _merge(arr, add))
		out.surface_set_material(out.get_surface_count() - 1, mat)
	return out


## 脸前表面上的点：球面 z 再内收一点（低模平面在球内侧）。
static func _on_face(c: Vector3, r: float, x: float, y: float) -> Vector3:
	var dx := x - c.x
	var dy := y - c.y
	var z := sqrt(maxf(r * r - dx * dx - dy * dy, 0.0))
	return Vector3(x, y, c.z + z * 0.96)


static func _box(add: Dictionary, p: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(0, 0, 1), [Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]],
		[Vector3(0, 0, -1), [Vector3(1, -1, -1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1)]],
		[Vector3(1, 0, 0), [Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1)]],
		[Vector3(-1, 0, 0), [Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1)]],
		[Vector3(0, 1, 0), [Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(-1, 1, -1)]],
		[Vector3(0, -1, 0), [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1)]],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var q: Array = f[1]
		# Godot 正面为顺时针（从外看），按 0-2-1 / 0-3-2 输出
		for t in [[0, 2, 1], [0, 3, 2]]:
			for i in t:
				add["v"].append(p + q[i] * h)
				add["n"].append(n)
				add["c"].append(col)


static func _merge(arr: Array, add: Dictionary) -> Array:
	var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var base := V.size()
	var n_add: int = add["v"].size()
	var res: Array = []
	res.resize(Mesh.ARRAY_MAX)
	var idx = arr[Mesh.ARRAY_INDEX]
	var I := PackedInt32Array()
	if idx != null and (idx as PackedInt32Array).size() > 0:
		I = idx
	else:
		for i in base:
			I.append(i)
	for i in n_add:
		I.append(base + i)
	res[Mesh.ARRAY_INDEX] = I
	var nv := V.duplicate()
	nv.append_array(add["v"])
	res[Mesh.ARRAY_VERTEX] = nv
	var N = arr[Mesh.ARRAY_NORMAL]
	if N != null and (N as PackedVector3Array).size() == base:
		var nn: PackedVector3Array = N.duplicate()
		nn.append_array(add["n"])
		res[Mesh.ARRAY_NORMAL] = nn
	var C: PackedColorArray = (arr[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()
	C.append_array(add["c"])
	res[Mesh.ARRAY_COLOR] = C
	var T = arr[Mesh.ARRAY_TANGENT]
	if T != null and (T as PackedFloat32Array).size() == base * 4:
		var tt: PackedFloat32Array = T.duplicate()
		for i in n_add:
			tt.append_array(PackedFloat32Array([1, 0, 0, 1]))
		res[Mesh.ARRAY_TANGENT] = tt
	for slot in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		var U = arr[slot]
		if U != null and (U as PackedVector2Array).size() == base:
			var uu: PackedVector2Array = U.duplicate()
			for i in n_add:
				uu.append(Vector2.ZERO)
			res[slot] = uu
	return res
