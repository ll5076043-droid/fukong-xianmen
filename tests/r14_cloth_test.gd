extends SceneTree
## R14 发丝衣摆 + 后脚不穿袍：ClothSway 弹簧（静止为零、行走后飘、刹停回弹再归零、转身外甩、瞬移不抽搐），
## 袍后的鞋整只隐去（行走时约一半时间有一只脚在袍后，站立时不隐），以及宗门里只给近景角色算。
const DT := 1.0 / 60.0
var fails := 0

func _init() -> void:
	call_deferred("run")

func check(value: bool, label: String, detail := "") -> bool:
	if not value:
		fails += 1
	print("PASS " if value else "FAIL ", label, " ", detail)
	return value

func sway_of(ch: Node3D) -> Vector2:
	var st: Dictionary = ch.get_meta(ClothSway.META, {})
	return st.get("o", Vector2.ZERO)

func run() -> void:
	DiscipleAnim.HD = false   # v94：此测试检查旧模型的分部件结构
	var anim := DiscipleAnim.new()
	root.add_child(anim)
	var ch := anim._make_char(0.0, 0)
	var ap: AnimationPlayer = ch.get_node("AP")
	ap.play("Idle_Loop")
	# 静止
	for i in 60:
		ClothSway.step(ch, DT)
	check(sway_of(ch).length() < 0.001, "at rest the hem hangs still", str(sway_of(ch)))
	var robe := ch.get_node("Armature/Skeleton3D/Robe") as GeometryInstance3D
	var hair := ch.get_node("Armature/Skeleton3D/Hair") as GeometryInstance3D
	# 起步走 2 秒（朝 +z，角色脸朝 +z）
	ap.play("Walk_Loop")
	var v := DiscipleAnim.WALK_SPEED
	var min_z := 0.0
	for i in 120:
		ch.position.z += v * DT
		ap.advance(DT)
		var o := ClothSway.step(ch, DT)
		min_z = minf(min_z, o.y)
	var walk_o := sway_of(ch)
	var expect := -ClothSway.VEL_DRAG * v
	check(absf(walk_o.y - expect) < 0.01 and absf(walk_o.x) < 0.005, "walking: hem trails behind by speed", "%.3f vs %.3f" % [walk_o.y, expect])
	check(min_z < expect - 0.005, "starting off: hem lags more than steady trail, then recovers", "%.3f" % min_z)
	var rs: Vector3 = robe.get_instance_shader_parameter("sway")
	var hs: Vector3 = hair.get_instance_shader_parameter("sway")
	check(is_equal_approx(rs.z, walk_o.y) and is_equal_approx(hs.z, walk_o.y), "robe and hair receive the sway", str(rs))
	# 行走中的脚：一只在袍后时隐去
	var hid_frames := 0
	var frames := 0
	for i in 90:
		ch.position.z += v * DT
		ap.advance(DT)
		ClothSway.step(ch, DT)
		if ClothSway.feet(ch) > 0:
			hid_frames += 1
		frames += 1
	var frac := float(hid_frames) / float(frames)
	check(frac > 0.3 and frac < 0.95, "walking: the rear shoe hides under the robe part of the cycle", "%.2f" % frac)
	# 刹停：下摆向前回弹，再归零
	ap.play("Idle_Loop")
	var max_fwd := -1.0
	var settled_at := -1.0
	for i in 150:
		ap.advance(DT)
		var o2 := ClothSway.step(ch, DT)
		max_fwd = maxf(max_fwd, o2.y)
		if settled_at < 0.0 and i > 10 and o2.length() < 0.004 and (ch.get_meta(ClothSway.META)["ov"] as Vector2).length() < 0.02:
			settled_at = i * DT
	check(max_fwd > 0.01, "stopping: hem swings forward past the legs", "%.3f" % max_fwd)
	check(settled_at > 0.0 and settled_at < 1.6, "then settles", "%.2fs" % settled_at)
	ap.advance(0.5)
	# 站姿一前一后，后脚鞋跟会露出袍摆背面：只隐后脚
	check(ClothSway.feet(ch) == 1, "standing staggered: only the rear shoe hides")
	# 原地转身 180 度（0.8 秒）：下摆向外甩
	var max_x := 0.0
	for i in 48:
		ch.rotate_y(PI / 48.0)
		max_x = maxf(max_x, absf(ClothSway.step(ch, DT).x))
	check(max_x > 0.01, "turning on the spot: hem swings out", "%.3f" % max_x)
	for i in 120:
		ClothSway.step(ch, DT)
	# 瞬移（远景回来 / 传送阵）不应把位移当成速度
	ch.position += Vector3(30, 0, 0)
	var o3 := ClothSway.step(ch, DT)
	check(o3.length() < 0.02, "teleport does not jerk the hem", str(o3))
	# 1/30 秒步长也稳定
	ClothSway.reset(ch)
	var big := 0.0
	for i in 60:
		ch.position.z += 3.2 / 30.0
		big = maxf(big, ClothSway.step(ch, 1.0 / 30.0).length())
	check(big <= ClothSway.MAX_OFF + 0.001, "30 Hz steps stay bounded", "%.3f" % big)
	anim.queue_free()
	await process_frame
	await sect_check()
	if fails == 0:
		print("R14_CLOTH_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)

## 宗门：近景角色有弹簧状态，远景没有
func sect_check() -> void:
	SaveData.dir = "/tmp/fk-r14-%d/" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.load_settings()
	AppSettings._d["qchars"] = false
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.running = false
	if not check(rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")), "import sect fixture"):
		return
	rt.sim.step()
	main.go("sect")
	var anim: DiscipleAnim = main._cur.anim
	anim.paused = true
	await process_frame
	for i in 300:
		anim.advance(1.0 / 30.0)
	var cam := root.get_camera_3d()
	var k0 = anim.chars.keys()[0]
	cam.global_position = (anim.brains[k0].pos as Vector3) + Vector3(0, 6, 4)
	for i in 10:
		anim.advance(1.0 / 30.0)
	var near_ok := true
	var near_n := 0
	var far_n := 0
	for k in anim.chars:
		var br: Dictionary = anim.brains[k]
		var ch: Node3D = anim.chars[k]
		var lod := int(br.get("lod", 0))
		if lod == 0:
			near_n += 1
			near_ok = near_ok and ch.has_meta(ClothSway.META)
		elif lod == 2:
			far_n += 1
			near_ok = near_ok and not ch.has_meta(ClothSway.META)
	check(near_ok and near_n > 0, "sect: sway runs only on near characters", "near=%d far=%d" % [near_n, far_n])
