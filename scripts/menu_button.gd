extends Button
## v2.23.4: the menu button used by every panel (title, pause, death, ending, shop,
## inventory crafting...). Warm card styles per state, and a little motion drawn by
## hand in step(): it swells and grows an amber bar on its left edge when the mouse
## is over it (or keyboard focus is on it), dips when pressed, and can rise in with
## its page (`intro`, driven by menu_motion.gd). Toggle buttons (tabs) show their
## picked state with the pressed style.

const ACCENT := Color(0.98, 0.85, 0.6)
const BORDER := Color(0.85, 0.62, 0.35)
const TEXT := Color(0.93, 0.88, 0.8)
const HOVER_TIME := 0.12  ## seconds to light up fully (and to go dark again)
const PRESS_TIME := 0.18  ## seconds the press dip takes to spring back
const HOVER_GROW := 0.025  ## extra size when lit (2.5%)
const PRESS_SHRINK := 0.04  ## size lost at the bottom of a press
const BAR_W := 4.0  ## the amber bar on the left edge, fully lit
const INTRO_RISE := 0.06  ## a page's buttons grow from 94% as they fade in

var hover := 0.0  ## 0 dark, 1 fully lit (eased towards the target each step)
var press := 0.0  ## 1 just pressed, springs back to 0
var intro := 1.0  ## 0 not shown yet, 1 in place (menu_motion.gd sets it)
var test_hover := -1  ## tests: 1 or 0 to fake the mouse being over it, -1 = real
var _box_normal: StyleBoxFlat  ## shared by the normal and hover states, its colours eased by hover
const BG := Color(0.22, 0.15, 0.10, 0.92)
const BG_LIT := Color(0.34, 0.23, 0.12, 0.96)
const EDGE := Color(0.42, 0.29, 0.17, 0.9)
var _text_base := TEXT  ## the words' colour when dark (a panel may have set its own)


func _ready() -> void:
	_apply_styles()
	button_down.connect(func(): press = 1.0)
	resized.connect(func(): pivot_offset = size * 0.5)
	pivot_offset = size * 0.5


func _process(delta: float) -> void:
	step(delta)


## Should the button light up right now? Mouse over or keyboard focus, never when disabled.
func wants_lit() -> bool:
	if disabled or not is_visible_in_tree():
		return false
	if test_hover >= 0:
		return test_hover == 1
	return is_hovered() or (has_focus() and _keyboard_focus)


## Focus counts only when it came from the keyboard (a click also focuses a button,
## and the bar shouldn't stay on it once the mouse has left).
var _keyboard_focus := false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_keyboard_focus = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_ENTER:
		_keyboard_focus = not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	elif what == NOTIFICATION_FOCUS_EXIT:
		_keyboard_focus = false


func step(delta: float) -> void:
	var target := 1.0 if wants_lit() else 0.0
	var before := Vector3(hover, press, intro)
	if hover == 0.0 and target > 0.0:
		_text_base = get_theme_color("font_color")
	hover = move_toward(hover, target, delta / HOVER_TIME)
	press = move_toward(press, 0.0, delta / PRESS_TIME)
	var h := _ease_out(hover)
	var s := 1.0 + HOVER_GROW * h - PRESS_SHRINK * sin(press * PI * 0.5)
	s *= 1.0 - INTRO_RISE * (1.0 - _ease_out(intro))
	scale = Vector2(s, s)
	if Vector3(hover, press, intro) != before:
		queue_redraw()
		# The card warms up and its words turn amber as it lights (both states share
		# the box, so it fades rather than switching when the mouse arrives).
		_box_normal.bg_color = BG.lerp(BG_LIT, h)
		_box_normal.border_color = EDGE.lerp(BORDER, h)
		var tc := _text_base.lerp(ACCENT, h)
		add_theme_color_override("font_color", tc)
		add_theme_color_override("font_hover_color", tc)


func _draw() -> void:
	var h := _ease_out(hover)
	if h <= 0.001:
		return
	# The bar on the left edge grows from the middle, with a soft glow beside it.
	var bar_h := size.y * (0.35 + 0.45 * h)
	var y := (size.y - bar_h) * 0.5
	draw_rect(Rect2(0, y, BAR_W * h, bar_h), Color(ACCENT, 0.95 * h))
	for i in 3:  # a soft glow fading out to the right of the bar
		draw_rect(Rect2(BAR_W * h + i * 3.0 * h, y + 2, 3.0 * h, bar_h - 4), Color(ACCENT, 0.16 * h / (i + 1)))


static func _ease_out(t: float) -> float:
	var u := 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - u * u * u


static func _box(bg: Color, border: Color, border_w := 1, bottom := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.border_width_bottom = bottom
	s.set_corner_radius_all(4)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s


func _apply_styles() -> void:
	var normal := _box(BG, EDGE, 1, 2)
	_box_normal = normal
	var pressed := _box(Color(0.45, 0.30, 0.13, 0.98), ACCENT, 1, 1)
	pressed.content_margin_top = 5  # the words sink a pixel when pushed in
	pressed.content_margin_bottom = 3
	var disabled_box := _box(Color(0.17, 0.13, 0.10, 0.6), Color(0.3, 0.24, 0.18, 0.5), 1, 1)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color(ACCENT, 0.55)
	focus.set_border_width_all(1)
	focus.set_corner_radius_all(4)
	add_theme_stylebox_override("normal", normal)
	add_theme_stylebox_override("hover", normal)
	add_theme_stylebox_override("pressed", pressed)
	add_theme_stylebox_override("hover_pressed", pressed)
	add_theme_stylebox_override("disabled", disabled_box)
	add_theme_stylebox_override("focus", focus)
	add_theme_color_override("font_color", TEXT)
	add_theme_color_override("font_hover_color", TEXT)
	add_theme_color_override("font_focus_color", TEXT)
	add_theme_color_override("font_pressed_color", Color(1.0, 0.95, 0.82))
	add_theme_color_override("font_hover_pressed_color", Color(1.0, 0.95, 0.82))
	add_theme_color_override("font_disabled_color", Color(TEXT, 0.4))
