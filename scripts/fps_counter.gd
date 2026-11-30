extends CanvasLayer
## v2.22.1: a small frames-per-second counter (Settings > Show FPS), above everything,
## on the title screen too. Shows the average over the last half second and the slowest
## frame in it (a stutter shows there even when the average looks fine), green when
## smooth, amber when playable, red when slow.

const PERIOD := 0.5     # seconds between updates
const GOOD := 55.0      # FPS at or above: green
const OK := 30.0        # FPS at or above: amber, below: red

var label: Label
var _time := 0.0
var _frames := 0
var _worst := 0.0


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS  # also in the pause menu
	label = Label.new()
	label.position = Vector2(20, 46)  # under the game name and version in the top left
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	label.text = "-- FPS"
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	if _time >= PERIOD:
		show_numbers(float(_frames) / _time, _worst * 1000.0)
		_time = 0.0
		_frames = 0
		_worst = 0.0


## Writes the line and picks its colour.
func show_numbers(fps: float, worst_ms: float) -> void:
	label.text = "%d FPS  (slowest %.0f ms)" % [roundi(fps), worst_ms]
	label.add_theme_color_override("font_color", colour_for(fps))


static func colour_for(fps: float) -> Color:
	if fps >= GOOD:
		return Color(0.55, 0.95, 0.5)
	if fps >= OK:
		return Color(1.0, 0.8, 0.35)
	return Color(1.0, 0.4, 0.35)
