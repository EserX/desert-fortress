extends Node3D
## v2.15: the acid a Spitter's glob leaves where it splashes: a green splat
## stuck to the wall or the sand that sizzles and fades. On a building piece
## it keeps eating in for a few seconds (the glob does the rest of its wall
## damage that way), and goes when the piece does. Short-lived, not saved.

const SECONDS := 4.5
const FADE := 1.5
## Share of a glob's wall damage done over BURN_SECONDS instead of at once.
const BURN_SHARE := 0.4
const BURN_SECONDS := 3.0
const BURN_TICKS := 6
## At most this many splats at once (the oldest goes first).
const MAX_SPLATS := 24
const GROUP := "acid_splats"

var normal := Vector3.UP
var building              # Building, when it sticks to a piece
var piece_key := ""
var burn := 0.0           # wall damage still to do over BURN_SECONDS
var _age := 0.0
var _ticks := 0
var _mat: StandardMaterial3D
var _blobs: Node3D


## Leaves a splat at `at` on a surface facing `n`; on a piece it burns `burn` more damage.
static func spawn(parent: Node, at: Vector3, n: Vector3, bld = null, key := "", burn_damage := 0.0) -> Node3D:
	var old: Array[Node] = parent.get_tree().get_nodes_in_group(GROUP)
	if old.size() >= MAX_SPLATS:
		old[0].queue_free()
		old[0].remove_from_group(GROUP)
	var s: Node3D = (load("res://scripts/acid_splat.gd") as GDScript).new()
	s.normal = n.normalized() if n.length() > 0.01 else Vector3.UP
	s.building = bld
	s.piece_key = key
	s.burn = burn_damage
	parent.add_child(s)
	s.global_position = at + s.normal * 0.02
	return s


func _ready() -> void:
	add_to_group(GROUP)
	# Lie flat on the surface: local up along its normal.
	var up := normal
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	basis = Basis(side, up, side.cross(up)).orthonormalized()
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.36, 0.72, 0.1, 0.9)
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.emission_enabled = true
	_mat.emission = Color(0.25, 0.6, 0.05)
	_mat.emission_energy_multiplier = 0.9
	_mat.roughness = 0.2
	_blobs = Node3D.new()
	add_child(_blobs)
	# A main splat and a few drops round it (short-lived look: plain randomness).
	_disc(Vector3.ZERO, randf_range(0.22, 0.3))
	for i in randi_range(3, 5):
		var a := randf() * TAU
		_disc(Vector3(cos(a), 0, sin(a)) * randf_range(0.28, 0.5), randf_range(0.05, 0.1))
	if normal.y < 0.6:
		# On a wall it runs down a little.
		var down := Vector3.DOWN - normal * Vector3.DOWN.dot(normal)
		var dl := basis.inverse() * down.normalized()
		var drip := _disc(Vector3(dl.x, 0, dl.z) * 0.28, 0.06)
		drip.rotation.y = atan2(dl.x, dl.z)
		drip.scale = Vector3(1, 1, 3.5)
	_blobs.scale = Vector3(0.3, 1, 0.3)
	if int(get_node("/root/Settings").quality) > 0:  # not on Low
		_sizzle()


func _disc(at: Vector3, r: float) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = 0.012
	m.radial_segments = 7
	m.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	_blobs.add_child(mi)
	return mi


## Little green wisps rising off it while it eats in.
func _sizzle() -> void:
	var p := CPUParticles3D.new()
	p.amount = 8
	p.lifetime = 0.8
	p.direction = Vector3.UP
	p.spread = 25.0
	p.gravity = Vector3(0, 0.6, 0)
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.18
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.1, 0.1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.7, 1.0, 0.45, 0.45)
	q.material = mat
	p.mesh = q
	p.name = "Sizzle"
	add_child(p)
	p.top_level = true
	p.global_position = global_position + normal * 0.05


func _physics_process(delta: float) -> void:
	_age += delta
	if piece_key != "" and (building == null or not building.pieces.has(piece_key)):
		queue_free()  # the piece it was on is gone
		return
	# Eat into the piece in a few even bites.
	var due := mini(int(_age / BURN_SECONDS * BURN_TICKS), BURN_TICKS)
	while _ticks < due:
		_ticks += 1
		if piece_key != "" and burn > 0.0 and building.pieces.has(piece_key):
			building.damage(piece_key, burn / BURN_TICKS)
	# Splash spreads out fast, then fades.
	var grow := clampf(_age / 0.12, 0.0, 1.0)
	var s := lerpf(0.3, 1.0, grow)
	_blobs.scale = Vector3(s, 1, s)
	_mat.albedo_color.a = 0.9 * clampf((SECONDS - _age) / FADE, 0.0, 1.0)
	_mat.emission_energy_multiplier = 0.9 * clampf((SECONDS - _age) / FADE, 0.0, 1.0)
	var sz := get_node_or_null("Sizzle") as CPUParticles3D
	if sz:
		sz.emitting = _age < BURN_SECONDS
	if _age > SECONDS:
		queue_free()
