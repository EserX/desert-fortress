extends RefCounted
## v2.9: the base status page (J). One line for every machine, furnace and
## generator you have built (and since v2.9.2 every turret and floodlight, with
## electric fences grouped into one line per state): where it stands and whether it is working, and if
## not, why ("no logs loaded", "its generator is out of fuel", "a switch on its
## cable is off", "full: the chest next to it is full too"...). The reasons use
## the same rules the machines run on (building.gd, power.gd, furnace.gd,
## purifier.gd, chest_feed.gd), so the page can't say something the game doesn't do.
## base_status_ui.gd draws the lines; this script only works them out.

const Items = preload("res://scripts/items.gd")
const Furnace = preload("res://scripts/furnace.gd")
const Purifier = preload("res://scripts/purifier.gd")
const ChestFeed = preload("res://scripts/chest_feed.gd")
const Water = preload("res://scripts/water.gd")

## States, worst first (the page lists problems at the top).
const STUCK := "stuck"      # can't work until you do something
const IDLE := "idle"        # nothing to do, nothing wrong (an empty furnace, a generator standing by)
const RUNNING := "running"
const ORDER := [STUCK, IDLE, RUNNING]
const LOW_FUEL_ISSUE := "low on fuel"  # v2.9.19: the ignore mark of an amber (low) generator

const DEFENCES := ["turret", "floodlight", "electric_fence"]
const LOW_AMMO := 40        # a turret with fewer rounds than this is flagged (about 9 s of firing)
const TOP_UP_REACH := 60.0  # v2.9.5: the page's top-up (L) loads turrets this close to you
const LOW_FUEL := 3.0       # v2.9.6: cans the top-up gives every generator first (a 4-minute night burns about 3)

const SHORT_DIRS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const COMPASS := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]


## Every entry: {"key", "name", "where", "state", "text", "spots", "outpost"}, problems first, then
## by distance from the base. "spots" holds where each piece of the line stands
## (one for most, every piece for a fence line), for the map's marks (v2.9.3).
## v2.9.18: "outpost" is the index of the claimed outpost it stands at (-1 at
## the base); those also get "near" (where it stands from the outpost's post)
## and "post_dist", for the page's outpost headings (sections()).
## v2.9.19: "issue" is the short name of its problem ("" for none, issue_key())
## and "ignored" whether you told the guide to skip that problem (N): ignored
## lines come after the stuck ones and the map, guides and dusk warning skip them.
## Runs only while the page or the map is open (four times a
## second), over the machines, furnaces, generators and defences (a few hundred
## at most, most of them fence pieces) plus a few walks of the cables.
static func entries(building, water = null, oases = null) -> Array:
	var out: Array = []
	if building == null:
		return out
	var power := power_reach(building)
	var springs: Array = oases.claimed_springs() if oases != null else []
	var fences := {}  # outpost + state + text -> one grouped entry
	for key in building.keys_of(building.MACHINES.keys() + ["furnace", "generator"] + DEFENCES):
		var rec: Dictionary = building.pieces.get(key, {})
		if rec.is_empty() or not is_instance_valid(rec.get("node")):
			continue
		var st: Array
		match rec.type:
			"furnace":
				st = furnace_state(building, rec)
			"generator":
				st = generator_state(building, rec)
			"turret":
				st = turret_state(building, rec, key, power)
			"floodlight", "electric_fence":
				st = powered_state(rec, key, power)
			_:
				st = machine_state(building, water, rec, key, power, springs)
		var pos: Vector3 = rec.node.global_position
		var dist := Vector2(pos.x, pos.z).length()
		var op := outpost_of(pos, oases)
		var post_dist := 0.0
		if op >= 0:
			var post: Vector3 = oases.list[op].post_pos
			post_dist = Vector2(pos.x, pos.z).distance_to(Vector2(post.x, post.z))
		if rec.type == "electric_fence":
			# A fence is many short pieces: one line per state (and per outpost), placed at the nearest piece.
			var f_issue := issue_key(st[1]) if st[0] == STUCK else ""
			var f_ign := f_issue != "" and str(rec.get("ignore", "")) == f_issue
			var gid: String = str(op) + "|" + st[0] + "|" + st[1] + ("|i" if f_ign else "")
			if not fences.has(gid):
				fences[gid] = {"key": key, "type": "electric_fence", "keys": [], "spots": [], "name": "", "where": "", "state": st[0], "text": st[1], "dist": INF, "outpost": op, "issue": f_issue, "ignored": f_ign}
				if op >= 0:
					fences[gid].post_dist = INF
			var grp: Dictionary = fences[gid]
			grp.keys.append(key)
			grp.spots.append(pos)
			if dist < grp.dist:
				grp.dist = dist
				grp.key = key
				grp.where = where(pos, oases)
			if op >= 0 and post_dist < grp.post_dist:
				grp.post_dist = post_dist
				grp.near = near_post(pos, oases.list[op].post_pos)
			continue
		var e := {"key": key, "type": rec.type, "name": building.PIECES[rec.type].name, "where": where(pos, oases),
				"state": st[0], "text": st[1], "dist": dist, "spots": [pos], "outpost": op}
		if op >= 0:
			e.post_dist = post_dist
			e.near = near_post(pos, oases.list[op].post_pos)
		if rec.type == "generator":
			# v2.9.7: for the dusk warning: its fuel, and for a low one how many defences hang on it.
			e.fuel = float(rec.fuel)
			# v2.9.9: also for a dry one, so the compass guide can send you to it.
			e.defences = generator_defences(building, key) if e.fuel < LOW_FUEL else 0
		e.issue = issue_of(e)
		e.ignored = e.issue != "" and str(rec.get("ignore", "")) == e.issue
		out.append(e)
	for grp in fences.values():
		var n: int = grp.keys.size()
		grp.name = "Electric fence" if n == 1 else "Electric fence (%d pieces)" % n
		if n > 1:
			grp.where = "nearest " + grp.where
			if grp.has("near"):
				grp.near = "nearest " + grp.near
		out.append(grp)
	out.sort_custom(func(a, b):
		var ra := rank(a)
		var rb := rank(b)
		return ra < rb if ra != rb else a.dist < b.dist)
	return out


## v2.9.19: the page's order: stuck, stuck but ignored, idle (an ignored low
## generator just after the other idle ones would be odd, so it sits with
## the ignored stuck ones), running.
static func rank(e: Dictionary) -> int:
	if e.get("ignored", false):
		return 1
	return [0, 2, 3][maxi(ORDER.find(e.state), 0)]


## v2.9.19: the short name of a problem, which the ignore mark (N) stores: the
## text up to its first ":", "," or " (", and before " with" ("empty: load
## logs" -> "empty", "low, 10/200 rounds: load" -> "low", "out of fuel with 3
## iron ore in: burn" -> "out of fuel"), so counts that change as you play
## don't wake the mark, but a new kind of problem does.
static func issue_key(text: String) -> String:
	var t := text.get_slice(":", 0)
	for cut in [",", " (", " with"]:
		t = t.get_slice(cut, 0)
	return t.strip_edges()


## v2.9.19: an entry's problem as issue_key(), "low on fuel" for an amber
## generator, "" for one that is fine.
static func issue_of(e: Dictionary) -> String:
	if is_low_generator(e):
		return LOW_FUEL_ISSUE
	if e.get("state", "") != STUCK:
		return ""
	return issue_key(e.get("text", ""))


## v2.9.19: N while a guide points at a piece: marks every piece of its line
## (`target` from problem_targets()/dusk_targets(), with "keys" and "issue")
## so the guide, the map's marks and the dusk warning skip that problem. The
## mark stays with the piece (saved) until it has another problem, or N on the
## J page clears the marks. Returns how many pieces were marked.
static func ignore(building, target: Dictionary) -> int:
	var issue: String = str(target.get("issue", ""))
	if building == null or issue == "":
		return 0
	var n := 0
	for k in target.get("keys", []):
		var rec: Dictionary = building.pieces.get(k, {})
		if not rec.is_empty():
			rec.ignore = issue
			n += 1
	return n


## v2.9.19: N on the J page: takes every ignore mark off. Returns how many.
## One pass over all pieces (a few thousand at most), once per key press.
static func clear_ignores(building) -> int:
	if building == null:
		return 0
	var n := 0
	for k in building.pieces.keys():
		var rec: Dictionary = building.pieces[k]
		if str(rec.get("ignore", "")) != "":
			n += 1
		rec.erase("ignore")
	return n


## v2.9.19: how many page lines are ignored (for the page's N hint).
static func ignored_count(list: Array) -> int:
	return list.filter(func(e): return e.get("ignored", false)).size()


## v2.9.3: the map's red marks: one {"pos", "name", "text", "first"} for every
## piece on a stuck line (each piece of a stuck fence line), in the page's
## order; "first" marks the first piece of each line (the map names that one).
## Since v2.9.8 also an amber one ("low": true) on every generator under
## LOW_FUEL cans that a defence hangs on (the dusk warning's low generators).
## Runs with entries() while the map is open, over the page's lines.
static func problem_marks(list: Array) -> Array:
	var out: Array = []
	for e in list:
		if e.get("ignored", false):
			continue  # v2.9.19: you told the guide to skip it
		if is_low_generator(e):
			out.append({"pos": e.spots[0], "name": e.name, "text": e.text, "first": true, "low": true})
			continue
		if e.state != STUCK:
			continue
		var spots: Array = e.get("spots", [])
		for i in spots.size():
			out.append({"pos": spots[i], "name": e.name, "text": e.text, "first": i == 0, "low": false})
	return out


## v2.9.20: the map's grey marks: one {"pos", "name", "first"} for every piece
## on a line you told the guide to skip (N), so you can still see where it is.
## Same walk as problem_marks(), over the page's lines while the map is open.
static func ignored_marks(list: Array) -> Array:
	var out: Array = []
	for e in list:
		if not e.get("ignored", false):
			continue
		var spots: Array = e.get("spots", [])
		for i in spots.size():
			out.append({"pos": spots[i], "name": e.name, "first": i == 0})
	return out


## v2.9.20: what the map says about the grey marks: " (+2 ignored)" after the
## red line, or on its own "2 ignored (grey): N on the J page clears them".
## `lines` counts page lines (a fence line is one), "" with none.
static func ignored_line(lines: int, after_red: bool) -> String:
	if lines <= 0:
		return ""
	if after_red:
		return "  (+%d ignored)" % lines
	return "%d ignored (grey): N on the J page clears %s" % [lines, "it" if lines == 1 else "them"]


## v2.9.8: a page line for a generator with some fuel but under LOW_FUEL cans
## that a turret, floodlight or fence piece hangs on (it won't last the night).
static func is_low_generator(e: Dictionary) -> bool:
	var fuel := float(e.get("fuel", 0.0))
	return e.get("type", "") == "generator" and int(e.get("defences", 0)) > 0 and fuel > 0.0 and fuel < LOW_FUEL


## v2.9.8: the line above the map: "3 pieces need you: J says why", "1 generator
## runs low on fuel: J says why", or both: "2 pieces need you, 1 generator runs
## low: J says why". "" with no marks.
static func problem_count_line(marks: Array) -> String:
	var low := 0
	for m in marks:
		if m.get("low", false):
			low += 1
	var stuck := marks.size() - low
	var parts: Array = []
	if stuck > 0:
		parts.append("%d %s need%s you" % [stuck, "piece" if stuck == 1 else "pieces", "s" if stuck == 1 else ""])
	if low > 0:
		parts.append(_count(low, "generator runs", "generators run") + (" low" if stuck > 0 else " low on fuel"))
	if parts.is_empty():
		return ""
	return ", ".join(parts) + ": J says why"


## v2.9.4: the warning shown at the dusk siren when a defence won't be ready
## for the night: "Before night: 2 turrets have no rounds, 12 fence pieces have
## no power. Press J to see why." Only turrets, floodlights, fences and the
## generators they hang on count (a stuck sawmill can wait for morning); since
## v2.9.7 also a generator under LOW_FUEL cans that a defence hangs on ("1
## generator is under 3 cans of fuel"), since a night burns about 3. ""
## when every defence is ready. Runs once per dusk over the page's entries.
static func dusk_warning(list: Array) -> String:
	var empty := 0       # turrets with no rounds
	var low := 0         # turrets under LOW_AMMO
	var lights := 0      # floodlights that won't light
	var fence := 0       # fence pieces that won't be live
	var dry_gen := false # a defence waits on a generator with no fuel
	var low_gen := 0     # v2.9.7: generators under LOW_FUEL cans that defences hang on
	for e in list:
		if e.get("ignored", false):
			continue  # v2.9.19: skipped with N
		if is_low_generator(e):
			low_gen += 1
		if e.state != STUCK:
			continue
		match e.get("type", ""):
			"turret":
				if e.text.begins_with("no rounds"):
					empty += 1
				else:
					low += 1
			"floodlight":
				lights += 1
			"electric_fence":
				fence += e.get("keys", [e.key]).size()
			_:
				continue
		if e.text.contains("generator is out of fuel"):
			dry_gen = true
	var parts: Array = []
	if empty > 0:
		parts.append(_count(empty, "turret has", "turrets have") + " no rounds")
	if low > 0:
		parts.append(_count(low, "turret is", "turrets are") + " low on rounds")
	if lights > 0:
		parts.append(_count(lights, "floodlight has", "floodlights have") + " no power")
	if fence > 0:
		parts.append(_count(fence, "fence piece has", "fence pieces have") + " no power")
	if dry_gen and not parts.is_empty():
		parts.append("a generator they need is out of fuel")
	if low_gen > 0:
		parts.append("%s under %d cans of fuel" % [_count(low_gen, "generator is", "generators are"), int(LOW_FUEL)])
	if parts.is_empty():
		return ""
	return "Before night: %s. Press J to see why." % ", ".join(parts)


## v2.9.9: where the compass guide sends you after the siren: one
## {"pos", "label"} for every piece the dusk warning counts. Stuck turrets,
## floodlights and fence pieces, generators under LOW_FUEL cans that a defence
## hangs on, and dry generators that a defence hangs on (fuel fixes the fence
## behind them). Stuck machines are left out, as in dusk_warning(). Runs twice
## a second from the siren to nightfall, over the page's lines.
static func dusk_targets(list: Array) -> Array:
	var out: Array = []
	for e in list:
		var label := ""
		if e.get("ignored", false):
			continue  # v2.9.19
		if is_low_generator(e):
			label = "%s (low on fuel)" % e.name
		elif e.state != STUCK:
			continue
		elif e.get("type", "") in DEFENCES:
			label = "%s (%s)" % ["Electric fence" if e.type == "electric_fence" else e.name, _reason(e.text)]
		elif e.get("type", "") == "generator" and int(e.get("defences", 0)) > 0:
			label = "%s (out of fuel)" % e.name
		else:
			continue
		_add_targets(out, e, label)
	return out


## v2.9.10: where K on the J page guides you, any time of day: one {"pos",
## "label"} for every piece the map marks (every stuck line's pieces, machines
## and furnaces too, plus the amber low generators), so the guide and the map's
## marks always agree. Runs twice a second while that guide is on, over the
## page's lines.
static func problem_targets(list: Array) -> Array:
	var out: Array = []
	for e in list:
		var label := ""
		var type: String = e.get("type", "")
		if e.get("ignored", false):
			continue  # v2.9.19
		if is_low_generator(e):
			label = "%s (low on fuel)" % e.name
		elif e.state != STUCK:
			continue
		elif type == "electric_fence":
			label = "Electric fence (%s)" % _reason(e.text)
		elif type == "generator":
			label = "%s (out of fuel)" % e.name
		else:
			label = "%s (%s)" % [e.name, _reason(e.text)]
		_add_targets(out, e, label)
	return out


## One target per spot of a page line. v2.9.19: each carries the line's piece
## keys and its issue, so N can mark the whole line (a fence's every piece).
static func _add_targets(out: Array, e: Dictionary, label: String) -> void:
	var keys: Array = e.get("keys", [e.get("key", "")])
	var issue: String = e.get("issue", issue_of(e))
	for p in e.get("spots", []):
		out.append({"pos": p, "label": label, "keys": keys, "issue": issue})


## "no rounds: load 9mm..." -> "no rounds"; "low, 10/200 rounds: ..." -> "low on rounds".
static func _reason(text: String) -> String:
	var r := text.get_slice(":", 0)
	if r.begins_with("low,"):
		return "low on rounds"
	return r


## v2.9.9: the guide line under the compass for the nearest target from `from`
## while facing `heading` (degrees, 0 = north, as player.heading_degrees()):
## "Fix next: Turret (no rounds), 14 m NE, on your right  (+2 more)". "" with
## no targets. One pass over the targets (a few hundred fence pieces at most).
## v2.9.17: `verb` starts the line ("Move next" for the spare sprinklers' guide).
static func guide_line(targets: Array, from: Vector3, heading: float, verb := "Fix next") -> String:
	if targets.is_empty():
		return ""
	var best: Dictionary = nearest(targets, from)
	var best_d := Vector2(best.pos.x - from.x, best.pos.z - from.z).length()
	var more := "  (+%d more)" % (targets.size() - 1) if targets.size() > 1 else ""
	if best_d < 3.0:
		return "%s: %s, right here%s" % [verb, best.label, more]
	var to := Vector2(best.pos.x - from.x, best.pos.z - from.z)
	var bearing := fposmod(rad_to_deg(atan2(to.x, -to.y)), 360.0)
	var dir: String = SHORT_DIRS[int(round(bearing / 45.0)) % 8]
	return "%s: %s, %d m %s, %s%s" % [verb, best.label, int(round(best_d)), dir, side(bearing - heading), more]


## v2.9.11: the target nearest to `from` on the ground ({} with none). The
## guide line names it and the floating ! hangs over it. One pass over the
## targets (a few hundred fence pieces at most), twice a second while a guide is on.
static func nearest(targets: Array, from: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for t in targets:
		var d := Vector2(t.pos.x - from.x, t.pos.z - from.z).length()
		if d < best_d:
			best_d = d
			best = t
	return best


## v2.9.13: whether the guide moved on because the piece it named (`last`, a
## {"pos", "label"} from nearest()) was fixed: no target in the new list stands
## at its spot any more. A piece whose problem only changed (an empty turret
## now low on ammo) keeps its spot and doesn't count. One pass over the targets,
## twice a second while a guide is on.
static func moved_on(last: Dictionary, targets: Array) -> bool:
	if last.is_empty() or targets.is_empty():
		return false
	var lp: Vector3 = last.pos
	for t in targets:
		if Vector2(t.pos.x - lp.x, t.pos.z - lp.z).length() < 0.1:
			return false
	return true


## v2.9.14: how many pieces the guide saw that are now fixed. `seen` maps a
## spot key (spot_key()) to true for every target the guide has named so far;
## spots missing from `targets` count as fixed and leave `seen`, and new targets
## join it. One pass over the targets and one over `seen` (a few hundred at most),
## twice a second while a guide is on.
static func count_fixed(seen: Dictionary, targets: Array) -> int:
	var now := {}
	for t in targets:
		now[spot_key(t.pos)] = true
	var fixed := 0
	for k in seen.keys():
		if not now.has(k):
			seen.erase(k)
			fixed += 1
	for k in now.keys():
		seen[k] = true
	return fixed


## v2.9.14: a target's spot as a key (10 cm steps, ground plane), the same
## "same spot" test moved_on() uses.
static func spot_key(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x * 10.0), roundi(pos.z * 10.0))


## v2.9.14: the green line when the guide is done, with how many were fixed
## ("All defences ready for the night (3 fixed)").
## v2.9.17: kind "spare" is the spare sprinklers' guide ("No spare sprinklers left (2 moved)").
static func done_line(manual: bool, fixed: int, kind := "") -> String:
	if kind == "spare":
		return "No spare sprinklers left" + ("  (%d moved)" % fixed if fixed > 0 else "")
	var text := "Nothing left to fix at your base" if manual else "All defences ready for the night"
	if fixed > 0:
		text += "  (%d fixed)" % fixed
	return text


## v2.9.9: "ahead", "on your right", "behind you" or "on your left" for a
## bearing `rel` degrees clockwise from where you face.
static func side(rel: float) -> String:
	var r := fposmod(rel + 180.0, 360.0) - 180.0
	if absf(r) <= 35.0:
		return "ahead"
	if absf(r) >= 145.0:
		return "behind you"
	return "on your right" if r > 0.0 else "on your left"


## v2.9.7: how many turrets, floodlights and fence pieces generator `key` would
## power: joined to it by cable (through switches that are on, as power.gd runs
## it) or plugged in within PLUG_RANGE. Only asked for generators under
## LOW_FUEL cans (dry ones too since v2.9.9); one walk of the cables plus a pass over the defences
## (a few hundred at most).
static func generator_defences(building, key: String) -> int:
	var rec: Dictionary = building.pieces.get(key, {})
	if rec.is_empty() or not is_instance_valid(rec.get("node")):
		return 0
	var net: Dictionary = building.power_network([key])
	var gp: Vector3 = rec.node.global_position
	var n := 0
	for dk in building.keys_of(DEFENCES):
		var d: Dictionary = building.pieces[dk]
		if net.has(dk) or (is_instance_valid(d.get("node")) and gp.distance_to(d.node.global_position) <= building.PLUG_RANGE):
			n += 1
	return n


## v2.9.5: the turrets the page's top-up (L) loads: every turret within reach
## of you that isn't full, emptiest first. Also how many are full or too far.
## Runs once per key press over the turrets (a few dozen at most).
static func turrets_to_top_up(building, from: Vector3, reach := TOP_UP_REACH) -> Dictionary:
	var keys: Array = []
	var far := 0
	var full := 0
	for key in building.keys_of(["turret"]):
		var rec: Dictionary = building.pieces.get(key, {})
		if rec.is_empty() or not is_instance_valid(rec.get("node")):
			continue
		if rec.node.global_position.distance_to(from) > reach:
			far += 1
		elif int(rec.ammo) >= building.TURRET_AMMO:
			full += 1
		else:
			keys.append(key)
	keys.sort_custom(func(a, b): return int(building.pieces[a].ammo) < int(building.pieces[b].ammo))
	return {"keys": keys, "far": far, "full": full}


## v2.9.5: loads the turrets in reach from your pockets, in two rounds: first
## every turret (emptiest first) up to LOW_AMMO, so a short supply covers them
## all, then each one to full. `load` is main.load_turret(key, up_to) -> rounds
## moved, the one place rounds go into a turret. Returns
## {"rounds", "turrets", "short", "open", "far", "full"}: rounds moved, turrets
## that got some, turrets still under LOW_AMMO after it, in reach and not full
## before it, too far, already full.
static func top_up_turrets(building, from: Vector3, load: Callable, reach := TOP_UP_REACH) -> Dictionary:
	var pick := turrets_to_top_up(building, from, reach)
	var got := {}
	var rounds := 0
	for cap in [LOW_AMMO, building.TURRET_AMMO]:
		for key in pick.keys:
			var n: int = load.call(key, cap)
			if n > 0:
				rounds += n
				got[key] = true
	var short := 0
	for key in pick.keys:
		if int(building.pieces[key].ammo) < LOW_AMMO:
			short += 1
	return {"rounds": rounds, "turrets": got.size(), "short": short, "open": pick.keys.size(), "far": pick.far, "full": pick.full, "served": got.keys()}


## v2.9.6: the generators the page's top-up (L) fuels: every generator within
## reach of you with room for a can, emptiest first. Also how many are full or
## too far. Runs once per key press over the generators (a handful).
static func generators_to_fuel(building, from: Vector3, reach := TOP_UP_REACH) -> Dictionary:
	var keys: Array = []
	var far := 0
	var full := 0
	for key in building.keys_of(["generator"]):
		var rec: Dictionary = building.pieces.get(key, {})
		if rec.is_empty() or not is_instance_valid(rec.get("node")):
			continue
		if rec.node.global_position.distance_to(from) > reach:
			far += 1
		elif float(rec.fuel) > building.GEN_TANK - 1.0:
			full += 1  # the same "full" as E on a generator (power.add_fuel)
		else:
			keys.append(key)
	keys.sort_custom(func(a, b): return float(building.pieces[a].fuel) < float(building.pieces[b].fuel))
	return {"keys": keys, "far": far, "full": full}


## v2.9.6: pours fuel cans from your pockets into the generators in reach, in
## two rounds like the turrets: first every generator (emptiest first) up to
## LOW_FUEL cans, then each one as full as it goes. `add` is power.add_fuel
## bound to your inventory (key -> true if a can went in), the one place fuel
## goes into a generator. Returns {"cans", "gens", "short", "open", "far",
## "full"}, counted like top_up_turrets.
static func fuel_generators(building, from: Vector3, add: Callable, reach := TOP_UP_REACH) -> Dictionary:
	var pick := generators_to_fuel(building, from, reach)
	var got := {}
	var cans := 0
	for cap in [LOW_FUEL, building.GEN_TANK]:
		for key in pick.keys:
			# At most GEN_TANK cans per generator per round, so this always ends.
			for i in int(building.GEN_TANK):
				if float(building.pieces[key].fuel) >= cap or not add.call(key):
					break
				cans += 1
				got[key] = true
	var short := 0
	for key in pick.keys:
		if float(building.pieces[key].fuel) < LOW_FUEL:
			short += 1
	return {"cans": cans, "gens": got.size(), "short": short, "open": pick.keys.size(), "far": pick.far, "full": pick.full, "served": got.keys()}


## v2.9.6: the generator half of the top-up line ("" when you have none).
static func fuel_text(r: Dictionary) -> String:
	var far := ""
	if r.far > 0:
		far = " (%s over %d m away)" % [_count(r.far, "generator is", "generators are"), int(TOP_UP_REACH)]
	if r.cans == 0:
		if r.open > 0:
			return "You have no fuel cans to pour in" + far
		if r.full > 0:
			return "Every generator in reach is full" + far
		if r.far > 0:
			return "No generators within %d m of you" % int(TOP_UP_REACH) + far
		return ""
	var out := "Poured %s into %s" % [_count(r.cans, "fuel can", "fuel cans"), _count(r.gens, "generator", "generators")]
	if str(r.get("place", "")) != "":
		out += " " + str(r.place)
	if r.short > 0:
		out += "; out of fuel cans, %s still under %d cans" % [_count(r.short, "generator is", "generators are"), int(LOW_FUEL)]
	return out + far


## v2.9.6: the whole top-up line: the turrets' part, then the generators'.
## With no generators it is just the turrets' line (as in v2.9.5); with
## generators but no turrets, just the generators'.
static func top_up_line(turrets: Dictionary, gens: Dictionary) -> String:
	var g := fuel_text(gens)
	if g == "":
		return top_up_text(turrets)
	if turrets.open + turrets.far + turrets.full == 0:
		return g
	return top_up_text(turrets) + ". " + g


## v2.9.5: the line the page shows after a top-up.
static func top_up_text(r: Dictionary) -> String:
	var far := ""
	if r.far > 0:
		far = " (%s over %d m away)" % [_count(r.far, "turret is", "turrets are"), int(TOP_UP_REACH)]
	if r.rounds == 0:
		if r.open > 0:
			return "You have no 9mm rounds to load" + far
		if r.full > 0:
			return "Every turret in reach is full" + far
		if r.far > 0:
			return "No turrets within %d m of you" % int(TOP_UP_REACH) + far
		return "You have no turrets yet"
	var out := "Loaded %d rounds into %s" % [r.rounds, _count(r.turrets, "turret", "turrets")]
	if str(r.get("place", "")) != "":
		out += " " + str(r.place)
	if r.short > 0:
		out += "; out of 9mm, %s still under %d rounds" % [_count(r.short, "turret is", "turrets are"), LOW_AMMO]
	return out + far


## v2.9.21: where the pieces a top-up served stand, for the end of its line:
## "at the base", "at outpost 1", "at the base and outpost 2", "at outposts 1
## and 3". "" without a claimed outpost, so the line reads as before v2.9.21.
## Runs once per key press over the served pieces (a few dozen at most).
static func served_place(building, keys: Array, oases = null) -> String:
	if oases == null or keys.is_empty() or not oases.list.any(func(o): return o.get("claimed", false)):
		return ""
	var ops := {}
	for key in keys:
		var rec: Dictionary = building.pieces.get(key, {})
		if not rec.is_empty() and is_instance_valid(rec.get("node")):
			ops[outpost_of(rec.node.global_position, oases)] = true
	var list: Array = ops.keys()
	list.sort()  # -1 (the base) first
	if list.is_empty():
		return ""
	var base: bool = int(list[0]) == -1
	if base:
		list.remove_at(0)
	var nums: Array = list.map(func(i): return str(int(i) + 1))
	var posts := ""
	if nums.size() == 1:
		posts = "outpost " + nums[0]
	elif nums.size() > 1:
		posts = "outposts " + ", ".join(nums.slice(0, nums.size() - 1)) + " and " + nums[-1]
	if base and posts != "":
		return "at the base and " + posts
	return "at the base" if base else "at " + posts


static func _count(n: int, one: String, many: String) -> String:
	return "%d %s" % [n, one if n == 1 else many]


## "3 machines: 1 running, 1 stuck, 1 idle" (or that there are none yet).
static func summary(list: Array) -> String:
	if list.is_empty():
		return "No machines, defences, furnaces or generators built yet"
	var n := {STUCK: 0, IDLE: 0, RUNNING: 0, "ignored": 0}
	for e in list:
		n["ignored" if e.get("ignored", false) else e.state] += 1
	var parts: Array = []
	for s in [RUNNING, STUCK, "ignored", IDLE]:
		if n[s] > 0:
			parts.append("%d %s" % [n[s], s])
	return "%d %s: %s" % [list.size(), "piece" if list.size() == 1 else "pieces", ", ".join(parts)]


## What power could reach, keyed by piece: "fuel" if a generator with fuel
## would power it when it runs, "empty" if only generators without fuel are
## joined to it, "switch" if fuel is there but a switch on the way is off.
static func power_reach(building) -> Dictionary:
	var gens: Array = building.keys_of(["generator"])
	var fueled: Array = gens.filter(func(k): return float(building.pieces[k].get("fuel", 0.0)) > 0.0)
	var out := {}
	var through: Dictionary = building.power_network(fueled, true)
	for k in through:
		out[k] = "switch"
	for k in building.power_network(gens, true):
		if not out.has(k):
			out[k] = "empty"
	for k in building.power_network(fueled):
		out[k] = "fuel"
	# Plugged straight in: within PLUG_RANGE of a generator, no cable needed
	# (power.gd's rule; machines and defences, a few hundred at most).
	for mk in building.keys_of(building.MACHINES.keys() + DEFENCES):
		var m: Dictionary = building.pieces[mk]
		if out.get(mk, "") == "fuel" or not is_instance_valid(m.get("node")):
			continue
		for g in gens:
			var gp: Vector3 = building.pieces[g].node.global_position
			if gp.distance_to(m.node.global_position) <= building.PLUG_RANGE:
				out[mk] = "fuel" if float(building.pieces[g].fuel) > 0.0 else out.get(mk, "empty")
				if out[mk] == "fuel":
					break
	return out


## [state, text] for a sawmill, rock crusher, nail press or water purifier.
static func machine_state(building, water, rec: Dictionary, key: String, power: Dictionary, springs: Array = []) -> Array:
	var m: Dictionary = building.MACHINES[rec.type]
	var made := "%d %s ready" % [rec.output, Items.display_name(m.out).to_lower()]
	if rec.input < m.need:
		if rec.type == "purifier":
			return [STUCK, _purifier_dry(water, rec, key, springs)]
		if m.in == "seep":
			return [STUCK, "dry: it isn't on an oil seep"]
		return [STUCK, "empty: load %s with E" % Items.display_name(m.in).to_lower()]
	if rec.output + m.make > building.MACHINE_OUT_MAX:
		if ChestFeed.chest_for(building, rec) != "":
			return [STUCK, "full, and so is the chest next to it: empty the chest"]
		return [STUCK, "full (%s): take them, or set a chest next to it" % made]
	var reach: String = power.get(key, "")
	if not rec.powered and reach != "fuel":
		match reach:
			"switch":
				return [STUCK, "no power: a switch on its cable is off"]
			"empty":
				return [STUCK, "no power: its generator is out of fuel"]
		return [STUCK, "no power: cable it to a generator"]
	var inside := "%d %s in" % [rec.input, "L" if m.in == "litre" else Items.display_name(m.in).to_lower()]
	if m.in == "seep":
		inside = "pumping from the seep"
	return [RUNNING, "running: %s, %s" % [inside, made]]


## Why a purifier's tank is empty, from where it could get water.
static func _purifier_dry(water, rec: Dictionary, key: String, springs: Array) -> String:
	var pipe := Purifier.piped(water, key)
	if pipe == "spring" or Purifier.near_spring(rec, springs):
		return "waiting for water from the spring"
	if Purifier.near_well(rec) or pipe == "well":
		return "no water: the main well is empty today" if water != null and water.store < 1.0 else "waiting for water from the main well"
	if water != null and key != "" and not water.pump and not water.pipes_of(key).is_empty():
		return "no water: its pipes need the main well's hand pump"
	return "no water: set it by the main well or a spring, pipe it, or pour a can in"


## [state, text] for a furnace (furnace.gd's rules).
static func furnace_state(building, rec: Dictionary) -> Array:
	var fuel := "fuel %d:%02d" % [int(rec.heat) / 60, int(rec.heat) % 60]
	if rec.smelt == "":
		if Furnace.made_total(rec) > 0:
			return [IDLE, "done: %d made, take them with E" % Furnace.made_total(rec)]
		return [IDLE, "nothing loaded (%s)" % fuel]
	var s: Dictionary = Furnace.SMELT[rec.smelt]
	var what := "%s to %s" % [Items.display_name(rec.smelt).to_lower(), Items.display_name(s.out).to_lower()]
	if Furnace.can_work(rec):
		return [RUNNING, "smelting %s, %s" % [what, fuel]]
	if rec.heat <= 0.0:
		return [STUCK, "out of fuel with %d %s in: burn wood or logs in it" % [rec.load, Items.display_name(rec.smelt).to_lower()]]
	if Furnace.made_total(rec) + int(s.make) > Furnace.MADE_MAX:
		if ChestFeed.chest_for(building, rec) != "":
			return [STUCK, "full, and so is the chest next to it: empty the chest"]
		return [STUCK, "full: take what's ready, or set a chest next to it"]
	return [STUCK, "needs %d %s to go on (%d in)" % [int(s.need), Items.display_name(rec.smelt).to_lower(), rec.load]]


## [state, text] for an auto-turret (turrets.gd): it fires without power, so
## only its rounds can stop it; power only makes it turn and fire faster.
static func turret_state(building, rec: Dictionary, key: String, power: Dictionary) -> Array:
	var rounds := "%d/%d rounds" % [rec.ammo, building.TURRET_AMMO]
	if rec.ammo <= 0:
		return [STUCK, "no rounds: load 9mm ammo with E (or L on this page)"]
	if rec.ammo < LOW_AMMO:
		return [STUCK, "low, %s: load 9mm ammo with E (or L on this page)" % rounds]
	if rec.get("powered", false):
		return [RUNNING, "ready, %s, on power (aims and fires faster)" % rounds]
	match power.get(key, ""):
		"fuel":
			return [RUNNING, "ready, %s (power at night makes it faster)" % rounds]
		"switch":
			return [RUNNING, "ready, %s (a switch on its cable is off: power makes it faster)" % rounds]
		"empty":
			return [RUNNING, "ready, %s (its generator is out of fuel: power makes it faster)" % rounds]
	return [RUNNING, "ready, %s (no power: a cable to a generator makes it faster)" % rounds]


## [state, text] for a floodlight or electric fence: they only work on power,
## and generators only run at night or in a wave (power.gd).
static func powered_state(rec: Dictionary, key: String, power: Dictionary) -> Array:
	var on := "lit" if rec.type == "floodlight" else "live"
	if rec.get("powered", false):
		return [RUNNING, on]
	match power.get(key, ""):
		"fuel":
			return [IDLE, "ready: its generator has fuel and runs at night and in waves"]
		"switch":
			return [STUCK, "no power: a switch on its cable is off"]
		"empty":
			return [STUCK, "no power: its generator is out of fuel"]
	return [STUCK, "no power: cable it to a generator"]


## [state, text] for a fuel generator.
static func generator_state(building, rec: Dictionary) -> Array:
	var cans := ceili(float(rec.fuel))
	var tank := "%d/%d cans" % [cans, int(building.GEN_TANK)]
	if rec.fuel > 0.0 and rec.fuel < LOW_FUEL:
		tank += ", low: a night burns about %d" % int(LOW_FUEL)  # v2.9.7: the dusk warning's "why"
	if rec.fuel <= 0.0:
		return [STUCK, "out of fuel: add a fuel can with E (or L on this page)"]
	if rec.get("running", false):
		return [RUNNING, "running, %s" % tank]
	return [IDLE, "standing by, %s (runs at night, in a wave, or when a machine has work)" % tank]


## "by the main well", "14 m north-east", or "at outpost 2".
static func where(p: Vector3, oases = null) -> String:
	var op := outpost_of(p, oases)
	if op >= 0:
		return "at outpost %d" % (op + 1)
	var flat := Vector2(p.x, p.z)
	if flat.distance_to(Water.WELL_POS) <= 6.0:
		return "by the main well"
	var d := flat.length()
	if d < 3.0:
		return "by the flag"
	return "%d m %s" % [int(round(d)), _compass(flat)]


## North is -z (the map's top), east is +x: the compass word for a flat offset.
static func _compass(flat: Vector2) -> String:
	var ang := atan2(flat.x, -flat.y)
	var sector := int(round(fposmod(ang, TAU) / (TAU / 8.0))) % 8
	return COMPASS[sector]


## v2.9.18: the index of the claimed outpost whose build zone holds p, or -1.
## Runs once per page line (oases: 3 to 5).
static func outpost_of(p: Vector3, oases = null) -> int:
	if oases == null:
		return -1
	for i in oases.list.size():
		var o: Dictionary = oases.list[i]
		if o.get("claimed", false) and Vector2(p.x, p.z).distance_to(Vector2(o.post_pos.x, o.post_pos.z)) <= oases.OUTPOST_R:
			return i
	return -1


## v2.9.18: where a piece at an outpost stands from its post: "by the post" or
## "9 m north-east of the post".
static func near_post(p: Vector3, post: Vector3) -> String:
	var flat := Vector2(p.x - post.x, p.z - post.z)
	var d := flat.length()
	if d < 3.0:
		return "by the post"
	return "%d m %s of the post" % [int(round(d)), _compass(flat)]


## v2.9.18: the page's lines split by place: [{"outpost": -1, "title", "entries"}]
## for the base first, then one per outpost with pieces, in outpost order. Each
## part keeps stuck ones first, then nearest the base (or the outpost's post).
## Runs with entries() while the page is open, over its lines.
static func sections(list: Array) -> Array:
	var by_op := {}
	for e in list:
		var op := int(e.get("outpost", -1))
		if not by_op.has(op):
			by_op[op] = []
		by_op[op].append(e)
	var ops: Array = by_op.keys()
	ops.sort()  # -1 (the base) first
	var out: Array = []
	for op in ops:
		var part: Array = by_op[op]
		if op >= 0:
			part.sort_custom(func(a, b):
				var ra := rank(a)
				var rb := rank(b)
				return ra < rb if ra != rb else float(a.get("post_dist", 0.0)) < float(b.get("post_dist", 0.0)))
		out.append({"outpost": op, "title": section_title(op, part), "entries": part})
	return out


## v2.9.18: "BASE  (4 pieces: 1 stuck)" or "OUTPOST 2  (2 pieces: all fine)".
static func section_title(op: int, part: Array) -> String:
	var stuck := part.filter(func(e): return e.state == STUCK and not e.get("ignored", false)).size()
	var ign := ignored_count(part)
	var head := "BASE" if op < 0 else "OUTPOST %d" % (op + 1)
	var tail := "%d stuck" % stuck if stuck > 0 else "none stuck"
	if ign > 0:
		tail += ", %d ignored" % ign  # v2.9.19
	return "%s  (%s: %s)" % [head, _count(part.size(), "piece", "pieces"), tail]


## v2.9.18: the page's rows in order: entries, with a {"heading": title} row in
## front of each part once any outpost has pieces (only base pieces: no headings,
## the page looks as before). Under an outpost heading the page shows an
## entry's "near" (from the post) instead of its "where".
static func page_rows(list: Array) -> Array:
	var parts := sections(list)
	var headed := parts.any(func(s): return s.outpost >= 0)
	var rows: Array = []
	for s in parts:
		if headed:
			rows.append({"heading": s.title, "outpost": s.outpost})
		rows.append_array(s.entries)
	return rows
