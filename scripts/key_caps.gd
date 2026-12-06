extends RefCounted
## v2.23.6: the one place that splits key help into keys and words and draws a
## key cap (a light top over a darker edge, pushed down it sinks and turns
## gold). Used by the interact prompt (prompt_card.gd), the build-mode card
## (build_card.gd) and the controls help at the bottom (key_strip.gd).

## A key in brackets: [E], [LMB], [Z/X], [Wheel/1-9] (no spaces, short).
static var _key_re: RegEx


static func _re() -> RegEx:
	if _key_re == null:
		_key_re = RegEx.new()
		_key_re.compile("\\[([^\\[\\]\\s]{1,12})\\]")
	return _key_re


## Splits one line into plain words and keys: "[E] Open gate" is
## [{key: true, s: "E"}, {key: false, s: " Open gate"}].
static func parse_line(line: String) -> Array:
	var out: Array = []
	var at := 0
	for m in _re().search_all(line):
		if m.get_start() > at:
			out.append({"key": false, "s": line.substr(at, m.get_start() - at)})
		out.append({"key": true, "s": m.get_string(1)})
		at = m.get_end()
	if at < line.length():
		out.append({"key": false, "s": line.substr(at)})
	return out


## Splits a key help line into chips, each a key and the words after it:
## "[LMB] build  [R] turn" is [{key: "LMB", s: "build"}, {key: "R", s: "turn"}].
## Words before the first key get a chip with no key ("" key).
static func chips(line: String) -> Array:
	var out: Array = []
	for seg in parse_line(line):
		if seg.key:
			out.append({"key": String(seg.s), "s": ""})
		elif out.is_empty():
			var w := String(seg.s).strip_edges()
			if w != "":
				out.append({"key": "", "s": w})
		else:
			out[-1].s = (String(out[-1].s) + String(seg.s)).strip_edges()
	return out


## True if pressing `key` ("Z") should push the cap `cap` ("Z/X", "R/Z/X") down.
static func cap_has(cap: String, key: String) -> bool:
	var k := key.to_upper()
	var c := cap.to_upper()
	return c == k or k in c.split("/")


## Width of a cap for `key` at `cap_font` px.
static func cap_width(font: Font, key: String, cap_font: int, cap_h: float, pad: float) -> float:
	return maxf(cap_h, font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, cap_font).x + pad * 2.0)


## Draws a key cap into `r` on `ci`. `down` 0..1 is how far it is pushed.
static func draw_cap(ci: CanvasItem, font: Font, key: String, r: Rect2, cap_font: int, fade: float, down: float) -> void:
	var sink := 3.0 * down
	var edge := StyleBoxFlat.new()
	edge.bg_color = Color(0.42, 0.3, 0.16, 0.95 * fade)
	edge.set_corner_radius_all(4)
	ci.draw_style_box(edge, Rect2(r.position + Vector2(0, 1), r.size))
	var top := StyleBoxFlat.new()
	top.bg_color = Color(0.96, 0.88, 0.7, fade).lerp(Color(1.0, 0.8, 0.35, fade), down)
	top.set_corner_radius_all(4)
	ci.draw_style_box(top, Rect2(r.position + Vector2(0, -2.0 + sink), r.size - Vector2(0, 1)))
	var tw := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, cap_font).x
	var p := Vector2(r.position.x + (r.size.x - tw) * 0.5, r.position.y + r.size.y * 0.5 + cap_font * 0.36 - 2.0 + sink)
	ci.draw_string(font, p, key, HORIZONTAL_ALIGNMENT_LEFT, -1, cap_font, Color(0.2, 0.12, 0.05, fade))


## Lays chips out in rows no wider than `max_w`. Returns
## {rows: [[{chip, x, w, cap_w}]], widths: [row px]}; x is from the row's left.
## `m` holds the sizes: font, cap_font, cap_h, cap_pad, gap (between chips), space (cap to words).
static func layout(font: Font, list: Array, max_w: float, m: Dictionary) -> Dictionary:
	var rows: Array = []
	var widths: Array = []
	var row: Array = []
	var x := 0.0
	# A handful of chips (under 20), every time the words change.
	for chip in list:
		var cw := 0.0
		if chip.key != "":
			cw = cap_width(font, chip.key, m.cap_font, m.cap_h, m.cap_pad)
		var ww := 0.0
		if chip.s != "":
			ww = font.get_string_size(chip.s, HORIZONTAL_ALIGNMENT_LEFT, -1, m.font).x
		var space: float = m.space if cw > 0.0 and ww > 0.0 else 0.0
		var gap: float = m.gap if not row.is_empty() else 0.0
		var w: float = cw + space + ww
		var start: float = x + gap
		if not row.is_empty() and start + w > max_w:
			rows.append(row)
			widths.append(x)
			row = []
			start = 0.0
		row.append({"chip": chip, "x": start, "w": w, "cap_w": cw})
		x = start + w
	if not row.is_empty():
		rows.append(row)
		widths.append(x)
	return {"rows": rows, "widths": widths}
