extends SceneTree
## R3 角色烘焙工具（离线跑一次，输出进 res://models/chars/）：
##   godot --headless --path . -s tools/chars/build_chars.gd
## 输入：Quaternius Universal Base Characters（CC0）男 / 女身体 + 发型，UAL1 / UAL2（CC0）动作。
## 做法：
##   1. 身体只留头、颈、手（袍子盖住的部分删掉，免得穿模）。
##   2. 自建古装道袍：交领上衣、宽袖、长裙摆、腰带，按骨架静止姿态放样生成，
##      权重取最近身体顶点的权重（袖、衣身），裙摆按高度在骨盆与两腿之间渐变。
##      顶点色作分区遮罩：R 袍身、G 领口与袖口滚边、B 腰带；颜色由实例参数决定（外门 / 内门 / 真传）。
##   3. 布鞋：脚部三角形另作一面，用深色布料。
##   4. 动作：挑出要用的片段合成一个 AnimationLibrary；另做一个盘腿打坐（自制姿态）。
## 输出：disciple_m.scn / disciple_f.scn（Skeleton3D + 网格），anims.res（AnimationLibrary）。

const Q := "/workspace/work/assets/quat/x/"
const BODY_DIR := Q + "ubc/Universal Base Characters[Standard]/Base Characters/Godot - UE/"
const HAIR_DIR := Q + "ubc/Universal Base Characters[Standard]/Hairstyles/Rigged to Head Bone/glTF (Godot -Unreal)/"
const UAL1 := "/workspace/work/assets/quat/UAL1_Standard.glb"
const UAL2 := Q + "ual2/Universal Animation Library 2 [Standard]/Unreal-Godot/UAL2_Standard.glb"
const OUT := "res://models/chars/"

const CLIPS1 := ["Idle_Loop", "Walk_Loop", "Walk_Formal_Loop", "Jog_Fwd_Loop", "Sitting_Idle_Loop", "Spell_Simple_Idle_Loop",
	"Spell_Simple_Shoot", "Sword_Idle", "Sword_Attack", "Fixing_Kneeling", "Idle_Talking_Loop", "Crouch_Idle_Loop", "Interact", "PickUp_Table"]
const CLIPS2 := ["Farm_Harvest", "Farm_Watering", "Farm_PlantSeed", "TreeChopping_Loop", "Idle_FoldArms_Loop", "Sword_Regular_Combo",
	"Sword_Regular_A", "Sword_Regular_B", "Yes", "Walk_Carry_Loop", "Idle_Lantern_Loop"]

const KEEP_BONES := ["Head", "neck_01"]
const SEG := 28

var sk: Skeleton3D
var body_pos: PackedVector3Array
var body_bones: PackedInt32Array
var body_w: PackedFloat32Array


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var lib := build_anims()
	ResourceSaver.save(lib, OUT + "anims.res", ResourceSaver.FLAG_COMPRESS)
	print("ANIMS ", lib.get_animation_list().size())
	for g in ["m", "f"]:
		build_char(g)
	print("BUILD_CHARS_DONE")
	quit()


func load_gltf(path: String) -> Node:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		push_error("gltf fail " + path)
		return null
	return doc.generate_scene(st)


func dominant(bones: PackedInt32Array, w: PackedFloat32Array, i: int) -> int:
	var best := -1
	var bw := -1.0
	for k in 4:
		if w[i * 4 + k] > bw:
			bw = w[i * 4 + k]
			best = bones[i * 4 + k]
	return best


func bone_name(idx: int, skin: Skin) -> String:
	# 网格里的骨架索引是 skin bind 序号
	return String(skin.get_bind_name(idx)) if skin.get_bind_name(idx) != &"" else sk.get_bone_name(skin.get_bind_bone(idx))


func build_char(g: String) -> void:
	var file := "Superhero_Male_FullBody.gltf" if g == "m" else "Superhero_Female_FullBody.gltf"
	var root: Node = load_gltf(BODY_DIR + file)
	sk = root.find_children("*", "Skeleton3D", true, false)[0]
	var body_mi: MeshInstance3D = null
	var extra: Array = []
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh.get_aabb().size.y > 1.0:
			body_mi = mi
		else:
			extra.append(mi)
	var skin: Skin = body_mi.skin
	var arr: Array = body_mi.mesh.surface_get_arrays(0)
	body_pos = arr[Mesh.ARRAY_VERTEX]
	body_bones = arr[Mesh.ARRAY_BONES]
	body_w = arr[Mesh.ARRAY_WEIGHTS]
	# skin 序号 -> 骨架名
	var names: Array = []
	for i in skin.get_bind_count():
		names.append(bone_name(i, skin))
	# 1. 身体：头、颈、手、脚（脚另一面）
	var keep_head := {}
	var keep_foot := {}
	for i in names.size():
		var n: String = names[i]
		if n in KEEP_BONES:
			keep_head[i] = true
		if n.begins_with("hand_") or n.contains("index_") or n.contains("middle_") or n.contains("pinky_") or n.contains("ring_") or n.contains("thumb_"):
			keep_head[i] = true
		if n.begins_with("foot_") or n.begins_with("ball_"):
			keep_foot[i] = true
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var head_idx := PackedInt32Array()
	var foot_idx := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var a := idx[t]
		var b := idx[t + 1]
		var c := idx[t + 2]
		var da := dominant(body_bones, body_w, a)
		var db := dominant(body_bones, body_w, b)
		var dc := dominant(body_bones, body_w, c)
		if keep_head.has(da) and keep_head.has(db) and keep_head.has(dc):
			# 颈部只留领口以上
			var ny := sk.get_bone_global_rest(sk.find_bone("neck_01")).origin.y - 0.05
			if body_pos[a].y > ny or body_pos[b].y > ny or body_pos[c].y > ny or absf(body_pos[a].x) > 0.5:
				head_idx.append_array([a, b, c])
		elif keep_foot.has(da) and keep_foot.has(db) and keep_foot.has(dc):
			foot_idx.append_array([a, b, c])
	var body := ArrayMesh.new()
	for ci in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
		arr[ci] = null
	var a1 := arr.duplicate()
	a1[Mesh.ARRAY_INDEX] = head_idx
	body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a1, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS * 0)
	var a2 := arr.duplicate()
	a2[Mesh.ARRAY_INDEX] = foot_idx
	body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
	body.surface_set_material(0, skin_mat(g))
	body.surface_set_material(1, load("res://models/chars/mat_shoe.tres"))
	body_mi.mesh = body
	body_mi.name = "Body"
	# 2. 道袍
	var robe_mi := MeshInstance3D.new()
	robe_mi.name = "Robe"
	robe_mi.mesh = build_robe(g, names, skin)
	robe_mi.skin = skin
	sk.add_child(robe_mi)
	robe_mi.skeleton = robe_mi.get_path_to(sk)
	# 3. 发型、眉、眼
	var hair_file := "Hair_Buns.gltf" if g == "f" else "Hair_Long.gltf"
	var hroot: Node = load_gltf(HAIR_DIR + hair_file)
	for hm in hroot.find_children("*", "MeshInstance3D", true, false):
		var src := hm as MeshInstance3D
		var nm := MeshInstance3D.new()
		nm.name = "Hair"
		nm.mesh = src.mesh
		nm.skin = src.skin
		for s in nm.mesh.get_surface_count():
			nm.mesh.surface_set_material(s, load("res://models/chars/mat_hair.tres"))
		sk.add_child(nm)
		nm.skeleton = nm.get_path_to(sk)
		break
	for e in extra:
		var mi := e as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var nmn := String(mi.name).to_lower()
			if nmn.contains("eye") and not nmn.contains("brow"):
				mi.mesh.surface_set_material(s, load("res://models/chars/mat_eye.tres"))
			else:
				mi.mesh.surface_set_material(s, load("res://models/chars/mat_hair.tres"))
	# 去掉 glTF 自带的 AnimationPlayer
	for ap in root.find_children("*", "AnimationPlayer", true, false):
		ap.get_parent().remove_child(ap)
		ap.free()
	preload("res://tools/chars/finish_chars.gd").apply(sk, g == "f")
	_own(root, root)
	var ps := PackedScene.new()
	ps.pack(root)
	print("SAVE ", g, " ", ResourceSaver.save(ps, OUT + "disciple_%s.scn" % g, ResourceSaver.FLAG_COMPRESS))
	root.free()
	hroot.free()


func _own(n: Node, owner: Node) -> void:
	for c in n.get_children():
		c.owner = owner
		_own(c, owner)


func skin_mat(g: String) -> Material:
	return load("res://models/chars/mat_skin_%s.tres" % g)


## 最近身体顶点的骨架权重（只在给定骨架集合里的身体顶点中找）
func nearest_w(p: Vector3, allow: Dictionary) -> Array:
	var best := -1
	var bd := 1e9
	for i in body_pos.size():
		if not allow.is_empty() and not allow.has(dominant(body_bones, body_w, i)):
			continue
		var d := body_pos[i].distance_squared_to(p)
		if d < bd:
			bd = d
			best = i
	var bs: Array = []
	var ws: Array = []
	for k in 4:
		bs.append(body_bones[best * 4 + k])
		ws.append(body_w[best * 4 + k])
	return [bs, ws]


func bind_of(names: Array, n: String) -> int:
	return names.find(n)


## 身体截面（某高度上躯干的半宽、前后范围），用来定衣身尺寸
func torso_section(y: float) -> Array:
	var x0 := 1e9
	var x1 := -1e9
	var z0 := 1e9
	var z1 := -1e9
	for p in body_pos:
		if absf(p.y - y) < 0.02 and absf(p.x) < 0.24:
			x0 = minf(x0, p.x)
			x1 = maxf(x1, p.x)
			z0 = minf(z0, p.z)
			z1 = maxf(z1, p.z)
	if x0 > x1:
		return [0.15, 0.1, 0.0]
	return [maxf(absf(x0), absf(x1)), (z1 - z0) * 0.5, (z1 + z0) * 0.5]


func build_robe(g: String, names: Array, skin: Skin) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pelvis := bind_of(names, "pelvis")
	var sp1 := bind_of(names, "spine_01")
	var thl := bind_of(names, "thigh_l")
	var thr := bind_of(names, "thigh_r")
	var cal := bind_of(names, "calf_l")
	var car := bind_of(names, "calf_r")
	var torso_allow := {}
	for n in ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "clavicle_l", "clavicle_r"]:
		torso_allow[bind_of(names, n)] = true
	var arm_allow := {}
	for n in ["clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "spine_03"]:
		arm_allow[bind_of(names, n)] = true
	var fem := g == "f"
	# ---------- 衣身 + 裙摆：一组环，从领口到下摆 ----------
	var rings: Array = []   # 每环：[y, rx, rz, cz]
	var y_neck := sk.get_bone_global_rest(sk.find_bone("neck_01")).origin.y - 0.02
	var y_waist := sk.get_bone_global_rest(sk.find_bone("pelvis")).origin.y + 0.07
	print("robe ", g, " neck ", y_neck, " waist ", y_waist)
	var y := y_neck
	while y > y_waist - 0.001:
		var s: Array = torso_section(y)
		var rx: float = float(s[0]) + 0.025
		var rz: float = float(s[1]) + 0.03
		if y > y_neck - 0.06:
			# 领口收窄
			var k := (y - (y_neck - 0.06)) / 0.06
			rx = lerpf(rx, 0.075, k)
			rz = lerpf(rz, 0.065, k)
		rings.append([y, rx, rz, float(s[2])])
		y -= 0.035
	var wr: Array = rings[rings.size() - 1]
	var hem_y := 0.06
	var hem_rx := 0.30 if not fem else 0.28
	var hem_rz := 0.27 if not fem else 0.25
	var n_sk := 16
	for i in range(1, n_sk + 1):
		var t := float(i) / float(n_sk)
		var e := t * t * 0.35 + t * 0.65
		rings.append([lerpf(y_waist, hem_y, t), lerpf(float(wr[1]), hem_rx, e), lerpf(float(wr[2]), hem_rz, e), lerpf(float(wr[3]), 0.0, t)])
	var verts: Array = []   # 每环 SEG+1 个点
	for ri in rings.size():
		var r: Array = rings[ri]
		var row: Array = []
		for j in SEG + 1:
			var a := TAU * float(j) / float(SEG)
			var p := Vector3(sin(a) * float(r[1]), float(r[0]), float(r[3]) + cos(a) * float(r[2]))
			row.append(p)
		verts.append(row)
	var vtx_id := 0
	var base := 0
	for ri in rings.size():
		var r: Array = rings[ri]
		var ry: float = float(r[0])
		for j in SEG + 1:
			var p: Vector3 = verts[ri][j]
			# 法线：用相邻点估
			var pr: Vector3 = verts[ri][(j + 1) % (SEG + 1)]
			var pd: Vector3 = verts[mini(ri + 1, rings.size() - 1)][j]
			var pu: Vector3 = verts[maxi(ri - 1, 0)][j]
			var nrm := (pr - p).cross(pu - pd).normalized()
			if nrm.dot(Vector3(p.x, 0, p.z - float(r[3]))) < 0.0:
				nrm = -nrm
			# 遮罩：交领（右片：左片压右片，前面一条斜带）、腰带、下摆滚边
			var fr := clampf((p.z - float(r[3])) / maxf(float(r[2]), 0.01) * 2.0 + 0.5, 0.0, 1.0)
			var mask := Color(1, 0, 0, fr if ry > y_waist - 0.1 else 0.0)
			if ry < hem_y + 0.06:
				mask = Color(0, 1, 0, 0)
			st.set_uv2(Vector2(p.x, (ry - y_waist) / (y_neck - y_waist)))
			# 权重
			var bw: Array
			if ry >= y_waist + 0.04:
				bw = nearest_w(p * Vector3(0.9, 1, 0.9) + Vector3(0, 0, float(r[3]) * 0.1), torso_allow)
			else:
				var t2 := clampf((y_waist + 0.04 - ry) / (y_waist - 0.25), 0.0, 1.0)
				var leg := clampf(t2 * 0.8, 0.0, 0.6)
				var side := clampf(0.5 + 0.5 * p.x / 0.26, 0.0, 1.0)
				var knee := clampf((0.6 - ry) / 0.35, 0.0, 0.6)
				var dom_calf := cal if side >= 0.5 else car
				var wl := leg * side
				var wrr := leg * (1.0 - side)
				var wc := (wl if side >= 0.5 else wrr) * knee
				if side >= 0.5:
					wl -= wc
				else:
					wrr -= wc
				var wp := 1.0 - leg
				bw = [[pelvis, thl, thr, dom_calf], [wp, wl, wrr, wc]]
			st.set_bones(PackedInt32Array(bw[0]))
			st.set_weights(PackedFloat32Array(bw[1]))
			st.set_color(mask)
			st.set_normal(nrm)
			st.set_uv(Vector2(float(j) / float(SEG) * 3.0, (1.6 - ry) * 3.0))
			st.add_vertex(p)
	var cols := SEG + 1
	for ri in rings.size() - 1:
		for j in SEG:
			var a := base + ri * cols + j
			var b := a + 1
			var c := a + cols
			var d := c + 1
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	base += rings.size() * cols
	# 下摆内侧（双面：把最后一环往里收一圈封口的内裙）
	# ---------- 宽袖 ----------
	for sv in [1.0, -1.0]:
		var s: float = sv
		var suf := "_l" if s > 0 else "_r"
		var ua := sk.get_bone_global_rest(sk.find_bone("upperarm" + suf)).origin
		var la := sk.get_bone_global_rest(sk.find_bone("lowerarm" + suf)).origin
		var ha := sk.get_bone_global_rest(sk.find_bone("hand" + suf)).origin
		var x0 := ua.x + s * 0.01
		var x1 := ha.x - s * 0.02
		var n_r := 14
		var srings: Array = []
		for i in n_r + 1:
			var t := float(i) / float(n_r)
			var x := lerpf(x0, x1, t)
			var c := ua.lerp(ha, t)
			# 上臂贴身，过肘后袖口向下垂出宽袖
			var r0 := lerpf(0.066, 0.06, clampf(t * 2.0, 0.0, 1.0))
			var drop := smoothstep(0.35, 1.0, t) * (0.20 if not fem else 0.18)
			srings.append([x, c.y, c.z, r0, drop])
		var sbase := base
		for i in srings.size():
			var r: Array = srings[i]
			for j in SEG + 1:
				var a := TAU * float(j) / float(SEG)
				var cy := cos(a)
				var sz := sin(a)
				var rad: float = float(r[3])
				var py: float = float(r[1]) + cy * rad
				if cy < 0.0:
					py += cy * float(r[4])
				var p := Vector3(float(r[0]), py, float(r[2]) + sz * (rad + float(r[4]) * 0.25 * maxf(0.0, -cy)))
				var nrm := Vector3(0, cy, sz).normalized()
				var mask := Color(1, 0, 0, 0)
				if i >= srings.size() - 2:
					mask = Color(0, 1, 0, 0)
				st.set_uv2(Vector2(0, -5))
				var bw: Array = nearest_w(Vector3(p.x, float(r[1]) + cy * rad * 0.6, float(r[2]) + sz * rad * 0.6), arm_allow)
				st.set_bones(PackedInt32Array(bw[0]))
				st.set_weights(PackedFloat32Array(bw[1]))
				st.set_color(mask)
				st.set_normal(nrm)
				st.set_uv(Vector2(float(j) / float(SEG) * 2.0, float(i) / float(n_r) * 2.0))
				st.add_vertex(p)
		for i in srings.size() - 1:
			for j in SEG:
				var a := sbase + i * cols + j
				var b := a + 1
				var c := a + cols
				var d := c + 1
				if s > 0:
					st.add_index(a); st.add_index(c); st.add_index(b)
					st.add_index(b); st.add_index(c); st.add_index(d)
				else:
					st.add_index(a); st.add_index(b); st.add_index(c)
					st.add_index(b); st.add_index(d); st.add_index(c)
		base += srings.size() * cols
	var mesh := st.commit()
	mesh.surface_set_material(0, load("res://models/chars/mat_robe.tres"))
	return mesh


# ---------------- 动作 ----------------
func build_anims() -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	for pair in [[UAL1, CLIPS1], [UAL2, CLIPS2]]:
		var root: Node = load_gltf(pair[0])
		var ap: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0]
		var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
		var skel_path := String(ap.get_node(ap.root_node).get_path_to(skel))
		for clip in pair[1]:
			if not ap.has_animation(clip):
				print("MISSING ", clip)
				continue
			var a: Animation = ap.get_animation(clip).duplicate(true)
			for t in a.get_track_count():
				var p := String(a.track_get_path(t))
				var parts := p.split(":")
				if parts.size() == 2:
					a.track_set_path(t, NodePath("Armature/Skeleton3D:" + parts[1]))
			# 只保留骨架旋转 / 骨盆位置（根骨不动）
			for t in range(a.get_track_count() - 1, -1, -1):
				var bn := String(a.track_get_path(t)).get_slice(":", 1)
				var ty := a.track_get_type(t)
				if ty == Animation.TYPE_SCALE_3D or (ty == Animation.TYPE_POSITION_3D and bn != "pelvis") or bn.ends_with("_leaf_l") or bn.ends_with("_leaf_r"):
					a.remove_track(t)
			if true:
				a.loop_mode = Animation.LOOP_LINEAR
			lib.add_animation(clip, a)
		if pair[0] == UAL1:
			lib.add_animation("Meditate_Loop", make_meditate(ap, skel))
		root.free()
	return lib


## 盘腿打坐：取坐姿的上半身（手放腿上、轻微呼吸），腿改成盘起，骨盆落到地面。
func make_meditate(ap: AnimationPlayer, skel: Skeleton3D) -> Animation:
	var a: Animation = ap.get_animation("Sitting_Idle_Loop").duplicate(true)
	for t in a.get_track_count():
		var p := String(a.track_get_path(t))
		var parts := p.split(":")
		if parts.size() == 2:
			a.track_set_path(t, NodePath("Armature/Skeleton3D:" + parts[1]))
	# 先把骨架摆到坐姿第一帧
	for t in a.get_track_count():
		var bn := String(a.track_get_path(t)).get_slice(":", 1)
		var bi := skel.find_bone(bn)
		if bi < 0:
			continue
		if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			skel.set_bone_pose_rotation(bi, a.rotation_track_interpolate(t, 0.0))
		elif a.track_get_type(t) == Animation.TYPE_POSITION_3D:
			skel.set_bone_pose_position(bi, a.position_track_interpolate(t, 0.0))
	# 腿：大腿向前外侧水平展开，小腿向内交叉收回，脚掌朝上
	var want := {
		"thigh_l": Vector3(0.62, -0.08, 0.78), "calf_l": Vector3(-0.85, -0.05, 0.25), "foot_l": Vector3(-0.6, 0.15, -0.3),
		"thigh_r": Vector3(-0.62, -0.08, 0.78), "calf_r": Vector3(0.85, 0.02, 0.32), "foot_r": Vector3(0.6, 0.15, -0.3),
	}
	var child := {"thigh_l": "calf_l", "calf_l": "foot_l", "foot_l": "ball_l", "thigh_r": "calf_r", "calf_r": "foot_r", "foot_r": "ball_r"}
	var rots := {}
	for bn in ["thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]:
		var bi := skel.find_bone(bn)
		var ci := skel.find_bone(child[bn])
		var g := skel.get_bone_global_pose(bi)
		var gc := skel.get_bone_global_pose(ci)
		var cur_dir := (gc.origin - g.origin).normalized()
		var d: Vector3 = (want[bn] as Vector3).normalized()
		var q := Quaternion(cur_dir, d)
		var new_basis := Basis(q) * g.basis
		var parent_g := skel.get_bone_global_pose(skel.get_bone_parent(bi))
		var local := parent_g.basis.inverse() * new_basis
		var lq := local.get_rotation_quaternion()
		skel.set_bone_pose_rotation(bi, lq)
		rots[bn] = lq
	# 骨盆高度：让最低的腿骨贴地
	var pel := skel.find_bone("pelvis")
	var lowest := 1e9
	for bn in ["calf_l", "calf_r", "foot_l", "foot_r", "thigh_l", "thigh_r"]:
		lowest = minf(lowest, skel.get_bone_global_pose(skel.find_bone(bn)).origin.y)
	var drop := lowest - 0.07
	for t in range(a.get_track_count() - 1, -1, -1):
		var bn := String(a.track_get_path(t)).get_slice(":", 1)
		var ty := a.track_get_type(t)
		if ty == Animation.TYPE_SCALE_3D or (ty == Animation.TYPE_POSITION_3D and bn != "pelvis") or bn.ends_with("_leaf_l") or bn.ends_with("_leaf_r"):
			a.remove_track(t)
			continue
		if rots.has(bn) and ty == Animation.TYPE_ROTATION_3D:
			for k in range(a.track_get_key_count(t) - 1, 0, -1):
				a.track_remove_key(t, k)
			a.track_set_key_value(t, 0, rots[bn])
		elif bn == "pelvis" and ty == Animation.TYPE_POSITION_3D:
			var z0: float = (a.track_get_key_value(t, 0) as Vector3).z
			for k in a.track_get_key_count(t):
				var v: Vector3 = a.track_get_key_value(t, k)
				# 骨盆位置是父空间（root 骨）坐标；root 朝向使 y 为 -z？按全局下移换算
				# root 骨的局部 z 是世界高度：坐到地上，骨盆离地约 0.2，保留原片段的呼吸起伏
				a.track_set_key_value(t, k, Vector3(v.x, v.y, v.z - z0 + 0.2))
	a.loop_mode = Animation.LOOP_LINEAR
	return a


func _to_parent_space(skel: Skeleton3D, bi: int, world_delta: Vector3) -> Vector3:
	var par := skel.get_bone_parent(bi)
	if par < 0:
		return world_delta
	return skel.get_bone_global_pose(par).basis.inverse() * world_delta
