extends Node3D
## v2.9.11: a floating orange "!" over the piece the compass guide points to
## (the dusk guide after the siren and K on the J page). It bobs and turns
## slowly, shows through walls so you can find it round a corner, and grows
## with distance so it stays readable from across the base. Made from two
## boxes (low-poly, no assets). The HUD owns it and moves it every frame.

const HEIGHT := 3.2        # metres above the piece's spot
const BOB := 0.18          # metres up and down
const SPIN := 1.2          # radians a second
const NEAR := 12.0         # closer than this: normal size
const MAX_SCALE := 3.0     # far away it grows to at most this
const COLOR := Color(1.0, 0.62, 0.15)

var target := Vector3.ZERO  # the spot it hangs over (ground position of the piece)
var _t := 0.0


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = COLOR
	mat.no_depth_test = true    # seen through walls and roofs
	mat.render_priority = 10
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.75, 0.22)
	bar.mesh = bm
	bar.position = Vector3(0, 0.5, 0)
	bar.material_override = mat
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bar)
	var dot := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(0.22, 0.22, 0.22)
	dot.mesh = dm
	dot.position = Vector3(0, -0.08, 0)
	dot.material_override = mat
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dot)
	visible = false


## Hang over `pos`, seen from `from` (the player), and show.
func point_at(pos: Vector3, from: Vector3) -> void:
	target = pos
	var s := scale_for(pos.distance_to(from))
	scale = Vector3.ONE * s
	position = pos + Vector3(0, HEIGHT + BOB * sin(_t * 2.5), 0)
	visible = true


## How big it is at `dist` metres: 1 up to NEAR, then growing, at most MAX_SCALE.
static func scale_for(dist: float) -> float:
	return clampf(dist / NEAR, 1.0, MAX_SCALE)


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	rotation.y = fmod(_t * SPIN, TAU)
