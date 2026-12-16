extends SceneTree
## Offline boundary test: the Android bridge is the source of per-build host rules.
class NativePolicyStub extends RefCounted:
	var checked: Array[String] = []
	func urlCheck(url: String) -> String:
		checked.append(url)
		return "本包不允许此明文地址" if url.begins_with("http://192.168.") else ""

func _init() -> void: call_deferred("run")

func run() -> void:
	var transport := AiTransport.new()
	root.add_child(transport)
	var lan := "http://192.168.1.10:11434/v1"
	# The desktop fallback still supports a LAN model, but not ambiguous IPv4 literals.
	assert(transport.url_check(lan).is_empty())
	for host in ["010.0.0.1", "192.168.+1.1", "127.0.0.256"]:
		assert(not transport.url_check("http://" + host + "/v1").is_empty())
	var stub := NativePolicyStub.new()
	transport.native = stub
	assert(not transport.url_check(lan).is_empty())
	assert(transport.key_set("placeholder", lan).begins_with("error:"))
	var result := await transport.wait(transport.request(lan, {}))
	assert(result[0] == -4 and transport.active.is_empty())
	assert(stub.checked == [lan, lan, lan])
	assert(transport.url_check("http://127.0.0.1:11434/v1").is_empty())
	assert(transport.url_check("https://example.test/v1").is_empty())
	transport.queue_free()
	await process_frame
	print("AI_NETWORK_POLICY_ALL_PASS")
	quit()
