extends Control
## v2.23 item icons, drawn in code from a few flat shapes (no image files).
## One of these sits on each inventory, chest and hotbar slot: it draws the
## item's picture, a small stripe in its category's colour, the hotbar key,
## the count and a short name. Set `stack` (and `key`) and it redraws.

const Items = preload("res://scripts/items.gd")

## Stripe colour per category (Items.category).
const CATEGORY_COLORS := {
	"weapon": Color(0.85, 0.3, 0.25),
	"tool": Color(0.4, 0.65, 0.95),
	"ammo": Color(0.95, 0.65, 0.25),
	"supply": Color(0.45, 0.8, 0.4),
	"resource": Color(0.8, 0.7, 0.5),
}

## Which picture each item gets: item -> [shape, main colour, second colour].
## Items not listed fall back to their category's shape (see shape_of).
const LOOK := {
	"pipe": ["pipe", Color(0.55, 0.35, 0.22), Color(0.4, 0.25, 0.15)],
	"machete": ["blade", Color(0.8, 0.82, 0.85), Color(0.35, 0.22, 0.12)],
	"pistol": ["pistol", Color(0.25, 0.25, 0.27), Color(0.45, 0.3, 0.18)],
	"smg": ["smg", Color(0.22, 0.22, 0.24), Color(0.35, 0.35, 0.38)],
	"shotgun": ["long_gun", Color(0.3, 0.3, 0.32), Color(0.55, 0.32, 0.16)],
	"double_barrel": ["long_gun", Color(0.35, 0.33, 0.3), Color(0.5, 0.3, 0.14)],
	"rifle": ["rifle", Color(0.28, 0.28, 0.3), Color(0.5, 0.32, 0.16)],
	"assault_rifle": ["rifle", Color(0.2, 0.22, 0.2), Color(0.3, 0.33, 0.28)],
	"molotov": ["molotov", Color(0.45, 0.65, 0.3), Color(1.0, 0.55, 0.1)],
	"pipe_bomb": ["bomb", Color(0.45, 0.45, 0.48), Color(0.9, 0.8, 0.3)],
	"hammer": ["hammer", Color(0.55, 0.55, 0.6), Color(0.55, 0.36, 0.18)],
	"sledgehammer": ["sledge", Color(0.4, 0.4, 0.44), Color(0.55, 0.36, 0.18)],
	"shovel": ["shovel", Color(0.55, 0.55, 0.58), Color(0.55, 0.36, 0.18)],
	"steel_shovel": ["shovel", Color(0.8, 0.85, 0.9), Color(0.3, 0.3, 0.35)],
	"pickaxe": ["pick", Color(0.55, 0.55, 0.6), Color(0.55, 0.36, 0.18)],
	"axe": ["axe", Color(0.7, 0.72, 0.75), Color(0.55, 0.36, 0.18)],
	"metal_detector": ["detector", Color(0.3, 0.3, 0.32), Color(0.95, 0.8, 0.2)],
	"watering_can": ["can_water", Color(0.35, 0.6, 0.45), Color(0.3, 0.5, 0.4)],
	"cable": ["coil", Color(0.15, 0.15, 0.15), Color(0.9, 0.6, 0.2)],
	"water_pipe": ["tube", Color(0.4, 0.6, 0.8), Color(0.3, 0.45, 0.6)],
	"rope": ["coil", Color(0.75, 0.6, 0.35), Color(0.6, 0.45, 0.25)],
	"ammo_9mm": ["bullets", Color(0.85, 0.65, 0.25), Color(0.6, 0.6, 0.6)],
	"ammo_762": ["bullets", Color(0.85, 0.6, 0.2), Color(0.55, 0.45, 0.3)],
	"shells": ["shells", Color(0.8, 0.15, 0.12), Color(0.85, 0.7, 0.3)],
	"canned_food": ["can", Color(0.7, 0.7, 0.72), Color(0.85, 0.3, 0.2)],
	"water": ["bottle", Color(0.45, 0.7, 0.95), Color(0.2, 0.4, 0.8)],
	"fuel": ["jerrycan", Color(0.8, 0.15, 0.1), Color(0.3, 0.3, 0.3)],
	"crude_oil": ["barrel", Color(0.15, 0.15, 0.17), Color(0.4, 0.35, 0.2)],
	"bandage": ["bandage", Color(0.95, 0.95, 0.9), Color(0.85, 0.2, 0.2)],
	"medkit": ["medkit", Color(0.95, 0.95, 0.92), Color(0.85, 0.15, 0.15)],
	"backpack": ["bag", Color(0.55, 0.45, 0.3), Color(0.4, 0.32, 0.2)],
	"frame_backpack": ["bag", Color(0.35, 0.45, 0.3), Color(0.5, 0.5, 0.52)],
	"cooked_meat": ["meat", Color(0.6, 0.32, 0.15), Color(0.95, 0.9, 0.8)],
	"raw_meat": ["meat", Color(0.85, 0.3, 0.3), Color(0.95, 0.9, 0.85)],
	"flatbread": ["bread", Color(0.9, 0.75, 0.45), Color(0.7, 0.5, 0.25)],
	"stew": ["bowl", Color(0.6, 0.4, 0.2), Color(0.5, 0.45, 0.4)],
	"rotten_food": ["fruit", Color(0.4, 0.45, 0.2), Color(0.25, 0.3, 0.1)],
	"melon": ["fruit", Color(0.35, 0.65, 0.25), Color(0.2, 0.45, 0.15)],
	"dates": ["berries", Color(0.5, 0.25, 0.12), Color(0.35, 0.5, 0.2)],
	"dragon_fruit": ["fruit", Color(0.9, 0.25, 0.55), Color(0.4, 0.7, 0.3)],
	"prickly_pear": ["fruit", Color(0.85, 0.35, 0.3), Color(0.4, 0.6, 0.25)],
	"olives": ["berries", Color(0.35, 0.45, 0.2), Color(0.3, 0.5, 0.2)],
	"millet": ["grain", Color(0.9, 0.8, 0.45), Color(0.6, 0.55, 0.25)],
	"cotton": ["puff", Color(0.97, 0.97, 0.95), Color(0.5, 0.4, 0.25)],
	"flowers": ["flower", Color(1.0, 0.7, 0.1), Color(0.35, 0.6, 0.25)],
	"saffron": ["flower", Color(0.65, 0.4, 0.85), Color(0.95, 0.3, 0.1)],
	"reeds": ["reeds", Color(0.55, 0.65, 0.3), Color(0.45, 0.4, 0.25)],
	"fibre": ["reeds", Color(0.8, 0.75, 0.5), Color(0.65, 0.6, 0.4)],
	"wood": ["plank", Color(0.72, 0.52, 0.3), Color(0.55, 0.38, 0.2)],
	"log": ["log", Color(0.5, 0.33, 0.18), Color(0.8, 0.65, 0.4)],
	"stone": ["stone", Color(0.6, 0.58, 0.55), Color(0.45, 0.43, 0.4)],
	"sand": ["pile", Color(0.9, 0.78, 0.5), Color(0.75, 0.62, 0.38)],
	"clay": ["pile", Color(0.72, 0.42, 0.28), Color(0.6, 0.32, 0.2)],
	"cement": ["sack", Color(0.75, 0.75, 0.72), Color(0.5, 0.5, 0.5)],
	"scrap": ["scrap", Color(0.55, 0.5, 0.45), Color(0.65, 0.35, 0.2)],
	"metal_plate": ["plate", Color(0.7, 0.72, 0.76), Color(0.5, 0.52, 0.56)],
	"nails": ["nails", Color(0.7, 0.7, 0.72), Color(0.5, 0.5, 0.52)],
	"cloth": ["cloth", Color(0.85, 0.8, 0.65), Color(0.65, 0.6, 0.45)],
	"glass": ["glass", Color(0.65, 0.85, 0.9), Color(0.9, 0.97, 1.0)],
	"glass_pane": ["pane", Color(0.65, 0.85, 0.9), Color(0.55, 0.38, 0.2)],
	"brick": ["brick", Color(0.72, 0.35, 0.22), Color(0.85, 0.8, 0.7)],
	"spike_barricade": ["spikes", Color(0.6, 0.42, 0.22), Color(0.4, 0.4, 0.42)],
}

var stack: Dictionary = {}:
	set(v):
		stack = v
		queue_redraw()
## The hotbar key to print in the corner ("" for none).
var key := "":
	set(v):
		key = v
		queue_redraw()
## False hides the short name (the HUD hotbar is small).
var show_name := true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The shape an item is drawn with (see LOOK; seeds, kits and blueprints
## have their own; anything else gets a box).
static func shape_of(id: String) -> String:
	if LOOK.has(id):
		return LOOK[id][0]
	if id.begins_with("seed_"):
		return "seeds"
	if id.begins_with("kit_"):
		return "crate"
	if id.begins_with("bp_"):
		return "scroll"
	return "box"


static func colors_of(id: String) -> Array:
	if LOOK.has(id):
		return [LOOK[id][1], LOOK[id][2]]
	if id.begins_with("seed_"):
		return [Color(0.75, 0.6, 0.35), Color(0.35, 0.65, 0.3)]
	if id.begins_with("kit_"):
		return [Color(0.6, 0.45, 0.25), Color(0.25, 0.25, 0.25)]
	if id.begins_with("bp_"):
		return [Color(0.35, 0.55, 0.85), Color(0.9, 0.95, 1.0)]
	return [Color(0.6, 0.55, 0.45), Color(0.4, 0.35, 0.3)]


func _draw() -> void:
	var font := get_theme_default_font()
	var w := size.x
	var h := size.y
	if not stack.is_empty():
		var item: String = stack.get("item", "")
		var cat := Items.category(item)
		draw_rect(Rect2(2, 2, w - 4, 3), CATEGORY_COLORS.get(cat, Color.WHITE))
		# The picture: a square box over the name line.
		var name_h := 13.0 if show_name else 0.0
		var side := minf(w - 8.0, h - 8.0 - name_h)
		var box := Rect2((w - side) * 0.5, 5.0 + (h - 8.0 - name_h - side) * 0.5, side, side)
		var c := colors_of(item)
		draw_item(self, shape_of(item), box, c[0], c[1])
		var n := int(stack.get("count", 1))
		if n > 1:
			var t := "x%d" % n
			var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_string_outline(font, Vector2(w - tw - 4, h - name_h - 4), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.85))
			draw_string(font, Vector2(w - tw - 4, h - name_h - 4), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 0.9))
		if show_name:
			draw_string(font, Vector2(3, h - 4), fit_text(font, Items.display_name(item), w - 6, 10), HORIZONTAL_ALIGNMENT_CENTER, w - 6, 10, Color(0.95, 0.92, 0.85))
	if key != "":
		draw_string_outline(font, Vector2(4, 16), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(4, 16), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.9, 0.6))


## `text` cut short with "…" to fit `width` px at font size `fs`.
static func fit_text(font: Font, text: String, width: float, fs: int) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
		return text
	var t := text
	while t.length() > 1 and font.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		t = t.left(t.length() - 1)
	return t.strip_edges() + "…"


## Draws a picture of shape `shape` into rect `r` on canvas item `ci`. Points
## are given as fractions of the box (0..1), so one drawing fits any size.
static func draw_item(ci: CanvasItem, shape: String, r: Rect2, a: Color, b: Color) -> void:
	var p := func(x: float, y: float) -> Vector2: return r.position + Vector2(x, y) * r.size
	var rect := func(x: float, y: float, rw: float, rh: float, col: Color) -> void:
		ci.draw_rect(Rect2(p.call(x, y), Vector2(rw, rh) * r.size), col)
	var poly := func(pts: Array, col: Color) -> void:
		var arr := PackedVector2Array()
		for q in pts:
			arr.append(p.call(q[0], q[1]))
		ci.draw_colored_polygon(arr, col)
	var line := func(x1: float, y1: float, x2: float, y2: float, wd: float, col: Color) -> void:
		ci.draw_line(p.call(x1, y1), p.call(x2, y2), col, maxf(wd * r.size.x, 1.0))
	var circ := func(x: float, y: float, rad: float, col: Color) -> void:
		ci.draw_circle(p.call(x, y), rad * r.size.x, col)
	var dark := a.darkened(0.35)
	match shape:
		"pipe":
			line.call(0.18, 0.82, 0.82, 0.18, 0.16, a)
			line.call(0.7, 0.3, 0.82, 0.18, 0.2, b)
		"blade":
			poly.call([[0.2, 0.8], [0.75, 0.15], [0.88, 0.2], [0.35, 0.82]], a)
			line.call(0.1, 0.92, 0.28, 0.74, 0.12, b)
		"pistol":
			rect.call(0.15, 0.3, 0.7, 0.18, a)
			poly.call([[0.55, 0.45], [0.75, 0.45], [0.7, 0.85], [0.5, 0.85]], b)
			rect.call(0.15, 0.27, 0.06, 0.05, a)
		"smg":
			rect.call(0.08, 0.35, 0.8, 0.16, a)
			rect.call(0.5, 0.5, 0.1, 0.32, b)
			rect.call(0.68, 0.5, 0.12, 0.2, a)
			rect.call(0.85, 0.38, 0.1, 0.06, a)
		"long_gun":
			rect.call(0.04, 0.38, 0.62, 0.1, a)
			rect.call(0.04, 0.48, 0.5, 0.07, dark)
			poly.call([[0.6, 0.36], [0.96, 0.5], [0.96, 0.66], [0.62, 0.55]], b)
		"rifle":
			rect.call(0.02, 0.42, 0.6, 0.08, a)
			rect.call(0.32, 0.3, 0.24, 0.08, Color(0.15, 0.15, 0.15))
			poly.call([[0.58, 0.4], [0.97, 0.5], [0.97, 0.66], [0.6, 0.56]], b)
			rect.call(0.5, 0.5, 0.06, 0.18, a)
		"molotov":
			poly.call([[0.35, 0.45], [0.65, 0.45], [0.7, 0.9], [0.3, 0.9]], a)
			rect.call(0.43, 0.25, 0.14, 0.22, a)
			poly.call([[0.5, 0.02], [0.62, 0.22], [0.5, 0.28], [0.38, 0.22]], b)
		"bomb":
			rect.call(0.2, 0.35, 0.6, 0.38, a)
			rect.call(0.16, 0.33, 0.1, 0.42, dark)
			rect.call(0.74, 0.33, 0.1, 0.42, dark)
			line.call(0.5, 0.35, 0.62, 0.15, 0.04, b)
			circ.call(0.64, 0.12, 0.05, Color(1.0, 0.6, 0.1))
		"hammer":
			line.call(0.25, 0.9, 0.62, 0.32, 0.1, b)
			poly.call([[0.4, 0.22], [0.66, 0.05], [0.88, 0.35], [0.62, 0.5]], a)
		"sledge":
			line.call(0.2, 0.92, 0.6, 0.35, 0.09, b)
			poly.call([[0.38, 0.25], [0.68, 0.02], [0.98, 0.4], [0.68, 0.62]], a)
		"shovel":
			line.call(0.2, 0.18, 0.6, 0.6, 0.08, b)
			line.call(0.1, 0.18, 0.3, 0.12, 0.08, b)
			poly.call([[0.52, 0.62], [0.68, 0.48], [0.92, 0.72], [0.82, 0.92], [0.66, 0.85]], a)
		"pick":
			line.call(0.5, 0.95, 0.5, 0.25, 0.08, b)
			poly.call([[0.05, 0.38], [0.5, 0.15], [0.95, 0.38], [0.5, 0.26]], a)
		"axe":
			line.call(0.3, 0.92, 0.6, 0.12, 0.08, b)
			poly.call([[0.52, 0.18], [0.9, 0.1], [0.88, 0.5], [0.58, 0.38]], a)
		"detector":
			line.call(0.7, 0.08, 0.35, 0.78, 0.07, a)
			ci.draw_arc(p.call(0.3, 0.86), 0.16 * r.size.x, 0.0, TAU, 16, b, maxf(0.06 * r.size.x, 1.0))
			rect.call(0.62, 0.18, 0.16, 0.1, b)
		"can_water":
			rect.call(0.22, 0.4, 0.46, 0.45, a)
			line.call(0.66, 0.5, 0.92, 0.28, 0.08, b)
			ci.draw_arc(p.call(0.45, 0.4), 0.17 * r.size.x, PI, TAU, 10, b, maxf(0.06 * r.size.x, 1.0))
		"coil":
			for k in 3:
				ci.draw_arc(p.call(0.5, 0.52), (0.36 - k * 0.1) * r.size.x, 0.0, TAU, 20, a if k % 2 == 0 else b, maxf(0.07 * r.size.x, 1.0))
		"tube":
			rect.call(0.1, 0.38, 0.8, 0.24, a)
			rect.call(0.05, 0.33, 0.12, 0.34, b)
			rect.call(0.83, 0.33, 0.12, 0.34, b)
		"bullets", "shells":
			for k in 3:
				var x := 0.18 + k * 0.24
				rect.call(x, 0.35, 0.16, 0.5, b if shape == "bullets" else a)
				if shape == "bullets":
					poly.call([[x, 0.35], [x + 0.08, 0.12], [x + 0.16, 0.35]], a)
				else:
					rect.call(x, 0.7, 0.16, 0.15, b)
		"can":
			rect.call(0.25, 0.2, 0.5, 0.65, a)
			rect.call(0.25, 0.38, 0.5, 0.28, b)
			ci.draw_line(p.call(0.25, 0.2), p.call(0.75, 0.2), dark, 2.0)
		"bottle":
			poly.call([[0.32, 0.38], [0.68, 0.38], [0.68, 0.92], [0.32, 0.92]], a)
			poly.call([[0.42, 0.18], [0.58, 0.18], [0.68, 0.38], [0.32, 0.38]], a)
			rect.call(0.42, 0.08, 0.16, 0.1, b)
			rect.call(0.32, 0.55, 0.36, 0.18, b)
		"jerrycan":
			rect.call(0.22, 0.25, 0.56, 0.65, a)
			rect.call(0.6, 0.12, 0.12, 0.14, b)
			line.call(0.3, 0.35, 0.7, 0.8, 0.05, dark)
			line.call(0.7, 0.35, 0.3, 0.8, 0.05, dark)
		"barrel":
			rect.call(0.24, 0.12, 0.52, 0.78, a)
			rect.call(0.24, 0.3, 0.52, 0.05, b)
			rect.call(0.24, 0.66, 0.52, 0.05, b)
		"bandage":
			circ.call(0.5, 0.5, 0.34, a)
			circ.call(0.5, 0.5, 0.12, a.darkened(0.15))
			rect.call(0.72, 0.42, 0.22, 0.16, a)
		"medkit":
			rect.call(0.12, 0.25, 0.76, 0.6, a)
			rect.call(0.38, 0.15, 0.24, 0.1, dark)
			rect.call(0.44, 0.37, 0.12, 0.36, b)
			rect.call(0.32, 0.49, 0.36, 0.12, b)
		"bag":
			poly.call([[0.25, 0.3], [0.75, 0.3], [0.82, 0.9], [0.18, 0.9]], a)
			rect.call(0.3, 0.55, 0.4, 0.22, b)
			ci.draw_arc(p.call(0.5, 0.3), 0.15 * r.size.x, PI, TAU, 10, b, maxf(0.06 * r.size.x, 1.0))
		"meat":
			poly.call([[0.15, 0.5], [0.35, 0.25], [0.7, 0.3], [0.75, 0.6], [0.45, 0.8], [0.2, 0.72]], a)
			line.call(0.65, 0.55, 0.9, 0.82, 0.08, b)
			circ.call(0.92, 0.85, 0.06, b)
		"bread":
			poly.call([[0.1, 0.6], [0.2, 0.38], [0.5, 0.3], [0.8, 0.38], [0.9, 0.6], [0.5, 0.72]], a)
			line.call(0.35, 0.45, 0.4, 0.58, 0.04, b)
			line.call(0.55, 0.42, 0.6, 0.56, 0.04, b)
		"bowl":
			rect.call(0.15, 0.42, 0.7, 0.08, a.lightened(0.2))
			poly.call([[0.12, 0.48], [0.88, 0.48], [0.7, 0.82], [0.3, 0.82]], b)
			line.call(0.4, 0.35, 0.45, 0.15, 0.03, Color(0.9, 0.9, 0.9, 0.6))
			line.call(0.58, 0.35, 0.6, 0.15, 0.03, Color(0.9, 0.9, 0.9, 0.6))
		"fruit":
			circ.call(0.5, 0.56, 0.32, a)
			line.call(0.5, 0.26, 0.58, 0.12, 0.05, b)
			poly.call([[0.55, 0.2], [0.8, 0.12], [0.68, 0.28]], b)
		"berries":
			for q in [[0.38, 0.45], [0.62, 0.45], [0.5, 0.68], [0.3, 0.7], [0.7, 0.7]]:
				circ.call(q[0], q[1], 0.12, a)
			line.call(0.5, 0.15, 0.5, 0.35, 0.04, b)
		"grain":
			line.call(0.5, 0.95, 0.5, 0.2, 0.04, b)
			for k in 5:
				circ.call(0.42 + (k % 2) * 0.16, 0.25 + k * 0.11, 0.08, a)
		"puff":
			for q in [[0.38, 0.45], [0.62, 0.45], [0.5, 0.3], [0.5, 0.58]]:
				circ.call(q[0], q[1], 0.17, a)
			line.call(0.5, 0.7, 0.5, 0.95, 0.05, b)
		"flower":
			line.call(0.5, 0.55, 0.5, 0.95, 0.05, Color(0.35, 0.6, 0.25))
			for k in 6:
				var ang := k * TAU / 6.0
				circ.call(0.5 + cos(ang) * 0.18, 0.38 + sin(ang) * 0.18, 0.12, a)
			circ.call(0.5, 0.38, 0.1, b)
		"reeds":
			for k in 4:
				line.call(0.25 + k * 0.17, 0.95, 0.2 + k * 0.2, 0.1 + (k % 2) * 0.12, 0.05, a if k % 2 == 0 else b)
		"seeds":
			poly.call([[0.2, 0.3], [0.8, 0.3], [0.85, 0.9], [0.15, 0.9]], a)
			rect.call(0.2, 0.28, 0.6, 0.06, a.darkened(0.25))
			poly.call([[0.5, 0.75], [0.3, 0.5], [0.5, 0.45]], b)
			poly.call([[0.5, 0.75], [0.7, 0.5], [0.5, 0.45]], b.darkened(0.15))
		"plank":
			for k in 3:
				rect.call(0.1, 0.25 + k * 0.2, 0.8, 0.16, a if k % 2 == 0 else b)
		"log":
			rect.call(0.15, 0.32, 0.6, 0.36, a)
			circ.call(0.75, 0.5, 0.18, b)
			ci.draw_arc(p.call(0.75, 0.5), 0.09 * r.size.x, 0.0, TAU, 12, a, 1.5)
		"stone":
			poly.call([[0.15, 0.65], [0.25, 0.3], [0.55, 0.18], [0.85, 0.38], [0.88, 0.7], [0.55, 0.85]], a)
			poly.call([[0.55, 0.18], [0.85, 0.38], [0.6, 0.45]], b)
		"pile":
			poly.call([[0.05, 0.85], [0.3, 0.45], [0.5, 0.3], [0.7, 0.45], [0.95, 0.85]], a)
			poly.call([[0.5, 0.3], [0.7, 0.45], [0.95, 0.85], [0.6, 0.85]], b)
		"sack":
			poly.call([[0.2, 0.3], [0.8, 0.3], [0.88, 0.9], [0.12, 0.9]], a)
			rect.call(0.3, 0.15, 0.4, 0.15, b)
			rect.call(0.3, 0.52, 0.4, 0.18, b)
		"scrap":
			poly.call([[0.1, 0.55], [0.3, 0.2], [0.55, 0.3], [0.9, 0.2], [0.8, 0.7], [0.45, 0.85]], a)
			poly.call([[0.55, 0.3], [0.9, 0.2], [0.8, 0.55]], b)
			circ.call(0.35, 0.55, 0.05, dark)
		"plate":
			poly.call([[0.1, 0.65], [0.35, 0.3], [0.9, 0.3], [0.65, 0.65]], a)
			poly.call([[0.1, 0.65], [0.65, 0.65], [0.65, 0.75], [0.1, 0.75]], b)
			poly.call([[0.65, 0.65], [0.9, 0.3], [0.9, 0.4], [0.65, 0.75]], dark)
		"nails":
			for k in 3:
				var x := 0.25 + k * 0.22
				line.call(x, 0.25, x + 0.05, 0.88, 0.06, a)
				line.call(x - 0.07, 0.25, x + 0.07, 0.25, 0.07, b)
		"cloth":
			poly.call([[0.15, 0.4], [0.75, 0.3], [0.88, 0.75], [0.25, 0.85]], a)
			line.call(0.2, 0.55, 0.82, 0.48, 0.03, b)
			line.call(0.22, 0.7, 0.86, 0.62, 0.03, b)
		"glass":
			poly.call([[0.2, 0.75], [0.35, 0.25], [0.8, 0.3], [0.7, 0.8]], Color(a, 0.85))
			line.call(0.4, 0.35, 0.5, 0.6, 0.04, b)
		"pane":
			rect.call(0.15, 0.15, 0.7, 0.7, b)
			rect.call(0.22, 0.22, 0.56, 0.56, a)
			line.call(0.3, 0.6, 0.5, 0.3, 0.04, Color(1, 1, 1, 0.8))
		"brick":
			for k in 3:
				var off := 0.0 if k % 2 == 0 else 0.15
				rect.call(0.08 + off, 0.22 + k * 0.2, 0.36, 0.16, a)
				rect.call(0.48 + off, 0.22 + k * 0.2, 0.36 - off, 0.16, a)
		"spikes":
			line.call(0.1, 0.85, 0.85, 0.15, 0.08, a)
			line.call(0.15, 0.15, 0.9, 0.85, 0.08, a)
			line.call(0.1, 0.6, 0.9, 0.6, 0.06, b)
		"crate":
			rect.call(0.12, 0.22, 0.76, 0.66, a)
			ci.draw_rect(Rect2(p.call(0.12, 0.22), Vector2(0.76, 0.66) * r.size), dark, false, 2.0)
			line.call(0.12, 0.22, 0.88, 0.88, 0.05, dark)
			rect.call(0.4, 0.45, 0.2, 0.2, b)
		"scroll":
			rect.call(0.15, 0.2, 0.7, 0.62, a)
			for k in 3:
				line.call(0.25, 0.35 + k * 0.15, 0.75, 0.35 + k * 0.15, 0.03, b)
		_:
			rect.call(0.2, 0.25, 0.6, 0.55, a)
			rect.call(0.2, 0.25, 0.6, 0.12, b)
