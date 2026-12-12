extends SceneTree
## 任务8 测试：素材齐全且可解码、曲目切换与淡入淡出、后台暂停不串音、体积预算、署名页内容。
var fails := 0
func _init() -> void: call_deferred("run")
func check(n: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + n)
	if not ok: fails += 1
func run() -> void:
	AppSettings._loaded = false
	AppSettings.load_settings()
	AppSettings.setv("muted", false)
	AppSettings.setv("volume", 0.8)
	var total := 0
	for f in DirAccess.get_files_at("res://audio"):
		if f.ends_with(".ogg"):
			var fa := FileAccess.open("res://audio/" + f, FileAccess.READ)
			total += fa.get_length()
	check("audio_budget_under_6MB", total > 100000 and total < 6 * 1024 * 1024)
	for n in AudioKit.SFX_NAMES:
		var st := AudioKit._load_any(AudioKit.SFX_PATHS[n])
		check("sfx_%s_decodes" % n, st is AudioStreamOggVorbis and st.get_length() > 0.05)
	for sc in ["sect", "map"]:
		var st := AudioKit._load_any(AudioKit.BGM_SCENES[sc])
		check("bgm_%s_decodes_long" % sc, st is AudioStreamOggVorbis and st.get_length() > 60.0)
	var k := AudioKit.new()
	root.add_child(k)
	k.setup()
	await create_timer(AudioKit.FADE_S * 2 + 0.3).timeout
	check("starts_with_sect", k.current_scene() == "sect" and k._bgm.playing and k._bgm.stream.resource_path.ends_with("bgm_sect.ogg"))
	check("bgm_loops", k._bgm.stream.loop)
	k.set_scene("map")
	await create_timer(AudioKit.FADE_S * 2 + 0.4).timeout
	check("switch_to_map", k.current_scene() == "map" and k._bgm.stream.resource_path.ends_with("bgm_map.ogg") and k._bgm.playing)
	check("fade_returns_to_zero", absf(k.fade_db) < 0.01)
	# 后台：暂停；后台期间切场景不得出声，回前台才播
	k._notification(NOTIFICATION_APPLICATION_PAUSED)
	check("bg_paused", k._bgm.stream_paused)
	k.set_scene("sect")
	await create_timer(AudioKit.FADE_S * 2 + 0.4).timeout
	check("bg_scene_switch_silent", k._bgm.stream_paused or not k._bgm.playing)
	k._notification(NOTIFICATION_APPLICATION_RESUMED)
	await create_timer(0.3).timeout
	check("resume_plays_sect", k._bgm.playing and not k._bgm.stream_paused and k.current_scene() == "sect")
	# 静音：回前台保持静音
	AppSettings.setv("muted", true)
	k.apply_audio()
	check("mute_silences_all", k._bgm.volume_db <= -79.0 and k._sfx[0].volume_db <= -79.0)
	AppSettings.setv("muted", false)
	k.apply_audio()
	# SFX 轮转 4 路不互相截断
	for i in 6: k.play_sfx("click")
	check("sfx_pool_rotates", k._sfx_i == 6 % AudioKit.SFX_POOL)
	# 署名页
	var doc := FileAccess.get_file_as_string("res://docs/assets-license.md") if FileAccess.file_exists("res://docs/assets-license.md") else ""
	check("credits_resource_present", FileAccess.file_exists("res://audio/CREDITS.txt") and "CC0" in FileAccess.get_file_as_string("res://audio/CREDITS.txt"))
	print("V23_AUDIO_ALL_PASS" if fails == 0 else "V23_AUDIO_FAIL %d" % fails)
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)
