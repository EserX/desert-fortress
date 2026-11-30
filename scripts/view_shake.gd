extends RefCounted
## v2.20.3: screen shake for the first-person view. Things that hit hard (a blast,
## a Brute's fist, a hard landing, a wall coming down, a shotgun) add "trauma"
## (0..1) that fades out in well under a second; the view shakes by trauma²,
## so small knocks barely stir it and big ones really rattle. A hit from one
## side also throws the view away from it with a springy "punch". Charging
## Brutes and a walking Behemoth keep up a low rumble while they are close.
## The player's `_update_view` reads `rot` and `pos` each physics frame;
## Settings.screen_shake (0..1) scales all of it, 0 turns it off.

## Trauma lost per second (a full 1.0 shake is gone in ~0.6 s).
const DECAY := 1.6
## Pitch, yaw and roll (radians) at full trauma, before the setting.
const MAX_ANGLE := Vector3(0.05, 0.045, 0.075)
## Sideways and up/down sway (m) at full trauma.
const MAX_OFFSET := 0.05
## How fast the shake wobbles (per second): small shakes buzz, big ones lurch.
const FREQ_SMALL := 26.0
const FREQ_BIG := 14.0
## How hard and how springy the side punch is.
const PUNCH_STIFF := 170.0
const PUNCH_DAMP := 14.0
## How far a blast is felt, in blast radii.
const BLAST_REACH := 5.0
## A piece crashing down is felt this far (m).
const CRASH_REACH := 14.0
## Rumble from a charging Brute or a walking Behemoth: how far (m) and how much.
const CHARGE_REACH := 20.0
const CHARGE_RUMBLE := 0.45
const BEHEMOTH_REACH := 28.0
const BEHEMOTH_RUMBLE := 0.4

## How much each kind of blow to you shakes the view.
const HIT_TRAUMA := {"walker": 0.3, "runner": 0.25, "spitter": 0.15, "brute": 0.6, "behemoth": 0.8}

var trauma := 0.0
## The rumble asked for this frame (it fades if nobody keeps it up).
var rumble := 0.0
## The springy punch: x pitch, y roll (radians), and their speeds.
var punch := Vector2.ZERO
var _punch_vel := Vector2.ZERO
var _t := 0.0
## What the view gets this frame: rotation (pitch, yaw, roll) and position offset.
var rot := Vector3.ZERO
var pos := Vector3.ZERO


## Adds trauma, but never past cap (so a fast gun keeps a light buzz, it
## doesn't pile up into an earthquake). A cap below the trauma already there
## leaves it alone.
func add(amount: float, cap := 1.0) -> void:
	if amount <= 0.0:
		return
	trauma = maxf(trauma, minf(trauma + amount, cap))


## A blow from `side` (radians, 0 = straight ahead, + = from the right, like
## hud.show_damage): shakes and throws the view away from it.
func hit(amount: float, side: float) -> void:
	add(amount)
	_punch_vel += Vector2(cos(side) * 0.9, sin(side)) * amount * 1.6


## Keeps up a rumble this frame (0..1); call it every frame it should last.
func set_rumble(level: float) -> void:
	rumble = maxf(rumble, clampf(level, 0.0, 1.0))


## Stops all shaking at once (loading a save, respawning).
func clear() -> void:
	trauma = 0.0
	rumble = 0.0
	punch = Vector2.ZERO
	_punch_vel = Vector2.ZERO
	rot = Vector3.ZERO
	pos = Vector3.ZERO


## One step: fade the trauma, swing the punch spring and work out rot and pos.
## `strength` is Settings.screen_shake.
func update(delta: float, strength: float) -> void:
	trauma = maxf(trauma - DECAY * delta, 0.0)
	_punch_vel += (-PUNCH_STIFF * punch - PUNCH_DAMP * _punch_vel) * delta
	punch += _punch_vel * delta
	if punch.length() < 0.0005 and _punch_vel.length() < 0.005:
		punch = Vector2.ZERO
		_punch_vel = Vector2.ZERO
	var level := maxf(trauma, rumble)
	rumble = move_toward(rumble, 0.0, delta * 3.0)
	if strength <= 0.0:
		rot = Vector3.ZERO
		pos = Vector3.ZERO
		return
	var s := level * level
	_t += delta * lerpf(FREQ_SMALL, FREQ_BIG, level)
	# Smooth wobble: a few sines at frequencies that never line up, per axis.
	var n := Vector3(_wave(_t, 0.0), _wave(_t, 1.7), _wave(_t, 3.9))
	rot = Vector3(n.x * MAX_ANGLE.x, n.y * MAX_ANGLE.y, n.z * MAX_ANGLE.z) * s
	rot += Vector3(clampf(punch.x, -0.12, 0.12), 0.0, clampf(punch.y, -0.12, 0.12))
	rot *= strength
	pos = Vector3(_wave(_t * 0.7, 5.3), _wave(_t * 0.7, 7.1), 0.0) * MAX_OFFSET * s * strength


## Which side `from` is on for a body facing along its -Z (0 ahead, + right),
## the same angle hud.show_damage takes.
static func side_of(body: Node3D, from: Vector3) -> float:
	var local: Vector3 = body.global_transform.basis.inverse() * (from - body.global_position)
	return atan2(local.x, -local.z)


## A smooth wobble in -1..1 made of three sines.
static func _wave(t: float, seed_off: float) -> float:
	return (sin(t * 1.0 + seed_off) * 0.5 + sin(t * 2.31 + seed_off * 2.0) * 0.3
		+ sin(t * 3.77 + seed_off * 3.0) * 0.2)


## Trauma from a blast of `radius` that went off `dist` metres away: full in
## the middle, fading to none at BLAST_REACH radii.
static func blast_amount(dist: float, radius: float) -> float:
	var reach := maxf(radius, 0.1) * BLAST_REACH
	var f := clampf(1.0 - dist / reach, 0.0, 1.0)
	return f * f * 1.1


## Trauma from a piece crashing down `dist` metres away.
static func crash_amount(dist: float) -> float:
	return clampf(1.0 - dist / CRASH_REACH, 0.0, 1.0) * 0.32


## Trauma from a gun with this view kick (guns.gd's "kick"); aimed shots shake less.
static func gun_amount(kick: float, ads: float) -> float:
	return (0.1 + kick * 2.2) * lerpf(1.0, 0.55, clampf(ads, 0.0, 1.0))


## Trauma from landing at fall_speed (m/s): nothing for a hop, more for a drop.
static func landing_amount(fall_speed: float) -> float:
	return clampf((fall_speed - 7.0) * 0.07, 0.0, 0.7)


## The rumble at `at` from the mutants in `list` (each frame; a wave is a few
## dozen at most): a charging Brute (rushing) or a moving Behemoth nearby.
static func rumble_from(list: Array, at: Vector3) -> float:
	var best := 0.0
	for m in list:
		if not is_instance_valid(m) or not (m is Node3D):
			continue
		var kind: Variant = m.get("type")
		var d: float = m.global_position.distance_to(at)
		if kind == "brute" and m.get("charge_phase") == 2 and d < CHARGE_REACH:
			best = maxf(best, (1.0 - d / CHARGE_REACH) * CHARGE_RUMBLE)
		elif kind == "behemoth" and d < BEHEMOTH_REACH and m is CharacterBody3D \
				and Vector2(m.velocity.x, m.velocity.z).length() > 0.4:
			best = maxf(best, (1.0 - d / BEHEMOTH_REACH) * BEHEMOTH_RUMBLE)
	return best
