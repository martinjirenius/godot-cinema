extends SceneTree
## Renders a still of every shot of a scene's CinemaDirector (at each shot's `still` moment, with
## its AnimationPlayer seeked there, so the light, weather and poses match the cut). Works for any
## scene with a director. If the scene's root has a `settled() -> bool` method (a streamed world
## that has finished loading, say), rendering waits for it first. Needs a real renderer (not
## --headless); without a GPU run it under xvfb with lavapipe.
##
##   godot --path . --resolution 1920x1080 --fixed-fps 30 \
##       --script res://addons/cinema/tools/render_shots.gd -- \
##       --scene=res://trailer/trailer.tscn --out=/tmp/stills [--shots=1,3] [--settle=24]
##
## Each still is <n>_<shot name>.png in --out. For the moving cut, record with Movie Maker:
##   godot --path . --write-movie cut.avi --fixed-fps 30 res://trailer/trailer.tscn -- --play-cut


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var out := "user://stills"
	var scene_path := ""
	var only: Array[int] = []
	var settle := 24
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--scene="):
			scene_path = arg.trim_prefix("--scene=")
		elif arg.begins_with("--shots="):
			for s in arg.trim_prefix("--shots=").split(","):
				only.append(int(s))
		elif arg.begins_with("--settle="):
			settle = int(arg.trim_prefix("--settle="))
	if scene_path == "":
		printerr("render_shots: give --scene=res://...")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var root: Node = (load(scene_path) as PackedScene).instantiate()
	get_root().add_child(root)
	var director := _find(root)
	if director == null:
		printerr("render_shots: no CinemaDirector in ", scene_path)
		quit(1)
		return
	director.stop()
	if director.camera != null:
		director.camera.make_current()
	# Let the scene settle first (a streamed world loading round the camera, say).
	var frames := 0
	while root.has_method(&"settled") and not root.call(&"settled") and frames < 600:
		await process_frame
		frames += 1
	var shots := director.shots()
	for i in shots.size():
		if not only.is_empty() and not only.has(i + 1):
			continue
		for f in settle:
			director.pose(i, shots[i].still)
			await process_frame
		director.pose(i, shots[i].still)
		await RenderingServer.frame_post_draw
		var path := out.path_join("%d_%s.png" % [i + 1, shots[i].name])
		get_root().get_texture().get_image().save_png(path)
		print("saved ", path)
	quit()


func _find(n: Node) -> CinemaDirector:
	if n is CinemaDirector:
		return n
	for c in n.get_children():
		var d := _find(c)
		if d != null:
			return d
	return null
