extends Node
## v2.10: what mutants can see and hear. Works out how lit the player is (the
## day, a dark or moonlit night, shade, sandstorms, lit fire pits, floodlights
## and the flash of your own gun) and how much noise things make (footsteps,
## digging, running generators and machines, gunshots and blasts), so that
## mutant.gd only has to compare distances. A mutant that hears a noise goes
## to where it came from and searches there (mutant.gd State.SEARCH).

const TICK := 0.25
## Light on you, from 0 (pitch dark) to 1 (full day).
const DAY_LIGHT := 1.0
const SHADE_LIGHT := 0.7     # by day in the shade of a wall, a wreck or a dune
const STORM_LIGHT := 0.4     # a sandstorm by day
const NIGHT_LIGHT := 0.1     # night with no moon up
const MOON_LIGHT := 0.15     # added by a high moon
const FIRE_REACH := 9.0      # a lit fire pit lights you up this far from it
const FIRE_LIGHT := 0.8      # right next to it
const FLOOD_REACH := 20.0    # a lit floodlight, inside its beam
const FLOOD_NEAR := 4.0      # all round under a floodlight
const FLOOD_CONE := 0.7      # cos of the beam's half angle (about 45°)
const FLASH_SECONDS := 0.6   # your muzzle flash shows you for this long
## Sight: in the dark a mutant sees this share of its night sight; full light
## gives its day sight. Crouching makes you harder to spot.
const DARK_SIGHT := 0.55
const CROUCH_SIGHT := 0.7
## Once it is chasing you it keeps you in view this much further than it spots you.
const CHASE_SIGHT := 1.6
## How far each sound carries (m) for a mutant with normal hearing (HEAR_NORMAL);
## a mutant's own "hear" stat scales it.
const NOISE := {
	"still": 2.0, "crouch": 3.5, "walk": 8.0, "sprint": 14.0,
	"dig": 15.0, "generator": 14.0, "machine": 11.0,
}
const HEAR_NORMAL := 9.0
const HUM_SECONDS := 1.0     # running generators and machines are heard this often

var player: Node3D
var building  # Building
var day_night  # DayNight
var mutants  # Mutants
## func() -> bool: the player stands in the shade (main's half-second check).
var in_shade := Callable()
## Light on the player from lamps and fires (and the gun flash), refreshed every TICK.
var local_light := 0.0
## The moon's share of its full brightness (0 by day), refreshed every TICK.
var moon := 0.0
var shade := false
var _flash_t := 0.0
var _t := 0.0
var _hum_t := 0.0


## Light on you from the sky alone.
static func ambient(night: bool, moon_share: float, storm: bool, shaded: bool) -> float:
	if night:
		return NIGHT_LIGHT + MOON_LIGHT * clampf(moon_share, 0.0, 1.0)
	var l := SHADE_LIGHT if shaded else DAY_LIGHT
	return minf(l, STORM_LIGHT) if storm else l


## Light from a lit fire pit d metres away.
static func fire_light(d: float) -> float:
	if d >= FIRE_REACH:
		return 0.0
	return FIRE_LIGHT * clampf(1.0 - (d - 3.0) / (FIRE_REACH - 3.0), 0.0, 1.0)


## Light from a lit floodlight at rel (you minus the lamp) shining along fwd.
static func flood_light(rel: Vector3, fwd: Vector3) -> float:
	var flat := Vector3(rel.x, 0, rel.z)
	var d := flat.length()
	if d <= FLOOD_NEAR:
		return 0.9
	if d >= FLOOD_REACH:
		return 0.0
	var f := Vector3(fwd.x, 0, fwd.z).normalized()
	if f == Vector3.ZERO or f.dot(flat / d) < FLOOD_CONE:
		return 0.0
	return clampf(1.0 - (d - 12.0) / (FLOOD_REACH - 12.0) * 0.6, 0.4, 1.0)


## How far a mutant with day sight `day` and night sight `night_sight` spots
## you in this light.
static func sight_range(day: float, night_sight: float, light: float, crouching: bool) -> float:
	var r := lerpf(night_sight * DARK_SIGHT, day, clampf(light, 0.0, 1.0))
	return r * (CROUCH_SIGHT if crouching else 1.0)


## How far your footsteps carry.
static func footstep_noise(moving: bool, crouching: bool, sprinting: bool) -> float:
	if not moving:
		return NOISE.still
	if sprinting:
		return NOISE.sprint
	return NOISE.crouch if crouching else NOISE.walk


## How far a sound of `noise` metres carries for a mutant with this "hear" stat.
static func hear_range(noise: float, hear: float) -> float:
	return noise * hear / HEAR_NORMAL


## The light on the player now: the sky, or a lamp or fire if brighter.
func player_light(night: bool, storm: bool) -> float:
	return maxf(ambient(night, moon, storm, shade and not night), local_light)


## How far the player's footsteps carry right now.
func player_noise() -> float:
	if player == null:
		return 0.0
	var v: Vector3 = player.velocity
	return footstep_noise(Vector2(v.x, v.z).length() > 0.5, player.get("crouching") == true, player.get("sprinting") == true)


## Your gun went off: you light up for a moment.
func flash() -> void:
	_flash_t = FLASH_SECONDS
	local_light = 1.0


## A sound at pos: mutants in reach come to look (`kind` is a NOISE key).
func noise(pos: Vector3, kind: String) -> int:
	if mutants == null:
		return 0
	return mutants.alert(pos, float(NOISE.get(kind, 10.0)), kind in ["generator", "machine"])


func _process(delta: float) -> void:
	_flash_t = maxf(_flash_t - delta, 0.0)
	_t -= delta
	if _t <= 0.0:
		_t = TICK
		update()
	_hum_t -= delta
	if _hum_t <= 0.0:
		_hum_t = HUM_SECONDS
		hum()


## Refresh the light on the player (lamps, fires, the moon, shade).
func update() -> void:
	moon = 0.0
	if day_night and day_night.get("moon") and day_night.is_night():
		moon = clampf(float(day_night.moon.light_energy) / 0.28, 0.0, 1.0)
	shade = in_shade.is_valid() and in_shade.call() == true
	local_light = 1.0 if _flash_t > 0.0 else 0.0
	if player == null or building == null:
		return
	var p: Vector3 = player.global_position
	# Every fire pit and floodlight (a handful, rarely more than 20), four times a second.
	for key in building.keys_of(["fire_pit", "floodlight"]):
		var rec: Dictionary = building.pieces[key]
		if rec.type == "fire_pit":
			if rec.has("flame") and rec.flame.visible:
				local_light = maxf(local_light, fire_light(rec.node.global_position.distance_to(p)))
		elif rec.get("powered", false) and rec.has("light") and is_instance_valid(rec.light):
			var lamp: Vector3 = rec.light.global_position
			local_light = maxf(local_light, flood_light(p - lamp, -rec.light.global_transform.basis.z))


## Running generators and working machines hum: wandering mutants close by come to look.
func hum() -> void:
	if building == null or mutants == null:
		return
	# Every generator and machine (a few dozen at most), once a second.
	for key in building.keys_of(["generator"] + building.MACHINES.keys()):
		var rec: Dictionary = building.pieces[key]
		if rec.type == "generator":
			if rec.get("running", false):
				noise(rec.node.global_position, "generator")
		elif rec.get("working", false):
			noise(rec.node.global_position, "machine")
