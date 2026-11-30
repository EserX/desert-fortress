extends CharacterBody3D
## A mutant. Wanders around its home spot (or marches on the base in a wave),
## spots you when you come close in plain sight, chases you and claws at you.
## Types: Walker, Runner (fast, weak), Brute (slow, tanky, wrecks walls) and
## Spitter (keeps its distance and lobs acid). Takes melee hits through
## take_hit(); at 0 health it falls over and sinks into the sand.
## Hits knock it back and stagger it (v2.0), blasts throw it, and a long fall
## (off a roof, into a deep pit) hurts.
## v2.10 senses: it spots you in a cone, further the more light is on you
## (senses.gd), hears your footsteps and other noises, and when it loses you
## it goes to where it last saw or heard you and searches before giving up.
## v2.13 groups (crowd.gd): it keeps its distance from friends, takes a spot
## on a ring round you instead of piling onto one side, Runners swing round to
## your flank and back off for a moment when badly hurt, and Spitters sidestep
## until no friend is in their line of fire.
## v2.15 attacks (attacks.gd): every swing has a wind-up you can read (arms
## raised and pulled back, a lean back, eyes flaring) and it hardly turns while
## winding up, so you can step out of it; the blow only lands on what is in
## reach and in front of it when it falls. Brutes lower their heads, paw the
## sand and charge in a straight line; Spitters swell their throats and aim
## where you will be.
## v2.18 looks and motion (mutant_body.gd): jointed low-poly bodies per type,
## walk and run cycles by speed, a flinch away from each hit with a white
## flash, and a death fall that follows the blow.
## v2.17 stuck mutants (unstuck.gd): one that gets no closer to where it is
## going with something in front of it walks round it, keeping it on one side,
## instead of pushing into it.

const LowPoly = preload("res://scripts/lowpoly.gd")
const Senses = preload("res://scripts/senses.gd")
const Attacks = preload("res://scripts/attacks.gd")
const MutantBody = preload("res://scripts/mutant_body.gd")
const Unstuck = preload("res://scripts/unstuck.gd")

enum State { WANDER, CHASE, ATTACK, DEAD, BREAK, SPIT, SEARCH, CHARGE }

## Stats per mutant type. Later versions add more types here.
## scale: model size (x, y, z); push: how far hits knock it back and how long
## they stagger it (1 = normal, a Brute shrugs most of it off); spit: ranged acid.
const TYPES := {
	"walker": {
		"name": "Walker", "health": 100.0, "walk": 1.1, "march": 2.2, "run": 3.3,
		"sight": 24.0, "sight_night": 15.0, "hear": 9.0, "lose": 38.0,
		"damage": 12.0, "reach": 1.7, "windup": 0.55, "cooldown": 1.4, "wall_damage": 20.0,
		"skin": Color(0.46, 0.53, 0.38), "scale": Vector3(1, 1, 1), "push": 1.0, "pitch": 1.0, "climb": 0.35,
	},
	"runner": {
		"name": "Runner", "health": 45.0, "walk": 1.6, "march": 3.4, "run": 6.4,
		"sight": 28.0, "sight_night": 18.0, "hear": 11.0, "lose": 45.0,
		"damage": 7.0, "reach": 1.6, "windup": 0.35, "cooldown": 0.8, "wall_damage": 8.0,
		"skin": Color(0.62, 0.42, 0.36), "scale": Vector3(0.82, 0.95, 0.82), "push": 1.6, "pitch": 1.45, "climb": 0.55,
	},
	"brute": {
		"name": "Brute", "health": 420.0, "walk": 0.9, "march": 1.7, "run": 2.5,
		"sight": 22.0, "sight_night": 14.0, "hear": 8.0, "lose": 34.0,
		"damage": 30.0, "reach": 2.3, "windup": 0.8, "cooldown": 2.2, "wall_damage": 95.0,
		"skin": Color(0.48, 0.44, 0.52), "scale": Vector3(1.55, 1.35, 1.45), "push": 0.2, "pitch": 0.62, "climb": 0.22,
	},
	"spitter": {
		"name": "Spitter", "health": 70.0, "walk": 1.0, "march": 2.0, "run": 2.8,
		"sight": 30.0, "sight_night": 20.0, "hear": 9.0, "lose": 40.0,
		"damage": 6.0, "reach": 1.6, "windup": 0.45, "cooldown": 1.4, "wall_damage": 10.0,
		"skin": Color(0.6, 0.62, 0.3), "scale": Vector3(1.05, 0.95, 1.05), "push": 1.0, "pitch": 1.15, "climb": 0.35,
		"spit": {"range": 17.0, "keep": 9.0, "cooldown": 3.2, "windup": 0.7, "damage": 14.0, "wall_damage": 25.0, "speed": 15.0},
	},
	# v2.3: the boss that walks with every tenth night's wave.
	"behemoth": {
		"name": "Behemoth", "health": 2400.0, "walk": 0.8, "march": 1.6, "run": 2.3,
		"sight": 24.0, "sight_night": 16.0, "hear": 9.0, "lose": 50.0,
		"damage": 40.0, "reach": 3.0, "windup": 0.95, "cooldown": 2.4, "wall_damage": 220.0,
		"skin": Color(0.36, 0.3, 0.34), "scale": Vector3(2.3, 2.0, 2.1), "push": 0.05, "pitch": 0.42, "climb": 0.15,
	},
}
## Types that walk straight through walls rather than looking for a way in.
const WRECKERS := ["brute", "behemoth"]
const LAYER := 8           # physics layer 4: mutants
const GRAVITY := 18.0
const CORPSE_SECONDS := 25.0
const CORPSE_TILT_MAX := 0.7   # a corpse lies along slopes up to this steep (radians, ~40°)
const DEATH_LIFT_FROM := 4.5   # a killing blow harder than this (m/s) lifts the body off its feet
const SPIKE_DAMAGE := 8.0   # a mutant hurts itself this much clawing at a spike barricade
const SMELL := 30.0         # wave mutants know where you are this close, walls or not
## Pits: a steep sand wall up to CLIMB_MAX high is climbed slowly ("climb" in m/s);
## anything higher holds them. Smaller rises than CLIMB_STEP are just walked.
const CLIMB_MAX := 1.9
const CLIMB_STEP := 0.15
## Building pieces (foundations, steps) up to this high are stepped onto.
const STEP_UP := 0.8
## Following a path that is open ahead, bumping into a piece only makes it
## tear the piece down after this long (it slides round it first).
const NAV_PATIENCE := 1.6
## Knockback (v2.0): the push from a hit fades at this rate on the ground
## (per second, exponential), much slower in the air.
const KNOCK_GRIP := 7.0
const KNOCK_AIR_GRIP := 0.4
## Default hit, for callers that don't say (about the old fixed flinch).
const HIT_KNOCK := 3.5
const HIT_STAGGER := 0.25
## Longest stagger from a single hit.
const STAGGER_MAX := 1.5
## Falls higher than this hurt, by FALL_DAMAGE per metre more.
const FALL_SAFE := 2.5
const FALL_DAMAGE := 22.0
## v2.10: a chasing mutant that neither sees, hears nor smells you for this
## long goes to search where it last knew you were.
const MEMORY := 4.0
## Searching: it gives up this long after reaching the spot (or this long on
## the way there, if it can't get there).
const SEARCH_SECONDS := 8.0
const SEARCH_TRAVEL := 25.0
## How far round the spot it looks.
const SEARCH_RADIUS := 5.0
## _wreck_key while it goes for a plant or pipe rather than a piece.
const RAID_KEY := "#raid"
const POSE_FAR := 40.0        # further than this from you its body is posed every third frame
## v2.13 groups.
const SEP_WEIGHT := 1.3      # how hard it leans away from friends that crowd it
const FLANK_MIN := 4.5       # a Runner flanks when it is further than this from you...
const FLANK_MAX := 16.0      # ...and closer than this
const RETREAT_HEALTH := 0.5  # a Runner hit below this share of its health backs off...
const RETREAT_SECONDS := 1.8 # ...for this long...
const RETREAT_AGAIN := 7.0   # ...and not again for this long
const STRAFE_SECONDS := 1.6  # a Spitter with a friend in the way sidesteps this long, then tries the other side

signal attacked(damage: float, from: Vector3, kind: String)
## Lobbed a glob of acid (the manager adds it to the world).
signal spat(from: Vector3, velocity: Vector3, mutant: Node)
signal died(mutant: Node)
signal spotted(mutant: Node)
## Clawed at a building piece.
signal piece_hit(key: String)

var type := "walker"
var stats: Dictionary = TYPES.walker
var health := 100.0
var state := State.WANDER
var home := Vector3.ZERO
## Part of a night wave: marches to the base instead of idling, sees further.
var hunter := false
## v1.18: guards an oasis (its index; -1 = not a guard). Guards go back to the
## oasis when they lose you instead of settling where they stopped.
var guard_of := -1
## Where a wave mutant ends up when there is nothing left to wreck where it
## was sent (the main well; v1.16 raiders are sent to a field first).
var base_goal := Vector3.ZERO
## func(from: Vector3) -> Vector3: the nearest plant or pipe to wreck
## (Vector3.INF if none). Set by the manager from raids.gd.
var raid := Callable()
var crowd  # Crowd (crowd.gd) from the manager, or null
## True while it chases you in plain sight and wants a surround slot (read by crowd.gd).
var wants_slot := false
var flank_side := 0.0         # a Runner's side when flanking (+1 / -1), 0 = not flanking
var retreat_t := 0.0          # a hurt Runner backing off
var _retreat_cd := 0.0
var _clear_shot := true       # a Spitter's line of fire is free of friends
var _strafe_side := 1.0
var _strafe_t := 0.0
var _lean := 0.0              # side lean (strafing, circling) for the model
## v2.15: Brute charge: 0 none, 1 pawing the sand, 2 rushing, 3 getting its breath back.
var charge_phase := 0
var _charge_t := 0.0
var _charge_dir := Vector3.FORWARD
var _charge_cd := 0.0
## Swings so far and whether the last one landed (for tests and the debug line).
var swings := 0
var last_swing_hit := false
var _lunge := 0.0             # the forward lunge of a blow, fades out
var _glow := 0.0              # eyes (and a Spitter's sac) flaring as it winds up
var _attack_lean := 0.0       # lean back while winding up, forward on the blow
var _eye: StandardMaterial3D
var _sac: StandardMaterial3D
var _throat: Node3D
var _torso: Node3D
var _torso_base := 0.0
## v2.3: "storm" or "raid" when an event sent it (events.gd sends it off when
## the event is over), "" otherwise. Saved.
var event := ""
var target: Node3D            # the player
var target_dead := func(): return false
var building  # Building
var terrain  # Terrain (for climbing out of pits)
var nav  # Nav: paths round walls to an open gate or the weakest wall (not Brutes)
## The nav field it followed this frame ("" = walking straight).
var nav_field := ""
## Scrambling up a pit wall right now.
var climbing := false
var _climb_base := 0.0        # where the climb started (the pit floor)
var break_key := ""           # the piece it is tearing at in BREAK
var _blocked_t := 0.0
var _wreck_key := ""          # the piece a wave mutant has picked to wreck
var _wreck_t := 0.0
var _spit_cd := 0.0
var slow_mult := 1.0          # barbed wire and spike strips slow it down for a moment
## Push from hits and blasts on top of its own walking (m/s), fades out.
var knock := Vector3.ZERO
## Seconds left reeling from a hit: no walking, no attacking.
var stagger_t := 0.0
## Damage from the last hard landing (for tests and the log).
var last_fall_damage := 0.0
var _walk_v := Vector3.ZERO   # its own walking velocity (without the knock)
var _air_top := -INF          # highest point since it left the ground
var _launched := false        # thrown up this frame: don't snap back to the floor
var _los := false             # line of sight to the target, refreshed a few times a second
## v2.10: where it last saw or heard you (or heard a noise), Vector3.INF if nowhere.
var last_known := Vector3.INF
## Seconds since it last knew where you were (while chasing).
var _memory := 0.0
## Searching: the spot it is heading for now, seconds left, and whether it got there.
var _search_to := Vector3.ZERO
var _search_left := 0.0
var _search_arrived := false
## What its senses made of you at the last check (for debug_line() and tests).
var sense := {"light": 1.0, "sight": 0.0, "hear": 0.0, "d": 0.0, "how": ""}
var _wander_to := Vector3.ZERO
var _wander_wait := 0.0
var _think := 0.0
var _attack_t := -1.0         # time into the current attack, or -1
var _cooldown := 0.0
var _anim_t := 0.0
var _dead_t := 0.0
var _rest_check := 0.0        # dead: seconds to the next "is anything still under it?" check
var _sliding_off := false     # dead: the ground went from under it, it is falling again
var _stuck_t := 0.0
var unstuck := Unstuck.new()  # v2.17: walks it round what it is stuck on
var walking := false          # on its way somewhere this frame, not shuffling about facing you (benches)
var _probe: PhysicsShapeQueryParameters3D
var _side_t := 0.0
var _side := 1.0
var _last_pos := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _flash := 0.0
var _groan_t := 0.0
var _model: Node3D
var _legs: Array[Node3D] = []  # hips (the body's)
var _arms: Array[Node3D] = []  # shoulders
var body  # MutantBody: the model and its motion
var _look_seed := 0
var _pose_acc := 0.0          # time since the body was last posed (far away)
var _pose_n := 0
var _shape: CollisionShape3D
var audio: AudioStreamPlayer3D
var sounds := {}              # shared generated sounds from the manager


func setup(kind: String, start: Vector3, seed_value: int) -> void:
	type = kind
	stats = TYPES[kind]
	health = stats.health
	position = start
	home = start
	_last_pos = start
	_rng.seed = seed_value
	_look_seed = seed_value
	_pose_n = absi(seed_value) % 3  # far mutants take turns being posed
	_wander_to = start
	_groan_t = _rng.randf_range(3.0, 9.0)


func _ready() -> void:
	collision_layer = LAYER
	collision_mask = 1 | LAYER
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4
	_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	var sc: Vector3 = stats.scale
	cap.radius = 0.35 * maxf(sc.x, sc.z)
	cap.height = maxf(1.8 * sc.y, cap.radius * 2.0 + 0.1)
	_shape.shape = cap
	_shape.position.y = cap.height * 0.5
	add_child(_shape)
	_build_model()
	audio = AudioStreamPlayer3D.new()
	audio.unit_size = 7.0
	audio.max_distance = 45.0
	audio.position.y = 1.6
	add_child(audio)


func _build_model() -> void:
	body = MutantBody.new()
	body.build(self, type, stats, _look_seed)
	_model = body.model
	_legs = body.hips
	_arms = body.shoulders
	_torso = body.torso
	_torso_base = body.hunch
	_eye = body.eye
	_sac = body.sac
	_throat = body.throat


## Joins a night wave heading for goal; base is where it goes once there is
## nothing left to wreck there (the goal itself when not given).
func make_hunter(goal: Vector3, base := Vector3.INF) -> void:
	hunter = true
	home = goal
	base_goal = goal if base == Vector3.INF else base
	_wander_to = goal


## Dawn: the sun finishes off what is left of the wave (no kill counted).
func crumble() -> void:
	if is_dead():
		return
	state = State.DEAD
	collision_layer = 0
	collision_mask = 1
	_dead_t = CORPSE_SECONDS - 4.0
	body.start_death(Vector3.FORWARD, true)  # sinks to its knees, then falls on its face
	_fit_ground()


## True if a hit at this point is on the head (the top of the body).
func is_headshot(point: Vector3) -> bool:
	return point.y - global_position.y > 1.5 * float(stats.scale.y)


## Heard a noise at pos (a gunshot, digging, a generator): go and look.
func hear_noise(pos: Vector3) -> void:
	if is_dead() or not (state == State.WANDER or state == State.SEARCH):
		return
	if state == State.SEARCH and last_known != Vector3.INF and Vector2(pos.x - last_known.x, pos.z - last_known.z).length() < SEARCH_RADIUS:
		return  # the same noise again (a humming generator): keep searching as it was
	if state == State.WANDER:
		_play("groan", 1.05)
	search_at(pos)


## Go to pos and search round it for a while (then back to wandering).
func search_at(pos: Vector3) -> void:
	last_known = pos
	_search_to = pos
	_search_left = SEARCH_TRAVEL
	_search_arrived = false
	_attack_t = -1.0
	state = State.SEARCH


## One line on what it senses, for tests and debugging:
## "Walker SEARCH light 0.25 sight 12.2 m hear 8.0 m at 14.0 m (heard) last (3, -8)".
func debug_line() -> String:
	var names := ["WANDER", "CHASE", "ATTACK", "DEAD", "BREAK", "SPIT", "SEARCH", "CHARGE"]
	var last := "-" if last_known == Vector3.INF else "(%d, %d)" % [roundi(last_known.x), roundi(last_known.z)]
	return "%s %s light %.2f sight %.1f m hear %.1f m at %.1f m (%s) last %s%s" % [stats.name, names[state], sense.light, sense.sight, sense.hear, sense.d, sense.how if sense.how != "" else "nothing", last, " detour" if unstuck.active else ""]


func is_dead() -> bool:
	return state == State.DEAD


## A hit: lose health, get knocked back along dir by force (m/s) and reel
## for stagger seconds (both scaled by the type's "push"), flash red.
## At 0 it falls over.
func take_hit(damage: float, point: Vector3, dir: Vector3, force := HIT_KNOCK, stagger := HIT_STAGGER) -> void:
	if is_dead():
		return
	health = maxf(health - damage, 0.0)
	_flash = 0.25
	body.hit(global_transform.basis.inverse() * dir, clampf(0.45 + damage / float(stats.health) * 2.0, 0.45, 1.0))
	knock += Vector3(dir.x, 0, dir.z).normalized() * force * float(stats.push)
	_stagger(stagger)
	_cooldown = maxf(_cooldown, 0.5)
	_float_number(damage, point)
	if health <= 0.0:
		_die(dir)
		return
	_play("hurt", 0.9)
	if state == State.WANDER or state == State.SEARCH:
		_set_state(State.CHASE)
	if type == "runner" and health < float(stats.health) * RETREAT_HEALTH and _retreat_cd <= 0.0:
		retreat_t = RETREAT_SECONDS
		_retreat_cd = RETREAT_AGAIN
		flank_side = 0.0


## Thrown by a blast at from: pushed away by force and up by lift (m/s),
## both scaled by the type's "push" (a Brute barely moves).
func blast(from: Vector3, force: float, lift: float, stagger: float) -> void:
	if is_dead():
		return
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else -global_transform.basis.z
	var p: float = stats.push
	knock += away * force * p
	body.hit(global_transform.basis.inverse() * away, 1.0)
	var up := lift * minf(p, 1.0)
	if up > 0.5:
		velocity.y = maxf(velocity.y, up)
		_launched = true
	_stagger(stagger)


## Reel for a moment: whatever it was doing (a swing, a spit) is cut short.
func _stagger(seconds: float) -> void:
	var s := minf(seconds * float(stats.push), STAGGER_MAX)
	if s < 0.04:
		return
	stagger_t = maxf(stagger_t, s)
	_attack_t = -1.0
	if state == State.ATTACK or state == State.SPIT:
		state = State.CHASE
	elif state == State.CHARGE and s >= 0.2 and charge_phase != 3:
		_end_charge(false)  # a hard enough blow stops a charge


func _float_number(damage: float, point: Vector3) -> void:
	var l := Label3D.new()
	l.text = str(int(damage))
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 64
	l.outline_size = 12
	l.modulate = Color(1.0, 0.85, 0.4)
	l.pixel_size = 0.004
	get_parent().add_child(l)
	l.global_position = point + Vector3(0, 0.25, 0)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 0.7, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


func _die(dir: Vector3) -> void:
	state = State.DEAD
	collision_layer = 0
	collision_mask = 1
	_play("death", 0.8)
	# Topple the way the blow pushed it, pivoting at the feet. A hard blow
	# (v2.19.3: a sledgehammer, a shotgun up close, a blast) knocks it off its
	# feet: it goes over at once and is lifted a little as it is thrown.
	_model.position.z = 0.0
	var k := Vector2(knock.x, knock.z).length()
	var lift := clampf((k - DEATH_LIFT_FROM) * 0.6, 0.0, 2.6)
	if lift > 0.0 and velocity.y > -1.0:
		velocity.y = maxf(velocity.y, lift)
		_launched = true
	body.start_death(global_transform.basis.inverse() * dir, false, clampf((k - 3.0) / 6.0, 0.0, 1.0))
	_fit_ground()
	died.emit(self)


## v2.19.3: looks at the ground the body will lie on (a few rays down along
## the way it falls) and tells the body how it slopes, so a corpse lies on a
## dune or a pit edge instead of sticking out of it or into it. Runs when it
## dies and each time it comes to rest again (a few times per corpse).
func _fit_ground() -> void:
	if not is_inside_tree() or body == null:
		return
	var rb := global_transform.basis.orthonormalized()
	var d: Vector3 = rb * body.death_dir()
	d.y = 0.0
	if d.length() < 0.01:
		return
	d = d.normalized()
	var side := Vector3(-d.z, 0.0, d.x)
	var p := global_position
	var l := 0.75 * float(stats.scale.y)
	var space := get_world_3d().direct_space_state
	var h0 := _ground_y(space, p, p.y)
	var hm := _ground_y(space, p + d * l, h0)
	var ha := _ground_y(space, p + d * l * 2.0, hm)
	var hl := _ground_y(space, p + d * l + side * 0.4, hm)
	var hr := _ground_y(space, p + d * l - side * 0.4, hm)
	var along := ((hm - h0) / l + (ha - h0) / (l * 2.0)) * 0.5
	var across := (hl - hr) / 0.8
	var n: Vector3 = (Vector3.UP - d * along - side * across).normalized()
	var tilt := acos(clampf(n.y, -1.0, 1.0))
	if tilt > CORPSE_TILT_MAX:  # a cliff or pit: don't stand it on its head
		var flat := Vector3(n.x, 0.0, n.z).normalized()
		n = (Vector3.UP * cos(CORPSE_TILT_MAX) + flat * sin(CORPSE_TILT_MAX)).normalized()
	body.ground_tilt = Quaternion(Vector3.UP, rb.inverse() * n)
	body.ground_drop = clampf(h0 - p.y, -0.35, 0.0)


## Height of the first solid thing (the sand, a floor, a foundation) under
## p, looking from a little above it; fallback when nothing is there.
func _ground_y(space: PhysicsDirectSpaceState3D, p: Vector3, fallback: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.9, 0), p - Vector3(0, 2.5, 0), 1)
	var hit := space.intersect_ray(q)
	return hit.position.y if hit else fallback


func _set_state(s: State) -> void:
	if s == State.CHASE and (state == State.WANDER or state == State.SEARCH):
		_play("groan", 1.15)
		spotted.emit(self)
		_memory = 0.0
		if target:
			last_known = target.global_position
		pick_flank()
		_charge_cd = maxf(_charge_cd, 1.2)  # a moment to see it before a Brute charges
	state = s


## A flanking Runner keeps swinging round while it is still far off, or close
## but still in front of you (less than about 70 degrees off your facing).
func _flanking(to_target: Vector3) -> bool:
	var d := to_target.length()
	if d > FLANK_MIN:
		return true
	if d < 1.8:
		return false  # in reach: just go for it
	var f: Vector3 = -target.global_transform.basis.z
	var off := Vector2(f.x, f.z).normalized().dot(Vector2(-to_target.x, -to_target.z).normalized())
	return off > 0.35


## A Runner picks the side of you to swing round to: the one nearer to it.
func pick_flank() -> void:
	flank_side = 0.0
	if type != "runner" or target == null or crowd == null:
		return
	var f: Vector3 = -target.global_transform.basis.z
	var a: Vector3 = crowd.flank_point(target.global_position, f, 1.0)
	var b: Vector3 = crowd.flank_point(target.global_position, f, -1.0)
	flank_side = 1.0 if a.distance_squared_to(global_position) <= b.distance_squared_to(global_position) else -1.0


## True if it can see or hear the target right now (v2.10: sight depends on
## the light on you and crouching, hearing on the noise you make).
## While chasing (`chasing`), anything in plain sight within CHASE_SIGHT times
## the spotting range counts, whichever way it faces.
func notices_target(night: bool, chasing := false) -> bool:
	if target == null or target_dead.call():
		return false
	var sn = get_parent().get("senses") if get_parent() else null
	var storm: bool = get_parent() != null and get_parent().get("storm") == true
	var to: Vector3 = target.global_position - global_position
	var d := to.length()
	var light := Senses.ambient(night, 0.0, storm, false)
	var noise := Senses.footstep_noise(true, target.get("crouching") == true, target.get("sprinting") == true)
	if sn:
		light = sn.player_light(night, storm)
		noise = sn.player_noise()
	var hear := Senses.hear_range(noise, float(stats.hear))
	var sight := Senses.sight_range(float(stats.sight), float(stats.sight_night), light, target.get("crouching") == true)
	if hunter:
		sight *= 1.5
	if chasing:
		sight *= Senses.CHASE_SIGHT
	sense = {"light": light, "sight": sight, "hear": hear, "d": d, "how": ""}
	if d < hear:
		sense.how = "heard"
		return true
	if d > sight:
		return false
	# Only in front of it (a wide cone) and in plain sight.
	if not chasing:
		var fwd := -global_transform.basis.z
		if fwd.dot(Vector3(to.x, 0, to.z).normalized()) < -0.2:
			return false
	if has_line_of_sight():
		sense.how = "seen"
		return true
	return false


## v2.15: how fast it still turns while winding up a blow (rad/s).
func windup_turn() -> float:
	return float(Attacks.WINDUP_TURN.get(type, 2.2))


## True if a blow falling now would catch something at `at`: in reach and in
## front of where it faces (it no longer hits what has stepped aside).
func swing_reaches(at: Vector3) -> bool:
	return Attacks.in_swing(global_position, -global_transform.basis.z, at, float(stats.reach),
		float(Attacks.SWING_ANGLE.get(type, 50.0)), Attacks.SWING_HEIGHT * float(stats.scale.y))


## Where a Spitter lobs at: where you will be when the glob comes down.
func aim_point(mouth: Vector3) -> Vector3:
	var at: Vector3 = target.global_position + Vector3(0, 1.0, 0)
	var v = target.get("velocity")
	if not (v is Vector3):
		return at
	return Attacks.lead_point(mouth, at, v, float(stats.spit.speed))


## Turns toward dir (flat) by at most max_step radians.
func _turn_to(dir: Vector3, max_step: float) -> void:
	if Vector2(dir.x, dir.z).length() < 0.01:
		return
	rotation.y = Attacks.turn_toward(rotation.y, atan2(-dir.x, -dir.z), max_step)


## Brute: lower the head and paw the sand, then rush (see _charge).
func _start_charge() -> void:
	state = State.CHARGE
	charge_phase = 1
	_charge_t = 0.0
	_attack_t = -1.0
	_play("groan", 0.75)


## One frame of a charge; returns the way it wants to go.
func _charge(delta: float) -> Vector3:
	_charge_t += delta
	match charge_phase:
		1:
			var to: Vector3 = target.global_position - global_position
			_turn_to(Vector3(to.x, 0, to.z), 3.0 * delta)  # lines up while pawing
			if _charge_t >= Attacks.CHARGE_WINDUP:
				charge_phase = 2
				_charge_t = 0.0
				var f := -global_transform.basis.z
				_charge_dir = Vector3(f.x, 0, f.z).normalized()
				_play("attack", 0.7)
				_dust()
			return Vector3.ZERO
		2:
			if not target_dead.call() and Attacks.in_swing(global_position, _charge_dir, target.global_position,
					Attacks.CHARGE_HIT * float(stats.scale.x), 70.0, Attacks.SWING_HEIGHT * float(stats.scale.y)):
				swings += 1
				last_swing_hit = true
				_lunge = 1.0
				# "From" behind it, so the shove throws you along its run.
				attacked.emit(float(stats.damage) * Attacks.CHARGE_DAMAGE, global_position - _charge_dir, type)
				_end_charge(false)
				return Vector3.ZERO
			var slowed := _charge_t > 0.35 and Vector2(get_real_velocity().x, get_real_velocity().z).length() < 2.0
			if _charge_t > Attacks.CHARGE_TIME or slowed:
				_end_charge(false)
				return Vector3.ZERO
			return _charge_dir
		3:
			if _charge_t > Attacks.CHARGE_RECOVER:
				charge_phase = 0
				state = State.CHASE
				_cooldown = maxf(_cooldown, 0.4)
	return Vector3.ZERO


## The rush is over: get its breath back (stunned first if it hit a wall).
func _end_charge(stun: bool) -> void:
	charge_phase = 3
	_charge_t = 0.0
	_charge_cd = Attacks.CHARGE_COOLDOWN
	if stun:
		stagger_t = maxf(stagger_t, Attacks.CHARGE_STUN)
		knock -= _charge_dir * 2.0
		_walk_v = Vector3.ZERO


## While rushing: friends in the way are thrown aside, a wall or rock stops
## it (a building piece takes a heavy blow).
func _charge_impacts() -> void:
	for i in get_slide_collision_count():  # a handful of contacts this frame
		var c := get_slide_collision(i)
		var other := c.get_collider()
		if other == self or other == target:
			continue
		if other is CharacterBody3D and other.has_method("blast"):
			other.blast(global_position, 6.0, 2.0, 0.5)
			continue
		var n := c.get_normal()
		if n.y > 0.6 or n.dot(_charge_dir) > -0.5:
			continue  # floor, or only grazing it
		if building:
			var key: String = building.piece_key_of(other)
			if key != "":
				piece_hit.emit(key)
				building.damage(key, float(stats.wall_damage) * Attacks.CHARGE_WALL)
		_play("hurt", 0.7)
		_end_charge(true)
		return


## A puff of sand kicked up as a charge starts (not on Low).
func _dust() -> void:
	if not is_inside_tree() or int(get_node("/root/Settings").quality) <= 0:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = 18
	p.lifetime = 0.9
	p.explosiveness = 0.9
	p.direction = Vector3(0, 0.4, 1)
	p.spread = 70.0
	p.gravity = Vector3(0, -1.5, 0)
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.0
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.78, 0.68, 0.5, 0.5)
	q.material = mat
	p.mesh = q
	get_parent().add_child(p)
	p.global_transform = global_transform
	p.global_position.y += 0.15
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


func has_line_of_sight() -> bool:
	var from := global_position + Vector3(0, 1.6, 0)
	var to: Vector3 = target.global_position + Vector3(0, 1.4, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.collider == target


func _physics_process(delta: float) -> void:
	_flash = maxf(_flash - delta, 0.0)
	if _flash > 0.0 and body.flash <= 0.0:
		body.flash = _flash  # a hurt from elsewhere (a fall, a trap) flashes too
	if is_dead():
		_dead_t += delta
		_pose_dead(delta)
		var moving := _dead_t < 3.0 and (knock != Vector3.ZERO or not is_on_floor())
		if not moving and _dead_t >= 3.0 and _dead_t < CORPSE_SECONDS:
			# v2.19.3: a settled body falls again when what it lay on goes
			# (a dug hole, a floor knocked down). Checked a few times a
			# second per corpse (a few dozen at most), not every frame.
			_rest_check -= delta
			if _sliding_off:
				moving = true
			elif _rest_check <= 0.0:
				_rest_check = 0.3
				if not test_move(global_transform, Vector3(0, -0.08, 0)):
					_sliding_off = true
					moving = true
		if moving:
			# The blow that killed it (or a blast) throws the body.
			knock *= exp(-(KNOCK_GRIP if is_on_floor() else KNOCK_AIR_GRIP) * delta)
			if knock.length() < 0.05:
				knock = Vector3.ZERO
			velocity.x = knock.x
			velocity.z = knock.z
			if _launched:
				pass
			elif is_on_floor():
				velocity.y = -0.5
			else:
				velocity.y -= GRAVITY * delta
			_launched = false
			move_and_slide()
			if is_on_floor() and (knock == Vector3.ZERO or _sliding_off):
				_sliding_off = false
				_fit_ground()  # come to rest: lie along what it lies on now
		if _dead_t > CORPSE_SECONDS:
			position.y -= delta * 0.3
			if _dead_t > CORPSE_SECONDS + 6.0:
				queue_free()
		return
	# Far from the player nothing happens (saves work with many mutants).
	if state == State.WANDER and not hunter and target and global_position.distance_squared_to(target.global_position) > 140.0 * 140.0:
		return
	_cooldown = maxf(_cooldown - delta, 0.0)
	_spit_cd = maxf(_spit_cd - delta, 0.0)
	_retreat_cd = maxf(_retreat_cd - delta, 0.0)
	_charge_cd = maxf(_charge_cd - delta, 0.0)
	if retreat_t > 0.0:
		retreat_t = maxf(retreat_t - delta, 0.0) if state == State.CHASE else 0.0
		if retreat_t == 0.0:
			pick_flank()  # back in: come at you from the side again
	_think -= delta
	# A sandstorm (v2.3) cuts their sight too (notices_target reads it).
	var night: bool = get_parent().get("night") == true
	if _think <= 0.0:
		_think = 0.25
		_decide(night)
	var want := Vector3.ZERO
	var speed: float = stats.walk
	var face_player := false  # keeps its face to you while it steps sideways
	var backing := false      # a Spitter stepping back from you
	var reeling := stagger_t > 0.0
	stagger_t = maxf(stagger_t - delta, 0.0)
	match (state if not reeling else -1):
		State.WANDER:
			_wander_wait -= delta
			var to := _wander_to - global_position
			to.y = 0
			var far_from_home := Vector2(global_position.x - home.x, global_position.z - home.z).length() > 16.0
			if hunter and far_from_home:
				# March on the base (round the walls to the way in, when near it).
				speed = stats.march
				_wander_to = home
				want = to.normalized()
				if Vector2(home.x, home.z).length() < 6.0:  # the flag or the main well beside it
					want = _nav_want("base", want)
			elif hunter and _wreck_target(delta):
				# At the base with nobody about: go and wreck the nearest building.
				speed = stats.march
				var tw := _wander_to - global_position
				tw.y = 0
				want = tw.normalized() if tw.length() > 0.3 else -global_transform.basis.z
			elif to.length() < 0.6 or _wander_wait > 0.0:
				if _wander_wait <= 0.0:
					_wander_wait = _rng.randf_range(2.0, 6.0)
					var a := _rng.randf() * TAU
					_wander_to = home + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(3.0, 14.0)
			else:
				want = to.normalized()
		State.CHASE:
			speed = stats.run
			var to: Vector3 = target.global_position - global_position
			to.y = 0
			var direct := to.normalized()
			want = _nav_want("player", direct)
			# Free to pick its own line (flank, ring slot) only in plain sight and
			# when the path doesn't lead round a wall.
			var open := nav_field == "" or (_los and want.dot(direct) > 0.7)
			if retreat_t > 0.0:
				# Badly hurt Runner: back off and to the side for a moment.
				want = (-direct + direct.cross(Vector3.UP) * _side * 0.6).normalized()
				speed = stats.run * 0.75
				face_player = true  # backs away, watching you
			elif stats.has("spit") and to.length() > stats.reach:
				# Keep some distance and lob acid when there is a clear shot.
				var sp: Dictionary = stats.spit
				var d := to.length()
				if _los and not _clear_shot and d <= sp.range:
					# A friend is in the way: sidestep until the line is free.
					_strafe_t -= delta
					if _strafe_t <= 0.0:
						_strafe_t = STRAFE_SECONDS
						_strafe_side = -_strafe_side
					want = direct.cross(Vector3.UP) * _strafe_side
					speed = stats.walk * 1.4
					face_player = true
				elif _los and d <= sp.range and _spit_cd <= 0.0:
					want = Vector3.ZERO
					_attack_t = 0.0
					_play("attack", 1.3)
					state = State.SPIT
				elif _los and d < sp.keep:
					want = -direct
					speed = stats.walk
					backing = true  # against a wall it just stands its ground, it isn't stuck
				elif _los and d < sp.range * 0.85:
					want = Vector3.ZERO
					_face(to, delta * 5.0)
			elif type == "brute" and _los and _charge_cd <= 0.0 and Attacks.wants_charge(global_position, target.global_position):
				_start_charge()
			else:
				if open and flank_side != 0.0 and to.length() < FLANK_MAX and _flanking(to):
					# Runner: swing round to your side instead of coming straight on.
					var fp = crowd.flank_point(target.global_position, -target.global_transform.basis.z, flank_side) if crowd else target.global_position
					var tf: Vector3 = fp - global_position
					tf.y = 0.0
					if tf.length() > 0.8:
						want = tf.normalized()
				elif open and crowd and crowd.has_slot(self):
					# Close in on its own spot on the ring round you.
					var sp3: Vector3 = crowd.slot_point(self, target.global_position)
					var ts := sp3 - global_position
					ts.y = 0.0
					if ts.length() > 0.35:
						want = ts.normalized()
						if ts.length() < 1.5:
							speed = lerpf(stats.walk, stats.run, ts.length() / 1.5)
							face_player = true
					else:
						want = Vector3.ZERO
						face_player = true
				if to.length() < stats.reach and _cooldown <= 0.0 and has_line_of_sight():
					_attack_t = 0.0
					_play("attack", 1.0)
					state = State.ATTACK
		State.ATTACK:
			_attack_t += delta
			var to: Vector3 = target.global_position - global_position
			to.y = 0
			if _attack_t < stats.windup:
				_turn_to(to, windup_turn() * delta)  # committed: it hardly turns now
			if _attack_t >= stats.windup and _attack_t - delta < stats.windup:
				swings += 1
				_lunge = 1.0
				last_swing_hit = not target_dead.call() and swing_reaches(target.global_position) and has_line_of_sight()
				if last_swing_hit:
					attacked.emit(stats.damage, global_position, type)
			if _attack_t > stats.windup + 0.35:
				_attack_t = -1.0
				_cooldown = stats.cooldown
				state = State.CHASE
		State.BREAK:
			_break(delta)
		State.SEARCH:
			speed = stats.march
			want = _search(delta)
		State.SPIT:
			_attack_t += delta
			var mouth := global_position + Vector3(0, 1.45 * stats.scale.y, 0) - global_transform.basis.z * 0.35
			var aim := aim_point(mouth)
			var to: Vector3 = aim - global_position
			_turn_to(Vector3(to.x, 0, to.z), windup_turn() * 1.5 * delta)
			if _attack_t >= stats.spit.windup and _attack_t - delta < stats.spit.windup:
				_lunge = 0.6
				spat.emit(mouth, launch_velocity(mouth, aim, stats.spit.speed), self)
			if _attack_t > stats.spit.windup + 0.4:
				_attack_t = -1.0
				_spit_cd = stats.spit.cooldown
				state = State.CHASE
		State.CHARGE:
			want = _charge(delta)
			speed = Attacks.CHARGE_SPEED if charge_phase == 2 else 0.0
	if state != State.CHASE and not (state == State.WANDER and hunter):
		nav_field = ""
	# v2.17: no closer for a while with something in front: walk round it.
	var detour_ok := want != Vector3.ZERO and not reeling and not face_player and not backing and state in [State.WANDER, State.CHASE, State.SEARCH]
	if detour_ok:
		var left: float = nav.distance(nav_field, global_position) if nav_field != "" else INF
		var was_detouring := unstuck.active
		var own_way := want
		want = unstuck.steer(delta, global_position, want, _goal_point(), left, _free_way, _rng)
		if unstuck.active and not was_detouring and hunter and nav_field == "" and building:
			# A wave or raid mutant with no path to follow (a Brute, an outpost)
			# stuck on a building, say in a corner its claws missed: wreck it.
			var key := _piece_near(own_way)
			if key != "":
				unstuck.reset()
				break_key = key
				_attack_t = -1.0
				state = State.BREAK
		if unstuck.block_ahead:
			unstuck.block_ahead = false
			_blocked_t = 0.0  # give the new way round a chance before tearing at a wall
			for d in [0.7, 1.3]:
				nav.block(global_position + want * d)
	elif unstuck.active or want == Vector3.ZERO:
		unstuck.reset()
	walking = want != Vector3.ZERO and not backing and not face_player  # on its way somewhere
	speed *= slow_mult
	slow_mult = move_toward(slow_mult, 1.0, delta * 2.0)
	# Keep out of friends' way (not while swinging or tearing at a wall).
	if crowd and not reeling and state in [State.WANDER, State.CHASE, State.SEARCH] and (want != Vector3.ZERO or state == State.CHASE):
		var sep: Vector3 = crowd.separation(self)
		if sep.length() > 0.05:
			if want != Vector3.ZERO:
				var w2 := want + sep * SEP_WEIGHT
				want = w2.normalized() if w2.length() > 0.1 else want
			else:
				want = sep.normalized()
				speed = stats.walk * minf(sep.length(), 1.0)
	# Walk around whatever is in the way: sidestep for a moment when stuck.
	if want != Vector3.ZERO and _side_t > 0.0 and state != State.CHARGE and not unstuck.active:
		_side_t -= delta
		want = (want + want.cross(Vector3.UP) * _side * 1.4).normalized()
	if face_player and target:
		var tp: Vector3 = target.global_position - global_position
		_face(Vector3(tp.x, 0, tp.z), delta * 6.0)
	elif want != Vector3.ZERO:
		_face(want, delta * 5.0)
	var hv := _walk_v.lerp(want * speed, clampf(delta * 6.0, 0.0, 1.0))
	_walk_v = hv
	# Lean into sideways steps (strafing, shuffling round friends, backing off).
	var side_step := hv.dot(global_transform.basis.x) / maxf(float(stats.run), 0.1)
	_lean = lerpf(_lean, clampf(-side_step, -1.0, 1.0) * 0.14, clampf(delta * 6.0, 0.0, 1.0))
	var grounded := is_on_floor() and not _launched
	knock *= exp(-(KNOCK_GRIP if grounded else KNOCK_AIR_GRIP) * delta)
	if knock.length() < 0.05:
		knock = Vector3.ZERO
	velocity.x = hv.x + knock.x
	velocity.z = hv.z + knock.z
	if grounded:
		velocity.y = -0.5
	elif not _launched:
		velocity.y -= GRAVITY * delta
	_launched = false
	if is_on_floor():
		_climb_base = global_position.y
	climbing = false
	if want != Vector3.ZERO and is_on_wall() and terrain:
		var rise := rim_ahead(want) - _climb_base
		if rise > CLIMB_STEP and rise < CLIMB_MAX:
			climbing = true
			velocity.y = float(stats.climb) * slow_mult
			velocity.x = want.x * 0.6
			velocity.z = want.z * 0.6
		elif building and _step_up(want):
			pass
		elif rise >= CLIMB_MAX:
			# Too high: don't let the push slide it up the sand.
			var n := get_wall_normal()
			var nh := Vector3(n.x, 0, n.z).normalized()
			var into := Vector3(velocity.x, 0, velocity.z).dot(nh)
			if into < 0.0:
				velocity.x -= nh.x * into
				velocity.z -= nh.z * into
	move_and_slide()
	_after_move()
	if state == State.CHARGE and charge_phase == 2:
		_charge_impacts()
	# Walked into a wall, gate or barricade: tear it down.
	var slow := Vector2(get_real_velocity().x, get_real_velocity().z).length() < speed * 0.4
	if want != Vector3.ZERO and building and slow and (state == State.CHASE or state == State.WANDER):
		var key := _blocking_piece(want)
		if key != "" and nav_field != "" and building.pieces[key].get("open", false):
			key = ""  # following the path through an open gate: squeeze past the leaf
		_blocked_t = _blocked_t + delta if key != "" else 0.0
		var patience := 0.35
		if nav_field != "" and nav.way_clear(nav_field, global_position):
			patience = NAV_PATIENCE  # the way on is open: go round it
		if _blocked_t > patience:
			_blocked_t = 0.0
			break_key = key
			_attack_t = -1.0
			state = State.BREAK
	if want != Vector3.ZERO:
		_stuck_t += delta
		if _stuck_t > 0.8:
			if global_position.distance_to(_last_pos) < speed * 0.25:
				_side_t = 1.2
				_side = -_side if _rng.randf() < 0.4 else _side
			_stuck_t = 0.0
			_last_pos = global_position
	_animate(delta, hv.length())
	# Reeling: lean away from the blow (back from a hit in front, a stumble
	# forward from behind). A hurt Runner backing off cringes back a little.
	var lean_back: float = 0.1 + 0.24 * body.flinch_dir.z if stagger_t > 0.0 else (0.16 if retreat_t > 0.0 else _attack_lean)
	_model.rotation.x = lerpf(_model.rotation.x, lean_back, clampf(delta * 12.0, 0.0, 1.0))
	_groan_t -= delta
	if _groan_t <= 0.0:
		_groan_t = _rng.randf_range(5.0, 12.0) * (0.5 if state != State.WANDER else 1.0)
		_play("groan", _rng.randf_range(0.85, 1.05))


## Where it is walking to, for unstuck.gd: you, the spot it searches, or where it wanders.
func _goal_point() -> Vector3:
	match state:
		State.CHASE:
			return target.global_position if target else _wander_to
		State.SEARCH:
			return _search_to
	return _wander_to


## True if it could walk dist metres in direction dir: two balls its width,
## one at knee and one at chest height, swept along the lie of the sand
## (crates, rocks, wrecks, pieces and walls of sand stop it; other mutants
## don't). Only asked while it is stuck, a few times a second.
func _free_way(dir: Vector3, dist: float) -> bool:
	if _probe == null:
		_probe = PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = (_shape.shape as CapsuleShape3D).radius * 0.85
		_probe.shape = ball
		_probe.collision_mask = 1
		_probe.exclude = [get_rid()]
	var r: float = (_probe.shape as SphereShape3D).radius
	var move := Vector3(dir.x, 0, dir.z).normalized() * dist
	if terrain:
		var p := global_position
		move.y = terrain.surface_height(p.x + move.x, p.z + move.z) - terrain.surface_height(p.x, p.z)
	var space := get_world_3d().direct_space_state
	for h in [r + 0.25, maxf(1.1 * float(stats.scale.y), r + 0.6)]:
		_probe.transform = Transform3D(Basis(), global_position + Vector3(0, h, 0))
		_probe.motion = move
		var res: PackedFloat32Array = space.cast_motion(_probe)
		if res.size() == 0 or res[0] < 0.999:
			return false
	return true


## The building piece right in front of it, a ball's reach round
## where it is walking, or "". Only asked when it gets stuck.
func _piece_near(dir: Vector3) -> String:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = (_shape.shape as CapsuleShape3D).radius + 0.45
	q.shape = ball
	q.collision_mask = 1
	q.exclude = [get_rid()]
	q.transform = Transform3D(Basis(), global_position + Vector3(0, 1.0, 0) + Vector3(dir.x, 0, dir.z).normalized() * 0.4)
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 8):
		var key: String = building.piece_key_of(hit.collider)
		if key != "":
			return key
	return ""


## After moving: knock stops against walls, and a hard landing hurts.
func _after_move() -> void:
	if knock != Vector3.ZERO and is_on_wall():
		var n := get_wall_normal()
		var nh := Vector3(n.x, 0, n.z).normalized()
		var into := knock.dot(nh)
		if into < 0.0:
			knock -= nh * into
	if is_on_floor():
		if _air_top > -INF:
			var fall := _air_top - global_position.y
			_air_top = -INF
			if fall > FALL_SAFE:
				last_fall_damage = (fall - FALL_SAFE) * FALL_DAMAGE
				_flash = 0.25
				_stagger(0.3 + 0.15 * fall)
				_play("hurt", 0.8)
				hurt(last_fall_damage)
	elif not climbing:
		_air_top = maxf(_air_top, global_position.y)
	else:
		_air_top = -INF


## Direction along nav field `field` (walls, gates, pits and traps taken into
## account), or fallback when there is none. Brutes always go straight through.
func _nav_want(field: String, fallback: Vector3) -> Vector3:
	nav_field = ""
	if nav == null or type in WRECKERS:
		return fallback
	var d: Vector3 = nav.direction(field, global_position)
	if d == Vector3.ZERO:
		return fallback
	nav_field = field
	return d


## Pushing against a low building piece (a foundation): hop up onto it.
## Returns true if it is stepping up.
func _step_up(want: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var r: float = (_shape.shape as CapsuleShape3D).radius
	var feet := global_position
	# Room above the step?
	var top := feet + Vector3(0, STEP_UP + 0.25, 0)
	var q := PhysicsRayQueryParameters3D.create(top, top + want * (r + 0.5), 1, [get_rid()])
	if not space.intersect_ray(q).is_empty():
		return false
	var ahead := feet + want * (r + 0.25)
	q = PhysicsRayQueryParameters3D.create(ahead + Vector3(0, STEP_UP + 0.2, 0), ahead + Vector3(0, 0.02, 0), 1, [get_rid()])
	var hit := space.intersect_ray(q)
	if hit.is_empty() or hit.normal.y < 0.7 or building.piece_key_of(hit.collider) == "":
		return false
	var rise: float = hit.position.y - feet.y
	if rise <= 0.05 or rise > STEP_UP:
		return false
	velocity.y = sqrt(2.0 * GRAVITY * (rise + 0.25))
	velocity.x = want.x * 1.5
	velocity.z = want.z * 1.5
	_blocked_t = 0.0
	return true


## A wave mutant at the base picks the nearest building piece (not a trap),
## plant or water pipe to tear down and heads for it. Returns false when there
## is none (then it heads on to base_goal, the main well).
func _wreck_target(delta: float) -> bool:
	_wreck_t -= delta
	if _wreck_t > 0.0 and (_wreck_key == RAID_KEY or (_wreck_key != "" and building and building.pieces.has(_wreck_key))):
		return true
	_wreck_t = 2.0
	_wreck_key = ""
	var best := 30.0
	if building:
		for key in building.pieces:  # every piece (a few hundred), every 2 s per wave mutant at the base
			var rec: Dictionary = building.pieces[key]
			if building.PIECES[rec.type].get("trap", false) or rec.slot.level > 0:
				continue
			var d: float = rec.node.global_position.distance_to(global_position)
			if d < best:
				best = d
				_wreck_key = key
	if raid.is_valid():
		var p: Vector3 = raid.call(global_position)
		if p != Vector3.INF and Vector2(p.x - global_position.x, p.z - global_position.z).length() < best:
			_wreck_key = RAID_KEY
			_wander_to = p
			return true
	if _wreck_key == "":
		if Vector2(home.x - base_goal.x, home.z - base_goal.z).length() > 1.0:
			home = base_goal  # the field is gone: on to the well
			_wander_to = home
		return false
	_wander_to = building.pieces[_wreck_key].node.global_position
	return true


## Highest ground a little way ahead (the top of a pit wall it is facing).
func rim_ahead(dir: Vector3) -> float:
	var h := -INF
	for d in [0.5, 1.0, 1.5]:
		var p: Vector3 = global_position + dir * d
		h = maxf(h, terrain.surface_height(p.x, p.z))
	return h


## The building piece it is pushing against while walking in direction want, or "".
func _blocking_piece(want: Vector3) -> String:
	var space := get_world_3d().direct_space_state
	for h in [1.1, 0.4]:
		var from := global_position + Vector3(0, h, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + want * 0.9, 1, [get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var key: String = building.piece_key_of(hit.collider)
			if key != "":
				return key
	return ""


## Clawing at a piece: the same swing as an attack, but the damage goes to the piece.
func _break(delta: float) -> void:
	if not building.pieces.has(break_key):
		break_key = ""
		_attack_t = -1.0
		state = State.CHASE if hunter and not target_dead.call() else State.WANDER
		return
	var to: Vector3 = building.pieces[break_key].node.global_position - global_position
	to.y = 0
	_face(to, delta * 6.0)
	if _attack_t < 0.0:
		if _cooldown <= 0.0:
			_attack_t = 0.0
			_play("attack", 0.9)
		return
	_attack_t += delta
	if _attack_t >= stats.windup and _attack_t - delta < stats.windup:
		var spiky: bool = building.pieces[break_key].type == "spikes"
		piece_hit.emit(break_key)
		building.damage(break_key, stats.wall_damage)
		if spiky:
			hurt(SPIKE_DAMAGE)
	if _attack_t > stats.windup + 0.35:
		_attack_t = -1.0
		_cooldown = stats.cooldown


## Caught in wire or on spikes: move at this share of the normal speed for a moment.
func slow(f: float) -> void:
	slow_mult = minf(slow_mult, f)


## Damage without the flinch (spikes, traps).
func hurt(amount: float) -> void:
	if is_dead():
		return
	health = maxf(health - amount, 0.0)
	_flash = 0.25
	if health <= 0.0:
		_die(-global_transform.basis.z)


## Lob velocity that lands a glob (falling at 9.8 m/s²) on to, flying at about speed.
static func launch_velocity(from: Vector3, to: Vector3, speed: float) -> Vector3:
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	var h := flat.length()
	var t := clampf(h / speed, 0.25, 1.8)
	var vy := (to.y - from.y) / t + 0.5 * 9.8 * t
	return flat / t + Vector3(0, vy, 0)


func _decide(night: bool) -> void:
	_los = state != State.WANDER and target != null and has_line_of_sight()
	wants_slot = _los and (state == State.CHASE or state == State.ATTACK) and not stats.has("spit") and retreat_t <= 0.0
	_clear_shot = true
	if stats.has("spit") and _los and crowd and state == State.CHASE:
		var mouth := global_position + Vector3(0, 1.45 * stats.scale.y, 0)
		_clear_shot = crowd.line_clear(self, mouth, target.global_position, get_parent().alive() if get_parent().has_method("alive") else [])
	match state:
		State.BREAK:
			# Someone in reach and in plain sight? Go for them instead.
			if target and not target_dead.call() and target.global_position.distance_to(global_position) < stats.reach and has_line_of_sight():
				state = State.CHASE
		State.WANDER, State.SEARCH:
			if notices_target(night):
				_set_state(State.CHASE)
			elif hunter and target and not target_dead.call() and target.global_position.distance_to(global_position) < SMELL:
				_set_state(State.CHASE)
		State.CHASE:
			if target == null or target_dead.call():
				state = State.WANDER
				_wander_to = home
				return
			var d: float = target.global_position.distance_to(global_position)
			if notices_target(night, true) or (hunter and d < SMELL):
				last_known = target.global_position
				_memory = 0.0
			else:
				_memory += 0.25
			if _memory > MEMORY and last_known != Vector3.INF:
				search_at(last_known)  # lost you: look where you were
			elif d > stats.lose * (1.5 if hunter else 1.0):
				_give_up()


## Done searching (or out of range): back to wandering. A wanderer settles
## where it is, a guard goes back to its oasis, a wave mutant back to the base.
func _give_up() -> void:
	state = State.WANDER
	if not hunter and guard_of < 0:
		home = global_position
	_wander_to = home


## Searching: walk to the spot, then look round it until the time is up.
## Returns the way it wants to walk.
func _search(delta: float) -> Vector3:
	_search_left -= delta
	if _search_left <= 0.0:
		_give_up()
		return Vector3.ZERO
	var to := _search_to - global_position
	to.y = 0.0
	if to.length() > 1.2:
		return to.normalized()
	if not _search_arrived:
		_search_arrived = true
		_search_left = SEARCH_SECONDS
	# At the spot: look about, then try somewhere close by.
	_wander_wait -= delta
	if _wander_wait <= 0.0:
		_wander_wait = _rng.randf_range(1.0, 2.5)
		var a := _rng.randf() * TAU
		var base := last_known if last_known != Vector3.INF else global_position
		_search_to = base + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(1.5, SEARCH_RADIUS)
	return Vector3.ZERO


func _face(dir: Vector3, t: float) -> void:
	if Vector2(dir.x, dir.z).length() < 0.01:
		return
	var yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, yaw, clampf(t, 0.0, 1.0))


## Shambling legs and swaying arms; arms rise to claw when attacking.
## v2.15: a swing reads in three beats: the wind-up (arms raised and pulled
## back, a lean back, eyes flaring), the blow (arms slam down, a lunge forward)
## and the recovery. A Brute about to charge drops its head and paws the sand;
## a Spitter about to spit swells its throat and its sac glows.
func _animate(delta: float, speed: float) -> void:
	var height: float = stats.scale.y
	_anim_t += delta * body.phase_rate(speed, float(stats.run), height)
	var reach := NAN
	var glow := 0.0
	var lean := 0.0
	var bow := 0.0  # extra forward hunch of the torso
	if retreat_t > 0.0:
		reach = 1.15 + sin(_anim_t * 1.3) * 0.08  # arms up, shielding itself
	if _attack_t >= 0.0:
		var wu: float = stats.spit.windup if state == State.SPIT else stats.windup
		var t: float = _attack_t / wu
		if state == State.SPIT:
			glow = clampf(t, 0.0, 1.0)
			lean = 0.22 * smoothstep(0.0, 1.0, t) if t < 1.0 else -0.12
			reach = lerpf(-0.15, 0.5, clampf(t, 0.0, 1.0)) if t < 1.0 else -0.4
		else:
			var r := attack_pose(t, wu)
			reach = r.x
			lean = r.y
			glow = r.z
	body.paw = -1.0
	match charge_phase:
		1:  # head down, arms back, pawing the sand with one foot
			var k := clampf(_charge_t / 0.25, 0.0, 1.0)
			bow = -0.45 * k
			reach = lerpf(-0.15 if is_nan(reach) else reach, -1.1, k)
			body.paw = _charge_t
			lean = sin(_charge_t * 6.5) * 0.08 * k
			glow = clampf(_charge_t / Attacks.CHARGE_WINDUP, 0.0, 1.0)
		2:
			bow = -0.5
			reach = -1.2
			lean = -0.12
			glow = 1.0
		3:  # winded: arms hanging, heaving
			bow = -0.2 * (1.0 - clampf(_charge_t / Attacks.CHARGE_RECOVER, 0.0, 1.0))
			reach = -0.5
			lean = sin(_charge_t * 9.0) * 0.05
	_glow = glow
	_attack_lean = lean
	body.reach = reach
	body.shield = retreat_t > 0.0 and _attack_t < 0.0
	body.bow = bow
	body.glow = glow
	body.lean = _lean
	body.climbing = climbing
	var d := delta
	if delta > 0.0 and target and global_position.distance_squared_to(target.global_position) > POSE_FAR * POSE_FAR:
		_pose_acc += delta
		_pose_n += 1
		d = _pose_acc if _pose_n % 3 == 0 else -1.0
	if d >= 0.0:
		_pose_acc = 0.0
		body.pose(d, _anim_t, speed, float(stats.walk), float(stats.run))
	_lunge = maxf(_lunge - delta * 4.0, 0.0)
	_model.position.z = -0.3 * sin(_lunge * PI * 0.5) * float(stats.scale.z)
	if _eye:
		_eye.emission_energy_multiplier = 3.0 + 9.0 * _glow
		_eye.emission = Color(1.0, 0.55, 0.1).lerp(Color(1.0, 0.15, 0.05), _glow)
	if _sac:
		_sac.emission_energy_multiplier = 1.4 + 4.0 * (_glow if state == State.SPIT else 0.0)
	if _throat:
		var sw := 1.0 + 0.8 * (_glow if state == State.SPIT else 0.0)
		_throat.scale = Vector3(sw, sw, sw)


## The death fall (mutant_body.gd), posed each frame while it lies there.
func _pose_dead(delta: float) -> void:
	body.pose_dead(delta)
	if _eye:  # the light goes out of its eyes
		var e := clampf(1.0 - body.death_t / 1.2, 0.0, 1.0)
		_eye.emission_energy_multiplier = 3.0 * e
		_eye.albedo_color = Color(1.0, 0.75, 0.2).lerp(Color(0.25, 0.2, 0.15), 1.0 - e)


## Arm angle (x), body lean (y, back is +) and eye glow (z) at t (share of
## the wind-up; over 1 is the blow and the recovery). wu is the wind-up time.
static func attack_pose(t: float, wu: float) -> Vector3:
	if t < 1.0:
		var e := smoothstep(0.0, 1.0, t)
		return Vector3(lerpf(-0.15, 1.6, e), 0.2 * e, t)
	var after := (t - 1.0) * wu  # seconds since the blow fell
	var hit := clampf(after / 0.1, 0.0, 1.0)
	var back := clampf((after - 0.1) / 0.25, 0.0, 1.0)
	var arm := lerpf(1.6, -0.8, hit) if back <= 0.0 else lerpf(-0.8, -0.2, back)
	return Vector3(arm, lerpf(0.2, -0.2, hit) * (1.0 - back), 1.0 - hit * 0.6 - back * 0.4)


func _play(name: String, pitch: float) -> void:
	if body and name != "attack":
		body.shout()
	if audio == null or not sounds.has(name):
		return
	audio.stream = sounds[name]
	audio.pitch_scale = pitch * stats.pitch * _rng.randf_range(0.92, 1.08)
	audio.play()


func save_data() -> Dictionary:
	return {"type": type, "pos": [position.x, position.y, position.z], "home": [home.x, home.y, home.z], "hp": health, "hunter": hunter,
		"base": [base_goal.x, base_goal.y, base_goal.z], "guard": guard_of, "event": event}
