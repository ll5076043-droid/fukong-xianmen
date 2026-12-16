extends SceneTree
func _init():
	call_deferred("run")
func run():
	SaveData.dir = "/tmp/fk-dbg/"; DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.load_settings(); AppSettings._d["qchars"] = false
	var main: Node = load("res://main.gd").new(); root.add_child(main); await process_frame
	var rt: GameRuntime = main.runtime; rt.running = false
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")); rt.sim.step()
	main.go("sect"); var sect = main._cur; var anim: DiscipleAnim = sect.anim; anim.paused = true
	await process_frame
	var cam := root.get_camera_3d()
	for k in anim.chars:
		var ch: Node3D = anim.chars[k]; var br: Dictionary = anim.brains[k]
		cam.global_position = (br.pos as Vector3) + Vector3(0, 3, 4)
		var sk: Skeleton3D = ch.get_node("Armature/Skeleton3D")
		var fb := sk.find_bone("ball_l")
		for i in 8:
			anim.advance(1.0/60.0)
			await process_frame
			var fg := ch.get_meta("foot") as FootGround
			print("lod=", br.get("lod"), " clip=", ch.get_meta("clip"), " pose_ball_l=", sk.get_bone_global_pose(fb).origin, " skpos=", sk.global_position, " chpos=", ch.global_position, " ground=", sect.ground(ch.global_position.x, ch.global_position.z), " off=", fg.last_off, " w=", fg.weight)
		break
	quit()
