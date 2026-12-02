@tool
class_name CinemaCutScreen
extends Control
## What a CinemaDirector puts on screen besides its camera: the end of the shot before during a
## dissolve (seen through a second camera, live), and the colour of a dip. With `own_view` it
## also shows the cut itself through its own camera, full size: that is how a cutscene takes
## over a split-screen game, and how the editor's Cinema panel previews the cut.
##
## The director makes and feeds these itself; you don't add one by hand.

## Show the cut through this screen's own camera (else only the dissolve and the dip, over
## whatever the director's camera renders into).
var own_view := false

var _main_vp: SubViewport
var _main_cam: Camera3D
var _ghost_box: SubViewportContainer
var _ghost_vp: SubViewport
var _ghost_cam: Camera3D
var _fade: ColorRect


func _init(with_view := false) -> void:
	own_view = with_view
	name = "CutScreen"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if own_view:
		var box := _view_box()
		add_child(box)
		_main_vp = box.get_child(0)
		_main_cam = _main_vp.get_child(0)
	_ghost_box = _view_box()
	_ghost_box.visible = false
	add_child(_ghost_box)
	_ghost_vp = _ghost_box.get_child(0)
	_ghost_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_ghost_cam = _ghost_vp.get_child(0)
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.color = Color(0, 0, 0, 0)
	add_child(_fade)


## Shows the cut at `state` (CinemaDirector.cut_state()). `source` is the director's camera:
## its environment, attributes and layers carry over, and with `from_source` (in game, where it
## may trail its target) the own view copies it rather than placing its camera from the shot.
func show_cut(state: Dictionary, source: Camera3D, from_source := false) -> void:
	var world: World3D = source.get_world_3d() if source != null and source.is_inside_tree() else null
	var aspect := size.x / size.y if size.y > 0.0 else 16.0 / 9.0
	if own_view:
		if world != null and _main_vp.world_3d != world:
			_main_vp.world_3d = world
		_like(_main_cam, source, false)
		var shot := state.get("shot") as CinemaShot
		if from_source and source != null:
			_main_cam.global_transform = source.global_transform
			_main_cam.fov = source.fov
		elif shot != null and shot.is_inside_tree():
			CinemaShot.set_view(_main_cam, shot.frame(state["t"], aspect))
	var ghost := state.get("ghost") as CinemaShot
	var ghost_a: float = state.get("ghost_alpha", 0.0)
	var dissolving := ghost != null and ghost.is_inside_tree() and ghost_a > 0.0 and world != null
	_ghost_box.visible = dissolving
	_ghost_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if dissolving else SubViewport.UPDATE_DISABLED
	if dissolving:
		if _ghost_vp.world_3d != world:
			_ghost_vp.world_3d = world
		_like(_ghost_cam, source, true)
		CinemaShot.set_view(_ghost_cam, ghost.frame(state["ghost_t"], aspect))
		_ghost_box.modulate.a = ghost_a
	_fade.color = state.get("fade", Color(0, 0, 0, 0))


## The camera this screen shows the cut through (own_view only).
func view_camera() -> Camera3D:
	return _main_cam


## Stops rendering (the screen's views stay as they are until shown again).
func rest() -> void:
	if _main_vp != null:
		_main_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_ghost_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func wake() -> void:
	if _main_vp != null:
		_main_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _view_box() -> SubViewportContainer:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	var vp := SubViewport.new()
	vp.audio_listener_enable_3d = false
	box.add_child(vp)
	var cam := Camera3D.new()
	cam.current = true
	vp.add_child(cam)
	return box


## `cam` sees the world the way `source` does. The ghost gets its own copy of the attributes,
## since each camera focuses on its own shot.
func _like(cam: Camera3D, source: Camera3D, own_attributes: bool) -> void:
	if source == null:
		return
	cam.environment = source.environment
	cam.cull_mask = source.cull_mask
	cam.near = source.near
	cam.far = source.far
	cam.keep_aspect = source.keep_aspect
	if source.attributes == null:
		cam.attributes = null
	elif not own_attributes:
		cam.attributes = source.attributes
	elif cam.attributes == null or cam.get_meta(&"attrs_of", null) != source.attributes:
		cam.attributes = source.attributes.duplicate()
		cam.set_meta(&"attrs_of", source.attributes)
