extends SceneTree
## Stall catcher (v2.10.2): stands in for the editor's debugger and, when the
## game stops answering, pauses it and prints where its GDScript is stuck.
## Start it first, then the game (or a tool) with --remote-debug pointing at it:
##   godot --headless --path . -s tools/stall_watch.gd -- port=6007 stall=60
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . -s tools/screenshot.gd \
##       --rendering-method gl_compatibility --resolution 1280x720 --remote-debug tcp://127.0.0.1:6007
## A running game sends the debugger a few messages every frame; when none come
## for `stall` seconds, this sends "break" (the editor's pause button). Godot
## checks for that between GDScript lines, so a script stuck in a loop stops
## there and its stack (file, line, function) and the locals of its top frames
## are printed. No answer within 15 s means the game is stuck outside GDScript
## (the engine, physics or the renderer). Up to 3 reports, then it quits.
## Script errors break into the debugger too: their stack is printed and the
## game is told to go on, so a run with this attached doesn't hang on an error.
## Optional: "log=PATH" also writes the reports to a file.

var port := 6007
var stall := 60.0
var log_path := ""
var server := TCPServer.new()
var peer: StreamPeerTCP
var thread_id := 0          # the game's main thread, from its first message
var last_msg := 0.0         # Time in seconds of the last message from the game
var asked_at := -1.0        # when "break" was sent (-1: not waiting for it)
var reports := 0
var connected_once := false
var _frames_seen := 0       # frames whose variables came back for this report
var _frames_wanted := 3     # frames asked for (at most 3)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("port="):
			port = int(arg.substr(5))
		elif arg.begins_with("stall="):
			stall = maxf(float(arg.substr(6)), 5.0)
		elif arg.begins_with("log="):
			log_path = arg.substr(4)
	if server.listen(port, "127.0.0.1") != OK:
		_say("stall_watch: can't listen on port %d" % port)
		quit(1)
		return
	_say("stall_watch: waiting for the game on port %d (stall after %.0f s)" % [port, stall])


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _say(text: String) -> void:
	print(text)
	if log_path != "":
		var f := FileAccess.open(log_path, FileAccess.READ_WRITE if FileAccess.file_exists(log_path) else FileAccess.WRITE)
		if f:
			f.seek_end()
			f.store_line(text)


func _send(cmd: String, data: Array = []) -> void:
	if peer and peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		peer.put_var([cmd, thread_id, data])


func _process(_d: float) -> bool:
	if peer == null:
		if server.is_connection_available():
			peer = server.take_connection()
			connected_once = true
			last_msg = _now()
			_say("stall_watch: the game connected")
		return false
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_say("stall_watch: the game closed (%d stall reports)" % reports)
		quit(0)
		return true
	# Every message the game has sent so far (a few per frame).
	while peer.get_available_bytes() >= 4:
		var msg = peer.get_var()
		last_msg = _now()
		if msg is Array and msg.size() == 3:
			_on_message(str(msg[0]), int(msg[1]), msg[2] if msg[2] is Array else [])
	var quiet := _now() - last_msg
	if asked_at < 0.0 and quiet > stall and thread_id != 0:
		reports += 1
		_say("\n=== stall_watch: no frame for %.0f s, pausing the game (report %d) ===" % [quiet, reports])
		asked_at = _now()
		_send("break")
	elif asked_at >= 0.0 and _now() - asked_at > 15.0:
		_say("=== stall_watch: the game didn't pause in 15 s: stuck outside GDScript (engine, physics or renderer) ===")
		asked_at = -1.0
		last_msg = _now()
		if reports >= 3:
			quit(2)
			return true
	return false


func _on_message(cmd: String, tid: int, data: Array) -> void:
	if thread_id == 0 and tid != 0:
		thread_id = tid
	match cmd:
		"debug_enter":
			# [can_continue, error text, has a stack, thread]
			var why := str(data[1]) if data.size() > 1 else ""
			_say("--- paused%s ---" % ((": " + why) if why != "" else " (stall)"))
			_send("get_stack_dump")
		"stack_dump":
			var lines := _stack_lines(data)
			_say("Stack (most recent call first):")
			for line in lines:
				_say("  " + line)
			# The locals of the top frames (asking past the end is an error).
			_frames_wanted = clampi(lines.size(), 1, 3)
			for f in _frames_wanted:
				_send("get_stack_frame_vars", [f])
		"stack_frame_var":
			# [name, kind (0 local, 1 member, 2 global), type, value...]
			if data.size() >= 4 and int(data[1]) == 0:
				_say("    local %s = %s" % [data[0], str(data[3]).left(160)])
		"stack_frame_vars":
			_on_frame_vars()


## Godot answers each frame's variables with a count and then one message per
## variable. After the last frame's the report is complete: let the game go on.
func _on_frame_vars() -> void:
	_say("  frame %d:" % _frames_seen)
	_frames_seen += 1
	if _frames_seen < _frames_wanted:
		return
	_frames_seen = 0
	var stalled := asked_at >= 0.0
	asked_at = -1.0
	last_msg = _now()
	_send("continue")
	if stalled and reports >= 3:
		_say("stall_watch: 3 reports, done")
		quit(2)


## The stack dump as "res://file.gd:line in function" lines. Godot 4 sends it
## flat: [file, line, function, file, line, function, ...] (older builds put
## the count first), so this reads it either way.
static func _stack_lines(data: Array) -> Array:
	var out := []
	var flat := data.duplicate()
	if flat.size() % 3 == 1:
		flat.pop_front()
	for i in range(0, flat.size() - 2, 3):
		out.append("%s:%s in %s()" % [flat[i], flat[i + 1], flat[i + 2]])
	return out
