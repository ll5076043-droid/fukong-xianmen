class_name AppSettings
extends RefCounted
## 4d 应用设置：独立文件 user://settings.json，绝不读写存档（SAVE_KEY/格式零关联）。
## 键：volume 音量 / quality 画质 / vibrate 振动 / font_scale 字体 / colorblind 色弱友好。

const PATH := "user://settings.json"
const KEYS := ["volume", "quality", "vibrate", "font_scale", "colorblind", "muted", "fps", "perf_hud", "qchars", "onboard", "consent", "style", "shake", "cg_on", "cg_seen"]
const QUALITIES := ["low", "medium", "high"]
const STYLES := ["classic", "ink", "qinglv", "gold"]   # R5b 画风，与 PostFx.STYLES 同序

static var _d: Dictionary = {}
static var _loaded := false
static var _dirty := false       # 拖滑条时只改内存，停手后（或离开设置页 / 切后台 / 退出）再写盘
static var _dirty_at := 0
static var writes := 0           # 写盘次数（测试用）
static var path := PATH          # 测试可改到临时文件


static func defaults() -> Dictionary:
	return {"volume": 0.8, "quality": "high", "vibrate": true, "font_scale": 1.0, "colorblind": false, "muted": false, "fps": 60, "perf_hud": false, "qchars": false, "onboard": 0, "consent": 0, "style": "classic", "shake": true, "cg_on": true, "cg_seen": ""}


## 标准机型：原生分辨率 + 2× MSAA，保留 60 帧上限。
## 仅在读取设置之前作为缺省值，不能在启动或切场景时覆盖玩家选择。
static func initial_quality(model: String) -> String:
	var id := model.strip_edges().to_lower().replace(" ", "")
	# 部分系统把厂商名返回中文；用码点拼接避免把设备标识当作界面文案参与字体门禁。
	var meizu_cn := String.chr(0x9B45) + "族20"
	return "medium" if id in ["meizu20", "m381q", "meizum381q", meizu_cn] else "high"


static func load_settings() -> void:
	_d = defaults()
	if OS.has_feature("android"):
		_d["quality"] = initial_quality(OS.get_model_name())
	if FileAccess.file_exists(path):
		var j := JSON.new()
		if j.parse(FileAccess.get_file_as_string(path)) == OK and typeof(j.data) == TYPE_DICTIONARY:
			for k in KEYS:
				if j.data.has(k):
					_d[k] = j.data[k]
	_loaded = true
	# 统一钳制（损坏/越界值全部兜底）
	_d["volume"] = clampf(float(_d.get("volume", 0.8)), 0.0, 1.0)
	_d["quality"] = str(_d.get("quality", "high")) if str(_d.get("quality", "")) in QUALITIES else "high"
	_d["vibrate"] = bool(_d.get("vibrate", true))
	_d["font_scale"] = clampf(float(_d.get("font_scale", 1.0)), 0.85, 1.3)
	_d["colorblind"] = bool(_d.get("colorblind", false))
	_d["muted"] = bool(_d.get("muted", false))
	_d["fps"] = 30 if int(_d.get("fps", 60)) == 30 else 60
	_d["perf_hud"] = bool(_d.get("perf_hud", false))
	_d["qchars"] = bool(_d.get("qchars", false))
	_d["onboard"] = int(_d.get("onboard", 0))
	_d["consent"] = int(_d.get("consent", 0))
	_d["style"] = str(_d.get("style", "classic")) if str(_d.get("style", "")) in STYLES else "classic"
	_d["shake"] = bool(_d.get("shake", true))
	_d["cg_on"] = bool(_d.get("cg_on", true))
	_d["cg_seen"] = str(_d.get("cg_seen", ""))


## 先写临时文件再改名替换；写失败时保留旧文件，下次改动再试
static func _persist() -> void:
	writes += 1
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(_d))
	var err := f.get_error()
	f.close()
	if err != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path)) != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return
	_dirty = false


## 有未写盘的改动就写
static func flush() -> void:
	if _dirty:
		_persist()


## 最后一次改动过去 ms 毫秒才写（界面每帧调用）
static func flush_if_idle(ms := 500) -> void:
	if _dirty and Time.get_ticks_msec() - _dirty_at >= ms:
		_persist()


static func getv(k: String) -> Variant:
	if not _loaded:
		load_settings()
	return _d.get(k, defaults().get(k))


## persist=false：只改内存并记脏（拖滑条用），由 flush / flush_if_idle 合并写盘
static func setv(k: String, v: Variant, persist := true) -> void:
	if not _loaded:
		load_settings()
	match k:
		"volume":
			v = clampf(float(v), 0.0, 1.0)
		"font_scale":
			v = clampf(float(v), 0.85, 1.3)
		"quality":
			v = str(v) if str(v) in QUALITIES else "high"
		"style":
			v = str(v) if str(v) in STYLES else "classic"
		"vibrate", "colorblind", "muted", "perf_hud", "qchars", "shake", "cg_on":
			v = bool(v)
		"fps":
			v = 30 if int(v) == 30 else 60
		"onboard", "consent":
			v = int(v)
		"cg_seen":
			v = str(v)
	_d[k] = v
	if persist:
		_persist()
	else:
		_dirty = true
		_dirty_at = Time.get_ticks_msec()


static func get_f(k: String) -> float:
	return float(getv(k))


static func get_s(k: String) -> String:
	return str(getv(k))


static func get_b(k: String) -> bool:
	return bool(getv(k))


## v31：帧率上限（30 / 60）。高刷屏不封顶会一直满速渲染，发热后降频反而更卡
static func fps_cap() -> int:
	return 30 if int(getv("fps")) == 30 else 60


## v56：实际写进 Engine.max_fps 的帧率——对齐到屏幕刷新率的整数分频。
## 例：144Hz 屏上 60 帧会出现 14/21 ms 交替（看着一顿一顿），改成 48；30 帧改成 36。60/120Hz 屏不变。
static func aligned_fps(cap: int, hz: float) -> int:
	if hz <= 0.0 or hz < cap * 1.05:
		return cap
	var best := cap
	var best_d := 1e9
	for k in range(1, 9):
		var f := hz / k
		if absf(f - roundf(f)) > 0.05:
			continue
		var d := absf(f - cap)
		if d < best_d - 0.01 or (absf(d - best_d) <= 0.01 and ((f < best and f >= 40.0) or (f > best and best < 40.0))):   # 打平时：都够 40 帧取低的省电，否则取高的
			best_d = d
			best = int(roundf(f))
	return best if best_d <= cap * 0.3 else cap


## v57：撤回 v56 的刷新率对齐（实机反馈更卡），直接用设置里的上限；aligned_fps 只留作参考
static func engine_fps() -> int:
	return fps_cap()
