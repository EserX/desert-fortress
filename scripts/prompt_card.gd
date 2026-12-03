extends Control
## v2.23.3: the interact prompt under the crosshair ("[E] Search trunk",
## "Well: 3 bottles ... [E] Take water"). Drawn as a small dark card with the
## keys as key caps instead of "[E]" in the text. It fades and rises in when
## you look at something, fades out when you look away (keeping the old words
## while it goes), and when you look from one thing to another the card glides
## to its new width and the new words fade up. A line that only changes its
## numbers (a countdown, a fuel count) just updates. Pressing a key that is on
## the card pushes its cap down for a moment. Animated in step() from
## _process (no tweens), so tests can drive it frame by frame.

const FONT_SIZE := 19
const CAP_FONT := 15
const LINE_H := 30.0
const CAP_H := 23.0
const CAP_PAD := 7.0         # px each side of the key's name inside the cap
const PAD_X := 12.0
const PAD_Y := 6.0
const RISE := 10.0           # px the card rises while it comes in
const IN_TIME := 0.14        # s to come in (and to go out)
const SWAP_TIME := 0.16      # s for new words to fade up after a swap
const PRESS_TIME := 0.16     # s a pressed cap stays down
const WIDTH_RATE := 24.0     # how fast the card glides to a new width (1/s)
const MAX_WIDTH := 1100.0    # longer lines are cut with "…"

## A key in brackets: [E], [LMB], [Z/X], [Wheel/1-9] (no spaces, short).
static var _key_re: RegEx

## The prompt asked for now ("" when there is none). What is drawn may still
## be the old words while the card fades out.
var text := ""
var vis := 0.0               # 0..1: how far the card has come in
var swap := 0.0              # s left of the new words fading up
var box_w := 0.0             # drawn width (glides to the width of the words)
var _drawn := ""             # the words being drawn
var _lines: Array = []       # per line: Array of {key: bool, s: String}
var _line_w: Array = []      # px width of each line
var _press: Dictionary = {}  # key name (upper case) -> s left pushed down
var _base_y := 34.0          # where the card sits below the crosshair (set_base_y)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Splits one line into plain words and keys: "[E] Open gate" is
## [{key: true, s: "E"}, {key: false, s: " Open gate"}].
static func parse_line(line: String) -> Array:
	if _key_re == null:
		_key_re = RegEx.new()
		_key_re.compile("\\[([^\\[\\]\\s]{1,12})\\]")
	var out: Array = []
	var at := 0
	for m in _key_re.search_all(line):
		if m.get_start() > at:
			out.append({"key": false, "s": line.substr(at, m.get_start() - at)})
		out.append({"key": true, "s": m.get_string(1)})
		at = m.get_end()
	if at < line.length():
		out.append({"key": false, "s": line.substr(at)})
	return out


## The prompt with its numbers taken out: two prompts with the same shape are
## the same thing counting (no swap animation between them).
static func shape_of(t: String) -> String:
	var s := ""
	for ch in t:
		if not (ch >= "0" and ch <= "9"):
			s += ch
	return s


## Shows `t` ("" hides the card).
func set_text(t: String) -> void:
	if t == text:
		return
	var was := text
	text = t
	if t == "":
		return  # fades out with the old words (step)
	if was != "" and vis > 0.0 and shape_of(t) != shape_of(was):
		swap = SWAP_TIME
	_use(t)


## Pushes the cap for `key` ("E", "R"...) down for a moment, if it's on the card.
func press(key: String) -> void:
	if text == "":
		return
	var k := key.to_upper()
	for line in _lines:
		for seg in line:
			if seg.key and String(seg.s).to_upper() == k:
				_press[k] = PRESS_TIME
				queue_redraw()
				return


## True while the cap for `key` is pushed down.
func is_pressed(key: String) -> bool:
	return _press.get(key.to_upper(), 0.0) > 0.0


## The size the card wants for the words drawn now.
func content_size() -> Vector2:
	var w := 0.0
	for lw in _line_w:
		w = maxf(w, lw)
	return Vector2(w + PAD_X * 2.0, _lines.size() * LINE_H + PAD_Y * 2.0)


func _use(t: String) -> void:
	_drawn = t
	_lines.clear()
	_line_w.clear()
	var font := get_theme_default_font()
	for raw in t.split("\n"):
		var segs := parse_line(raw)
		var w := 0.0
		for seg in segs:
			w += _seg_width(font, seg)
		if w > MAX_WIDTH:
			segs = _cut(font, segs)
			w = 0.0
			for seg in segs:
				w += _seg_width(font, seg)
		_lines.append(segs)
		_line_w.append(w)
	if box_w <= 0.0 or vis <= 0.0:
		box_w = content_size().x
	queue_redraw()


static func _seg_width(font: Font, seg: Dictionary) -> float:
	if seg.key:
		return maxf(CAP_H, font.get_string_size(seg.s, HORIZONTAL_ALIGNMENT_LEFT, -1, CAP_FONT).x + CAP_PAD * 2.0) + 2.0
	return font.get_string_size(seg.s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x


## Cuts the last plain words of a line that is too long.
static func _cut(font: Font, segs: Array) -> Array:
	var keys_w := 0.0
	var plain := ""
	for seg in segs:
		if seg.key:
			keys_w += _seg_width(font, seg)
		else:
			plain += seg.s
	# Rare (a very long line): keep the keys, cut the words to what's left.
	var out: Array = []
	var room := MAX_WIDTH - keys_w
	for seg in segs:
		if seg.key:
			out.append(seg)
			continue
		var fit := _fit(font, seg.s, room)
		room -= font.get_string_size(fit, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		out.append({"key": false, "s": fit})
		if fit != seg.s:
			break
	return out


static func _fit(font: Font, s: String, width: float) -> String:
	if width <= 0.0:
		return ""
	if font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x <= width:
		return s
	var t := s
	while t.length() > 1 and font.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x > width:
		t = t.left(t.length() - 1)
	return t.strip_edges(false, true) + "…"


func _process(delta: float) -> void:
	step(delta)


## Moves the card on by delta seconds: in or out, the width glide, the swap
## fade and pushed caps.
func step(delta: float) -> void:
	var want := 1.0 if text != "" else 0.0
	var old_vis := vis
	vis = move_toward(vis, want, delta / IN_TIME)
	if vis <= 0.0 and text == "" and _drawn != "":
		_drawn = ""
		_lines.clear()
		_line_w.clear()
		_press.clear()
		box_w = 0.0
	swap = maxf(0.0, swap - delta)
	var target := content_size().x
	var moving := absf(box_w - target) > 0.3
	box_w = lerpf(box_w, target, 1.0 - exp(-WIDTH_RATE * delta)) if moving else target
	# A handful of keys at most.
	for k in _press.keys():
		_press[k] = maxf(0.0, _press[k] - delta)
		if _press[k] <= 0.0:
			_press.erase(k)
	var e := 1.0 - pow(1.0 - vis, 3.0)
	modulate.a = e
	_place(_base_y + RISE * (1.0 - e))
	scale = Vector2.ONE * (0.96 + 0.04 * e)
	if moving or swap > 0.0 or old_vis != vis or not _press.is_empty():
		queue_redraw()


## Puts the card's top `y` px below the crosshair.
func set_base_y(y: float) -> void:
	_base_y = y
	_place(y)


## Top of the card `y` px below its anchor (the middle of the screen, as the
## HUD anchors it), and centred on it across.
func _place(y: float) -> void:
	offset_left = 0.0
	offset_right = 0.0
	offset_top = y
	offset_bottom = y


func _draw() -> void:
	if _drawn == "" or _lines.is_empty():
		return
	var font := get_theme_default_font()
	var h := content_size().y
	var box := Rect2(-box_w * 0.5, 0.0, box_w, h)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.09, 0.06, 0.035, 0.66)
	bg.set_corner_radius_all(5)
	bg.border_width_bottom = 2
	bg.border_color = Color(0.95, 0.75, 0.4, 0.55)
	draw_style_box(bg, box)
	var fade := 1.0 - (swap / SWAP_TIME) * 0.75 if SWAP_TIME > 0.0 else 1.0
	var ink := Color(1.0, 0.97, 0.9, fade)
	var outline := Color(0.12, 0.06, 0.02, 0.85 * fade)
	for i in _lines.size():
		var x := -float(_line_w[i]) * 0.5
		var mid := PAD_Y + i * LINE_H + LINE_H * 0.5
		var base_y := mid + FONT_SIZE * 0.36
		for seg in _lines[i]:
			var w := _seg_width(font, seg)
			if seg.key:
				_draw_cap(font, String(seg.s), Rect2(x + 1.0, mid - CAP_H * 0.5, w - 2.0, CAP_H), fade)
			else:
				draw_string_outline(font, Vector2(x, base_y), seg.s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 4, outline)
				draw_string(font, Vector2(x, base_y), seg.s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ink)
			x += w


## A key cap: a light top over a darker edge; pushed down, it sinks onto the
## edge and glows a little.
func _draw_cap(font: Font, key: String, r: Rect2, fade: float) -> void:
	var down: float = clampf(_press.get(key.to_upper(), 0.0) / PRESS_TIME, 0.0, 1.0)
	var sink := 3.0 * down
	var edge := StyleBoxFlat.new()
	edge.bg_color = Color(0.42, 0.3, 0.16, 0.95 * fade)
	edge.set_corner_radius_all(4)
	draw_style_box(edge, Rect2(r.position + Vector2(0, 1), r.size))
	var top := StyleBoxFlat.new()
	top.bg_color = Color(0.96, 0.88, 0.7, fade).lerp(Color(1.0, 0.8, 0.35, fade), down)
	top.set_corner_radius_all(4)
	draw_style_box(top, Rect2(r.position + Vector2(0, -2.0 + sink), r.size - Vector2(0, 1)))
	var tw := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, CAP_FONT).x
	var p := Vector2(r.position.x + (r.size.x - tw) * 0.5, r.position.y + r.size.y * 0.5 + CAP_FONT * 0.36 - 2.0 + sink)
	draw_string(font, p, key, HORIZONTAL_ALIGNMENT_LEFT, -1, CAP_FONT, Color(0.2, 0.12, 0.05, fade))
