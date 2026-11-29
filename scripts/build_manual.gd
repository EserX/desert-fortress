extends CanvasLayer
## The building manual (build mode, T): every piece you can build, sorted into
## categories (structure, walls and doors, ready-made buildings, traps,
## defence, power and machines, water and farming, storage and crafting).
## Each card shows the price (and how much you carry), what the piece is for,
## and whether it still needs a blueprint. Click a card to build that piece.
## The ready-made category picks a whole building (cabins, the platform, the
## watchtower...) or opens the blueprint menu with pictures and materials.
## 1-8 switch category, T, Esc or Tab close it.

const UI = preload("res://scripts/menu_ui.gd")
const Items = preload("res://scripts/items.gd")
const Prefabs = preload("res://scripts/prefabs.gd")
const Building = preload("res://scripts/building.gd")

signal picked(type: String)
signal prefab_picked(id: String)
## The "pictures and materials" button: main opens the blueprint menu.
signal blueprints

const READY := "ready"
## [id, title, pieces]. Every piece in Building.ORDER is in exactly one
## category (a test checks); READY lists Prefabs.ORDER instead.
const CATEGORIES := [
	["structure", "Structure", ["foundation", "tri_foundation", "floor", "trapdoor", "pillar", "stairs", "ramp", "ladder", "roof", "tri_roof"]],
	["walls", "Walls and doors", ["wall", "half_wall", "low_wall", "window", "slit_wall", "doorway", "metal_door", "brick_wall", "glass_window", "sandbags"]],
	[READY, "Ready-made buildings", []],
	["traps", "Traps", ["spike_strip", "barbed_wire", "landmine", "spiked_pit", "log_stakes", "spikes", "electric_fence"]],
	["defence", "Defence and light", ["turret", "floodlight", "fire_pit"]],
	["power", "Power and machines", ["generator", "switch", "sawmill", "crusher", "nail_press", "furnace", "pumpjack"]],
	["water", "Water and farming", ["well", "purifier", "sprinkler", "dew_collector", "weather_station"]],
	["storage", "Storage and crafting", ["chest", "workbench", "landing_pad"]],
]
## One line on what each piece or building is for.
const DESC := {
	"foundation": "The base of every building. Snaps to the grid; walls go on its edges.",
	"tri_foundation": "Half a square, cut corner to corner, for angled corners.",
	"floor": "An upper floor or a platform. Needs walls or pillars under it.",
	"trapdoor": "A floor with a hatch (E): climb a ladder up through it.",
	"pillar": "A post on a corner. Holds up floors and roofs without walls.",
	"stairs": "Two squares long, up one level.",
	"ramp": "A slope up one level, two squares long.",
	"ladder": "Climb straight up. Works on steep ground too.",
	"roof": "Shade from the midday sun and cover from spit.",
	"tri_roof": "Half a roof square for angled corners.",
	"wall": "A full wall on a square's edge.",
	"half_wall": "Chest high (1.2 m): shoot over it.",
	"low_wall": "Knee high (0.7 m): shoot over it crouching, step past it.",
	"window": "A wall you can see and shoot through.",
	"slit_wall": "A wall with a narrow gun slit: hard to hit you through.",
	"doorway": "A wall with a gate (E opens it). Mutants have to break it.",
	"metal_door": "A heavy door with lots of hit points.",
	"brick_wall": "Made from furnace bricks. Very strong.",
	"glass_window": "A brick wall with a glass window.",
	"sandbags": "Cheap from sand, takes a lot of damage.",
	"spike_strip": "Hurts mutants walking over it.",
	"barbed_wire": "Slows mutants down and scratches them.",
	"landmine": "Blows up the first mutant that steps on it.",
	"spiked_pit": "Spikes at the bottom of a hole: dig one 1 m deep first.",
	"log_stakes": "Sharp logs that hold mutants back and hurt them.",
	"spikes": "A crafted barricade you put down (made at the workbench).",
	"electric_fence": "Shocks mutants. Needs power: a generator within 4 m or a cable.",
	"turret": "Shoots mutants up to 22 m away. Fill its ammo box with 9mm.",
	"floodlight": "Lights up the night. Needs power. Its beam shows you to mutants too.",
	"fire_pit": "Light at night; burns mutants that walk through it.",
	"generator": "Burns fuel cans to power fences, lights, turrets and machines.",
	"switch": "E turns power on a cable on and off.",
	"sawmill": "Logs into 5 wood each. Needs power. Comes by drone.",
	"crusher": "Crushes stone into cement. Needs power. Comes by drone.",
	"nail_press": "Presses scrap into nails. Needs power. Comes by drone.",
	"furnace": "Smelts scrap, clay and sand into plates, bricks and glass. Burns wood.",
	"well": "Fresh water. Dig the shaft first, then build it over the hole.",
	"purifier": "Turns well water into drinking bottles. Needs power. Comes by drone.",
	"pumpjack": "Pumps crude oil from an oil seep to sell at the market. Needs power. Comes by drone.",
	"sprinkler": "Sprays water round it from a pipe to the well.",
	"dew_collector": "Waters the ground 8 m round it every morning, no pipes.",
	"weather_station": "Most mornings rain falls 40 m round it.",
	"chest": "Storage. Next to a machine it catches what the machine makes.",
	"workbench": "Crafting: tools, bandages, kits, backpacks.",
	"landing_pad": "Where the drone lands your shop orders.",
	# Ready-made buildings
	"shelter": "One square with four walls, a door and a roof.",
	"cabin": "Two by two with a door, a window and a roof.",
	"long_cabin": "Three by three with windows on every side.",
	"platform": "A raised firing platform on pillars, half walls round it, a ladder up.",
	"watchtower": "A tall lookout with a ladder, half walls and a roof.",
	"gatehouse": "A gate with a walkway and gun slits on top.",
	"compound": "A walled yard with a gate and gun slits. The middle stays sand.",
	"bunker": "A strongpoint with gun slits and a metal door round a well shaft.",
}

const CARD := Vector2(232, 118)

var build_mode  # BuildMode
var inventory  # Inventory (what you carry, for the prices)
var shop  # Shop (which pieces still need a blueprint)
var category := 0
var _root: Control
var _grid: GridContainer
var _scroll: ScrollContainer
var _head: Label
var tabs: Array[Button] = []
## The cards on the open page: [type or prefab id, Button].
var cards: Array = []


func _ready() -> void:
	layer = 6
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.02, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	var col := UI.panel(_root, CARD.x * 3 + 210)
	col.add_theme_constant_override("separation", 8)
	UI.title(col, "Building manual", 24)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 4)
	side.custom_minimum_size = Vector2(190, 0)
	row.add_child(side)
	for i in CATEGORIES.size():
		var b := UI.button(side, "%d  %s" % [i + 1, CATEGORIES[i][1]], show_category.bind(i))
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(190, 36)
		b.add_theme_font_size_override("font_size", 14)
		tabs.append(b)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	row.add_child(right)
	_head = Label.new()
	_head.add_theme_font_size_override("font_size", 13)
	_head.modulate = Color(1, 1, 1, 0.75)
	_head.custom_minimum_size = Vector2(CARD.x * 3 + 12, 0)
	_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_head)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(CARD.x * 3 + 24, CARD.y * 3 + 12)
	right.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	_scroll.add_child(_grid)
	UI.note(col, "Click a card to build it.   1-8 category   T, Esc or Tab close")
	_root.visible = false


func is_open() -> bool:
	return _root.visible


## Opens on the category of the piece being built.
func open() -> void:
	_root.visible = true
	var cur := category_of(build_mode.current_type()) if build_mode and not build_mode.prefab_mode else CATEGORIES.size() - 1
	if build_mode and build_mode.prefab_mode:
		cur = category_index(READY)
	show_category(maxi(cur, 0))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if not _root.visible:
		return
	_root.visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Which category a piece is in (-1 if none).
static func category_of(type: String) -> int:
	for i in CATEGORIES.size():
		if type in CATEGORIES[i][2]:
			return i
	return -1


static func category_index(id: String) -> int:
	for i in CATEGORIES.size():
		if CATEGORIES[i][0] == id:
			return i
	return -1


## The price of a piece, each part with how much you carry: "4 wood (12)".
func cost_text(type: String) -> String:
	var parts: Array = []
	var cost: Dictionary = Building.PIECES[type].cost
	for item in cost:
		var have: int = inventory.count_of(item) if inventory else 0
		parts.append("%d %s (%d)" % [cost[item], Items.display_name(item).to_lower(), have])
	return ", ".join(parts)


## True when you have everything the piece costs in your pockets.
func can_afford(type: String) -> bool:
	if inventory == null:
		return false
	var cost: Dictionary = Building.PIECES[type].cost
	for item in cost:
		if inventory.count_of(item) < int(cost[item]):
			return false
	return true


func locked(type: String) -> bool:
	return shop != null and not shop.is_unlocked(type, Building.PIECES)


## The text on a piece's card.
func card_text(type: String) -> String:
	var t: String = Building.PIECES[type].name + "\n" + DESC.get(type, "") + "\n"
	if locked(type):
		t += "Needs its blueprint (shop, drone)"
	else:
		t += cost_text(type)
	return t


## The text on a ready-made building's card (prices in wood).
static func prefab_text(id: String) -> String:
	var cost: Dictionary = Building.prefab_cost(id, 0)
	var parts: Array = []
	for item in cost:
		parts.append("%d %s" % [cost[item], Items.display_name(item).to_lower()])
	return "%s\n%s\n%d pieces in wood: %s" % [Prefabs.display_name(id), DESC.get(id, ""), Prefabs.entries(id).size(), ", ".join(parts)]


func show_category(i: int) -> void:
	category = clampi(i, 0, CATEGORIES.size() - 1)
	for t in tabs.size():
		tabs[t].set_pressed_no_signal(t == category)
	UI.clear(_grid)
	cards.clear()
	var cat: Array = CATEGORIES[category]
	if cat[0] == READY:
		_head.text = "Whole buildings laid as a free blueprint; E at it builds it piece by piece from your pockets and chests."
		for id in Prefabs.ORDER:
			var b := _card(prefab_text(id), pick_prefab.bind(id))
			b.set_pressed_no_signal(build_mode != null and build_mode.prefab_mode and build_mode.current_prefab() == id)
			cards.append([id, b])
		var pb := _card("Pictures and materials\nSee every building drawn, and lay it in scrap, stone or concrete.\n[blueprint menu]", open_blueprints)
		cards.append(["", pb])
	else:
		_head.text = "%d pieces. Green: you carry enough. Grey: needs a blueprint first." % cat[2].size()
		for type in cat[2]:
			var b := _card(card_text(type), pick.bind(type))
			if locked(type):
				b.modulate = Color(0.6, 0.6, 0.6)
			elif can_afford(type):
				b.add_theme_color_override("font_color", Color(0.7, 1.0, 0.65))
			b.set_pressed_no_signal(build_mode != null and not build_mode.prefab_mode and build_mode.current_type() == type)
			cards.append([type, b])
	_scroll.scroll_vertical = 0


func _card(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.text = text
	b.custom_minimum_size = CARD
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(action)
	_grid.add_child(b)
	return b


## Picks a single piece (leaves ready-made mode) and closes.
func pick(type: String) -> void:
	var i: int = Building.ORDER.find(type)
	if i < 0 or build_mode == null:
		return
	if build_mode.prefab_mode:
		build_mode.toggle_prefabs()
	build_mode.cancel_carry()
	build_mode.select(i)
	close()
	picked.emit(type)


## Picks a ready-made building (goes to ready-made mode) and closes.
func pick_prefab(id: String) -> void:
	var i: int = Prefabs.ORDER.find(id)
	if i < 0 or build_mode == null:
		return
	if not build_mode.prefab_mode:
		build_mode.toggle_prefabs()
	build_mode.select(i)
	close()
	prefab_picked.emit(id)


func open_blueprints() -> void:
	if build_mode and not build_mode.prefab_mode:
		build_mode.toggle_prefabs()
	close()
	blueprints.emit()


func _process(_delta: float) -> void:
	# Build mode can end under the manual (you die): don't leave it up.
	if is_open() and (build_mode == null or not build_mode.active):
		close()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open() or get_tree().paused:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("inventory") or event.is_action_pressed("build_menu"):
		close()
	else:
		for i in CATEGORIES.size():
			if event.is_action_pressed("hotbar_%d" % (i + 1)):
				show_category(i)
				get_viewport().set_input_as_handled()
				return
		return
	get_viewport().set_input_as_handled()
