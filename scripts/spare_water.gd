extends RefCounted
## v2.9.15: spare sprinklers and dew collectors for the map. A piece is spare
## when every ground square it waters is watered by another one too, so it can
## be moved (G in build mode) to a dry spot without drying any square.
##
## Two sprinklers on top of each other would each look spare on their own, but
## moving both would dry their squares. So the pieces are taken one by one (in
## key order, so the marks don't jump about) and a piece only counts as spare
## if its squares are still covered once the spare ones before it are gone:
## you can move every marked piece and keep every square watered.
## Like the build line and the hammer (v2.8.8, v2.8.9), it counts whether a
## piece covers a square, not whether it has water today.

const BuildMode = preload("res://scripts/build_mode.gd")

const TYPES := ["sprinkler", "dew_collector"]

var building  # building.gd
var _rev := -1
var _marks: Array = []


## The spare pieces as [{key, type, pos}], worked out again only when the base
## changes (building.revision).
func marks() -> Array:
	if building == null:
		return []
	if building.revision != _rev:
		_rev = building.revision
		_marks = find(building.pieces)
	return _marks


## The spare pieces among pieces (building.pieces). Loops over all pieces (a
## few hundred at most) and the 9 to 21 squares of each sprinkler or dew
## collector; run once per change to the base, while the map is open.
static func find(pieces: Dictionary) -> Array:
	var cells := {}   # key -> its squares
	var count := {}   # square -> how many pieces water it
	var keys: Array = []
	for k in pieces.keys():
		var rec: Dictionary = pieces[k]
		if not TYPES.has(rec.get("type", "")) or not is_instance_valid(rec.get("node")):
			continue
		var mine: Array = BuildMode.watered_cells(rec.type, (rec.node as Node3D).global_position)
		if mine.is_empty():
			continue
		cells[k] = mine
		keys.append(k)
		for c in mine:
			count[c] = int(count.get(c, 0)) + 1
	keys.sort_custom(func(a, b): return str(a) < str(b))
	var out: Array = []
	for k in keys:
		var spare := true
		for c in cells[k]:
			if int(count[c]) < 2:
				spare = false
				break
		if not spare:
			continue
		for c in cells[k]:
			count[c] = int(count[c]) - 1
		var rec: Dictionary = pieces[k]
		out.append({"key": k, "type": rec.type, "pos": (rec.node as Node3D).global_position})
	return out


## The map line for the spare pieces ("2 spare (yellow rings): ..."), or "".
static func count_line(spare: Array) -> String:
	if spare.is_empty():
		return ""
	if spare.size() == 1:
		return "1 spare (yellow ring): others water its squares too"
	return "%d spare (yellow rings): others water their squares too" % spare.size()


## v2.9.17: the compass guide's targets for the spare pieces ({"pos", "label"},
## as base_status's targets): "Sprinkler (spare: G in build mode moves it)".
static func targets(spare: Array) -> Array:
	var out: Array = []
	for m in spare:
		var name := "Dew collector" if m.get("type", "") == "dew_collector" else "Sprinkler"
		out.append({"pos": m.pos, "label": "%s (spare: G in build mode moves it)" % name})
	return out


## v2.9.17: K on the map (or on a J page with nothing to fix) turns on the
## compass guide to the spare pieces, nearest first; picking each one up (G in
## build mode) moves the guide on. K again while it runs turns it off.
## Returns "on", "off" or "none" (nothing spare: no guide).
static func toggle_guide(hud, building) -> String:
	if hud == null or building == null:
		return "none"
	if hud.guide_is_on() and hud.guide_kind == "spare":
		hud.stop_guide()
		return "off"
	var finder = load("res://scripts/spare_water.gd").new()  # its own cache, kept by the guide's source
	finder.building = building
	var source := func() -> Array:
		if not is_instance_valid(building):
			return []
		return targets(finder.marks())
	return "on" if hud.start_guide(source, true, "spare") else "none"
