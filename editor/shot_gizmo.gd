@tool
extends EditorNode3DGizmoPlugin
## Shows where a CinemaShot's camera looks: a small camera at the start and end of its path, with
## a line from each to the target. (The path itself is Path3D's own gizmo.)


func _init() -> void:
	create_material("start", Color(0.4, 0.85, 1.0))
	create_material("end", Color(0.4, 0.85, 1.0, 0.45))


func _get_gizmo_name() -> String:
	return "CinemaShot"


func _has_gizmo(node: Node3D) -> bool:
	return node is CinemaShot


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var shot := gizmo.get_node_3d() as CinemaShot
	var inv := shot.global_transform.affine_inverse()
	for k in 2:
		var f := shot.frame(float(k))
		var xf: Transform3D = inv * (f["transform"] as Transform3D)
		var lines := PackedVector3Array()
		# A little frustum, 0.6 m deep, the shape of the field of view.
		var depth := 0.6
		var half := tan(deg_to_rad(float(f["fov"]) * 0.5)) * depth
		var w := half * 16.0 / 9.0
		var tip := xf.origin
		var corners: Array[Vector3] = []
		for c: Vector2 in [Vector2(-w, -half), Vector2(w, -half), Vector2(w, half), Vector2(-w, half)]:
			corners.append(xf * Vector3(c.x, c.y, -depth))
		for i in 4:
			lines.append_array([tip, corners[i], corners[i], corners[(i + 1) % 4]])
		if shot.target != null and is_instance_valid(shot.target):
			lines.append_array([tip, inv * shot.target.global_position])
		gizmo.add_lines(lines, get_material("start" if k == 0 else "end", gizmo))
