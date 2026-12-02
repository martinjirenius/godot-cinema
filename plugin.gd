@tool
extends EditorPlugin
## Cinema's editor side: camera gizmos for CinemaShot and the Cinema panel (bottom dock: the
## scene's CinemaDirector cut, scrubbable, with its transitions).

const ShotGizmo := preload("res://addons/cinema/editor/shot_gizmo.gd")
const CinemaPanel := preload("res://addons/cinema/editor/cinema_panel.gd")

var _shots: EditorNode3DGizmoPlugin
var _cinema: CinemaPanel


func _enter_tree() -> void:
	_shots = ShotGizmo.new()
	add_node_3d_gizmo_plugin(_shots)
	_cinema = CinemaPanel.new(self)
	add_control_to_bottom_panel(_cinema, "Cinema")
	EditorInterface.get_selection().selection_changed.connect(_find_director)
	scene_changed.connect(_find_director.unbind(1))


func _exit_tree() -> void:
	remove_node_3d_gizmo_plugin(_shots)
	EditorInterface.get_selection().selection_changed.disconnect(_find_director)
	remove_control_from_bottom_panel(_cinema)
	_cinema.queue_free()
	_cinema = null


## The Cinema panel watches the selected director (or the selected shot's), else the scene's first.
func _find_director() -> void:
	var root := EditorInterface.get_edited_scene_root()
	var pick: CinemaDirector = null
	for n in EditorInterface.get_selection().get_selected_nodes():
		if n is CinemaDirector:
			pick = n
		elif n is CinemaShot and n.get_parent() is CinemaDirector:
			pick = n.get_parent()
		if pick != null:
			break
	if pick == null:
		var d := _cinema.director
		if d != null and is_instance_valid(d) and root != null and (d == root or root.is_ancestor_of(d)):
			return
		if root != null:
			pick = root as CinemaDirector if root is CinemaDirector else _first_director(root)
	_cinema.watch(pick)


func _first_director(n: Node) -> CinemaDirector:
	for c in n.get_children():
		if c is CinemaDirector:
			return c
		var d := _first_director(c)
		if d != null:
			return d
	return null
