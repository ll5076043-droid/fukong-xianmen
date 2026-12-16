extends SceneTree
## Diagnostic camera only. Run capture_life.py from an imported checkout; refuse live user data.
const FIXTURE := "res://tests/scen/s1_v3.json"
const WHO := 0.531
const HZ := 60
const ORDER := ["Farm_PlantSeed", "Farm_Watering", "Farm_Harvest"]
const FILENAMES := ["03-plant", "04-water", "05-harvest"]
var sandbox := OS.get_environment("XM_LIFE_TEMP")
var output := ""
var shots := {}
var timeline: FileAccess
var transitions: Array = []

func _init() -> void:
	run.call_deferred()

func fail(msg: String) -> void:
	push_error("LIFE: " + msg)
	quit(1)

func aim(cam: Camera3D, p: Vector3) -> void:
	# Fixed three-quarter angle; tracking position only. Never hide buildings or change an actor pose.
	cam.look_at_from_position(p + Vector3(-2.0, 1.55, -0.82), p + Vector3(0, 0.59, 0), Vector3.UP)

func shot(name_: String, cam: Camera3D, frame: int) -> bool:
	if root.get_camera_3d() != cam:
		return false
	RenderingServer.force_draw(false, 1.0 / HZ)
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(output.path_join(name_ + ".png")) != OK:
		return false
	shots[name_] = frame
	return true

func run() -> void:
	if sandbox.is_empty() or not OS.get_user_data_dir().begins_with(sandbox + "/") or not ProjectSettings.globalize_path("res://").begins_with(sandbox + "/"):
		fail("Need isolated project AND user://"); return
	output = sandbox.path_join("out")
	SaveData.dir = sandbox.path_join("saves/")
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("quality", "medium")
	AppSettings.setv("onboard", 1)
	AppSettings.setv("consent", 1)
	AppSettings.setv("muted", true)
	seed(59)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	var rt: GameRuntime = main.runtime
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	# Preserve the fixture buildings/props and all disciples. Choose one natural spawn + assign work.
	fixture.disciples[0].seed = WHO
	fixture.disciples[0].job = "work"
	fixture.disciples[0].secl = 0
	if not rt.import_game(JSON.stringify(fixture)):
		fail("Could not import fixture"); return
	# v3 import migrates job assignments. Set the isolated subject's duty after migration.
	rt.state.disciples[0].job = "work"
	rt.state.disciples[0].secl = 0
	rt.running = false # freeze economy, not DiscipleAnim
	rt.state["wx"] = "clear"
	main.go("sect")
	main.ui.close()
	main.ui.visible = false # photographic view without HUD
	var scene: Node = main._cur
	var anim: DiscipleAnim = scene.anim
	if main._which != "sect" or not anim.use_chars or not anim.brains.has(WHO):
		fail("Missing real sect/character"); return
	var br: Dictionary = anim.brains[WHO]
	var building: Dictionary = anim._bld(br.plan.get("bid", -1))
	if building.get("type") != "field" or br.mode != "walk":
		fail("Expected assigned walking field worker; got " + str(br)); return
	var ch: Node3D = anim.chars[WHO]
	var ap: AnimationPlayer = ch.get_node("AP")
	var skeleton: Skeleton3D = ch.get_node("Armature/Skeleton3D")
	var bindings := {}
	for part in skeleton.get_children():
		if not part is MeshInstance3D: continue
		var mesh := part as MeshInstance3D
		var ref := mesh.get_skin_reference()
		if mesh.skin == null or mesh.get_node_or_null(mesh.skeleton) != skeleton or ref == null or not ref.get_skeleton().is_valid():
			fail("Unbound visible mesh: " + str(mesh.name)); return
		bindings[mesh.name] = {"skeleton": str(mesh.skeleton), "binds": mesh.skin.get_bind_count(), "valid_skin_rid": true}
	if bindings.size() < 6:
		fail("Expected at least six bound character meshes, got " + str(bindings)); return
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.fov = 47
	cam.near = 0.03
	cam.make_current()
	aim(cam, br.pos)
	timeline = FileAccess.open(output.path_join("timeline.csv"), FileAccess.WRITE)
	timeline.store_csv_line(["frame", "seconds", "mode", "clip", "clip_seconds", "clip_length", "x", "y", "z", "speed_xz", "distance_to_work", "yaw", "lod", "screenshot"])
	var previous_mode := ""
	var previous_clip := ""
	var previous_pos: Vector3 = br.pos
	var stage := -1
	var start := 0
	var ready_to_finish := false
	for frame in range(HZ * 35):
		# The process_frame signal is before the next node update: these are the preceding tick's transforms.
		var p: Vector3 = br.pos
		var mode := str(br.mode)
		var clip := str(ap.current_animation)
		var speed := Vector2(p.x - previous_pos.x, p.z - previous_pos.z).length() * HZ
		var dist := Vector2(p.x - br.target.x, p.z - br.target.z).length()
		if mode != previous_mode or clip != previous_clip:
			print("LIFE frame ", frame, " ", mode, " ", clip, " dist ", dist)
			transitions.append({"frame": frame, "mode": mode, "clip": clip, "distance": dist})
			if mode == "arrive" and clip in ORDER:
				if stage == ORDER.size()-1 and clip == ORDER[0]:
					ready_to_finish = true
				elif stage+1 < ORDER.size() and clip == ORDER[stage+1]:
					stage += 1
				else:
					fail("Out-of-order field loop: " + str(transitions)); return
			start = frame
		var img := ""
		if frame == 33 and mode == "walk": img = "01-walk"
		if mode == "settle" and not shots.has("02-settle") and frame - start >= 3: img = "02-settle"
		if mode == "arrive" and stage >= 0 and not shots.has(FILENAMES[stage]) and ap.current_animation_position >= ap.current_animation_length * [0.5, 0.5, 0.40][stage]:
			img = FILENAMES[stage]
		aim(cam, p)
		if img != "" and (not ch.is_visible_in_tree() or int(br.lod) != 0 or not shot(img, cam, frame)):
			fail("Camera, PNG or near-LOD failure at " + img); return
		timeline.store_csv_line([str(frame), "%.6f" % (float(frame)/HZ), mode, clip, "%.6f" % ap.current_animation_position, "%.6f" % ap.current_animation_length, "%.6f" % p.x, "%.6f" % p.y, "%.6f" % p.z, "%.6f" % speed, "%.6f" % dist, "%.6f" % float(br.yaw), str(br.lod), img])
		previous_pos = p
		previous_mode = mode
		previous_clip = clip
		if ready_to_finish: break
		await process_frame
	timeline.close()
	if shots.size() != 5 or not ready_to_finish:
		fail("Field duty incomplete: " + str(shots)); return
	var info := {"skin_bindings": bindings, "fixture": FIXTURE, "subject_seed": WHO, "building": building, "fps_fixed": HZ, "frames": shots, "transitions": transitions, "settings": "medium, sunny, FUKONG_DAYFRAC=0.45, no HUD; runtime economy paused; animation clock untouched", "godot": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method(), "adapter": RenderingServer.get_video_adapter_name(), "scale_3d": root.scaling_3d_scale}
	var f := FileAccess.open(output.path_join("capture.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(info, "\t") + "\n")
	f.close()
	AudioKit.release_all()
	main.queue_free()
	for i in 3: await process_frame
	print("LIFE_CAPTURE_OK")
	quit()
