extends RefCounted
## Shared building blocks for the title screen and the pause menu:
## styled panel, buttons, the settings page and the save-slot list.

const ACCENT := Color(0.98, 0.85, 0.6)
const BORDER := Color(0.85, 0.62, 0.35)
const MenuBtn = preload("res://scripts/menu_button.gd")
const Motion = preload("res://scripts/menu_motion.gd")


## A centred panel with a vertical list inside. Returns the list (VBoxContainer).
static func panel(parent: Node, width := 460.0) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var box := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.11, 0.07, 0.94)
	style.border_color = BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(26)
	box.add_theme_stylebox_override("panel", style)
	center.add_child(box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.custom_minimum_size = Vector2(width, 0)
	box.add_child(col)
	# v2.23.4: the panel's motion (pop in, rows fading in); see pop_in / animate_page.
	var m := Motion.new()
	m.name = "Motion"
	m.box = box
	m.col = col
	box.add_child(m)
	return col


## The motion node of a panel made by panel(), or null.
static func motion(col: Node) -> Node:
	if col == null or col.get_parent() == null:
		return null
	return col.get_parent().get_node_or_null("Motion")


## The panel pops in (and its backdrop `dim` fades up): call when a menu opens.
static func pop_in(col: Node, dim: CanvasItem = null) -> void:
	var m := motion(col)
	if m != null:
		m.pop_in(dim)


## The rows of a freshly built page fade in one after another.
static func animate_page(col: Node) -> void:
	var m := motion(col)
	if m != null:
		m.animate_rows()


static func title(parent: Node, text: String, size := 32) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", ACCENT)
	parent.add_child(l)
	return l


static func note(parent: Node, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(1, 1, 1, 0.65)
	parent.add_child(l)
	return l


static func button(parent: Node, text: String, action: Callable, enabled := true) -> Button:
	var b: Button = MenuBtn.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 42)
	b.add_theme_font_size_override("font_size", 18)
	b.disabled = not enabled
	b.pressed.connect(action)
	parent.add_child(b)
	return b


static func clear(container: Node) -> void:
	for c in container.get_children():
		container.remove_child(c)
		c.queue_free()


## Mouse sensitivity, field of view, volume, graphics and the helpers. Saved automatically.
## v2.22.1: two columns (controls and sound on the left, graphics on the right) so the
## page fits on a 720p screen with the presets, render scale and FPS switch.
static func settings_page(page: VBoxContainer) -> void:
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 36)
	page.add_child(cols)
	var col := _column(cols, "CONTROLS AND SOUND")
	var gfx := _column(cols, "GRAPHICS")
	_slider(col, "Mouse sensitivity: %.2fx", "mouse_sensitivity", 0.25, 3.0, 0.05, 1.0)
	_slider(col, "Field of view: %d°", "fov", 60.0, 100.0, 1.0, 1.0)
	_slider(col, "Volume: %d%%", "volume", 0.0, 1.0, 0.05, 100.0)
	_slider(col, "Screen shake: %d%%", "screen_shake", 0.0, 1.0, 0.05, 100.0)
	var hints := CheckButton.new()
	hints.text = "First-time hints (turning them on shows them all again)"
	hints.button_pressed = Settings.hints
	hints.toggled.connect(func(on: bool):
		if on:
			Settings.hints_seen = []
		Settings.set_value("hints", on))
	hints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hints.custom_minimum_size = Vector2(400, 0)
	col.add_child(hints)
	var gm := CheckButton.new()
	gm.text = "Floating ! over the piece the compass guide points to"
	gm.button_pressed = Settings.guide_marker
	gm.toggled.connect(func(on: bool): Settings.set_value("guide_marker", on))
	gm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gm.custom_minimum_size = Vector2(400, 0)
	col.add_child(gm)
	var gb := CheckButton.new()
	gb.text = "Beep when the compass guide moves on to the next piece"
	gb.button_pressed = Settings.guide_beep
	gb.toggled.connect(func(on: bool): Settings.set_value("guide_beep", on))
	gb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gb.custom_minimum_size = Vector2(400, 0)
	col.add_child(gb)
	var ql := Label.new()
	ql.text = "Graphics quality"
	gfx.add_child(ql)
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 8)
	gfx.add_child(qrow)
	var qbuttons: Array = []
	# v2.11: one line under the buttons on what the picked level does.
	var qabout := Label.new()
	qabout.text = Settings.QUALITY[Settings.quality].about
	qabout.add_theme_font_size_override("font_size", 13)
	qabout.modulate = Color(1, 1, 1, 0.7)
	qabout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# v2.22.1: render scale, set by the preset and fine-tuned here.
	var rs_label := Label.new()
	var rs := HSlider.new()
	rs.min_value = Settings.SCALE_MIN
	rs.max_value = Settings.SCALE_MAX
	rs.step = 0.05
	rs.custom_minimum_size = Vector2(0, 24)
	rs.value = Settings.render_scale
	var rs_refresh := func():
		rs_label.text = "Render scale: %d%%  (%s)" % [roundi(Settings.render_scale * 100.0), Settings.upscaler_name()]
	rs_refresh.call()
	rs.value_changed.connect(func(v: float):
		Settings.set_value("render_scale", v)
		rs_refresh.call())
	for i in Settings.QUALITY.size():
		var qb := Button.new()
		qb.text = Settings.QUALITY[i].name
		qb.toggle_mode = true
		qb.button_pressed = Settings.quality == i
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qrow.add_child(qb)
		qbuttons.append(qb)
		qb.pressed.connect(func():
			Settings.set_value("quality", i)
			qabout.text = Settings.QUALITY[i].about
			rs.set_value_no_signal(Settings.render_scale)
			rs_refresh.call()
			for j in qbuttons.size():
				qbuttons[j].set_pressed_no_signal(j == i))
	gfx.add_child(qabout)
	gfx.add_child(rs_label)
	gfx.add_child(rs)
	# v2.22.1: fullscreen and the FPS counter share a row to keep the page short.
	var vrow := HBoxContainer.new()
	gfx.add_child(vrow)
	var fs := CheckButton.new()
	fs.text = "Fullscreen (F11)"
	fs.button_pressed = Settings.fullscreen
	fs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fs.toggled.connect(func(on: bool): Settings.set_value("fullscreen", on))
	vrow.add_child(fs)
	var fps := CheckButton.new()
	fps.text = "Show FPS"
	fps.button_pressed = Settings.show_fps
	fps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fps.toggled.connect(func(on: bool): Settings.set_value("show_fps", on))
	vrow.add_child(fps)


## A titled column for the settings page.
static func _column(parent: Node, heading: String) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", 10)
	c.custom_minimum_size = Vector2(400, 0)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(c)
	var h := Label.new()
	h.text = heading
	h.add_theme_font_size_override("font_size", 14)
	h.add_theme_color_override("font_color", BORDER)
	c.add_child(h)
	return c


static func _slider(col: VBoxContainer, fmt: String, key: String, lo: float, hi: float, step: float, shown_scale: float) -> void:
	var label := Label.new()
	col.add_child(label)
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.value = Settings.get(key)
	slider.custom_minimum_size = Vector2(0, 24)
	var refresh := func():
		var v: float = Settings.get(key) * shown_scale
		label.text = fmt % (int(v) if fmt.contains("%d") else v)
	refresh.call()
	slider.value_changed.connect(func(v: float):
		Settings.set_value(key, v)
		refresh.call())
	col.add_child(slider)


## One row per save slot with a thumbnail. `mode` is "load" or "save".
## `on_pick(slot)` is called when a slot is chosen (saving over a used slot
## needs a second click to confirm).
static func slot_list(col: VBoxContainer, mode: String, on_pick: Callable) -> void:
	for slot in Game.SLOTS:
		var data := Game.read_slot(slot)
		# You can load from any slot, but you only save manually to 1-3.
		if mode == "save" and slot in ["auto", "quick"]:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		col.add_child(row)
		var thumb := TextureRect.new()
		thumb.custom_minimum_size = Vector2(112, 63)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumb.texture = Game.thumbnail(slot)
		row.add_child(thumb)
		var b: Button = MenuBtn.new()
		b.text = Game.describe_slot(slot)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 63)
		b.clip_text = true
		if mode == "load":
			b.disabled = data.is_empty()
			b.pressed.connect(func(): on_pick.call(slot))
		else:
			var armed := [false]
			b.pressed.connect(func():
				if not data.is_empty() and not armed[0]:
					armed[0] = true
					b.text = "Overwrite %s? Click again to confirm" % Game.slot_label(slot)
					return
				on_pick.call(slot))
		row.add_child(b)
