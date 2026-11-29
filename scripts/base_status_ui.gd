extends CanvasLayer
## v2.9: the base status page (J). A list of every machine, furnace,
## generator and defence (turrets, floodlights, fences): where it is and whether it is working, and why not (the lines
## come from base_status.gd). Like the map, it only shows; the game goes on.

const BaseStatus = preload("res://scripts/base_status.gd")
const SpareWater = preload("res://scripts/spare_water.gd")

const TEXT := Color(1, 0.95, 0.85)
const COLOURS := {
	BaseStatus.RUNNING: Color(0.6, 1.0, 0.5),
	BaseStatus.STUCK: Color(1.0, 0.55, 0.4),
	BaseStatus.IDLE: Color(0.85, 0.8, 0.7),
}
const HEADING := Color(0.55, 0.8, 1.0)  # v2.9.18: BASE / OUTPOST headings, blue like the outposts on the map
const MARKS := {BaseStatus.RUNNING: "[x]", BaseStatus.STUCK: "[!]", BaseStatus.IDLE: "[ ]"}
const IGNORED := Color(0.62, 0.6, 0.56)  # v2.9.19: lines you told the guide to skip (N)
const REFRESH := 0.25   # seconds between new lines while open
const NOTE_TIME := 6.0  # seconds the top-up line stays up
const ROW := 24.0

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


func _ready() -> void:
	layer = 8
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.02, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_page)
	_root.add_child(_canvas)
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func toggle() -> void:
	_root.visible = not _root.visible
	if _root.visible:
		if main and main.map_ui and main.map_ui.is_open():
			main.map_ui.toggle()  # one full-screen page at a time
		refresh()


## Works the lines out again (four times a second while open).
func refresh() -> void:
	if main == null:
		return
	list = BaseStatus.entries(main.building, main.water, main.oases)
	rows = BaseStatus.page_rows(list)
	_canvas.queue_redraw()


func _process(delta: float) -> void:
	if not is_open():
		return
	if _note_t > 0.0:
		_note_t -= delta
		if _note_t <= 0.0:
			note = ""
			_canvas.queue_redraw()
	_t -= delta
	if _t <= 0.0:
		_t = REFRESH
		refresh()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event.is_action_pressed("base_status"):
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed("guide_me"):
		guide_me()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ignore_problem") and (is_open() or (main and main.hud and main.hud.guide_is_on())):
		if is_open():
			clear_ignores()
		else:
			ignore_current()
		get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed("top_up"):
		top_up()
		get_viewport().set_input_as_handled()
	elif is_open() and (event.is_action_pressed("pause") or event.is_action_pressed("map")):
		toggle()
		if event.is_action_pressed("map"):
			return  # let the map open
		get_viewport().set_input_as_handled()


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
	_canvas.queue_redraw()


## How many lines fit on the page at this window size.
func rows_that_fit() -> int:
	return maxi(int((_canvas.size.y - 222.0 - 22.0 * note_lines().size()) / ROW), 1)


## v2.9.21: the note split into lines that fit across the page, broken after
## its sentences (". "), so a long top-up line (turrets, then generators) no
## longer runs off the screen. A sentence too long on its own is cut at the edge.
func note_lines() -> Array:
	if note == "":
		return []
	var font := ThemeDB.fallback_font
	var width := maxf(_canvas.size.x - 160.0, 200.0)
	var out: Array = []
	var line := ""
	var parts := note.split(". ")
	for i in parts.size():
		var part: String = parts[i] + ("." if i < parts.size() - 1 else "")
		var joined := part if line == "" else line + " " + part
		if line != "" and font.get_string_size(joined, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x > width:
			out.append(line)
			line = part
		else:
			line = joined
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


func _draw_page() -> void:
	var font := ThemeDB.fallback_font
	var x := 80.0
	var y := 90.0
	_canvas.draw_string(font, Vector2(x, y), "BASE STATUS", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, TEXT)
	y += 34.0
	_canvas.draw_string(font, Vector2(x, y), BaseStatus.summary(list), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, TEXT)
	y += 36.0
	var width := _canvas.size.x - x * 2.0
	for nl in note_lines():
		_canvas.draw_string(font, Vector2(x, y - 8.0), nl, HORIZONTAL_ALIGNMENT_LEFT, width, 17, Color(1.0, 0.85, 0.4))
		y += 22.0
	var shown := visible_rows(rows_that_fit())
	var drawn := 0
	for i in shown:
		var r: Dictionary = rows[i]
		if r.has("heading"):
			# v2.9.18: BASE / OUTPOST n, with how many of its pieces are stuck.
			_canvas.draw_string(font, Vector2(x, y), r.heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, HEADING)
			y += ROW
			continue
		drawn += 1
		var ign: bool = r.get("ignored", false)
		var col: Color = IGNORED if ign else COLOURS.get(r.state, TEXT)
		var head := "%s %s, %s:" % ["[-]" if ign else MARKS.get(r.state, "[ ]"), r.name, r.get("near", r.where)]
		var lx := x + (16.0 if r.has("near") else 0.0)
		_canvas.draw_string(font, Vector2(lx, y), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, col)
		var hw := font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		_canvas.draw_string(font, Vector2(lx + hw + 10.0, y), r.text + ("  (ignored)" if ign else ""), HORIZONTAL_ALIGNMENT_LEFT, maxf(width - hw - 10.0 - (lx - x), 50.0), 17, col)
		y += ROW
	if drawn < list.size():
		_canvas.draw_string(font, Vector2(x, y), "...and %d more" % (list.size() - drawn), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
	var ign_n := BaseStatus.ignored_count(list)
	var ign_key := "    [-] ignored: N clears %d" % ign_n if ign_n > 0 else "    (N on the guide ignores a piece)"
	_canvas.draw_string(font, Vector2(x, _canvas.size.y - 72.0), "[!] stuck: needs you (red ! on the map, M)    [ ] idle: nothing to do    [x] working" + ign_key, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
	var guide_key := "K turns the guide off" if main and main.hud and main.hud.guide_manual and main.hud.guide_is_on() else "K guides you to the nearest problem"
	_canvas.draw_string(font, Vector2(x, _canvas.size.y - 50.0), "L loads turrets and fuels generators near you        %s        J or Esc closes" % guide_key, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
