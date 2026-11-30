extends SceneTree
## v2.22.2: frame-rate benchmark. For each graphics preset (Low, Medium, High, Ultra) it
## loads a fresh world with the soak test's fortress (tools/bench_fortress.gd) and times
## two runs while the camera turns a full circle: "Day" (the base and dunes in the late
## afternoon sun) and "Night wave" (6 m over the yard: a wave-8 fight round the walls, with floodlight,
## fire pit, turrets firing and an electric fence). Vsync is off so the numbers aren't
## capped. At the end it shows a table on screen, prints it, and writes it to
## user://fps_bench_<renderer>.md. Your settings file is never changed.
##   ./play.sh --bench            (Forward+, your normal renderer)
##   ./play.sh --bench --compat   (Compatibility)
##   godot --path . -s tools/fps_bench.gd [--rendering-method gl_compatibility]
## Options after "--": presets=0,2 (which ones), seconds=8 (per run), auto=1 (quit at
## the end instead of waiting for a key; for unattended runs), shots=1 (save the panel
## part-way and the results as screenshots/bench_*.png, for checking the look).

const BenchFortress = preload("res://tools/bench_fortress.gd")
const FpsCounter = preload("res://scripts/fps_counter.gd")

## The two runs per preset: time of day, where the camera stands, its pitch.
const RUNS := [
	{"name": "Day", "hour": 16.5, "pos": Vector3(13, 1.2, 20), "pitch": -0.12, "wave": false},
	{"name": "Night wave", "hour": 21.5, "pos": Vector3(0.5, 6.0, 0.5), "pitch": -0.38, "wave": true}  # above the yard, out of reach,
]
const WARMUP := 1.5   # seconds a run plays before it is timed (shaders compile, mutants start)
const SMOOTH_AVG := 55.0   # a preset counts as smooth at or above this average...
const SMOOTH_LOW := 40.0   # ...with its slowest 1% of frames at or above this

var presets: Array = [0, 1, 2, 3]
var seconds := 8.0
var auto_quit := false
var shots := false
var _shot_taken := false

var main: Node
var settings: Node
var _saved := {}           # the player's settings, put back at the end (never saved)
var _vsync := DisplayServer.VSYNC_ENABLED
var _step := "load"        # load, warm, time, next, done
var _pi := 0               # index into presets
var _ri := 0               # index into RUNS
var _wait := 0             # frames to wait in "load" / "next"
var _clock := 0.0          # seconds in the current step
var _last_us := 0
var _times: Array[float] = []  # frame times in ms of the run being timed
var results: Array = []    # one Dictionary per preset: {preset, scale, runs: [{avg, low, worst}]}
var _done_at := 0.0

var _ui: CanvasLayer
var _status: Label
var _live: Label
var _bar: ProgressBar


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("presets="):
			presets = Array(arg.substr(8).split(",")).map(func(v): return clampi(int(v), 0, 3))
		elif arg.begins_with("seconds="):
			seconds = maxf(1.0, float(arg.substr(8)))
		elif arg == "auto=1":
			auto_quit = true
		elif arg == "shots=1":
			shots = true
	settings = root.get_node("Settings")
	for k in ["quality", "render_scale", "show_fps", "hints"]:
		_saved[k] = settings.get(k)
	settings.hints = false  # no tips over the picture
	settings.show_fps = false
	_vsync = DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_make_ui()
	print("FPS benchmark: %s, %s, presets %s, %.0f s per run" % [settings.renderer(), RenderingServer.get_video_adapter_name(), presets, seconds])


func _process(delta: float) -> bool:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0 if _last_us > 0 else delta * 1000.0
	_last_us = now
	_clock += ms / 1000.0  # real time: Godot slows its own clock when frames are very slow
	match _step:
		"load":
			_wait -= 1
			if _wait <= 0:
				_load_preset()
		"warm":
			_turn(0.0)
			if _clock >= WARMUP:
				_step = "time"
				_clock = 0.0
				_times.clear()
		"time":
			_times.append(ms)
			_turn(_clock / seconds)
			if _times.size() % 15 == 0:
				_live.text = "%d FPS" % roundi(1000.0 / maxf(_times.slice(-15).reduce(func(a, b): return a + b, 0.0) / 15.0, 0.01))
			if shots and not _shot_taken and _ri == 1 and _clock >= seconds * 0.5:
				_shot_taken = true
				_save_shot("bench_running")
			if _clock >= seconds:
				_finish_run()
		"next":
			_wait -= 1
			if _wait <= 0:
				_step = "load"
		"done":
			if shots and _clock > 0.3 and _shot_taken:
				_shot_taken = false
				_save_shot("bench_results")
			if auto_quit and _clock > 0.5 or Input.is_key_pressed(KEY_ESCAPE) or Input.is_key_pressed(KEY_ENTER) or _clock > 300.0:
				_restore()
				quit(0)
	if _step in ["warm", "time"] and is_instance_valid(main):
		main.survival.health = 100.0  # the camera stands in the fight: keep it alive
	_update_bar()
	return false


## Frees the last world (if any), sets the next preset and loads a fresh world.
func _load_preset() -> void:
	var q: int = presets[_pi]
	settings.quality = q
	settings.render_scale = float(settings.QUALITY[q].scale)
	settings.apply()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.pause_menu.set_process_unhandled_input(false)  # Esc can't pause the timing
	main.survival.set_process(false)
	BenchFortress.build(main)
	results.append({"preset": q, "scale": settings.render_scale, "runs": []})
	_ri = 0
	_start_run()


## Puts the camera and the world into the current run's setup and starts its warm-up.
func _start_run() -> void:
	var r: Dictionary = RUNS[_ri]
	var dn = main.day_night
	dn.time_scale = 0.0
	dn.restore(1, r.hour)
	var p = main.player
	p.set_physics_process(false)
	var pos: Vector3 = r.pos
	pos.y += main.terrain.surface_height(pos.x, pos.z)
	p.position = pos
	if r.wave:
		_start_wave()
	_status.text = "%s preset (%d of %d):  %s" % [settings.QUALITY[results[-1].preset].name, _pi + 1, presets.size(), r.name]
	_live.text = "warming up..."
	_step = "warm"
	_clock = 0.0


## A wave-8 night with its mutants already near the walls (same places every time:
## seeded), so the fight is on while it is timed.
func _start_wave() -> void:
	main.waves.wave = 7
	main.waves.start_wave()
	for i in 30:
		main.waves._process(1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2222
	for m in main.mutants.alive():
		var flat := Vector2(m.global_position.x, m.global_position.z)
		flat = flat.normalized() * rng.randf_range(12.0, 30.0)
		m.global_position = Vector3(flat.x, main.terrain.surface_height(flat.x, flat.y) + 0.1, flat.y)


## Camera: a full turn over the timed part (t from 0 to 1).
func _turn(t: float) -> void:
	if not is_instance_valid(main):
		return
	var r: Dictionary = RUNS[_ri]
	main.player.rotation.y = 0.55 + TAU * t
	main.player.head.rotation.x = r.pitch


## Stores the timed run, then goes to the next run, the next preset or the results.
func _finish_run() -> void:
	results[-1].runs.append(summarize(_times))
	print("  %s / %s: %s" % [settings.QUALITY[results[-1].preset].name, RUNS[_ri].name, results[-1].runs[-1]])
	_ri += 1
	if _ri < RUNS.size():
		_start_run()
		return
	root.remove_child(main)
	main.queue_free()
	_pi += 1
	_wait = 10
	if _pi < presets.size():
		_step = "next"
		_status.text = "Loading the next preset..."
		_live.text = ""
		return
	_show_results()


## Average FPS, 1%-low FPS (the frame time 99% of frames beat) and the slowest frame.
static func summarize(times: Array) -> Dictionary:
	if times.is_empty():
		return {"avg": 0.0, "low": 0.0, "worst": 0.0, "frames": 0}
	var sorted := times.duplicate()
	sorted.sort()
	var total: float = sorted.reduce(func(a, b): return a + b, 0.0)
	var p99: float = sorted[clampi(int(ceil(sorted.size() * 0.99)) - 1, 0, sorted.size() - 1)]
	return {"avg": 1000.0 * sorted.size() / maxf(total, 0.001), "low": 1000.0 / maxf(p99, 0.001), "worst": sorted[-1], "frames": sorted.size()}


## The highest preset that stays smooth in every run, or -1 if none does.
static func recommend(res: Array) -> int:
	var best := -1
	for r in res:
		var ok: bool = not r.runs.is_empty()
		for run in r.runs:
			ok = ok and run.avg >= SMOOTH_AVG and run.low >= SMOOTH_LOW
		if ok:
			best = maxi(best, int(r.preset))
	return best


## The table as Markdown (printed, and written to user://).
func report() -> String:
	var lines := []
	lines.append("FPS benchmark, Desert Fortress v%s, %s" % [ProjectSettings.get_setting("application/config/version", "?"), Time.get_datetime_string_from_system().replace("T", " ")])
	lines.append("Renderer %s, %s, window %dx%d, vsync off, %.0f s per run" % [settings.renderer(), RenderingServer.get_video_adapter_name(), root.get_visible_rect().size.x, root.get_visible_rect().size.y, seconds])
	lines.append("")
	lines.append("| Preset | Render scale | Day avg | Day 1% low | Night wave avg | Night 1% low | Slowest frame |")
	lines.append("|---|---|---|---|---|---|---|")
	for r in results:
		var cells := [settings.QUALITY[r.preset].name, "%d%%" % roundi(r.scale * 100.0)]
		var worst := 0.0
		for run in r.runs:
			cells.append("%.0f" % run.avg)
			cells.append("%.0f" % run.low)
			worst = maxf(worst, run.worst)
		cells.append("%.0f ms" % worst)
		lines.append("| " + " | ".join(cells) + " |")
	var rec := recommend(results)
	lines.append("")
	lines.append(("Smooth up to: **%s**" % settings.QUALITY[rec].name) if rec >= 0 else "No preset stayed smooth (55 FPS average, 40 for the slowest 1%): try Low with a lower render scale.")
	return "\n".join(lines)


func _show_results() -> void:
	_step = "done"
	_clock = 0.0
	DisplayServer.window_set_vsync_mode(_vsync)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var text := report()
	var path := "user://fps_bench_%s.md" % settings.renderer()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text + "\n")
		f.close()
	print("== FPS BENCH DONE\n" + text + "\nsaved to " + ProjectSettings.globalize_path(path))
	for c in _ui.get_children():
		c.queue_free()
	_results_panel(path)


## The finished table on screen: one row per preset, numbers coloured like the FPS counter.
func _results_panel(path: String) -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.08, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)
	box.add_child(_label("Benchmark results", 30, Color(1.0, 0.85, 0.55)))
	box.add_child(_label("%s  -  %s  -  %dx%d, vsync off" % [_renderer_name(), RenderingServer.get_video_adapter_name(), root.get_visible_rect().size.x, root.get_visible_rect().size.y], 15, Color(0.75, 0.72, 0.66)))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for h in ["Preset", "Scale", "Day", "Day 1% low", "Night wave", "Night 1% low"]:
		grid.add_child(_label(h, 15, Color(0.7, 0.68, 0.62)))
	var rec := recommend(results)
	for r in results:
		var name: String = settings.QUALITY[r.preset].name
		grid.add_child(_label(name + ("  *" if r.preset == rec else ""), 19, Color(1.0, 0.85, 0.55) if r.preset == rec else Color(0.92, 0.9, 0.85)))
		grid.add_child(_label("%d%%" % roundi(r.scale * 100.0), 19, Color(0.92, 0.9, 0.85)))
		for run in r.runs:
			grid.add_child(_label("%.0f FPS" % run.avg, 19, FpsCounter.colour_for(run.avg)))
			grid.add_child(_label("%.0f" % run.low, 19, FpsCounter.colour_for(run.low)))
	var verdict := ("*  Smooth up to %s on this computer (%.0f+ FPS, slowest 1%% above %.0f)." % [settings.QUALITY[rec].name, SMOOTH_AVG, SMOOTH_LOW]) if rec >= 0 \
		else "No preset stayed smooth here: try Low with the render scale at 50-65%."
	box.add_child(_label(verdict, 17, Color(0.55, 0.95, 0.5) if rec >= 0 else Color(1.0, 0.8, 0.35)))
	box.add_child(_label("Saved to " + ProjectSettings.globalize_path(path), 13, Color(0.6, 0.58, 0.54)))
	box.add_child(_label("Your settings weren't changed.   Esc or Enter to close.", 15, Color(0.75, 0.72, 0.66)))


func _renderer_name() -> String:
	return "Forward+" if settings.renderer() == "forward_plus" else "Compatibility"


## The small panel at the top while it runs: what is being timed, live FPS and progress.
func _make_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 60
	root.add_child.call_deferred(_ui)
	var panel := PanelContainer.new()
	panel.position = Vector2(20, 64)  # top left, under the game name: clear of the compass and the HUD's banners
	panel.custom_minimum_size = Vector2(400, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.06, 0.82)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	_ui.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(_label("BENCHMARK  -  hands off, about %d s" % roundi(presets.size() * (RUNS.size() * (seconds + WARMUP) + 6.0)), 13, Color(1.0, 0.85, 0.55)))
	_status = _label("Loading the world...", 18, Color(0.95, 0.93, 0.88))
	box.add_child(_status)
	_live = _label("", 15, Color(0.75, 0.72, 0.66))
	box.add_child(_live)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.75, 0.35)
	fill.set_corner_radius_all(3)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(1, 1, 1, 0.12)
	back.set_corner_radius_all(3)
	_bar.add_theme_stylebox_override("fill", fill)
	_bar.add_theme_stylebox_override("background", back)
	box.add_child(_bar)


func _update_bar() -> void:
	if _bar == null or not is_instance_valid(_bar):
		return
	var per := float(RUNS.size())
	var done := _pi * per + _ri
	if _step == "time":
		done += clampf(_clock / seconds, 0.0, 1.0)
	_bar.value = 100.0 * done / maxf(presets.size() * per, 1.0)


func _label(text: String, size: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 3)
	return l


func _save_shot(name: String) -> void:
	DirAccess.make_dir_recursive_absolute("res://screenshots")
	root.get_viewport().get_texture().get_image().save_png("res://screenshots/%s.png" % name)
	print("saved ", name)


## Puts the player's preset and render scale back (in memory only: nothing was saved).
func _restore() -> void:
	for k in _saved:
		settings.set(k, _saved[k])
	settings.apply()
