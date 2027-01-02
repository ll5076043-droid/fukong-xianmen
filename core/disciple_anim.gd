class_name DiscipleAnim
extends Node3D
## v34：弟子动起来。只读游戏状态（job / isl / away / rank / realm），不改存档、不用游戏随机数。
## 每个弟子一个小「大脑」：按当前差事选目的地，走过去（一颠一颠、左右摆、转身），到了做对应动作：
##   work 执役：走到所属建筑正门前弯腰干活（灵田、灵林蹲着干）
##   cult 修炼：去练功场、演武场、聚灵阵、藏经阁、传功殿、洞府周围打坐（没有就在大殿前），身上冒灵光
##   secl 闭关：在洞府（没有就在大殿）前打坐，灵光更浓
##   idle 待命：在本岛空地上闲逛、停一停再走
## 路太远、要跨岛、或直线会穿过建筑时，改为御剑飞行（离地前倾，脚下飞剑，身后拖蓝光）。
## 绘制：三种弟子各一个 MultiMesh、飞剑一个、灵光点一个，共 5 次绘制，每帧只改实例变换。

const WALK_SPEED := 1.05     # R5：按动作原始步幅（约 0.71 格/秒）配速，脚不再打滑
## R5 小跑：路程超过 JOG_DIST 的地面赶路换小跑（长老不跑），起步先走后跑、快到时收回走
const JOG_SPEED := 3.2
## R5 多人错峰：同一次结算里一批人换岗时不再同一帧动身（按种子错开 STAGGER_MIN..STAGGER_MAX 秒，
## 长老最后动身）；每人走速按种子在 PACE_SPREAD 内浮动（动画按实际速度配步幅，不打滑）；
## 迎面或并行的行人在 LANE_R 内互相让出侧向车道，起点终点处让位归零，不偏离工位。
const STAGGER_BATCH := 3
const STAGGER_MIN := 0.15
const STAGGER_MAX := 2.4
const PACE_SPREAD := 0.1
const LANE_R := 3.0   # v87：迎面两人同时起步时 1.5 来不及让开
const LANE_MAX := 0.38
const LANE_RATE := 2.2
const JOG_DIST := 5.0
const JOG_ON := 1.6
const JOG_OFF := 1.35
const WALK_NATIVE := 0.71    # Walk_Loop 1.0 倍速时支撑脚后扫的世界速度（实测 1.05×CH_SCALE）
const CARRY_NATIVE := 0.51   # 重制 M4：Walk_Carry_Loop 步幅只有 Walk_Loop 的约 0.72（球骨实测），原来按 0.71 配速，端东西走时脚往后滑
const JOG_NATIVE := 4.0      # Jog_Fwd_Loop 同上：着地只占 0.13s，支撑段约 6.0/s×CH_SCALE
## R5 行礼/社交：两名闲着的弟子相距 SOC_R 内会转身相对、拱手行礼（Bow），再交谈几秒后各自散开；
## 闲着的弟子身旁 ELDER_R 内有长老，转向长老行礼。每人行礼后冷却 SOC_COOL 秒，避免一群人反复作揖。
const SOC_R := 2.4
const ELDER_R := 3.2
const SOC_COOL := 25.0
const SOC_SCAN := 0.5
const BOW_LEN := 2.2
var _soc_scan := 0.0
var _clock := 0.0
## R5 打坐过渡：入坐先屈膝下蹲（SIT_CROUCH 秒）再盘腿；起身先蹲起（RISE_CROUCH）再站直，RISE_T 后才出发
const SIT_CROUCH := 0.55
const RISE_CROUCH := 0.45
const RISE_T := 0.95
## 脚底接地关掉的片段：盘腿、跪地、蹲、坐着时两脚不按站姿落地
const NO_FOOT_CLIPS := ["Jog_Fwd_Loop", "Meditate_Loop", "Sitting_Idle_Loop", "Fixing_Kneeling", "Crouch_Idle_Loop", "Farm_PlantSeed", "Farm_Harvest"]
const WALK_ACCEL := 6.0      # 世界单位/秒²；短程用三角速度曲线，长程中间保持匀速
const WORK_SETTLE := 0.20
const FIELD_CYCLE := [&"Farm_PlantSeed", &"Farm_Watering", &"Farm_Harvest"]
## R5 采药：收完一茬，抱着灵药走到田边 CARRY_D 处放下（PickUp_Table），空手走回再开始下一轮。
const CARRY_D := 1.4
const CARRY_OUT := 1.8       # 走出去
const CARRY_DROP := 0.8      # 弯腰放下
const CARRY_T := 4.4         # 含走回
## R5 炼丹：抓药 -> 投药入炉 -> 运功催火（炉口火星） -> 蹲下看火，两位丹师错开半轮。
const ALCH_CYCLE := [["PickUp_Table", 1.6], ["Interact", 2.0], ["Spell_Simple_Idle_Loop", 4.2], ["Crouch_Idle_Loop", 2.9]]
const ALCH_FIRE := 2
const ALCH_DROP := 1
const FLY_SPEED := 9.0
const FLY_RISE := 3.2
## R5 御剑落地：飞行末端悬停 LAND_H 高处、水平速度归零；land 段内先缓降接地（垂直速度两端为 0），
## 再收势收剑（LAND_TOUCH 之后剑缩小消失），然后进入 settle 转身对准工位，站稳后开工。
const LAND_H := 0.45
const LAND_T := 0.75
const LAND_TOUCH := 0.6
const FLY_PITCH := 0.12
## 飞剑本是给旧简模（SCALE 1.3）做的，真人比例角色脚下按这个比例缩，剑长约 0.8 格
const SWORD_CHAR_K := 0.5
## R5 原地转身：限速转身（不再整个人瞬间旋过去），转角大时原地踏步；闲置时换姿势、偶尔四顾
const TURN_RATE := 4.0
const WALK_TURN_K := 16.0   # 重制 M4：走路转向更干脆（原 10）；实测转得越慢、边走边拧的帧越多，支撑脚越滑
const TURN_ON := deg_to_rad(20.0)
const TURN_OFF := deg_to_rad(6.0)
## 重制 M4：闲站不再蹲着埋头（蹲姿头垂到胸前，近看只见头顶），换成站着掐诀；个数不变，随机数消耗不变
const IDLE_SET := ["Idle_Loop", "Idle_FoldArms_Loop", "Idle_Loop", "Yes", "Idle_FoldArms_Loop", "Spell_Simple_Idle_Loop"]
const SCALE := 1.3          # 远景下看得清（建筑约 1.9 格宽）
const FAR := 16.0
const SPARK_MAX := 96
const RANKS := ["disciple_outer", "disciple_inner", "disciple_true"]
const CULT_TYPES := ["train", "arena", "array", "library", "chuangong", "cave", "resonance", "corridor"]
const CROUCH_TYPES := ["field", "wood", "beast"]

var sect: Node3D            # scenes/sect.gd：ground(x,z)、_isl_tiles、runtime
var runtime: GameRuntime
var brains: Dictionary = {}  # seed(float) -> Dictionary
var _mm: Dictionary = {}     # rank model -> MultiMeshInstance3D
var _sword: MultiMeshInstance3D
var _spark: MultiMeshInstance3D
var _sparks: Array = []      # [pos, vel, life, max, color]
var _occ: Dictionary = {}
var _bld_occ: Dictionary = {} # Vector2i -> building id
var _land: Dictionary = {}    # 所有已拥有岛的格子（走路不出岛）
var _plan_key := 0
var _rng := RandomNumberGenerator.new()
var paused := false          # 测试用：冻结
var step_scale := 1.0        # 低画质时可降频
var _acc := 0.0

## R3：真人比例骨架角色（Quaternius 身体 + 自建道袍 + UAL 动作），在时才用；否则退回上面的 Q 版 MultiMesh。
const CH_SCALE := 0.68       # 1.82 m 的模型缩到约 1.24 格，和殿宇门洞相称
const CH_NEAR := 36.0        # 近景全速，中景仅将骨骼采样降至约 30 Hz
const CH_FAR := 84.0         # 更远用真人比例简模，复用三组 MultiMesh
const CH_MARGIN := 4.0
var _buildings: Dictionary = {} # 按 id 查差事，避免每帧遍历所有建筑
const ROBE_COLS := [
	[Color(0.48, 0.62, 0.72), Color(0.30, 0.45, 0.60), Color(0.35, 0.52, 0.40)],
	[Color(0.86, 0.87, 0.88), Color(0.30, 0.48, 0.72), Color(0.28, 0.42, 0.66)],
	[Color(0.90, 0.87, 0.80), Color(0.78, 0.60, 0.25), Color(0.66, 0.22, 0.18)]]
const WORK_CLIPS := {"wood": ["TreeChopping_Loop"], "mine": ["Fixing_Kneeling"],
	"forge": ["Fixing_Kneeling"], "beast": ["Crouch_Idle_Loop"], "alchemy": ["Interact", "PickUp_Table"], "market": ["Idle_Talking_Loop"],
	"library": ["PickUp_Table"], "pond": ["Farm_Watering"], "crystal": ["Fixing_Kneeling"]}
const SWORD_TYPES := ["train", "arena"]
static var _char_scenes: Array = []
static var _hd_scenes: Array = []
static var HD := true   # 旧模型专项测试置 false   # v94：mint.gg 古装人物自绑骨架（弟子用）；长老、掌门仍用旧模型
static var _char_lib: AnimationLibrary = null
static var _chars_tried := false
var use_chars := false
var chars: Dictionary = {}   # seed -> Node3D（带 AnimationPlayer）
var combat: Node = null      # R4：守山进行中（SectDefense），弟子持剑戒备、出剑时转向灵兽


static func char_assets() -> bool:
	if not _chars_tried:
		_chars_tried = true
		if ResourceLoader.exists("res://models/chars/disciple_m.scn") and ResourceLoader.exists("res://models/chars/anims.res"):
			_char_scenes = [load("res://models/chars/disciple_m.scn"), load("res://models/chars/disciple_f.scn")]
			if ResourceLoader.exists("res://models/chars/disciple_m_hd.scn") and ResourceLoader.exists("res://models/chars/disciple_f_hd.scn"):
				_hd_scenes = [load("res://models/chars/disciple_m_hd.scn"), load("res://models/chars/disciple_f_hd.scn")]
			_char_lib = load("res://models/chars/anims.res")
			# 素材库没有行礼：tools/bake_bow.gd 烘焙的拱手礼并入同一库（只加一次，共享缓存资源）
			if _char_lib != null and not _char_lib.has_animation("Bow") and ResourceLoader.exists("res://models/chars/anim_bow.res"):
				var extra: AnimationLibrary = load("res://models/chars/anim_bow.res")
				_char_lib.add_animation("Bow", extra.get_animation("Bow"))
	return _char_lib != null and _char_scenes.size() == 2 and _char_scenes[0] != null and _char_scenes[1] != null


## 旧版打包的角色省略了默认父骨架路径。4.7 读到的是空路径：骨头在动，网格却没有蒙皮引用。
## 仅在实例化时补全缺省值，保留资源内已有的显式绑定，不产生逐帧开销。
static func instantiate_character(g: int, hd := true) -> Node3D:
	hd = hd and HD
	if not char_assets():
		push_error("Character assets unavailable")
		return null
	var src: Array = _hd_scenes if hd and _hd_scenes.size() == 2 else _char_scenes
	var ch: Node3D = (src[g] as PackedScene).instantiate()
	# 重制 M4：标明新模型（自带发髻、男弟子自带佩剑），CharDress 据此不再叠旧发髻 / 步摇（原来漏标，女弟子步摇悬在头外）
	ch.set_meta("hd", src == _hd_scenes)
	var sk := ch.get_node("Armature/Skeleton3D") as Skeleton3D
	for child in sk.get_children():
		var part := child as MeshInstance3D
		if part != null and part.skin != null and part.skeleton.is_empty():
			part.skeleton = NodePath("..")
	return ch


## 新建一个角色：男女按种子交替；道袍颜色按品级。
func _make_char(key: float, rank: int) -> Node3D:
	var g := int(absf(key) * 1000.0) % 2
	var ch := instantiate_character(g)
	ch.name = "Char_%d" % chars.size()
	add_child(ch)
	var ap := AnimationPlayer.new()
	ap.name = "AP"
	ch.add_child(ap)
	ap.add_animation_library("", _char_lib)
	ap.playback_default_blend_time = 0.25
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var fg := FootGround.attach(ch.get_node("Armature/Skeleton3D") as Skeleton3D, _ground_at)
	ch.set_meta("foot", fg)
	ch.set_meta("rank", -1)
	ch.set_meta("clip", "")
	ch.set_meta("key", key)
	ch.set_meta("g", g)
	_paint(ch, rank)
	return ch


## v60：打坐时鞋子会从袍摆里穿出来（盘腿姿势），打坐期间把鞋面收起，脚当作藏在袍下
const TUCK_CLIPS := ["Meditate_Loop", "Jog_Fwd_Loop"]  # 小跑后踢腿会把鞋甩出袍摆，跑动时脚收在袍下
static var _hide_mat: ShaderMaterial
static func hide_material() -> ShaderMaterial:
	if _hide_mat == null:
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled;\nvoid vertex() { VERTEX = vec3(0.0); }\nvoid fragment() { ALBEDO = vec3(0.0); }\n"
		_hide_mat = ShaderMaterial.new()
		_hide_mat.shader = sh
	return _hide_mat


static func tuck_feet(ch: Node3D, on: bool) -> void:
	for mi in ch.find_children("Body", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh != null and m.mesh.get_surface_count() > 1:
			m.set_surface_override_material(1, hide_material() if on else null)
	# R5 新模型的鞋是独立网格：收脚时隐藏；放开由 _hides_shoes 按片段决定
	var shoes := ch.get_node_or_null("Armature/Skeleton3D/Shoes") as MeshInstance3D
	if shoes != null and on:
		shoes.visible = false
	ch.set_meta("tucked", on)


func _paint(ch: Node3D, rank: int) -> void:
	var r := 2 if rank >= 3 else (1 if rank >= 2 else 0)
	if int(ch.get_meta("rank")) == r:
		return
	ch.set_meta("rank", r)
	# v80：配色、衣纹、发式、背剑、佩饰按种子各不相同（CharDress）
	CharDress.dress(ch, float(ch.get_meta("key", 0.0)), int(ch.get_meta("g", 0)), r)


## 当前状态 -> 动作片段名
func clip_of(br: Dictionary) -> String:
	var mode := str(br["mode"])
	var act := str(br["act"])
	var k := int(absf(float(br.get("yaw0", 0.0))) * 7.0)
	if br.has("shoot_t"):
		return "Spell_Simple_Shoot"
	if mode == "rise":
		return "Crouch_Idle_Loop" if float(br.get("rise_t", 0.0)) < RISE_CROUCH else "Idle_Loop"
	if br.has("social") and mode == "arrive" and combat == null:
		var so: Dictionary = br["social"]
		var st := float(so["t"])
		if st < 0.0:
			return "Walk_Loop" if br.get("turning", false) else "Idle_Loop"   # 还在转身相对
		if st < BOW_LEN:
			return "Bow"
		return "Idle_Talking_Loop" if int(so["role"]) == 0 else ("Yes" if fmod(st, 5.0) > 3.0 else "Idle_FoldArms_Loop")
	if combat != null and mode == "arrive":
		return "Sword_Idle"
	if mode == "walk":
		if br.get("jogging", false):
			return "Jog_Fwd_Loop"
		return "Walk_Formal_Loop" if int(br["rank"]) >= 2 else "Walk_Loop"
	if mode == "fly":
		return "Idle_FoldArms_Loop"
	if mode == "land":
		return "Idle_FoldArms_Loop" if land_u(br) < LAND_TOUCH else "Idle_Loop"
	if br.get("turning", false) and (mode == "settle" or mode == "arrive") and not br.has("carry_t"):
		return "Walk_Formal_Loop" if int(br["rank"]) >= 2 else "Walk_Loop"
	if mode == "settle":
		return "Idle_Loop"
	if act == "work":
		var ty := str(_bld(int(br["plan"].get("bid", -1))).get("type", ""))
		if ty == "field":
			if br.has("carry_t"):
				var ct := float(br["carry_t"])
				if br.get("carry_turn", false):
					return "Walk_Carry_Loop" if ct <= 0.0 else "Walk_Loop"
				return "Walk_Carry_Loop" if ct < CARRY_OUT else ("PickUp_Table" if ct < CARRY_OUT + CARRY_DROP else "Walk_Loop")
			return FIELD_CYCLE[int(br.get("field_step", 0))]
		if ty == "alchemy" and br.has("alch_step"):
			return str(ALCH_CYCLE[int(br["alch_step"])][0])
		var opts: Array = WORK_CLIPS.get(ty, ["Interact", "Idle_Talking_Loop"])
		return str(opts[k % opts.size()])
	if act == "cult":
		var ty2 := str(_bld(int(br["plan"].get("bid", -1))).get("type", ""))
		if ty2 in SWORD_TYPES:
			return ["Sword_Regular_Combo", "Sword_Attack", "Spell_Simple_Idle_Loop"][k % 3]
		return _sit_clip(br)
	if act == "secl":
		return _sit_clip(br)
	if act == "idle" and br.has("idle_clip"):
		return str(br["idle_clip"])
	return ["Idle_Loop", "Idle_FoldArms_Loop", "Idle_Talking_Loop", "Idle_Loop"][k % 4]


## 角色的变换：只转身，飞行时前倾、立在剑上。
func char_xf(br: Dictionary) -> Transform3D:
	var p: Vector3 = br["pos"]
	var yaw := float(br["yaw"])
	if combat != null and br.has("aim"):
		var aim: Vector3 = br["aim"]
		yaw = atan2(aim.x - p.x, aim.z - p.z)
	var pitch := 0.0
	var y := 0.0
	if str(br["mode"]) == "fly":
		y = (0.06 + sin(float(br["phase"])) * 0.06) * fly_fade(br)
		pitch = FLY_PITCH
	elif str(br["mode"]) == "land":
		pitch = FLY_PITCH * (1.0 - _smooth(land_u(br) / LAND_TOUCH))
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	return Transform3D(basis.scaled(Vector3.ONE * CH_SCALE * float(br.get("hk", 1.0))), p + Vector3(0, y, 0))


## 只给骨架降频，不改变走路速度。错开中景更新帧，切动作或从远景回来时立即采样。
func _write_char(br: Dictionary, ch: Node3D, t: Transform3D, distance: float, dt: float) -> void:
	var last := int(br.get("lod", 0))
	var near_limit := CH_NEAR + (CH_MARGIN if last == 0 else -CH_MARGIN)
	var far_limit := CH_FAR + (-CH_MARGIN if last == 2 else CH_MARGIN)
	var lod := 0 if distance < near_limit else (2 if distance > far_limit else 1)
	br["lod"] = lod
	if last != lod:
		ch.visible = lod != 2
	ch.transform = t
	# R14 发丝衣摆：只在近景算弹簧；进出近景时清零，远处的位移不当成猛加速
	if lod == 0:
		if last != 0:
			ClothSway.reset(ch)
		ClothSway.step(ch, dt)
	elif last == 0:
		ClothSway.reset(ch)
	if lod != 2:
		ClothSway.feet(ch)
	_paint(ch, int(br["rank"]))
	var ap: AnimationPlayer = ch.get_node("AP")
	var clip := clip_of(br)
	var previous := str(ch.get_meta("clip"))
	var changed := previous != clip
	var switching := changed or (last == 2 and lod != 2)
	var resume_field := switching and br.has("field_step") and clip in FIELD_CYCLE and not br.has("carry_t")
	var resume_alch := switching and br.has("alch_step") and clip == str(ALCH_CYCLE[int(br.get("alch_step", 0))][0])
	if switching:
		# 隐藏期间不累积混合轨道；拉近时直接采样当前动作，不能混入旧姿势。
		# 同一段动作切回近景时保留进度，避免所有弟子同时从第 0 帧重播。
		var resume_at := 0.0 if changed else ap.current_animation_position
		if last == 2 or lod == 2:
			ap.stop(true)
		var blend := 0.0
		if last != 2 and lod != 2 and not previous.is_empty():
			if previous == "Crouch_Idle_Loop" and clip == "Meditate_Loop":
				blend = 0.5   # 蹲到底再慢慢盘腿坐下
			elif previous == "Meditate_Loop" and clip == "Crouch_Idle_Loop":
				blend = 0.4   # 撒手、抽腿蹲起
			elif previous == "Crouch_Idle_Loop" and (clip == "Idle_Loop" or str(br["mode"]) == "rise"):
				blend = 0.4
			elif clip == "Crouch_Idle_Loop" and meditates(br):
				blend = 0.35  # 站姿屈膝下蹲
			elif clip == "Meditate_Loop" or previous == "Meditate_Loop":
				blend = 0.42
			elif clip.begins_with("Walk_") or previous.begins_with("Walk_"):
				blend = 0.14
			else:
				blend = ap.playback_default_blend_time
		# 深屈膝时袍底与独立鞋面可能分离，按实拍确认的片段切换。
		if changed:
			var shoes := ch.get_node_or_null("Armature/Skeleton3D/Shoes") as MeshInstance3D
			if shoes != null:
				shoes.visible = not _hides_shoes(clip)
			tuck_feet(ch, clip in TUCK_CLIPS)
		ch.set_meta("clip", clip)
		ap.play(clip, blend)
		if resume_field:
			# 田务按工序而非种子取相位；返回近景时恢复到当前工序的时间。
			resume_at = float(br.get("field_time", 0.0))
		elif resume_alch:
			resume_at = fmod(float(br.get("alch_time", 0.0)), maxf(0.01, _char_lib.get_animation(clip).length))
		elif changed:
			# 多人错峰：种子 + 片段名一起散列，同片段的人不同拍，同一人换片段也不总从同一处起
			var offset := fposmod(sin(float(br["yaw0"]) * 12.9898 + float(clip.hash() % 997) * 0.731) * 43758.5453, 1.0)
			resume_at = offset * ap.current_animation_length
		ap.seek(resume_at, false)
	var fg := ch.get_meta("foot", null) as FootGround
	if fg != null:
		var m := str(br["mode"])
		fg.want = lod == 0 and not clip in NO_FOOT_CLIPS and (m == "walk" or m == "settle" or m == "arrive" or (m == "land" and land_u(br) >= LAND_TOUCH))
		fg.active = fg.want or fg.weight > 0.0
		fg.ik.active = fg.active
		fg.post.active = fg.active
	if lod == 2:
		br["anim_dt"] = 0.0
		return
	var elapsed := dt if changed else float(br.get("anim_dt", 0.0)) + dt
	if lod == 1:
		const PERIOD := 1.0 / 30.0
		var phase := float(br.get("sample_phase", fposmod(float(br["yaw0"]), PERIOD))) + dt
		br["sample_phase"] = fmod(phase, PERIOD)
		if not changed and last != 2 and phase < PERIOD:
			br["anim_dt"] = elapsed
			return
	br["anim_dt"] = 0.0
	if str(br["mode"]) == "walk":
		var native := JOG_NATIVE if clip == "Jog_Fwd_Loop" else (CARRY_NATIVE if clip == "Walk_Carry_Loop" else WALK_NATIVE)
		ap.speed_scale = maxf(0.6 if clip == "Jog_Fwd_Loop" else 0.25, float(br.get("walk_speed", WALK_SPEED)) / native)
	elif br.get("turning", false):
		ap.speed_scale = 0.7
	else:
		ap.speed_scale = 1.0
	ap.advance(0.0 if resume_field else elapsed)


static func _hides_shoes(clip: String) -> bool:
	# 宗门近景：盘腿、播种和采收时独立鞋面露在长袍轮廓之外；走路、浇水仍保留。
	return clip in ["Meditate_Loop", "Farm_PlantSeed", "Farm_Harvest", "Jog_Fwd_Loop"]


## 远景真人剪影与近景同高（约 1.24），避免切成大头 Q 版后人物突然变大。
static func distant_mesh(rank: int) -> ArrayMesh:
	return ArchGen.build("distant_disciple#%d" % rank, func():
		var colors: Array = ROBE_COLS[rank]
		ArchGen.cyl(Vector3.ZERO, 0.18, 0.58, colors[0], 6, 0.105)
		ArchGen.cyl(Vector3.UP * 0.58, 0.11, 0.42, colors[0], 6, 0.15)
		ArchGen.cyl(Vector3.UP * 0.56, 0.116, 0.06, colors[2], 6)
		for side in [-1.0, 1.0]:
			ArchGen.cyl(Vector3(side * 0.15, 0.57, 0.035), 0.07, 0.38, colors[1], 5, 0.05)
		ArchGen.cyl(Vector3.UP * 1.0, 0.085, 0.14, Color(0.94, 0.76, 0.61), 6)
		ArchGen.cyl(Vector3.UP * 1.12, 0.10, 0.12, Color(0.13, 0.10, 0.09), 6, 0.045)
	, true)


static func robe_mesh(rank: int) -> ArrayMesh:
	return ArchGen.build("disciple#%d" % rank, func(): _build_disciple(rank), true)


static func sword_mesh() -> ArrayMesh:
	return ArchGen.build("flying_sword", func(): _build_sword(), true)


static func _build_sword() -> void:
	ArchGen.box(Vector3(0, 0, 0.05), 0.05, 0.025, 0.62, Color(0.86, 0.90, 0.95))
	ArchGen.box(Vector3(0, 0.025, 0.05), 0.012, 0.012, 0.6, Color(0.55, 1.0, 0.95), true)
	ArchGen.box(Vector3(0, -0.01, -0.62), 0.13, 0.05, 0.03, ArchGen.C_GOLD)
	ArchGen.box(Vector3(0, -0.005, -0.8), 0.03, 0.035, 0.16, ArchGen.C_WOOD)
	ArchGen.sphere(Vector3(0, 0.01, -0.98), 0.045, ArchGen.C_GOLD, Vector3.ONE, 4, 6)


## Q 版弟子：大头、大发髻、圆台道袍、腰带、袖子、背剑。正面 +Z，脚底 y=0，高约 1.5。
static func _build_disciple(rank: int) -> void:
	var robe: Color = [Color(0.62, 0.80, 0.93), Color(0.94, 0.95, 0.97), Color(0.97, 0.95, 0.90)][rank]
	var trim: Color = [Color(0.36, 0.56, 0.74), Color(0.40, 0.62, 0.86), Color(0.86, 0.68, 0.28)][rank]
	var sash: Color = [Color(0.42, 0.66, 0.46), Color(0.36, 0.56, 0.82), Color(0.80, 0.30, 0.22)][rank]
	var skin := Color(0.98, 0.84, 0.72)
	var hair := Color(0.16, 0.11, 0.08)
	# 袍身（下宽上窄）+ 下摆滚边
	ArchGen.cyl(Vector3(0, 0.0, 0), 0.40, 0.07, trim, 12, 0.39)
	ArchGen.cyl(Vector3(0, 0.07, 0), 0.39, 0.66, robe, 12, 0.21)
	# 交领
	ArchGen.cyl(Vector3(0, 0.70, 0), 0.215, 0.06, trim, 10, 0.17)
	ArchGen.box(Vector3(0.04, 0.42, 0.25), 0.025, 0.3, 0.02, trim)
	# 腰带 + 垂下的带子
	ArchGen.cyl(Vector3(0, 0.46, 0), 0.30, 0.07, sash, 12, 0.285)
	ArchGen.box(Vector3(-0.08, 0.28, 0.30), 0.03, 0.18, 0.015, sash)
	# 两袖 + 手（拢在身前）
	for s in [-1.0, 1.0]:
		ArchGen.sphere(Vector3(s * 0.25, 0.52, 0.04), 0.13, robe, Vector3(0.8, 1.35, 1.0), 4, 8)
		ArchGen.sphere(Vector3(s * 0.21, 0.36, 0.13), 0.075, trim, Vector3.ONE, 3, 6)
		ArchGen.sphere(Vector3(s * 0.17, 0.36, 0.18), 0.05, skin, Vector3.ONE, 3, 6)
	# 头
	ArchGen.sphere(Vector3(0, 1.0, 0.01), 0.30, skin, Vector3(1.0, 0.95, 0.95), 7, 12)
	# 头发：后脑压过来的半壳 + 刘海 + 大发髻 + 发饰
	ArchGen.sphere(Vector3(0, 1.06, -0.05), 0.31, hair, Vector3(1.04, 0.95, 0.98), 7, 12)
	ArchGen.sphere(Vector3(0, 1.17, 0.12), 0.2, hair, Vector3(1.3, 0.55, 0.9), 4, 10)
	ArchGen.sphere(Vector3(0, 1.36, -0.06), 0.17, hair, Vector3(1.0, 0.9, 1.0), 5, 10)
	ArchGen.box(Vector3(0, 1.36, -0.06), 0.2, 0.025, 0.02, ArchGen.C_GOLD if rank > 0 else Color(0.85, 0.80, 0.70))
	if rank == 2:
		ArchGen.sphere(Vector3(0, 1.5, -0.06), 0.05, ArchGen.C_GOLD, Vector3.ONE, 3, 6)
	# 五官：眼、腮红、嘴
	for s in [-1.0, 1.0]:
		ArchGen.box(Vector3(s * 0.095, 0.96, 0.275), 0.03, 0.06, 0.015, Color(0.07, 0.05, 0.05))
		ArchGen.box(Vector3(s * 0.15, 0.91, 0.255), 0.035, 0.025, 0.01, Color(0.96, 0.62, 0.58))
	ArchGen.box(Vector3(0, 0.875, 0.278), 0.025, 0.012, 0.01, Color(0.62, 0.22, 0.20))
	# 背剑：斜放在背后
	ArchGen.set_xf(Transform3D(Basis(Vector3.BACK, deg_to_rad(-38)), Vector3(0, 0.66, -0.3)))
	ArchGen.box(Vector3(0, -0.05, 0), 0.03, 0.62, 0.012, Color(0.86, 0.88, 0.92))
	ArchGen.box(Vector3(0, -0.06, 0), 0.08, 0.025, 0.025, ArchGen.C_GOLD)
	ArchGen.box(Vector3(0, -0.24, 0), 0.025, 0.18, 0.02, ArchGen.C_WOOD)
	ArchGen.set_xf(Transform3D.IDENTITY)


func _ready() -> void:
	_rng.seed = 20261212
	use_chars = char_assets() and OS.get_environment("FUKONG_QCHARS") != "1" and not AppSettings.get_b("qchars")
	for i in RANKS.size():
		_mm[RANKS[i]] = _make_mm("Disciples_" + RANKS[i], distant_mesh(i) if use_chars else robe_mesh(i), true)
	_sword = _make_mm("DiscipleSwords", sword_mesh(), false)
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	sm.radial_segments = 6
	sm.rings = 3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = m
	_spark = _make_mm("DiscipleSparks", sm, false)
	_spark.multimesh.instance_count = SPARK_MAX
	_spark.multimesh.visible_instance_count = 0


func _make_mm(n: String, mesh: Mesh, shadow: bool) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.name = n
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	if n == "DiscipleSparks":
		mm.use_colors = true
	mm.mesh = mesh
	mm.custom_aabb = AABB(Vector3(-160, -80, -160), Vector3(320, 200, 320))
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


static func model_of(rank: int) -> String:
	return RANKS[2] if rank >= 3 else (RANKS[1] if rank >= 2 else RANKS[0])


## 游戏状态变了（弟子增减、差事、建筑、岛）就调用；只增删大脑和重排计划，不重置正在走的路。
func sync() -> void:
	if runtime == null or sect == null:
		return
	_occ = {}
	_bld_occ = {}
	_buildings.clear()
	var B: Dictionary = runtime.sim.B
	for b in runtime.state["buildings"]:
		_buildings[int(b["id"])] = b
		var s := int(B.get(b["type"], {}).get("s", 1))
		for i in s:
			for j in s:
				_occ[Vector2i(int(b["x"]) + i, int(b["z"]) + j)] = 1
				_bld_occ[Vector2i(int(b["x"]) + i, int(b["z"]) + j)] = int(b["id"])
	# v36：樱花树、香炉占的地块也绕开
	var pr: Variant = sect.get("props")
	if pr != null:
		for t in pr.tiles:
			_occ[t] = 1
	_land = {}
	for isl in sect._isl_tiles:
		for t in sect._isl_tiles[isl]:
			_land[t] = 1
	var plans := _assign()
	var seen := {}
	var departures: Array = []   # [br, target]：本次结算里要换岗的老面孔
	for d in runtime.state["disciples"]:
		var key: float = float(d["seed"])
		if d.get("away", false):
			continue
		seen[key] = true
		var plan: Dictionary = plans.get(key, {"act": "idle"})
		var br: Dictionary = brains.get(key, {})
		if br.is_empty():
			var p0: Vector3 = _spawn_pos(d)
			br = {"pos": p0, "yaw": float(d["seed"]) * 3.0, "phase": absf(float(d["seed"])) * 10.0, "mode": "arrive",
				"act": "", "plan": {}, "target": p0, "from": p0, "fly_t": 0.0, "fly_len": 1.0, "wait": 0.0, "isl": -1}
			br["yaw0"] = float(d["seed"])
			br["hk"] = CharDress.pick(key, int(absf(key) * 1000.0) % 2, 0)["height"]   # v80：高矮略有不同
			brains[key] = br
		br["rank"] = int(d["rank"])
		if use_chars and not chars.has(key):
			chars[key] = _make_char(key, int(d["rank"]))
		br["realm"] = int(d["realm"])
		var isl := _island(d)
		var changed: bool = str(plan.get("act")) != str(br["act"]) or int(plan.get("bid", -1)) != int(br["plan"].get("bid", -1)) or isl != int(br["isl"])
		changed = changed or int(plan.get("slot", -1)) != int(br["plan"].get("slot", -1))
		var station := _bld(int(plan.get("bid", -1)))
		if not station.is_empty():
			# 存快照而非存建筑字典的引用：搬迁/旋转不会改变 bid，但会改变站位。
			plan["site"] = Vector3i(int(station["x"]), int(station["z"]), int(station.get("rot", 0)))
			changed = changed or plan["site"] != br["plan"].get("site")
		br["isl"] = isl
		if changed:
			var to := _spot(br, plan, d)
			if br.get("fresh", true):
				br["act"] = plan["act"]
				br["plan"] = plan
				_go(br, to)   # 刚进场的人直接去（进场本身已经错开）
			else:
				departures.append([br, to, plan])
		br["fresh"] = false
	_depart(departures)
	for k in brains.keys():
		if not seen.has(k):
			brains.erase(k)
			if chars.has(k):
				(chars[k] as Node).queue_free()
				chars.erase(k)
	_write()


## 换岗：人少或在打仗就立即走；一批人同时换岗时按种子错开动身，正在等的人再换目标只改去处
func _depart(list: Array) -> void:
	var batch := list.size() >= STAGGER_BATCH and combat == null
	for item in list:
		var br: Dictionary = item[0]
		var to: Vector3 = item[1]
		var plan: Dictionary = item[2]
		if batch:
			# 等待动身期间仍按旧差事演（打坐的继续坐着），动身时才换上新差事
			br["go_plan"] = plan
			br["go_to"] = to
			if not br.has("go_wait"):
				br["go_wait"] = stagger_of(float(br["yaw0"]), int(br.get("rank", 0)))
		else:
			br["act"] = plan["act"]
			br["plan"] = plan
			_go(br, to)


func count() -> int:
	return brains.size()


func pos_of(seed: float) -> Vector3:
	var br: Dictionary = brains.get(seed, {})
	return br["pos"] if not br.is_empty() else Vector3.INF


func _island(d: Dictionary) -> int:
	var island: int = int(d.get("isl", 0))
	if island < 0 or island >= runtime.state["owned"].size() or not runtime.state["owned"][island]:
		island = 0
	return island


func _spawn_pos(d: Dictionary) -> Vector3:
	var isl := _island(d)
	var tl: Array = sect._isl_tiles.get(isl, [])
	var free: Array = tl.filter(func(t): return not _occ.has(t))
	if free.is_empty():
		free = tl
	if free.is_empty():
		return Vector3(0, sect.ground(0, 0), 0)
	var t: Vector2i = free[int(absf(float(d["seed"])) * 7919.0) % free.size()]
	return _tile_pos(t, float(d["seed"]))


func _tile_pos(t: Vector2i, s: float) -> Vector3:
	var x := t.x * 2.0 + sin(s * 17.0) * 0.6
	var z := t.y * 2.0 + cos(s * 13.0) * 0.6
	return Vector3(x, sect.ground(x, z), z)


## 按游戏结算的顺序把执役弟子分到有 workers 的建筑上，修炼弟子分到修炼场所
func _assign() -> Dictionary:
	var out := {}
	var B: Dictionary = runtime.sim.B
	var slots: Array = []
	var cult_b: Array = []
	var cave_b: Array = []
	var hall_b: Dictionary = {}
	for b in runtime.state["buildings"]:
		var def: Dictionary = B.get(b["type"], {})
		for q in int(def.get("workers", 0)):
			slots.append([b, q])
		if b["type"] in CULT_TYPES:
			cult_b.append(b)
		if b["type"] == "cave":
			cave_b.append(b)
		if b["type"] == "hall":
			hall_b = b
	var wi := 0
	var ci := 0
	var si := 0
	for d in runtime.state["disciples"]:
		if d.get("away", false):
			continue
		var key: float = float(d["seed"])
		var job := str(d.get("job", "idle"))
		if float(d.get("secl", 0)) > 0.0 or job == "secl":
			var b: Dictionary = cave_b[si % cave_b.size()] if not cave_b.is_empty() else hall_b
			out[key] = {"act": "secl", "bid": int(b.get("id", -1)), "slot": si}
			si += 1
		elif job == "work" and wi < slots.size():
			out[key] = {"act": "work", "bid": int(slots[wi][0]["id"]), "slot": int(slots[wi][1])}
			wi += 1
		elif job == "cult":
			var b2: Dictionary = cult_b[ci % cult_b.size()] if not cult_b.is_empty() else hall_b
			out[key] = {"act": "cult", "bid": int(b2.get("id", -1)), "slot": int(floorf(float(ci) / float(maxi(1, cult_b.size()))))}
			ci += 1
		else:
			out[key] = {"act": "idle"}
	return out


func _bld(id: int) -> Dictionary:
	return _buildings.get(id, {})


## 建筑正门前（或周围一圈）的站位
func _spot(br: Dictionary, plan: Dictionary, d: Dictionary) -> Vector3:
	var b: Dictionary = _bld(int(plan.get("bid", -1)))
	if b.is_empty():
		var tl: Array = sect._isl_tiles.get(int(br["isl"]), [])
		var here: Vector3 = br["pos"]
		# 闲逛：就近（约 4 格内）找空地，大多走着去
		var free: Array = tl.filter(func(t): return not _occ.has(t) and Vector2(t.x * 2.0 - here.x, t.y * 2.0 - here.z).length() < 8.0)
		if free.is_empty():
			free = tl.filter(func(t): return not _occ.has(t))
		if free.is_empty():
			return br["pos"]
		return _tile_pos(free[_rng.randi() % free.size()], float(d["seed"]) + _rng.randf())
	var s := float(runtime.sim.B.get(b["type"], {}).get("s", 1))
	var c := Vector3((float(b["x"]) + (s - 1.0) * 0.5) * 2.0, 0, (float(b["z"]) + (s - 1.0) * 0.5) * 2.0)
	var rot := deg_to_rad(float(b.get("rot", 0)) * 90.0)
	var slot := int(plan.get("slot", 0))
	var off: Vector3
	if plan["act"] == "work":
		off = Vector3((float(slot) - 0.5) * 1.15, 0, s * 1.05 + 0.95)
	else:
		# 修炼 / 闭关：围成一圈，面朝建筑
		var a := PI + float(slot) * 0.95 + (0.5 if plan["act"] == "secl" else 0.0)
		var r := s * 1.15 + 0.75 + 0.6 * floorf(float(slot) / 6.0)
		off = Vector3(sin(a) * r, 0, -cos(a) * r)
	var p := c + Basis(Vector3.UP, rot) * off
	# 站位落在岛外或别的建筑上：依次换到左、右、后侧
	for q in 4:
		var pq := c + Basis(Vector3.UP, rot + q * PI * 0.5) * off
		var tq := Vector2i(int(round(pq.x / 2.0)), int(round(pq.z / 2.0)))
		if (_land.is_empty() or _land.has(tq)) and not _occ.has(tq):
			p = pq
			break
	var tp := Vector2i(int(round(p.x / 2.0)), int(round(p.z / 2.0)))
	if not _land.is_empty() and (not _land.has(tp) or _occ.has(tp)):
		var best := Vector2i.ZERO
		var bd := INF
		for t in _land:
			if _occ.has(t):
				continue
			var dd := Vector2(t.x * 2.0 - p.x, t.y * 2.0 - p.z).length_squared()
			if dd < bd:
				bd = dd
				best = t
		if bd < INF:
			p = Vector3(best.x * 2.0, 0, best.y * 2.0).lerp(p, 0.25)
	p.y = sect.ground(p.x, p.z)
	br["face"] = c
	if plan["act"] == "work" and str(b.get("type", "")) == "alchemy":
		br["face"] = furnace_mouth(b)   # 丹师面朝门前大鼎，而非殿心
	return p


static func _smooth(u: float) -> float:
	var c := clampf(u, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


func land_u(br: Dictionary) -> float:
	return clampf(float(br.get("land_t", 0.0)) / LAND_T, 0.0, 1.0)


## 飞行末 15% 收掉上下浮动，交给落地段时没有高度跳变
func fly_fade(br: Dictionary) -> float:
	return clampf((1.0 - float(br["fly_t"]) / float(br["fly_len"])) / 0.15, 0.0, 1.0)


## 飞剑缩放（0 = 不显示）：飞行全程 1，落地接地后收剑缩小到 0
func sword_scale(br: Dictionary) -> float:
	var mode := str(br["mode"])
	if mode == "fly":
		return 1.0
	if mode == "land":
		var u := land_u(br)
		return 1.0 if u < LAND_TOUCH else 1.0 - _smooth((u - LAND_TOUCH) / (1.0 - LAND_TOUCH))
	return 0.0


func meditates(br: Dictionary) -> bool:
	var act := str(br["act"])
	if act == "secl":
		return true
	return act == "cult" and not str(_bld(int(br["plan"].get("bid", -1))).get("type", "")) in SWORD_TYPES


func _sit_clip(br: Dictionary) -> String:
	var st := float(br.get("sit_t", 0.0))
	if st <= 0.0:
		return "Idle_Loop"   # 还在对正朝向：先站定，转好了才下蹲
	return "Crouch_Idle_Loop" if st < SIT_CROUCH else "Meditate_Loop"


func _go(br: Dictionary, target: Vector3) -> void:
	# 正在打坐：先起身（rise），起身完再按最新目标出发；起身中又换目标只更新去处
	br.erase("go_to")
	br.erase("go_wait")
	br.erase("go_plan")
	if str(br["mode"]) == "rise":
		br["rise_to"] = target
		return
	if str(br["mode"]) == "arrive" and float(br.get("sit_t", 0.0)) >= SIT_CROUCH and combat == null:
		br["mode"] = "rise"
		br["rise_t"] = 0.0
		br["rise_to"] = target
		br["sit_t"] = 0.0
		return
	br.erase("go_to")
	br.erase("go_wait")
	br.erase("go_plan")
	br["sit_t"] = 0.0
	br.erase("land_t")
	br.erase("field_step")
	br.erase("field_time")
	br.erase("carry_t")
	br.erase("carry_turn")
	br.erase("alch_step")
	br.erase("alch_time")
	br.erase("walk_speed")
	br["target"] = target
	br["from"] = br["pos"]
	var p: Vector3 = br["pos"]
	var dist := Vector2(target.x - p.x, target.z - p.z).length()
	if dist < 0.15:
		br["pos"] = target
		_reach(br)
		return
	if dist > FAR or absf(target.y - p.y) > 2.5 or _blocked(p, target):
		br["mode"] = "fly"
		br["fly_t"] = 0.0
		br["fly_len"] = maxf(0.6, dist / FLY_SPEED + 0.8)
	else:
		br["mode"] = "walk"
		br["walk_t"] = 0.0
		br["walk_speed"] = 0.0
		br["jogging"] = false
		var cruise := (JOG_SPEED if dist > JOG_DIST and int(br["rank"]) < 2 else WALK_SPEED) * pace(br)
		var peak := minf(cruise, sqrt(dist * WALK_ACCEL))
		br["walk_ramp"] = peak / WALK_ACCEL
		br["walk_len"] = dist / peak + peak / WALK_ACCEL


## 个人步速系数：种子决定，同一人始终一样；长老从容些
static func pace_of(seed: float, rank: int) -> float:
	var h := fposmod(absf(seed) * 7.31 + 0.17, 1.0)
	return (1.0 + PACE_SPREAD * (h * 2.0 - 1.0)) * (0.93 if rank >= 3 else 1.0)


func pace(br: Dictionary) -> float:
	return pace_of(float(br.get("yaw0", 0.0)), int(br.get("rank", 0)))


## 错峰动身的延迟：种子打散 + 长老压后
static func stagger_of(seed: float, rank: int) -> float:
	var h := fposmod(sin(seed * 78.233 + 1.7) * 43758.5453, 1.0)
	var t := lerpf(STAGGER_MIN, STAGGER_MAX * 0.8, h)
	return minf(STAGGER_MAX, t + (0.45 if rank >= 3 else 0.0))


func _reach(br: Dictionary) -> void:
	br.erase("lane")
	br.erase("lane_want")
	br.erase("walk_speed")
	br["jogging"] = false
	if br["act"] == "work" and br.has("face"):
		br["mode"] = "settle"
		br["settle_t"] = 0.0
	else:
		br["mode"] = "arrive"


## 工序时钟属于表现层，独立于骨架 LOD；远处的弟子不会因不采样骨架而停止轮作。
func _tick_field(br: Dictionary, dt: float) -> void:
	var i := int(br["field_step"])
	var t := float(br["field_time"]) + dt
	var length := _char_lib.get_animation(FIELD_CYCLE[i]).length
	while t >= length:
		t -= length
		i = (i + 1) % FIELD_CYCLE.size()
		length = _char_lib.get_animation(FIELD_CYCLE[i]).length
		if i == 0 and _start_carry(br):
			t = 0.0
			break
	br["field_time"] = t
	br["field_step"] = i


## 放药点：背离田的方向优先，再试左右；被建筑挡住就不去（原地接着种）
func _start_carry(br: Dictionary) -> bool:
	var spot: Vector3 = br["target"]
	var f: Vector3 = br.get("face", spot)
	var away := Vector3(spot.x - f.x, 0, spot.z - f.z)
	if away.length() < 0.01:
		away = Vector3(0, 0, 1)
	away = away.normalized()
	for d in [away, away.rotated(Vector3.UP, PI * 0.5), away.rotated(Vector3.UP, -PI * 0.5)]:
		var drop: Vector3 = spot + (d as Vector3) * CARRY_D
		if not _blocked(spot, drop) and absf(_ground_at(drop.x, drop.z) - spot.y) < 0.3:
			br["carry_t"] = 0.0
			br["carry_to"] = drop
			return true
	return false


## 采药搬运的位置与朝向：去程面朝放药点，放下后转身走回，回到工位再转回田
func _tick_carry(br: Dictionary, dt: float) -> void:
	var spot: Vector3 = br["target"]
	var drop: Vector3 = br["carry_to"]
	var ct := float(br["carry_t"])
	var back_len := CARRY_T - CARRY_OUT - CARRY_DROP
	var u := 0.0
	var want := 0.0
	if ct < CARRY_OUT:
		u = _smooth(ct / CARRY_OUT)
		want = atan2(drop.x - spot.x, drop.z - spot.z)
	elif ct < CARRY_OUT + CARRY_DROP:
		u = 1.0
		want = atan2(drop.x - spot.x, drop.z - spot.z)
	else:
		want = atan2(spot.x - drop.x, spot.z - drop.z)
		_turn_step(br, want, dt)
		br["carry_turn"] = br["turning"]
		if br["turning"]:
			br["pos"] = drop
			return   # 先转过身再走
		u = 1.0 - _smooth((ct - CARRY_OUT - CARRY_DROP) / back_len)
	if ct < CARRY_OUT + CARRY_DROP:
		_turn_step(br, want, dt)
		if ct <= 0.0 and br["turning"]:
			br["carry_turn"] = true
			return   # 抱起药先转身朝外，再迈步
		br["carry_turn"] = false
	var p := spot.lerp(drop, u)
	p.y = _ground_at(p.x, p.z) if sect != null else spot.y
	br["pos"] = p
	br["carry_t"] = ct + dt
	if ct + dt >= CARRY_T:
		br["pos"] = spot
		br.erase("carry_t")
		br.erase("carry_to")
		br.erase("carry_turn")
		br["field_step"] = 0
		br["field_time"] = 0.0


## 炼丹房门前三足大鼎的鼎口（与 ArchGen._k_alchemy 的鼎位 (0, 0.38, 0.5) 一致，随等级缩放、随朝向旋转）
func furnace_mouth(b: Dictionary) -> Vector3:
	var sz := float(runtime.sim.B.get(b.get("type", ""), {}).get("s", 1)) if runtime != null else 1.0
	var cx := (float(b.get("x", 0)) + (sz - 1.0) * 0.5) * 2.0
	var cz := (float(b.get("z", 0)) + (sz - 1.0) * 0.5) * 2.0
	var rot := deg_to_rad(float(b.get("rot", 0)) * 90.0)
	var k := 1.0 + 0.08 * (float(b.get("lvl", 1)) - 1.0)
	var base := Vector3(cx, _ground_at(cx, cz) if sect != null else 0.0, cz)
	return base + Basis(Vector3.UP, rot) * (Vector3(0, 0.42, 0.5) * k)


## 炼丹工序：两位丹师按工位错开半轮；催火时炉口冒火星，投药时一缕青烟
func _tick_alch(br: Dictionary, dt: float) -> void:
	var i := int(br["alch_step"])
	var t := float(br["alch_time"]) + dt
	while t >= float(ALCH_CYCLE[i][1]):
		t -= float(ALCH_CYCLE[i][1])
		i = (i + 1) % ALCH_CYCLE.size()
		br["alch_puff"] = i == ALCH_DROP + 1
	br["alch_time"] = t
	br["alch_step"] = i
	if int(br.get("lod", 0)) != 0 or not br.has("face"):
		return
	var mouth := furnace_mouth(_bld(int(br["plan"].get("bid", -1))))
	if i == ALCH_FIRE and _rng.randf() < dt * 14.0:
		_emit(mouth + Vector3(_rng.randf_range(-0.12, 0.12), 0, _rng.randf_range(-0.12, 0.12)),
			Vector3(_rng.randf_range(-0.15, 0.15), _rng.randf_range(0.45, 0.85), _rng.randf_range(-0.15, 0.15)),
			Color(1.0, 0.55 + _rng.randf() * 0.25, 0.15, 0.95), 0.6, 0.3)
	if br.get("alch_puff", false):
		br["alch_puff"] = false
		for n in 6:
			_emit(mouth, Vector3(_rng.randf_range(-0.2, 0.2), _rng.randf_range(0.3, 0.6), _rng.randf_range(-0.2, 0.2)),
				Color(0.55, 0.95, 0.7, 0.7), 0.9, 0.45)


## 直线是否穿过建筑占地（目标建筑本身除外）
func _blocked(a: Vector3, b: Vector3) -> bool:
	var n := int(Vector2(b.x - a.x, b.z - a.z).length() / 0.6) + 1
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		var t := Vector2i(int(round(p.x / 2.0)), int(round(p.z / 2.0)))
		if _occ.has(t) or (not _land.is_empty() and not _land.has(t)):
			return true
	return false


func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("弟子动画", _p0)


func _process_body(delta: float) -> void:
	if paused or runtime == null:
		return
	_acc += delta
	if _acc < 1.0 / 60.0 / step_scale:
		return
	advance(minf(_acc, 0.1))
	_acc = 0.0


func _ground_at(x: float, z: float) -> float:
	return sect.ground(x, z) if sect != null else 0.0


## 推进 dt 秒（测试可直接调用）
func advance(dt: float) -> void:
	_clock += dt
	_soc_scan -= dt
	if _soc_scan <= 0.0:
		_soc_scan = SOC_SCAN
		_social_scan()
	_lanes(dt)
	for k in brains:
		_tick(brains[k], dt)
	_tick_sparks(dt)
	_write(dt)


## 行人让道：两人相距 LANE_R 内且都在走，各往自己右手边（相对行进方向）让，
## 已经在右边的继续往右；无人时回到中线。只改侧向偏移量，不改路线和到达时间。
func _lanes(dt: float) -> void:
	var walkers: Array = []
	for k in brains:
		var br: Dictionary = brains[k]
		if str(br["mode"]) == "walk":
			br["lane_want"] = 0.0
			walkers.append(br)
	var n := walkers.size()
	for i in n:
		var a: Dictionary = walkers[i]
		var pa: Vector3 = a["pos"]
		var da := _walk_dir(a)
		for j in range(i + 1, n):
			var b: Dictionary = walkers[j]
			var pb: Vector3 = b["pos"]
			var d := Vector2(pb.x - pa.x, pb.z - pa.z)
			if d.length_squared() > LANE_R * LANE_R or absf(pb.y - pa.y) > 1.0:
				continue
			var db := _walk_dir(b)
			var push := 1.0 - d.length() / LANE_R
			# 右手方向 = (dir.z, -dir.x)；b 在 a 右边则 a 往左让
			var ra := Vector2(da.y, -da.x)
			var rb := Vector2(db.y, -db.x)
			var sa := -signf(d.dot(ra)) if absf(d.dot(ra)) > 0.02 else 1.0
			var sb := signf(d.dot(rb)) if absf(d.dot(rb)) > 0.02 else 1.0
			if da.dot(db) < -0.3:
				sa = 1.0   # 迎面：都靠右
				sb = 1.0
			a["lane_want"] = clampf(float(a["lane_want"]) + sa * LANE_MAX * push * 2.0, -LANE_MAX, LANE_MAX)
			b["lane_want"] = clampf(float(b["lane_want"]) + sb * LANE_MAX * push * 2.0, -LANE_MAX, LANE_MAX)
	for br in walkers:
		var cur := float(br.get("lane", 0.0))
		br["lane"] = move_toward(cur, float(br["lane_want"]), LANE_RATE * dt * LANE_MAX)


func _walk_dir(br: Dictionary) -> Vector2:
	var a: Vector3 = br["from"]
	var b: Vector3 = br["target"]
	var d := Vector2(b.x - a.x, b.z - a.z)
	return d.normalized() if d.length_squared() > 0.0001 else Vector2(0, 1)


func can_socialize(br: Dictionary) -> bool:
	return str(br["act"]) == "idle" and str(br["mode"]) == "arrive" and not br.has("social") and not br.has("go_to") \
		and int(br.get("rank", 0)) < 2 and _clock >= float(br.get("soc_cool", 0.0)) and not br.get("turning", false)


func _start_social(br: Dictionary, face: Vector3, role: int, dur: float) -> void:
	br["social"] = {"t": -1.0, "role": role, "dur": dur, "face": face}
	br.erase("idle_clip")
	br.erase("look")
	br["wait"] = 999.0


## 每 SOC_SCAN 秒配一次对：先长老（离得近就行礼），再两两配对；只看近景角色，远处不演
func _social_scan() -> void:
	if combat != null:
		return
	var free: Array = []
	for k in brains:
		var br: Dictionary = brains[k]
		if can_socialize(br):
			free.append(k)
	var el: Object = sect.get("elders") if sect != null else null
	var used := {}
	for k in free:
		var br: Dictionary = brains[k]
		var p: Vector3 = br["pos"]
		if el != null:
			var e: Dictionary = el.call("nearest", p)
			if not e.is_empty() and (e["pos"] as Vector3).distance_to(p) < ELDER_R:
				_start_social(br, e["pos"], 1, BOW_LEN + 0.3)
				br["social"]["elder"] = true
				used[k] = true
				continue
		for k2 in free:
			if k2 == k or used.has(k2) or used.has(k):
				continue
			var b2: Dictionary = brains[k2]
			var q: Vector3 = b2["pos"]
			if p.distance_to(q) < SOC_R and absf(p.y - q.y) < 0.5:
				var dur := BOW_LEN + 3.0 + _rng.randf() * 4.0
				_start_social(br, q, 0, dur)
				_start_social(b2, p, 1, dur)
				br["social"]["with"] = k2
				b2["social"]["with"] = k
				used[k] = true
				used[k2] = true
				break


func _tick_social(br: Dictionary, dt: float) -> void:
	var so: Dictionary = br["social"]
	if so.has("with"):
		var other: Dictionary = brains.get(so["with"], {})
		if other.is_empty() or not other.has("social"):
			_end_social(br)   # 对方被叫走了
			return
	var p: Vector3 = br["pos"]
	var f: Vector3 = so["face"]
	_turn_step(br, atan2(f.x - p.x, f.z - p.z), dt)
	if float(so["t"]) < 0.0:
		if not br["turning"]:
			so["t"] = 0.0
		elif so.has("wait_t"):
			so["wait_t"] = float(so["wait_t"]) + dt
			if float(so["wait_t"]) > 3.0:
				so["t"] = 0.0
		else:
			so["wait_t"] = 0.0
		return
	so["t"] = float(so["t"]) + dt
	if float(so["t"]) >= float(so["dur"]):
		_end_social(br)


func _end_social(br: Dictionary) -> void:
	br.erase("social")
	br["soc_cool"] = _clock + SOC_COOL + _rng.randf() * SOC_COOL
	br["idled"] = true
	br["wait"] = 0.3 + _rng.randf() * 1.2   # 说完了，稍站一下就各自走开


func _tick(br: Dictionary, dt: float) -> void:
	br["phase"] = float(br["phase"]) + dt * 6.0
	if br.has("go_to"):
		br["go_wait"] = float(br.get("go_wait", 0.0)) - dt
		if float(br["go_wait"]) <= 0.0 or combat != null:
			var plan: Dictionary = br["go_plan"]
			br["act"] = plan["act"]
			br["plan"] = plan
			_go(br, br["go_to"])
	if br.has("social") and (str(br["mode"]) != "arrive" or str(br["act"]) != "idle" or combat != null):
		br.erase("social")   # 被派了差事/开打：立即作罢
	var p: Vector3 = br["pos"]
	var mode := str(br["mode"])
	var tgt: Vector3 = br["target"]
	if mode == "walk":
		# 对路程积分而非逐帧逼近：30/60 Hz 的起停距离一致，短路段也不会滑过工位。
		var start: Vector3 = br["from"]
		var dir := Vector3(tgt.x - start.x, 0, tgt.z - start.z).normalized()
		var ramp := float(br["walk_ramp"])
		var duration := float(br["walk_len"])
		var t := minf(duration, float(br["walk_t"]) + dt)
		br["walk_t"] = t
		br["walk_speed"] = WALK_ACCEL * minf(ramp, minf(t, duration - t))
		var v := float(br["walk_speed"])
		br["jogging"] = v > JOG_ON or (br.get("jogging", false) and v > JOG_OFF)
		_turn(br, atan2(dir.x, dir.z), dt)
		if t >= duration:
			p = tgt
			_reach(br)
		else:
			var distance := WALK_ACCEL * ramp * (t - 0.5 * ramp)
			if t < ramp:
				distance = 0.5 * WALK_ACCEL * t * t
			elif duration - t < ramp:
				distance -= 0.5 * WALK_ACCEL * pow(t - duration + ramp, 2.0)
			p = start + dir * distance
			# 让道：侧向偏移在两端按 sin 包络归零，保证正好走到工位
			var lane := float(br.get("lane", 0.0))
			if absf(lane) > 0.001:
				var env := sin(PI * clampf(distance / maxf(0.01, Vector2(tgt.x - start.x, tgt.z - start.z).length()), 0.0, 1.0))
				p += Vector3(dir.z, 0.0, -dir.x) * lane * env
			p.y = sect.ground(p.x, p.z)
	elif mode == "fly":
		br["fly_t"] = float(br["fly_t"]) + dt
		var u := clampf(float(br["fly_t"]) / float(br["fly_len"]), 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		var a: Vector3 = br["from"]
		var end_y := tgt.y + LAND_H
		var top := maxf(a.y, end_y) + FLY_RISE + Vector2(tgt.x - a.x, tgt.z - a.z).length() * 0.06
		# sin² 弧：起落两端垂直速度为 0，末端悬停在工位上方，不是砸到地面
		var h := lerpf(a.y, end_y, e) + pow(sin(u * PI), 2.0) * (top - lerpf(a.y, end_y, 0.5))
		# 水平进度比高度晚起早停：起飞先拔高、落点上方先停稳再降，不贴着屋顶擦过去
		var eh := _smooth((u - 0.12) / 0.76)
		var np := Vector3(lerpf(a.x, tgt.x, eh), h, lerpf(a.z, tgt.z, eh))
		var dv := np - p
		if Vector2(dv.x, dv.z).length() > 0.001:
			_turn(br, atan2(dv.x, dv.z), dt)
		p = np
		if _rng.randf() < 0.7:
			_emit(p + Vector3(0, 0.05, 0), Vector3(0, 0.2, 0) - dv.normalized() * 0.6, Color(0.6, 0.92, 1.0, 0.9), 0.55)
		if u >= 1.0:
			p = Vector3(tgt.x, end_y, tgt.z)
			br["mode"] = "land"
			br["land_t"] = 0.0
	elif mode == "land":
		var before := land_u(br)
		br["land_t"] = float(br.get("land_t", 0.0)) + dt
		var lu := land_u(br)
		p = Vector3(tgt.x, tgt.y + LAND_H * (1.0 - _smooth(lu / LAND_TOUCH)), tgt.z)
		# 降落中就慢慢旋身对向工位，settle 只补最后几度，不会原地猛转
		if br.has("face") and str(br["act"]) == "work":
			var fc: Vector3 = br["face"]
			_turn(br, atan2(fc.x - tgt.x, fc.z - tgt.z), dt * 0.45)
		if before < LAND_TOUCH and lu >= LAND_TOUCH:
			for i in 10:
				var ang := TAU * float(i) / 10.0
				var dir := Vector3(sin(ang), 0.0, cos(ang))
				_emit(tgt + dir * 0.25 + Vector3(0, 0.04, 0), dir * 0.9 + Vector3(0, 0.15, 0), Color(0.6, 0.92, 1.0, 0.8), 0.45)
		if lu >= 1.0:
			p = tgt
			br.erase("land_t")
			_reach(br)
	elif mode == "rise":
		br["rise_t"] = float(br.get("rise_t", 0.0)) + dt
		if float(br["rise_t"]) >= RISE_T:
			var dest: Vector3 = br["rise_to"]
			br.erase("rise_t")
			br.erase("rise_to")
			br["mode"] = "arrive"
			_go(br, dest)
			return
	elif mode == "settle":
		var face: Vector3 = br["face"]
		var want := atan2(face.x - p.x, face.z - p.z)
		_turn_step(br, want, dt)
		br["settle_t"] = float(br["settle_t"]) + dt
		if float(br["settle_t"]) >= WORK_SETTLE and absf(angle_difference(float(br["yaw"]), want)) < deg_to_rad(8.0):
			br["mode"] = "arrive"
			br["turning"] = false
			var wty := str(_bld(int(br["plan"].get("bid", -1))).get("type", ""))
			if use_chars and wty == "field":
				br["field_step"] = 0
				br["field_time"] = 0.0
			elif use_chars and wty == "alchemy":
				# 同炉两位丹师错开半轮（按工位号），不会同时抓药同时催火
				var slot := int(br["plan"].get("slot", 0))
				var total := 0.0
				for c in ALCH_CYCLE:
					total += float(c[1])
				var off := fmod(float(slot) * total * 0.5, total)
				var si := 0
				while off >= float(ALCH_CYCLE[si][1]):
					off -= float(ALCH_CYCLE[si][1])
					si = (si + 1) % ALCH_CYCLE.size()
				br["alch_step"] = si
				br["alch_time"] = off
	else:
		# 到达：看差事做动作
		var act := str(br["act"])
		if br.has("carry_t") and combat == null:
			_tick_carry(br, dt)
			p = br["pos"]   # _tick 末尾回写 p
		elif br.has("face") and act != "idle":
			var f: Vector3 = br["face"]
			_turn_step(br, atan2(f.x - p.x, f.z - p.z) if act == "work" else atan2(p.x - f.x, p.z - f.z), dt)
		elif br.has("look"):
			_turn_step(br, float(br["look"]), dt)
			if not br["turning"]:
				br.erase("look")
		if br.has("field_step") and combat == null and not br.has("carry_t"):
			_tick_field(br, dt)
		if br.has("alch_step") and combat == null:
			_tick_alch(br, dt)
		if act == "idle" and br.has("social"):
			_tick_social(br, dt)
		elif act == "idle":
			br["wait"] = float(br["wait"]) - dt
			if float(br["wait"]) <= 0.0:
				if br.get("idled", false):
					br["idled"] = false
					br["turning"] = false
					br.erase("look")
					br.erase("idle_clip")
					br.erase("face")
					_go(br, _spot(br, {"act": "idle"}, {"seed": br["phase"]}))
				else:
					br["idled"] = true
					br["wait"] = 1.5 + _rng.randf() * 3.5
					_idle_vary(br)
		elif act == "cult" or act == "secl":
			if meditates(br) and combat == null and not br.get("turning", false):
				br["sit_t"] = float(br.get("sit_t", 0.0)) + dt
			var rate := 0.12 if act == "cult" else 0.3
			if _rng.randf() < rate * dt * 60.0 * 0.25:
				var col := Color(0.62, 0.95, 1.0, 0.9) if int(br["realm"]) < 2 else Color(1.0, 0.86, 0.5, 0.9)
				_emit(p + Vector3(_rng.randf_range(-0.35, 0.35), 0.3 + _rng.randf() * 0.5, _rng.randf_range(-0.35, 0.35)), Vector3(0, 0.55, 0), col, 1.1)
	br["pos"] = p


## 站着转身：角速度封顶 TURN_RATE，超过 TURN_ON 才算"转身"（原地踏步），小于 TURN_OFF 收住
func _turn_step(br: Dictionary, want: float, dt: float) -> void:
	var y := float(br["yaw"])
	var d := wrapf(want - y, -PI, PI)
	var turning: bool = br.get("turning", false)
	if absf(d) > TURN_ON:
		turning = true
	elif absf(d) < TURN_OFF:
		turning = false
	br["turning"] = turning
	var step := signf(d) * minf(absf(d) * minf(1.0, dt * 8.0), TURN_RATE * dt)
	br["yaw"] = y + step


## 闲置换姿势：表现层 RNG，不进存档；偶尔四顾（原地转向一个新方向）
func _idle_vary(br: Dictionary) -> void:
	var c := str(IDLE_SET[_rng.randi() % IDLE_SET.size()])
	br["idle_clip"] = c
	if c == "Yes":
		br["wait"] = maxf(float(br["wait"]), _char_lib.get_animation("Yes").length if _char_lib != null else 2.5)
	if c != "Crouch_Idle_Loop" and _rng.randf() < 0.4:
		br["look"] = float(br["yaw"]) + (1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(deg_to_rad(40.0), deg_to_rad(130.0))


func _turn(br: Dictionary, want: float, dt: float) -> void:
	var y := float(br["yaw"])
	var d := wrapf(want - y, -PI, PI)
	br["yaw"] = y + d * minf(1.0, dt * WALK_TURN_K)


## 当前姿态 -> 变换（与参考一致：走路一颠一颠左右摆，干活弯腰，打坐压低浮起，御剑前倾）
func pose(br: Dictionary) -> Transform3D:
	var p: Vector3 = br["pos"]
	var ph := float(br["phase"])
	var yaw := float(br["yaw"])
	var pitch := 0.0
	var roll := 0.0
	var sy := 1.0
	var y := 0.0
	var mode := str(br["mode"])
	var act := str(br["act"])
	if mode == "walk":
		y = absf(sin(ph * 1.6)) * 0.08
		roll = sin(ph * 1.6) * 0.07
	elif mode == "fly":
		y = (0.18 + sin(ph) * 0.06) * fly_fade(br)
		pitch = 0.14
	elif mode == "land":
		var k := 1.0 - _smooth(land_u(br) / LAND_TOUCH)
		y = 0.18 * k
		pitch = 0.14 * k
	elif act == "work" and mode == "arrive":
		var crouch: bool = str(_bld(int(br["plan"].get("bid", -1))).get("type", "")) in CROUCH_TYPES
		pitch = (0.25 + absf(sin(ph * 0.9)) * 0.25) if crouch else absf(sin(ph * 0.9)) * 0.22
		sy = 0.88 if crouch else 1.0
		y = absf(sin(ph * 0.9)) * 0.05
	elif act == "cult" or act == "secl":
		sy = 0.78
		y = 0.15 + sin(ph * 0.3) * 0.08
	else:
		sy = 1.0 + sin(ph * 0.5) * 0.015
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
	return Transform3D(basis.scaled(Vector3(SCALE, sy * SCALE, SCALE)), p + Vector3(0, y, 0))


func _write(dt := 0.0) -> void:
	var lists := {}
	for m in RANKS:
		lists[m] = []
	var swords: Array = []
	var cam := get_viewport().get_camera_3d() if use_chars and is_inside_tree() else null
	var eye := to_local(cam.global_position) if cam != null else Vector3.ZERO
	for k in brains:
		var br: Dictionary = brains[k]
		var t := char_xf(br) if use_chars else pose(br)
		if use_chars:
			_write_char(br, chars[k], t, eye.distance_to(t.origin) if cam != null else 0.0, dt)
		if not use_chars or br["lod"] == 2:
			if use_chars:
				if not br["mode"] in ["fly", "land"] and combat == null:
					t = pose(br)
					t.basis = t.basis.scaled(Vector3.ONE / SCALE)
				else:
					t.basis = t.basis.orthonormalized()
			lists[model_of(int(br["rank"]))].append(t)
		var ss := sword_scale(br)
		if ss > 0.01:
			var sk := SCALE * ss * (SWORD_CHAR_K if use_chars else 1.0)
			swords.append(Transform3D(Basis(Vector3.UP, float(br["yaw"])).scaled(Vector3.ONE * sk), t.origin + Vector3(0, -0.02, 0)))
	for m in RANKS:
		_fill(_mm[m], lists[m])
	_fill(_sword, swords)


func _fill(mi: MultiMeshInstance3D, arr: Array) -> void:
	var mm := mi.multimesh
	if mm.instance_count < arr.size():
		mm.instance_count = maxi(arr.size(), mm.instance_count * 2 + 8)
	for i in arr.size():
		mm.set_instance_transform(i, arr[i])
	mm.visible_instance_count = arr.size()
	mi.visible = arr.size() > 0


func visible_count() -> int:
	if use_chars:
		return chars.size()
	var n := 0
	for m in RANKS:
		n += maxi(0, (_mm[m] as MultiMeshInstance3D).multimesh.visible_instance_count)
	return n


func flying_count() -> int:
	return maxi(0, _sword.multimesh.visible_instance_count)


func _emit(p: Vector3, v: Vector3, c: Color, life: float, size := 1.0) -> void:
	if _sparks.size() >= SPARK_MAX:
		return
	_sparks.append([p, v, life, life, c, size])


func _tick_sparks(dt: float) -> void:
	var mm := _spark.multimesh
	var i := 0
	while i < _sparks.size():
		var s: Array = _sparks[i]
		s[2] = float(s[2]) - dt
		if float(s[2]) <= 0.0:
			_sparks.remove_at(i)
			continue
		s[0] = (s[0] as Vector3) + (s[1] as Vector3) * dt
		i += 1
	for j in _sparks.size():
		var s2: Array = _sparks[j]
		var k := float(s2[2]) / float(s2[3])
		var sz := float(s2[5]) if s2.size() > 5 else 1.0
		mm.set_instance_transform(j, Transform3D(Basis().scaled(Vector3.ONE * (0.5 + k * 0.7) * sz), s2[0]))
		var c: Color = s2[4]
		mm.set_instance_color(j, Color(c.r, c.g, c.b, c.a * k))
	mm.visible_instance_count = _sparks.size()
	_spark.visible = not _sparks.is_empty()
