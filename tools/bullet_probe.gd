extends SceneTree
## Measures whether shots get through pieces they should stop (v2.19.2).
## Run with:
##   godot --headless --path . -s tools/bullet_probe.gd --fixed-fps 60
## For each wall-like piece: a walker stands 2.5 m behind it and you shoot at
## its chest from in front, from 3 m away down to pressed against the wall,
## straight on and at a slant, with the pistol, shotgun and rifle. Any shot
## that hurts the walker went through. A walker with nothing in front of it
## is the control (every shot should hit). Each shot that hit is listed.
## v2.19.2 result: none went through a solid piece. Shots over a half wall or
## sandbags, through a fence, and the steepest slant from 3 m (which passes
## round the end of the 2 m wall) hit, as they should. Guns, turrets and acid
## cast a ray along their whole flight each frame, so nothing skips a piece.

var main: Node
var frame := 0
var setups: Array = []   # [{"type", "c", "n", "side", "m"}]
const TYPES := ["", "wall", "doorway", "metal_door", "half_wall", "slit_wall", "window", "sandbags", "brick_wall", "glass_window", "electric_fence"]


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _aim(p, at: Vector3) -> void:
	var eye: Vector3 = p.camera.global_position
	var d := at - eye
	p.rotation.y = atan2(-d.x, -d.z)
	p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


## Every piece in its own spot, each with a walker behind it.
func _build() -> void:
	var b = main.building
	b.load_data([])
	main.mutants.clear()
	var i := 0
	for type in TYPES:
		var slot := {"kind": "edge", "cx": 2 + i * 4, "cz": 10, "dir": 0, "level": 0}
		i += 1
		var c := Vector3(slot.cx * 2.0 + 1.0, 0, 20.0)
		var n := Vector3(0, 0, 1)
		if type != "":
			var key: String = b.place(type, slot, b.evaluate(type, slot).get("y", 0.0))
			if key == "":
				print("%s: could not place" % type)
				continue
			var wn: Node3D = b.pieces[key].node
			c = wn.global_position
			n = wn.global_transform.basis.z.normalized()
		var m = main.mutants.spawn("walker", c + n * 2.5, 1.0e9)  # never dies
		m.set_physics_process(false)
		setups.append({"type": type if type != "" else "(nothing)", "c": c, "n": n, "side": Vector3(n.z, 0, -n.x), "m": m})


func _shoot() -> void:
	var g = main.guns
	var p = main.player
	var t = main.terrain
	g.ads_amount = 1.0
	g.bloom = 0.0
	for s in setups:
		var m = s.m
		var through := 0
		var shots := 0
		for gun in ["pistol", "shotgun", "rifle"]:
			for dist in [3.0, 1.0, 0.6, 0.52, 0.5]:
				for slant in [0.0, 0.5, 0.9]:
					var pos: Vector3 = s.c - s.n * dist - s.side * slant * dist
					p.global_position = Vector3(pos.x, t.surface_height(pos.x, pos.z), pos.z)
					p.velocity = Vector3.ZERO
					p.head.position.y = p.EYE_HEIGHT
					p.camera.position = Vector3.ZERO
					var hp: float = m.health
					_aim(p, m.global_position + Vector3(0, 1.0, 0))
					var r: Dictionary = g.shoot_ray(g.GUNS[gun])
					shots += 1
					if m.health < hp or r.get("node") == m:
						through += 1
						if s.type != "(nothing)":
							print("  through %s: %s from %.2f m, slant %.1f, eye %s" % [s.type, gun, dist, slant, p.camera.global_position])
		print("%-14s %2d of %d shots got through" % [s.type, through, shots])


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 30:
		_build()
	if frame == 36:  # the walkers are in the physics world by now
		_shoot()
		return true
	return false
