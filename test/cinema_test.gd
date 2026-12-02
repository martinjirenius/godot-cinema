extends SceneTree
## Headless checks of Cinema: transitions, handheld, framing, tracking and the split-screen
## takeover. Prints CINEMA OK.
## godot --headless --path <project> --fixed-fps 60 --script res://addons/cinema/test/cinema_test.gd

var _failed := 0
var _passed := 0


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	var d := CinemaDirector.new()
	d.camera = cam
	world.add_child(d)
	var aim := Marker3D.new()
	world.add_child(aim)
	aim.position = Vector3(0, 1, 0)
	for i in 3:
		var s := CinemaShot.new()
		s.name = "shot%d" % i
		s.length = 4.0
		s.position = Vector3(0, 2, 6 + i)
		s.target = aim
		d.add_child(s)
	var all := d.shots()
	all[0].transition = CinemaShot.Transition.FADE
	all[0].transition_time = 1.0
	all[2].transition = CinemaShot.Transition.DISSOLVE
	all[2].transition_time = 1.5
	_check("the director's three shots make a 12 s cut", all.size() == 3 and is_equal_approx(d.length(), 12.0))
	var open := d.cut_state(0.0)
	var opened := d.cut_state(1.2)
	var third := d.shot_start(2)
	var dis := d.cut_state(third + 0.1)
	var after := d.cut_state(third + 1.6)
	_check("the cut fades up from black and dissolves into the third shot",
		(open["fade"] as Color).a > 0.99 and (opened["fade"] as Color).a == 0.0
		and dis["ghost"] == all[1] and float(dis["ghost_alpha"]) > 0.9 and after["ghost"] == null)
	d.pose(1, 0.5)
	_check("posing a shot puts the camera on its path",
		cam.global_position.distance_to(all[1].frame(0.5)["transform"].origin) < 0.01)

	var hand := all[1]
	hand.shake = 0.3
	hand.shake_rate = 0.45
	var h1 := hand.handheld(2.5)
	var h2 := hand.handheld(2.5)
	var sway := rad_to_deg(h1.basis.get_euler().length())
	_check("a handheld camera drifts the same way every time, under two degrees",
		h1.is_equal_approx(h2) and sway > 0.01 and sway < 2.0 and not hand.handheld(3.0).is_equal_approx(h1))

	var probe := CinemaShot.new()
	world.add_child(probe)
	probe.position = Vector3(0, 2, 6)
	probe.target = aim
	probe.framing = Vector2(-0.33, 0.2)
	var fr: Transform3D = probe.frame(0.5, 16.0 / 9.0)["transform"]
	var local := fr.affine_inverse() * aim.position
	var ty := tan(deg_to_rad(probe.fov.x) * 0.5)
	var sx := local.x / -local.z / (ty * 16.0 / 9.0)
	var sy := local.y / -local.z / ty
	_check("framing puts the target on the left third, a little high",
		absf(sx + 0.33) < 0.02 and absf(sy - 0.2) < 0.03)
	var walker := Node3D.new()
	world.add_child(walker)
	walker.position = probe.position
	probe.follow = walker
	probe.framing = Vector2.ZERO
	var before: Vector3 = probe.frame(0.5)["transform"].origin
	walker.position += Vector3(3, 0, -1)
	var moved: Vector3 = probe.frame(0.5)["transform"].origin
	_check("a tracking shot's rig moves with the subject it follows",
		moved.distance_to(before + Vector3(3, 0, -1)) < 0.001)
	world.queue_free()
	await process_frame
	await _test_takeover()
	print("%s (%d passed, %d failed)" % ["CINEMA OK" if _failed == 0 else "CINEMA FAILED", _passed, _failed])
	quit(1 if _failed > 0 else 0)


## A cutscene takes over a split-screen game: blends in, pauses the players' views, blends out.
func _test_takeover() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(64, 64)
	root.add_child(view)
	var world := Node3D.new()
	view.add_child(world)
	var player_cam := Camera3D.new()
	world.add_child(player_cam)
	var rig := Camera3D.new()
	world.add_child(rig)
	player_cam.make_current()
	var d := CinemaDirector.new()
	d.camera = rig
	d.takeover = true
	d.blend_in = 0.1
	d.blend_out = 0.1
	d.views = [view] as Array[SubViewport]
	var shot := CinemaShot.new()
	shot.length = 0.5
	shot.position = Vector3(0, 1, 4)
	d.add_child(shot)
	world.add_child(d)
	var events := []
	d.took_over.connect(func() -> void: events.append("over"))
	d.finished.connect(func() -> void: events.append("done"))
	d.play()
	for i in 15:
		await process_frame
	var covered := view.render_target_update_mode == SubViewport.UPDATE_DISABLED and d.screen() != null \
		and d.screen().modulate.a > 0.99 and d.screen().view_camera().global_position.distance_to(rig.global_position) < 0.001
	for i in 40:
		await process_frame
	_check("a cutscene takes over the split screen, pauses the players' views and gives them back",
		covered and events == ["over", "done"] and view.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE
		and d.screen().modulate.a == 0.0)
	view.queue_free()
	await process_frame


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if ok:
		_passed += 1
	else:
		_failed += 1
