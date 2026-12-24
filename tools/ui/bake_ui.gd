extends SceneTree
## R6 离线烘焙界面素材：
##  1) 图标：game-icons.net 的 SVG（CC BY 3.0，Lorc / Delapouite）→ 渐变上色 + 墨色描边 + 投影 → art/ui/icons/<名>.png
##     灵丹图标 pill.png 由 tools/ui/make_frames.py 自绘（圆丹）
##  2) 建筑缩略图：和场景里同一套模型（ArchGen / Prefab）渲染成透明底 PNG → art/ui/thumbs/<kind>.png
## 用法：xvfb-run godot --path . --rendering-driver opengl3 --rendering-method gl_compatibility -s tools/ui/bake_ui.gd
## ENV ONLY=icons|thumbs 只做一种

const ICON_PX := 128
## [输出名, svg 文件, 上色顶, 上色底]
const ICONS := [
	["stone", "crystal-growth", "bfefff", "4f9fd8"],
	["wood", "log", "e8c08a", "8a5a2e"],
	["herb", "herbs-bundle", "c8f0a0", "4f9a4a"],
	["qi", "vortex", "d8fff2", "5fbfa8"],
	["rep", "laurel-crown", "fff0b0", "c8962e"],
	["map", "mountains", "f4e6c4", "c8a868"],
	["disciples", "meditation", "f4e6c4", "c8a868"],
	["build", "pagoda", "f4e6c4", "c8a868"],
	["events", "scroll-unfurled", "f4e6c4", "c8a868"],
	["records", "book-cover", "f4e6c4", "c8a868"],
	["settings", "cog", "f4e6c4", "c8a868"],
	["menu", "hamburger-menu", "f4e6c4", "c8a868"],
	["sound_on", "sound-on", "f4e6c4", "c8a868"],
	["sound_off", "sound-off", "b9aa8c", "6e604a"],
	["sect", "temple-gate", "f4e6c4", "c8a868"],
	["prod", "herbs-bundle", "f4e6c4", "c8a868"],
	["cult", "lotus", "f4e6c4", "c8a868"],
	["view", "yin-yang", "f4e6c4", "c8a868"],
	# R6c 事务 / 九州 / 任务 / 坊市 页
	["market", "shop", "f4e6c4", "c8a868"],
	["alchemy", "cauldron", "ffd9a8", "c86a2e"],
	["war", "crossed-swords", "ffd0c0", "b8503a"],
	["ally", "shaking-hands", "d8f5c8", "5f9f5a"],
	["auction", "gavel", "fff0b0", "c8962e"],
	["territory", "flying-flag", "f4e6c4", "c8a868"],
	["black", "hood", "d8c8e8", "6a4a8a"],
	["contract", "scroll-quill", "f4e6c4", "c8a868"],
	["explore", "compass", "d8f0ff", "5f8fbf"],
	["mission", "footprint", "f4e6c4", "c8a868"],
	["compete", "trophy-cup", "fff0b0", "c8962e"],
	["siege", "castle", "e8d8c8", "8a6a4a"],
]
const THUMB_PX := 192


func _init() -> void:
	call_deferred("run")


func run() -> void:
	var only := OS.get_environment("ONLY")
	if only == "" or only == "icons":
		bake_icons()
	if only == "" or only == "thumbs":
		await bake_thumbs()
	if only == "" or only == "portraits":
		await bake_portraits()
	print("BAKE_UI_DONE")
	quit()


# ------------------------------------------------------------ 图标 ----
func bake_icons() -> void:
	DirAccess.make_dir_recursive_absolute("res://art/ui/icons")
	for spec in ICONS:
		var svg := FileAccess.get_file_as_string("res://tools/ui/svg/%s.svg" % spec[1])
		var src := Image.new()
		# 512 视框 → 104 像素，四周留给描边和投影
		var err := src.load_svg_from_string(svg, 104.0 / 512.0)
		if err != OK:
			push_error("svg fail " + str(spec[1]))
			continue
		var out := shade_icon(src, Color(spec[2]), Color(spec[3]))
		out.save_png("res://art/ui/icons/%s.png" % spec[0])
	print("icons ", ICONS.size())


static func shade_icon(src: Image, top: Color, bot: Color) -> Image:
	var n := ICON_PX
	var off := Vector2i((n - src.get_width()) / 2, (n - src.get_height()) / 2 - 2)
	var a := PackedFloat32Array()
	a.resize(n * n)
	for y in src.get_height():
		for x in src.get_width():
			a[(y + off.y) * n + x + off.x] = src.get_pixel(x, y).a
	# 描边：半径 3 的圆形膨胀
	var ring := PackedFloat32Array()
	ring.resize(n * n)
	var r := 3
	for y in n:
		for x in n:
			var m := 0.0
			for dy in range(-r, r + 1):
				var yy := y + dy
				if yy < 0 or yy >= n:
					continue
				for dx in range(-r, r + 1):
					var xx := x + dx
					if xx < 0 or xx >= n:
						continue
					var d := sqrt(float(dx * dx + dy * dy))
					if d > float(r) + 0.5:
						continue
					var w := clampf(float(r) + 0.5 - d, 0.0, 1.0)
					m = maxf(m, a[yy * n + xx] * w)
			ring[y * n + x] = m
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ink := Color("1a120b")
	for y in n:
		for x in n:
			var i := y * n + x
			# 投影（右下 3 像素，柔）
			var sh := 0.0
			var sx := x - 3
			var sy := y - 4
			if sx >= 0 and sy >= 0:
				sh = ring[sy * n + sx] * 0.45
			var c := Color(0, 0, 0, sh)
			# 描边
			var ra := ring[i]
			if ra > 0.0:
				c = blend(c, Color(ink, ra))
			var fa := a[i]
			if fa > 0.0:
				var t := float(y - off.y) / 104.0
				var col := top.lerp(bot, clampf(t, 0.0, 1.0))
				# 顶部高光
				if t < 0.35:
					col = col.lerp(Color.WHITE, (0.35 - t) * 0.5)
				c = blend(c, Color(col, fa))
			img.set_pixel(x, y, c)
	return img


static func blend(dst: Color, src: Color) -> Color:
	var oa := src.a + dst.a * (1.0 - src.a)
	if oa <= 0.0:
		return Color(0, 0, 0, 0)
	var rgb := (Vector3(src.r, src.g, src.b) * src.a + Vector3(dst.r, dst.g, dst.b) * dst.a * (1.0 - src.a)) / oa
	return Color(rgb.x, rgb.y, rgb.z, oa)


# ------------------------------------------------------------ 缩略图 ----
func bake_thumbs() -> void:
	DirAccess.make_dir_recursive_absolute("res://art/ui/thumbs")
	var sect_script: Script = load("res://scenes/sect.gd")
	var models: Dictionary = sect_script.get_script_constant_map()["MODELS"]
	var B: Dictionary = SectSim.load_data()["B"]
	var vp := SubViewport.new()
	vp.size = Vector2i(THUMB_PX * 2, THUMB_PX * 2)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.82, 0.8, 0.78)
	env.environment.ambient_light_energy = 0.75
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-38), 0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.95, 0.86)
	vp.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(-20), deg_to_rad(140), 0)
	fill.light_energy = 0.35
	fill.light_color = Color(0.75, 0.82, 1.0)
	vp.add_child(fill)
	var cam := Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	cam.current = true
	var holder := Node3D.new()
	vp.add_child(holder)
	var count := 0
	for kind in B:
		for c in holder.get_children():
			holder.remove_child(c)
			c.free()
		var mi := MeshInstance3D.new()
		var fk: int = sect_script.flora_kind(kind)
		var gk: String = sect_script.variant_of(kind, 1, 0)
		if fk >= 0:
			mi.mesh = Flora.tree_mesh(fk, 0)
		elif gk != "":
			mi.mesh = GlbKit.mesh(gk)   # v96：有实景模型的建筑，图标也用实景模型
		elif ArchGen.has(kind):
			mi.mesh = ArchGen.mesh(kind, 1)
		else:
			var model: String = models.get(kind, "hall_small")
			mi.mesh = Prefab.get_mesh(model)
			mi.transform = Prefab.place(model, float(B[kind]["s"]) * 1.9, Vector3.ZERO, 0.0, true)
		if mi.mesh == null:
			continue
		holder.add_child(mi)
		var bb: AABB = mi.transform * mi.mesh.get_aabb()
		if kind == "beast":
			# v60：灵兽园缩略图带上瑞兽
			var pets := SectPets.new()
			holder.add_child(pets)
			var q := pets.make_qilin()
			pets.add_child(q)
			q.scale = Vector3.ONE * pets.fit_scale(q)
			q.position = Vector3(0, 0.092, 0)
			q.rotation.y = 0.6
			var qap := pets._ap(q)
			if qap != null:
				qap.play("AnimalArmature|Idle")
		var ctr := bb.get_center()
		var rad := bb.size.length() * 0.5
		var dir := Vector3(0.62, 0.52, 0.86).normalized()
		var d := rad / sin(deg_to_rad(cam.fov * 0.5)) * 1.0
		cam.position = ctr + dir * d
		cam.look_at(ctr + Vector3(0, -bb.size.y * 0.04, 0), Vector3.UP)
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(THUMB_PX, THUMB_PX, Image.INTERPOLATE_LANCZOS)
		img.save_png("res://art/ui/thumbs/%s.png" % kind)
		count += 1
	print("thumbs ", count)


# ------------------------------------------------------------ 弟子头像 ----
## 男 / 女 × 三档道袍色（与场景 DiscipleAnim.ROBE_COLS 一致）→ art/ui/portraits/<g>_<r>.png，半身像
func bake_portraits() -> void:
	DirAccess.make_dir_recursive_absolute("res://art/ui/portraits")
	if not DiscipleAnim.char_assets():
		push_error("char assets missing")
		return
	var px := 160
	var vp := SubViewport.new()
	vp.size = Vector2i(px * 2, px * 2)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.82, 0.8)
	env.environment.ambient_light_energy = 0.7
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-25), deg_to_rad(30), 0)
	key.light_energy = 1.4
	key.light_color = Color(1.0, 0.94, 0.85)
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(deg_to_rad(-15), deg_to_rad(200), 0)
	rim.light_energy = 0.6
	rim.light_color = Color(0.7, 0.8, 1.0)
	vp.add_child(rim)
	var cam := Camera3D.new()
	cam.fov = 26.0
	vp.add_child(cam)
	cam.current = true
	var lib: AnimationLibrary = DiscipleAnim._char_lib
	for g in 2:
		for r in DiscipleAnim.ROBE_COLS.size():
			var ch: Node3D = (DiscipleAnim._char_scenes[g] as PackedScene).instantiate()
			vp.add_child(ch)
			ch.rotation.y = deg_to_rad(-18)
			var col: Array = DiscipleAnim.ROBE_COLS[r]
			for mi in ch.find_children("Robe", "MeshInstance3D", true, false):
				var gi := mi as GeometryInstance3D
				gi.set_instance_shader_parameter("robe_col", col[0])
				gi.set_instance_shader_parameter("trim_col", col[1])
				gi.set_instance_shader_parameter("sash_col", col[2])
			var ap := AnimationPlayer.new()
			ch.add_child(ap)
			ap.add_animation_library("", lib)
			ap.play("Idle_Loop")
			ap.seek(0.6, true)
			# 模型约 1.82 m：取胸口以上
			var head := Vector3(0, 1.5, 0)
			cam.position = head + Vector3(0.0, 0.08, 1.75)
			cam.look_at(head + Vector3(0, -0.04, 0), Vector3.UP)
			for i in 6:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(px, px, Image.INTERPOLATE_LANCZOS)
			img.save_png("res://art/ui/portraits/%d_%d.png" % [g, r])
			vp.remove_child(ch)
			ch.free()
	print("portraits done")
