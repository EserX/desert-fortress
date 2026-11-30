extends RefCounted
## v2.17 stuck mutants: notices when a mutant that wants to walk gets no closer
## to where it is going (pushing into a rock, a wreck, the well, the back of a
## dead end) and walks it round the thing in the way, keeping it on one side
## (wall following), until it is closer to its goal than where it got stuck and
## the way on is open. Mutants on a nav path round the base use it too, for
## anything the nav grid doesn't know about (props, the well, other clutter).
## One per mutant (mutant.gd). Physics probes run only while it is stuck or
## detouring, a few times a second.

const CHECK := 0.25         # seconds between progress checks
const STUCK_AFTER := 1.25   # no progress for this long while something is in front: detour
const GAIN := 0.06          # metres closer to the goal (or along its nav path) per check that count as progress
const PROBE := 1.3          # how far ahead a direction has to be free to take it
const SWEEP_STEP := PI / 6.0
const STEER_GAP := 0.12     # seconds between wall-following sweeps
const LEAVE_GAIN := 0.5     # closer to the goal than where it got stuck by this much to leave the wall
const LEAVE_CLEAR := 2.5    # ...and the way to the goal free this far
const DETOUR_MAX := 8.0     # one side for this long, then try the other
const GIVE_UP := 2          # both sides failed: rest from detours for a while...
const REST := 4.0           # ...this long
const PATH_TRIES := 2       # on a nav path: first ask the nav to lead round the spot this many times

var active := false
var side := 1.0             # +1: the obstacle is kept on its left, -1: on its right
var heading := Vector3.ZERO
var best := INF             # distance to the goal when it got stuck
var started_at := Vector3.ZERO
var detours := 0            # detours started (tests and the debug line)
## On a nav path and stuck: the mutant should mark the cells ahead as blocked
## for the nav (mutant.gd does it and clears this).
var block_ahead := false
var _path_tries := 0
var t := 0.0
var _check_t := 0.0
var _last_d := INF
var _still := 0.0
var _steer_t := 0.0
var _fails := 0
var _rest := 0.0


## Forget everything (a new state, a blast, a stagger).
func reset() -> void:
	active = false
	_still = 0.0
	_last_d = INF
	_check_t = 0.0


## The direction to walk instead of `want`, given where it is heading (goal) and
## a probe free(dir, dist) -> bool that says whether it can walk that way.
## path_left: on a nav path, the walking distance left along it (INF: not on one);
## progress is then getting that lower, as the path may lead away from the goal.
func steer(delta: float, pos: Vector3, want: Vector3, goal: Vector3, path_left: float, free: Callable, rng: RandomNumberGenerator) -> Vector3:
	_rest = maxf(_rest - delta, 0.0)
	var to := Vector3(goal.x - pos.x, 0, goal.z - pos.z)
	var on_path := not is_inf(path_left)
	var dist := path_left if on_path else to.length()
	if not active:
		_check_t += delta
		if _check_t >= CHECK:
			_check_t = 0.0
			var progress := _last_d - dist > GAIN
			_last_d = dist
			_still = 0.0 if progress else _still + CHECK
			if progress and _still == 0.0 and dist < best - LEAVE_GAIN:
				_path_tries = 0  # got past it
			if _still >= STUCK_AFTER and _rest <= 0.0 and not free.call(want, PROBE):
				if on_path and _path_tries < PATH_TRIES:
					# Something the nav grid doesn't know about: let it path round.
					_path_tries += 1
					best = dist
					block_ahead = true
					_still = 0.0
				else:
					_path_tries = 0
					_start(pos, want, dist, free, rng)
		if not active:
			return want
	t += delta
	# Done: closer than where it got stuck and the way on is open.
	var aim := want if on_path or to.length() < 0.01 else to.normalized()
	if dist < best - LEAVE_GAIN and free.call(aim, minf(LEAVE_CLEAR, maxf(to.length(), 0.5))):
		_end(true)
		return want
	if t > DETOUR_MAX:
		_fails += 1
		if _fails >= GIVE_UP:
			_end(false)
			_rest = REST
			return want
		side = -side
		t = 0.0
		heading = -heading
	_steer_t -= delta
	if _steer_t <= 0.0:
		_steer_t = STEER_GAP
		heading = sweep(heading, side, free)
	return heading


func _start(pos: Vector3, want: Vector3, dist: float, free: Callable, rng: RandomNumberGenerator) -> void:
	active = true
	detours += 1
	t = 0.0
	_steer_t = 0.0
	best = dist
	started_at = pos
	heading = want
	# Go round on the side with more room; a coin toss when it's even.
	var room_l := _room(want.rotated(Vector3.UP, PI / 3.0), free)
	var room_r := _room(want.rotated(Vector3.UP, -PI / 3.0), free)
	if absf(room_l - room_r) < 0.5:
		side = 1.0 if rng.randf() < 0.5 else -1.0
	else:
		# Turn right (obstacle on the left) when the right has more room.
		side = 1.0 if room_r > room_l else -1.0


func _end(_ok: bool) -> void:
	active = false
	_still = 0.0
	_last_d = INF
	if _ok:
		_fails = 0


## How far it could walk that way (0.5 m steps up to 4 m).
func _room(dir: Vector3, free: Callable) -> float:
	var d := 0.5
	while d <= 4.0 and free.call(dir, d):
		d += 0.5
	return d - 0.5


## Wall following: from the obstacle's side (90° towards it) turn away in 30°
## steps and take the first way that is free; boxed in all round, back out.
## Nothing on the obstacle's side at all (round the end of it): bend that way
## by 45° only, so it walks round the corner instead of spinning on the spot.
static func sweep(heading: Vector3, side: float, free: Callable) -> Vector3:
	var a := side * PI * 0.5
	for i in 12:
		var d := heading.rotated(Vector3.UP, a)
		if free.call(d, PROBE):
			if i == 0:
				var bend := heading.rotated(Vector3.UP, side * PI * 0.25)
				return bend if free.call(bend, PROBE) else d
			return d
		a -= side * SWEEP_STEP
	return -heading
