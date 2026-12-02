@tool
class_name CinemaDirector
extends Node
## Plays a cut: its CinemaShot children one after another, through one `camera`. Scrub `time` in
## the inspector and the camera moves in the editor (tick Preview on the camera in the 3D view to
## look through it).
##
## For more than the camera (a time of day, weather, a character's pose, a title), key them in an
## AnimationPlayer together with this director's `time`, and set `animation` and `clip`: then
## scrubbing that animation in the editor previews everything at once, and play(), seek() and
## the render tool go through the animation. tools/render_shots.gd renders each shot's still;
## `godot --write-movie cut.avi <scene> -- --play-cut` records the whole cut and quits at its end.
##
## Shots say how they come in (a cut, a dip, a dissolve; see CinemaShot), and the director puts
## the dip and the dissolve on screen in game; the editor's Cinema panel (bottom dock) previews
## them while you scrub.
##
## Cutscenes in a split-screen game: tick `takeover`. play() then blends from the players' views
## into the cut, full screen, and back out at its end (`blend_in`, `blend_out`); list the
## players' SubViewports in `views` and they stop rendering while the cut covers them. The
## camera is then only a rig the shots move: the cut is shown through the director's own.

## A new shot began (index into shots()).
signal shot_started(index: int, shot: CinemaShot)
## The cut reached its end (not when looping; with `takeover`, once it has blended out).
signal finished
## A takeover blended fully in (the players' views are covered and paused).
signal took_over

## The camera the shots move.
@export var camera: Camera3D:
	set(v):
		camera = v
		refresh()
## Seconds into the whole cut; key it in an AnimationPlayer to drive the camera with the rest.
@export_range(0.0, 600.0, 0.01, "or_greater", "suffix:s") var time := 0.0:
	set(v):
		time = maxf(v, 0.0)
		refresh()
## Optional: the AnimationPlayer whose `clip` keys this director's time and everything else in
## the cut.
@export var animation: AnimationPlayer
@export var clip := &""
@export_group("Playback")
## Play the cut when the game starts.
@export var autoplay := false
## Start over at the end.
@export var loop := false
## Move the camera while editing (off leaves the camera where you put it).
@export var preview_in_editor := true
## Dip to black over the last this many seconds of the cut (0 = end on the picture).
@export_range(0.0, 5.0, 0.01, "suffix:s") var end_fade := 0.0
@export_group("Takeover")
## Show the cut full screen over the game while it plays (a cutscene in a split-screen game).
@export var takeover := false
## Seconds to blend from the game into the cut, and back out after it.
@export_range(0.0, 5.0, 0.01, "suffix:s") var blend_in := 0.6
@export_range(0.0, 5.0, 0.01, "suffix:s") var blend_out := 0.6
## The players' views: they stop rendering while the cut covers them.
@export var views: Array[SubViewport] = []

var playing := false

var _shot := -1
var _layer: CanvasLayer
var _screen: CinemaCutScreen
var _cover := 0.0
var _since := 0.0
var _leaving := -1.0
var _paused: Dictionary = {}
var _aim := Basis()
var _aim_time := -1.0
var _rig_was_current := false


func _ready() -> void:
	if Engine.is_editor_hint():
		refresh()
		return
	if autoplay or OS.get_cmdline_user_args().has("--play-cut"):
		play.call_deferred()
	refresh()


func _exit_tree() -> void:
	if _layer != null and is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	_screen = null
	_resume_views()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if playing:
		_since += delta
	if _leaving >= 0.0:
		_blend_out(delta)
	elif _anim_ready():
		if playing and not animation.is_playing():
			_end()
	elif playing:
		var t := time + delta
		if t >= length():
			if loop:
				t = fmod(t, maxf(length(), 0.001))
			else:
				time = length()
				_end()
				t = -1.0
		if t >= 0.0:
			time = t
	_composite()


## The shots, in the order they play.
func shots() -> Array[CinemaShot]:
	var out: Array[CinemaShot] = []
	for c in get_children():
		if c is CinemaShot:
			out.append(c)
	return out


## Seconds the whole cut lasts.
func length() -> float:
	var total := 0.0
	for s in shots():
		total += s.length
	return total


## When shot `i` (0-based) starts, seconds.
func shot_start(i: int) -> float:
	var total := 0.0
	var all := shots()
	for k in mini(i, all.size()):
		total += all[k].length
	return total


## [shot index, 0..1 into it] at `t` seconds; [-1, 0] without shots.
func locate(t: float) -> Array:
	var all := shots()
	var start := 0.0
	for i in all.size():
		var l := all[i].length
		if t < start + l or i == all.size() - 1:
			return [i, clampf((t - start) / maxf(l, 0.001), 0.0, 1.0)]
		start += l
	return [-1, 0.0]


## The shot showing now (0-based), or -1.
func current_shot() -> int:
	return int(locate(time)[0])


## Plays from `from` seconds (through the AnimationPlayer when one is set).
func play(from := 0.0) -> void:
	playing = true
	_leaving = -1.0
	if takeover and not Engine.is_editor_hint():
		if _cover <= 0.0:
			_take_over()
		else:
			# Already (partly) over the game: carry on from there.
			_since = blend_in * _cover
	if _anim_ready():
		animation.play(clip)
		animation.seek(from, true)
	else:
		time = from


func stop() -> void:
	playing = false
	if _anim_ready():
		animation.pause()


## Jumps to `t` seconds and shows that moment (animation included) without playing.
func seek(t: float) -> void:
	if _anim_ready():
		if animation.current_animation != String(clip):
			animation.play(clip)
		animation.seek(t, true)
		if not playing:
			animation.pause()
	time = t


## Jumps to 0..1 into shot `i` (0-based).
func pose(i: int, t: float) -> void:
	var all := shots()
	if i < 0 or i >= all.size():
		return
	seek(shot_start(i) + clampf(t, 0.0, 0.9999) * all[i].length)


## Puts the camera where the cut has it now.
func refresh() -> void:
	if not is_inside_tree() or camera == null or not is_instance_valid(camera):
		return
	if Engine.is_editor_hint() and not preview_in_editor:
		return
	var at := locate(time)
	var i: int = at[0]
	if i < 0:
		return
	var shot := shots()[i]
	if not shot.is_inside_tree():
		return
	shot.apply(camera, at[1])
	if not Engine.is_editor_hint():
		_trail_aim(shot, i != _shot)
	if i != _shot:
		_shot = i
		shot_started.emit(i, shot)


## What is on screen at `t` seconds: {"shot": CinemaShot, "t": 0..1 into it, "ghost": the shot
## before while this one dissolves in (or null), "ghost_t", "ghost_alpha": 0..1, "fade": Color
## of a dip (alpha 0 = none)}.
func cut_state(t: float) -> Dictionary:
	var out := {"shot": null, "t": 0.0, "ghost": null, "ghost_t": 1.0, "ghost_alpha": 0.0, "fade": Color(0, 0, 0, 0)}
	var all := shots()
	var at := locate(t)
	var i: int = at[0]
	if i < 0:
		return out
	var shot := all[i]
	out["shot"] = shot
	out["t"] = at[1]
	var into := t - shot_start(i)
	var left := shot.length - into
	var dip := 0.0
	var dip_color := Color.BLACK
	# Coming in.
	var tt := maxf(shot.transition_time, 0.001)
	if shot.transition == CinemaShot.Transition.FADE and into < tt * 0.5:
		dip = 1.0 - into / (tt * 0.5)
		dip_color = shot.fade_color
	elif shot.transition == CinemaShot.Transition.DISSOLVE and i > 0 and into < tt:
		var before := all[i - 1]
		var k := clampf(into / tt, 0.0, 1.0)
		out["ghost"] = before
		out["ghost_t"] = 1.0 + into / maxf(before.length, 0.001)
		out["ghost_alpha"] = 1.0 - k * k * (3.0 - 2.0 * k)
	# Going out, into the next shot's dip.
	if i + 1 < all.size():
		var next := all[i + 1]
		var nt := maxf(next.transition_time, 0.001)
		if next.transition == CinemaShot.Transition.FADE and left < nt * 0.5:
			var d := 1.0 - left / (nt * 0.5)
			if d > dip:
				dip = d
				dip_color = next.fade_color
	elif end_fade > 0.0 and left < end_fade:
		dip = maxf(dip, 1.0 - left / end_fade)
	if dip > 0.0:
		var c := dip_color
		c.a = dip * dip_color.a
		out["fade"] = c
	return out


## The director's own picture of the cut in game (the dissolve, the dip, the takeover), or null.
func screen() -> CinemaCutScreen:
	return _screen


func _anim_ready() -> bool:
	return animation != null and is_instance_valid(animation) and clip != &"" and animation.has_animation(clip)


func _end() -> void:
	playing = false
	if takeover and _layer != null and not Engine.is_editor_hint():
		_leaving = 0.0
		_resume_views()
		return
	_finish()


func _finish() -> void:
	finished.emit()
	if OS.get_cmdline_user_args().has("--play-cut") and not Engine.is_editor_hint():
		get_tree().quit()


## The camera operator trails a moving target by the shot's aim_lag (game time; snaps on a cut
## or a jump).
func _trail_aim(shot: CinemaShot, cut: bool) -> void:
	if shot.aim_lag <= 0.0 or not playing:
		_aim_time = -1.0
		return
	var want := camera.global_basis.orthonormalized()
	var jumped := _aim_time < 0.0 or cut or time < _aim_time or time - _aim_time > 0.25
	if not jumped:
		var dt := time - _aim_time
		var k := 1.0 - exp(-dt / shot.aim_lag)
		_aim = Basis(_aim.get_rotation_quaternion().slerp(want.get_rotation_quaternion(), k))
	else:
		_aim = want
	_aim_time = time
	camera.global_basis = _aim


## Builds the in-game picture (only when something needs it) and shows the cut on it.
func _composite() -> void:
	if camera == null or not is_instance_valid(camera):
		return
	if takeover and not playing and _leaving < 0.0:
		return
	var state := cut_state(time)
	if _screen == null:
		var needed: bool = takeover or state["ghost"] != null or (state["fade"] as Color).a > 0.0
		if not needed:
			return
		_layer = CanvasLayer.new()
		_layer.name = "Cut"
		_layer.layer = 90
		# A takeover covers the whole window (the director may live inside one player's view);
		# otherwise the dip and dissolve go over whatever the camera renders into.
		var vp: Viewport = get_tree().root if takeover else camera.get_viewport()
		vp.add_child(_layer, false, INTERNAL_MODE_BACK)
		_screen = CinemaCutScreen.new(takeover)
		_layer.add_child(_screen)
	if takeover and _leaving < 0.0 and playing:
		var was := _cover
		_cover = clampf(_since / blend_in, 0.0, 1.0) if blend_in > 0.0 else 1.0
		if _cover >= 1.0 and was < 1.0:
			_pause_views()
			took_over.emit()
	if takeover:
		_screen.modulate.a = _cover
	_screen.show_cut(state, camera, true)


func _take_over() -> void:
	_cover = 0.0
	_since = 0.0
	if _screen != null and not _screen.own_view:
		_layer.queue_free()
		_layer = null
		_screen = null
	if _screen != null:
		_screen.wake()
	# The camera is only a rig now: it needn't render its own viewport too.
	_rig_was_current = camera != null and camera.current
	if _rig_was_current:
		camera.clear_current(false)


func _blend_out(delta: float) -> void:
	_leaving += delta
	_cover = 1.0 - clampf(_leaving / blend_out, 0.0, 1.0) if blend_out > 0.0 else 0.0
	if _cover > 0.0:
		return
	_leaving = -1.0
	if _screen != null:
		_screen.rest()
		_screen.modulate.a = 0.0
	if _rig_was_current and camera != null:
		camera.make_current()
	_finish()


func _pause_views() -> void:
	for v in views:
		if v != null and is_instance_valid(v) and not _paused.has(v):
			_paused[v] = v.render_target_update_mode
			v.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _resume_views() -> void:
	for v: SubViewport in _paused:
		if is_instance_valid(v):
			v.render_target_update_mode = _paused[v]
	_paused.clear()
