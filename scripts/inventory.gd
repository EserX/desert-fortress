extends RefCounted
## The player's pockets: a fixed grid of slots holding stacks. The first
## HOTBAR slots are the hotbar (keys 1–9). Carrying more than max_weight() kg
## (MAX_WEIGHT, more with a backpack) means no sprinting.
## v2.23: in your pockets the hotbar only takes weapons, tools and supplies
## (Items.hotbar_ok); resources go in the other slots.

const Items = preload("res://scripts/items.gd")

signal changed

const SIZE := 30
const HOTBAR := 9
const MAX_WEIGHT := 50.0
## v2.10.4 backpacks, worn by using one from the hotbar (F): item -> tier.
## Each tier adds BAG_SLOTS slots and BAG_WEIGHT kg to your pockets.
const BAGS := {"backpack": 1, "frame_backpack": 2}
const BAG_SLOTS := [0, 10, 20]
const BAG_WEIGHT := [0.0, 15.0, 30.0]
const BAG_NAMES := ["no backpack", "cloth backpack", "frame backpack"]
const MAX_SIZE := SIZE + 20  # pockets with the best backpack

## Each slot is {} (empty) or {"item": String, "count": int}.
var slots: Array = []
var selected := 0  # selected hotbar slot
## Backpack tier worn (0 = none). Only the player's pockets use it.
var bag := 0
## True for the player's pockets (main sets it): only they wear backpacks, so
## only they change size when a save is loaded, and only their hotbar keeps
## resources off it.
var pockets := false
## Extra kg you carry before you can't sprint (developer mode; not saved).
var extra_weight := 0.0


## size: how many slots (chests use fewer than your pockets).
func _init(size := SIZE) -> void:
	slots.resize(size)
	for i in size:
		slots[i] = {}


## Grows to n slots (never shrinks, so nothing is lost).
func resize(n: int) -> void:
	while slots.size() < n:
		slots.append({})
	changed.emit()


## Adds items, topping up stacks first, then empty slots (hotbar first; in
## your pockets resources skip the hotbar). Returns how many did not fit.
func add(item: String, count: int) -> int:
	var max_stack: int = Items.ITEMS[item].stack
	for s in slots:
		if count <= 0:
			break
		if not s.is_empty() and s.item == item and s.count < max_stack:
			var n := mini(count, max_stack - s.count)
			s.count += n
			count -= n
	for i in slots.size():
		if count <= 0:
			break
		if slots[i].is_empty() and allowed(i, item):
			var n := mini(count, max_stack)
			slots[i] = {"item": item, "count": n}
			count -= n
	changed.emit()
	return count


## Adds a whole {item: count} dictionary. Returns what did not fit, in the same form.
func add_all(items: Dictionary) -> Dictionary:
	var left := {}
	for item in items:
		var n := add(item, int(items[item]))
		if n > 0:
			left[item] = n
	return left


func count_of(item: String) -> int:
	var n := 0
	for s in slots:
		if not s.is_empty() and s.item == item:
			n += s.count
	return n


## Removes up to count of an item. Returns how many were removed.
func remove(item: String, count: int) -> int:
	var removed := 0
	for i in range(slots.size() - 1, -1, -1):
		var s: Dictionary = slots[i]
		if removed >= count:
			break
		if not s.is_empty() and s.item == item:
			var n := mini(count - removed, s.count)
			s.count -= n
			removed += n
			if s.count <= 0:
				slots[i] = {}
	changed.emit()
	return removed


## Takes the whole stack out of a slot and returns it ({} if empty).
## Uses up one item from a slot.
func take_one(i: int) -> void:
	var s: Dictionary = slots[i]
	if s.is_empty():
		return
	s.count -= 1
	if s.count <= 0:
		slots[i] = {}
	changed.emit()


func take_slot(i: int) -> Dictionary:
	var s: Dictionary = slots[i]
	slots[i] = {}
	changed.emit()
	return s


## True if slot i may hold `item`: in your pockets the hotbar (1-9) only
## takes weapons, tools and supplies (Items.hotbar_ok).
func allowed(i: int, item: String) -> bool:
	return not pockets or i >= HOTBAR or Items.hotbar_ok(item)


## Moves slot a onto slot b: merges equal items, otherwise swaps. Returns
## false (and changes nothing) if a resource would land on the hotbar.
func move(a: int, b: int) -> bool:
	if a == b or slots[a].is_empty():
		return false
	var sa: Dictionary = slots[a]
	var sb: Dictionary = slots[b]
	if not allowed(b, sa.item) or (not sb.is_empty() and sb.item != sa.item and not allowed(a, sb.item)):
		return false
	if not sb.is_empty() and sb.item == sa.item:
		var max_stack: int = Items.ITEMS[sa.item].stack
		var n := mini(sa.count, max_stack - sb.count)
		sb.count += n
		sa.count -= n
		if sa.count <= 0:
			slots[a] = {}
	else:
		slots[a] = sb
		slots[b] = sa
	changed.emit()
	return true


## Moves slot a of this inventory onto slot b of another (or the same) one:
## merges equal items, otherwise swaps. Returns false if nothing moved (a
## resource can't go on your hotbar).
func move_to(a: int, other, b: int) -> bool:
	if other == self:
		return move(a, b)
	if slots[a].is_empty():
		return false
	var sa: Dictionary = slots[a]
	var sb: Dictionary = other.slots[b]
	if not other.allowed(b, sa.item) or (not sb.is_empty() and sb.item != sa.item and not allowed(a, sb.item)):
		return false
	if not sb.is_empty() and sb.item == sa.item:
		var n := mini(sa.count, int(Items.ITEMS[sa.item].stack) - sb.count)
		sb.count += n
		sa.count -= n
		if sa.count <= 0:
			slots[a] = {}
	else:
		slots[a] = sb
		other.slots[b] = sa
	changed.emit()
	other.changed.emit()
	return true


## Moves a whole stack into another inventory wherever it fits. Returns true if all of it went.
func transfer(a: int, other) -> bool:
	var s: Dictionary = slots[a]
	if s.is_empty():
		return true
	var left: int = other.add(s.item, s.count)
	if left <= 0:
		slots[a] = {}
	else:
		s.count = left
	changed.emit()
	return left <= 0


## Everything in here as {item: count}.
func contents() -> Dictionary:
	var out := {}
	for s in slots:
		if not s.is_empty():
			out[s.item] = int(out.get(s.item, 0)) + s.count
	return out


func weight() -> float:
	var w := 0.0
	for s in slots:
		if not s.is_empty():
			w += Items.ITEMS[s.item].weight * s.count
	return w


## Most you can carry and still sprint (more with a backpack).
func max_weight() -> float:
	return MAX_WEIGHT + float(BAG_WEIGHT[bag]) + extra_weight


func overloaded() -> bool:
	return weight() > max_weight()


## Puts on a better backpack: the pockets grow to SIZE + BAG_SLOTS[tier]
## (never shrink) and carry more. Returns false if the tier is not higher.
func set_bag(tier: int) -> bool:
	tier = clampi(tier, 0, BAG_SLOTS.size() - 1)
	if tier <= bag:
		return false
	bag = tier
	resize(SIZE + int(BAG_SLOTS[tier]))  # emits changed
	return true


## Wears the backpack in slot i (F on the hotbar): uses it up and returns the
## line to show, or "" if the slot holds no backpack.
func wear_bag(i: int) -> String:
	var s: Dictionary = slots[i]
	if s.is_empty() or not BAGS.has(s.item):
		return ""
	var tier: int = BAGS[s.item]
	if not pockets:
		return ""
	if tier <= bag:
		return "You already wear a %s" % BAG_NAMES[bag]
	take_one(i)
	set_bag(tier)
	return "Put on the %s: %d slots, sprint up to %.0f kg" % [BAG_NAMES[tier], slots.size(), max_weight()]


func selected_stack() -> Dictionary:
	return slots[selected]


func save_data() -> Dictionary:
	var d := {"slots": slots.duplicate(true), "selected": selected}
	if pockets:
		d.bag = bag
	return d


## Older saves have no "bag" (no backpack); a broken value counts as none.
func load_data(data: Dictionary) -> void:
	if pockets:
		var b = data.get("bag", 0)
		bag = clampi(int(b), 0, BAG_SLOTS.size() - 1) if (b is int or b is float) else 0
		slots.resize(SIZE + int(BAG_SLOTS[bag]))
	for i in slots.size():
		slots[i] = {}
	var saved: Array = data.get("slots", [])
	for i in mini(saved.size(), slots.size()):
		var s = saved[i]
		if s is Dictionary and Items.ITEMS.has(s.get("item", "")):
			slots[i] = {"item": s.item, "count": int(s.count)}
	selected = clampi(int(data.get("selected", 0)), 0, HOTBAR - 1)
	if pockets:
		clear_hotbar_resources()
	changed.emit()


## v2.23: moves resources off the hotbar (saves from before it): into an empty
## pocket slot, or swapped with a weapon, tool or supply from the pockets.
## One left where neither is possible stays (nothing is lost). Returns how
## many stacks moved. Runs at load: 9 hotbar slots x up to 50 pocket slots.
func clear_hotbar_resources() -> int:
	var moved := 0
	for i in HOTBAR:
		var s: Dictionary = slots[i]
		if s.is_empty() or Items.hotbar_ok(s.item):
			continue
		var to := -1
		for j in range(HOTBAR, slots.size()):
			if slots[j].is_empty():
				to = j
				break
		if to < 0:
			for j in range(HOTBAR, slots.size()):
				if Items.hotbar_ok(slots[j].item):
					to = j
					break
		if to >= 0:
			slots[i] = slots[to]
			slots[to] = s
			moved += 1
	return moved


## Tidies the pocket slots past the hotbar: equal stacks merged, then sorted
## by kind (weapons, tools, ammo, supplies, resources) and name, empty slots
## last. The hotbar stays as it is. Up to 50 slots, when you press Sort.
func sort_pockets() -> void:
	var start := HOTBAR if pockets else 0
	var counts := {}
	var order: Array = []
	for i in range(start, slots.size()):
		var s: Dictionary = slots[i]
		if s.is_empty():
			continue
		if not counts.has(s.item):
			order.append(s.item)
		counts[s.item] = int(counts.get(s.item, 0)) + int(s.count)
	var rank := ["weapon", "tool", "ammo", "supply", "resource"]
	order.sort_custom(func(x: String, y: String) -> bool:
		var cx := rank.find(Items.category(x))
		var cy := rank.find(Items.category(y))
		return cx < cy if cx != cy else Items.display_name(x) < Items.display_name(y))
	var i := start
	for item in order:
		var left: int = counts[item]
		var max_stack: int = Items.ITEMS[item].stack
		while left > 0 and i < slots.size():
			var n := mini(left, max_stack)
			slots[i] = {"item": item, "count": n}
			left -= n
			i += 1
	while i < slots.size():
		slots[i] = {}
		i += 1
	changed.emit()
