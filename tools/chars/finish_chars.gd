extends RefCounted
## 离线修饰 R3 的静止网格；保留 65 骨绑定与现有动作，不在手机启动时构建。
const COLS := 29 # build_chars.SEG + 1（首尾重合，保留各自 UV）
const GOLD := Color("e7b45a")
const JADE := Color("42beaa")


static func apply(sk: Skeleton3D, female: bool) -> void:
	assert(not sk.has_node("Shoes"), "Expected original R3 mesh")
	var body: MeshInstance3D = sk.get_node("Body")
	var shoes := MeshInstance3D.new()
	shoes.name = "Shoes"
	shoes.mesh = _part(body.mesh, 1)
	shoes.skin = body.skin
	sk.add_child(shoes)
	shoes.skeleton = shoes.get_path_to(sk)
	body.mesh = _part(body.mesh, 0)
	var brow: MeshInstance3D = sk.get_node("Eyebrows")
	var a := brow.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	# 眉与睫毛共用网格。只收细眉峰、略抬眉头，避免牵动眼睑。
	for i in v.size():
		var p := v[i]
		if p.y < (1.666 if female else 1.706):
			continue
		var t := smoothstep(0.012, 0.058, absf(p.x))
		var center := (1.674 if female else 1.711) + 0.008 * t
		p.y = center + (p.y - center) * 0.66 + 0.003 * (1.0 - t)
		p.z += 0.001
		v[i] = p
	a[Mesh.ARRAY_VERTEX] = v
	# glTF 额外的浮点 UV 集不用于眉毛材质，不能按默认的字节格式重打包。
	a[Mesh.ARRAY_CUSTOM0] = null
	brow.mesh = _mesh(a, brow.mesh.surface_get_material(0))
	_robe(sk, female)
	_hair(sk.get_node("Hair"), female)


static func _mesh(a: Array, mat: Material) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, mat)
	return m


## 原身体两面都携带整套顶点，按各自索引压紧，鞋面可在盘坐时单独隐藏。
static func _part(src: Mesh, surface: int) -> ArrayMesh:
	var a := src.surface_get_arrays(surface)
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var ids := {}
	for i in indices.size():
		var old := indices[i]
		if not ids.has(old):
			ids[old] = ids.size()
		indices[i] = ids[old]
	var count: int = a[Mesh.ARRAY_VERTEX].size()
	for channel in Mesh.ARRAY_INDEX:
		if a[channel] == null:
			continue
		var stride: int = a[channel].size() / count
		var data = a[channel].slice(0, ids.size() * stride)
		for old in ids:
			for k in stride:
				data[ids[old] * stride + k] = a[channel][old * stride + k]
		a[channel] = data
	a[Mesh.ARRAY_INDEX] = indices
	return _mesh(a, src.surface_get_material(surface))


static func _robe(sk: Skeleton3D, female: bool) -> void:
	var robe: MeshInstance3D = sk.get_node("Robe")
	var a := robe.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var neck := sk.find_bone("neck_01")
	var origin := sk.get_bone_global_rest(neck).origin
	var neck_bind := -1
	var pelvis := sk.find_bone("pelvis")
	var pelvis_bind := -1
	for i in robe.skin.get_bind_count():
		if robe.skin.get_bind_bone(i) == neck or robe.skin.get_bind_name(i) == &"neck_01":
			neck_bind = i
		if robe.skin.get_bind_bone(i) == pelvis or robe.skin.get_bind_name(i) == &"pelvis":
			pelvis_bind = i
	assert(neck_bind >= 0 and pelvis_bind >= 0)
	var rows := 0
	while rows * COLS < v.size() and uv2[rows * COLS].y > -3.5:
		rows += 1
	for row in rows:
		var start := row * COLS
		for j in COLS - 1:
			var i := start + j
			var angle := TAU * j / (COLS - 1)
			var dir := Vector3(sin(angle), 0.0, cos(angle))
			var p := v[i]
			var h := uv2[i].y
			if row == 0:
				# 领圈贴颈，前低后高。随颈骨走，侧转时不被肩骨扯开。
				p = origin + Vector3(0.0, 0.042 - 0.013 * dir.z, 0.012) + dir * (0.069 if female else 0.081)
				for k in 4:
					bones[i*4+k] = neck_bind if k == 0 else 0
					weights[i*4+k] = 1.0 if k == 0 else 0.0
			elif row == 1:
				p.y += 0.050
				p.x *= 1.13
			elif row < 6:
				p.x *= 0.90
			elif h < 0.0:
				var t := smoothstep(0.02, 1.97, -h)
				var pleat := cos(angle * 7.0 + h * 0.31) * 0.018 + cos(angle * 4.0) * 0.006
				p += dir * (pleat * t - 0.017 * sin(t * PI))
				p.y += 0.009 * t * t * cos(angle * 5.0)
			v[i] = p
		# 首尾原本会因 sin(TAU) 误差分别绑定左右小腿，走动时袍摆会裂开。
		var end := start + COLS - 1
		v[end] = v[start]
		uv2[end] = uv2[start]
		for k in 4:
			bones[end*4+k] = bones[start*4+k]
			weights[end*4+k] = weights[start*4+k]
	for row in rows:
		for j in COLS:
			var i := row * COLS + j
			var next := row * COLS + (j + 1) % (COLS - 1)
			var prev := row * COLS + posmod(j - 1, COLS - 1)
			var up := maxi(row - 1, 0) * COLS + j
			var down := mini(row + 1, rows - 1) * COLS + j
			n[i] = (v[next] - v[prev]).cross(v[up] - v[down]).normalized()
			# 裙摆由骨盆统一带动；大腿与小腿盘起时不会把布料扯成尖褶。
			if uv2[i].y < -0.02:
				for k in 4:
					bones[i * 4 + k] = pelvis_bind if k == 0 else 0
					weights[i * 4 + k] = 1.0 if k == 0 else 0.0
	# 把宽袖根部收进肩线，消除袖管开口。
	for i in range(rows * COLS, v.size()):
		var t: float = a[Mesh.ARRAY_TEX_UV][i].y * 0.5
		var tuck := 1.0 - smoothstep(0.0, 0.16, t)
		v[i].x -= signf(v[i].x) * 0.065 * tuck
		v[i].y -= 0.043 * tuck
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_BONES] = bones
	a[Mesh.ARRAY_WEIGHTS] = weights
	robe.mesh = _mesh(a, robe.mesh.surface_get_material(0))


## 发饰与发丝共用表面、跟同一根头骨；Hair_Long 也使用女版发型的局部绑定空间。
static func _hair(hair: MeshInstance3D, female: bool) -> void:
	var a := hair.mesh.surface_get_arrays(0)
	var colors := PackedColorArray()
	colors.resize(a[Mesh.ARRAY_VERTEX].size())
	colors.fill(Color.WHITE)
	a[Mesh.ARRAY_COLOR] = colors
	if female:
		for s in [-1.0, 1.0]:
			var p := Vector3(s * 0.103, 1.717, 0.005)
			_jewel(a, p, Vector3(0.024,0.024,0.011), GOLD)
			_jewel(a, p + Vector3.BACK * 0.008, Vector3(0.017,0.017,0.009), JADE)
			_jewel(a, p + Vector3.DOWN * 0.027, Vector3(0.003,0.017,0.003), GOLD)
			_jewel(a, p + Vector3.DOWN * 0.050, Vector3(0.007,0.014,0.007), JADE)
	else:
		var p := Vector3(0,1.778,-0.048)
		_jewel(a, p, Vector3(0.050,0.018,0.041), GOLD)
		_jewel(a, p + Vector3.UP * 0.017, Vector3(0.042,0.018,0.036), JADE)
		_jewel(a, p + Vector3.UP * 0.029, Vector3(0.034,0.011,0.031), GOLD)
		_jewel(a, p + Vector3.UP * 0.016, Vector3(0.082,0.004,0.004), GOLD)
	hair.mesh = _mesh(a, load("res://models/chars/mat_locks.tres"))


static func _jewel(a: Array, center: Vector3, radius: Vector3, color: Color) -> void:
	const N := 8
	var base: int = a[Mesh.ARRAY_VERTEX].size()
	var head: int = a[Mesh.ARRAY_BONES][0]
	for row in 5:
		var theta := PI * row / 4.0
		for j in N:
			var angle := TAU * j / N
			var d := Vector3(sin(angle) * sin(theta), cos(theta), cos(angle) * sin(theta))
			a[Mesh.ARRAY_VERTEX].append(center + d * radius)
			a[Mesh.ARRAY_NORMAL].append((d / radius).normalized())
			a[Mesh.ARRAY_TANGENT].append_array(PackedFloat32Array([cos(angle),0,-sin(angle),1]))
			a[Mesh.ARRAY_TEX_UV].append(Vector2.ZERO)
			a[Mesh.ARRAY_COLOR].append(Color(color.r, color.g, color.b, 0.0))
			a[Mesh.ARRAY_BONES].append_array(PackedInt32Array([head,0,0,0]))
			a[Mesh.ARRAY_WEIGHTS].append_array(PackedFloat32Array([1,0,0,0]))
			if row == 0:
				continue
			var u := base + (row - 1) * N + j
			var w := base + (row - 1) * N + (j + 1) % N
			if row > 1:
				a[Mesh.ARRAY_INDEX].append_array(PackedInt32Array([u,w,u+N]))
			if row < 4:
				a[Mesh.ARRAY_INDEX].append_array(PackedInt32Array([w,w+N,u+N]))
