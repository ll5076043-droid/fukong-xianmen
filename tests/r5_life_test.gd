extends SceneTree
## R5 生活动作：从真实结算、建筑与工位改派进入动作，不给动画状态机写模式或计时器。
const FARM := ["Farm_PlantSeed", "Farm_Watering", "Farm_Harvest"]
const DT := 1.0 / 60.0
var fails := 0
var rt: GameRuntime
var sect: Node
var anim: DiscipleAnim
var camera: Camera3D

func _init() -> void:
	call_deferred("run")

func check(value: bool, label: String, detail := "") -> bool:
	if not value:
		fails += 1
	print("PASS " if value else "FAIL ", label, " ", detail)
	return value

func finish() -> void:
	if fails == 0:
		print("R5_LIFE_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)

func worker(bid: int) -> Dictionary:
	for seed_key in anim.brains:
		var br: Dictionary = anim.brains[seed_key]
		if br.act == "work" and int(br.plan.get("bid", -1)) == bid and anim.chars.has(seed_key):
			return {"br": br, "ch": anim.chars[seed_key], "ap": anim.chars[seed_key].get_node("AP")}
	return {}

func remove_station(bid: int) -> bool:
	if not check(rt.actions.demolish(bid), "demolish station %d" % bid):
		return false
	rt.sim.step()
	sect.refresh_state()
	settle_departures()
	return true


## R5 多人错峰：一批人同时换岗时各自晚一点动身；推进到被观察的那位刚出发（未设定时等所有人）
var watch_br: Dictionary = {}
func settle_departures() -> void:
	for i in ceili((DiscipleAnim.STAGGER_MAX + 0.2) / DT):
		var pending := false
		if not watch_br.is_empty():
			pending = watch_br.has("go_to")
		else:
			for k in anim.brains:
				if anim.brains[k].has("go_to"):
					pending = true
					break
		if not pending:
			return
		anim.advance(DT)

func xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func ground_arrival(w: Dictionary, station: Dictionary) -> void:
	var br: Dictionary = w.br
	var ch: Node3D = w.ch
	var ap: AnimationPlayer = w.ap
	var center := Vector2(float(station.x), float(station.z)) * 2.0  # field footprint = one tile
	var target: Vector3 = br.target
	camera.global_position = target + Vector3.UP * 10.0
	if not check(br.act == "work" and int(br.plan.bid) == int(station.id) and br.mode == "walk", "new field approached on foot", str(br.mode)):
		return
	var speeds: Array[float] = []
	var still_time := 0.0
	var correct_clips := true
	var grounded := true
	var settled := true
	for frame in 600:
		var previous := ch.position
		var was_walking: bool = br.mode == "walk"
		anim.advance(DT)
		if was_walking:
			speeds.append(xz(ch.position).distance_to(xz(previous)) / DT)
		if br.mode == "walk":
			correct_clips = correct_clips and ap.current_animation.begins_with("Walk_")
		elif br.mode == "settle":
			# 转角大时原地踏步（R5 转身），其余收势站定
			correct_clips = correct_clips and (ap.current_animation == "Idle_Loop" or (br.get("turning", false) and ap.current_animation.begins_with("Walk_")))
			settled = settled and ch.position.distance_to(target) < 0.015
			still_time += DT
		elif br.mode == "arrive":
			break
		else:
			correct_clips = false
		grounded = grounded and absf(ch.position.y - float(sect.ground(ch.position.x, ch.position.z))) < 0.015
	check(grounded and correct_clips, "walk and settle stay grounded; no early work clip")
	if check(speeds.size() > 8, "measurable ground approach", str(speeds.size())):
		var peak := float(speeds.max())
		# 检查移动中的倒数第三帧；恒速走到最后一帧裁齐目标不算减速。
		check(peak > 0.5 and speeds[1] < 0.75 * peak and speeds[-3] < 0.75 * peak,
			"accelerates and brakes before the last step", "early=%.3f peak=%.3f late=%.3f" % [speeds[1], peak, speeds[-3]])
	check(settled and still_time + 0.0001 >= 0.20, "stationary settle before working", "%.3fs" % still_time)
	var heading := xz(ch.transform.basis.z).normalized()
	var facing := heading.dot((center - xz(ch.position)).normalized())
	check(br.mode == "arrive" and facing > cos(deg_to_rad(10.0)) and ap.current_animation == FARM[0], "first visible work frame faces the field", "dot=%.4f clip=%s" % [facing, ap.current_animation])

func field_cycle(w: Dictionary) -> void:
	var ap: AnimationPlayer = w.ap
	var ch: Node3D = w.ch
	var lengths: Array[float] = []
	for clip in FARM:
		if not check(ap.has_animation(clip), "asset " + clip):
			return
		lengths.append(ap.get_animation(clip).length)
	if not check(ap.current_animation == FARM[0] and ap.current_animation_position <= DT + 0.002, "plant starts at the beginning"):
		return
	var start := ch.position
	var clock := ap.current_animation_position
	var runs := 0
	var sample_ok := true
	var order_ok := true
	var stable := true
	var max_error := 0.0
	var carries := 0
	var carry_ok := true
	var dt_options := [1.0 / 120.0, DT, 1.0 / 30.0]
	# 首轮每段内从近景转中景再返回；次轮全程中景。以 AP 资源时长为独立时钟。
	for frame in 4800:
		var index := runs % FARM.size()
		var mid: bool = runs >= FARM.size() or (clock >= lengths[index] * 0.20 and clock < lengths[index] * 0.75)
		camera.global_position = start + Vector3.UP * (60.0 if mid else 10.0)
		var dt := float(dt_options[frame % dt_options.size()])
		anim.advance(dt)
		clock += dt
		stable = stable and ch.visible and w.br.mode == "arrive" and ch.position.distance_to(start) < 0.015
		if ap.current_animation != FARM[index]:
			order_ok = order_ok and absf(clock - lengths[index]) < 0.07
			clock -= lengths[index]
			runs += 1
			index = runs % FARM.size()
			# v70 采药：收完一茬抱药到田边放下再走回（carry_t），回到工位从播种第 0 帧重新开始
			if index == 0 and w.br.has("carry_t"):
				var far_pt := 0.0
				var carry_clips := {}
				for cf in 600:
					if not w.br.has("carry_t"):
						break
					anim.advance(DT)
					carry_clips[ap.current_animation] = true
					far_pt = maxf(far_pt, ch.position.distance_to(start))
				carries += 1
				carry_ok = carry_ok and far_pt > DiscipleAnim.CARRY_D * 0.9 and carry_clips.has("Walk_Carry_Loop") \
					and carry_clips.has("PickUp_Table") and ch.position.distance_to(start) < 0.015
				print("INFO carry far=%.2f clips=%s" % [far_pt, str(carry_clips.keys())])
				clock = ap.current_animation_position
			if runs == 6:
				break
			if ap.current_animation != FARM[index]:
				order_ok = false
				break
		# 中景骨骼采样可滞后一个 30Hz 周期，但不能在 LOD 切换或刷新时从头播放。
		max_error = maxf(max_error, absf(ap.current_animation_position - clock))
		sample_ok = sample_ok and max_error < 0.075
		if runs == 6 or clock > lengths[index] + 0.075:
			break
	check(runs == 6 and order_ok, "two full plant / water / harvest cycles in library time", "transitions=%d clip=%s" % [runs, ap.current_animation])
	check(carries >= 1 and carry_ok, "after harvest the herbs are carried to the field edge and back", str(carries))
	check(stable and sample_ok, "continuous playback at near and mid distance", "max cursor error=%.4fs" % max_error)

func run() -> void:
	SaveData.dir = "/tmp/fk-r5-life-%d/" % OS.get_process_id()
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
	# 导入会重新分配建筑 ID；以真实结算使用的建筑顺序获取工位。
	var fields: Array = rt.state.buildings.filter(func(b): return b.type == "field")
	var woods: Array = rt.state.buildings.filter(func(b): return b.type == "wood")
	var mines: Array = rt.state.buildings.filter(func(b): return b.type == "mine")
	if not check(fields.size() >= 2 and woods.size() >= 1 and mines.size() >= 1, "fixture workstations"):
		finish()
		return
	var field_a := int(fields[0].id)
	var field_b := int(fields[1].id)
	var wood_id := int(woods[0].id)
	var mine_id := int(mines[0].id)
	# 相邻工位的正门沿同条空地排开；拆第一块田后同一人步行去第二块田。
	var layout_ok := true
	for p in [[field_a, -4, -2], [field_b, -2, -2], [wood_id, -5, -2], [mine_id, 2, -2]]:
		var b := rt.actions.find_building(p[0])
		var why := rt.actions.place_check(b.type, p[1], p[2], p[0], false)
		layout_ok = check(rt.actions.move_building(p[0], p[1], p[2], 0), "move station %d" % p[0], why) and layout_ok
	if not check(layout_ok, "move workstations through building rules"):
		finish()
		return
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
	watch_br = farmer.get("br", {})
	var wood := worker(wood_id)
	var mine := worker(mine_id)
	if not check(not farmer.is_empty() and not wood.is_empty() and not mine.is_empty(), "simulation assigned field, wood and mine workers"):
		finish()
		return
	var other_jobs_ok := true
	for i in 360:
		anim.advance(1.0 / 30.0)
		other_jobs_ok = other_jobs_ok and wood.ap.current_animation == "TreeChopping_Loop" and mine.ap.current_animation == "Fixing_Kneeling"
	check(other_jobs_ok, "other jobs retain their own clips")
	if not remove_station(field_a):
		finish()
		return
	ground_arrival(farmer, rt.actions.find_building(field_b))
	field_cycle(farmer)
	# 整段播种期间看向远处，然后回到近景：应当已在浇水中段，而非补播播种或重置浇水。
	var ap: AnimationPlayer = farmer.ap
	var ch: Node3D = farmer.ch
	var plant_length := ap.get_animation(FARM[0]).length
	var water_length := ap.get_animation(FARM[1]).length
	var start_time := ap.current_animation_position
	var far_frames := ceili((plant_length + water_length * 0.40 - start_time) / DT)
	camera.global_position = ch.position + Vector3.UP * 180.0
	for i in far_frames:
		anim.advance(DT)
	var was_hidden := not ch.visible
	camera.global_position = ch.position + Vector3.UP * 10.0
	anim.advance(DT)
	var expected_time := start_time + (far_frames + 1) * DT - plant_length
	check(was_hidden and ch.visible and ap.current_animation == FARM[1] and absf(ap.current_animation_position - expected_time) < 0.05,
		"far proxy returns mid-watering without replay", "expected=%.3f actual=%.3f" % [expected_time, ap.current_animation_position])
	# 在浇水中途改派，而非等时间表自然结束。
	if remove_station(field_b):
		var stopped: bool = int(farmer.br.plan.get("bid", -1)) == wood_id
		for i in 420:
			anim.advance(1.0 / 30.0)
			stopped = stopped and ap.current_animation not in FARM
		check(stopped and ap.current_animation == "TreeChopping_Loop", "reassignment interrupts field cycle and stays on wood")
		var old_spot := ch.position
		if check(rt.actions.move_building(wood_id, -3, -2, 0), "relocate same wood station"):
			sect.refresh_state()
			var new_spot: Vector3 = farmer.br.target
			check(int(farmer.br.plan.bid) == wood_id and xz(new_spot).distance_to(xz(old_spot)) > 2.0 and farmer.br.mode in ["walk", "fly"], "same worker departs for moved workstation")
			for i in 300:
				anim.advance(1.0 / 30.0)
			check(farmer.br.mode == "arrive" and ch.position.distance_to(new_spot) < 0.015 and ap.current_animation == "TreeChopping_Loop", "chopping resumes at the new station")
	finish()
