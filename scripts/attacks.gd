extends RefCounted
## v2.15 mutant attacks: the maths behind the swings, the Brute charge and the
## Spitter's aim, as static functions so the tests can check them without
## physics. mutant.gd uses them; spit.gd leaves acid_splat.gd behind.

## A swing lands only on what is in front of the mutant when the blow falls:
## within its reach plus the player's half-width, and inside this half-angle
## of where it faces (degrees). Wide-swinging types sweep a wider arc.
const SWING_ANGLE := {"walker": 50.0, "runner": 45.0, "spitter": 50.0, "brute": 65.0, "behemoth": 75.0}
const BODY_RADIUS := 0.3
## Highest height difference a swing still reaches (metres, times model height).
const SWING_HEIGHT := 1.9
## How fast it can still turn while winding up (rad/s): it commits to the
## swing, so stepping round it gets you out of the arc.
const WINDUP_TURN := {"walker": 1.5, "runner": 2.4, "spitter": 1.8, "brute": 1.0, "behemoth": 0.8}

## Brute charge: it starts one when you are this far away in plain sight...
const CHARGE_MIN := 5.0
const CHARGE_MAX := 14.0
## ...lowers its head and paws the sand for this long (you can see it coming)...
const CHARGE_WINDUP := 0.9
## ...then rushes in a straight line at this speed, for at most this long...
const CHARGE_SPEED := 9.0
const CHARGE_TIME := 1.2
## ...hitting you if you are this close in front of it (times its width)...
const CHARGE_HIT := 1.2
## ...for this much of its normal damage, and a piece it slams into for this much.
const CHARGE_DAMAGE := 1.3
const CHARGE_WALL := 1.5
## Then it stands blowing for a moment and can't charge again for a while.
const CHARGE_RECOVER := 0.7
const CHARGE_COOLDOWN := 7.0
## Hitting a wall or rock head-first stuns it this long.
const CHARGE_STUN := 0.8

## Spitters lead a moving target by at most this far.
const LEAD_MAX := 7.0


## True if a swing from `from` facing `fwd` (flat) with this reach and
## half-angle (degrees) catches something standing at `at`.
static func in_swing(from: Vector3, fwd: Vector3, at: Vector3, reach: float, half_angle: float, height := SWING_HEIGHT) -> bool:
	var to := Vector3(at.x - from.x, 0.0, at.z - from.z)
	if absf(at.y - from.y) > height:
		return false
	var d := to.length()
	if d > reach + BODY_RADIUS:
		return false
	if d < 0.35:
		return true  # right on top of it
	var f := Vector3(fwd.x, 0.0, fwd.z)
	if f.length() < 0.01:
		return true
	return rad_to_deg(f.normalized().angle_to(to / d)) <= half_angle


## The yaw `current` turned toward `wanted` by at most `max_step` radians.
static func turn_toward(current: float, wanted: float, max_step: float) -> float:
	var diff := wrapf(wanted - current, -PI, PI)
	return current + clampf(diff, -max_step, max_step)


## Flight time of a lob from `from` to `to` at about `speed` (as Mutant.launch_velocity).
static func flight_time(from: Vector3, to: Vector3, speed: float) -> float:
	var h := Vector2(to.x - from.x, to.z - from.z).length()
	return clampf(h / speed, 0.25, 1.8)


## Where to lob at so a glob meets a target at `pos` moving at `vel` (flat):
## its position after the flight time, worked out a few times since the
## flight time depends on the aim point. Leads by at most LEAD_MAX.
static func lead_point(from: Vector3, pos: Vector3, vel: Vector3, speed: float) -> Vector3:
	var flat := Vector3(vel.x, 0.0, vel.z)
	var aim := pos
	for i in 3:
		var lead := flat * flight_time(from, aim, speed)
		if lead.length() > LEAD_MAX:
			lead = lead.normalized() * LEAD_MAX
		aim = pos + lead
	return aim


## True if a Brute at `from` should start a charge at a target at `at`.
static func wants_charge(from: Vector3, at: Vector3) -> bool:
	if absf(at.y - from.y) > 1.5:
		return false
	var d := Vector2(at.x - from.x, at.z - from.z).length()
	return d >= CHARGE_MIN and d <= CHARGE_MAX
