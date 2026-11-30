extends Node3D
## Scatters desert props: rocks, cacti, dry shrubs, rusted car wrecks and
## ruined concrete walls. Wrecks and ruins are the future scavenging spots.

const LowPoly = preload("res://scripts/lowpoly.gd")
const Terrain = preload("res://scripts/terrain.gd")
const NatureLook = preload("res://scripts/nature_look.gd")

var rng := RandomNumberGenerator.new()
var terrain: Terrain

# Shared meshes/materials (built once).
var rock_mesh: Mesh
var trunk_mesh: Mesh
var arm_mesh: Mesh
var rock_mats: Array[StandardMaterial3D] = []
var cactus_mat: StandardMaterial3D
var rust_mats: Array[StandardMaterial3D] = []
var concrete_mat: StandardMaterial3D
var wood_mat: StandardMaterial3D
var cloth_mat: StandardMaterial3D
var crate_lid_mat: StandardMaterial3D
## v2.16.2: rocks, cacti, shrubs, stones and trees wear these patterned materials.
var look := NatureLook.new()
var rock_looks: Array[ShaderMaterial] = []

## Spots other systems may want later (loot, mutant spawns...).
var wreck_positions: Array[Vector3] = []
var ruin_positions: Array[Vector3] = []
## Rocks a pickaxe can break: {"node": StaticBody3D, "hits": pickaxe hits it takes}.
## The index is the rock's id (stable for a seed).
var rocks: Array = []
## Searchable containers: {"id", "kind", "lid"}. Ids are stable for a seed.
var containers: Array = []
## Separate random stream for loot crates so adding them didn't move the rest of the world.
var crate_rng := RandomNumberGenerator.new()
## Trees and loose stones (v1.11) have their own stream too, so older saves'
## rock and container ids stay the same.
var nature_rng := RandomNumberGenerator.new()
## Trees an axe can fell: {"node", "hits", "logs", "kind"}; the index is the id.
var trees: Array = []
## Loose stones to pick up with E: {"pos", "area"}; the index is the id.
var pebbles: Array = []
var pebble_mm: MultiMesh
var _pebble_xf: Array = []

## Physics layer used by interaction areas (not collided with, only ray-cast).
const INTERACT_LAYER := 2
## The starter crates by the flag (one searchable stack of three).
const STARTER_ID := "base_crates"


func populate(terrain_node: Terrain, seed_value: int) -> void:
	terrain = terrain_node
	rng.seed = seed_value * 7 + 3
	crate_rng.seed = seed_value * 13 + 5
	var settings := get_node_or_null("/root/Settings")
	if settings:
		look.set_quality(int(settings.quality))
		if not settings.changed.is_connected(_on_settings_changed):
			settings.changed.connect(_on_settings_changed)
	_build_shared()
	_place_base_marker()
	for i in 260:
		_place_rock()
	for i in 140:
		_place_cactus()
	_place_shrubs(500)
	for i in 14:
		_place_wreck()
	for i in 9:
		_place_ruin()
	nature_rng.seed = seed_value * 17 + 11
	_place_trees()
	_place_pebbles(150)


func _build_shared() -> void:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 7
	sphere.rings = 4
	rock_mesh = LowPoly.flat(sphere)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.22
	trunk.bottom_radius = 0.3
	trunk.height = 3.0
	trunk.radial_segments = 6
	trunk.rings = 1
	trunk_mesh = LowPoly.flat(trunk)
	var arm := CylinderMesh.new()
	arm.top_radius = 0.15
	arm.bottom_radius = 0.18
	arm.height = 1.2
	arm.radial_segments = 6
	arm.rings = 1
	arm_mesh = LowPoly.flat(arm)
	for c in [Color(0.52, 0.40, 0.31), Color(0.60, 0.47, 0.36), Color(0.45, 0.33, 0.26)]:
		rock_mats.append(LowPoly.material(c))
		rock_looks.append(look.material(NatureLook.Kind.ROCK, c))
	cactus_mat = LowPoly.material(Color(0.36, 0.52, 0.27))
	for c in [Color(0.48, 0.24, 0.12), Color(0.38, 0.22, 0.14), Color(0.55, 0.33, 0.18)]:
		rust_mats.append(LowPoly.material(c, 0.8))
	concrete_mat = LowPoly.material(Color(0.60, 0.56, 0.50))
	wood_mat = LowPoly.material(Color(0.45, 0.31, 0.19))
	cloth_mat = LowPoly.material(Color(0.75, 0.18, 0.12))
	crate_lid_mat = LowPoly.material(Color(0.36, 0.25, 0.15))


## v2.16.2: the patterns on rocks and plants are off on Low.
func _on_settings_changed() -> void:
	look.set_quality(int(get_node("/root/Settings").quality))


## Random point on the dunes, outside the base clearing and inside the mountains.
func _random_spot(min_r := 40.0, max_r := 210.0) -> Vector3:
	var ang := rng.randf() * TAU
	var r := sqrt(rng.randf_range(min_r * min_r, max_r * max_r))  # even spread
	var x := cos(ang) * r
	var z := sin(ang) * r
	return Vector3(x, terrain.surface_height(x, z), z)


func _body_at(pos: Vector3, yaw: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	add_child(body)
	return body


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _box_collider(parent: Node3D, size: Vector3, pos := Vector3.ZERO, rot := Vector3.ZERO) -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = pos
	col.rotation = rot
	parent.add_child(col)


func _place_rock() -> void:
	var p := _random_spot()
	var s := rng.randf_range(0.5, 2.6)
	if rng.randf() < 0.08:
		s *= 2.2  # the odd boulder
	var scl := Vector3(s * rng.randf_range(0.8, 1.4), s * rng.randf_range(0.5, 0.9), s * rng.randf_range(0.8, 1.4))
	var body := _body_at(p - Vector3(0, s * 0.25, 0), rng.randf() * TAU)
	_mesh(body, rock_mesh, rock_looks[rng.randi() % rock_looks.size()], Vector3.ZERO, scl,
		Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)))
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = min(scl.x, scl.y, scl.z) * 0.5
	col.shape = shape
	body.add_child(col)
	body.set_meta("rock_id", rocks.size())
	rocks.append({"node": body, "hits": clampi(int(ceil(s * 1.5)), 1, 12)})


## Hides a broken rock (or brings it back): no mesh, no collision.
func set_rock_broken(id: int, broken: bool) -> void:
	if id < 0 or id >= rocks.size():
		return
	var body: StaticBody3D = rocks[id].node
	body.visible = not broken
	body.collision_layer = 0 if broken else 1


func _place_cactus() -> void:
	var p := _random_spot(35.0, 205.0)
	var s := rng.randf_range(0.7, 1.4)
	var body := _body_at(p - Vector3(0, 0.1, 0), rng.randf() * TAU)
	body.set_meta("surface", "plant")  # v2.20.1: what a hit throws up (effects.gd)
	body.scale = Vector3.ONE * s
	var cmat := look.material(NatureLook.Kind.CACTUS, cactus_mat.albedo_color)
	_mesh(body, trunk_mesh, cmat, Vector3(0, 1.5, 0))
	var arms := rng.randi_range(0, 2)
	for i in arms:
		var side := -1.0 if i == 0 else 1.0
		var y := rng.randf_range(1.1, 1.9)
		# horizontal stub then vertical arm
		_mesh(body, arm_mesh, cmat, Vector3(side * 0.45, y, 0), Vector3(1, 0.55, 1), Vector3(0, 0, PI / 2))
		_mesh(body, arm_mesh, cmat, Vector3(side * 0.78, y + 0.5, 0))
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 3.0
	col.shape = shape
	col.position.y = 1.5
	body.add_child(col)


func _place_shrubs(count: int) -> void:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 5
	sphere.rings = 3
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = LowPoly.flat(sphere)
	mm.instance_count = count
	for i in count:
		var p := _random_spot(32.0, 215.0)
		var s := rng.randf_range(0.25, 0.7)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.6, s * 1.3))
		mm.set_instance_transform(i, Transform3D(b, p + Vector3(0, s * 0.1, 0)))
		var t := rng.randf()
		mm.set_instance_color(i, NatureLook.shrub_color(p, t))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Shrubs"
	mmi.multimesh = mm
	mmi.material_override = look.material(NatureLook.Kind.SHRUB, Color.WHITE, 0, true)
	add_child(mmi)


func _place_wreck() -> void:
	var p := _random_spot(55.0, 200.0)
	wreck_positions.append(p)
	var yaw := rng.randf() * TAU
	# Follow the slope of the dune: sample ground at the bumpers and the sides.
	var fwd := Vector3(cos(yaw), 0, -sin(yaw))  # local +X after yaw
	var side := Vector3(sin(yaw), 0, cos(yaw))  # local +Z after yaw
	var hf := terrain.surface_height(p.x + fwd.x * 2.0, p.z + fwd.z * 2.0)
	var hb := terrain.surface_height(p.x - fwd.x * 2.0, p.z - fwd.z * 2.0)
	var hl := terrain.surface_height(p.x + side.x, p.z + side.z)
	var hr := terrain.surface_height(p.x - side.x, p.z - side.z)
	var body := _body_at(Vector3(p.x, (hf + hb + hl + hr) * 0.25 - 0.12, p.z), yaw)
	body.set_meta("surface", "metal")
	body.rotation.z = atan2(hf - hb, 4.0) + rng.randf_range(-0.04, 0.04)
	body.rotation.x = -atan2(hl - hr, 2.0) + rng.randf_range(-0.04, 0.04)

	var box := BoxMesh.new()
	var paint := rust_mats[rng.randi() % rust_mats.size()]
	var dark := LowPoly.material(Color(0.10, 0.09, 0.09), 0.6)
	var rust := LowPoly.material(Color(0.35, 0.17, 0.08))
	# Body, cabin with a dark window band, bumpers.
	_mesh(body, box, paint, Vector3(0, 0.78, 0), Vector3(4.4, 0.62, 1.9))
	_mesh(body, box, paint, Vector3(-0.35, 1.42, 0), Vector3(2.1, 0.7, 1.75))
	_mesh(body, box, dark, Vector3(-0.35, 1.45, 0), Vector3(2.16, 0.42, 1.8))
	_mesh(body, box, dark, Vector3(2.22, 0.62, 0), Vector3(0.12, 0.22, 1.95))
	_mesh(body, box, dark, Vector3(-2.22, 0.62, 0), Vector3(0.12, 0.22, 1.95))
	# Rust patches.
	for i in rng.randi_range(2, 4):
		var sz := Vector3(rng.randf_range(0.4, 1.0), 0.05, rng.randf_range(0.3, 0.8))
		_mesh(body, box, rust, Vector3(rng.randf_range(-1.8, 1.8), 1.1, rng.randf_range(-0.6, 0.6)), sz)
	# Wheels, one missing.
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.42
	wheel.bottom_radius = 0.42
	wheel.height = 0.32
	wheel.radial_segments = 8
	wheel.rings = 1
	var wheel_mesh := LowPoly.flat(wheel)
	var spots := [Vector3(1.4, 0.42, 0.92), Vector3(-1.4, 0.42, 0.92), Vector3(1.4, 0.42, -0.92), Vector3(-1.4, 0.42, -0.92)]
	spots.remove_at(rng.randi() % spots.size())
	for w in spots:
		_mesh(body, wheel_mesh, dark, w, Vector3.ONE, Vector3(PI / 2, 0, 0))
	_box_collider(body, Vector3(4.4, 1.0, 1.9), Vector3(0, 0.6, 0))
	_box_collider(body, Vector3(2.1, 0.7, 1.75), Vector3(-0.35, 1.42, 0))
	# Searchable spots: the glovebox (through the doors) and the trunk at the back.
	var w := wreck_positions.size() - 1
	_interact_area(body, "w%d_glovebox" % w, "glovebox", Vector3(1.3, 0.9, 2.3), Vector3(0.1, 1.35, 0))
	_interact_area(body, "w%d_trunk" % w, "trunk", Vector3(0.9, 0.7, 2.1), Vector3(-1.85, 0.95, 0))


func _place_ruin() -> void:
	var p := _random_spot(60.0, 195.0)
	ruin_positions.append(p)
	var body := _body_at(p, rng.randf() * TAU)
	body.set_meta("surface", "concrete")
	var box := BoxMesh.new()
	# An L-shaped broken wall made of uneven blocks. Each block is planted on
	# the ground under it (and extends 0.6 m into the sand) so none float.
	var segments := rng.randi_range(4, 7)
	for i in segments:
		var h := rng.randf_range(0.8, 3.6)
		var along_x := i < segments / 2 + 1
		var offset := i if along_x else i - segments / 2
		var local := Vector3(offset * 2.0, 0, 0) if along_x else Vector3(0, 0, offset * 2.0)
		var size := Vector3(2.0, h + 0.6, 0.45) if along_x else Vector3(0.45, h + 0.6, 2.0)
		var world := body.transform * local
		var ground := terrain.ground_under(world.x, world.z, 1.0) - p.y
		var pos := Vector3(local.x, ground + h * 0.5 - 0.3, local.z)
		var tilt := Vector3(rng.randf_range(-0.04, 0.04), 0, rng.randf_range(-0.04, 0.04))
		_mesh(body, box, concrete_mat, pos, size, tilt)
		_box_collider(body, size, pos, tilt)
	# Some rubble.
	for i in rng.randi_range(3, 6):
		var s := rng.randf_range(0.3, 0.7)
		var local := Vector3(rng.randf_range(-1, 5), 0, rng.randf_range(-1, 5))
		var world := body.transform * local
		local.y = terrain.surface_height(world.x, world.z) - p.y + s * 0.15
		_mesh(body, box, concrete_mat, local, Vector3(s, s * 0.6, s), Vector3(rng.randf(), rng.randf(), rng.randf()))
	# Supply crates sheltered in the corner of the wall.
	var r := ruin_positions.size() - 1
	for i in crate_rng.randi_range(1, 2):
		var local := Vector3(crate_rng.randf_range(1.0, 3.2), 0, crate_rng.randf_range(0.9, 1.6) + i * 1.3)
		var world := body.transform * local
		_place_crate("r%d_crate%d" % [r, i], world, body.rotation.y + crate_rng.randf_range(-0.4, 0.4))


## A wooden crate with a lid that can be searched.
func _place_crate(id: String, pos: Vector3, yaw: float) -> void:
	var cb := _body_at(Vector3(pos.x, terrain.ground_under(pos.x, pos.z, 0.5) + 0.3, pos.z), yaw)
	cb.set_meta("surface", "wood")
	var box := BoxMesh.new()
	_mesh(cb, box, wood_mat, Vector3.ZERO, Vector3(0.8, 0.6, 0.6))
	var lid := _mesh(cb, box, crate_lid_mat, Vector3(0, 0.33, 0), Vector3(0.86, 0.07, 0.66))
	_box_collider(cb, Vector3(0.8, 0.6, 0.6))
	_interact_area(cb, id, "crate", Vector3(0.95, 0.8, 0.75), Vector3(0, 0.05, 0), lid)


## An invisible box the interaction ray can hit.
func _interact_area(parent: Node3D, id: String, kind: String, size: Vector3, pos: Vector3, lid: Node3D = null) -> void:
	var area := Area3D.new()
	area.collision_layer = 1 << (INTERACT_LAYER - 1)
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = false
	area.position = pos
	area.set_meta("interact_id", id)
	_box_collider(area, size)
	parent.add_child(area)
	containers.append({"id": id, "kind": kind, "lid": lid})


## A flag pole and a few crates marking where the fortress will be built.
func _place_base_marker() -> void:
	var y: float = terrain.surface_height(0, 0)
	var body := _body_at(Vector3(0, y, 0), 0.0)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.06
	pole.bottom_radius = 0.08
	pole.height = 6.0
	pole.radial_segments = 6
	_mesh(body, LowPoly.flat(pole), wood_mat, Vector3(0, 3, 0))
	var flag := BoxMesh.new()
	_mesh(body, flag, cloth_mat, Vector3(0.7, 5.4, 0), Vector3(1.4, 0.8, 0.04))
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.1
	shape.height = 6.0
	col.shape = shape
	col.position.y = 3
	body.add_child(col)
	# v2.10.1: the three crates by the flag are the starter crates: searched once
	# with E for a small kit (see Items "starter"); they never refill.
	var crate := BoxMesh.new()
	var lid: MeshInstance3D = null
	for c in [Vector3(2.5, 0.4, 1.5), Vector3(3.3, 0.4, 1.4), Vector3(2.9, 1.2, 1.5)]:
		var cb := _body_at(Vector3(c.x, y + c.y, c.z), rng.randf_range(-0.3, 0.3))
		_mesh(cb, crate, wood_mat, Vector3.ZERO, Vector3(0.8, 0.8, 0.8))
		_box_collider(cb, Vector3(0.8, 0.8, 0.8))
		if c.y > 1.0:
			lid = _mesh(cb, crate, crate_lid_mat, Vector3(0, 0.43, 0), Vector3(0.86, 0.07, 0.86))
	var stack := _body_at(Vector3(2.9, y, 1.45), 0.0)
	stack.name = "StarterCrates"
	_interact_area(stack, STARTER_ID, "starter", Vector3(2.2, 1.8, 1.3), Vector3(0, 0.85, 0), lid)


# --- Trees and loose stones (v1.11) -------------------------------------------

## Groves of date palms and dry acacias round old water holes, and lone trees.
func _place_trees() -> void:
	var palm_trunk := CylinderMesh.new()
	palm_trunk.top_radius = 0.14
	palm_trunk.bottom_radius = 0.22
	palm_trunk.height = 1.0
	palm_trunk.radial_segments = 6
	palm_trunk.rings = 1
	var trunk_m := LowPoly.flat(palm_trunk)
	var frond := BoxMesh.new()
	frond.size = Vector3(0.5, 0.05, 2.4)
	var canopy := SphereMesh.new()
	canopy.radial_segments = 7
	canopy.rings = 3
	var canopy_m := LowPoly.flat(canopy)
	var bark_c := Color(0.42, 0.31, 0.2)
	var bark_dry_c := Color(0.5, 0.42, 0.32)
	var leaf_c := Color(0.32, 0.47, 0.2)
	var leaf_dry_c := Color(0.45, 0.48, 0.24)
	var spots: Array = []
	for g in 7:
		var c := _nature_spot(62.0, 195.0)  # clear of the biggest build zone
		for i in nature_rng.randi_range(7, 13):
			var a := nature_rng.randf() * TAU
			var r := nature_rng.randf_range(1.5, 13.0)
			spots.append([Vector3(c.x + cos(a) * r, 0, c.z + sin(a) * r), "palm" if nature_rng.randf() < 0.65 else "acacia"])
	for i in 30:
		spots.append([_nature_spot(46.0, 205.0), "acacia" if nature_rng.randf() < 0.7 else "palm"])
	for sp in spots:
		var p: Vector3 = sp[0]
		p.y = terrain.surface_height(p.x, p.z) - 0.15
		var s := nature_rng.randf_range(0.8, 1.3)
		var body := _body_at(p, nature_rng.randf() * TAU)
		body.scale = Vector3.ONE * s
		var v := NatureLook.variant_at(p)  # v2.16.2: each tree its own colour set
		var bark := look.material(NatureLook.Kind.BARK, bark_c, v)
		var bark_dry := look.acacia_bark(bark_dry_c, v)
		var leaf := look.material(NatureLook.Kind.LEAF, leaf_c, v)
		var leaf_dry := look.material(NatureLook.Kind.CANOPY, leaf_dry_c, v)
		var h: float
		if sp[1] == "palm":
			h = nature_rng.randf_range(4.0, 6.0)
			var lean := nature_rng.randf_range(-0.12, 0.12)
			_mesh(body, trunk_m, bark, Vector3(0, h * 0.5, 0), Vector3(1, h, 1), Vector3(lean, 0, 0))
			var top := Vector3(0, h * 0.5, 0) + Basis(Vector3.RIGHT, lean) * Vector3(0, h * 0.5, 0)
			for f in 7:
				var yaw := f * TAU / 7.0 + nature_rng.randf_range(-0.2, 0.2)
				var fb := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.35)
				var mi := _mesh(body, frond, leaf, top + fb * Vector3(0, 0, -1.1))
				mi.basis = fb
		else:
			h = nature_rng.randf_range(2.6, 3.6)
			_mesh(body, trunk_m, bark_dry, Vector3(0, h * 0.5, 0), Vector3(1.2, h, 1.2))
			for b in 3:
				var yaw := b * TAU / 3.0 + nature_rng.randf_range(-0.4, 0.4)
				var bb := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.7)
				var mi := _mesh(body, trunk_m, bark_dry, Vector3(0, h * 0.8, 0) + bb * Vector3(0, 0.6, 0), Vector3(0.6, 1.3, 0.6))
				mi.basis = bb.scaled(Vector3(0.6, 1.3, 0.6))
			_mesh(body, canopy_m, leaf_dry, Vector3(0, h + 0.5, 0), Vector3(4.0, 0.9, 3.6))
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.28
		shape.height = h
		col.shape = shape
		col.position.y = h * 0.5
		body.add_child(col)
		body.set_meta("tree_id", trees.size())
		trees.append({"node": body, "hits": clampi(int(round(h * s * 1.2)), 3, 9), "logs": clampi(int(round(h * s * 0.6)), 2, 5), "kind": sp[1]})


func _nature_spot(min_r: float, max_r: float) -> Vector3:
	var ang := nature_rng.randf() * TAU
	var r := sqrt(nature_rng.randf_range(min_r * min_r, max_r * max_r))
	return Vector3(cos(ang) * r, 0, sin(ang) * r)


## Hides a felled tree (or brings it back).
func set_tree_felled(id: int, felled: bool) -> void:
	if id < 0 or id >= trees.size():
		return
	var body: StaticBody3D = trees[id].node
	body.visible = not felled
	body.collision_layer = 0 if felled else 1
	body.rotation.x = 0.0
	body.rotation.z = 0.0


## Loose stones on the sand, by rocks and some near the base: E picks one up.
func _place_pebbles(count: int) -> void:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 5
	sphere.rings = 3
	pebble_mm = MultiMesh.new()
	pebble_mm.transform_format = MultiMesh.TRANSFORM_3D
	pebble_mm.use_colors = true
	pebble_mm.mesh = LowPoly.flat(sphere)
	pebble_mm.instance_count = count
	for i in count:
		var p: Vector3
		if i < 24:
			p = _nature_spot(14.0, 40.0)  # a few within easy reach of the base
		else:
			var rock: Node3D = rocks[nature_rng.randi() % rocks.size()].node
			var a := nature_rng.randf() * TAU
			p = rock.position + Vector3(cos(a), 0, sin(a)) * nature_rng.randf_range(1.5, 4.0)
		p.y = terrain.surface_height(p.x, p.z) + 0.06
		var s := nature_rng.randf_range(0.22, 0.34)
		var xf := Transform3D(Basis(Vector3.UP, nature_rng.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.7, s)), p)
		pebble_mm.set_instance_transform(i, xf)
		pebble_mm.set_instance_color(i, NatureLook.pebble_color(p))
		_pebble_xf.append(xf)
		var area := Area3D.new()
		area.collision_layer = 1 << (INTERACT_LAYER - 1)
		area.collision_mask = 0
		area.monitoring = false
		area.monitorable = false
		area.position = p
		area.set_meta("interact_id", "pebble:%d" % i)
		_box_collider(area, Vector3(0.6, 0.5, 0.6))
		add_child(area)
		pebbles.append({"pos": p, "area": area})
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Pebbles"
	mmi.multimesh = pebble_mm
	mmi.material_override = look.material(NatureLook.Kind.PEBBLE, Color.WHITE, 0, true)
	add_child(mmi)


## Hides a picked-up stone (or puts it back).
func set_pebble_taken(id: int, taken: bool) -> void:
	if id < 0 or id >= pebbles.size():
		return
	var xf: Transform3D = _pebble_xf[id]
	pebble_mm.set_instance_transform(id, Transform3D(Basis().scaled(Vector3.ZERO), xf.origin) if taken else xf)
	pebbles[id].area.collision_layer = 0 if taken else 1 << (INTERACT_LAYER - 1)
