@tool
class_name CinemaShot
extends Path3D
## One camera move of a cinematic (a trailer, a cutscene, a promo still): the camera rides this
## path over `length` seconds, looking at `target`. Draw and bend the path in the 3D view like
## any Path3D; move the target (a Marker3D child, say) to aim. Put shots under a CinemaDirector,
## in the order they play, and scrub the director's `time` (or the AnimationPlayer that keys
## it) to watch the cut in the editor through its camera.
##
## A path with fewer than two points is a locked-off camera at this node.
##
## Tracking: set `follow` and the whole rig (path and all) moves with that node, as if the
## camera crew walked alongside; this node stands for where the subject was when you drew the
## path. `framing` puts the subject off centre (on a third), `aim_lag` lets the camera operator
## trail a moving subject, `shake` is a handheld camera, and `transition` says how the shot
## comes in (a cut, a dip to black, a dissolve from the shot before).

enum Transition {
	CUT, ## Straight in.
	FADE, ## The shot before dips to `fade_color` and this one comes up out of it.
	DISSOLVE, ## This shot comes up through the end of the shot before.
}

enum Ease {
	LINEAR, ## Constant speed.
	SMOOTH, ## Eases in and out, like a camera on a dolly that has weight.
	IN, ## Starts slow.
	OUT, ## Ends slow.
}

## Seconds on screen.
@export_range(0.1, 120.0, 0.1, "or_greater", "suffix:s") var length := 6.0:
	set(v):
		length = v
		_changed()
## What the camera looks at; empty = along the path.
@export var target: Node3D:
	set(v):
		target = v
		_changed()
## Field of view at the start and end of the shot, degrees (different = a zoom).
@export var fov := Vector2(40.0, 40.0):
	set(v):
		fov = v
		_changed()
## How the camera travels along the path.
@export var ease := Ease.SMOOTH:
	set(v):
		ease = v
		_changed()
## A Dutch angle: degrees the camera leans over to one side (negative, the other).
@export_range(-45.0, 45.0, 0.1, "suffix:°") var roll := 0.0:
	set(v):
		roll = v
		_changed()
@export_group("Tracking")
## Carry the whole rig with this node (a walking Ranger, a running Pokémon): the path is drawn
## relative to this shot node, which stands for where the subject was.
@export var follow: Node3D:
	set(v):
		follow = v
		_changed()
## Also turn the rig when `follow` turns (a camera that stays at the subject's side).
@export var follow_turn := false:
	set(v):
		follow_turn = v
		_changed()
## Where the target sits on screen, -1..1 each way from the centre (x right, y up); (-0.33, 0)
## puts it on the left third, looking into the frame.
@export var framing := Vector2.ZERO:
	set(v):
		framing = v
		_changed()
## Seconds the camera operator trails a moving target (in play; scrubbing shows the exact aim).
@export_range(0.0, 2.0, 0.01, "suffix:s") var aim_lag := 0.0
@export_group("Handheld")
## 0 on a tripod or dolly .. 1 a camera held at a walk (about a degree of drift and a few
## centimetres of bob, slow like a body breathing and stepping, never jitter).
@export_range(0.0, 1.0, 0.01) var shake := 0.0:
	set(v):
		shake = v
		_changed()
## How fast the hands drift, Hz (0.4 calm .. 1.5 walking).
@export_range(0.05, 4.0, 0.01, "suffix:Hz") var shake_rate := 0.6:
	set(v):
		shake_rate = v
		_changed()
## Different seeds, different hands (two shots with the same seed shake alike).
@export var shake_seed := 1:
	set(v):
		shake_seed = v
		_changed()
@export_group("Transition in")
@export var transition := Transition.CUT:
	set(v):
		transition = v
		_changed()
## Seconds the transition takes (a dip: half out of the shot before, half into this one).
@export_range(0.0, 5.0, 0.01, "suffix:s") var transition_time := 1.0:
	set(v):
		transition_time = v
		_changed()
@export var fade_color := Color.BLACK:
	set(v):
		fade_color = v
		_changed()
@export_group("Depth of field")
## Keep this in focus (the subject); empty = `focus_distance`.
@export var focus_on: Node3D:
	set(v):
		focus_on = v
		_changed()
## Metres to the sharp plane when nothing is set in `focus_on`; 0 = everything sharp.
@export_range(0.0, 200.0, 0.01, "or_greater", "suffix:m") var focus_distance := 0.0:
	set(v):
		focus_distance = v
		_changed()
## How soft what is out of focus gets (a wider aperture).
@export_range(0.0, 1.0, 0.01) var blur := 0.12:
	set(v):
		blur = v
		_changed()
@export_group("Stills")
## The moment of the shot (0..1) rendered as its still.
@export_range(0.0, 1.0, 0.01) var still := 0.5


func _ready() -> void:
	if curve == null:
		curve = Curve3D.new()
	if not curve.changed.is_connected(_changed):
		curve.changed.connect(_changed)


## 0..1 share of the path travelled at 0..1 of the shot's time.
func travel(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	match ease:
		Ease.SMOOTH:
			return t * t * (3.0 - 2.0 * t)
		Ease.IN:
			return t * t
		Ease.OUT:
			return 1.0 - (1.0 - t) * (1.0 - t)
	return t


## The camera at 0..1 of the shot: {"transform": Transform3D, "fov": float, "focus": float (0 =
## off), "blur": float}. Past 1 the camera holds the end of its move (the hands still drift);
## `aspect` is the frame's width over height, for `framing`.
func frame(t: float, aspect := 16.0 / 9.0) -> Dictionary:
	var e := travel(t)
	var rig := rig_transform()
	var xf := rig * global_transform
	var at := xf.origin
	var ahead := -xf.basis.z
	if curve != null and curve.point_count >= 2 and curve.get_baked_length() > 0.0:
		var total := curve.get_baked_length()
		var d := e * total
		at = xf * curve.sample_baked(d, true)
		var next := xf * curve.sample_baked(minf(d + 0.05, total), true)
		var prev := xf * curve.sample_baked(maxf(d - 0.05, 0.0), true)
		if next.distance_squared_to(prev) > 0.0000001:
			ahead = (next - prev).normalized()
	var look := at + ahead
	var aimed := target != null and is_instance_valid(target) and target.is_inside_tree()
	if aimed:
		look = target.global_position
	var view_fov := lerpf(fov.x, fov.y, e)
	var cam := Transform3D(Basis(), at)
	if look.distance_squared_to(at) > 0.000001:
		var up := Vector3.UP if absf((look - at).normalized().dot(Vector3.UP)) < 0.999 else Vector3.BACK
		cam = cam.looking_at(look, up)
	if aimed and framing != Vector2.ZERO:
		# Turn away from the target so it lands at `framing` on screen: yaw, then pitch.
		var ty := tan(deg_to_rad(view_fov) * 0.5)
		var yaw := atan(framing.x * ty * aspect)
		var pitch := -atan(framing.y * ty * cos(yaw))
		cam.basis = cam.basis * Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	if roll != 0.0:
		cam.basis = cam.basis * Basis(Vector3.FORWARD, deg_to_rad(roll))
	if shake > 0.0:
		cam = cam * handheld(maxf(t, 0.0) * length)
	var focus := focus_distance
	if focus_on != null and is_instance_valid(focus_on) and focus_on.is_inside_tree():
		focus = at.distance_to(focus_on.global_position)
	return {"transform": cam, "fov": view_fov, "focus": focus, "blur": blur}


## Where `follow` has carried the rig: identity without one.
func rig_transform() -> Transform3D:
	if follow == null or not is_instance_valid(follow) or not follow.is_inside_tree() or not is_inside_tree():
		return Transform3D()
	var to := follow.global_position
	var from := global_position
	var turn := Basis()
	if follow_turn:
		var a := _yaw(follow.global_basis) - _yaw(global_basis)
		turn = Basis(Vector3.UP, a)
	# Turn about the subject's old spot, then carry it to where the subject is now.
	return Transform3D(turn, to) * Transform3D(Basis(), -from)


## The handheld drift at `seconds` into the shot, in camera space: slow sways summed at
## unrelated rates so it never visibly repeats, and the same every time it is played or scrubbed.
func handheld(seconds: float) -> Transform3D:
	var x := seconds * shake_rate * TAU
	var k := float(shake_seed) * 1.618
	var yaw := _sway(x, k) * 0.9
	var pitch := _sway(x * 0.83, k + 3.1) * 0.7
	var tilt := _sway(x * 0.61, k + 7.3) * 0.5
	var bob := Vector3(_sway(x * 1.13, k + 11.0) * 0.02, _sway(x * 1.9, k + 13.0) * 0.025, 0.0)
	var b := Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), deg_to_rad(tilt)) * shake)
	return Transform3D(b, bob * shake)


## -1..1, smooth.
static func _sway(x: float, k: float) -> float:
	return sin(x + k) * 0.55 + sin(x * 2.17 + k * 1.3) * 0.3 + sin(x * 4.31 + k * 2.1) * 0.15


static func _yaw(b: Basis) -> float:
	var f := -b.z
	return atan2(-f.x, -f.z)


## Puts `camera` where the shot has it at 0..1 (and its depth of field, if it has
## CameraAttributesPractical).
func apply(camera: Camera3D, t: float) -> void:
	set_view(camera, frame(t, aspect_of(camera)))


## The width over height of what `camera` renders into.
static func aspect_of(camera: Camera3D) -> float:
	if camera == null or not camera.is_inside_tree():
		return 16.0 / 9.0
	var s := camera.get_viewport().get_visible_rect().size
	return s.x / s.y if s.y > 0.0 else 16.0 / 9.0


## Puts `camera` at a frame() result.
static func set_view(camera: Camera3D, f: Dictionary) -> void:
	camera.global_transform = f["transform"]
	camera.fov = f["fov"]
	var attrs := camera.attributes as CameraAttributesPractical
	if attrs == null:
		return
	var focus: float = f["focus"]
	attrs.dof_blur_far_enabled = focus > 0.0
	attrs.dof_blur_near_enabled = focus > 0.0
	if focus > 0.0:
		attrs.dof_blur_far_distance = focus + 1.0
		attrs.dof_blur_far_transition = maxf(focus * 1.5, 2.0)
		attrs.dof_blur_near_distance = focus * 0.5
		attrs.dof_blur_near_transition = focus * 0.4
		attrs.dof_blur_amount = f["blur"]


func _changed() -> void:
	if is_inside_tree():
		update_gizmos()
	var d := get_parent() as CinemaDirector if is_inside_tree() else null
	if d != null:
		d.refresh()
