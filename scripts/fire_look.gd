extends RefCounted
## v2.20.2: what a fire gives off: a column of smoke that rises, spreads and drifts
## off, embers that float up out of it, wink and die, and (for a fire pit) a glowing
## bed of coals. Used by fire pits (building.gd, power.gd), molotov pools
## (throwables.gd) and burning nests (oases.gd). Made of CPU particles and soft dots
## drawn in code, so it works on both renderers. Off on Low; Medium gives off fewer.

## Smoke puffs and embers per unit of size, by quality (Low, Medium, High).
const SMOKE_N := [0, 9, 16]
const EMBER_N := [0, 8, 14]
const SMOKE_LIFE := 3.6
const EMBER_LIFE := 1.5
## The gentle breeze the smoke leans into (m/s^2 sideways, a slow rise).
const DRIFT := Vector3(0.32, 0.18, 0.12)

static var _smoke_mat: StandardMaterial3D
static var _ember_mat: StandardMaterial3D
static var _coal_mat: StandardMaterial3D
static var _dot_tex: GradientTexture2D


## The quality level in Settings (High when there is no Settings, as in some tests).
static func quality() -> int:
	var tree := Engine.get_main_loop() as SceneTree
	var s: Node = tree.root.get_node_or_null("Settings") if tree else null
	return int(s.fx_level()) if s else 2


## Makes the smoke and embers for a fire `size` across (1 = a fire pit), not yet
## burning. Returns a node named "FireFx" with children "Smoke" and "Embers";
## `coals` adds a glowing "Coals" disc on the ground under it.
static func make(size := 1.0, coals := false) -> Node3D:
	_init_mats()
	var fx := Node3D.new()
	fx.name = "FireFx"
	fx.set_meta("size", size)
	fx.set_meta("quality", -1)
	fx.set_meta("burning", false)
	# Smoke: soft grey puffs that rise out of the flames, swell and fade high up.
	var smoke := CPUParticles3D.new()
	smoke.name = "Smoke"
	smoke.position.y = 0.6 * size
	smoke.lifetime = SMOKE_LIFE
	smoke.preprocess = SMOKE_LIFE * 0.5  # a fire that catches has some smoke already
	smoke.emitting = false
	smoke.local_coords = false  # the column stays put when it drifts, a moving pit doesn't drag it
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.15 * size
	smoke.direction = Vector3.UP
	smoke.spread = 12.0
	smoke.initial_velocity_min = 0.9 * sqrt(size)
	smoke.initial_velocity_max = 1.5 * sqrt(size)
	smoke.gravity = DRIFT
	smoke.damping_min = 0.15
	smoke.damping_max = 0.35
	smoke.angle_min = 0.0
	smoke.angle_max = 360.0
	smoke.angular_velocity_min = -25.0
	smoke.angular_velocity_max = 25.0
	smoke.scale_amount_min = 0.7 * size
	smoke.scale_amount_max = 1.2 * size
	smoke.scale_amount_curve = _curve([0.35, 1.0, 2.4], 3.0)
	smoke.color_ramp = _smoke_ramp()
	var sq := QuadMesh.new()
	sq.size = Vector2(0.9, 0.9)
	sq.material = _smoke_mat
	smoke.mesh = sq
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(smoke)
	# Embers: tiny glowing bits that float up, wobble and wink out.
	var em := CPUParticles3D.new()
	em.name = "Embers"
	em.position.y = 0.3 * size
	em.lifetime = EMBER_LIFE
	em.preprocess = EMBER_LIFE
	em.emitting = false
	em.local_coords = false
	em.randomness = 0.6
	em.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	em.emission_sphere_radius = 0.25 * size
	em.direction = Vector3.UP
	em.spread = 28.0
	em.initial_velocity_min = 1.4
	em.initial_velocity_max = 3.0 * sqrt(size)
	em.gravity = Vector3(DRIFT.x * 1.5, 0.6, DRIFT.z * 1.5)
	em.damping_min = 0.6
	em.damping_max = 1.4
	# A little sideways jitter, like they are caught in the hot air.
	em.tangential_accel_min = -1.2
	em.tangential_accel_max = 1.2
	em.scale_amount_min = 0.6
	em.scale_amount_max = 1.3
	em.scale_amount_curve = _curve([1.0, 0.8, 0.0], 1.0)
	em.color_ramp = _ember_ramp()
	var eq := BoxMesh.new()
	eq.size = Vector3(0.025, 0.025, 0.025)
	eq.material = _ember_mat
	em.mesh = eq
	em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(em)
	if coals:
		var mi := MeshInstance3D.new()
		mi.name = "Coals"
		var disc := CylinderMesh.new()
		disc.top_radius = 0.28 * size
		disc.bottom_radius = 0.32 * size
		disc.height = 0.05
		disc.radial_segments = 7
		disc.rings = 1
		mi.mesh = disc
		mi.material_override = _coal_mat
		mi.position.y = 0.04
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		fx.add_child(mi)
	return fx


## Starts or stops the smoke and embers (the coals show while it burns). Reads the
## quality setting each call, so it also picks up a change made in Settings; cheap
## when nothing changed, so it can be called every frame.
static func set_burning(fx: Node, on: bool) -> void:
	if fx == null or not is_instance_valid(fx):
		return
	var q := clampi(quality(), 0, 2)
	if bool(fx.get_meta("burning", false)) == on and int(fx.get_meta("quality", -1)) == q:
		return
	fx.set_meta("burning", on)
	fx.set_meta("quality", q)
	var size: float = fx.get_meta("size", 1.0)
	var k := clampf(size, 0.6, 3.0)  # a bigger fire gives off more, not size-squared more
	var coals := fx.get_node_or_null("Coals") as MeshInstance3D
	if coals:
		coals.visible = on  # the coals are a mesh, not an effect: on every level
	for pair in [["Smoke", SMOKE_N], ["Embers", EMBER_N]]:
		var p := fx.get_node_or_null(pair[0]) as CPUParticles3D
		if p == null:
			continue
		var n := int(round(float(pair[1][q]) * k))
		var want := on and n > 0
		if n > 0 and p.amount != n:
			p.amount = n
		if p.emitting != want:
			p.emitting = want
		p.visible = n > 0


## True if the smoke is rising (tests).
static func is_smoking(fx: Node) -> bool:
	var p := fx.get_node_or_null("Smoke") as CPUParticles3D if fx else null
	return p != null and p.emitting


static func _init_mats() -> void:
	if _smoke_mat != null:
		return
	_dot_tex = GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.4, Color(1, 1, 1, 0.7))
	_dot_tex.gradient = g
	_dot_tex.fill = GradientTexture2D.FILL_RADIAL
	_dot_tex.fill_from = Vector2(0.5, 0.5)
	_dot_tex.fill_to = Vector2(1.0, 0.5)
	_dot_tex.width = 32
	_dot_tex.height = 32
	# Smoke is lit (dark at night, pale grey by day) but never shadowed.
	_smoke_mat = StandardMaterial3D.new()
	_smoke_mat.albedo_texture = _dot_tex
	_smoke_mat.vertex_color_use_as_albedo = true
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_smoke_mat.disable_receive_shadows = true
	_smoke_mat.roughness = 1.0
	# Embers glow (caught by the bloom on Medium and up), coloured by the ramp.
	_ember_mat = StandardMaterial3D.new()
	_ember_mat.vertex_color_use_as_albedo = true
	_ember_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ember_mat.emission_enabled = true
	_ember_mat.emission = Color(1.0, 0.45, 0.12)
	_ember_mat.emission_energy_multiplier = 3.0
	_ember_mat.disable_receive_shadows = true
	_coal_mat = StandardMaterial3D.new()
	_coal_mat.albedo_color = Color(0.35, 0.08, 0.03)
	_coal_mat.emission_enabled = true
	_coal_mat.emission = Color(1.0, 0.28, 0.06)
	_coal_mat.emission_energy_multiplier = 1.6
	_coal_mat.roughness = 1.0


## Smoke: thin and warm-tinted as it leaves the flames, grey and thick, then gone.
static func _smoke_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(0.45, 0.36, 0.30, 0.0))
	g.set_color(1, Color(0.62, 0.60, 0.58, 0.0))
	g.add_point(0.12, Color(0.36, 0.33, 0.31, 0.42))
	g.add_point(0.5, Color(0.55, 0.53, 0.51, 0.26))
	return g


## Embers: white-yellow hot, then orange, a dull red and out.
static func _ember_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.95, 0.6, 1.0))
	g.set_color(1, Color(0.6, 0.08, 0.02, 0.0))
	g.add_point(0.3, Color(1.0, 0.62, 0.18, 1.0))
	g.add_point(0.7, Color(0.9, 0.25, 0.05, 0.8))
	return g


static func _curve(v: Array, top: float) -> Curve:
	var cv := Curve.new()
	cv.max_value = top
	cv.add_point(Vector2(0.0, v[0]))
	cv.add_point(Vector2(0.4, v[1]))
	cv.add_point(Vector2(1.0, v[2]))
	return cv
