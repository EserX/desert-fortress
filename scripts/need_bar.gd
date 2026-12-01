extends Control
## v2.23.1: a HUD bar (health, food, water, warmth) that moves instead of
## jumping. A loss leaves a pale "trail" of what was just lost that waits a
## moment and then drains away; a gain fills up smoothly with a short shine.
## Drawn in code; `value` / `max_value` work like a ProgressBar's.

const TRAIL_HOLD := 0.45      # s the trail waits after a loss before it drains
const TRAIL_SPEED := 0.55     # share of the bar per second it drains
const FILL_RATE := 9.0        # how fast the fill eases towards the value (1/s)
const SHINE_TIME := 0.5       # s a gain glows

var max_value := 100.0
var value := 100.0:
	set(v):
		var nv := clampf(v, 0.0, max_value)
		if nv < value - 0.01:
			# A loss: the trail stays where the bar was (or higher, if it is still draining).
			trail = maxf(trail, shown)
			_hold = TRAIL_HOLD
			shown = minf(shown, nv)  # the fill drops at once, so the loss reads as a hit
		elif nv > value + 0.4:
			_shine = SHINE_TIME
		if nv != value:
			queue_redraw()
		value = nv
var fill_color := Color(0.85, 0.22, 0.18):
	set(c):
		if c != fill_color:
			fill_color = c
			queue_redraw()
var back_color := Color(0, 0, 0, 0.45)
var shown := 100.0   # the fill as drawn (eases up to value on a gain)
var trail := 100.0   # top of the pale trail (>= shown while it drains)
var _hold := 0.0
var _shine := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	shown = value
	trail = value


## Jumps straight to v with no trail or shine (the first reading, a load).
func snap(v: float) -> void:
	value = v
	shown = value
	trail = value
	_hold = 0.0
	_shine = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if step(delta):
		queue_redraw()


## Moves the fill, trail and shine on by delta seconds. True when anything moved.
func step(delta: float) -> bool:
	var before := Vector3(shown, trail, _shine)
	if shown < value:
		shown = minf(value, shown + maxf((value - shown) * (1.0 - exp(-FILL_RATE * delta)), max_value * 0.02 * delta))
	elif shown > value:
		shown = value
	if _hold > 0.0:
		_hold -= delta
	elif trail > shown:
		trail = maxf(shown, trail - max_value * TRAIL_SPEED * delta)
	if trail < shown:
		trail = shown
	_shine = maxf(0.0, _shine - delta)
	return before != Vector3(shown, trail, _shine)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, back_color)
	if max_value <= 0.0:
		return
	var w := size.x / max_value
	if trail > shown:
		# The part just lost: a pale, warm version of the bar's colour.
		var tc := fill_color.lerp(Color(1.0, 0.95, 0.85), 0.6)
		tc.a = 0.85
		draw_rect(Rect2(shown * w, 0, (trail - shown) * w, size.y), tc)
	if shown > 0.0:
		var f := Rect2(0, 0, shown * w, size.y)
		draw_rect(f, fill_color)
		# A lighter top edge, so the bar reads as a bar and not a flat strip.
		draw_rect(Rect2(0, 0, f.size.x, maxf(1.0, size.y * 0.3)), Color(1, 1, 1, 0.14))
		if _shine > 0.0:
			var a := _shine / SHINE_TIME
			draw_rect(f, Color(1, 1, 1, 0.35 * a))
			# A bright tip at the end of the bar while it fills.
			draw_rect(Rect2(f.size.x - 2.0, -1.0, 2.0, size.y + 2.0), Color(1, 1, 0.9, 0.9 * a))
