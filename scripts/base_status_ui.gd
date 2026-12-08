extends CanvasLayer
## v2.9: the base status page (J). A list of every machine, furnace,
## generator and defence (turrets, floodlights, fences): where it is and whether it is working, and why not (the lines
## come from base_status.gd). Like the map, it only shows; the game goes on.
##
## v2.23.8: drawn as a card like the map's legend. Count pills in the title,
## a drawn mark per line (green tick, red "!" that beats, grey ring for idle,
## grey "-" for skipped), names in a column with the reason beside them, BASE
## and OUTPOST headings with a rule, the top-up line in an amber strip, and the
## keys as key caps at the bottom. Motion: the page fades in and grows from
## 94% with a small overshoot, the lines come in from the top one after
## another, a line that changes state (L loads a turret) glows in its new
## colour for a moment, and the page fades out when you close it. Animated by
## hand in step() so the tests drive it frame by frame.

const BaseStatus = preload("res://scripts/base_status.gd")
const SpareWater = preload("res://scripts/spare_water.gd")
const KeyCaps = preload("res://scripts/key_caps.gd")

const TEXT := Color(1, 0.95, 0.85)
const SOFT := Color(0.85, 0.8, 0.7)
const COLOURS := {
	BaseStatus.RUNNING: Color(0.6, 1.0, 0.5),
	BaseStatus.STUCK: Color(1.0, 0.55, 0.4),
	BaseStatus.IDLE: Color(0.85, 0.8, 0.7),
}
## The marks' own fills (a little deeper than the words).
const MARK_FILL := {
	BaseStatus.RUNNING: Color(0.3, 0.62, 0.22),
	BaseStatus.STUCK: Color(0.85, 0.22, 0.12),
	BaseStatus.IDLE: Color(0.62, 0.58, 0.5),
}
const HEADING := Color(0.55, 0.8, 1.0)  # v2.9.18: BASE / OUTPOST headings, blue like the outposts on the map
const IGNORED := Color(0.62, 0.6, 0.56)  # v2.9.19: lines you told the guide to skip (N)
const NOTE := Color(1.0, 0.85, 0.4)
const REFRESH := 0.25   # seconds between new lines while open
const NOTE_TIME := 6.0  # seconds the top-up line stays up
const ROW := 22.0       # one line
const NOTE_ROW := 21.0  # one line of the top-up note
const NOTE_FONT := 16

## Card sizes (v2.23.8).
const CARD_BG := Color(0.08, 0.05, 0.03, 0.95)
const CARD_EDGE := Color(0.95, 0.66, 0.25, 0.85)
const CARD_TOP := 64.0
const CARD_BOTTOM := 28.0   # room kept under the card
const CARD_MAX_W := 1040.0
const PAD := 22.0
const HEAD_H := 58.0        # title, pills and the rule under them
const KEY_ROW_H := 26.0
const LEGEND_H := 26.0
const KEY_SIZES := {"font": 14, "cap_font": 12, "cap_h": 19.0, "cap_pad": 5.0, "gap": 14.0, "space": 5.0}

## Motion (v2.23.8), the same feel as the map.
const OPEN_TIME := 0.18     # s to fade in
const CLOSE_TIME := 0.14    # s to fade out
const POP_TIME := 0.28      # s for the open pop to settle
const POP_FROM := 0.94      # size it opens from
const ROW_DELAY := 0.022    # s between lines coming in
const ROW_IN := 0.16        # s for one line to come in
const ROW_DELAY_MAX := 0.35 # the last line never waits longer than this
const FLASH_TIME := 0.9     # s a line glows after it changes state
const NOTE_IN := 0.2        # s for the top-up strip to slide in
const PRESS_TIME := 0.16    # s a pressed cap stays down
const BEAT_TIME := 1.4      # s between beats of the red marks
const DIM := Color(0.05, 0.03, 0.02, 0.7)

var main: Node  # main.gd
var _root: Control
var _canvas: Control
var _t := 0.0
## The lines last worked out (base_status.gd entries), for drawing and tests.
var list: Array = []
## v2.9.18: what the page draws: list split under BASE / OUTPOST headings (base_status.page_rows()).
var rows: Array = []
## v2.9.5: the line from the last top-up (L) and how long it stays up.
var note := ""
var _note_t := 0.0
var note_age := 0.0         # s since the note was said (for its slide-in)

var _open := false
var vis := 0.0              # 0..1: how far the page has faded in
var open_age := 0.0         # s since it opened (the pop and the lines coming in)
var beat := 0.0             # s, for the red marks
## Piece key -> state, from the last refresh while open (to spot changes).
var _last_state: Dictionary = {}
## Piece key -> s left glowing after its state changed.
var flash: Dictionary = {}
var _press: Dictionary = {}  # cap name -> s left pushed down


func _ready() -> void:
	layer = 8
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_page)
	_root.add_child(_canvas)
	_root.visible = false


## True while the page is open (input and the map go by this). False at once
## when you close it, while it still fades out.
func is_open() -> bool:
	return _open


## v2.23.8: true while the page is on screen, also while it fades out.
func is_shown() -> bool:
	return _root.visible


func toggle() -> void:
	_open = not _open
	if _open:
		if main and main.map_ui and main.map_ui.is_open():
			main.map_ui.toggle()  # one full-screen page at a time
		if not _root.visible:
			vis = 0.0
		_root.visible = true
		open_age = 0.0
		_last_state.clear()
		flash.clear()
		refresh()
	_apply_motion()


## v2.23.8: jumps every animation to where it is going (for pictures and tests).
func settle() -> void:
	vis = 1.0 if _open else 0.0
	open_age = POP_TIME + ROW_DELAY_MAX + ROW_IN
	note_age = NOTE_IN
	flash.clear()
	_press.clear()
	if not _open:
		_root.visible = false
	_apply_motion()


## Works the lines out again (four times a second while open). A line whose
## state changed since the last time glows for a moment.
func refresh() -> void:
	if main == null:
		return
	list = BaseStatus.entries(main.building, main.water, main.oases)
	rows = BaseStatus.page_rows(list)
	mark_changes(list)
	_canvas.queue_redraw()


## v2.23.8: starts the glow on every line whose state (or skipped mark) changed
## since the last refresh while open. A handful of lines, four times a second.
func mark_changes(entries: Array) -> void:
	var seen := {}
	for e in entries:
		var k := str(e.get("key", ""))
		if k == "":
			continue
		var st := "ignored" if e.get("ignored", false) else str(e.state)
		if _last_state.has(k) and _last_state[k] != st:
			flash[k] = FLASH_TIME
		seen[k] = st
	_last_state = seen


func _process(delta: float) -> void:
	if not _root.visible:
		return
	step(delta)
	if not is_open():
		return
	if _note_t > 0.0:
		_note_t -= delta
		if _note_t <= 0.0:
			note = ""
	_t -= delta
	if _t <= 0.0:
		_t = REFRESH
		refresh()


## v2.23.8: one frame of motion: fade, pop, lines coming in, glows, caps, beat.
func step(d: float) -> void:
	if _open:
		vis = minf(1.0, vis + d / OPEN_TIME)
		open_age += d
	else:
		vis = maxf(0.0, vis - d / CLOSE_TIME)
		if vis <= 0.0:
			_root.visible = false
	note_age += d
	beat = fmod(beat + d, BEAT_TIME * 10.0)
	# A few glowing lines and pressed caps at most.
	for k in flash.keys():
		flash[k] = maxf(0.0, float(flash[k]) - d)
		if flash[k] <= 0.0:
			flash.erase(k)
	for k in _press.keys():
		_press[k] = maxf(0.0, float(_press[k]) - d)
		if _press[k] <= 0.0:
			_press.erase(k)
	_apply_motion()
	_canvas.queue_redraw()


## The size the page is drawn at for the open pop (or the fade out).
func open_scale() -> float:
	if not _open:
		return 0.97 + 0.03 * vis
	var t := clampf(open_age / POP_TIME, 0.0, 1.0)
	var u := t - 1.0
	var back := 1.0 + 3.5 * u * u * u + 2.5 * u * u  # eases out past 1 and back
	return POP_FROM + (1.0 - POP_FROM) * back


func _apply_motion() -> void:
	if _root == null:
		return
	_root.modulate.a = vis * vis * (3.0 - 2.0 * vis)
	_canvas.pivot_offset = _canvas.size * 0.5
	_canvas.scale = Vector2.ONE * open_scale()


## v2.23.8: how far line `i` has come in (0..1) after the page opened.
func row_alpha(i: int) -> float:
	var wait := minf(ROW_DELAY * float(i), ROW_DELAY_MAX)
	var t := clampf((open_age - wait) / ROW_IN, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event.is_action_pressed("base_status"):
		press("J")
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed("guide_me"):
		press("K")
		guide_me()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ignore_problem") and (is_open() or (main and main.hud and main.hud.guide_is_on())):
		if is_open():
			press("N")
			clear_ignores()
		else:
			ignore_current()
		get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed("top_up"):
		press("L")
		top_up()
		get_viewport().set_input_as_handled()
	elif is_open() and (event.is_action_pressed("pause") or event.is_action_pressed("map")):
		toggle()
		if event.is_action_pressed("map"):
			return  # let the map open
		get_viewport().set_input_as_handled()


## v2.23.8: pushes the key cap `key` down for a moment.
func press(key: String) -> void:
	_press[key] = PRESS_TIME


## True while the cap `key` is pushed down.
func is_pressed(key: String) -> bool:
	return _press.get(key, 0.0) > 0.0


## v2.9.5: loads every turret within reach from your pockets (emptiest first,
## all up to the low mark before any fills up) and, since v2.9.6, pours fuel
## cans into every generator in reach the same way; shows what happened.
## Returns the turrets' result with the generators' under "fuel". Since
## v2.9.21 each half also says where the pieces it served stand ("place").
func top_up() -> Dictionary:
	if main == null:
		return {}
	var at: Vector3 = main.player.global_position
	var r: Dictionary = BaseStatus.top_up_turrets(main.building, at, main.load_turret)
	var add_fuel := func(key: String) -> bool: return main.power.add_fuel(key, main.inventory)
	r["fuel"] = BaseStatus.fuel_generators(main.building, at, add_fuel)
	# v2.9.21: name where the served pieces stand once you have an outpost.
	r["place"] = BaseStatus.served_place(main.building, r.served, main.oases)
	r.fuel["place"] = BaseStatus.served_place(main.building, r.fuel.served, main.oases)
	_say(BaseStatus.top_up_line(r, r.fuel))
	refresh()
	return r


## v2.9.10: K turns on the line under the compass that guides you to the nearest
## problem (every red and amber map mark, base_status.problem_targets()) and
## closes the page so you can follow it; K again turns it off. With nothing to
## fix the page says so and stays open. Returns whether the guide is on after.
## v2.9.17: with nothing to fix but spare sprinklers on the map, K guides you to those.
func guide_me() -> bool:
	if main == null or main.hud == null:
		return false
	var hud = main.hud
	if hud.guide_manual and hud.guide_is_on():
		hud.stop_guide()
		_say("Guide off")
		return false
	var source := func() -> Array:
		if not is_instance_valid(main) or main.building == null:
			return []
		return BaseStatus.problem_targets(BaseStatus.entries(main.building, main.water, main.oases))
	if not hud.start_guide(source, true):
		# v2.9.17: nothing to fix, but spare sprinklers to move: guide to those.
		if SpareWater.toggle_guide(hud, main.building) != "on":
			_say("Nothing needs fixing: no guide")
			return false
	if is_open():
		toggle()  # follow the line under the compass
	return true


## v2.9.19: N while a guide points at a piece: you know about that problem,
## so the guide moves on and the map's marks and the dusk warning skip it
## until the piece has another problem or N on this page clears the marks.
## The spare sprinklers' guide has nothing to ignore. Returns how many pieces
## were marked.
func ignore_current() -> int:
	if main == null or main.hud == null:
		return 0
	var hud = main.hud
	if hud.guide_kind == "spare":
		hud.show_banner("Spare sprinklers can't be ignored: K on the map turns that guide off")
		return 0
	var t: Dictionary = hud.current_target()
	var n := BaseStatus.ignore(main.building, t)
	if n == 0:
		return 0
	hud.resync_guide()
	hud.show_banner("Ignoring %s: the guide, map and dusk warning skip it. N on the J page clears this" % str(t.get("label", "it")))
	return n


## v2.9.19: N on this page: takes every ignore mark off.
func clear_ignores() -> int:
	if main == null:
		return 0
	var n := BaseStatus.clear_ignores(main.building)
	_say("Cleared %d ignore %s" % [n, "mark" if n == 1 else "marks"] if n > 0 else "Nothing is ignored")
	refresh()
	return n


func _say(text: String) -> void:
	note = text
	_note_t = NOTE_TIME
	note_age = 0.0
	_canvas.queue_redraw()


## v2.23.8: the card's place on screen at this window size (its height is
## worked out from what it holds in card_rect()).
func card_x() -> float:
	return (_canvas.size.x - card_w()) * 0.5


func card_w() -> float:
	return clampf(_canvas.size.x - 96.0, 300.0, CARD_MAX_W)


## The width inside the card's edges.
func inner_w() -> float:
	return card_w() - PAD * 2.0


## v2.23.8: the keys at the bottom of the page, as key help. N shows only
## while something is skipped; K says what it will do.
func key_line() -> String:
	var line := "[L] load turrets and fuel generators near you  "
	if main and main.hud and main.hud.guide_manual and main.hud.guide_is_on():
		line += "[K] guide off  "
	else:
		line += "[K] guide to the nearest problem  "
	var ign := BaseStatus.ignored_count(list)
	if ign > 0:
		line += "[N] clear %d ignore %s  " % [ign, "mark" if ign == 1 else "marks"]
	return line + "[M] map  [J] close"


## v2.23.8: the legend line above the keys: [mark, words].
func legend() -> Array:
	var out: Array = [[BaseStatus.STUCK, "stuck: needs you (red ! on the map)"], [BaseStatus.IDLE, "idle: nothing to do"], [BaseStatus.RUNNING, "working"]]
	if BaseStatus.ignored_count(list) > 0:
		out.append(["ignored", "skipped (N on the guide)"])
	return out


func _key_layout() -> Dictionary:
	return KeyCaps.layout(ThemeDB.fallback_font, KeyCaps.chips(key_line()), inner_w(), KEY_SIZES)


## Height of the bottom part: the rule, the legend line and the keys.
func footer_h() -> float:
	return 12.0 + LEGEND_H + _key_layout().rows.size() * KEY_ROW_H + PAD * 0.6


## How many lines fit on the page at this window size.
func rows_that_fit() -> int:
	var room := _canvas.size.y - CARD_TOP - CARD_BOTTOM - PAD - HEAD_H - note_lines().size() * NOTE_ROW - (8.0 if note != "" else 0.0) - 6.0 - footer_h()
	var fit := int(room / ROW)
	if fit < rows.size():
		fit = int((room - ROW) / ROW)  # leave room for the "...and n more" line
	return maxi(fit, 1)


## v2.23.8: the card, just tall enough for the lines it shows.
func card_rect() -> Rect2:
	var shown := visible_rows(rows_that_fit())
	var more := 1 if shown < rows.size() or (shown == 0 and list.is_empty()) else 0
	var h := PAD + HEAD_H + note_lines().size() * NOTE_ROW + (8.0 if note != "" else 0.0) + (shown + more) * ROW + 6.0 + footer_h()
	return Rect2(card_x(), CARD_TOP, card_w(), clampf(h, 120.0, maxf(_canvas.size.y - CARD_TOP - CARD_BOTTOM, 120.0)))


## v2.9.21: the note split into lines that fit across the page, broken after
## its sentences (". "), so a long top-up line (turrets, then generators) no
## longer runs off the screen. v2.23.8: a sentence too long on its own wraps
## at its words, and lines are measured a size up from how they're drawn.
func note_lines() -> Array:
	if note == "":
		return []
	var font := ThemeDB.fallback_font
	var width := maxf(minf(inner_w() - 24.0, _canvas.size.x - 160.0), 200.0)
	var fits := func(t: String) -> bool: return font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x <= width
	var out: Array = []
	var line := ""
	var parts := note.split(". ")
	for i in parts.size():
		var part: String = parts[i] + ("." if i < parts.size() - 1 else "")
		var joined := part if line == "" else line + " " + part
		if fits.call(joined):
			line = joined
			continue
		if line != "":
			out.append(line)
		line = part
		if fits.call(part):
			continue
		# v2.23.8: a sentence too long on its own wraps at its words.
		line = ""
		for word in part.split(" "):
			var with := word if line == "" else line + " " + word
			if line != "" and not fits.call(with):
				out.append(line)
				line = word
			else:
				line = with
	out.append(line)
	return out


## v2.9.18: how many of the rows to draw when fit fit: all of them, or up to
## fit without ending on a heading that has none of its lines under it.
func visible_rows(fit: int) -> int:
	var n := mini(rows.size(), fit)
	if n < rows.size():
		while n > 0 and rows[n - 1].has("heading"):
			n -= 1
	return n


## v2.23.8: how many lines are in each state, for the pills in the title.
static func counts(entries: Array) -> Dictionary:
	var n := {BaseStatus.STUCK: 0, BaseStatus.IDLE: 0, BaseStatus.RUNNING: 0, "ignored": 0}
	for e in entries:
		n["ignored" if e.get("ignored", false) else e.state] += 1
	return n


## A dark card with rounded corners and an amber edge under it (like the map's).
func _card(r: Rect2) -> void:
	var edge := StyleBoxFlat.new()
	edge.bg_color = CARD_EDGE
	edge.set_corner_radius_all(8)
	_canvas.draw_style_box(edge, Rect2(r.position + Vector2(0, 2), r.size))
	var box := StyleBoxFlat.new()
	box.bg_color = CARD_BG
	box.set_corner_radius_all(8)
	box.border_color = Color(1, 0.9, 0.7, 0.08)
	box.set_border_width_all(1)
	_canvas.draw_style_box(box, r)


## v2.23.8: the mark at the start of a line: a green disc with a tick, a red
## disc with "!" (a ring beats out of it), a grey ring for idle, a grey disc
## with "-" for a skipped line. `a` fades it.
func _mark(state: String, p: Vector2, a: float, beating := true) -> void:
	match state:
		BaseStatus.RUNNING:
			_canvas.draw_circle(p, 7.0, Color(MARK_FILL[state], a))
			_canvas.draw_polyline(PackedVector2Array([p + Vector2(-3.5, 0.2), p + Vector2(-1.0, 2.8), p + Vector2(3.8, -2.6)]), Color(1, 1, 0.9, a), 2.0, true)
		BaseStatus.STUCK:
			if beating:
				var u := fmod(beat, BEAT_TIME) / BEAT_TIME
				_canvas.draw_arc(p, 7.0 + 6.0 * u, 0.0, TAU, 24, Color(MARK_FILL[state], a * 0.6 * (1.0 - u)), 1.5, true)
			_canvas.draw_circle(p, 7.0, Color(MARK_FILL[state], a))
			_canvas.draw_rect(Rect2(p + Vector2(-1.1, -4.4), Vector2(2.2, 5.2)), Color(1, 1, 0.9, a))
			_canvas.draw_rect(Rect2(p + Vector2(-1.1, 2.0), Vector2(2.2, 2.2)), Color(1, 1, 0.9, a))
		BaseStatus.IDLE:
			_canvas.draw_arc(p, 6.0, 0.0, TAU, 24, Color(MARK_FILL[state], a), 1.8, true)
		_:  # ignored
			_canvas.draw_circle(p, 7.0, Color(0.38, 0.36, 0.33, a))
			_canvas.draw_rect(Rect2(p + Vector2(-3.5, -1.0), Vector2(7.0, 2.0)), Color(0.85, 0.82, 0.76, a))


## A rounded pill with a number and a word ("11 stuck") in the title row.
## Returns its width.
func _pill(font: Font, x: float, y: float, text: String, fill: Color, col: Color) -> float:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 18.0
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(11)
	_canvas.draw_style_box(box, Rect2(x, y, w, 22.0))
	_canvas.draw_string(font, Vector2(x + 9.0, y + 16.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
	return w


func _draw_page() -> void:
	var font := ThemeDB.fallback_font
	var card := card_rect()
	_card(card)
	var x := card.position.x + PAD
	var inner := inner_w()
	var right := x + inner
	var y := card.position.y + PAD
	# Title, the total, then the pills from the right: working, stuck, skipped, idle.
	_canvas.draw_string(font, Vector2(x, y + 22.0), "BASE STATUS", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, TEXT)
	var tw := font.get_string_size("BASE STATUS", HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var total := "%d %s" % [list.size(), "piece" if list.size() == 1 else "pieces"] if not list.is_empty() else ""
	if total != "":
		_canvas.draw_string(font, Vector2(x + tw + 14.0, y + 21.0), total, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, SOFT)
	var n := counts(list)
	var px := right
	var pills := [
		["idle", BaseStatus.IDLE, Color(0.3, 0.27, 0.22, 0.9), SOFT],
		["ignored", "ignored", Color(0.25, 0.24, 0.22, 0.9), Color(0.8, 0.78, 0.74)],
		["stuck", BaseStatus.STUCK, Color(0.55, 0.14, 0.08, 0.95), Color(1, 0.88, 0.8)],
		["working", BaseStatus.RUNNING, Color(0.2, 0.4, 0.14, 0.95), Color(0.88, 1, 0.82)],
	]
	for p in pills:
		var c: int = n[p[1]]
		if c == 0:
			continue
		var label := "%d %s" % [c, p[0]]
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 18.0
		px -= w
		_pill(font, px, y + 5.0, label, p[2], p[3])
		px -= 8.0
	y += 40.0
	_canvas.draw_line(Vector2(x, y), Vector2(right, y), Color(1, 0.9, 0.7, 0.18), 1.0)
	y += HEAD_H - 40.0
	# The top-up (or K / N) line: an amber strip that slides in from the left.
	var nl := note_lines()
	if not nl.is_empty():
		var t := clampf(note_age / NOTE_IN, 0.0, 1.0)
		var e := 1.0 - (1.0 - t) * (1.0 - t)
		var fade := e * clampf(_note_t / 0.4, 0.0, 1.0) if _note_t > 0.0 else e
		var h := nl.size() * NOTE_ROW + 4.0
		var sx := x - 14.0 * (1.0 - e)
		_canvas.draw_rect(Rect2(sx, y - 15.0, inner, h), Color(0.95, 0.66, 0.25, 0.1 * fade))
		_canvas.draw_rect(Rect2(sx, y - 15.0, 3.0, h), Color(NOTE, fade))
		var ny := y
		for line in nl:
			_canvas.draw_string(font, Vector2(sx + 12.0, ny), line, HORIZONTAL_ALIGNMENT_LEFT, inner - 18.0, NOTE_FONT, Color(NOTE, fade))
			ny += NOTE_ROW
		y += nl.size() * NOTE_ROW + 8.0
	var shown := visible_rows(rows_that_fit())
	# The name column: as wide as the widest name and place shown, at most 46%.
	var col_w := 0.0
	for i in shown:
		var r: Dictionary = rows[i]
		if r.has("heading"):
			continue
		var w := font.get_string_size(str(r.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 8.0 + font.get_string_size(str(r.get("near", r.where)), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		col_w = maxf(col_w, w + (16.0 if r.has("near") else 0.0))
	col_w = minf(col_w + 40.0, inner * 0.46)  # the mark (22 px) and a gap before the reasons
	if list.is_empty():
		_canvas.draw_string(font, Vector2(x, y + 2.0), BaseStatus.summary(list), HORIZONTAL_ALIGNMENT_LEFT, inner, 16, SOFT)
		y += ROW
	var drawn := 0
	var stripe := 0
	# Every shown line, every frame while the page is on screen (under 30 fit).
	for i in shown:
		var r: Dictionary = rows[i]
		var a := row_alpha(i)
		var slide := 10.0 * (1.0 - a)
		var mid := y - 5.0
		if r.has("heading"):
			# v2.9.18: BASE / OUTPOST n, with how many of its pieces are stuck after it.
			var head := str(r.heading)
			var cut := head.find("  (")
			var title := head.substr(0, cut) if cut >= 0 else head
			var rest := head.substr(cut + 2).trim_prefix("(").trim_suffix(")") if cut >= 0 else ""
			var hx := x + slide
			_canvas.draw_string(font, Vector2(hx, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(HEADING, a))
			var hw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			if rest != "":
				_canvas.draw_string(font, Vector2(hx + hw + 10.0, y), rest, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(HEADING.darkened(0.2), a))
				hw += 10.0 + font.get_string_size(rest, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			if hx + hw + 12.0 < right:
				_canvas.draw_line(Vector2(hx + hw + 12.0, mid), Vector2(right, mid), Color(HEADING, 0.25 * a), 1.0)
			y += ROW
			stripe = 0
			continue
		drawn += 1
		var ign: bool = r.get("ignored", false)
		var state: String = "ignored" if ign else str(r.state)
		var col: Color = IGNORED if ign else COLOURS.get(r.state, TEXT)
		var lx := x + (16.0 if r.has("near") else 0.0) + slide
		# A faint stripe on every other line, and the glow of a changed one.
		if stripe % 2 == 1:
			_canvas.draw_rect(Rect2(x - 8.0, y - ROW + 6.0, inner + 16.0, ROW), Color(1, 0.9, 0.7, 0.035 * a))
		stripe += 1
		var glow: float = flash.get(str(r.get("key", "")), 0.0) / FLASH_TIME
		if glow > 0.0:
			var gc: Color = col if not ign else IGNORED
			_canvas.draw_rect(Rect2(x - 8.0, y - ROW + 6.0, inner + 16.0, ROW), Color(gc, 0.22 * glow * a))
			_canvas.draw_rect(Rect2(x - 8.0, y - ROW + 6.0, 3.0, ROW), Color(gc, 0.9 * glow * a))
		_mark(state, Vector2(lx + 7.0, mid), a)
		var nx := lx + 22.0
		_canvas.draw_string(font, Vector2(nx, y), str(r.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(TEXT if not ign else IGNORED, a))
		var nw := font.get_string_size(str(r.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var tx := x + col_w
		_canvas.draw_string(font, Vector2(nx + nw + 8.0, y), str(r.get("near", r.where)), HORIZONTAL_ALIGNMENT_LEFT, maxf(tx - (nx + nw + 8.0) - 10.0, 20.0), 14, Color(SOFT.darkened(0.1) if not ign else IGNORED, a))
		var why := str(r.text) + ("  (ignored)" if ign else "")
		_canvas.draw_string(font, Vector2(tx + slide, y), why, HORIZONTAL_ALIGNMENT_LEFT, maxf(right - tx, 50.0), 15, Color(col, a))
		y += ROW
	if drawn < list.size():
		_canvas.draw_string(font, Vector2(x + 22.0, y), "...and %d more" % (list.size() - drawn), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, SOFT)
		y += ROW
	_draw_footer(font, x, card.end.y - footer_h() + 6.0)


## The rule, the legend line (marks with words) and the keys as key caps.
func _draw_footer(font: Font, x: float, y: float) -> void:
	var inner := inner_w()
	_canvas.draw_line(Vector2(x, y), Vector2(x + inner, y), Color(1, 0.9, 0.7, 0.18), 1.0)
	y += 6.0
	var lx := x
	var mid := y + LEGEND_H * 0.5
	for it in legend():
		_mark(it[0], Vector2(lx + 7.0, mid), 1.0, false)
		_canvas.draw_string(font, Vector2(lx + 20.0, mid + 5.0), it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, SOFT)
		lx += 20.0 + font.get_string_size(it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 22.0
	y += LEGEND_H
	for row in _key_layout().rows:
		var km := y + KEY_ROW_H * 0.5
		for it in row:
			var chip: Dictionary = it.chip
			var kx: float = x + it.x
			if chip.key != "":
				var down: float = clampf(_press.get(chip.key, 0.0) / PRESS_TIME, 0.0, 1.0)
				KeyCaps.draw_cap(_canvas, font, chip.key, Rect2(kx, km - KEY_SIZES.cap_h * 0.5, it.cap_w, KEY_SIZES.cap_h), KEY_SIZES.cap_font, 1.0, down)
				kx += it.cap_w + KEY_SIZES.space
			if chip.s != "":
				_canvas.draw_string(font, Vector2(kx, km + KEY_SIZES.font * 0.36), chip.s, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_SIZES.font, SOFT)
		y += KEY_ROW_H
