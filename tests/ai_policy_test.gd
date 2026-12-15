extends SceneTree
func _init()->void:
	WorldExtended.JS_COMPAT = true  # v64：对拍 three.js 用旧规则
 var args:=OS.get_cmdline_user_args()
 var cases:Array=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
 var output:Array=[]
 for c in cases:
  var world:=WorldSystem.new(c.state.duplicate(true),c.world.duplicate(true),int(c.seed))
  var policy:=AiPolicy.new(world)
  var used:Dictionary={}
  var results:Array=[]
  for op in c.ops:results.append(policy.policy(op[0],op[1],used))
  output.append({"name":c.name,"results":results})
 var file:=FileAccess.open(args[1],FileAccess.WRITE)
 file.store_string(JSON.stringify(output));file.close()
 print("AI_POLICY_DONE ",cases.size())
 quit()
