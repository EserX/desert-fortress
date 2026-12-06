extends Control
## v2.23.6: the build-mode card above the hotbar. Before, build mode showed
## three or four lines of plain green text, with the keys as "[R] turn 90°"
## running into the health bars on a small screen. Now:
## - a dark card with the piece in amber on top, and each cost that your
##   pockets can't pay ("3 wood (1)") in red;
## - the lines under it (a line's length, support, a turret's reach) in pale
##   green, and the reason you can't build here in red, with a small shake
##   when it first shows up;
## - the keys as key caps in chips that wrap into rows to fit the screen, and
##   a cap pushes down when you press its key (R, Z, X, G, T);
## - it fades and rises in when you open build mode and fades out (keeping its
##   words) when you close it; a new piece fades its title up with a small
##   pop; the card glides to its new size when lines come and go.
## The card's anchor is the middle of its bottom edge. Animated in step() from
## _process (no tweens), so tests drive it frame by frame.

const KeyCaps = preload("res://scripts/key_caps.gd")

const TITLE_FONT := 20
const FONT := 17
const CAP_FONT := 14
const CAP_H := 21.0
const LINE_H := 25.0
const TITLE_H := 29.0
const ROW_H := 28.0
const PAD_X := 16.0
const PAD_Y := 9.0
const RULE_GAP := 8.0         # px between the info lines and the key rows
const MAX_WIDTH := 920.0      # px, before the screen makes it narrower
const SIDE_ROOM := 270.0      # px kept clear each side (the need bars, the feed)
const MIN_WIDTH := 480.0
const RISE := 14.0            # px the card rises while it comes in
const IN_TIME := 0.18         # s to come in (and to go out)
const SWAP_TIME := 0.22       # s for a new piece's title to fade up
const SHAKE_TIME := 0.3       # s the "can't build here" line shakes
const PRESS_TIME := 0.16      # s a pressed cap stays down
const GLIDE_RATE := 20.0      # how fast the card glides to a new size (1/s)
const SIZES := {"font": FONT, "cap_font": CAP_FONT, "cap_h": CAP_H, "cap_pad": 6.0, "gap": 16.0, "space": 6.0}

const INK := Color(0.82, 0.97, 0.78)
const TITLE_INK := Color(1.0, 0.84, 0.5)
const SHORT_INK := Color(1.0, 0.42, 0.32)   # a cost your pockets can't pay
const BLOCKED_INK := Color(1.0, 0.5, 0.4)

## "3 wood (20)": three needed, twenty in your pockets.
static var _cost_re: RegEx

## The status asked for now ("" when build mode is off). What is drawn may
## still be the old words while the card fades out.
var text := ""
var reason := ""              # the "can't build here" line, "" when you can
var vis := 0.0                # 0..1: how far the card has come in
var swap := 0.0               # s left of the title fading up
var shake := 0.0              # s left of the reason line's shake
var box := Vector2.ZERO       # drawn size (glides to the size of the words)
var max_width := MAX_WIDTH    # set from the screen in _fit_width()
var title_segs: Array = []    # [{s, short: bool}]
var info: Array = []          # lines between the title and the keys
var keys: Array = []          # chips from key_caps.chips()
var _rows: Dictionary = {}    # key_caps.layout() of `keys`
var _drawn := ""
var base_y := 0.0             # px from the anchor (the HUD: just above the hotbar)
var _press: Dictionary = {}   # cap name -> s left pushed down


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Splits the title into plain words and costs you are short of:
## "BUILD: Wall   3 wood (20), 3 nails (1)" marks "3 nails (1)".
static func title_parts(title: String) -> Array:
	if _cost_re == null:
		_cost_re = RegEx.new()
		_cost_re.compile("(\\d+) [^,()]+? \\((\\d+)\\)")
	var out: Array = []
	var at := 0
	for m in _cost_re.search_all(title):
		var short := int(m.get_string(2)) < int(m.get_string(1))
		if not short:
			continue
		if m.get_start() > at:
			out.append({"s": title.substr(at, m.get_start() - at), "short": false})
		out.append({"s": m.get_string(), "short": true})
		at = m.get_end()
	if at < title.length():
		out.append({"s": title.substr(at), "short": false})
	return out


## The title with its numbers taken out (turning a piece or paying for one
## doesn't count as a new piece).
static func shape_of(t: String) -> String:
	var s := ""
	for ch in t:
		if not (ch >= "0" and ch <= "9"):
			s += ch
	return s


## Shows build mode's status (its last line holds the keys); `why` is the
## reason you can't build here ("" if you can). "" hides the card.
func set_status(t: String, why: String = "") -> void:
	if t == text and why == reason:
		return
	var old_title := title_text()
	var old_reason := reason
	text = t
	reason = why
	if t == "":
		return  # fades out with the old words (step)
	_use(t)
	if vis > 0.0 and old_title != "" and shape_of(title_text()) != shape_of(old_title):
		swap = SWAP_TIME
	if why != "" and why != old_reason and vis > 0.0:
		shake = SHAKE_TIME


## The title line drawn now.
func title_text() -> String:
	var s := ""
	for seg in title_segs:
		s += seg.s
	return s


## Pushes down every cap that `key` ("R", "Z") is on, if any.
func press(key: String) -> void:
	if text == "":
		return
	for chip in keys:
		if chip.key != "" and KeyCaps.cap_has(chip.key, key):
			_press[chip.key] = PRESS_TIME
			queue_redraw()


## True while the cap named `cap` ("Z/X") is pushed down.
func is_pressed(cap: String) -> bool:
	return _press.get(cap, 0.0) > 0.0


## The number of key rows (after wrapping to fit).
func key_rows() -> int:
	return _rows.get("rows", []).size()


## The size the card wants for the words drawn now.
func content_size() -> Vector2:
	var font := get_theme_default_font()
	var w := 0.0
	w = maxf(w, font.get_string_size(title_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_FONT).x)
	for line in info:
		w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x)
	for rw in _rows.get("widths", []):
		w = maxf(w, rw)
	var h := TITLE_H + info.size() * LINE_H
	if key_rows() > 0:
		h += RULE_GAP + key_rows() * ROW_H
	return Vector2(w + PAD_X * 2.0, h + PAD_Y * 2.0)


func _use(t: String) -> void:
	_drawn = t
	_fit_width()
	var lines := t.split("\n")
	var key_line := ""
	if lines.size() > 1 and lines[-1].contains("["):
		key_line = lines[-1]
		lines.remove_at(lines.size() - 1)
	title_segs = title_parts(lines[0] if lines.size() > 0 else "")
	info = []
	for i in range(1, lines.size()):
		info.append(lines[i])
	keys = KeyCaps.chips(key_line)
	_rows = KeyCaps.layout(get_theme_default_font(), keys, max_width, SIZES)
	if box == Vector2.ZERO or vis <= 0.0:
		box = content_size()
	queue_redraw()


## Keeps the card clear of the need bars and the message feed on a small screen.
func _fit_width() -> void:
	max_width = MAX_WIDTH
	if is_inside_tree():
		var w := get_viewport_rect().size.x
		if w > 0.0:
			max_width = clampf(w - SIDE_ROOM * 2.0, MIN_WIDTH, MAX_WIDTH)


func _process(delta: float) -> void:
	step(delta)


## Moves the card on by delta seconds: in or out, the size glide, the title
## fade, the shake and pushed caps.
func step(delta: float) -> void:
	var want := 1.0 if text != "" else 0.0
	var old_vis := vis
	vis = move_toward(vis, want, delta / IN_TIME)
	if vis <= 0.0 and text == "" and _drawn != "":
		_drawn = ""
		title_segs = []
		info = []
		keys = []
		_rows = {}
		_press.clear()
		box = Vector2.ZERO
	swap = maxf(0.0, swap - delta)
	shake = maxf(0.0, shake - delta)
	var target := content_size() if _drawn != "" else box
	var moving := box.distance_to(target) > 0.3
	box = box.lerp(target, 1.0 - exp(-GLIDE_RATE * delta)) if moving else target
	# A few caps at most.
	for k in _press.keys():
		_press[k] = maxf(0.0, _press[k] - delta)
		if _press[k] <= 0.0:
			_press.erase(k)
	var e := 1.0 - pow(1.0 - vis, 3.0)
	modulate.a = e
	offset_left = 0.0
	offset_right = 0.0
	offset_top = base_y + RISE * (1.0 - e)
	offset_bottom = offset_top
	scale = Vector2.ONE * (0.97 + 0.03 * e)
	if moving or swap > 0.0 or shake > 0.0 or old_vis != vis or not _press.is_empty():
		queue_redraw()


## Title scale for the pop when a new piece is picked: 1 at rest.
func title_pop() -> float:
	if swap <= 0.0:
		return 1.0
	var t := 1.0 - swap / SWAP_TIME
	return 1.0 + 0.08 * sin(t * PI) * (1.0 - t)


## Sideways px of the reason line's shake now.
func shake_offset() -> float:
	if shake <= 0.0:
		return 0.0
	var t := 1.0 - shake / SHAKE_TIME
	return sin(t * PI * 6.0) * 5.0 * (1.0 - t)


func _draw() -> void:
	if _drawn == "":
		return
	var font := get_theme_default_font()
	var r := Rect2(-box.x * 0.5, -box.y, box.x, box.y)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.09, 0.06, 0.035, 0.7)
	bg.set_corner_radius_all(6)
	bg.border_width_bottom = 2
	bg.border_color = Color(1.0, 0.4, 0.3, 0.7) if reason != "" else Color(0.95, 0.75, 0.4, 0.6)
	draw_style_box(bg, r)
	var outline := Color(0.12, 0.06, 0.02, 0.85)
	# Content sits on the card's bottom, so a growing card uncovers it from the top.
	var content := content_size()
	var top := -content.y + PAD_Y
	var fade := 1.0 - (swap / SWAP_TIME) * 0.8
	# Title, with costs you're short of in red. A pop on a new piece.
	var pop := title_pop()
	var tw := font.get_string_size(title_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_FONT).x
	var tsize := int(round(TITLE_FONT * pop))
	var x := -tw * pop * 0.5
	var y := top + TITLE_H * 0.5 + tsize * 0.36
	for seg in title_segs:
		var ink: Color = SHORT_INK if seg.short else TITLE_INK
		ink.a = fade
		draw_string_outline(font, Vector2(x, y), seg.s, HORIZONTAL_ALIGNMENT_LEFT, -1, tsize, 4, outline)
		draw_string(font, Vector2(x, y), seg.s, HORIZONTAL_ALIGNMENT_LEFT, -1, tsize, ink)
		x += font.get_string_size(seg.s, HORIZONTAL_ALIGNMENT_LEFT, -1, tsize).x
	top += TITLE_H
	# Info lines; the reason in red, shaking when it first shows.
	for line in info:
		var blocked: bool = reason != "" and line == reason
		var lw := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x
		var p := Vector2(-lw * 0.5 + (shake_offset() if blocked else 0.0), top + LINE_H * 0.5 + FONT * 0.36)
		draw_string_outline(font, p, line, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT, 4, outline)
		draw_string(font, p, line, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT, BLOCKED_INK if blocked else INK)
		top += LINE_H
	if key_rows() == 0:
		return
	# A thin rule, then the key rows, each centred.
	top += RULE_GAP * 0.5
	draw_line(Vector2(r.position.x + PAD_X, top), Vector2(r.end.x - PAD_X, top), Color(0.95, 0.75, 0.4, 0.22), 1.0)
	top += RULE_GAP * 0.5
	var rows: Array = _rows.rows
	for i in rows.size():
		var left := -float(_rows.widths[i]) * 0.5
		var mid := top + i * ROW_H + ROW_H * 0.5
		for it in rows[i]:
			var chip: Dictionary = it.chip
			var cx: float = left + it.x
			if chip.key != "":
				var down: float = clampf(_press.get(chip.key, 0.0) / PRESS_TIME, 0.0, 1.0)
				KeyCaps.draw_cap(self, font, chip.key, Rect2(cx, mid - CAP_H * 0.5, it.cap_w, CAP_H), CAP_FONT, 1.0, down)
				cx += it.cap_w + SIZES.space
			if chip.s != "":
				var p := Vector2(cx, mid + FONT * 0.36)
				draw_string_outline(font, p, chip.s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT, 4, outline)
				draw_string(font, p, chip.s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT, Color(1.0, 0.97, 0.9))
