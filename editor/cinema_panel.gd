@tool
extends VBoxContainer
## The Cinema panel (bottom dock): the cut of the scene's CinemaDirector as the audience sees
## it, at 16:9 with its dips and dissolves, live while you edit. Scrub the bar, click a shot to
## jump to it, press Play to watch it run (through the director's animation, so the time of day,
## weather and poses keyed with it play too).

var director: CinemaDirector

var _plugin: EditorPlugin
var _play: Button
var _bar: HSlider
var _info: Label
var _shots: HBoxContainer
var _screen: CinemaCutScreen
var _frame: AspectRatioContainer
var _playing := false
var _syncing := false
var _shot_names := PackedStringArray()


func _init(plugin: EditorPlugin) -> void:
	_plugin = plugin
	name = "Cinema"
	custom_minimum_size = Vector2(0, 340)
	var top := HBoxContainer.new()
	add_child(top)
	_play = Button.new()
	_play.text = "Play"
	_play.tooltip_text = "Play the cut from here (Space in this panel)"
	_play.pressed.connect(_toggle)
	top.add_child(_play)
	_bar = HSlider.new()
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.step = 0.01
	_bar.custom_minimum_size.x = 200
	_bar.value_changed.connect(_scrub)
	top.add_child(_bar)
	_info = Label.new()
	_info.custom_minimum_size.x = 220
	top.add_child(_info)
	_shots = HBoxContainer.new()
	add_child(_shots)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.06)
	bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(bg)
	_frame = AspectRatioContainer.new()
	_frame.ratio = 16.0 / 9.0
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(_frame)
	_screen = CinemaCutScreen.new(true)
	_frame.add_child(_screen)
	_screen.rest()


## Shows `d`'s cut (null: the panel goes blank).
func watch(d: CinemaDirector) -> void:
	if d == director:
		return
	director = d
	_playing = false
	_play.text = "Play"
	_rebuild_shots()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or director == null or not is_instance_valid(director) or not director.is_inside_tree():
		_screen.rest()
		_info.text = "Select a CinemaDirector (or one of its shots)" if director == null else ""
		return
	if director.camera == null:
		_screen.rest()
		_info.text = "Give the director a camera"
		return
	var names := PackedStringArray()
	for s in director.shots():
		names.append(s.name)
	if names != _shot_names:
		_rebuild_shots()
	var total := director.length()
	if _playing:
		var t := director.time + delta
		if t >= total:
			t = total
			_playing = false
			_play.text = "Play"
		director.seek(t)
	_syncing = true
	_bar.max_value = maxf(total, 0.01)
	_bar.value = director.time
	_syncing = false
	var at := director.locate(director.time)
	var i: int = at[0]
	_info.text = "%.2f / %.1f s   shot %d of %d%s" % [director.time, total, i + 1, names.size(),
		("  " + names[i]) if i >= 0 else ""]
	for k in _shots.get_child_count():
		(_shots.get_child(k) as Button).button_pressed = k == i
	_screen.wake()
	_screen.show_cut(director.cut_state(director.time), director.camera)


func _toggle() -> void:
	if director == null:
		return
	_playing = not _playing
	if _playing and director.time >= director.length() - 0.01:
		director.seek(0.0)
	_play.text = "Pause" if _playing else "Play"


func _scrub(v: float) -> void:
	if _syncing or director == null:
		return
	_playing = false
	_play.text = "Play"
	director.seek(v)


func _rebuild_shots() -> void:
	for c in _shots.get_children():
		c.queue_free()
	_shot_names = PackedStringArray()
	if director == null:
		return
	var all := director.shots()
	for k in all.size():
		_shot_names.append(all[k].name)
		var b := Button.new()
		b.text = "%d %s" % [k + 1, all[k].name]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Jump to this shot (its still)"
		b.pressed.connect(_jump.bind(k))
		_shots.add_child(b)


func _jump(k: int) -> void:
	if director == null:
		return
	_playing = false
	_play.text = "Play"
	var all := director.shots()
	if k < all.size():
		director.pose(k, all[k].still)
		EditorInterface.get_selection().clear()
		EditorInterface.get_selection().add_node(all[k])


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_SPACE and is_visible_in_tree() \
			and get_viewport().gui_get_focus_owner() != null and is_ancestor_of(get_viewport().gui_get_focus_owner()):
		_toggle()
		get_viewport().set_input_as_handled()
