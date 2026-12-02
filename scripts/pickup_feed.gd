extends Control
## v2.23.2: the message feed on the right of the HUD ("+3 Scrap metal",
## "Bought nails", "Stone wall was destroyed!"). Each line is a small card
## that slides in from the right, waits, then fades and slides out; older
## cards glide up to make room. An item gain gets the item's drawn icon, and
## the same gain again while its card is up adds to it ("+2 Wood" twice is
## "+4 Wood") with a little bump instead of a second card. Repeated plain
## lines count up ("Repaired wall  x3"). Losses and breakages are red.
## Animated in step() from _process (no tweens), so tests can drive it.

const Items = preload("res://scripts/items.gd")
const ItemIcon = preload("res://scripts/item_icon.gd")

const MAX_CARDS := 6        # cards up at once; the oldest leaves early past this
const HOLD := 3.0           # s a card stays (reset when it is added to)
const IN_TIME := 0.22       # s to slide in
const OUT_TIME := 0.45      # s to fade out
const SLIDE := 70.0         # px a card slides in from / out to the right
const ROW_H := 30.0
const GAP := 4.0
const FONT_SIZE := 17
const MAX_WIDTH := 560.0    # longer lines are cut with "…"
const GLIDE_RATE := 26.0    # how fast cards move to their row (1/s)
const BUMP_TIME := 0.3

const KIND_COLORS := {
	"gain": Color(0.55, 0.9, 0.45),
	"alert": Color(1.0, 0.38, 0.28),
	"info": Color(0.95, 0.75, 0.4),
}


## One card. `text` is the line as given (without the count), so callers and
## tests can still read what was said.
class Card extends Control:
	var text := ""
	var item := ""        # item id for a "+N Name" gain ("" if none)
	var amount := 0       # N for a gain
	var count := 1        # how many times a plain line came
	var kind := "info"
	var age := 0.0        # s since it came in
	var hold := 0.0       # s left before it starts to leave
	var out := 0.0        # 0..1 through leaving
	var bump := 0.0       # s left of the bump after it was added to
	var row_y := -1.0     # where it is drawn (glides to its row)
	var width := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func label() -> String:
		if item != "":
			return "+%d %s" % [amount, Items.display_name(item)]
		return text

	func leaving() -> bool:
		return hold <= 0.0 and age >= IN_TIME

	func _draw() -> void:
		var font := get_theme_default_font()
		var h := size.y
		var accent: Color = KIND_COLORS.get(kind, Color.WHITE)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.09, 0.06, 0.035, 0.72)
		bg.set_corner_radius_all(4)
		if bump > 0.0:
			bg.bg_color = bg.bg_color.lerp(accent.darkened(0.4), 0.35 * bump / BUMP_TIME)
		draw_style_box(bg, Rect2(Vector2.ZERO, size))
		draw_rect(Rect2(0, 3, 3, h - 6), accent)
		var x := 9.0
		if item != "":
			var side := h - 6.0
			var c := ItemIcon.colors_of(item)
			ItemIcon.draw_item(self, ItemIcon.shape_of(item), Rect2(x, 3, side, side), c[0], c[1])
			x += side + 6.0
		var base_y := h * 0.5 + FONT_SIZE * 0.36
		var main_col := Color(0.88, 1.0, 0.78) if kind == "gain" else (Color(1.0, 0.82, 0.76) if kind == "alert" else Color(1.0, 0.96, 0.88))
		var extra := ("  x%d" % count) if count > 1 else ""
		var extra_w := font.get_string_size(extra, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x if extra != "" else 0.0
		var t := ItemIcon.fit_text(font, label(), size.x - x - 8.0 - extra_w, FONT_SIZE)
		draw_string_outline(font, Vector2(x, base_y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 4, Color(0.12, 0.06, 0.02, 0.9))
		draw_string(font, Vector2(x, base_y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, main_col)
		if extra != "":
			var tx := x + font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
			draw_string_outline(font, Vector2(tx, base_y), extra, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 4, Color(0.12, 0.06, 0.02, 0.9))
			draw_string(font, Vector2(tx, base_y), extra, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, accent)


static var _by_name: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The item an "+N Name" line is about ("" if the name is no item's).
static func item_named(name: String) -> String:
	if _by_name.is_empty():
		for id in Items.ITEMS:
			_by_name[Items.display_name(id).to_lower()] = id
	return _by_name.get(name.strip_edges().to_lower(), "")


## "gain" for "+N ..." lines, "alert" for losses and breakages, else "info".
static func kind_of(line: String) -> String:
	if line.begins_with("+"):
		return "gain"
	var l := line.to_lower()
	for w in ["destroyed", "collapsed", "no room", "broke", "lost "]:
		if l.contains(w):
			return "alert"
	return "info"


## Shows each line as a card (or adds it to a card already up).
func push(lines: Array) -> void:
	for raw in lines:
		var line := String(raw)
		if line == "":
			continue
		var item := ""
		var amount := 0
		if line.begins_with("+"):
			var sp := line.find(" ")
			if sp > 1 and line.substr(1, sp - 1).is_valid_int():
				item = item_named(line.substr(sp + 1))
				amount = int(line.substr(1, sp - 1))
		var card: Card = _find(line, item)
		if card != null:
			if item != "":
				card.amount += amount
			else:
				card.count += 1
			card.hold = HOLD
			card.out = 0.0
			card.bump = BUMP_TIME
			move_child(card, -1)
		else:
			card = Card.new()
			card.text = line
			card.item = item
			card.amount = amount
			card.kind = kind_of(line)
			card.hold = HOLD
			card.modulate.a = 0.0
			add_child(card)
		_measure(card)
		card.queue_redraw()
	_trim()


## A card still up for the same item gain or the same plain line.
func _find(line: String, item: String) -> Card:
	for c in get_children():
		var card := c as Card
		if card == null or card.out >= 1.0:
			continue
		if item != "" and card.item == item:
			return card
		if item == "" and card.item == "" and card.text == line:
			return card
	return null


func _measure(card: Card) -> void:
	var font := get_theme_default_font()
	var w := 9.0 + 10.0 + font.get_string_size(card.label(), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	if card.item != "":
		w += ROW_H
	if card.count > 1:
		w += font.get_string_size("  x%d" % card.count, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	card.width = minf(ceilf(w), MAX_WIDTH)
	card.size = Vector2(card.width, ROW_H)


## Past MAX_CARDS the oldest cards start leaving; far past it they go at once.
func _trim() -> void:
	var staying: Array = []
	for c in get_children():
		if c is Card and not (c as Card).leaving():
			staying.append(c)
	# Runs once per push; at most a dozen cards.
	for i in maxi(0, staying.size() - MAX_CARDS):
		(staying[i] as Card).hold = 0.0
		(staying[i] as Card).age = maxf((staying[i] as Card).age, IN_TIME)
	while get_child_count() > MAX_CARDS * 2:
		var old := get_child(0)
		remove_child(old)
		old.queue_free()


func _process(delta: float) -> void:
	step(delta)


## Moves every card on by delta seconds: slide in, wait, fade out, glide to
## its row (the newest at the bottom). Runs every frame over at most 12 cards.
func step(delta: float) -> void:
	var cards: Array = get_children().filter(func(c): return c is Card)
	var row := 0
	for i in range(cards.size() - 1, -1, -1):
		var card: Card = cards[i]
		card.age += delta
		if card.age >= IN_TIME:
			if card.hold > 0.0:
				card.hold -= delta
			else:
				card.out = minf(1.0, card.out + delta / OUT_TIME)
		card.bump = maxf(0.0, card.bump - delta)
		if card.out >= 1.0:
			remove_child(card)
			card.queue_free()
			continue
		var target := size.y - (row + 1) * (ROW_H + GAP)
		row += 1
		if card.row_y < 0.0:
			card.row_y = target
		else:
			card.row_y = lerpf(card.row_y, target, 1.0 - exp(-GLIDE_RATE * delta))
			if absf(card.row_y - target) < 0.3:
				card.row_y = target
		var t_in := clampf(card.age / IN_TIME, 0.0, 1.0)
		var e_in := 1.0 - pow(1.0 - t_in, 3.0)
		var e_out := card.out * card.out
		card.position = Vector2(size.x - card.width + SLIDE * (1.0 - e_in) + SLIDE * 0.5 * e_out, card.row_y)
		card.modulate.a = e_in * (1.0 - card.out)
		var b := card.bump / BUMP_TIME
		card.pivot_offset = Vector2(card.width, ROW_H * 0.5)
		card.scale = Vector2.ONE * (1.0 + 0.12 * sin(b * PI))
		if card.bump > 0.0 or card.out > 0.0:
			card.queue_redraw()
