class_name ShareKit
extends RefCounted
## 4c 导出/分享：安卓走系统分享 Intent 与 MediaStore「下载」（均不需要存储权限），
## 桌面/无插件环境降级为剪贴板与本地文件。设备相关路径未实机验证。

static func _native() -> Object:
	if Engine.has_singleton("FukongAI"):
		return Engine.get_singleton("FukongAI")
	return null


## 分享纯文本。安卓：ACTION_SEND chooser；否则降级为剪贴板。永不抛错。
static func share(title: String, text: String) -> Dictionary:
	var n := _native()
	if n != null and n.has_method("shareText"):
		var r := str(n.call("shareText", title, text))
		if r == "ok":
			return {"ok": true, "how": "intent"}
	DisplayServer.clipboard_set(text)
	return {"ok": true, "how": "clipboard"}


## 保存到系统「下载」目录（MediaStore，API29+，无需任何存储权限）。
static func save_downloads(filename: String, text: String) -> Dictionary:
	var n := _native()
	if n != null and n.has_method("saveDownloads"):
		var r := str(n.call("saveDownloads", filename, text))
		if r.begins_with("ok"):
			return {"ok": true, "how": "mediastore", "name": filename}
		return {"ok": false, "err": r.trim_prefix("error:")}
	return {"ok": false, "err": "保存到下载仅安卓可用（桌面请用「导出到文件」或复制）"}


## 桌面落盘（FileDialog 选路径后调用；也可用于测试）。
static func save_file(path: String, text: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "err": "无法写入 " + path}
	f.store_string(text)
	f.close()
	return {"ok": true, "how": "file", "path": path}
