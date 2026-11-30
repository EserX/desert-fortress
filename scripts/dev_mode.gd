extends RefCounted
## v2.23 developer mode: a difficulty picked at New game ("Developer") for
## practising and trying everything. A new developer game starts with every
## weapon and tool, ammo, supplies and a pile of resources, the frame backpack
## worn and no weight limit to speak of. Only in this mode are the test
## crates (every item, cash topped up) and the horde button there; the horde
## button can be pressed again while a wave is out to send more mutants.
## main.gd builds the crates and the stand (add_dev_tools); the lists and the
## kit live here.

const Items = preload("res://scripts/items.gd")
const LowPoly = preload("res://scripts/lowpoly.gd")

## Items each test crate holds (a chest's 40 slots); newer items spill into the next crate.
const TEST_SLOTS := 40
## Kilograms you can carry on top of the backpack before you can't sprint.
const EXTRA_WEIGHT := 1000.0
## The start kit's hotbar, 1 to 9 (where the slots are still free).
const HOTBAR_KIT := ["hammer", "pistol", "shotgun", "assault_rifle", "rifle", "machete", "shovel", "pickaxe", "axe"]
## The start kit's ammo, supplies and resources (weapons and tools: one of each).
const KIT := {
	"ammo_9mm": 60, "shells": 30, "ammo_762": 40, "molotov": 5, "pipe_bomb": 5,
	"cable": 50, "water_pipe": 50,
	"medkit": 5, "bandage": 10, "water": 10, "canned_food": 10,
	"wood": 40, "scrap": 40, "nails": 100, "cloth": 20, "stone": 40, "cement": 10,
	"sand": 20, "clay": 20, "log": 10, "metal_plate": 20, "brick": 30, "glass": 10,
	"rope": 10, "fuel": 10,
}


## Every item the test crates hand out, in order (blueprints are bought, not given).
static func test_items() -> Array:
	return Items.ITEMS.keys().filter(func(i): return not i.begins_with("bp_"))


## How many test crates there are (40 items each).
static func crate_count() -> int:
	return ceili(test_items().size() / float(TEST_SLOTS))


## Fills a test crate's storage with a full stack of each item on page `page`.
static func fill(storage, page: int) -> void:
	storage.load_data({})
	var all := test_items()
	for k in range(page * TEST_SLOTS, mini((page + 1) * TEST_SLOTS, all.size())):
		storage.add(all[k], int(Items.ITEMS[all[k]].stack))


## Puts on the frame backpack and fills the pockets with the start kit:
## weapons and tools first (they take the hotbar), then ammo, supplies and
## resources. Returns what did not fit ({} normally).
static func start_kit(inventory) -> Dictionary:
	inventory.set_bag(2)
	inventory.extra_weight = EXTRA_WEIGHT
	var left := {}
	for id in HOTBAR_KIT + Items.WEAPONS + Items.TOOLS:
		if inventory.count_of(id) == 0 and not KIT.has(id):
			left.merge(inventory.add_all({id: 1}))
	left.merge(inventory.add_all(KIT))
	return left


## Builds the green test crates (a white cross on the lid) in a row by the
## spawn point under `parent`. Returns the crate nodes; the first has the
## interact id "testbox", the others "testbox:N".
static func make_crates(parent: Node3D, terrain) -> Array:
	var out: Array = []
	for i in crate_count():
		var box := StaticBody3D.new()
		box.name = "TestBox" if i == 0 else "TestBox%d" % (i + 1)
		box.set_meta("interact_id", "testbox" if i == 0 else "testbox:%d" % i)
		var x := 3.0 + 1.3 * i
		box.position = Vector3(x, terrain.surface_height(x, 7.0), 7.0)
		parent.add_child(box)
		terrain.add_no_dig(box.position, 1.3)
		for b in [[Vector3(1.0, 0.7, 0.7), Vector3(0, 0.35, 0), Color(0.2, 0.55, 0.25) if i == 0 else Color(0.3, 0.6, 0.2)],
				[Vector3(0.7, 0.02, 0.15), Vector3(0, 0.71, 0), Color(0.95, 0.95, 0.9)],
				[Vector3(0.15, 0.02, 0.5), Vector3(0, 0.71, 0), Color(0.95, 0.95, 0.9)]]:
			var mi := MeshInstance3D.new()
			var m := BoxMesh.new()
			m.size = b[0]
			mi.mesh = m
			mi.position = b[1]
			mi.material_override = LowPoly.material(b[2])
			box.add_child(mi)
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.0, 0.72, 0.7)
		col.shape = shape
		col.position.y = 0.36
		box.add_child(col)
		out.append(box)
	return out
