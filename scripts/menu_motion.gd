extends Node
## v2.23.4: motion for a menu panel (made by menu_ui.gd's panel(), lives inside it).
## pop_in(): the panel fades in and grows from 94% with a small overshoot, and the
## dimmed backdrop behind it fades up. animate_rows(): the page's rows (buttons,
## titles, notes) fade in one after another from the top, buttons also rising to
## full size. Driven by hand in step() so the tests can play it frame by frame.
## Only what was asked for is animated: a panel that rebuilds itself (inventory,
## shop) and never calls these is left alone.

const POP_TIME := 0.22  ## seconds for the panel to pop in
const POP_FROM := 0.94  ## the panel's size when it starts
const DIM_TIME := 0.3  ## seconds for the backdrop to fade up
const ROW_TIME := 0.18  ## seconds for one row to fade in
const ROW_GAP := 0.035  ## each row starts this much after the one above it
const ROW_MAX_DELAY := 0.3  ## long pages: rows far down don't wait longer than this
const ROW_FROM := 0.96  ## rows that aren't buttons grow from this size

var box: Control  ## the panel
var col: Control  ## its list of rows
var pop := 1.0  ## 0 just opened, 1 in place
var _dim: CanvasItem
var _dim_alpha := 1.0
var _dim_t := 1.0
var _rows: Array = []  ## [{node, delay}]
var _row_t := 0.0


func _process(delta: float) -> void:
	step(delta)


## Opens the panel with a pop; `dim` (optional) is the backdrop to fade up with it.
func pop_in(dim: CanvasItem = null) -> void:
	pop = 0.0
	if dim != null:
		if _dim != dim:
			_dim = dim
			_dim_alpha = dim.modulate.a
		_dim_t = 0.0
	step(0.0)


## The rows now in the list fade in from the top one by one.
func animate_rows() -> void:
	_rows.clear()
	_row_t = 0.0
	var i := 0
	for c in col.get_children():
		if c is Control:
			_rows.append({"node": c, "delay": minf(i * ROW_GAP, ROW_MAX_DELAY)})
			i += 1
	step(0.0)


func is_busy() -> bool:
	return pop < 1.0 or _dim_t < 1.0 or not _rows.is_empty()


## Runs every frame (the panel's process mode, so menus over a paused game still
## move); at most one panel and its rows (a page has under 30) per open menu.
func step(delta: float) -> void:
	if is_instance_valid(box) and pop < 1.0:
		pop = minf(pop + delta / POP_TIME, 1.0)
		box.pivot_offset = box.size * 0.5
		var s := lerpf(POP_FROM, 1.0, back_out(pop))
		box.scale = Vector2(s, s)
		box.modulate.a = ease_out(minf(pop * 1.6, 1.0))
	if _dim_t < 1.0:
		_dim_t = minf(_dim_t + delta / DIM_TIME, 1.0)
		if is_instance_valid(_dim):
			_dim.modulate.a = _dim_alpha * ease_out(_dim_t)
	if _rows.is_empty():
		return
	_row_t += delta
	var done := true
	for r in _rows:
		var n = r.node
		if not is_instance_valid(n):
			continue
		var t := clampf((_row_t - float(r.delay)) / ROW_TIME, 0.0, 1.0)
		if t < 1.0:
			done = false
		n.modulate.a = ease_out(t)
		if "intro" in n:
			n.intro = t
		else:
			n.pivot_offset = n.size * 0.5
			var s := lerpf(ROW_FROM, 1.0, ease_out(t))
			n.scale = Vector2(s, s)
	if done:
		_rows.clear()


static func ease_out(t: float) -> float:
	var u := 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - u * u * u


## Eases out past 1 a little and settles back (the pop's overshoot).
static func back_out(t: float) -> float:
	const C := 1.6
	var u := clampf(t, 0.0, 1.0) - 1.0
	return 1.0 + (C + 1.0) * u * u * u + C * u * u
