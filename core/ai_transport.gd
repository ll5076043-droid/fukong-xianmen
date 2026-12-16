class_name AiTransport
extends Node
signal chunk(id:int,text:String)
signal completed(id:int,status:int,body:String,error:String)
var native:Object
var next_id:=1
var active:Dictionary={}
# Every finished request stores [status,body,error] here so wait(id) works even
# when completion happened before the caller started awaiting. No key material.
var results:Dictionary={}
# Desktop fallback holds a key in memory only. Never serialize this object.
var _memory_key:=""
var _memory_host:=""
func _ready()->void:
	if Engine.has_singleton("FukongAI"):
		native=Engine.get_singleton("FukongAI")
		native.http_chunk.connect(func(id,text):chunk.emit(id,text))
		native.http_done.connect(_native_done)
static func url_host(url:String)->String:
	var re:=RegEx.new()
	re.compile("^https?://([^/@?#:]+)(?::[0-9]+)?(?:/[^#]*)?$")
	var found:=re.search(url)
	return found.get_string(1).to_lower() if found else ""
func url_check(url:String)->String:
	var host:=url_host(url)
	if host.is_empty():return "地址格式不正确"
	# The Android plugin consults the installed APK's per-host policy. Don't
	# silently fall back to the broader desktop LAN rules on Android.
	if native:return str(native.urlCheck(url))
	if url.begins_with("https://"):return ""
	if OS.has_feature("android"):return "本机网络策略不可用，请使用 HTTPS"
	if host=="localhost" or host.ends_with(".local"):return ""
	var parts:PackedStringArray=host.split(".")
	if parts.size()==4:
		for part in parts:
			if not part.is_valid_int() or int(part)<0 or int(part)>255 or str(int(part))!=part:return "地址格式不正确"
		var x:=int(parts[0]);var y:=int(parts[1])
		if x==127 or x==10 or (x==192 and y==168) or (x==172 and y>=16 and y<=31):return ""
	return "公网地址必须使用 HTTPS"
func key_set(key:String,url:String)->String:
	var bad:=url_check(url)
	if not bad.is_empty():return "error:"+bad
	if key.strip_edges().is_empty() or key.length()>400:return "error:Key 为空或过长"
	if native:return native.keySet(key,url)
	_memory_key=key.strip_edges();_memory_host=url_host(url)
	return "memory"
func key_info()->Dictionary:
	if native:
		var info:Variant=JSON.parse_string(native.keyInfo())
		return info if info is Dictionary else {"has":false,"secure":false}
	return {"has":not _memory_key.is_empty(),"mask":"****" if not _memory_key.is_empty() else "","host":_memory_host,"secure":false}
func key_clear()->void:
	for id in active.keys():cancel(id)
	if native:native.keyClear()
	_memory_key="";_memory_host=""
## POST JSON. `headers` values may contain the {{KEY}} placeholder, which is
## substituted natively (host-bound) or on desktop after a host match check.
## Omitting headers sends Authorization: Bearer {{KEY}} as before.
func request(url:String,body:Dictionary,timeout_ms:=30000,headers:Dictionary={}) -> int:
	var id:=next_id;next_id+=1
	var bad:=url_check(url)
	if not bad.is_empty():
		_reject.call_deferred(id,-4,bad);return id
	var host:=url_host(url)
	var hdr:Dictionary={"Content-Type":"application/json"}
	if headers.is_empty():
		hdr["Authorization"]="Bearer {{KEY}}"
	else:
		for k in headers:hdr[str(k)]=str(headers[k])
	var need:=false
	for k in hdr:
		if "{{KEY}}" in str(hdr[k]):need=true;break
	if need:
		var info:=key_info()
		if not info.get("has",false) or info.get("host","")!=host:
			_reject.call_deferred(id,-4,"请为当前服务商设置 Key");return id
	active[id]=true
	if native:
		native.postStream(id,url,JSON.stringify(hdr),JSON.stringify(body),timeout_ms)
	else:
		var lines:PackedStringArray=[]
		var mismatch:=false
		for k in hdr:
			var v:=str(hdr[k])
			if "{{KEY}}" in v:
				if _memory_host!=host:mismatch=true;break
				v=v.replace("{{KEY}}",_memory_key)
			lines.append(str(k)+": "+v)
		if mismatch:
			active.erase(id);_reject.call_deferred(id,-4,"Key 与服务商地址不一致");return id
		var http:=HTTPRequest.new()
		http.max_redirects=0;http.body_size_limit=512*1024;http.timeout=clampf(timeout_ms/1000.0,3,120)
		add_child(http);active[id]=http
		http.request_completed.connect(func(result,status,_headers,data):
			if not active.has(id):return
			active.erase(id);http.queue_free()
			if result==HTTPRequest.RESULT_SUCCESS and status>=200 and status<300:
				_finish(id,status,data.get_string_from_utf8(),"")
			elif result==HTTPRequest.RESULT_SUCCESS:
				_finish(id,status,"","HTTP "+str(status))
			else:
				_finish(id,-1,"","请求失败"))
		var error:=http.request(url,lines,HTTPClient.METHOD_POST,JSON.stringify(body))
		if error!=OK:
			active.erase(id);http.queue_free();_reject.call_deferred(id,-1,"请求无法启动")
	return id
## Await one request by id. Returns [status:int, body:String, error:String].
func wait(id:int)->Array:
	while not results.has(id):await completed
	var r:Variant=results[id]
	results.erase(id)
	return r if r is Array else [-1,"","内部错误"]
func _reject(id:int,status:int,error:String)->void:_finish(id,status,"",error)
func _finish(id:int,status:int,body:String,error:String)->void:
	if status<0 or status>=300:
		ErrorLog.push("http","HTTP "+str(status)+" "+str(error))
	results[id]=[status,body,error]
	completed.emit(id,status,body,error)
func _native_done(id:int,status:int,body:String,error:String)->void:
	if not active.has(id):return
	active.erase(id);_finish(id,status,body,error)
func cancel(id:int)->void:
	if not active.has(id):return
	if native:native.cancel(id)
	else:
		var http:HTTPRequest=active[id]
		active.erase(id);http.cancel_request();http.queue_free();_finish(id,-3,"","已取消")
func _exit_tree()->void:
	for id in active.keys():cancel(id)
