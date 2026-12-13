extends SceneTree
## R5b 收尾：震屏、冲击波、天灯 / 萤火、画风切换、本版更新卡。
var fails := 0


func ok(c: bool, m: String) -> void:
	if c:
		print("OK ", m)
	else:
		fails += 1
		print("FAIL ", m)


func _init() -> void:
	run.call_deferred()


func run() -> void:
	SaveData.dir = "/tmp/r5b-fx/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var style0 := AppSettings.get_s("style")
	var shake0 := AppSettings.get_b("shake")
	AppSettings.setv("style", "classic")
	AppSettings.setv("shake", true)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var ui: GameUI = main.ui
	var sect: Node = main._cur
	var vfx: SectVfx = sect.vfx
	var post: PostFx = sect.post
	ok(post != null and vfx.post == post, "post fx layer attached")
	ok(post.layer > 0 and post.layer < 5, "post layer below UI (ui layer 5)")
	ok(not post.rect.visible, "classic style + no shock = post pass hidden")
	ok(post.rect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "post never eats taps")
	# ---- 设置键 ----
	AppSettings.setv("style", "bogus")
	ok(AppSettings.get_s("style") == "classic", "bad style clamps to classic")
	ok(AppSettings.STYLES == PostFx.STYLES, "style lists match")
	# ---- 画风 ----
	for st in PostFx.STYLES:
		AppSettings.setv("style", st)
		post._poll = 0.0
		await process_frame
		ok(post.style == st and int(post.mat.get_shader_parameter("mode")) == PostFx.style_index(st), "style applied live: " + st)
		ok(post.rect.visible == (st != "classic"), "post visible only when needed: " + st)
	AppSettings.setv("style", "classic")
	post._poll = 0.0
	await process_frame
	# ---- 冲击波 ----
	var c: Orbit = vfx.cam()
	ok(c != null, "orbit camera found")
	var f0 := post.fired
	vfx.shock(c.target, 1.0, 0.5)
	ok(post.fired == f0 + 1 and post.rect.visible, "shock shows post pass")
	await process_frame
	var sh0: Vector4 = post.mat.get_shader_parameter("sh0")
	ok(sh0.z > 0.0 and sh0.w > 0.0, "shock params live")
	await create_timer(0.8).timeout
	await process_frame
	ok(post.shocks.is_empty() and not post.rect.visible, "shock expires and pass hides")
	for i in 5:
		post.shock(Vector2(100, 100), 1.0)
	ok(post.shocks.size() == PostFx.MAX_SHOCK, "shock count capped")
	# ---- 震屏 ----
	await create_timer(1.5).timeout
	await process_frame
	var s0 := c.shakes
	var p0 := c.global_position
	vfx.shake(0.8, 0.5)
	await process_frame
	await process_frame
	ok(c.shakes == s0 + 1, "shake counted")
	ok(c.global_position.distance_to(p0) > 0.001, "camera offset while shaking")
	await create_timer(0.8).timeout
	await process_frame
	c.apply()
	var p1 := c.global_position
	await process_frame
	ok(c.global_position.distance_to(p1) < 0.01, "camera settles after shake")
	AppSettings.setv("shake", false)
	var s1 := c.shakes
	var f1 := post.fired
	vfx.shake(1.0)
	vfx.shock(c.target)
	ok(c.shakes == s1 and post.fired == f1, "shake setting off disables shake + shock")
	AppSettings.setv("shake", true)
	# ---- 里程碑特效带震屏 / 冲击波 ----
	var k0 := int(vfx.fired.get("shock", 0))
	vfx.fx_sect_level()
	vfx.fx_tide()
	ok(int(vfx.fired.get("shock", 0)) >= k0 + 2 and int(vfx.fired.get("shake", 0)) >= 2, "sect level + tide shake and shock")
	# ---- 天灯 / 萤火 ----
	ok(vfx.lanterns != null and vfx.fireflies != null, "lantern + firefly emitters exist")
	ok(load("res://art/fx/sky_lantern.png") != null, "lantern texture")
	ok(SectVfx.night_fx_state(true, "clear", false)["lanterns"] and SectVfx.night_fx_state(true, "clear", false)["fireflies"], "clear night: both")
	ok(not SectVfx.night_fx_state(false, "clear", false)["lanterns"] and not SectVfx.night_fx_state(false, "clear", false)["fireflies"], "day: none")
	ok(SectVfx.night_fx_state(false, "clear", true)["lanterns"], "tide: lanterns by day")
	ok(not SectVfx.night_fx_state(true, "rain", true)["lanterns"] and not SectVfx.night_fx_state(true, "storm", false)["fireflies"], "rain: none")
	ok(vfx.lanterns.amount >= 5 and vfx.fireflies.amount >= 20, "emitter amounts by quality")
	# ---- 设置页 ----
	ui.open_page("settings")
	await process_frame
	ok(ui.content.find_child("StyleCard", true, false) != null, "style card")
	var so: OptionButton = ui.content.find_child("style_opt", true, false)
	ok(so != null and so.item_count == PostFx.STYLES.size(), "style options")
	ok(ui.content.find_child("shake_cb", true, false) != null, "shake checkbox")
	ok(ui.content.find_child("WhatsNewCard", true, false) != null, "whats new card")
	so.select(1)
	so.item_selected.emit(1)
	ok(AppSettings.get_s("style") == "ink", "picking 水墨 saves style")
	ui.close()
	AppSettings.setv("style", style0 if style0 in AppSettings.STYLES else "classic")
	AppSettings.setv("shake", shake0)
	AppSettings.setv("style", "classic")
	if fails == 0:
		print("R5B_FX_ALL_PASS")
	AudioKit.quit_tree(self)
