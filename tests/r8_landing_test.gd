extends SceneTree
## R5 续：御剑落地 -> 收势 -> 转身入岗。两条真实路线都由宗门建筑搬迁触发（不写 br.mode / fly_t / 动画播放器）：
## ① 远距离（> FAR）飞行；② 短程但直线被建筑挡住改飞。记录末段轨迹并检查下降、接地、收势、转身、开工的顺序。
const DT := 1.0 / 60.0
var fails := 0
var rt: GameRuntime
var sect: Node
var anim: DiscipleAnim
var camera: Camera3D
var trace_rows: Array = []
var shots_dir := OS.get_environment("SHOTS")
var shot_log: Array = []

## 拍图模式（SHOTS=目录，需非 headless 渲染）：在降落前 / 接地 / 收势 / 首帧工作各存一张
func snap(label: String, moment: String, br: Dictionary, ch: Node3D, ap: AnimationPlayer) -> void:
	if shots_dir.is_empty():
		return
	for cl in root.find_children("*", "CanvasLayer", true, false):
		(cl as CanvasLayer).visible = false
	camera.global_position = ch.position + Vector3(2.4, 0.9, 2.6)
	camera.look_at(ch.position + Vector3.UP * 0.45)
	sect.anim._write(0.0)
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := "%s/%s_%s.png" % [shots_dir, label, moment]
	img.save_png(path)
	shot_log.append("%s,%s,%s,%.3f,%.3f,%s,%.3f,%.2f" % [label, moment, str(br.mode), ch.position.y, float(sect.ground(ch.position.x, ch.position.z)), ap.current_animation, ap.current_animation_position, anim.sword_scale(br)])

func _init() -> void:
	call_deferred("run")

func check(value: bool, label: String, detail := "") -> bool:
	if not value:
		fails += 1
	print("PASS " if value else "FAIL ", label, " ", detail)
	return value

func finish() -> void:
	var f := FileAccess.open("user://r8_landing_trace.csv", FileAccess.WRITE)
	if f != null:
		f.store_line("route,frame,mode,x,y,z,ground,hspeed,yaw_err_deg,dist,clip,cursor,sword,lod")
		for r in trace_rows:
			f.store_line(",".join(r))
		f.close()
		print("TRACE ", ProjectSettings.globalize_path("user://r8_landing_trace.csv"))
	if not shots_dir.is_empty():
		var sf := FileAccess.open(shots_dir + "/shots.csv", FileAccess.WRITE)
		sf.store_line("route,moment,mode,y,ground,clip,cursor,sword")
		for l in shot_log:
			sf.store_line(l)
		sf.close()
		f = FileAccess.open(shots_dir + "/trace.csv", FileAccess.WRITE)
		f.store_line("route,frame,mode,x,y,z,ground,hspeed,yaw_err_deg,dist,clip,cursor,sword,lod")
		for r in trace_rows:
			f.store_line(",".join(r))
		f.close()
	if fails == 0:
		print("R8_LANDING_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)

func worker(bid: int) -> Dictionary:
	for seed_key in anim.brains:
		var br: Dictionary = anim.brains[seed_key]
		if br.act == "work" and int(br.plan.get("bid", -1)) == bid and anim.chars.has(seed_key):
			return {"br": br, "ch": anim.chars[seed_key], "ap": anim.chars[seed_key].get_node("AP")}
	return {}

func xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

## 搬迁田地，直到真实选路给出想要的路线（far=true 要远飞；false 要短程受阻改飞）
func relocate_for(bid: int, w: Dictionary, far: bool) -> bool:
	var b := rt.actions.find_building(bid)
	var start: Vector3 = w.br.pos
	for r in range(2, 22):
		for dx in range(-r, r + 1):
			for dz in [-r, r]:
				for pair in [[dx, dz], [dz, dx]]:
					var px := int(b.x) + int(pair[0])
					var pz := int(b.z) + int(pair[1])
					var d := Vector2(px * 2.0, pz * 2.0).distance_to(xz(start))
					if far and d < DiscipleAnim.FAR + 1.0:
						continue
					if not far and (d > DiscipleAnim.FAR - 3.0 or d < 5.0):
						continue
					if rt.actions.place_check("field", px, pz, bid, false) != "":
						continue
					var back := Vector2i(int(b.x), int(b.z))
					if not rt.actions.move_building(bid, px, pz, int(b.rot)):
						continue
					sect.refresh_state()
					var tgt: Vector3 = w.br.target
					var dist := xz(tgt).distance_to(xz(start))
					var ok: bool = w.br.mode == "fly" and int(w.br.plan.get("bid", -1)) == bid
					if ok and far:
						ok = dist > DiscipleAnim.FAR
					elif ok:
						ok = dist <= DiscipleAnim.FAR and absf(tgt.y - start.y) <= 2.5 and anim._blocked(start, tgt)
					if ok:
						print("ROUTE far=%s tile=(%d,%d) dist=%.2f" % [str(far), px, pz, dist])
						return true
					# 不合适：搬回原位，让弟子回到原地状态再试下一格
					rt.actions.move_building(bid, back.x, back.y, int(b.rot))
					sect.refresh_state()
					for i in 600:
						anim.advance(1.0 / 30.0)
						if w.br.mode == "arrive":
							break
					start = w.br.pos
	return false

func fly_route(w: Dictionary, label: String) -> void:
	var br: Dictionary = w.br
	var ch: Node3D = w.ch
	var ap: AnimationPlayer = w.ap
	var bid := int(br.plan.bid)
	var tgt: Vector3 = br.target
	var face: Vector3 = br.face
	var modes: Array[String] = []
	var prev := ch.position
	var max_jump := 0.0
	var land_slide := 0.0
	var land_rise := false
	var last_fly_hspeed := -1.0
	var touch_vspeed := -1.0
	var over_building_low := false
	var sword_after_land := false
	var sword_during_descent := true
	var early_work := false
	var clip_ok := true
	var settle_time := 0.0
	var settle_still := true
	var lod_switched := false
	var lod_ok := true
	var prev_mode := str(br.mode)
	var prev_y := ch.position.y
	var touched := false
	var frame := 0
	var first_work_clip := ""
	var first_work_dot := -2.0
	var snapped := {}
	for i in 2400:
		frame = i
		# 镜头跟随；落地途中拉远到远景再拉回，检验 LOD 不重播、不跳错工序
		var lu := anim.land_u(br) if br.mode == "land" else 0.0
		var far_now: bool = br.mode == "land" and lu > 0.15 and lu < 0.45 and shots_dir.is_empty()
		camera.global_position = ch.position + Vector3(0, 120.0 if far_now else 8.0, 6.0)
		camera.look_at(ch.position)
		anim.advance(DT)
		if not shots_dir.is_empty():
			var mm := str(br.mode)
			var key := ""
			if mm == "fly" and float(br.fly_t) / float(br.fly_len) > 0.9 and not snapped.has("1-descent"): key = "1-descent"
			elif mm == "land" and anim.land_u(br) >= DiscipleAnim.LAND_TOUCH and not snapped.has("2-touchdown"): key = "2-touchdown"
			elif mm == "land" and anim.land_u(br) >= 0.85 and not snapped.has("3-recall"): key = "3-recall"
			elif mm == "arrive" and not snapped.has("4-work"): key = "4-work"
			if key != "":
				snapped[key] = true
				await snap(label, key, br, ch, ap)
		var m := str(br.mode)
		if modes.is_empty() or modes[-1] != m:
			modes.append(m)
		var p := ch.position
		var hs := xz(p).distance_to(xz(prev)) / DT
		var vs := (p.y - prev.y) / DT
		var g := float(sect.ground(p.x, p.z))
		var want := atan2(face.x - p.x, face.z - p.z)
		var yaw_err := rad_to_deg(absf(angle_difference(float(br.yaw), want)))
		var lod := int(br.get("lod", 0))
		if lod == 2:
			lod_switched = true
		trace_rows.append([label, str(i), m, "%.3f" % p.x, "%.3f" % p.y, "%.3f" % p.z, "%.3f" % g, "%.3f" % hs, "%.1f" % yaw_err,
			"%.3f" % xz(p).distance_to(xz(tgt)), ap.current_animation, "%.3f" % ap.current_animation_position, "%.2f" % anim.sword_scale(br), str(lod)])
		if prev_mode != m:
			max_jump = maxf(max_jump, absf(p.y - prev_y))
		if m == "fly":
			last_fly_hspeed = hs
			var t := Vector2i(int(round(p.x / 2.0)), int(round(p.z / 2.0)))
			if anim._bld_occ.has(t) and int(anim._bld_occ[t]) != bid and p.y - g < 1.0:
				over_building_low = true
			clip_ok = clip_ok and (lod == 2 or ap.current_animation == "Idle_FoldArms_Loop")
			sword_during_descent = sword_during_descent and anim.sword_scale(br) > 0.99
		elif m == "land":
			land_slide = maxf(land_slide, xz(p).distance_to(xz(tgt)))
			land_rise = land_rise or p.y > prev.y + 0.0005
			var u := anim.land_u(br)
			if u < DiscipleAnim.LAND_TOUCH:
				sword_during_descent = sword_during_descent and anim.sword_scale(br) > 0.99
				clip_ok = clip_ok and (lod == 2 or ap.current_animation == "Idle_FoldArms_Loop")
			else:
				if not touched:
					touched = true
					touch_vspeed = absf(vs)
				clip_ok = clip_ok and (lod == 2 or ap.current_animation == "Idle_Loop")
		elif m == "settle":
			sword_after_land = sword_after_land or anim.sword_scale(br) > 0.0
			clip_ok = clip_ok and (ap.current_animation == "Idle_Loop" or (br.get("turning", false) and ap.current_animation.begins_with("Walk_")))
			settle_time += DT
			settle_still = settle_still and p.distance_to(tgt) < 0.015
		elif m == "arrive":
			sword_after_land = sword_after_land or anim.sword_scale(br) > 0.0
			var heading := xz(ch.transform.basis.z).normalized()
			first_work_dot = heading.dot((xz(face) - xz(p)).normalized())
			first_work_clip = ap.current_animation
			break
		else:
			early_work = true
		if lod_switched and lod != 2 and m == "land" and anim.land_u(br) < DiscipleAnim.LAND_TOUCH:
			lod_ok = lod_ok and ap.current_animation == "Idle_FoldArms_Loop"
		prev_mode = m
		prev_y = p.y
		prev = p
	var mstr := ",".join(modes)
	check(mstr == "fly,land,settle,arrive" or mstr == "fly,land,arrive", label + " order descend -> land -> settle -> work", mstr)
	check(not early_work, label + " no other state in between")
	check(last_fly_hspeed >= 0.0 and last_fly_hspeed < 0.6, label + " horizontal speed near zero entering land", "%.3f" % last_fly_hspeed)
	check(max_jump < 0.03, label + " no height jump at state changes", "%.4f" % max_jump)
	check(land_slide < 0.005 and not land_rise, label + " no slide or bounce while landing", "slide=%.4f" % land_slide)
	check(touched and touch_vspeed < 0.25, label + " soft touchdown", "v=%.3f" % touch_vspeed)
	check(absf(ch.position.y - float(sect.ground(ch.position.x, ch.position.z))) < 0.015 and ch.position.distance_to(tgt) < 0.015, label + " lands on the work spot, grounded")
	check(not over_building_low, label + " passes over other buildings high, never through")
	var tile := Vector2i(int(round(tgt.x / 2.0)), int(round(tgt.z / 2.0)))
	check(not anim._bld_occ.has(tile) or int(anim._bld_occ[tile]) == bid, label + " landing spot not on another building")
	check(sword_during_descent and not sword_after_land, label + " sword shown through descent, recalled before settle")
	check(clip_ok, label + " clips: fold-arms in air, idle after touchdown, no early work clip")
	check(settle_still and settle_time + 0.0001 >= DiscipleAnim.WORK_SETTLE, label + " stands still >= 0.20 s before work", "%.3f" % settle_time)
	check(first_work_dot > cos(deg_to_rad(10.0)) and first_work_clip.begins_with("Farm_"), label + " first work frame faces the field", "dot=%.4f clip=%s" % [first_work_dot, first_work_clip])
	if shots_dir.is_empty():
		check(lod_switched and lod_ok, label + " far LOD mid-landing returns to the right clip")
	var stay := ch.position
	for i in 120:
		anim.advance(DT)
	check(br.mode == "arrive" and ch.position.distance_to(stay) < 0.015, label + " stays on spot after starting work", "frames=%d" % frame)

func run() -> void:
	SaveData.dir = "/tmp/fk-r8-land-%d/" % OS.get_process_id()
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
	var fields: Array = rt.state.buildings.filter(func(b): return b.type == "field")
	if not check(fields.size() >= 1, "fixture field"):
		finish()
		return
	var field_a := int(fields[0].id)
	rt.sim.step()
	main.go("sect")
	sect = main._cur
	anim = sect.anim
	anim.paused = true
	await process_frame
	camera = root.get_camera_3d()
	camera.global_position = Vector3(0, 10, -4)
	for i in 600:
		anim.advance(1.0 / 30.0)
	var farmer := worker(field_a)
	if not check(not farmer.is_empty() and farmer.br.mode == "arrive", "simulation assigned a farmer at work"):
		finish()
		return
	if check(relocate_for(field_a, farmer, true), "route 1: long move picks flight from real layout"):
		await fly_route(farmer, "far")
	if check(relocate_for(field_a, farmer, false), "route 2: short move blocked by a building picks flight"):
		await fly_route(farmer, "blocked")
	# 地面短程不退化：同一 bid 小挪一格仍步行
	var b := rt.actions.find_building(field_a)
	var walked := false
	for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
		if rt.actions.place_check("field", int(b.x) + d[0], int(b.z) + d[1], field_a, false) == "" and rt.actions.move_building(field_a, int(b.x) + d[0], int(b.z) + d[1], int(b.rot)):
			sect.refresh_state()
			walked = farmer.br.mode == "walk"
			if walked:
				break
	check(walked, "short unblocked move still walks")
	finish()
