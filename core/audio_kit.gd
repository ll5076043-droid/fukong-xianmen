class_name AudioKit
extends Node
## 音频框架：BGM/SFX 加载（缺文件则静默降级）、音量/静音（接设置页）、前后台自动暂停。

## 任务8：风格「空灵仙侠国风」。BGM 两首（宗门 / 大地图&战争），SFX 10 个；素材全部 CC0，见 docs/assets-license.md。
const BGM_PATHS := ["res://audio/bgm_sect.ogg", "res://audio/bgm.ogg", "res://audio/bgm.mp3", "res://audio/bgm.wav"]
const BGM_SCENES := {
	"sect": ["res://audio/bgm_sect.ogg"],
	"map": ["res://audio/bgm_map.ogg"],
}
const SFX_NAMES := ["click", "ach", "build", "upgrade", "event", "war", "trade", "error", "breakthrough", "open"]
## 音量曲线：玩家音量按 dB 线性（linear_to_db）；BGM 比提示音低 7 dB，避免盖过音效；切换曲目淡出淡入。
const BGM_TRIM_DB := -7.0
const SFX_TRIM_DB := -2.0
const FADE_S := 0.7
const SFX_PATHS := {
	"click": ["res://audio/sfx_click.ogg", "res://audio/sfx_click.wav"],
	"ach": ["res://audio/sfx_ach.ogg", "res://audio/sfx_ach.wav"],
	"build": ["res://audio/sfx_build.ogg"],
	"upgrade": ["res://audio/sfx_upgrade.ogg"],
	"event": ["res://audio/sfx_event.ogg"],
	"war": ["res://audio/sfx_war.ogg"],
	"trade": ["res://audio/sfx_trade.ogg"],
	"error": ["res://audio/sfx_error.ogg"],
	"breakthrough": ["res://audio/sfx_breakthrough.ogg"],
	"open": ["res://audio/sfx_open.ogg"],
}


const SFX_POOL := 4

static var inst: AudioKit = null

var _bgm: AudioStreamPlayer
var _sfx: Array = []
var _sfx_i := 0
var _paused_by_system := false
var _setup_done := false
var _scene := ""
var _want_scene := "sect"
var fade_db := 0.0
var _tween: Tween


## 挂到任意 Node 下（勿挂 Window：启动场景挂载期间 Window 忙，add_child 会被拒——4e 实测 ERR_BUSY）。
static func ensure(parent: Node) -> AudioKit:
	if inst == null or not is_instance_valid(inst):
		inst = AudioKit.new()
		inst.name = "AudioKit"
		parent.add_child(inst)
	return inst


static func refresh() -> void:
	if inst != null and is_instance_valid(inst):
		inst.apply_audio()


static func scene(n: String) -> void:
	if inst != null and is_instance_valid(inst):
		inst.set_scene(n)


static func sfx(n: String) -> bool:
	return inst != null and is_instance_valid(inst) and inst.play_sfx(n)


func setup() -> void:
	if _setup_done:
		return
	_setup_done = true
	_bgm = AudioStreamPlayer.new()
	_bgm.name = "BGM"
	add_child(_bgm)
	for i in SFX_POOL:
		var p := AudioStreamPlayer.new()
		p.name = "SFX%d" % i
		add_child(p)
		_sfx.append(p)
	_scene = ""
	apply_audio()
	set_scene(_want_scene)


func _ready() -> void:
	setup()


## 音量/静音应用到全部播放器（设置页音量滑杆与静音开关联动）。
func apply_audio() -> void:
	if not _setup_done:
		return
	var v: float = float(AppSettings.getv("volume"))
	var muted: bool = bool(AppSettings.getv("muted"))
	var db: float = -80.0
	if not muted and v > 0.001:
		db = linear_to_db(clampf(v, 0.001, 1.0))
	for p in _sfx:
		if p != null:
			p.volume_db = db + SFX_TRIM_DB if db > -79.0 else db
	if _bgm != null:
		_bgm.volume_db = db + BGM_TRIM_DB + fade_db if db > -79.0 else db


## 切换场景曲目（sect / map）：淡出 → 换曲 → 淡入；后台时只记录，回前台再播。
func set_scene(n: String) -> void:
	_want_scene = n
	if not _setup_done or not BGM_SCENES.has(n) or n == _scene:
		return
	var st := _load_any(BGM_SCENES[n])
	if st == null:
		return
	_scene = n
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	if _bgm.playing:
		_tween.tween_method(_set_fade, fade_db, -40.0, FADE_S)
		_tween.tween_callback(_swap_bgm.bind(st))
	else:
		fade_db = -40.0
		_swap_bgm(st)
	_tween.tween_method(_set_fade, -40.0, 0.0, FADE_S)


func _set_fade(v: float) -> void:
	fade_db = v
	apply_audio()


func _swap_bgm(st: AudioStream) -> void:
	_set_loop(st)
	_bgm.stream = st
	if not _paused_by_system:
		_bgm.stream_paused = false
		_bgm.play()


func current_scene() -> String:
	return _scene


func play_bgm() -> bool:
	if _bgm == null or _bgm.stream == null:
		return false
	if not _bgm.playing:
		_bgm.play()
	return true


func play_sfx(n: String) -> bool:
	if not SFX_PATHS.has(n):
		return false
	var s := _load_any(SFX_PATHS[n])
	if s == null or _sfx.is_empty():
		return false
	var p: AudioStreamPlayer = _sfx[_sfx_i]
	_sfx_i = (_sfx_i + 1) % _sfx.size()
	p.stream = s
	p.play()
	return true


static func _load_any(paths: Array) -> AudioStream:
	for path in paths:
		if ResourceLoader.exists(path):
			var s: Resource = load(path)
			if s is AudioStream:
				return s
	return null


static func _set_loop(s: AudioStream) -> void:
	# ogg/mp3/wav 均有 loop 属性（wav 用 loop_mode，这里仅对通用 loop 生效的流设置）
	if "loop" in s:
		s.set("loop", true)


func is_paused_by_system() -> bool:
	return _paused_by_system


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_paused_by_system = true
			if _bgm != null and _bgm.playing:
				_bgm.stream_paused = true
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			_paused_by_system = false
			if _bgm != null and _bgm.stream != null and not bool(AppSettings.getv("muted")):
				_bgm.stream_paused = false
				if not _bgm.playing:
					_bgm.play()


func _exit_tree() -> void:
	# 退出时释放流引用，避免 "resources still in use at exit"
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if _bgm != null:
		_bgm.stop()
		_bgm.stream = null
	for p in _sfx:
		(p as AudioStreamPlayer).stop()
		(p as AudioStreamPlayer).stream = null
	if inst == self:
		inst = null


## 测试与工具脚本退出用：先停掉并释放全部音频流，让 AudioServer 再跑两帧回收播放对象，再 quit。
## 直接 quit() 会在退出时报 "N resources still in use at exit"（播放对象要等下一次 AudioServer.update 才释放）。
static func release_all() -> void:
	if inst == null or not is_instance_valid(inst):
		return
	if inst._tween != null and inst._tween.is_valid():
		inst._tween.kill()
	if inst._bgm != null:
		inst._bgm.stop()
		inst._bgm.stream = null
	for p in inst._sfx:
		(p as AudioStreamPlayer).stop()
		(p as AudioStreamPlayer).stream = null


static func quit_tree(tree: SceneTree, code := 0) -> void:
	release_all()
	await tree.create_timer(0.3).timeout
	tree.quit(code)
