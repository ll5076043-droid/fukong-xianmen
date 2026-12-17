extends SceneTree
## v73：长屏画布尺寸、天气轮换间隔与天色渐变、飞鸟模型与振翅/滑翔节律
var fails := 0
func ok(n: String, c: bool) -> void:
	print(("PASS " if c else "FAIL ") + n)
	if not c: fails += 1

func _init() -> void:
	run.call_deferred()

func run() -> void:
	# 画布：20:9 竖屏 → 720×1600；16:9 → 720×1280；横屏 20:9 → 1600×720
	ok("canvas_20x9", GameUI.canvas_for(Vector2i(1080, 2400)) == Vector2i(720, 1600))
	ok("canvas_16x9", GameUI.canvas_for(Vector2i(1080, 1920)) == Vector2i(720, 1280))
	ok("canvas_land", GameUI.canvas_for(Vector2i(2400, 1080)) == Vector2i(1600, 720))
	ok("canvas_wide", GameUI.canvas_for(Vector2i(1600, 1600)).x >= 720)
	# 天气：非对照模式 150 秒一换
	ok("wx_every", SectSim.WX_EVERY >= 120)
	ok("wx_fade", SkyLook.WX_FADE >= 6.0)
	var a: Dictionary = SkyLook.sample(0.5, "storm", 0.0)
	var b: Dictionary = SkyLook.sample(0.5, "clear")
	ok("dim_override", (a["hor"] as Color).is_equal_approx(b["hor"]))
	# 飞鸟
	ok("bird_files", ResourceLoader.exists(SectScenery.BIRD_FILES[0]) and ResourceLoader.exists(SectScenery.BIRD_FILES[1]))
	var ps: PackedScene = load(SectScenery.BIRD_FILES[0])
	var n := ps.instantiate()
	var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
	ok("bird_clips", ap != null and ap.has_animation("Fly") and ap.has_animation("Glide"))
	n.free()
	ok("mode_flap", SectScenery.bird_mode(0.5, false) == "Fly")
	ok("mode_glide", SectScenery.bird_mode(SectScenery.FLAP + 1.0, false) == "Glide")
	ok("mode_climb", SectScenery.bird_mode(SectScenery.FLAP + 1.0, true) == "Fly")
	var sc := SectScenery.new()
	root.add_child(sc)
	await process_frame
	ok("birds_made", sc.birds.size() == 5 and not sc.cranes.visible)
	for i in 30:
		await process_frame
	var modes := {}
	for b2 in sc.birds:
		modes[str(b2["mode"])] = 1
	ok("birds_animating", modes.has("Fly") or modes.has("Glide"))
	var bn: Node3D = sc.birds[0]["node"]
	ok("bird_aloft", bn.global_position.y > 15.0)
	sc.apply_quality("low")
	ok("low_hides", not (sc.birds[4]["node"] as Node3D).visible and (sc.birds[0]["node"] as Node3D).visible)
	print("R16_SKY_UI_ALL_PASS" if fails == 0 else "R16_SKY_UI_FAIL %d" % fails)
	quit(1 if fails else 0)
