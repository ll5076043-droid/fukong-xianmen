extends SceneTree
## 任务5 截图：导入 s2_full/s1_v3 场景，截宗门/大地图（窗口尺寸由 override.cfg 控制）。
var main:Node
func _init()->void: call_deferred("run")
func run()->void:
	SaveData.dir="/tmp/task5-shots/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main=load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	main.runtime.running=false
	var tag:String=os_tag()
	for fixture in ["s2_full","s1_v3"]:
		assert(main.runtime.import_game(FileAccess.get_file_as_string("res://tests/scen/"+fixture+".json")))
		main.runtime.running=false
		for which in ["sect","map"]:
			main.go(which)
			main.ui.close()
			for i in 12: await process_frame
			await RenderingServer.frame_post_draw
			var path:String=OS.get_environment("HOME")+"/mcp_out/task5_"+tag+"_"+fixture+"_"+which+".png"
			root.get_texture().get_image().save_png(path)
			print("SHOT ",path)
	print("SHOTS_ALL_DONE")
	quit()
func os_tag()->String:
	var w:Vector2i=root.size
	return "portrait" if w.y>w.x else "landscape"
