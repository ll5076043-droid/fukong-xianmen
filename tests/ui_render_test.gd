extends SceneTree
var main:Node
func _init()->void:
	call_deferred("run")
func run()->void:
	SaveData.dir="/tmp/ui-render-2e/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main=load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	main.runtime.running=false
	for fixture in ["s1_v3","s2_full"]:
		assert(main.runtime.import_game(FileAccess.get_file_as_string("res://tests/scen/"+fixture+".json")))
		main.runtime.running=false
		for which in ["sect","map"]:
			main.go(which)
			main.ui.close()
			for i in 12:await process_frame
			await RenderingServer.frame_post_draw
			print("DRAW_MEASURE ",fixture," ",which," buildings=",main.runtime.state["buildings"].size()," disciples=",main.runtime.state["disciples"].size()," draw=",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," objects=",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_OBJECTS_IN_FRAME))
			root.get_texture().get_image().save_png(OS.get_environment("HOME")+"/mcp_out/2e_"+fixture+"_"+which+".png")
	print("UI_RENDER_ALL_PASS")
	AudioKit.quit_tree(self)
