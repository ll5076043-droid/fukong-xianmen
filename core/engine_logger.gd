class_name EngineLogger
extends Logger
## v47：把引擎层的报错 / 警告（脚本错误、着色器编译失败、资源加载失败）也写进 ErrorLog，
## 手机上打开设置里的错误日志就能看到并一键复制，便于排查真机黑屏这类沙箱里复现不了的问题。

static var _inst: EngineLogger = null
static var _mx := Mutex.new()
static var engine_errors := 0
static var first_error := ""


static func install() -> void:
	if _inst != null:
		return
	_inst = EngineLogger.new()
	OS.add_logger(_inst)


func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	var kind := "warn" if error_type == ERROR_TYPE_WARNING else ("shader" if error_type == ERROR_TYPE_SHADER else ("script" if error_type == ERROR_TYPE_SCRIPT else "error"))
	var msg := rationale if rationale != "" else code
	var where := "%s:%d %s" % [file.get_file(), line, function]
	var bt := ""
	for b in script_backtraces:
		if b != null and b.get_frame_count() > 0:
			bt = " <- %s:%d" % [b.get_frame_file(0).get_file(), b.get_frame_line(0)]
			break
	_mx.lock()
	if kind != "warn":
		engine_errors += 1
		if first_error == "":
			first_error = msg
	ErrorLog.push("engine-" + kind, "%s (%s)%s" % [msg, where, bt])
	_mx.unlock()


func _log_message(message: String, error: bool) -> void:
	if not error:
		return
	_mx.lock()
	ErrorLog.push("stderr", message.strip_edges())
	_mx.unlock()
