extends SceneTree
var count:=0
var transport:AiTransport
func check(ok:bool,label:String)->void:
	assert(ok,label);count+=1;print("PASS ",label)
func _init()->void:call_deferred("run")
func send(model:String,timeout_ms:=10000)->Array:
	transport.request("http://localhost:18790/v1/chat/completions",{"model":model,"messages":[{"role":"system","content":"#task=test"}]},timeout_ms)
	return await transport.completed
func run()->void:
	transport=AiTransport.new();root.add_child(transport)
	await process_frame
	transport.key_set("sk-x","http://localhost:18790/v1")
	var result:Array=await send("mock-ok")
	check(result[1]==200 and JSON.parse_string(result[2]).has("choices"),"desktop actual HTTP success")
	transport.key_set("bad","http://localhost:18790/v1")
	result=await send("mock-ok")
	check(result[1]==401 and result[2]=="","HTTP error body not exposed")
	transport.key_set("sk-x","http://localhost:18790/v1")
	transport.request("http://127.0.0.1:18790/v1/chat/completions",{})
	result=await transport.completed
	check(result[1]==-4,"key not retargeted to another host")
	transport.request("http://example.test/v1",{})
	result=await transport.completed
	check(result[1]==-4,"public cleartext blocked before network")
	var id:=transport.request("http://localhost:18790/v1/chat/completions",{"model":"mock-slow","messages":[]})
	get_tree_timer_cancel(id)
	result=await transport.completed
	check(result[1]==-3 and transport.active.is_empty(),"actual request cancelled")
	result=await send("mock-slow",3000)
	check(result[1]<0 and transport.active.is_empty(),"actual request timed out")
	transport.key_clear()
	result=await send("mock-ok")
	check(result[1]==-4,"no key offline rejection")
	transport.queue_free()
	print("AI_HTTP_ALL_PASS ",count)
	quit()
func get_tree_timer_cancel(id:int)->void:
	await create_timer(.15).timeout
	transport.cancel(id)
