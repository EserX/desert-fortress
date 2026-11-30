extends RefCounted
## v2.18: a mutant's body and how it moves. Built from low-poly boxes like
## before, but jointed (hips, knees, shoulders, elbows, a hanging jaw) and with
## a look per type: the Walker in torn clothes with a bare arm, the bony Runner
## with ribs, spine and claws, the hunched Brute with a hump and huge fists,
## the bloated Spitter with glowing sacs, the horned, spiked Behemoth.
## The boxes of each joint are baked into one vertex-coloured mesh, shared by
## every mutant of that type and colour set (4 sets), so a mutant is about 15
## draws and only its own material (for the hit flash).
## Motion is made in code: a walk that turns into a run with speed (stride,
## knee lift, bob, hip roll, shoulder twist, arms swinging against the legs),
## a Walker's limp, breathing when still, a flinch away from each hit, a white
## flash when hit, and a death fall along the blow (knees buckle, the body
## topples, arms fling, a bounce on landing).
## mutant.gd owns the behaviour and sets the "override" fields below (attack
## arms, charge, climbing, shielding) before calling pose().

const LowPoly = preload("res://scripts/lowpoly.gd")

## Per type: arm angle at rest and swing (walk, then run), elbow bend, step
## length in m (walk, run; times the body's height), hip roll, shoulder twist,
## bob in m, extra forward lean when running, the hunch, and run blend range
## (share of the type's run speed).
const GAITS := {
	"walker": {"arm": -0.25, "arm_swing": 0.14, "elbow": -0.35, "run_arm": -0.55, "run_arm_swing": 0.55, "run_elbow": 0.7,
		"step": 0.55, "run_step": 1.05, "roll": 0.05, "twist": 0.12, "bob": 0.035, "run_lean": -0.25, "hunch": -0.3, "run_from": 0.6, "run_to": 0.95},
	"runner": {"arm": -1.0, "arm_swing": 0.45, "elbow": 0.6, "run_arm": -0.75, "run_arm_swing": 1.05, "run_elbow": 1.35,
		"step": 0.6, "run_step": 1.35, "roll": 0.04, "twist": 0.2, "bob": 0.03, "run_lean": -0.35, "hunch": -0.6, "run_from": 0.55, "run_to": 0.9},
	"brute": {"arm": -1.15, "arm_swing": 0.3, "elbow": 0.2, "run_arm": -0.95, "run_arm_swing": 0.55, "run_elbow": 0.45,
		"step": 0.45, "run_step": 0.75, "roll": 0.09, "twist": 0.2, "bob": 0.05, "run_lean": -0.18, "hunch": -0.4, "run_from": 0.6, "run_to": 0.95},
	"spitter": {"arm": -1.25, "arm_swing": 0.22, "elbow": 0.35, "run_arm": -1.0, "run_arm_swing": 0.5, "run_elbow": 0.6,
		"step": 0.45, "run_step": 0.8, "roll": 0.11, "twist": 0.1, "bob": 0.03, "run_lean": -0.2, "hunch": -0.3, "run_from": 0.6, "run_to": 0.95},
	"behemoth": {"arm": -1.15, "arm_swing": 0.28, "elbow": 0.25, "run_arm": -1.0, "run_arm_swing": 0.45, "run_elbow": 0.4,
		"step": 0.42, "run_step": 0.7, "roll": 0.08, "twist": 0.18, "bob": 0.06, "run_lean": -0.15, "hunch": -0.45, "run_from": 0.6, "run_to": 0.95},
}
## Colour sets: shirt and trousers per set; skin is the type's colour shaded.
const RAGS := [Color(0.33, 0.28, 0.24), Color(0.25, 0.29, 0.35), Color(0.34, 0.33, 0.23), Color(0.4, 0.37, 0.34)]
const PANTS := [Color(0.24, 0.25, 0.28), Color(0.31, 0.26, 0.2), Color(0.2, 0.23, 0.3), Color(0.27, 0.27, 0.23)]
const SKIN_SHADE := [1.0, 0.88, 1.08, 0.95]
const BONE := Color(0.86, 0.8, 0.66)
const DARK := Color(0.16, 0.08, 0.08)
const FLASH_TIME := 0.25
const FLINCH_TIME := 0.3
const LEG := 0.92  # hip height (body space)

static var _mesh_cache := {}  # "type:set:joint" -> ArrayMesh, shared by all mutants

var type := "walker"
var gait: Dictionary
var look := 0          # colour set 0-3
var model: Node3D      # tilts as a whole (lean, stagger, death fall)
var body: Node3D       # the type's proportions
var pelvis: Node3D
var torso: Node3D
var head: Node3D
var jaw: Node3D
var hips: Array[Node3D] = []
var knees: Array[Node3D] = []
var shoulders: Array[Node3D] = []
var elbows: Array[Node3D] = []
var throat: Node3D
var mat: StandardMaterial3D   # the body (vertex colours); flashes when hit
var eye: StandardMaterial3D
var sac: StandardMaterial3D
# The gait's numbers, copied out of GAITS (read every frame).
var _g_arm := 0.0
var _g_arm_swing := 0.0
var _g_elbow := 0.0
var _g_run_arm := 0.0
var _g_run_arm_swing := 0.0
var _g_run_elbow := 0.0
var _g_step := 0.5
var _g_run_step := 1.0
var _g_roll := 0.0
var _g_twist := 0.0
var _g_bob := 0.0
var _g_run_lean := 0.0
var _g_run_from := 0.6
var _g_run_to := 0.95
var limp_leg := -1      # a Walker may drag one leg (0 or 1), -1 = none
var hunch := -0.3

# Overrides, set by mutant.gd each frame before pose().
var reach := NAN        # arm angle for attacks and shielding (NAN = walk swing)
var shield := false     # forearms up across the face (a hurt Runner backing off)
var bow := 0.0          # extra forward hunch (charge)
var paw := -1.0         # charge wind-up time: pawing the sand with one foot
var climbing := false
var glow := 0.0         # attack wind-up: jaw opens wide
var lean := 0.0         # side lean (strafing)

var flash := 0.0
var _flash_shown := false
var flinch := 0.0
var flinch_dir := Vector3.BACK  # local direction the last hit pushed it
var _shout := 0.0
var _idle := 0.0

var dying := false
var death_t := 0.0
var _death_dir := Vector3.BACK
var _buckle := 0.15     # seconds the knees give way before it topples
var _fall_time := 0.55
var _death_side := 1.0
## v2.19.3: how the ground under a corpse lies (local to the mutant): the body
## comes to rest along it instead of on a flat floor at its feet, and sinks by
## ground_drop (<= 0) when its feet stood above the sand (a slope's high side).
var ground_tilt := Quaternion.IDENTITY
var ground_drop := 0.0
var _tilt_now := Quaternion.IDENTITY
var _drop_now := 0.0


## Builds the body under parent. seed picks the colour set and small
## differences (which leg limps, which sleeve is torn), the same every time.
func build(parent: Node3D, kind: String, stats: Dictionary, seed_value: int) -> void:
	type = kind
	gait = GAITS.get(kind, GAITS.walker)
	hunch = gait.hunch
	_g_arm = gait.arm
	_g_arm_swing = gait.arm_swing
	_g_elbow = gait.elbow
	_g_run_arm = gait.run_arm
	_g_run_arm_swing = gait.run_arm_swing
	_g_run_elbow = gait.run_elbow
	_g_step = gait.step
	_g_run_step = gait.run_step
	_g_roll = gait.roll
	_g_twist = gait.twist
	_g_bob = gait.bob
	_g_run_lean = gait.run_lean
	_g_run_from = gait.run_from
	_g_run_to = gait.run_to
	var h := absi(seed_value)
	look = h % 4
	limp_leg = ((h >> 3) % 2) if kind == "walker" and (h >> 5) % 3 == 0 else -1
	_death_side = 1.0 if (h >> 7) % 2 == 0 else -1.0
	var skin: Color = (stats.skin as Color) * SKIN_SHADE[look]
	skin.a = 1.0
	mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mat.emission_enabled = true  # always on (black), so a flash never recompiles a shader
	mat.emission = Color.BLACK
	eye = StandardMaterial3D.new()
	eye.albedo_color = Color(1.0, 0.75, 0.2)
	eye.emission_enabled = true
	eye.emission = Color(1.0, 0.55, 0.1)
	eye.emission_energy_multiplier = 3.0
	if kind == "spitter":
		sac = StandardMaterial3D.new()
		sac.albedo_color = Color(0.6, 0.95, 0.2)
		sac.emission_enabled = true
		sac.emission = Color(0.45, 0.9, 0.1)
		sac.emission_energy_multiplier = 1.4
	model = Node3D.new()
	parent.add_child(model)
	body = Node3D.new()
	body.scale = stats.scale
	model.add_child(body)
	pelvis = _joint(body, Vector3(0, LEG, 0), "pelvis", skin)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var hip := _joint(pelvis, Vector3(0.12 * side, -0.02, 0), "thigh", skin)
		var knee := _joint(hip, Vector3(0, -0.45, 0), "shin", skin)
		hips.append(hip)
		knees.append(knee)
	torso = _joint(pelvis, Vector3(0, 0.04, 0), "torso", skin)
	torso.rotation.x = hunch
	if sac:
		_part(torso, "sac", sac, skin)
	var head_at := Vector3(0, 0.72, -0.08)
	if kind == "brute" or kind == "behemoth":
		head_at = Vector3(0, 0.66, -0.14)  # sunk between the shoulders
	head = _joint(torso, head_at, "head", skin)
	head.rotation = Vector3(0.25, 0, 0.18 * _death_side)  # lolling to one side
	_part(head, "eyes", eye, skin)
	jaw = _joint(head, Vector3(0, 0.04, -0.02), "jaw", skin)
	if kind == "spitter":
		throat = Node3D.new()  # swells about its own middle
		throat.position = Vector3(0, -0.04, -0.06)
		head.add_child(throat)
		_part(throat, "throat", sac, skin)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var sh := _joint(torso, Vector3(0.29 * side, 0.58, 0), "upper_arm_%d" % i, skin)
		var el := _joint(sh, Vector3(0, 0, -0.3), "forearm_%d" % i, skin)
		shoulders.append(sh)
		elbows.append(el)
	pose(0.0, 0.0, 0.0, 1.0, 1.0)


## A pivot with the joint's baked mesh on it.
func _joint(parent: Node3D, at: Vector3, part: String, skin: Color) -> Node3D:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	_part(n, part, mat, skin)
	return n


func _part(parent: Node3D, part: String, m: Material, skin: Color) -> MeshInstance3D:
	var key := "%s:%d:%s" % [type, look, part]
	var mesh: ArrayMesh = _mesh_cache.get(key)
	if mesh == null:
		mesh = _bake(_boxes(part, skin))
		_mesh_cache[key] = mesh
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	parent.add_child(mi)
	return mi


## The boxes of one part: [size, position, colour, (rotation)], in the
## joint's own space.
func _boxes(part: String, skin: Color) -> Array:
	var rags: Color = RAGS[look]
	var pants: Color = PANTS[look]
	var dark_skin := skin.darkened(0.25)
	var stain := Color(0.3, 0.14, 0.1)
	var big := type == "brute" or type == "behemoth"
	var bare_chest := type == "runner" or big
	var torn := look % 2  # the arm whose sleeve is torn off
	var b: Array = []
	match part:
		"pelvis":
			b.append([Vector3(0.38, 0.17, 0.22), Vector3(0, 0.02, 0), pants])
			if big:
				b.append([Vector3(0.44, 0.1, 0.26), Vector3(0, 0.1, 0), Color(0.25, 0.22, 0.2)])  # belt
				b.append([Vector3(0.1, 0.08, 0.04), Vector3(0, 0.1, -0.14), Color(0.55, 0.5, 0.4)])  # buckle
		"thigh":
			b.append([Vector3(0.17, 0.47, 0.19), Vector3(0, -0.23, 0), pants])
			if look == 2:
				b.append([Vector3(0.12, 0.1, 0.02), Vector3(0, -0.3, -0.1), skin])  # torn knee
		"shin":
			var shorts := type == "runner"
			b.append([Vector3(0.15, 0.43, 0.16), Vector3(0, -0.21, 0), skin if shorts else pants])
			if not shorts and look != 1:
				b.append([Vector3(0.155, 0.12, 0.165), Vector3(0, -0.38, 0), skin])  # ragged hems, bare ankles
			b.append([Vector3(0.15, 0.08, 0.27), Vector3(0, -0.43, -0.05), skin if type != "walker" or look < 2 else Color(0.2, 0.17, 0.14)])
			if type == "runner" or type == "behemoth":
				for t in 3:  # toe claws
					b.append([Vector3(0.03, 0.03, 0.07), Vector3((t - 1) * 0.045, -0.45, -0.2), BONE])
		"torso":
			var shirt := skin if bare_chest else rags
			b.append([Vector3(0.48, 0.36, 0.27), Vector3(0, 0.44, 0), shirt])  # chest
			b.append([Vector3(0.4, 0.28, 0.23), Vector3(0, 0.15, 0), shirt if type != "spitter" else skin])  # belly
			b.append([Vector3(0.12, 0.12, 0.12), Vector3(0, 0.65, -0.04), skin])  # neck
			if not bare_chest:
				b.append([Vector3(0.22, 0.13, 0.02), Vector3(0.07, 0.3, -0.14), skin])  # a tear in the shirt
				b.append([Vector3(0.18, 0.015, 0.02), Vector3(0.07, 0.31, -0.152), dark_skin])  # ribs through it
				b.append([Vector3(0.18, 0.015, 0.02), Vector3(0.07, 0.27, -0.152), dark_skin])
				if look % 2 == 1:
					b.append([Vector3(0.16, 0.18, 0.02), Vector3(-0.12, 0.45, -0.14), stain])  # old blood
				b.append([Vector3(0.5, 0.06, 0.29), Vector3(0, 0.03, 0), rags.darkened(0.2)])  # ragged hem
			match type:
				"runner":
					for r in 4:  # ribs
						b.append([Vector3(0.38, 0.02, 0.02), Vector3(0, 0.34 + r * 0.07, -0.142), dark_skin])
					for s in 4:  # spine knobs
						b.append([Vector3(0.05, 0.05, 0.05), Vector3(0, 0.2 + s * 0.13, 0.14), dark_skin])
					b.append([Vector3(0.4, 0.1, 0.25), Vector3(0, 0.0, 0), Color(0.3, 0.26, 0.22)])  # loin rag
				"brute", "behemoth":
					b.append([Vector3(0.64, 0.34, 0.38), Vector3(0, 0.56, 0.05), skin])  # hulking shoulders
					b.append([Vector3(0.4, 0.22, 0.2), Vector3(0, 0.66, 0.16), skin.lightened(0.05)])  # hump
					b.append([Vector3(0.2, 0.14, 0.04), Vector3(-0.11, 0.48, -0.15), dark_skin])  # chest slabs
					b.append([Vector3(0.2, 0.14, 0.04), Vector3(0.11, 0.48, -0.15), dark_skin])
					b.append([Vector3(0.3, 0.04, 0.04), Vector3(0.05, 0.25, -0.13), DARK])  # a scar
					if type == "behemoth":
						for i in 5:  # bone spikes down its back
							b.append([Vector3(0.07, 0.22 - i * 0.03, 0.07), Vector3(0, 0.66 - i * 0.14, 0.3 - i * 0.01), BONE, Vector3(-0.4, 0, 0)])
						for sd in [-1.0, 1.0]:  # shoulder plates
							b.append([Vector3(0.22, 0.08, 0.3), Vector3(0.3 * sd, 0.72, 0.03), BONE.darkened(0.15), Vector3(0, 0, -0.3 * sd)])
				"spitter":
					for p in 5:  # boils on its back (the big sac is its own mesh)
						b.append([Vector3(0.07, 0.07, 0.05), Vector3(-0.16 + p * 0.08, 0.2 + (p % 2) * 0.1, 0.14), Color(0.55, 0.6, 0.25)])
		"sac":
			b.append([Vector3(0.38, 0.32, 0.2), Vector3(0.05, 0.44, 0.22), Color.WHITE])  # bulging back
			b.append([Vector3(0.18, 0.2, 0.15), Vector3(-0.14, 0.2, 0.2), Color.WHITE])
			b.append([Vector3(0.34, 0.24, 0.12), Vector3(0, 0.12, -0.14), Color.WHITE])  # swollen belly
		"head":
			var skull := Vector3(0.27, 0.27, 0.27) if not big else Vector3(0.3, 0.24, 0.28)
			b.append([skull, Vector3(0, 0.15, 0), skin])
			b.append([Vector3(skull.x + 0.01, 0.05, 0.07), Vector3(0, 0.21, -0.12), dark_skin])  # brow ridge
			b.append([Vector3(0.18, 0.06, 0.03), Vector3(0, 0.06, -0.135), DARK])  # open mouth
			for sd in [-1.0, 1.0]:
				b.append([Vector3(0.03, 0.08, 0.06), Vector3(0.145 * sd, 0.14, 0.0), dark_skin])  # ears
			b.append([Vector3(0.05, 0.07, 0.06), Vector3(0, 0.12, -0.15), dark_skin])  # nose stub
			match type:
				"walker":
					if look != 3:
						b.append([Vector3(0.2, 0.05, 0.18), Vector3(0.03, 0.3, 0.03), Color(0.15, 0.13, 0.11)])  # patchy hair
						b.append([Vector3(0.08, 0.1, 0.12), Vector3(-0.1, 0.26, 0.08), Color(0.15, 0.13, 0.11)])
				"runner":
					b.append([Vector3(0.2, 0.04, 0.04), Vector3(0, 0.075, -0.145), BONE])  # upper teeth
				"behemoth":
					b.append([Vector3(0.05, 0.18, 0.05), Vector3(0.11, 0.3, 0), BONE, Vector3(0, 0, -0.35)])  # horns
					b.append([Vector3(0.05, 0.18, 0.05), Vector3(-0.11, 0.3, 0), BONE, Vector3(0, 0, 0.35)])
		"eyes":
			for sd in [-1.0, 1.0]:
				b.append([Vector3(0.06, 0.04, 0.03), Vector3(0.065 * sd, 0.16, -0.14), Color.WHITE])
		"jaw":
			b.append([Vector3(0.22, 0.07, 0.2), Vector3(0, -0.02, -0.04), skin])
			b.append([Vector3(0.16, 0.03, 0.03), Vector3(0, 0.025, -0.125), BONE if type != "walker" else Color(0.7, 0.62, 0.45)])  # lower teeth
		"throat":
			b.append([Vector3(0.22, 0.14, 0.16), Vector3.ZERO, Color.WHITE])
	if part.begins_with("upper_arm_"):
		var i := int(part.right(1))
		var thick := 0.17 if big else (0.1 if type == "runner" else 0.12)
		b.append([Vector3(thick, thick, 0.33), Vector3(0, 0, -0.15), skin])
		if not bare_chest and i != torn:
			b.append([Vector3(thick + 0.04, thick + 0.04, 0.2), Vector3(0, 0, -0.06), rags])  # sleeve
		elif not bare_chest:
			b.append([Vector3(thick + 0.035, thick + 0.035, 0.06), Vector3(0, 0, -0.02), rags.darkened(0.15)])  # torn stump of a sleeve
			b.append([Vector3(0.06, 0.08, 0.02), Vector3(0.0, 0.0, -0.18), stain])
		if big:
			b.append([Vector3(thick + 0.05, thick + 0.04, 0.16), Vector3(0, 0.02, -0.1), skin.lightened(0.04)])  # bulging muscle
	elif part.begins_with("forearm_"):
		var thick := 0.19 if big else (0.09 if type == "runner" else 0.11)
		b.append([Vector3(thick, thick, 0.3), Vector3(0, 0, -0.15), skin])
		if big:
			b.append([Vector3(0.24, 0.24, 0.26), Vector3(0, 0, -0.36), skin])  # huge fists
			b.append([Vector3(0.25, 0.06, 0.06), Vector3(0, 0.08, -0.47), dark_skin])  # knuckles
		else:
			b.append([Vector3(0.12, 0.06, 0.13), Vector3(0, -0.01, -0.35), skin])  # hand
			if type == "runner":
				for c in 3:  # long claws
					b.append([Vector3(0.022, 0.022, 0.16), Vector3((c - 1) * 0.035, -0.01, -0.48), BONE, Vector3(-0.25, 0, 0)])
			else:
				for c in 3:  # crooked fingers
					b.append([Vector3(0.025, 0.025, 0.08), Vector3((c - 1) * 0.035, -0.03, -0.44), dark_skin, Vector3(-0.5, 0, 0)])
	return b


## One mesh from a list of boxes: flat faces, vertex colours, a little
## darker underneath so the shapes read in flat light.
static func _bake(boxes: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := [
		[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
		[Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]
	for bx in boxes:
		var size: Vector3 = bx[0]
		var at: Vector3 = bx[1]
		var col: Color = bx[2]
		var basis := Basis.from_euler(bx[3]) if bx.size() > 3 else Basis.IDENTITY
		var hs := size * 0.5
		for f in faces:
			var n: Vector3 = f[0]
			var u: Vector3 = f[1]
			var v: Vector3 = f[2]
			var c := col.darkened(0.18) if n == Vector3.DOWN else col
			var center := n * hs
			var du := u * hs
			var dv := v * hs
			var corners := [center - du - dv, center - du + dv, center + du + dv, center + du - dv]
			var wn := (basis * n).normalized()
			# Two triangles, clockwise seen from outside (Godot's front faces).
			var tri := [0, 1, 2, 0, 2, 3] if u.cross(v).dot(n) > 0.0 else [0, 2, 1, 0, 3, 2]
			for k in tri:
				st.set_color(c)
				st.set_normal(wn)
				st.add_vertex(at + basis * corners[k])
	return st.commit()


## Starts a flash (hit) and a flinch away from dir (local, horizontal).
func hit(dir_local: Vector3, strength := 1.0) -> void:
	flash = FLASH_TIME
	var d := Vector3(dir_local.x, 0, dir_local.z)
	flinch_dir = d.normalized() if d.length() > 0.01 else Vector3.BACK
	flinch = clampf(maxf(flinch, strength), 0.0, 1.0)
	_shout = 1.0


## Opens the jaw for a moment (a groan, a cry).
func shout() -> void:
	_shout = 1.0


## Step rate: how fast the gait phase turns at this speed (radians per second).
func phase_rate(speed: float, run_speed: float, height: float) -> float:
	var run := run_blend(speed, run_speed)
	var step := lerpf(_g_step, _g_run_step, run) * height
	return speed / maxf(step, 0.05) * PI


func run_blend(speed: float, run_speed: float) -> float:
	return smoothstep(_g_run_from, _g_run_to, speed / maxf(run_speed, 0.1))


## Poses the body. phase: gait phase (a full turn is two steps); speed in m/s;
## walk_speed and run_speed are the type's. delta 0 poses at once (pictures).
## Runs every physics frame for each mutant that is awake (up to ~60).
func pose(delta: float, phase: float, speed: float, walk_speed: float, run_speed: float) -> void:
	_idle += delta
	var k := 1.0 if delta <= 0.0 else 1.0 - exp(-14.0 * delta)
	var amp := clampf(speed / maxf(walk_speed * 0.8, 0.1), 0.0, 1.0)
	var run := run_blend(speed, run_speed)
	var step := lerpf(_g_step, _g_run_step, run)
	var stride := asin(minf(step * 0.5 / LEG, 0.9)) * amp
	var lift := lerpf(0.55, 1.45, run) * amp
	var s := sin(phase)
	flinch = maxf(flinch - delta / FLINCH_TIME, 0.0)
	var f := flinch * flinch * (3.0 - 2.0 * flinch)
	# Legs: the swinging leg bends its knee; a limping Walker drags one.
	for i in 2:
		var ph := phase + i * PI
		var lim := 0.55 if i == limp_leg else 1.0
		var hip := sin(ph) * stride * lim
		var knee := -(0.08 + 0.12 * run) * amp - maxf(cos(ph), 0.0) * lift * lim
		if climbing:
			hip = 0.55 + sin(_idle * 7.0 + i * PI) * 0.45
			knee = -0.9 - sin(_idle * 7.0 + i * PI) * 0.4
		hips[i].rotation.x = lerpf(hips[i].rotation.x, hip, k)
		knees[i].rotation.x = lerpf(knees[i].rotation.x, knee, k)
	if paw >= 0.0:  # head down, pawing the sand with one foot
		var pk := clampf(paw / 0.25, 0.0, 1.0)
		hips[0].rotation.x = -0.35 + sin(paw * 13.0) * 0.45 * pk
		knees[0].rotation.x = -0.5 - maxf(sin(paw * 13.0 + 1.2), 0.0) * 0.6 * pk
	# Pelvis: bob (lowest with the legs apart), hip roll, a limp's dip.
	var breath := sin(_idle * 1.7) * (1.0 - amp)
	var bob := -absf(s) * _g_bob * lerpf(1.0, 2.2, run) * amp - 0.04 * run * amp
	if limp_leg >= 0:
		bob -= maxf(sin(phase + limp_leg * PI), 0.0) * 0.03 * amp
	pelvis.position.y = LEG + bob + breath * 0.006
	pelvis.rotation.z = s * _g_roll * amp + (0.04 * float(limp_leg * 2 - 1) * amp if limp_leg >= 0 else 0.0)
	pelvis.rotation.y = s * _g_twist * 0.5 * amp
	# Torso: hunch, lean into a run, twist against the hips, breathe, flinch.
	var tx := hunch + bow + _g_run_lean * run + breath * 0.025 + flinch_dir.z * 0.45 * f
	torso.rotation.x = lerpf(torso.rotation.x, tx, k) if f <= 0.0 else tx
	torso.rotation.y = -s * _g_twist * amp
	torso.rotation.z = -flinch_dir.x * 0.35 * f
	# Head: lolls and nods with the steps, snaps back on a hit.
	head.rotation.x = 0.25 + absf(s) * 0.08 * amp - run * 0.2 + flinch_dir.z * 0.5 * f + sin(_idle * 0.9) * 0.04
	head.rotation.y = s * _g_twist * 0.6 * amp
	# Jaw: hangs open, gapes on a wind-up or a groan.
	_shout = maxf(_shout - delta * 2.5, 0.0)
	jaw.rotation.x = -(0.12 + 0.5 * maxf(glow, _shout) + sin(_idle * 3.1) * 0.04)
	# Arms: swing against the legs, or take the attack's angle.
	var arm_base := lerpf(_g_arm, _g_run_arm, run)
	var arm_swing := lerpf(_g_arm_swing, _g_run_arm_swing, run) * amp
	var elbow := lerpf(_g_elbow, _g_run_elbow, run)
	var ka := k if is_nan(reach) else (1.0 if delta <= 0.0 else 1.0 - exp(-30.0 * delta))
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0
		var arm := arm_base + sin(phase + (1 - i) * PI) * arm_swing + sin(_idle * 1.3 + i) * 0.04
		var el := elbow
		if not is_nan(reach):
			arm = reach + sin(phase + i * PI) * 0.1
			el = 0.45 if reach > 0.9 else 0.05
			if shield:
				el = 1.5
		if climbing:
			arm = 2.1 + sin(_idle * 7.0 + i * PI) * 0.35
			el = 0.4
		arm += 0.6 * f
		shoulders[i].rotation.x = lerpf(shoulders[i].rotation.x, arm, ka)
		shoulders[i].rotation.y = 0.45 * f * -sd
		elbows[i].rotation.x = lerpf(elbows[i].rotation.x, el, ka)
	# The whole body: sway, side lean, staggering sideways from a hit.
	model.rotation.z = sin(phase * 0.5) * 0.04 * amp + sin(_idle * 0.6) * 0.03 + lean - flinch_dir.x * 0.12 * f
	_update_flash(delta)


func _update_flash(delta: float) -> void:
	flash = maxf(flash - delta, 0.0)
	if flash > 0.0:
		var t := flash / FLASH_TIME
		mat.albedo_color = Color.WHITE.lerp(Color(1.0, 0.55, 0.5), t)
		mat.emission = Color(1.0, 0.62, 0.52) * (0.9 * t)
		_flash_shown = true
	elif _flash_shown:
		mat.albedo_color = Color.WHITE
		mat.emission = Color.BLACK
		_flash_shown = false


## Starts the death fall: it goes over along dir (local, the way the blow
## pushed it). slow: the dawn crumble (sinks to its knees first). strength
## (0-1, v2.19.3): how hard the killing blow was; a hard one knocks it off its
## feet at once (no buckling knees) and it goes over faster.
func start_death(dir_local: Vector3, slow := false, strength := 0.0) -> void:
	dying = true
	death_t = 0.0
	var d := Vector3(dir_local.x, 0, dir_local.z)
	_death_dir = d.normalized() if d.length() > 0.01 else Vector3.BACK
	var s := 0.0 if slow else clampf(strength, 0.0, 1.0)
	_buckle = 0.55 if slow else (0.12 + 0.06 * (1.0 + _death_side)) * (1.0 - 0.75 * s)
	_fall_time = 0.9 if slow else lerpf(0.55, 0.36, s)
	ground_tilt = Quaternion.IDENTITY
	ground_drop = 0.0
	_tilt_now = Quaternion.IDENTITY
	_drop_now = 0.0
	_shout = 1.0
	reach = NAN
	paw = -1.0
	climbing = false


## Tips the model over by angle (radians) along the fall, laid onto the
## ground under it as it goes over: the further over, the more it follows the
## slope (standing, it stays upright).
func _lie(angle: float, delta: float) -> void:
	var k := clampf(delta * 10.0, 0.0, 1.0) if delta > 0.0 else 1.0
	_tilt_now = _tilt_now.slerp(ground_tilt, k)
	_drop_now = lerpf(_drop_now, ground_drop, k)
	if _tilt_now.is_equal_approx(ground_tilt):
		_tilt_now = ground_tilt
	var f := clampf(angle / 1.48, 0.0, 1.0)
	var axis := Vector3.UP.cross(_death_dir).normalized()
	model.basis = Basis(Quaternion.IDENTITY.slerp(_tilt_now, f)) * Basis(axis, angle)
	model.position.y = _drop_now * f


## How far over it is (radians) t seconds into the fall: knees give way,
## it topples faster and faster, hits the ground and bounces once.
func fall_angle(t: float) -> float:
	var tf := t - _buckle
	if tf <= 0.0:
		return 0.06 * t / _buckle
	var u := clampf(tf / _fall_time, 0.0, 1.0)
	var a := lerpf(0.06, 1.48, u * u)
	if u >= 1.0:
		var after := tf - _fall_time
		a -= 0.12 * absf(sin(after * 11.0)) * exp(-after * 7.0)
	return a


## The way it fell (local, flat).
func death_dir() -> Vector3:
	return _death_dir


## Poses the fall at its own time; runs every frame while it is dying (the
## corpse stays still once it has settled, after ~2 s, unless the ground
## under it changes: then it eases onto the new ground).
func pose_dead(delta: float) -> void:
	death_t += delta
	var t := death_t
	if t > 2.5 and delta > 0.0:
		_update_flash(delta)
		if not _tilt_now.is_equal_approx(ground_tilt) or not is_equal_approx(_drop_now, ground_drop):
			_lie(fall_angle(t), delta)
		return
	_lie(fall_angle(t), delta)
	var buckle := clampf(t / maxf(_buckle, 0.01), 0.0, 1.0)
	var landed := clampf((t - _buckle - _fall_time) / 0.25, 0.0, 1.0)
	# Knees give way, then the legs go slack as it lies there.
	var kb := sin(buckle * PI * 0.5)
	pelvis.position.y = LEG - 0.22 * kb * (1.0 - landed) - 0.05 * landed
	for i in 2:
		hips[i].rotation.x = lerpf(0.5 * kb * (1.0 if i == 0 else 0.7), 0.15 * (i * 2 - 1), landed)
		knees[i].rotation.x = lerpf(-1.1 * kb, -0.25 - 0.2 * i, landed)
	# Arms fling up and away from the fall, then flop.
	var fling := clampf((t - _buckle * 0.5) / 0.35, 0.0, 1.0) * (1.0 - landed)
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0
		shoulders[i].rotation.x = lerpf(-0.2, 1.6 + 0.3 * sd * _death_side, fling) * (1.0 - landed) + landed * (2.4 if _death_dir.z > 0.0 else 0.3 + 0.4 * i)
		shoulders[i].rotation.y = -sd * (0.5 * fling + 0.6 * landed)
		elbows[i].rotation.x = lerpf(0.2, 0.6, landed)
	torso.rotation.x = lerpf(hunch, hunch * 0.3 + 0.25 * _death_dir.z, maxf(fling, landed))
	torso.rotation.y = 0.0
	torso.rotation.z = 0.15 * _death_side * landed
	head.rotation.x = 0.25 + 0.6 * _death_dir.z * sin(clampf(t - _buckle, 0.0, 1.0) * PI) * (1.0 - landed) + 0.3 * landed
	head.rotation.z = 0.7 * _death_side * landed
	_shout = maxf(_shout - delta * 0.8, 0.4)
	jaw.rotation.x = -(0.12 + 0.5 * _shout)
	_update_flash(delta)
