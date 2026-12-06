extends Control
## v2.23.6: the controls help at the bottom of the screen when a game starts
## ("[WASD] move  [Shift] sprint ..."), drawn with key caps. Before, it was one
## long line that ran off the right edge on a 1280-wide screen ("Esc me").
## Now the chips wrap into as many rows as the screen needs (growing upwards
## from the bottom-left corner), come in one after another, and the whole
## strip fades out when its time is up. Animated in step() from _process.

const KeyCaps = preload("res://scripts/key_caps.gd")

const FONT := 14
const CAP_FONT := 12
const CAP_H := 18.0
const ROW_H := 23.0
const MARGIN := 20.0          # px from the screen's left and right edges
const STAGGER := 0.03         # s between one chip coming in and the next
const IN_TIME := 0.2          # s for a chip to come in
const FADE_OUT := 2.0         # s of fading at the end of its time
const SIZES := {"font": FONT, "cap_font": CAP_FONT, "cap_h": CAP_H, "cap_pad": 4.0, "gap": 10.0, "space": 4.0}

var text := ""
var time_left := 0.0          # s until it has faded out
var age := 0.0                # s since it was shown
var width := 1240.0           # px the rows may take
var chips: Array = []
var _rows: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Shows `t` (key help with [keys]) for `seconds`, the last FADE_OUT fading.
func show_keys(t: String, seconds: float) -> void:
	text = t
	time_left = seconds
	age = 0.0
	chips = KeyCaps.chips(t)
	relayout()


## Wraps the chips to the screen width (also when the window is resized).
func relayout() -> void:
	if is_inside_tree():
		var w := get_viewport_rect().size.x
		if w > 0.0:
			width = maxf(200.0, w - MARGIN * 2.0)
	_rows = KeyCaps.layout(get_theme_default_font(), chips, width, SIZES)
	queue_redraw()


func row_count() -> int:
	return _rows.get("rows", []).size()


## The opacity of chip `i` now (they come in one after another).
func chip_alpha(i: int) -> float:
	var t := clampf((age - i * STAGGER) / IN_TIME, 0.0, 1.0)
	return t * clampf(time_left / FADE_OUT, 0.0, 1.0)


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if time_left <= 0.0:
		if visible:
			visible = false
		return
	visible = true
	age += delta
	time_left = maxf(0.0, time_left - delta)
	if is_inside_tree() and absf(get_viewport_rect().size.x - MARGIN * 2.0 - width) > 1.0:
		relayout()
	queue_redraw()


func _draw() -> void:
	if time_left <= 0.0 or row_count() == 0:
		return
	var font := get_theme_default_font()
	var rows: Array = _rows.rows
	var n := 0
	# Rows grow upwards: the last row sits on the anchor.
	for i in rows.size():
		var mid := -(rows.size() - i) * ROW_H + ROW_H * 0.5
		for it in rows[i]:
			var a := chip_alpha(n)
			n += 1
			if a <= 0.0:
				continue
			var chip: Dictionary = it.chip
			var x: float = it.x + (1.0 - a) * -6.0
			if chip.key != "":
				KeyCaps.draw_cap(self, font, chip.key, Rect2(x, mid - CAP_H * 0.5, it.cap_w, CAP_H), CAP_FONT, a, 0.0)
				x += it.cap_w + SIZES.space
			if chip.s != "":
				var p := Vector2(x, mid + FONT * 0.36)
				draw_string_outline(font, p, chip.s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT, 4, Color(0.0, 0.0, 0.0, 0.8 * a))
				draw_string(font, p, chip.s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT, Color(1.0, 1.0, 1.0, a))
