extends Node3D
## Generators, power and fire pits. A generator with fuel runs at night (and
## during a wave), burning a fuel can every FUEL_SECONDS. Floodlights, electric
## fences and turrets get power by cable from a running generator (through
## switches that are on), or when within PLUG_RANGE of one.
## Fire pits burn down the wood put in them. Wells fill up with water.

const ChestFeed = preload("res://scripts/chest_feed.gd")
const Purifier = preload("res://scripts/purifier.gd")
const FireLook = preload("res://scripts/fire_look.gd")

const TICK := 0.25
const POWER_RANGE := 18.0    # the old wireless reach (older saves get cables for it)
const FUEL_SECONDS := 90.0   # one can runs a generator this long
const MIX_RATE := 22050.0

var building  # Building
var player: Node3D  # gates don't close on you
var day_night  # DayNight
var waves  # Waves
var oil  # Oil (v2.10.7): the seeps a pumpjack pumps from
var water  # Water: the main well a water purifier draws from (v2.8)
## func() -> Array of claimed outposts' pond centres a purifier can draw from (v2.8.1; oases.claimed_springs).
var springs := Callable()
var _t := 0.0
var _hums := {}   # generator key -> AudioStreamPlayer3D
var _hum: AudioStreamWAV
var _flicker := 0.0


## True when generators should be running: at night or while a wave is on.
func power_wanted() -> bool:
	return (day_night and day_night.is_night()) or (waves and waves.active)


func _process(delta: float) -> void:
	_flicker += delta
	for key in building.keys_of(building.MACHINES.keys()):
		var mrec: Dictionary = building.pieces[key]
		if mrec.type == "pumpjack":
			_nod(mrec, delta)
		elif mrec.get("working", false) and mrec.has("rotor"):
			mrec.rotor.rotate_object_local(Vector3.UP, delta * 14.0)
	# A few generators at most, every frame: only the running ones move.
	for key in building.keys_of(["generator"]):
		_rattle(building.pieces[key])
	for key in building.keys_of(["fire_pit"]):
		var rec: Dictionary = building.pieces[key]
		FireLook.set_burning(rec.get("fire_fx"), rec.flame.visible)  # v2.20.2 smoke and embers (cheap when unchanged)
		if rec.flame.visible:
			# Flicker the flames and their light.
			var f := 1.0 + sin(_flicker * 13.0 + rec.node.position.x) * 0.08 + sin(_flicker * 7.3) * 0.06
			rec.flame.scale = Vector3(1.0, f, 1.0)
			rec.flame.get_child(rec.flame.get_child_count() - 1).light_energy = 1.8 * f
	_t -= delta
	if _t > 0.0:
		return
	_t = TICK
	tick(TICK)


## One update: burn fuel and wood, work out what has power, close gates at night.
func tick(dt: float) -> void:
	var running: Array = []
	var running_keys: Array = []
	var want := power_wanted() or machines_have_work()
	for key in building.keys_of(["well"]):
		var w: Dictionary = building.pieces[key]
		w.water = minf(w.water + dt / building.WELL_SECONDS, building.WELL_MAX)
	for key in building.keys_of(["generator", "fire_pit"]):
		var rec: Dictionary = building.pieces.get(key, {})
		if rec.is_empty():
			continue
		match rec.type:
			"generator":
				var run: bool = want and rec.fuel > 0.0
				if run:
					rec.fuel = maxf(rec.fuel - dt / FUEL_SECONDS, 0.0)
					run = rec.fuel > 0.0
				if run:
					running.append(rec.node.global_position)
					running_keys.append(key)
				if run != rec.running:
					rec.running = run
					building.set_powered(rec, run)
					_set_hum(key, rec, run)
			"fire_pit":
				if rec.burn > 0.0:
					rec.burn = maxf(rec.burn - dt, 0.0)
				var lit: bool = rec.burn > 0.0
				if rec.flame.visible != lit:
					rec.flame.visible = lit
	var net: Dictionary = building.power_network(running_keys)
	for key in building.keys_of(["floodlight", "electric_fence", "turret", "switch"] + building.MACHINES.keys()):
		var rec: Dictionary = building.pieces[key]
		var on := net.has(key)
		if not on:
			for g in running:
				if (g as Vector3).distance_to(rec.node.global_position) <= building.PLUG_RANGE:
					on = true
					break
		if building.MACHINES.has(rec.type):
			if rec.type == "pumpjack" and oil != null:
				oil.draw(building, rec)  # v2.10.7: from the seep under it
			if rec.type == "purifier":
				Purifier.draw(building, water, rec, springs.call() if springs.is_valid() else [], key)  # tops its tank up from the main well or a spring
			building.set_powered(rec, on)
			rec.working = building.run_machine(rec, dt)
			ChestFeed.feed(building, rec)  # v2.7: into a chest next to it
		elif rec.type in ["turret", "switch"]:
			rec.powered = on and (rec.type != "switch" or rec.open)
		else:
			building.set_powered(rec, on)
	_auto_close(dt)
	for k in _hums.keys():
		if not building.pieces.has(k):
			_hums[k].queue_free()
			_hums.erase(k)


## v2.10.7: a working pumpjack nods its beam and turns its crank (one stroke
## every 2.6 s); a stopped one slows to a rest in the middle of its stroke.
func _nod(rec: Dictionary, delta: float) -> void:
	if not rec.has("rotor") or not is_instance_valid(rec.rotor):
		return
	var ph: float = rec.get("pump_phase", 0.0)
	if rec.get("working", false):
		ph = fposmod(ph + delta * TAU / 2.6, TAU)
	else:
		# Coast to the nearest rest point (beam level: phase 0 or PI).
		var rest := 0.0 if absf(angle_difference(ph, 0.0)) < PI * 0.5 else PI
		ph = rotate_toward(ph, rest, delta * 1.5) if absf(angle_difference(ph, rest)) > 0.001 else rest
	rec.pump_phase = ph
	rec.rotor.rotation.x = sin(ph) * 0.26
	if rec.has("crank") and is_instance_valid(rec.crank):
		rec.crank.rotation.x = ph


## True if a machine has something to work on (generators start up for it by day).
func machines_have_work() -> bool:
	for key in building.keys_of(building.MACHINES.keys()):
		var rec: Dictionary = building.pieces[key]
		var m: Dictionary = building.MACHINES[rec.type]
		if rec.input >= m.need and rec.output + m.make <= building.MACHINE_OUT_MAX:
			return true
	return false


## At night a gate left open closes by itself after AUTO_CLOSE seconds, once
## nobody is standing in it.
func _auto_close(dt: float) -> void:
	var night: bool = day_night != null and day_night.is_night()
	for key in building.keys_of(["doorway", "metal_door"]):
		var rec: Dictionary = building.pieces[key]
		if not rec.open:
			continue
		rec.open_t = float(rec.get("open_t", 0.0)) + dt
		if night and rec.open_t >= building.AUTO_CLOSE:
			if player and player.global_position.distance_to(rec.node.global_position) < 2.5:
				continue
			building.set_gate(key, false, true)


## A running generator shakes its tank and exhaust a little and puffs grey
## smoke from the pipe (v2.10.5; no smoke on Low quality). Only looks.
func _rattle(rec: Dictionary) -> void:
	var on: bool = rec.get("running", false)
	if not rec.has("rattle"):
		if not on:
			return
		var parts: Array = []
		for c in rec.node.get_children():
			if c is MeshInstance3D and c.get_meta("mat", "") == "rust":
				parts.append([c, c.position])   # the fuel tank
			elif c is MeshInstance3D and c.get_meta("mat", "") == "metal" and c.position.y > 0.7:
				parts.append([c, c.position])   # the exhaust pipe
		rec.rattle = parts
		var smoke := CPUParticles3D.new()
		smoke.name = "Smoke"
		smoke.position = Vector3(0.4, 1.08, 0.2)
		smoke.amount = 10
		smoke.lifetime = 1.6
		smoke.direction = Vector3.UP
		smoke.spread = 18.0
		smoke.gravity = Vector3(0.25, 0.5, 0)
		smoke.initial_velocity_min = 0.4
		smoke.initial_velocity_max = 0.8
		smoke.scale_amount_min = 0.12
		smoke.scale_amount_max = 0.22
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.5))
		curve.add_point(Vector2(1, 1.6))
		smoke.scale_amount_curve = curve
		var puff := SphereMesh.new()
		puff.radius = 0.5
		puff.height = 1.0
		puff.radial_segments = 6
		puff.rings = 3
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.35, 0.34, 0.33, 0.45)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		puff.material = mat
		smoke.mesh = puff
		smoke.emitting = false
		rec.node.add_child(smoke)
		rec.smoke = smoke
	var smoke: CPUParticles3D = rec.smoke
	var want_smoke: bool = on and Settings.quality > 0
	if smoke.emitting != want_smoke:
		smoke.emitting = want_smoke
	var seed_x: float = rec.node.position.x
	for p in rec.rattle:
		var mi: MeshInstance3D = p[0]
		var base: Vector3 = p[1]
		if on:
			mi.position = base + Vector3(sin(_flicker * 71.0 + seed_x) * 0.006, absf(sin(_flicker * 47.0 + seed_x)) * 0.01, cos(_flicker * 63.0) * 0.004)
		elif mi.position != base:
			mi.position = base


## E on a generator: pour in a fuel can from the inventory. Returns true if one went in.
func add_fuel(key: String, inventory) -> bool:
	var rec: Dictionary = building.pieces.get(key, {})
	if rec.is_empty() or rec.fuel > building.GEN_TANK - 1.0 or inventory.count_of("fuel") <= 0:
		return false
	inventory.remove("fuel", 1)
	rec.fuel += 1.0
	return true


## E on a fire pit: put in a piece of wood (lighting it if it was out).
func add_wood(key: String, inventory) -> bool:
	var rec: Dictionary = building.pieces.get(key, {})
	if rec.is_empty() or rec.burn > building.FIRE_MAX - building.FIRE_PER_WOOD or inventory.count_of("wood") <= 0:
		return false
	inventory.remove("wood", 1)
	rec.burn += building.FIRE_PER_WOOD
	rec.flame.visible = true
	return true


func _set_hum(key: String, rec: Dictionary, on: bool) -> void:
	if not _hums.has(key):
		var a := AudioStreamPlayer3D.new()
		a.stream = _hum_sound()
		a.unit_size = 4.0
		a.max_distance = 35.0
		a.volume_db = -6.0
		add_child(a)
		_hums[key] = a
	var p: AudioStreamPlayer3D = _hums[key]
	p.global_position = rec.node.global_position
	if on and not p.playing:
		p.play()
	elif not on:
		p.stop()


## A looping two-stroke putter.
func _hum_sound() -> AudioStreamWAV:
	if _hum:
		return _hum
	var length := 1.0
	var n := int(MIX_RATE * length)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var lp := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		var beat := fposmod(t * 25.0, 1.0)  # 25 firings a second
		lp += (rng.randf_range(-1, 1) - lp) * 0.2
		var s := (sin(TAU * 50.0 * t) * 0.5 + sin(TAU * 100.0 * t) * 0.25) * (0.6 + 0.4 * exp(-beat * 6.0)) + lp * 0.3 * exp(-beat * 4.0)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 16000.0))
	_hum = AudioStreamWAV.new()
	_hum.format = AudioStreamWAV.FORMAT_16_BITS
	_hum.mix_rate = int(MIX_RATE)
	_hum.data = data
	_hum.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_hum.loop_end = n
	return _hum
