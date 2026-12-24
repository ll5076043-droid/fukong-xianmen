extends SceneTree
## v94 角色换新：把 mint.gg 的 CC0 古装人物（静态网格）绑到我们现有的 UE 式骨架上，动作库照用。
##   godot --headless --path . -s tools/chars/rig_mint.gd
## 做法：
##   1. 旧角色（disciple_m/f.scn）的骨架摆成与新模型相同的手臂姿势（A/T 姿），算出各骨骼姿态。
##   2. 新网格按身高缩放、脚底对齐，放进骨架空间。
##   3. 旧角色的身体 + 道袍 + 头发 + 鞋子按该姿态蒙皮成点云，每个新顶点取最近几个点云顶点的权重加权平均，
##      再沿网格邻接平滑两遍，保留前四根骨骼。
##   4. 绑定姿态 = 摆好姿势后的骨骼全局变换的逆：新网格在该姿态下与原模型完全一致，
##      骨架回到 T 姿或播动作时随骨骼运动。
##   5. 输出覆盖 disciple_m/f.scn，网格节点仍叫 Robe（道袍颜色实例参数、袍摆摆动照旧作用）。
const SRC := "/workspace/work/assets/mint/"
const OUT := "res://models/chars/"
const JOBS := [["m", "anime-wuxia-swordsman.glb", 1.78], ["f", "anime-girl-in-hanfu.glb", 1.68]]
## 新模型的体型标记（按正视点云图量出，米）：肩关节 x/y、颈根 y、头骨 y。骨盆和腿不动（袍子盖住）。
const FIT := {"m": {"sh_x": 0.19, "sh_y": 1.43, "neck": 1.48, "head": 1.55}, "f": {"sh_x": 0.16, "sh_y": 1.27, "neck": 1.33, "head": 1.40}}
const PROXY := ["Body", "Robe", "Hair", "Shoes"]
const CELL := 0.06


func _init() -> void:
	for j in JOBS:
		rig(str(j[0]), SRC + str(j[1]), float(j[2]))
	quit()


func load_mint(path: String) -> Array:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(path, st)
	assert(err == OK)
	var root := doc.generate_scene(st)
	var out: Array = []   # [arrays, material, xform]
	_collect(root, Transform3D.IDENTITY, out)
	root.free()
	return out


func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var m: Mesh = (n as MeshInstance3D).mesh
		for s in m.get_surface_count():
			out.append([m.surface_get_arrays(s), m.surface_get_material(s), t])
	for c in n.get_children():
		_collect(c, t, out)


func rig(g: String, path: String, height: float) -> void:
	var ch: Node3D = (load(OUT + "disciple_%s.scn" % g) as PackedScene).instantiate()
	var sk: Skeleton3D = ch.get_node("Armature/Skeleton3D")
	var nb := sk.get_bone_count()
	# ---- 新网格，合并成一份，放到骨架空间
	var parts := load_mint(path)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tg := PackedFloat32Array()
	var idx := PackedInt32Array()
	var mat: Material = null
	for p in parts:
		var a: Array = p[0]
		var xf: Transform3D = p[2]
		var base := vs.size()
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in pv.size():
			vs.append(xf * pv[i])
			ns.append((xf.basis * pn[i]).normalized() if i < pn.size() else Vector3.UP)
		var pu = a[Mesh.ARRAY_TEX_UV]
		if pu is PackedVector2Array and (pu as PackedVector2Array).size() == pv.size():
			uvs.append_array(pu)
		else:
			for i in pv.size():
				uvs.append(Vector2.ZERO)
		var pt = a[Mesh.ARRAY_TANGENT]
		if pt is PackedFloat32Array and (pt as PackedFloat32Array).size() == pv.size() * 4:
			tg.append_array(pt)
		var pi = a[Mesh.ARRAY_INDEX]
		if pi is PackedInt32Array:
			for k in (pi as PackedInt32Array):
				idx.append(base + k)
		else:
			for k in pv.size():
				idx.append(base + k)
		if mat == null:
			mat = p[1]
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for v in vs:
		lo = lo.min(v)
		hi = hi.max(v)
	var k := height / (hi.y - lo.y)
	var cx := (lo.x + hi.x) * 0.5
	var cz := (lo.z + hi.z) * 0.5
	for i in vs.size():
		vs[i] = Vector3((vs[i].x - cx) * k, (vs[i].y - lo.y) * k, (vs[i].z - cz) * k)
	print(g, " verts ", vs.size(), " tris ", idx.size() / 3, " raw_h ", hi.y - lo.y, " width ", (hi.x - lo.x) * k)
	# 顶点肤色标记（按贴图）
	var timg: Image = null
	if mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_texture != null:
		timg = (mat as BaseMaterial3D).albedo_texture.get_image()
		if timg.is_compressed():
			timg.decompress()
	var skin_v := PackedByteArray()
	skin_v.resize(vs.size())
	for i in vs.size():
		var ok := false
		if timg != null:
			var uv := uvs[i]
			var c := timg.get_pixel(clampi(int(fposmod(uv.x, 1.0) * timg.get_width()), 0, timg.get_width() - 1), clampi(int(fposmod(uv.y, 1.0) * timg.get_height()), 0, timg.get_height() - 1))
			ok = c.r > 0.55 and c.r > c.g + 0.04 and c.g > c.b + 0.02 and c.r - c.b > 0.12 and absf(vs[i].x) > 0.25 and vs[i].y > 0.8
		skin_v[i] = 1 if ok else 0
	# ---- 手臂姿势：取新网格每侧最外端（袖口/手）作为手臂方向的目标
	var rest_g: Array = []
	for b in nb:
		rest_g.append(sk.get_bone_global_rest(b))
	_refit(sk, g, rest_g, vs, skin_v)
	var pose_local: Array = []
	for b in nb:
		pose_local.append(sk.get_bone_rest(b))
	for side in ["l", "r"]:
		var s := 1.0 if side == "l" else -1.0
		var ua := sk.find_bone("upperarm_" + side)
		var shoulder: Vector3 = (rest_g[ua] as Transform3D).origin
		# 新模型的“手”：贴图上是肤色、离身体最远的那撮顶点（袖子宽大下垂，不能只看最外侧）
		var tip := Vector3.ZERO
		var cnt := 0
		var best := 0.0
		for i in vs.size():
			if skin_v[i] and vs[i].x * s > best:
				best = vs[i].x * s
		for i in vs.size():
			if skin_v[i] and vs[i].x * s > best - 0.12:
				tip += vs[i]
				cnt += 1
		tip /= maxf(1.0, cnt)
		if OS.has_environment("DBG"):
			var hist: Dictionary = {}
			for i in vs.size():
				if skin_v[i] and vs[i].x * s > 0:
					var kk := Vector2i(int(vs[i].x * s * 10), int(vs[i].y * 10))
					hist[kk] = int(hist.get(kk, 0)) + 1
			print(g, side, " skin hist ", hist)
		var hand: Vector3 = (rest_g[sk.find_bone("hand_" + side)] as Transform3D).origin
		var d0 := (hand - shoulder).normalized()
		var d1 := (Vector3(tip.x, tip.y, shoulder.z) - shoulder).normalized()
		var q := Quaternion(d0, d1)
		print(g, " arm ", side, " tip ", tip, " angle ", rad_to_deg(d0.angle_to(d1)))
		# 全局旋转 q 换算到上臂局部：local' = parent^-1 * (q * global)
		var par: Transform3D = rest_g[sk.get_bone_parent(ua)]
		var gl: Transform3D = rest_g[ua]
		var ng := Transform3D(Basis(q) * gl.basis, gl.origin)
		pose_local[ua] = par.affine_inverse() * ng
	# 姿态全局变换
	var pose_g: Array = []
	pose_g.resize(nb)
	for b in nb:
		var p := sk.get_bone_parent(b)
		pose_g[b] = (pose_local[b] as Transform3D) if p < 0 else (pose_g[p] as Transform3D) * (pose_local[b] as Transform3D)
	# ---- 点云：旧角色各部件按姿态蒙皮
	var cloud_p := PackedVector3Array()
	var cloud_b := PackedInt32Array()
	var cloud_w := PackedFloat32Array()
	for nm in PROXY:
		var mi := sk.get_node_or_null(nm) as MeshInstance3D
		if mi == null:
			continue
		var skin: Skin = mi.skin
		var bmap := PackedInt32Array()
		for bi in skin.get_bind_count():
			var bn := skin.get_bind_name(bi)
			bmap.append(sk.find_bone(bn) if bn != "" else skin.get_bind_bone(bi))
		var a: Array = mi.mesh.surface_get_arrays(0)
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := bo.size() / pv.size()
		for i in pv.size():
			var acc := Vector3.ZERO
			for c in per:
				var w := we[i * per + c]
				if w <= 0.0:
					continue
				var bi := bo[i * per + c]
				var gb: int = bmap[bi]
				acc += w * ((pose_g[gb] as Transform3D) * skin.get_bind_pose(bi) * pv[i])
			cloud_p.append(acc)
			# 记 4 根骨骼（骨架编号）
			var pairs: Array = []
			for c in per:
				pairs.append([we[i * per + c], bmap[bo[i * per + c]]])
			pairs.sort_custom(func(x, y): return x[0] > y[0])
			for c in 4:
				cloud_b.append(int(pairs[c][1]) if c < pairs.size() else 0)
				cloud_w.append(float(pairs[c][0]) if c < pairs.size() else 0.0)
	print(g, " cloud ", cloud_p.size())
	# 网格哈希
	var grid: Dictionary = {}
	for i in cloud_p.size():
		var key := Vector3i((cloud_p[i] / CELL).floor())
		if not grid.has(key):
			grid[key] = PackedInt32Array()
		var arr: PackedInt32Array = grid[key]
		arr.append(i)
		grid[key] = arr
	# ---- 每个新顶点：最近 6 个点云顶点的权重
	var W: Array = []   # 每顶点 Dictionary bone->w
	W.resize(vs.size())
	for i in vs.size():
		var v := vs[i]
		var c0 := Vector3i((v / CELL).floor())
		var cand: Array = []
		var r := 1
		while cand.size() < 6 and r < 12:
			cand.clear()
			for dx in range(-r, r + 1):
				for dy in range(-r, r + 1):
					for dz in range(-r, r + 1):
						var key := c0 + Vector3i(dx, dy, dz)
						if grid.has(key):
							for ci in (grid[key] as PackedInt32Array):
								cand.append([cloud_p[ci].distance_squared_to(v), ci])
			r += 1
		cand.sort_custom(func(x, y): return x[0] < y[0])
		var d: Dictionary = {}
		var n := mini(6, cand.size())
		for c in n:
			var ci: int = cand[c][1]
			var wd := 1.0 / (sqrt(float(cand[c][0])) + 0.01)
			for t in 4:
				var bw := cloud_w[ci * 4 + t]
				if bw > 0.0:
					var bb := cloud_b[ci * 4 + t]
					d[bb] = float(d.get(bb, 0.0)) + bw * wd
		W[i] = d
	# ---- 邻接平滑（焊接同位顶点，免得 UV 缝两侧权重不同裂开）
	var weld: Dictionary = {}
	var rep := PackedInt32Array()
	rep.resize(vs.size())
	for i in vs.size():
		var key := Vector3i((vs[i] * 10000.0).round())
		if not weld.has(key):
			weld[key] = i
		rep[i] = weld[key]
	var adj: Dictionary = {}
	for t in idx.size() / 3:
		for e in 3:
			var a0 := rep[idx[t * 3 + e]]
			var a1 := rep[idx[t * 3 + (e + 1) % 3]]
			if not adj.has(a0):
				adj[a0] = {}
			if not adj.has(a1):
				adj[a1] = {}
			(adj[a0] as Dictionary)[a1] = true
			(adj[a1] as Dictionary)[a0] = true
	for i in vs.size():
		W[i] = _norm(W[i])
	for it in 2:
		var nw: Array = W.duplicate()
		for i in vs.size():
			if rep[i] != i:
				continue
			var acc: Dictionary = (W[i] as Dictionary).duplicate()
			var nbs: Dictionary = adj.get(i, {})
			for j2 in nbs:
				for bb in (W[j2] as Dictionary):
					acc[bb] = float(acc.get(bb, 0.0)) + float((W[j2] as Dictionary)[bb]) * 0.5
			nw[i] = _norm(acc)
		W = nw
	# 腰间佩剑（深色剑鞘斜挎在身前右侧）：先取深色顶点拟合出剑的轴线，轴线半径 4 cm 内的顶点整段跟骨盆走
	if g == "m" and timg != null:
		var pb := sk.find_bone("pelvis")
		var dark: Array = []
		for i in vs.size():
			var v := vs[i]
			if v.y < 0.4 or v.y > 1.25 or v.z < -0.03 or absf(v.x) < 0.05:
				continue
			var uv := uvs[i]
			var c := timg.get_pixel(clampi(int(fposmod(uv.x, 1.0) * timg.get_width()), 0, timg.get_width() - 1), clampi(int(fposmod(uv.y, 1.0) * timg.get_height()), 0, timg.get_height() - 1))
			if c.v < 0.16:
				dark.append(v)
		if dark.size() > 30:
			var cen := Vector3.ZERO
			for v in dark:
				cen += v
			cen /= float(dark.size())
			# 主方向：幂迭代
			var dirv := Vector3(0.3, -1.0, 0.0).normalized()
			for it in 20:
				var acc := Vector3.ZERO
				for v in dark:
					var d0: Vector3 = v - cen
					acc += d0 * d0.dot(dirv)
				dirv = acc.normalized()
			var t0 := INF
			var t1 := -INF
			for v in dark:
				var t: float = (v - cen).dot(dirv)
				t0 = minf(t0, t)
				t1 = maxf(t1, t)
			var n_sw := 0
			for i in vs.size():
				var d1 := vs[i] - cen
				var t := clampf(d1.dot(dirv), t0 - 0.03, t1 + 0.03)
				if d1.distance_to(dirv * t) < 0.05 and not skin_v[i]:
					var uv2 := uvs[i]
					var c2 := timg.get_pixel(clampi(int(fposmod(uv2.x, 1.0) * timg.get_width()), 0, timg.get_width() - 1), clampi(int(fposmod(uv2.y, 1.0) * timg.get_height()), 0, timg.get_height() - 1))
					if c2.v > 0.35:
						continue
					W[rep[i]] = {pb: 1.0}
					n_sw += 1
			print(g, " sword axis ", cen, " dir ", dirv, " len ", t1 - t0, " verts ", n_sw)
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i in vs.size():
		var d: Dictionary = W[rep[i]]
		var pairs: Array = []
		for bb in d:
			pairs.append([float(d[bb]), int(bb)])
		pairs.sort_custom(func(x, y): return x[0] > y[0])
		var tot := 0.0
		for c in mini(4, pairs.size()):
			tot += float(pairs[c][0])
		for c in 4:
			if c < pairs.size():
				bones.append(int(pairs[c][1]))
				weights.append(float(pairs[c][0]) / maxf(1e-6, tot))
			else:
				bones.append(0)
				weights.append(0.0)
	# ---- 网格 + 皮肤（绑定 = 姿态全局逆）
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uvs
	if tg.size() == vs.size() * 4:
		arr[Mesh.ARRAY_TANGENT] = tg
	# 顶点色 R = 头颈权重（着色器据此不给头发换色）
	var cols := PackedColorArray()
	# 顶点色 G = 发丝（深色低饱和、膝以上、不在佩剑轴线上）：长老银发用
	var sword_v: Dictionary = {}
	for i in vs.size():
		var d0: Dictionary = W[rep[i]]
		if d0.size() == 1 and d0.has(sk.find_bone("pelvis")) and g == "m":
			sword_v[i] = true
	var hb := sk.find_bone("Head")
	var nkb := sk.find_bone("neck_01")
	for i in vs.size():
		var hw := 0.0
		for c in 4:
			if bones[i * 4 + c] == hb or bones[i * 4 + c] == nkb:
				hw += weights[i * 4 + c]
		var hairf := 0.0
		if timg != null and vs[i].y > 0.6 and not sword_v.has(i):
			var uv3 := uvs[i]
			var c3 := timg.get_pixel(clampi(int(fposmod(uv3.x, 1.0) * timg.get_width()), 0, timg.get_width() - 1), clampi(int(fposmod(uv3.y, 1.0) * timg.get_height()), 0, timg.get_height() - 1))
			if c3.v < 0.3 and c3.s < 0.5:
				hairf = 1.0
		cols.append(Color(hw, hairf, 0.0, 1.0))
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var skin := Skin.new()
	for b in nb:
		skin.add_named_bind(sk.get_bone_name(b), (pose_g[b] as Transform3D).affine_inverse())
	# 贴图另存，材质用 mint_robe.gdshader
	var tex: Texture2D = (mat as BaseMaterial3D).albedo_texture if mat is BaseMaterial3D else null
	var ntex: Texture2D = (mat as BaseMaterial3D).normal_texture if mat is BaseMaterial3D else null
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "tex"))
	var tex_path := OUT + "tex/mint_%s.png" % g
	if tex != null:
		tex.get_image().save_png(ProjectSettings.globalize_path(tex_path))
	if ntex != null:
		ntex.get_image().save_png(ProjectSettings.globalize_path(OUT + "tex/mint_%s_nor.png" % g))
	ResourceSaver.save(mesh, OUT + "mint_%s_mesh.res" % g, ResourceSaver.FLAG_COMPRESS)
	ResourceSaver.save(skin, OUT + "mint_%s_skin.res" % g)
	print(g, " saved mesh/skin/tex")
	var hue := _accent_hue(tex)
	print(g, " accent hue ", hue)
	if not ResourceLoader.exists(tex_path):
		print(g, " textures not imported yet: run --import and this tool again")
		ch.free()
		return
	for nm in PROXY + ["Eyes", "Eyebrows"]:
		var old := sk.get_node_or_null(nm)
		if old != null:
			sk.remove_child(old)
			old.free()
	var mi := MeshInstance3D.new()
	mi.name = "Robe"
	mi.mesh = load(OUT + "mint_%s_mesh.res" % g)
	mi.skin = load(OUT + "mint_%s_skin.res" % g)
	var sm := ShaderMaterial.new()
	sm.shader = load(OUT + "mint_robe.gdshader")
	sm.set_shader_parameter("albedo_tex", load(tex_path))
	var nor_path := OUT + "tex/mint_%s_nor.png" % g
	if ResourceLoader.exists(nor_path):
		sm.set_shader_parameter("normal_tex", load(nor_path))
		sm.set_shader_parameter("use_normal", true)
	sm.set_shader_parameter("accent_hue", hue)
	mi.material_override = sm
	sk.add_child(mi)
	mi.owner = ch
	mi.skeleton = NodePath("..")
	ch.set_meta("hd", true)
	var ps := PackedScene.new()
	ps.pack(ch)
	ResourceSaver.save(ps, OUT + "disciple_%s_hd.scn" % g)
	print(g, " saved scene")
	ch.free()


## 原贴图里滚边的主色相：饱和像素里，排除肤色（色相 0~0.12）后最多的色相
func _accent_hue(tex: Texture2D) -> float:
	if tex == null:
		return 0.57
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	var hist := PackedFloat32Array()
	hist.resize(36)
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var c := img.get_pixel(x, y)
			if c.s > 0.25 and c.v > 0.25 and (c.h > 0.14 and c.h < 0.95):
				hist[int(c.h * 36.0) % 36] += c.s
	var best := 0
	for i in 36:
		if hist[i] > hist[best]:
			best = i
	return (float(best) + 0.5) / 36.0


## 按体型标记改骨骼静止位置（只改位置不改朝向，动作的局部旋转照常适用）
func _refit(sk: Skeleton3D, g: String, rest_g: Array, vs: PackedVector3Array, skin_v: PackedByteArray) -> void:
	var f: Dictionary = FIT[g]
	var nb := sk.get_bone_count()
	var pel: float = (rest_g[sk.find_bone("pelvis")] as Transform3D).origin.y
	var sh0: float = (rest_g[sk.find_bone("upperarm_l")] as Transform3D).origin.y
	var nk0: float = (rest_g[sk.find_bone("neck_01")] as Transform3D).origin.y
	var hd0: float = (rest_g[sk.find_bone("Head")] as Transform3D).origin.y
	var newp: Array = []
	for b in nb:
		newp.append((rest_g[b] as Transform3D).origin)
	var torso := ["spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"]
	for nm in torso:
		var b := sk.find_bone(nm)
		var o: Vector3 = newp[b]
		o.y = pel + (o.y - pel) * (float(f["sh_y"]) - pel) / (sh0 - pel)
		newp[b] = o
	var nkb := sk.find_bone("neck_01")
	newp[nkb] = Vector3((newp[nkb] as Vector3).x, float(f["neck"]), (newp[nkb] as Vector3).z)
	var hdb := sk.find_bone("Head")
	var dh := float(f["head"]) - hd0
	newp[hdb] = (newp[hdb] as Vector3) + Vector3(0, dh, 0)
	# 头以下的子骨骼（若有）跟着头平移
	for side in ["l", "r"]:
		var s := 1.0 if side == "l" else -1.0
		var ua := sk.find_bone("upperarm_" + side)
		var sh := Vector3(float(f["sh_x"]) * s, float(f["sh_y"]), (newp[ua] as Vector3).z)
		# 手腕目标长度：肩到新模型的手
		var tip := Vector3.ZERO
		var cnt := 0
		var best := 0.0
		for i in vs.size():
			if skin_v[i] and vs[i].x * s > best:
				best = vs[i].x * s
		for i in vs.size():
			if skin_v[i] and vs[i].x * s > best - 0.12:
				tip += vs[i]
				cnt += 1
		tip /= maxf(1.0, cnt)
		var arm0 := ((rest_g[sk.find_bone("hand_" + side)] as Transform3D).origin - (rest_g[ua] as Transform3D).origin).length()
		var arm1 := (Vector3(tip.x, tip.y, sh.z) - sh).length() - 0.06   # 手掌中心比手腕远一点
		var k := clampf(arm1 / arm0, 0.8, 1.25)
		var off := sh - (newp[ua] as Vector3)
		# 上臂及其所有子骨骼：先平移到新肩位，再以肩为中心按臂长缩放
		for b in nb:
			if _is_desc(sk, b, ua):
				var o: Vector3 = (newp[b] as Vector3) + off
				newp[b] = sh + (o - sh) * k
		var cl := sk.find_bone("clavicle_" + side)
		print(g, " fit ", side, " arm k ", k, " shoulder ", sh)
	# 写回：保持全局朝向，算局部静止
	var newg: Array = []
	newg.resize(nb)
	for b in nb:
		newg[b] = Transform3D((rest_g[b] as Transform3D).basis, newp[b])
	for b in nb:
		var par := sk.get_bone_parent(b)
		var loc: Transform3D = newg[b] if par < 0 else (newg[par] as Transform3D).affine_inverse() * (newg[b] as Transform3D)
		sk.set_bone_rest(b, loc)
		rest_g[b] = newg[b]


func _is_desc(sk: Skeleton3D, b: int, anc: int) -> bool:
	var x := b
	while x >= 0:
		if x == anc:
			return true
		x = sk.get_bone_parent(x)
	return false


func _norm(d: Dictionary) -> Dictionary:
	var t := 0.0
	for b in d:
		t += float(d[b])
	var o: Dictionary = {}
	if t <= 0.0:
		return o
	for b in d:
		var w := float(d[b]) / t
		if w > 0.02:
			o[b] = w
	return o
