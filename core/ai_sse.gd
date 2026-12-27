class_name AiSse
extends RefCounted
## Incremental SSE parser for OpenAI / Anthropic / Gemini streaming dialects.
var kind:="openai"
var buffer:=""
var text:=""
## v109：有的 OpenAI 兼容服务商（实测 MegaSeek）没给 tools 也会把 JSON 放进 tool_calls 的 arguments 里；正文为空时用它
var tool_text:=""
var finished:=false
var usage:Dictionary={"in":0,"out":0}
var events:=0
func _init(provider:="openai")->void:
	kind=provider if provider in ["openai","anthropic","gemini"] else "openai"
func feed(chunk:String)->String:
	buffer+=chunk
	while "\n" in buffer:
		var at:=buffer.find("\n")
		var line:=buffer.left(at).trim_suffix("\r")
		buffer=buffer.substr(at+1)
		_line(line)
	return text
func finish()->String:
	if not buffer.is_empty():_line(buffer.trim_suffix("\r"));buffer=""
	if text.strip_edges().is_empty() and not tool_text.is_empty():text=tool_text
	return text
func _line(line:String)->void:
	if finished or not line.begins_with("data:"):return
	var data:=line.substr(5).strip_edges()
	if data=="[DONE]":finished=true;return
	var parser:=JSON.new()
	if parser.parse(data)!=OK:return
	var obj:Variant=parser.data
	if not obj is Dictionary:return
	events+=1
	if kind=="anthropic":
		if obj.get("type")=="content_block_delta" and obj.get("delta") is Dictionary and obj["delta"].get("text") is String:
			text+=obj["delta"]["text"]
		if obj.get("message") is Dictionary and obj["message"].get("usage") is Dictionary:
			usage["in"]=int(obj["message"]["usage"].get("input_tokens",usage["in"]))
		if obj.get("usage") is Dictionary:
			usage["out"]=int(obj["usage"].get("output_tokens",usage["out"]))
		return
	if kind=="gemini":
		var cs:Variant=obj.get("candidates")
		if cs is Array and not cs.is_empty() and cs[0] is Dictionary and cs[0].get("content") is Dictionary:
			var parts:Variant=cs[0]["content"].get("parts")
			if parts is Array:
				for part in parts:
					if part is Dictionary and not part.get("thought",false) and part.get("text") is String:
						text+=part["text"]
		if obj.get("usageMetadata") is Dictionary:
			usage["in"]=int(obj["usageMetadata"].get("prompt_tokens",obj["usageMetadata"].get("promptTokenCount",usage["in"])))
			usage["out"]=int(obj["usageMetadata"].get("completion_tokens",obj["usageMetadata"].get("candidatesTokenCount",usage["out"])))
		return
	if obj.get("usage") is Dictionary:
		usage["in"]=int(obj.usage.get("prompt_tokens",usage["in"]))
		usage["out"]=int(obj.usage.get("completion_tokens",usage["out"]))
	var choices:Variant=obj.get("choices",[])
	if choices is Array and not choices.is_empty() and choices[0] is Dictionary:
		var delta:Variant=choices[0].get("delta",choices[0].get("message",{}))
		if delta is Dictionary and delta.get("content") is String:text+=delta.content
		if delta is Dictionary and delta.get("tool_calls") is Array:
			for tc in delta["tool_calls"]:
				if tc is Dictionary and tc.get("function") is Dictionary and tc["function"].get("arguments") is String:
					tool_text+=tc["function"]["arguments"]
static func parse_object(source:String)->Variant:
	var re:=RegEx.new()
	re.compile("(?is)<think>.*?</think>")
	var clean:=re.sub(source,"",true).strip_edges()
	var parser:=JSON.new()
	var value:Variant=parser.data if parser.parse(clean)==OK else null
	if value is Dictionary:return value
	var start:=clean.find("{");var end:=clean.rfind("}")
	if start>=0 and end>start:
		value=parser.data if parser.parse(clean.substr(start,end-start+1))==OK else null
		if value is Dictionary:return value
	return null
