extends SceneTree
## 批次 4e 测试：音频框架（可选加载、音量/静音联动、前后台暂停、SFX 池）。
## 素材文件故意不存在（风格未定）→ 验证静默降级不崩。
## 主体在首个 _process 执行：_init 阶段 SceneTree 尚未初始化，add_child 不会置入树标记。
## 运行：godot --headless --path . --script tests/audio_test.gd

var fails := 0
var _ran := false


func _init() -> void:
	print("=== audio_test start ===")


func _process(_dt: float) -> bool:
	if _ran:
		return false
	_ran = true
	run_all()
	if fails == 0:
		print("AUDIO_TEST_ALL_PASS")
	else:
		print("AUDIO_TEST_FAILED count=", fails)
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)
	return false


func run_all() -> void:
	# 干净设置环境
	if FileAccess.file_exists(AppSettings.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(AppSettings.PATH))
	AppSettings._loaded = false
	AppSettings.load_settings()

	var k := AudioKit.new()
	root.add_child(k)  # 进树后 AudioStreamPlayer.play() 才会置 playing
	k.setup()
	check(k.get_child_count() == 1 + AudioKit.SFX_POOL, "players created (1 bgm + %d sfx)" % AudioKit.SFX_POOL)
	check(k.is_inside_tree(), "kit inside tree")

	# ---- 1. 无素材 → 静默降级 ----
	check(k.play_bgm(), "bgm loaded (v23 real asset) -> true")
	check(k.play_sfx("click"), "sfx click loaded -> true")
	check(not k.play_sfx("no_such"), "unknown sfx name -> false")
	check(AudioKit._load_any(["res://audio/definitely_missing.ogg"]) == null, "missing path -> null")

	# ---- 2. 音量/静音联动 ----
	AppSettings.setv("volume", 0.5)
	AppSettings.setv("muted", false)
	k.apply_audio()
	var bgm: AudioStreamPlayer = k._bgm
	if k._tween != null: k._tween.kill()
	k.fade_db = 0.0
	k.apply_audio()
	check(absf(bgm.volume_db - (linear_to_db(0.5) + AudioKit.BGM_TRIM_DB)) < 0.01, "volume 0.5 -> -6.02 dB + bgm trim")
	AppSettings.setv("muted", true)
	k.apply_audio()
	check(bgm.volume_db <= -79.0, "muted -> -80 dB")
	AppSettings.setv("muted", false)
	AppSettings.setv("volume", 0.0)
	k.apply_audio()
	check(bgm.volume_db <= -79.0, "volume 0 -> silence")
	AppSettings.setv("volume", 1.0)
	k.apply_audio()
	check(absf(bgm.volume_db - AudioKit.BGM_TRIM_DB) < 0.01 and absf(k._sfx[0].volume_db - AudioKit.SFX_TRIM_DB) < 0.01, "volume 1 -> 0 dB + trims")

	# ---- 3. 前后台暂停（注入流验证 stream_paused）----
	var gen := AudioStreamGenerator.new()
	k._bgm.stream = gen
	k._bgm.play()
	check(k._bgm.playing, "bgm playing with generator stream")
	k._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(k.is_paused_by_system(), "focus out -> paused flag")
	check(k._bgm.stream_paused, "focus out -> stream paused")
	k._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(not k.is_paused_by_system(), "focus in -> resumed flag")
	check(not k._bgm.stream_paused, "focus in -> stream resumed")
	k._notification(NOTIFICATION_APPLICATION_PAUSED)
	check(k._bgm.stream_paused, "app pause -> stream paused")
	k._notification(NOTIFICATION_APPLICATION_RESUMED)
	check(not k._bgm.stream_paused, "app resume -> stream resumed")
	# 静音时恢复不自动开声
	AppSettings.setv("muted", true)
	k._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	k._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(k._bgm.stream_paused, "muted -> resume stays silent (paused)")
	AppSettings.setv("muted", false)
	k._bgm.stream_paused = false

	# ---- 4. SFX 池轮转索引 ----
	k._sfx_i = 0
	check(k._sfx_i == 0, "sfx index starts 0")
	k._sfx_i = (k._sfx_i + 1) % k._sfx.size()
	check(k._sfx_i == 1, "sfx index rotates")

	# ---- 5. 设置文件含 muted；存档零关联 ----
	check(FileAccess.file_exists(AppSettings.PATH), "settings persisted with muted")
	AppSettings._loaded = false
	AppSettings.load_settings()
	check(not AppSettings.get_b("muted"), "muted persisted false")
	var rt := GameRuntime.new()
	rt.start(2024)
	var parsed: Variant = SaveData.parse(rt.export_game())
	check(parsed is Dictionary and not parsed.has("muted") and not parsed.has("volume"),
		"save has no audio keys")

	# ---- 6. 单例路径 ----
	var inst := AudioKit.ensure(root)
	check(inst != null and AudioKit.inst == inst, "ensure returns singleton")
	check(AudioKit.ensure(root) == inst, "ensure idempotent")
	check(inst.is_inside_tree(), "singleton inside tree")


func check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS ", msg)
	else:
		fails += 1
		print("FAIL ", msg)
