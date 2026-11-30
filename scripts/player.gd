extends CharacterBody3D
## First-person survivor: walk, sprint (with stamina), crouch, jump, mouse look.

signal stamina_changed(value: float, max_value: float)
signal footstep(sprinting: bool)
signal landed(fall_speed: float)

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.5
const JUMP_VELOCITY := 5.2
## v2.12: speeding up and slowing down in m/s per second (was an instant-ish lerp).
const GROUND_ACCEL := 40.0     # 0 to walking speed in about 0.13 s
const GROUND_FRICTION := 32.0  # let go: stops from walking in about 0.4 m
const AIR_ACCEL := 7.0         # a little steering in the air
const AIR_DRAG := 1.0          # the air keeps most of your run-up
const COYOTE_TIME := 0.12      # you can still jump this long after walking off a ledge
const JUMP_BUFFER := 0.12      # a jump pressed this long before landing still happens
const STEP_HEIGHT := 0.35      # lips and low pieces you walk up without jumping
const STEP_EASE := 16.0        # how fast the view catches up after a step up (spring, per second)
const LAND_DIP_MIN := 2.5      # falls slower than this (m/s) don't dip the view
const MOUSE_SENSITIVITY := 0.0022
const STAMINA_MAX := 100.0
const STAMINA_DRAIN := 22.0    # per second while sprinting
const STAMINA_REGEN := 14.0    # per second while not sprinting
const STAMINA_RECOVER := 25.0  # after running dry, sprint unlocks again at this value
const EYE_HEIGHT := 1.65
const CROUCH_EYE_HEIGHT := 1.0
const CROUCH_SPEED := 2.6
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.15
const INTERACT_RANGE := 2.6
const LADDER_SPEED := 2.4
const KNOCK_GRIP := 6.0        # how fast a shove fades on the ground (per second)
const ViewShake := preload("res://scripts/view_shake.gd")

var stamina := STAMINA_MAX
var exhausted := false
var play_radius := 225.0
var spawn_point := Vector3.ZERO
var head: Node3D
var camera: Camera3D
var crouching := false
## Carrying too much: no sprinting.
var overloaded := false
## v2.1: how much a heavy load slows climbing (1 = not at all; camp.gd's load_factor).
var load_mult := 1.0
## Returns true when a position is on a ladder (set by the world).
var ladder_check := Callable()
var on_ladder := false
var sprinting := false
var _bob_time := 0.0
## v2.12: time since you last stood on the ground (coyote time) and since jump was pressed.
var air_time := 0.0
var _jump_wait := 99.0
var _jumped := false
## The view lags behind a step up (negative) and dips on landing, then eases back.
var step_offset := 0.0
var _step_speed := 0.0
var land_dip := 0.0
var _dip_speed := 0.0
## How strong the head bob is right now (0..1.3), from your real speed.
var bob_amount := 0.0
var _last_step_phase := 0
var _was_on_floor := true
var _fall_speed := 0.0
## Shove from a blast or a Brute's fist (m/s), fades out over a moment (v2.0).
var knock := Vector3.ZERO
## v2.20.3: screen shake (blasts, blows, hard landings, guns, crashes; view_shake.gd).
var shake := ViewShake.new()
## The lean into strafes, kept apart from the shake so it doesn't feed back.
var _lean := 0.0
var _shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	_shape = CollisionShape3D.new()
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.4
	_capsule.height = STAND_HEIGHT
	_shape.shape = _capsule
	_shape.position.y = STAND_HEIGHT * 0.5
	add_child(_shape)

	head = Node3D.new()
	head.name = "Head"
	head.position.y = EYE_HEIGHT
	add_child(head)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = Settings.fov
	Settings.changed.connect(func(): camera.fov = Settings.fov)
	camera.far = 900.0
	head.add_child(camera)
	camera.make_current()

	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.5
	floor_constant_speed = true  # v2.12: same speed up and down ramps and dunes
	collision_mask = 1 | 8  # the world and mutants
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENSITIVITY * Settings.mouse_sensitivity
		rotate_y(-event.relative.x * sens)
		head.rotation.x = clampf(head.rotation.x - event.relative.y * sens, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	var grounded := is_on_floor()
	air_time = 0.0 if grounded else air_time + delta
	if grounded:
		_jumped = false
	_jump_wait = 0.0 if Input.is_action_just_pressed("jump") else _jump_wait + delta
	if not grounded:
		velocity.y -= _gravity * delta
		_fall_speed = maxf(_fall_speed, -velocity.y)
	# Jump: on the ground, a moment after walking off a ledge, or just before landing.
	if _jump_wait <= JUMP_BUFFER and can_jump() and not crouching:
		velocity.y = JUMP_VELOCITY / sqrt(maxf(load_mult, 1.0))
		_jump_wait = 99.0
		_jumped = true
		_fall_speed = 0.0

	_update_crouch(delta)

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# Ladders: forward climbs, back climbs down, nothing holds on.
	on_ladder = ladder_check.is_valid() and ladder_check.call(global_position)
	if on_ladder:
		_fall_speed = 0.0
		if input.y < -0.1:
			velocity.y = LADDER_SPEED / maxf(load_mult, 1.0)
		elif input.y > 0.1 and not grounded:
			velocity.y = -LADDER_SPEED
		elif not grounded:
			velocity.y = 0.0
	var dir := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	var moving := input.length() > 0.1

	sprinting = Input.is_action_pressed("sprint") and moving and not exhausted and not crouching and not overloaded
	if sprinting:
		stamina = maxf(stamina - STAMINA_DRAIN * delta, 0.0)
		if stamina <= 0.0:
			exhausted = true
	else:
		stamina = minf(stamina + STAMINA_REGEN * delta, STAMINA_MAX)
		if exhausted and stamina >= STAMINA_RECOVER:
			exhausted = false
	stamina_changed.emit(stamina, STAMINA_MAX)

	var speed := WALK_SPEED
	if sprinting:
		speed = SPRINT_SPEED
	elif crouching:
		speed = CROUCH_SPEED
	var want := Vector2(dir.x, dir.z) * speed * minf(input.length(), 1.0)
	var walk_v := approach(Vector2(velocity.x, velocity.z), want, grounded, delta)
	velocity.x = walk_v.x
	velocity.z = walk_v.y
	var stepped := grounded and not on_ladder and _step_up(delta)
	# Don't let the floor snap pull you back down off the step you just took.
	floor_snap_length = 0.0 if stepped else 0.5
	var before := global_position
	var floor_n := _ground_normal() if grounded else Vector3.UP
	if knock == Vector3.ZERO:
		move_and_slide()
	else:
		# Keep the shove apart from your own walking, so it fades out on its own.
		var walk := Vector2(velocity.x, velocity.z)
		velocity.x += knock.x
		velocity.z += knock.z
		move_and_slide()
		velocity.x = walk.x
		velocity.z = walk.y
		if is_on_wall():
			var n := get_wall_normal()
			var into := knock.dot(n)
			if into < 0.0:
				knock -= n * into
		knock *= exp(-(KNOCK_GRIP if is_on_floor() else 1.0) * delta)
		if knock.length() < 0.05:
			knock = Vector3.ZERO

	if grounded and is_on_floor() and not stepped:
		_ease_steps(before, floor_n)
	if is_on_floor() and not _was_on_floor:
		landed.emit(_fall_speed)
		_dip_on_landing(_fall_speed)
		shake.add(ViewShake.landing_amount(_fall_speed))
		_fall_speed = 0.0
	_was_on_floor = is_on_floor()

	# Keep the player inside the mountain ring.
	var flat := Vector2(position.x, position.z)
	if flat.length() > play_radius:
		flat = flat.normalized() * play_radius
		position.x = flat.x
		position.z = flat.y
	# Safety net if something ever goes wrong with collisions.
	if position.y < -30.0:
		position = spawn_point
		velocity = Vector3.ZERO

	_update_view(delta, input.x)


## v2.20.3: shakes the view by `amount` trauma (0..1), never past `cap`.
func shake_view(amount: float, cap := 1.0) -> void:
	shake.add(amount, cap)


## v2.20.3: a blow or blast from the world position `from`: shakes the view
## and throws it away from that side.
func shake_hit(amount: float, from: Vector3) -> void:
	shake.hit(amount, ViewShake.side_of(self, from))


## v2.20.3: keeps up a low rumble this frame (a Brute charging close by).
func shake_rumble(level: float) -> void:
	shake.set_rumble(level)


## Shoved by v (m/s): sideways through knock, up straight into the jump speed.
func push(v: Vector3) -> void:
	knock += Vector3(v.x, 0, v.z)
	if v.y > 0.0:
		velocity.y = maxf(velocity.y, v.y)


func _update_crouch(delta: float) -> void:
	var want := Input.is_action_pressed("crouch")
	if not want and crouching:
		# Only stand up if there is room above.
		var params := PhysicsShapeQueryParameters3D.new()
		var tall := CapsuleShape3D.new()
		tall.radius = _capsule.radius - 0.05
		tall.height = STAND_HEIGHT
		params.shape = tall
		params.transform = Transform3D(Basis(), global_position + Vector3(0, STAND_HEIGHT * 0.5 + 0.05, 0))
		params.exclude = [get_rid()]
		if not get_world_3d().direct_space_state.intersect_shape(params, 1).is_empty():
			want = true
	crouching = want
	var h := CROUCH_HEIGHT if crouching else STAND_HEIGHT
	_capsule.height = h
	_shape.position.y = h * 0.5
	var eye := CROUCH_EYE_HEIGHT if crouching else EYE_HEIGHT
	head.position.y = lerpf(head.position.y, eye, clampf(delta * 12.0, 0.0, 1.0))


## True while a jump would work: on the ground, or just off a ledge (coyote time).
func can_jump() -> bool:
	if on_ladder:
		return false
	return is_on_floor() or (not _jumped and air_time <= COYOTE_TIME and velocity.y <= 0.5)


## v2.12: your walking speed this frame, eased toward the wanted speed.
## On the ground it speeds up and stops quickly; in the air it mostly keeps going.
static func approach(v: Vector2, want: Vector2, on_ground: bool, delta: float) -> Vector2:
	if on_ground:
		var rate := GROUND_ACCEL if want.length() > 0.01 else GROUND_FRICTION
		# Over the wanted speed (stopped sprinting): slow down at the friction rate.
		if want.length() > 0.01 and v.length() > want.length() and v.dot(want) > 0.0:
			rate = GROUND_FRICTION
		return v.move_toward(want, rate * delta)
	if want.length() > 0.01:
		# Steer, but don't brake below the speed you jumped with.
		var keep := maxf(v.length(), want.length())
		var out := v.move_toward(want.normalized() * keep, AIR_ACCEL * delta)
		return out.limit_length(keep)
	return v.move_toward(Vector2.ZERO, AIR_DRAG * delta)


## Walks up a lip or low piece (up to STEP_HEIGHT) instead of snagging on it,
## and lets the view catch up smoothly. Walls, chests and mutants still block.
func _step_up(delta: float) -> bool:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 0.5:
		return false
	# Look a little ahead, so the step is taken before the capsule hits the edge.
	var ahead := flat.normalized() * maxf(flat.length() * delta, 0.12)
	var from := global_transform
	var hit := KinematicCollision3D.new()
	if not test_move(from, ahead, hit, 0.001):
		return false
	if hit.get_collider() is CharacterBody3D:
		return false  # a mutant: no climbing on heads
	if hit.get_position().y - global_position.y < 0.03:
		return false  # touching what you stand on
	# How high the step is: a ray down onto its top, just past where you touched it.
	var feet := global_position.y
	var edge := hit.get_position() + flat.normalized() * 0.06
	var q := PhysicsRayQueryParameters3D.create(Vector3(edge.x, feet + STEP_HEIGHT + 0.05, edge.z), Vector3(edge.x, feet - 0.05, edge.z), 1, [get_rid()])
	var top := get_world_3d().direct_space_state.intersect_ray(q)
	if top.is_empty() or top.normal.y < 0.95:
		return false  # nothing flat to stand on: a slope or a gap
	var rise: float = top.position.y - feet
	if rise < 0.05 or rise > STEP_HEIGHT:
		return false  # too small to notice (the capsule rolls over it), or too tall
	var up := Vector3(0.0, rise + 0.02, 0.0)
	if test_move(from, up, null, 0.001):
		return false  # no head room
	if test_move(from.translated(up), ahead, null, 0.001):
		return false  # still blocked higher up: a wall or a chest, not a step
	global_position.y += rise + 0.02
	step_offset -= rise + 0.02  # the view eases up after you
	return true


## Any sudden rise while walking (a step taken, the capsule rolling up a lip)
## more than the slope you stand on explains goes into step_offset, so the
## view glides up instead of popping. Ramps and dunes are left alone.
func _ease_steps(before: Vector3, floor_n: Vector3) -> void:
	var dy := global_position.y - before.y
	if dy <= 0.0:
		return
	var run := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	var slope_rise := run * sqrt(maxf(1.0 - floor_n.y * floor_n.y, 0.0)) / maxf(floor_n.y, 0.3)
	var excess := dy - slope_rise - 0.004
	if excess > 0.0:
		step_offset -= excess


## The surface straight under your feet (a ray, not the capsule's contact, which
## tilts when you roll over an edge).
func _ground_normal() -> Vector3:
	var from := global_position + Vector3(0.0, 0.3, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0.0, 0.7, 0.0), 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.normal if hit else Vector3.UP


## The landing dip: harder falls push the view further down.
func _dip_on_landing(fall_speed: float) -> void:
	if fall_speed < LAND_DIP_MIN:
		return
	_dip_speed = -minf((fall_speed - LAND_DIP_MIN) * 0.25 + 0.4, 2.6)


func _update_view(delta: float, strafe: float) -> void:
	# Step up: the view starts where the eyes were and glides up to the new height
	# (a critically damped spring: it starts gently and never overshoots).
	_step_speed += (-STEP_EASE * STEP_EASE * step_offset - 2.0 * STEP_EASE * _step_speed) * delta
	step_offset = clampf(step_offset + _step_speed * delta, -STEP_HEIGHT - 0.05, 0.0)
	if step_offset == 0.0:
		_step_speed = 0.0
	# Landing dip: a damped spring that sinks and springs back with a small bounce.
	_dip_speed += (-110.0 * land_dip - 15.0 * _dip_speed) * delta
	land_dip = clampf(land_dip + _dip_speed * delta, -0.3, 0.08)
	# Head bob from how fast you really move (none when standing or in the air).
	var sp := Vector2(velocity.x, velocity.z).length()
	var want_bob := 0.0
	if is_on_floor() and not on_ladder and sp > 0.6:
		want_bob = clampf(sp / WALK_SPEED, 0.0, 1.3) * (0.6 if crouching else 1.0)
	bob_amount = move_toward(bob_amount, want_bob, delta * 4.0)
	if want_bob > 0.0:
		_bob_time += delta * (4.2 + sp * 1.05)
		# One footstep at every low point of the bob.
		var phase := int(floor((_bob_time + PI * 0.5) / PI))
		if phase != _last_step_phase:
			_last_step_phase = phase
			footstep.emit(sprinting)
	var bob := Vector3(cos(_bob_time * 0.5) * 0.03, sin(_bob_time) * 0.045, 0.0) * bob_amount
	shake.update(delta, Settings.screen_shake)
	camera.position = Vector3(bob.x, bob.y + step_offset + land_dip, 0.0) + shake.pos
	# A slight lean into strafes and a nod when you land, with the shake on top.
	var lean := -strafe * 0.014 if is_on_floor() else 0.0
	_lean = lerpf(_lean, lean, clampf(delta * 8.0, 0.0, 1.0))
	camera.rotation = Vector3(land_dip * 0.35, 0.0, _lean) + shake.rot


## Compass heading in degrees: 0 = north (-Z), 90 = east (+X).
## Id of the searchable thing under the crosshair (within reach), or "".
## Walls block the ray, so you can't loot through them.
func interact_target() -> String:
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * INTERACT_RANGE
	var q := PhysicsRayQueryParameters3D.create(from, to, 0b11, [get_rid()])
	q.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit and hit.collider.has_meta("interact_id"):
		return hit.collider.get_meta("interact_id")
	return ""


## What the crosshair points at within reach: the ray hit dictionary, or {}.
func look_hit(reach: float) -> Dictionary:
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * reach
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 16, [get_rid()])  # world and traps
	return get_world_3d().direct_space_state.intersect_ray(q)


func heading_degrees() -> float:
	var fwd := -global_transform.basis.z
	return fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)
