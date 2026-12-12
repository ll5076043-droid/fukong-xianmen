extends SceneTree
var main:Node
func _init()->void: call_deferred("run")
func run()->void:
	SaveData.dir="/tmp/task5-probe5/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main=load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	main.runtime.running=false
	assert(main.runtime.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	main.runtime.running=false
	for which in ["sect","map"]:
		main.go(which); main.ui.close()
		for i in 12: await process_frame
		await RenderingServer.frame_post_draw
	assert(main.runtime.import_game(FileAccess.get_file_as_string("res://tests/scen/s1_v3.json")))
	main.runtime.running=false
	main.go("sect"); main.ui.close()
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	RenderingServer.force_draw()
	var out:PackedStringArray=[]
	out.append("which="+str(main._which))
	out.append("cur_script="+_spath(main._cur))
	out.append("cur_children="+str(main._cur.get_child_count()))
	for n in root.find_children("*","",true,false):
		var sp=_spath(n)
		if sp.find("scenes/")!=-1:
			out.append("SCENENODE "+str(n.get_path())+" parent="+str(n.get_parent().get_path())+" script="+sp)
	for n in main.get_children():
		out.append("mchild="+n.name+" "+n.get_class()+" "+_spath(n))
	var f=FileAccess.open(OS.get_environment("HOME")+"/mcp_out/probe5.info", FileAccess.WRITE)
	for line in out: f.store_line(line)
	f.close()
	root.get_texture().get_image().save_png(OS.get_environment("HOME")+"/mcp_out/probe5_s1_sect.png")
	print("PROBE5_DONE")
	quit()
func _spath(n:Node)->String:
	var s=n.get_script()
	return s.resource_path if s else "-"
