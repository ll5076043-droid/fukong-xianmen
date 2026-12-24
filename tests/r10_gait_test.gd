extends SceneTree
## R5 小跑 + 脚底接地：真实建筑搬迁触发的地面赶路，起步走、中段小跑、到前收回走；
## 支撑脚不打滑；坡地上 TwoBoneIK3D 把支撑脚放到真实地面高度；长老不跑。
## 不写 br.mode / 动画播放器，只用宗门结算与建筑操作。SHOTS=<dir> 时出连续截图。
const DT := 1.0 / 60.0
const BALL_H := 0.015 * DiscipleAnim.CH_SCALE
var fails := 0
var rt: GameRuntime
var sect: Node
var anim: DiscipleAnim
var camera: Camera3D
var shots_dir := OS.get_environment("SHOTS")
var lines: Array = []

func _init() -> void:
	call_deferred("run")

func check(value: bool, label: String, detail := "") -> bool:
	if not value:
		fails += 1
	print("PASS " if value else "FAIL ", label, " ", detail)
	return value

func finish() -> void:
	if not shots_dir.is_empty():
		var f := FileAccess.open(shots_dir + "/trace.csv", FileAccess.WRITE)
		f.store_line("frame,clip,speed,scale,stance_slip,foot_err,off_l,off_r")
		for l in lines:
			f.store_line(l)
		f.close()
	if fails == 0:
		print("R10_GAIT_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)

## 修饰器（IK）的结果只在 skeleton_updated 那一刻是最终姿势，之后骨架会还原成动画姿势；
## 所以在这个信号里记下蒙皮实际用到的脚位
var final_pose := {}

func watch(sk: Skeleton3D) -> void:
	if sk.skeleton_updated.is_connected(_on_skel.bind(sk)):
		return
	sk.skeleton_updated.connect(_on_skel.bind(sk))

func _on_skel(sk: Skeleton3D) -> void:
	final_pose[sk.get_instance_id()] = {
		"l": sk.global_transform * sk.get_bone_global_pose(sk.find_bone("ball_l")).origin,
		"r": sk.global_transform * sk.get_bone_global_pose(sk.find_bone("ball_r")).origin,
		"ly": sk.get_bone_global_pose(sk.find_bone("ball_l")).origin.y,
		"ry": sk.get_bone_global_pose(sk.find_bone("ball_r")).origin.y}

func raw_ball(sk: Skeleton3D, side: String) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("ball_" + side)).origin

func ball(sk: Skeleton3D, side: String) -> Vector3:
	watch(sk)
	var fp: Dictionary = final_pose.get(sk.get_instance_id(), {})
	if fp.is_empty():
		return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("ball_" + side)).origin
	return fp[side]

func snap(name: String, ch: Node3D) -> void:
	for cl in root.find_children("*", "CanvasLayer", true, false):
		(cl as CanvasLayer).visible = false
	camera.global_position = ch.global_position + ch.global_transform.basis.x.normalized() * 2.6 + Vector3(0, 0.7, 0)
	camera.look_at(ch.global_position + Vector3.UP * 0.4)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [shots_dir, name])

## 机制单测：独立角色站在一级 0.12 的台阶边，左脚在台阶上、右脚在下面
func step_unit() -> void:
	var ch := DiscipleAnim.instantiate_character(0)
	root.add_child(ch)
	ch.scale = Vector3.ONE * DiscipleAnim.CH_SCALE
	var sk: Skeleton3D = ch.get_node("Armature/Skeleton3D")
	var ap := AnimationPlayer.new()
	ch.add_child(ap)
	ap.add_animation_library("", load("res://models/chars/anims.res"))
	ap.play("Idle_Loop")
	var fg := FootGround.attach(sk, func(x: float, _z: float) -> float: return 0.12 if x > 0.0 else 0.0)
	var flat_l := Vector3.ZERO
	var flat_r := Vector3.ZERO
	for i in 6:
		await process_frame
	flat_l = ball(sk, "l")
	flat_r = ball(sk, "r")
	fg.want = true
	for i in 40:
		await process_frame
	var l := ball(sk, "l")
	var r := ball(sk, "r")
	if false: print("DBGU w=", fg.weight, " off=", fg.last_off, " ik_inf=", fg.ik.influence, " tgt=", fg.targets[0].global_position, " flat_l=", flat_l, " l=", l, " ikcount=", fg.ik.get_setting_count(), " root=", fg.ik.get_root_bone(0), fg.ik.get_middle_bone(0), fg.ik.get_end_bone(0))
	var up_side := l if flat_l.x > 0.0 else r
	var up_flat := flat_l if flat_l.x > 0.0 else flat_r
	var low_side := r if flat_l.x > 0.0 else l
	var low_flat := flat_r if flat_l.x > 0.0 else flat_l
	check(absf(up_side.y - up_flat.y - 0.12) < 0.025 and absf(low_side.y - low_flat.y) < 0.025, "IK lifts the foot onto a 0.12 step, other foot stays", "up +%.3f low %+.3f" % [up_side.y - up_flat.y, low_side.y - low_flat.y])
	fg.ground = func(x: float, _z: float) -> float: return -0.12 if x > 0.0 else 0.0
	for i in 40:
		await process_frame
	l = ball(sk, "l")
	r = ball(sk, "r")
	up_side = l if flat_l.x > 0.0 else r
	low_side = r if flat_l.x > 0.0 else l
	check(absf(up_side.y - up_flat.y + 0.12) < 0.025 and absf(low_side.y - low_flat.y) < 0.025, "IK drops the foot down a 0.12 step (hips lowered)", "down %+.3f other %+.3f" % [up_side.y - up_flat.y, low_side.y - low_flat.y])
	fg.want = false
	for i in 40:
		await process_frame
	check(ball(sk, "l").distance_to(flat_l) < 0.02, "IK fades out cleanly, no pose drift")
	ch.queue_free()


func run() -> void:
	DiscipleAnim.HD = false   # v94：此测试检查旧模型的分部件结构
	await step_unit()
	SaveData.dir = "/tmp/fk-r10-gait-%d/" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.load_settings()
	AppSettings._d["qchars"] = false
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	rt = main.runtime
	rt.running = false
	if not check(rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")), "import sect fixture"):
		finish()
		return
	rt.sim.step()
	main.go("sect")
	sect = main._cur
	anim = sect.anim
	anim.paused = true
	await process_frame
	camera = root.get_camera_3d()
	for i in 600:
		anim.advance(1.0 / 30.0)
	# 找一个低阶工人，把他的工位挪到 JOG_DIST..FAR 之间且不被挡的空地
	var pick := {}
	for k in anim.brains:
		var br: Dictionary = anim.brains[k]
		if br.act != "work" or int(br.rank) >= 2 or br.mode != "arrive" or not anim.chars.has(k):
			continue
		var b := rt.actions.find_building(int(br.plan.get("bid", -1)))
		if b.is_empty() or str(b.type) == "field":
			continue
		var ox := int(b.x)
		var oz := int(b.z)
		for r in range(4, 9):
			for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = ox + int(dir.x) * r
				var nz: int = oz + int(dir.y) * r
				if rt.actions.move_building(int(b.id), nx, nz, int(b.rot)):
					sect.refresh_state()
					if br.mode == "walk" and float(br.walk_len) > 0.0:
						var tg: Vector3 = br.target
						var fr: Vector3 = br.from
						var d := Vector2(tg.x - fr.x, tg.z - fr.z).length()
						if d > DiscipleAnim.JOG_DIST + 1.0:
							pick = {"k": k, "dist": d}
							break
					rt.actions.move_building(int(b.id), ox, oz, int(b.rot))
					sect.refresh_state()
					for i in 240:
						anim.advance(1.0 / 30.0)
			if not pick.is_empty():
				break
		if not pick.is_empty():
			break
	if not check(not pick.is_empty(), "real unblocked mid-distance move found", str(pick.get("dist", 0.0))):
		finish()
		return
	var k = pick.k
	var br: Dictionary = anim.brains[k]
	var ch: Node3D = anim.chars[k]
	var ap: AnimationPlayer = ch.get_node("AP")
	var sk: Skeleton3D = ch.get_node("Armature/Skeleton3D")
	var fg := ch.get_meta("foot") as FootGround
	var seq: Array[String] = []
	var jog_shoe_seen := false
	var peak := 0.0
	var slips: Array[float] = []
	var since_switch := 0
	var err_sum := 0.0
	var err_n := 0
	var err_max := 0.0
	var off_max := 0.0
	var slope_err := 0.0
	var slope_off := 0.0
	var slope_n := 0
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var shots := {}
	var frame := 0
	while frame < 60 * 20:
		camera.global_position = (br.pos as Vector3) + Vector3(0, 3, 4)
		camera.look_at(br.pos)
		anim.advance(DT)
		await process_frame
		frame += 1
		var c := ap.current_animation
		if seq.is_empty() or seq[-1] != c:
			seq.append(c)
			since_switch = 0
		since_switch += 1
		var shoes := sk.get_node_or_null("Shoes") as MeshInstance3D
		if c == "Jog_Fwd_Loop" and shoes != null and shoes.visible:
			jog_shoe_seen = true
		var l := raw_ball(sk, "l")
		var r := raw_ball(sk, "r")
		var fl := ball(sk, "l")
		var fr := ball(sk, "r")
		if br.mode == "walk" and int(br.get("lod", 0)) == 0 and frame > 2:
			peak = maxf(peak, float(br.walk_speed))
			var stance := l if l.y < r.y else r
			var pst := prev_l if l.y < r.y else prev_r
			# 只算真正着地的帧（小跑有腾空段）：骨架空间里球骨贴近脚底高度
			var sb := sk.find_bone("ball_l") if l.y < r.y else sk.find_bone("ball_r")
			var contact := sk.get_bone_global_pose(sb).origin.y < 0.03
			var slip := Vector2(stance.x - pst.x, stance.z - pst.z).length() / DT
			# 切动作的 0.2 秒混合期不算（两段步态叠加本来对不上脚）
			if float(br.walk_speed) > 0.6 and contact and since_switch > 12:
				slips.append(slip)
			var fst := fl if l.y < r.y else fr
			var e := absf(fst.y - BALL_H - float(sect.ground(fst.x, fst.z)))
			var st_off := fg.last_off.x if l.y < r.y else fg.last_off.y
			if contact and absf(st_off) > 0.03:
				slope_err += e
				slope_off += absf(st_off)
				slope_n += 1
			if contact:
				err_sum += e
				err_n += 1
				err_max = maxf(err_max, e)
			off_max = maxf(off_max, maxf(absf(fg.last_off.x), absf(fg.last_off.y)))
			if OS.get_environment("DBG") != "" and contact and float(br.walk_speed) > 0.6:
				print("S ", c, " v=%.2f sc=%.2f slip=%.2f off=%.3f,%.3f" % [float(br.walk_speed), ap.speed_scale, slip, fg.last_off.x, fg.last_off.y])
			if false:
				print("DBG f=", frame, " c=", c, " v=%.2f" % float(br.walk_speed), " lz=%.3f rz=%.3f" % [sk.get_bone_global_pose(sk.find_bone("ball_l")).origin.z, sk.get_bone_global_pose(sk.find_bone("ball_r")).origin.z], " pos=", br.pos, " ch=", ch.global_position, " apos=%.2f" % ap.current_animation_position, " off=", fg.last_off)
			lines.append("%d,%s,%.3f,%.3f,%.3f,%.4f,%.3f,%.3f" % [frame, c, float(br.walk_speed), ap.speed_scale, slip, e, fg.last_off.x, fg.last_off.y])
			if not shots_dir.is_empty():
				var tag := ""
				if c.begins_with("Walk_") and not seq.has("Jog_Fwd_Loop") and float(br.walk_speed) > 0.6:
					tag = "1-start-walk"
				elif c == "Jog_Fwd_Loop" and float(br.walk_speed) > DiscipleAnim.JOG_SPEED - 0.2:
					tag = "2-jog"
				elif c.begins_with("Walk_") and seq.has("Jog_Fwd_Loop") and float(br.walk_speed) > 0.5:
					tag = "3-end-walk"
				if tag != "" and not shots.has(tag):
					shots[tag] = true
					await snap(tag, ch)
		prev_l = l
		prev_r = r
		if br.mode != "walk" and frame > 10:
			break
	var js := seq.find("Jog_Fwd_Loop")
	check(js > 0 and seq[0].begins_with("Walk_") and seq.slice(js).any(func(s): return s.begins_with("Walk_")), "walk -> jog -> walk", " > ".join(seq))
	check(not jog_shoe_seen, "shoes tucked under robe while jogging")
	check(peak <= DiscipleAnim.JOG_SPEED + 0.01 and peak > DiscipleAnim.JOG_ON, "jog cruise speed", "%.2f" % peak)
	slips.sort()
	var slip_med := slips[slips.size() / 2] if not slips.is_empty() else 99.0
	check(slips.size() > 20 and slip_med < 0.35, "stance foot does not skate", "median %.3f u/s over %d contact frames (old walk 1.7 u/s at 1.25x was ~0.8)" % [slip_med, slips.size()])
	check(err_n > 20 and err_sum / err_n < 0.05, "stance foot on real ground height", "avg %.4f max %.4f, max IK offset %.3f" % [err_sum / maxf(1.0, err_n), err_max, off_max])
	if slope_n > 0:
		print("INFO uneven contact frames=%d foot err %.3f vs drop %.3f" % [slope_n, slope_err / slope_n, slope_off / slope_n])
	else:
		print("INFO no uneven-ground contact frames on this route")
	check(br.mode == "settle" or br.mode == "arrive", "reached station after jog", str(br.mode))
	# 坡地：全宗门近景弟子 60 秒，脚底接地确实被用到并且有效（修正后误差 < 修正量）
	var used := 0.0
	var e2 := 0.0
	var n2 := 0
	var watch = k
	for i in 60 * 30:
		camera.global_position = (anim.brains[watch].pos as Vector3) + Vector3(0, 5, 6)
		anim.advance(DT)
		if i % 4 != 0:
			continue
		await process_frame
		for kk in anim.chars:
			var b2: Dictionary = anim.brains[kk]
			var f2 := anim.chars[kk].get_meta("foot") as FootGround
			if int(b2.get("lod", 0)) != 0 or f2 == null or f2.weight < 0.99:
				continue
			var s2: Skeleton3D = anim.chars[kk].get_node("Armature/Skeleton3D")
			var l2 := ball(s2, "l")
			var r2 := ball(s2, "r")
			var st := l2 if l2.y < r2.y else r2
			used = maxf(used, maxf(absf(f2.last_off.x), absf(f2.last_off.y)))
			e2 += absf(st.y - BALL_H - float(sect.ground(st.x, st.z)))
			n2 += 1
	check(n2 > 50 and e2 / n2 < 0.06, "near disciples keep stance foot on ground", "avg %.4f over %d samples, max offset %.3f" % [e2 / maxf(1.0, n2), n2, used])
	# 长老不跑：同样的远路用 Walk_Formal
	var elder_jog := false
	for kk in anim.brains:
		var b3: Dictionary = anim.brains[kk]
		if int(b3.rank) >= 2 and b3.get("jogging", false):
			elder_jog = true
	check(not elder_jog, "elders never jog")
	finish()
