extends SceneTree
## Headless smoke tests. Run with:
##   godot --headless --path . -s tests/run_tests.gd --fixed-fps 60
## Exits with code 0 when everything passes, 1 otherwise.

var main: Node
var frame := 0
var failures: Array[String] = []
var start_pos: Vector3
var events: Array[String] = []
var title: Node
var game: Node


## Collects every error Godot reports while the tests run (script errors
## included), so a script that fails to compile or crashes fails the run even
## when the checks after it still pass.
class ErrorCatcher extends Logger:
	var errors: Array[String] = []
	var _lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		_lock.lock()
		errors.append("[%d] %s (%s:%d in %s)" % [error_type, rationale if rationale != "" else code, file, line, function])
		_lock.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass


var catcher := ErrorCatcher.new()


func _initialize() -> void:
	OS.add_logger(catcher)
	print("== Desert Fortress tests ==")
	game = root.get_node("Game")
	# Object animations snap at once, so checks straight after an action see the
	# end pose (_start_object_anim turns them back on to test them).
	load("res://scripts/object_anim.gd").instant = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS  ", msg)
	else:
		print("  FAIL  ", msg)
		failures.append(msg)


## Looting: aim at a crate, search it, loot is saved and restored.
func _test_loot() -> void:
	var loot = main.loot
	var kinds := {}
	for c in main.props.containers:
		kinds[c.kind] = true
	check(kinds.has("glovebox") and kinds.has("trunk") and kinds.has("crate"), "wrecks and ruins have containers (%d)" % loot.containers.size())
	# Stand in front of a crate and look at it.
	var crate: Dictionary = main.props.containers.filter(func(c): return c.kind == "crate")[0]
	var target: Vector3 = crate.lid.global_position
	var player = main.player
	var away := Vector3(1.6, 0, 0)
	player.position = target + away - Vector3(0, player.EYE_HEIGHT, 0)
	player.rotation.y = atan2(away.x, away.z)
	player.head.rotation.x = 0.0
	player.head.position.y = player.EYE_HEIGHT
	var seen: String = player.interact_target()
	check(seen == crate.id, "crosshair finds the crate (%s)" % seen)
	check(loot.prompt(crate.id).begins_with("[E] Search"), "prompt: " + loot.prompt(crate.id))
	var inv = main.inventory
	main.interact(crate.id)
	check(inv.weight() > 0.0, "searching puts loot in the inventory (%.1f kg)" % inv.weight())
	check(loot.open(crate.id).is_empty(), "a searched crate is empty")
	check(loot.prompt(crate.id).ends_with("(empty)"), "prompt shows empty")
	var data: Dictionary = main.collect_save_data()
	var before: Array = inv.slots.duplicate(true)
	loot.containers[crate.id].opened = false
	inv.load_data({})
	main.apply_save_data(JSON.parse_string(JSON.stringify(data)))
	check(loot.is_opened(crate.id), "opened containers are saved")
	check(inv.slots == before, "inventory is saved")
	_test_inventory()
	_test_inventory_pages()
	_test_hud_motion()
	_test_pickup_feed()
	_test_prompt_card()
	_test_build_card()
	_test_menu_motion()
	_test_map_motion()
	_test_status_motion()
	# Same seed and id always roll the same loot.
	var Items = load("res://scripts/items.gd")
	var r1 := RandomNumberGenerator.new()
	r1.seed = 9
	var r2 := RandomNumberGenerator.new()
	r2.seed = 9
	check(Items.roll("trunk", r1) == Items.roll("trunk", r2), "loot rolls are repeatable")


## v2.23.4: menu buttons light up and dip when pressed; panels pop in and the rows
## of a new page fade in one after another; panels that rebuild themselves don't.
func _test_menu_motion() -> void:
	var UI = load("res://scripts/menu_ui.gd")
	var holder := Control.new()
	holder.size = Vector2(1280, 720)
	main.hud.add_child(holder)
	var col: VBoxContainer = UI.panel(holder, 400.0)
	var m = UI.motion(col)
	check(m != null, "a menu panel has its motion")
	m.set_process(false)
	var head: Label = UI.title(col, "TEST")
	var b1: Button = UI.button(col, "One", func(): pass)
	var b2: Button = UI.button(col, "Two", func(): pass)
	var b3: Button = UI.button(col, "Off", func(): pass, false)
	for b in [b1, b2, b3]:
		b.set_process(false)
	check(b1.intro == 1.0 and b1.modulate.a == 1.0 and b1.scale == Vector2.ONE, "a button outside an animated page is in place at once (inventory, shop)")
	check(b1.get_theme_stylebox("pressed") != b1.get_theme_stylebox("normal") and b1.get_theme_stylebox("disabled") != b1.get_theme_stylebox("normal"), "buttons have their own pressed and disabled looks")
	var dark_bg: Color = b1.get_theme_stylebox("normal").bg_color
	b2.add_theme_color_override("font_color", Color(0.7, 1.0, 0.65))  # a panel's own colour (build manual)
	b1.test_hover = 1
	b1.step(0.04)
	check(b1.hover > 0.0 and b1.hover < 1.0 and b1.scale.x > 1.0, "the mouse over a button lights it up over a moment (%.2f)" % b1.hover)
	b1.step(0.2)
	var lit: float = 1.0 + b1.HOVER_GROW
	check(b1.hover == 1.0 and is_equal_approx(b1.scale.x, lit), "and it sits a little bigger (%.3f)" % b1.scale.x)
	check(b1.get_theme_stylebox("normal").bg_color != dark_bg and b1.get_theme_color("font_color").is_equal_approx(b1.ACCENT), "its card warms up and its words turn amber")
	b1.button_down.emit()
	b1.step(0.016)
	check(b1.press > 0.8 and b1.scale.x < 1.0, "pressing dips it (%.3f)" % b1.scale.x)
	b1.step(0.3)
	check(b1.press == 0.0 and is_equal_approx(b1.scale.x, lit), "and it springs back")
	b1.test_hover = 0
	b1.step(0.3)
	check(b1.hover == 0.0 and b1.scale == Vector2.ONE and b1.get_theme_stylebox("normal").bg_color.is_equal_approx(dark_bg), "the mouse leaving turns it back down")
	b2.test_hover = 1
	b2.step(0.3)
	b2.test_hover = 0
	b2.step(0.3)
	check(b2.get_theme_color("font_color").is_equal_approx(Color(0.7, 1.0, 0.65)), "a button with its own text colour gets it back after lighting up")
	b3.test_hover = 1
	b3.step(0.3)
	check(b3.hover == 0.0 and b3.scale == Vector2.ONE, "a disabled button never lights up")
	# A new page: rows fade in from the top, one after another.
	UI.animate_page(col)
	check(head.modulate.a == 0.0 and b1.intro == 0.0 and b3.modulate.a == 0.0, "a new page starts hidden")
	m.step(0.1)
	b2.step(0.0)
	check(head.modulate.a > b1.modulate.a and b1.modulate.a > b2.modulate.a and b2.modulate.a > 0.0 and b3.modulate.a == 0.0, "rows fade in from the top one after another (%.2f %.2f %.2f %.2f)" % [head.modulate.a, b1.modulate.a, b2.modulate.a, b3.modulate.a])
	check(b2.scale.x < 1.0 and head.scale.x < 1.0, "and grow into place as they come")
	m.step(1.0)
	b2.step(0.0)
	check(head.modulate.a == 1.0 and b3.modulate.a == 1.0 and b2.intro == 1.0 and b2.scale == Vector2.ONE and head.scale == Vector2.ONE, "then all of them are in place")
	check(not m.is_busy(), "and the motion is done")
	# Opening: the panel pops in and the backdrop fades up.
	var dim := ColorRect.new()
	dim.modulate.a = 0.8
	holder.add_child(dim)
	var box: Control = col.get_parent()
	UI.pop_in(col, dim)
	check(box.scale.x < 0.95 and box.modulate.a < 0.05 and dim.modulate.a == 0.0, "an opening panel starts small and clear (%.2f)" % box.scale.x)
	m.step(0.15)
	check(box.scale.x > 1.0 and box.modulate.a > 0.9, "grows a touch past its size (%.3f)" % box.scale.x)
	m.step(0.3)
	check(box.scale == Vector2.ONE and box.modulate.a == 1.0 and is_equal_approx(dim.modulate.a, 0.8), "and settles, the backdrop at its own shade")
	UI.pop_in(col, dim)
	m.step(1.0)
	check(is_equal_approx(dim.modulate.a, 0.8), "opening again keeps the backdrop's shade")
	holder.queue_free()
	# The pause menu uses it: open pops the panel and fades in its buttons.
	var pm = main.pause_menu
	pm.open()
	var pm_motion = UI.motion(pm._col)
	check(pm_motion != null and pm_motion.pop < 1.0 and pm._col.get_child(1).modulate.a == 0.0, "the pause menu pops in, its buttons waiting their turn")
	pm_motion.step(1.0)
	check(pm_motion.pop == 1.0 and pm._col.get_child(1).modulate.a == 1.0, "and is all there a moment later")
	pm.resume()
	var ds = main.death_screen
	ds.open("You died of a test.")
	check(UI.motion(ds._col).pop < 1.0 and ds._dim.modulate.a == 0.0, "the death screen's red wash fades up and its card pops in")
	UI.motion(ds._col).step(1.0)
	check(is_equal_approx(ds._dim.modulate.a, 1.0), "to its full shade")
	ds.close()
	# Inventory rebuilds its buttons; none of them should start hidden.
	main.inventory_ui.refresh()
	var hidden := 0
	for b in main.inventory_ui.find_children("*", "Button", true, false):
		if b.modulate.a < 1.0:
			hidden += 1
	check(hidden == 0, "the inventory's buttons are never left faded")


## v2.23.1: the need bars leave a trail on a loss that drains after a pause,
## fill up smoothly on a gain, snap on a load; hotbar slots grow when picked.
func _test_hud_motion() -> void:
	var NeedBar = load("res://scripts/need_bar.gd")
	var bar = NeedBar.new()
	bar.snap(80.0)
	check(bar.shown == 80.0 and bar.trail == 80.0, "a snapped bar has no trail")
	bar.value = 50.0
	check(bar.shown == 50.0 and bar.trail == 80.0, "a loss drops the fill at once and leaves a trail (%.0f / %.0f)" % [bar.shown, bar.trail])
	bar.step(0.3)
	check(bar.trail == 80.0, "the trail waits a moment before draining")
	for i in 10:
		bar.step(0.05)
	check(bar.trail < 80.0 and bar.trail > 50.0, "then it drains (%.1f)" % bar.trail)
	for i in 60:
		bar.step(0.05)
	check(bar.trail == 50.0, "and ends at the value")
	bar.value = 40.0
	bar.value = 30.0
	check(bar.trail == 50.0, "two quick losses keep one trail from the first height")
	bar.value = 90.0
	check(bar.shown < 90.0 and bar._shine > 0.0, "a gain fills up over time with a shine")
	bar.step(0.1)
	var mid: float = bar.shown
	check(mid > 30.0 and mid < 90.0, "half way after 0.1 s (%.1f)" % mid)
	for i in 40:
		bar.step(0.05)
	check(absf(bar.shown - 90.0) < 0.01 and bar.trail == bar.shown and bar._shine == 0.0, "the gain settles at the value")
	bar.value = 250.0
	check(bar.value == 100.0, "the value is kept within the bar")
	bar.free()
	# Loading a save snaps the bars to the loaded values (no trail).
	var hud = main.hud
	var sv = main.survival
	var old_h: float = sv.health
	hud._update_needs()
	var data: Dictionary = main.collect_save_data()
	data.survival.health = 20.0
	main.apply_save_data(JSON.parse_string(JSON.stringify(data)))
	hud._update_needs()
	check(hud._need_bars[0].trail == hud._need_bars[0].shown, "no drain trail after loading a save")
	sv.health = old_h
	hud._update_needs()
	# Hotbar: the picked slot grows and pops, the others go back.
	var inv = main.inventory
	var was: int = inv.selected
	main.select_hotbar((was + 3) % 9)
	var pick: int = inv.selected
	check(hud._slot_pop[pick] > 0.0, "picking a slot starts its pop")
	hud.step_hotbar(0.08)
	check(hud._hotbar_panels[pick].scale.x > hud.SLOT_PICKED_SCALE, "the picked slot swells past its size")
	for i in 40:
		hud.step_hotbar(0.05)
	check(absf(hud._hotbar_panels[pick].scale.x - hud.SLOT_PICKED_SCALE) < 0.01, "then settles a little bigger (%.3f)" % hud._hotbar_panels[pick].scale.x)
	check(absf(hud._hotbar_panels[was].scale.x - 1.0) < 0.01, "the old slot goes back to its size")
	main.select_hotbar(was)
	for i in 40:
		hud.step_hotbar(0.05)


## v2.23.2: the pickup feed: cards slide in and out, item gains get the
## item's icon and add up in one card, repeats count up, the newest is at the
## bottom, alerts are red, and there are never too many cards.
func _test_pickup_feed() -> void:
	var Feed = load("res://scripts/pickup_feed.gd")
	check(Feed.item_named("Scrap metal") == "scrap" and Feed.item_named("wood") == "wood" and Feed.item_named("Nonsense") == "", "gain lines find their item by name")
	check(Feed.kind_of("+2 Wood") == "gain" and Feed.kind_of("Stone wall was destroyed!") == "alert" and Feed.kind_of("Bought nails") == "info", "lines get a kind")
	var f = Feed.new()
	f.size = Vector2(300, 260)
	main.hud.add_child(f)
	f.set_process(false)
	f.push(["+2 Wood"])
	var c = f.get_child(0)
	check(c.item == "wood" and c.amount == 2 and c.text == "+2 Wood", "a gain card knows its item and amount")
	f.step(0.016)
	check(c.modulate.a < 0.5 and c.position.x > f.size.x - c.width + 20.0, "it starts faint and off to the right (%.0f)" % c.position.x)
	f.step(Feed.IN_TIME)
	check(c.modulate.a > 0.99 and absf(c.position.x - (f.size.x - c.width)) < 0.5, "and slides in to the right edge")
	var w0: float = c.width
	f.push(["+3 Wood"])
	check(f.get_child_count() == 1 and c.amount == 5 and c.label() == "+5 Wood", "the same gain adds to the card (%s)" % c.label())
	check(c.bump > 0.0 and c.width >= w0, "with a bump")
	f.step(0.1)
	check(c.scale.x > 1.0, "the bump grows the card a little (%.2f)" % c.scale.x)
	f.push(["Repaired wall", "Repaired wall", "Stone wall was destroyed!"])
	check(f.get_child_count() == 3, "repeated lines share a card (%d cards)" % f.get_child_count())
	var rep = f.get_child(1)
	check(rep.count == 2 and rep.kind == "info" and rep.item == "", "and count up (x%d)" % rep.count)
	check(f.get_child(2).kind == "alert", "a destroyed piece is an alert")
	for i in 30:
		f.step(0.05)
	check(f.get_child(2).position.y > f.get_child(0).position.y, "the newest card is at the bottom")
	f.push(["+1 Wood"])
	check(f.get_child(f.get_child_count() - 1) == c and c.amount == 6, "adding to an old card brings it to the bottom")
	for i in 30:
		f.step(0.05)
	check(c.position.y > rep.position.y, "and it glides down there")
	# They leave after a while (3 s since the last add).
	for i in 34:
		f.step(0.05)
	check(c.out > 0.0 and c.modulate.a < 1.0, "a card fades after its time (%.2f)" % c.out)
	for i in 20:
		f.step(0.05)
	check(f.get_child_count() == 0, "and is gone after fading")
	# Many lines: never more than MAX_CARDS staying.
	var many: Array = []
	for i in 20:
		many.append("Line %d" % i)
	f.push(many)
	check(f.get_child_count() <= Feed.MAX_CARDS * 2, "a flood of lines is cut short (%d)" % f.get_child_count())
	for i in 20:
		f.step(0.05)
	check(f.get_child_count() <= Feed.MAX_CARDS, "and settles to %d cards (%d)" % [Feed.MAX_CARDS, f.get_child_count()])
	check(f.get_child(f.get_child_count() - 1).text == "Line 19", "keeping the newest")
	f.queue_free()
	# The HUD uses it, and the banner pops in and settles.
	main.hud.show_pickup(["+1 Stone"])
	var last = main.hud.pickups.get_child(main.hud.pickups.get_child_count() - 1)
	check(last.item == "stone", "the HUD's pickups go to the feed")
	var Hud = load("res://scripts/hud.gd")
	check(Hud.banner_scale(0.0) > 1.15 and Hud.banner_scale(0.2) < 1.1 and Hud.banner_scale(0.6) == 1.0, "the banner comes in big and settles")


## v2.23.3: the interact prompt: keys drawn as caps, the card fades and rises
## in, glides between targets, keeps its words while it fades out, a counting
## line just updates, and a pressed key's cap goes down.
func _test_prompt_card() -> void:
	var Card = load("res://scripts/prompt_card.gd")
	var segs: Array = Card.parse_line("[E] Open gate   [R] Lock")
	check(segs.size() == 4 and segs[0].key and segs[0].s == "E" and not segs[1].key and segs[1].s == " Open gate   " and segs[2].s == "R", "a line splits into keys and words (%d parts)" % segs.size())
	var segs2: Array = Card.parse_line("[LMB] build  [Z/X] turn 15°  [Wheel/1-9] piece")
	check(segs2.filter(func(x): return x.key).map(func(x): return x.s) == ["LMB", "Z/X", "Wheel/1-9"], "long key names are keys too")
	check(Card.parse_line("Pick up bag (2 wood, [broken thing])").filter(func(x): return x.key).is_empty(), "brackets with spaces stay words")
	check(Card.shape_of("Well: 3 bottles, next in 12 s") == Card.shape_of("Well: 4 bottles, next in 9 s"), "a counting line keeps its shape")
	var c = Card.new()
	main.hud.add_child(c)
	c.set_process(false)
	c.set_base_y(34.0)
	c.step(0.016)
	check(c.modulate.a == 0.0, "no prompt, no card")
	c.set_text("[E] Search trunk")
	check(c.text == "[E] Search trunk", "the card keeps the prompt as text")
	c.step(0.03)
	check(c.modulate.a > 0.0 and c.modulate.a < 1.0 and c.offset_top > 34.5, "it fades in from a little lower (a %.2f, y %.1f)" % [c.modulate.a, c.offset_top])
	c.step(Card.IN_TIME)
	check(c.modulate.a == 1.0 and is_equal_approx(c.offset_top, 34.0) and c.scale.x == 1.0, "and settles under the crosshair")
	var one_line: Vector2 = c.content_size()
	c.set_text("Well: 3 bottles, the next in 12 s\n[E] Take water")
	check(c.swap > 0.0, "looking at something else fades the new words up")
	check(c.content_size().y > one_line.y + 20.0, "two lines make a taller card")
	var w0: float = c.box_w
	var want: float = c.content_size().x
	c.step(0.016)
	check(absf(c.box_w - w0) > 0.0 and absf(c.box_w - want) > 1.0, "the card glides to its new width (%.0f to %.0f)" % [c.box_w, want])
	for i in 20:
		c.step(0.016)
	check(is_equal_approx(c.box_w, want) and c.swap == 0.0, "and gets there")
	c.set_text("Well: 4 bottles, the next in 9 s\n[E] Take water")
	check(c.swap == 0.0, "a count going up just updates")
	c.press("E")
	check(c.is_pressed("E") and not c.is_pressed("R"), "pressing E pushes its cap down (and only a key on the card)")
	c.press("R")
	check(not c.is_pressed("R"), "a key that isn't on the card does nothing")
	c.step(Card.PRESS_TIME + 0.01)
	check(not c.is_pressed("E"), "and the cap comes back up")
	c.set_text("")
	check(c.text == "", "looking away clears the prompt at once")
	c.step(0.05)
	check(c.modulate.a > 0.0 and c._drawn != "", "but the card fades out with its old words")
	c.step(Card.IN_TIME)
	check(c.modulate.a == 0.0 and c._drawn == "", "and is gone")
	var long := "[E] " + "very long words ".repeat(120)
	c.set_text(long)
	check(c.content_size().x <= Card.MAX_WIDTH + Card.PAD_X * 2.0 + 1.0, "an over-long line is cut to fit (%.0f px)" % c.content_size().x)
	c.queue_free()
	# The HUD's prompt is one.
	main.hud.set_prompt("[E] Open storage chest")
	check(main.hud.prompt.text == "[E] Open storage chest" and main.hud.prompt.get_script() == Card, "the HUD prompt is a card")
	main.hud.set_prompt("")


## v2.23.7: the map fades and pops in, fades out, glides between zooms and
## focus, and has a legend card with drawn symbols and key caps.
func _test_map_motion() -> void:
	var MapUI = load("res://scripts/map_ui.gd")
	var ui = main.map_ui
	var was_open: bool = ui.is_open()
	if ui.is_open():
		ui.toggle()
	ui.settle()
	ui.set_process(false)
	ui.zoom = 1.0
	ui.focus = -1
	check(not ui.is_open() and not ui.is_shown(), "the map starts closed")
	ui.toggle()
	check(ui.is_open() and ui.is_shown() and ui._root.modulate.a == 0.0 and is_equal_approx(ui._canvas.scale.x, MapUI.POP_FROM), "it opens clear and a little small")
	var top := 0.0
	var faded_up := true
	var last_a := 0.0
	for i in 25:
		ui.step(0.016)
		top = maxf(top, ui._canvas.scale.x)
		faded_up = faded_up and ui._root.modulate.a >= last_a
		last_a = ui._root.modulate.a
	check(faded_up and ui._root.modulate.a == 1.0, "it fades up to full")
	check(top > 1.0 and top < 1.03 and is_equal_approx(ui._canvas.scale.x, 1.0), "it grows past full size a touch and settles (%.3f)" % top)
	# The zoom glides: the marks are worked out at the new zoom at once, drawn at the old one.
	var p := Vector3(30, 0, -20)
	var s1: float = ui.map_scale()
	var before: Vector2 = ui.view_transform() * ui.to_map(p)
	ui.zoom_step(1)
	check(ui.zoom == 2.0 and is_equal_approx(ui.map_scale(), s1 * 2.0) and ui.gliding(), "a zoom step sets the new zoom and starts a glide")
	var now: Vector2 = ui.view_transform() * ui.to_map(p)
	check(now.distance_to(before) < 0.01, "nothing jumps when the zoom changes")
	ui.step(0.05)
	check(ui.shown_zoom > 1.0 and ui.shown_zoom < 2.0, "a moment later it is part way (x%.2f)" % ui.shown_zoom)
	for i in 60:
		ui.step(0.016)
	check(ui.shown_zoom == 2.0 and not ui.gliding() and ui.view_transform().is_equal_approx(Transform2D.IDENTITY), "then it settles on x2 and draws as it is")
	# The focus glides too.
	ui.shown_centre = Vector3(40, 0, 10)
	check((ui.view_transform() * ui.to_map(Vector3(40, 0, 10))).distance_to(ui._canvas.size * 0.5) < 0.01, "while the focus glides, the old centre stays in the middle")
	for i in 60:
		ui.step(0.016)
	check(ui.shown_centre == ui.centre(), "and it glides home to the base")
	ui.zoom = 1.0
	ui.settle()
	# The legend and the keys.
	var rows: Array = ui.legend_rows()
	var kinds: Array = rows.map(func(r): return r[0])
	check(kinds.has("wreck") and kinds.has("you") and kinds.has("stuck") and kinds.has("zone"), "the legend has a symbol row for wrecks, you, stuck pieces and the build zone (%d rows)" % rows.size())
	check(ui.ignored.is_empty() == not kinds.has("ignored"), "the skipped row only while something is skipped")
	var keys: String = ui.key_line()
	check(keys.begins_with("[Wheel] zoom") and keys.ends_with("[M] close") and keys.contains("[O]") == not ui.outposts().is_empty(), "the keys: " + keys)
	var font: Font = ThemeDB.fallback_font
	var long_keys: Array = load("res://scripts/key_caps.gd").chips("[Wheel] zoom  [O] outposts  [K] guide to spare  [J] base status  [M] close")
	var lay: Dictionary = load("res://scripts/key_caps.gd").layout(font, long_keys, MapUI.CARD_W - MapUI.CARD_PAD * 2.0, MapUI.KEY_SIZES)
	var h: float = MapUI.legend_height(rows.size() + (0 if kinds.has("ignored") else 1), lay.rows.size())
	check(MapUI.CARD_TOP + h <= 700.0, "the legend card with every row and key fits a 720 px high screen (ends at %d)" % int(MapUI.CARD_TOP + h))
	check(MapUI.count_of("   Shade  3 / 20") == [3, 20] and MapUI.count_of("Livable base: 23 / 100") == [23, 100], "counts are read for the little bars")
	check(MapUI.count_of("Green: 0.30% of the desert").is_empty() and MapUI.count_of("odd 0 / 0").is_empty(), "lines with no count get no bar")
	# Closing fades out and then hides.
	ui.toggle()
	check(not ui.is_open() and ui.is_shown(), "closing: it is closed at once but still fading")
	ui.step(0.07)
	check(ui._root.modulate.a > 0.0 and ui._root.modulate.a < 1.0 and ui._canvas.scale.x < 1.0, "part way out, a little smaller")
	ui.toggle()
	check(ui.is_open() and ui._root.modulate.a > 0.0, "opened again while fading out, it comes back from where it was")
	ui.toggle()
	for i in 20:
		ui.step(0.016)
	check(not ui.is_shown() and ui._root.modulate.a == 0.0, "then it is gone")
	ui.toggle()
	ui.settle()
	check(ui._root.modulate.a == 1.0 and ui._canvas.scale.x == 1.0, "settle() shows it in place at once")
	ui.toggle()
	ui.settle()
	check(not ui.is_shown(), "and closes it at once")
	if was_open:  # leave it as the tests before found it
		ui.toggle()
		ui.settle()
	ui.set_process(true)


## v2.23.8: the base status page (J) as a card: it fades in and pops like the
## map, its lines come in from the top in turn, a line that changes state
## glows, the pills count the states, the keys follow what you can do, the
## card fits the screen, and closing fades it out.
func _test_status_motion() -> void:
	var UI = load("res://scripts/base_status_ui.gd")
	var BS = load("res://scripts/base_status.gd")
	var ui = main.base_status_ui
	var map_was: bool = main.map_ui.is_open()
	if main.map_ui.is_open():
		main.map_ui.toggle()
	main.map_ui.settle()
	if ui.is_open():
		ui.toggle()
	ui.settle()
	ui.set_process(false)
	var size_was: Vector2 = ui._canvas.size
	ui._canvas.size = Vector2(1280, 720)  # the headless window is tiny; lay out as on the owner's screen
	check(not ui.is_open() and not ui.is_shown(), "the page starts closed")
	ui.toggle()
	check(ui.is_open() and ui.is_shown() and ui._root.modulate.a == 0.0 and is_equal_approx(ui._canvas.scale.x, UI.POP_FROM), "it opens clear and a little small")
	# Stand-in lines: one stuck, one idle, one working, one skipped.
	var fake := [
		{"key": "a", "type": "turret", "name": "Auto-turret", "where": "20 m south", "state": BS.STUCK, "text": "no rounds", "outpost": -1},
		{"key": "b", "type": "furnace", "name": "Furnace", "where": "8 m east", "state": BS.IDLE, "text": "nothing loaded", "outpost": -1},
		{"key": "c", "type": "generator", "name": "Fuel generator", "where": "5 m west", "state": BS.RUNNING, "text": "running", "outpost": -1},
		{"key": "d", "type": "sawmill", "name": "Sawmill", "where": "9 m north", "state": BS.STUCK, "text": "no power", "outpost": -1, "ignored": true},
	]
	ui.list = fake
	ui.rows = BS.page_rows(fake)
	ui._last_state.clear()
	ui.flash.clear()
	ui.mark_changes(fake)
	check(ui.flash.is_empty(), "the first look at the lines makes nothing glow")
	ui.step(0.05)
	check(ui.row_alpha(0) > ui.row_alpha(3) and ui.row_alpha(3) < 1.0, "the lines come in from the top one after another (%.2f, %.2f)" % [ui.row_alpha(0), ui.row_alpha(3)])
	var top := 0.0
	var faded_up := true
	var last_a: float = ui._root.modulate.a
	for i in 30:
		ui.step(1.0 / 60.0)
		top = maxf(top, ui._canvas.scale.x)
		faded_up = faded_up and ui._root.modulate.a >= last_a
		last_a = ui._root.modulate.a
	check(faded_up and ui._root.modulate.a == 1.0, "it fades up to full")
	check(top > 1.0 and top < 1.03 and is_equal_approx(ui._canvas.scale.x, 1.0), "it grows past full size a touch and settles (%.3f)" % top)
	check(ui.row_alpha(0) == 1.0 and ui.row_alpha(3) == 1.0 and ui.row_alpha(200) == 1.0, "then every line is in, and even a long page doesn't keep the last ones waiting")
	# Counts for the pills.
	var n: Dictionary = UI.counts(fake)
	check(n[BS.STUCK] == 1 and n[BS.IDLE] == 1 and n[BS.RUNNING] == 1 and n["ignored"] == 1, "the pills count stuck, idle, working and skipped apart")
	# A line that changes state glows, then the glow fades and goes.
	var changed: Array = fake.duplicate(true)
	changed[0].state = BS.RUNNING
	changed[1].state = BS.IDLE
	ui.mark_changes(changed)
	check(ui.flash.has("a") and not ui.flash.has("b") and not ui.flash.has("c"), "the turret that started working glows, the others don't")
	var unskip: Array = changed.duplicate(true)
	unskip[3].ignored = false
	ui.mark_changes(unskip)
	check(ui.flash.has("d"), "a skipped line that is no longer skipped glows too")
	ui.step(UI.FLASH_TIME * 0.5)
	check(ui.flash.has("a") and float(ui.flash.a) < UI.FLASH_TIME * 0.6, "the glow fades")
	ui.step(UI.FLASH_TIME)
	check(ui.flash.is_empty(), "and goes")
	# Keys follow what you can do.
	ui.list = fake
	var keys: String = ui.key_line()
	check(keys.contains("[L]") and keys.contains("[K]") and keys.contains("[J] close") and keys.contains("[N] clear 1 ignore mark"), "the keys: " + keys)
	check(ui.legend().size() == 4, "a skipped line adds its mark to the legend")
	ui.list = changed.slice(0, 3)
	check(not ui.key_line().contains("[N]") and ui.legend().size() == 3, "nothing skipped: no N key and no skipped mark")
	ui.press("L")
	check(ui.is_pressed("L") and not ui.is_pressed("K"), "L pushes its own cap down")
	ui.step(UI.PRESS_TIME + 0.01)
	check(not ui.is_pressed("L"), "and it comes back up")
	# The card fits the screen, also with a long page and a two-line note.
	var long: Array = []
	for i in 40:
		long.append({"key": "k%d" % i, "type": "turret", "name": "Auto-turret", "where": "%d m south" % i, "state": BS.STUCK, "text": "no rounds", "outpost": -1})
	ui.list = long
	ui.rows = BS.page_rows(long)
	ui._say("Loaded 30 rounds into 1 turret at the base. Poured 2 fuel cans into 1 generator at the base; out of fuel cans, 1 generator is still under 3 cans. " + "x".repeat(40))
	var card: Rect2 = ui.card_rect()
	var fit: int = ui.rows_that_fit()
	check(fit >= 5 and fit < long.size(), "a long page shows what fits (%d of %d)" % [fit, long.size()])
	check(card.position.y >= UI.CARD_TOP - 0.01 and card.end.y <= ui._canvas.size.y - UI.CARD_BOTTOM + 0.01 and card.size.x > 600.0 and card.position.x >= 0.0 and card.end.x <= ui._canvas.size.x, "the card stays on screen (%s in %s)" % [card, ui._canvas.size])
	var need: float = UI.PAD + UI.HEAD_H + ui.note_lines().size() * UI.NOTE_ROW + 8.0 + (ui.visible_rows(fit) + 1) * UI.ROW + 6.0 + ui.footer_h()
	check(need <= card.size.y + 0.01, "the lines shown, the 'more' line, the note and the keys fit inside it (%d <= %d)" % [int(need), int(card.size.y)])
	ui.list = fake.slice(0, 2)
	ui.rows = BS.page_rows(ui.list)
	ui._say("")
	check(ui.card_rect().size.y < card.size.y - 300.0, "a short page makes a short card (%d)" % int(ui.card_rect().size.y))
	# One sentence too long for the card wraps at its words, losing none.
	ui._say("Loaded 30 rounds into 1 turret at outpost 1; out of 9mm, 1 turret is still under 40 rounds (2 turrets are over 60 m away, walk closer to load them as well)")
	var wl: Array = ui.note_lines()
	var font := ThemeDB.fallback_font
	var room: float = ui.inner_w() - 24.0
	check(wl.size() >= 2 and " ".join(wl) == ui.note and wl.all(func(l): return font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x <= room), "a long sentence wraps at its words into %d lines that fit" % wl.size())
	# The note slides in when said.
	ui._say("Every turret in reach is full")
	check(ui.note_age == 0.0, "a new note starts its slide")
	ui.step(0.1)
	check(ui.note_age > 0.0, "and moves on")
	ui._say("")
	# Closing fades it out; opening again comes back from where it was.
	ui.toggle()
	check(not ui.is_open() and ui.is_shown(), "closing: it is closed at once but still fading")
	ui.step(UI.CLOSE_TIME * 0.5)
	check(ui._root.modulate.a > 0.0 and ui._root.modulate.a < 1.0 and ui._canvas.scale.x < 1.0, "part way out, a little smaller")
	ui.toggle()
	check(ui.is_open() and ui._root.modulate.a > 0.0 and ui.flash.is_empty(), "opened again while fading out, it comes back from where it was, with no old glows")
	ui.toggle()
	for i in 20:
		ui.step(1.0 / 60.0)
	check(not ui.is_shown() and ui._root.modulate.a == 0.0, "then it is gone")
	ui.toggle()
	ui.settle()
	check(ui._root.modulate.a == 1.0 and ui._canvas.scale.x == 1.0 and ui.row_alpha(10) == 1.0, "settle() shows it in place at once")
	ui.toggle()
	ui.settle()
	check(not ui.is_shown(), "and closes it at once")
	ui._canvas.size = size_was
	ui.set_process(true)
	if map_was:  # leave the map as the tests before found it
		main.map_ui.toggle()
		main.map_ui.settle()


## v2.23.6: key help as key caps: the shared splitting into chips, the build
## card (short costs in red, the reason shaking, keys wrapping, caps pushed,
## fading in and out, a new piece popping its title) and the controls strip.
func _test_build_card() -> void:
	var Caps = load("res://scripts/key_caps.gd")
	var BuildCard = load("res://scripts/build_card.gd")
	var Strip = load("res://scripts/key_strip.gd")
	var ch: Array = Caps.chips("Hi  [LMB] build (drag: a line)  [Z/X] turn 15°  [T] manual")
	check(ch.size() == 4 and ch[0].key == "" and ch[0].s == "Hi" and ch[1].key == "LMB" and ch[1].s == "build (drag: a line)" and ch[2].key == "Z/X" and ch[3].s == "manual",
		"key help splits into chips of a key and its words (%d)" % ch.size())
	check(Caps.cap_has("Z/X", "z") and Caps.cap_has("R/Z/X", "X") and Caps.cap_has("R", "r") and not Caps.cap_has("Wheel/1-9", "W"), "a key press finds its caps")
	var font: Font = main.hud.build_card.get_theme_default_font()
	var lay: Dictionary = Caps.layout(font, ch, 260.0, BuildCard.SIZES)
	var fits := true
	for w in lay.widths:
		fits = fits and (w <= 260.0 or lay.rows[lay.widths.find(w)].size() == 1)
	check(lay.rows.size() >= 2 and fits, "chips wrap into rows that fit (%d rows)" % lay.rows.size())
	check(Caps.layout(font, ch, 5000.0, BuildCard.SIZES).rows.size() == 1, "and stay on one row when there's room")
	# Costs you're short of.
	var parts: Array = BuildCard.title_parts("BUILD: Wooden wall   3 wood (20), 3 nails (1)   facing 0°")
	var short: Array = parts.filter(func(x): return x.short).map(func(x): return x.s)
	check(short == ["3 nails (1)"], "a cost your pockets can't pay is marked (%s)" % str(short))
	var joined := ""
	for p in parts:
		joined += p.s
	check(joined == "BUILD: Wooden wall   3 wood (20), 3 nails (1)   facing 0°", "and the title reads the same")
	# The card.
	var c = BuildCard.new()
	main.hud.add_child(c)
	c.set_process(false)
	c.base_y = -116.0
	c.step(0.016)
	check(c.modulate.a == 0.0, "no build mode, no card")
	var status := "BUILD: Wooden wall   3 wood (20), 3 nails (20)   facing 0°\n[LMB] build  [R] turn 90°  [Z/X] turn 90°  [Wheel/1-9] piece  [T] building manual  [G] move  [RMB] undo"
	c.set_status(status)
	check(c.title_text().begins_with("BUILD: Wooden wall") and c.info.is_empty() and c.keys.size() == 7, "the card splits title and keys (%d keys)" % c.keys.size())
	c.step(0.05)
	check(c.modulate.a > 0.0 and c.modulate.a < 1.0 and c.offset_top > -116.0, "it fades in from a little lower (a %.2f, y %.1f)" % [c.modulate.a, c.offset_top])
	c.step(BuildCard.IN_TIME)
	check(c.modulate.a == 1.0 and is_equal_approx(c.offset_top, -116.0) and c.scale.x == 1.0, "and settles above the hotbar")
	var h0: float = c.box.y
	c.set_status(status.replace("facing 0°", "facing 0°\nSomething is in the way"), "Something is in the way")
	check(c.info == ["Something is in the way"] and c.shake > 0.0 and c.swap == 0.0, "the reason shows up with a shake, same piece no title fade")
	c.step(0.05)
	check(absf(c.shake_offset()) > 0.0 and c.box.y > h0 and c.box.y < c.content_size().y, "it shakes, and the card grows towards its new height (%.0f -> %.0f)" % [h0, c.box.y])
	for i in 30:
		c.step(0.016)
	check(c.shake_offset() == 0.0 and is_equal_approx(c.box.y, c.content_size().y), "then settles")
	c.set_status(status.replace("facing 0°", "facing 90°"))
	check(c.swap == 0.0 and c.info.is_empty(), "turning the piece is not a new piece")
	c.set_status(status.replace("Wooden wall", "Wooden floor"))
	check(c.swap > 0.0, "a new piece fades its title up")
	c.step(BuildCard.SWAP_TIME * 0.4)
	check(c.title_pop() > 1.0, "with a small pop (%.3f)" % c.title_pop())
	c.step(BuildCard.SWAP_TIME)
	check(c.title_pop() == 1.0, "that settles")
	c.press("z")
	check(c.is_pressed("Z/X") and not c.is_pressed("R"), "Z pushes the Z/X cap down, and only that")
	c.step(BuildCard.PRESS_TIME + 0.01)
	check(not c.is_pressed("Z/X"), "and it comes back up")
	c.max_width = 300.0
	c._use(c.text)
	c.max_width = 300.0
	c._rows = Caps.layout(font, c.keys, 300.0, BuildCard.SIZES)
	check(c.key_rows() >= 3, "on a narrow screen the keys wrap (%d rows)" % c.key_rows())
	c.set_status("")
	c.step(0.05)
	check(c.modulate.a > 0.0 and c._drawn != "", "closing build mode fades the card out with its words")
	c.step(BuildCard.IN_TIME)
	check(c.modulate.a == 0.0 and c._drawn == "", "and it's gone")
	c.queue_free()
	# The HUD uses it, keeping it clear of the sides.
	main.hud.set_build(status, "")
	check(main.hud.build_card.text == status and main.hud.build_card.get_script() == BuildCard, "the HUD's build line is the card")
	check(main.hud.build_card.max_width <= main.hud.get_viewport().get_visible_rect().size.x - BuildCard.SIDE_ROOM * 2.0 + 0.5 or main.hud.build_card.max_width == BuildCard.MIN_WIDTH, "and fits between the need bars and the feed")
	main.hud.set_build("")
	# The controls strip.
	var s = Strip.new()
	main.hud.add_child(s)
	s.set_process(false)
	s.show_keys(main.hud.HELP_KEYS, 5.0)
	s.width = 600.0
	s.relayout()
	check(s.chips.size() == 16 and s.row_count() >= 2, "the controls help wraps on a narrow screen (%d rows)" % s.row_count())
	var widest := 0.0
	for w in s._rows.widths:
		widest = maxf(widest, w)
	check(widest <= 600.0, "every row fits (%.0f px)" % widest)
	s.step(0.05)
	check(s.chip_alpha(0) > 0.0 and s.chip_alpha(15) == 0.0, "the chips come in one after another")
	s.step(1.0)
	check(s.chip_alpha(15) == 1.0, "until all are in")
	s.step(3.5)
	check(s.chip_alpha(0) < 0.5 and s.visible, "it fades at the end of its time")
	s.step(1.0)
	s.step(0.01)
	check(not s.visible, "and goes")
	s.queue_free()
	check(main.hud.help.get_script() == Strip, "the HUD's controls help is the strip")


## v2.23: item categories, resources kept off the hotbar, the inventory
## pages and icons, developer mode and the furnace loading from your pockets.
func _test_inventory_pages() -> void:
	var Inventory = load("res://scripts/inventory.gd")
	var Items = load("res://scripts/items.gd")
	var Survival = load("res://scripts/survival.gd")
	var ItemIcon = load("res://scripts/item_icon.gd")
	var Furnace = load("res://scripts/furnace.gd")
	var DevMode = load("res://scripts/dev_mode.gd")
	check(Items.category("rifle") == "weapon" and Items.category("shovel") == "tool" and Items.category("shells") == "ammo"
		and Items.category("seed_melon") == "supply" and Items.category("wood") == "resource", "items have categories")
	var edible := true
	for id in Survival.CONSUMABLES:
		edible = edible and Items.hotbar_ok(id)
	check(edible, "everything you can eat or drink may go on the hotbar")
	check(not Items.hotbar_ok("wood") and not Items.hotbar_ok("ammo_9mm") and not Items.hotbar_ok("kit_sawmill") and Items.hotbar_ok("stone") and Items.hotbar_ok("molotov"),
		"resources and ammo stay off the hotbar, a stone may go on it to throw")
	var cats := {}
	var shapes := {}
	for id in Items.ITEMS:
		cats[Items.category(id)] = true
		shapes[ItemIcon.shape_of(id)] = true
	check(cats.size() == 5 and not shapes.has("box"), "every item has a category and its own kind of picture (%d shapes)" % shapes.size())
	# The pockets' hotbar.
	var inv = Inventory.new()
	inv.pockets = true
	inv.add("wood", 5)
	inv.add("hammer", 1)
	check(inv.slots[Inventory.HOTBAR].get("item", "") == "wood" and inv.slots[0].get("item", "") == "hammer", "picked-up wood goes past the hotbar, a hammer onto it")
	check(not inv.move(Inventory.HOTBAR, 1) and inv.slots[1].is_empty(), "wood can't be moved onto the hotbar")
	check(not inv.move(0, Inventory.HOTBAR) and inv.slots[0].item == "hammer", "nor swapped onto it with a hammer")
	inv.add("stone", 3)
	check(inv.move(inv.slots.find(inv.slots.filter(func(x): return not x.is_empty() and x.item == "stone")[0]), 2) and inv.slots[2].item == "stone", "a stone can be put on the hotbar")
	var chest = Inventory.new(10)
	chest.add("wood", 4)
	check(chest.slots[0].item == "wood", "chests have no hotbar")
	check(not chest.move_to(0, inv, 3) and chest.count_of("wood") == 4, "wood from a chest can't land on your hotbar")
	check(chest.move_to(0, inv, 12) and inv.count_of("wood") == 9, "but in your pockets it can")
	# A full hotbar of resources from an old save is moved into the pockets.
	var old := {"slots": [{"item": "wood", "count": 5}, {"item": "pistol", "count": 1}, {"item": "scrap", "count": 3}], "selected": 1}
	inv.load_data(old)
	check(inv.slots[1].item == "pistol" and inv.slots[0].is_empty() and inv.slots[2].is_empty() and inv.count_of("wood") == 5 and inv.count_of("scrap") == 3,
		"loading an old save moves resources off the hotbar and keeps them")
	var crowded := {"slots": []}
	for i in Inventory.SIZE:
		crowded.slots.append({"item": "wood" if i < 2 else ("water" if i == 29 else "nails"), "count": 1})
	inv.load_data(crowded)
	check(inv.slots[0].item == "water" and inv.slots[29].item == "wood" and inv.slots[1].item == "wood", "with no room left it swaps with a supply, or leaves it")
	# Sorting.
	inv.load_data({"slots": [{}, {}, {}, {}, {}, {}, {}, {}, {}, {"item": "wood", "count": 3}, {"item": "pistol", "count": 1}, {}, {"item": "wood", "count": 4}, {"item": "water", "count": 2}]})
	inv.sort_pockets()
	check(inv.slots[9].item == "pistol" and inv.slots[10].item == "water" and inv.slots[11].item == "wood" and inv.slots[11].count == 7 and inv.slots[12].is_empty(),
		"Sort merges stacks and puts weapons, then supplies, then resources")
	# The screen's pages.
	var ui = main.inventory_ui
	var real = main.inventory
	real.load_data({})
	real.add_all({"pistol": 1, "ammo_9mm": 20, "wood": 10, "canned_food": 2})
	real.move(real.slots.find(real.slots.filter(func(x): return not x.is_empty() and x.item == "pistol")[0]), Inventory.HOTBAR + 3)
	real.move(real.slots.find(real.slots.filter(func(x): return not x.is_empty() and x.item == "canned_food")[0]), Inventory.HOTBAR + 5)
	ui.open("resources")
	var shows := func(id: String) -> bool:
		for bi in ui._buttons.size():
			if bi >= Inventory.HOTBAR and ui._buttons[bi].visible and ui._view[bi] >= 0 and real.slots[ui._view[bi]].get("item", "") == id:
				return true
		return false
	check(ui.page == "resources" and shows.call("wood") and not shows.call("ammo_9mm") and not shows.call("pistol"), "the resources page shows only resources")
	ui.show_page("gear")
	check(shows.call("ammo_9mm") and shows.call("pistol") and not shows.call("wood") and not shows.call("canned_food"), "weapons & tools shows the guns and ammo")
	check(ui._buttons[Inventory.HOTBAR].visible and real.slots[ui._view[Inventory.HOTBAR]].get("item", "") in ["pistol", "ammo_9mm"], "the page's stacks come first in the grid")
	ui.show_page("supplies")
	check(shows.call("canned_food") and not shows.call("wood"), "supplies shows the food")
	check(ui._icon(ui._buttons[0]).stack == real.slots[0] and ui._icon(ui._buttons[0]).key == "1", "the hotbar row has icons and keys")
	var wood_slot: int = real.slots.find(real.slots.filter(func(x): return not x.is_empty() and x.item == "wood")[0])
	ui.show_page("all")
	ui.click(wood_slot)
	ui.click(4)
	check(real.slots[4].is_empty() and ui._msg.visible and ui._msg.text.contains("hotbar"), "putting wood on the hotbar is refused with a note: " + ui._msg.text)
	ui.close()
	ui.open()
	check(not ui._msg.visible, "the note is gone when the screen opens again")
	ui.close()
	var ev := InputEventAction.new()
	ev.action = "resources"
	ev.pressed = true
	ui._unhandled_input(ev)
	check(ui.is_open() and ui.page == "resources", "I opens the resources page")
	ev.action = "inventory"
	ui._unhandled_input(ev)
	check(ui.is_open() and ui.page == "gear", "Tab switches to weapons & tools")
	ui._unhandled_input(ev)
	check(not ui.is_open(), "and Tab again closes it")
	check(ItemIcon.fit_text(ui._weight.get_theme_default_font(), "Double-barrel shotgun", 60.0, 10).ends_with("…"), "long names are cut short on the slot")
	real.load_data({})
	# Developer mode.
	check(game.DIFFICULTIES.has("developer") and not game.is_developer(), "a developer difficulty (this game is normal)")
	var dev = Inventory.new()
	dev.pockets = true
	var left: Dictionary = DevMode.start_kit(dev)
	var all_gear := true
	for id in Items.WEAPONS + Items.TOOLS:
		all_gear = all_gear and dev.count_of(id) > 0
	check(left.is_empty() and all_gear and dev.count_of("wood") >= 40 and dev.count_of("ammo_762") > 0, "the developer start kit has every weapon and tool, ammo and resources")
	check(dev.bag == 2 and not dev.overloaded() and dev.max_weight() > 500.0, "with the frame backpack and no weight limit to speak of")
	var hot_ok := true
	for i in Inventory.HOTBAR:
		hot_ok = hot_ok and (dev.slots[i].is_empty() or Items.hotbar_ok(dev.slots[i].item))
	check(hot_ok, "and only gear on its hotbar")
	# The furnace loads from your pockets.
	var rec := {}
	Furnace.init_rec(rec)
	var pk = Inventory.new()
	pk.add_all({"scrap": 6, "log": 2})
	check(Furnace.pick(rec, pk, "") == "log", "a cold furnace with ore in your pockets takes a log first")
	rec.heat = 100.0
	check(Furnace.pick(rec, pk, "") == "scrap", "then the scrap")
	check(Furnace.pick(rec, pk, "sand") == "sand", "what you hold still goes first")
	check(Furnace.pick(rec, Inventory.new(), "") == "", "with nothing to load it picks nothing")


## Stacking, weight limit, moving, dropping and picking up bags, old saves.
func _test_inventory() -> void:
	var Inventory = load("res://scripts/inventory.gd")
	var inv = Inventory.new()
	check(inv.add("nails", 70) == 0 and inv.slots[0].count == 50 and inv.slots[1].count == 20, "stacks split at the stack size")
	inv.add("nails", 10)
	check(inv.slots[1].count == 30, "new items top up existing stacks")
	inv.add("wood", 3)
	inv.move(2, 0)
	check(inv.slots[0].item == "wood" and inv.slots[2].item == "nails", "moving onto another item swaps")
	inv.move(1, 2)
	check(inv.slots[2].count == 50 and inv.slots[1].count == 30, "moving onto the same item merges up to a full stack")
	check(inv.remove("nails", 85) == 80 and inv.count_of("nails") == 0, "remove takes what there is")
	check(not inv.overloaded(), "light load is fine")
	inv.add("scrap", 40)
	check(inv.overloaded(), "60 kg of scrap is too heavy")
	var full = Inventory.new()
	for i in Inventory.SIZE:
		full.add("water", 10)
	check(full.add("water", 3) == 3, "a full inventory reports what didn't fit")
	# Overloaded player can't sprint.
	var player = main.player
	var real = main.inventory
	real.add("scrap", 40)
	check(player.overloaded, "player knows they are overloaded")
	real.remove("scrap", 40)
	check(not player.overloaded, "dropping weight allows sprint again")
	# Drop a stack and pick the bag back up.
	real.load_data({})
	real.add("cloth", 4)
	main.drop_slot(Inventory.HOTBAR)  # v2.23: resources go past the hotbar
	check(real.count_of("cloth") == 0 and main.loot.drops.size() == 1, "dropping a stack leaves a bag")
	var bag_id: String = main.loot.drops.keys()[0]
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	main.interact(bag_id)
	check(real.count_of("cloth") == 4 and main.loot.drops.is_empty(), "picking the bag up empties it")
	main.apply_save_data(data)
	check(main.loot.drops.size() == 1 and real.count_of("cloth") == 0, "dropped bags are saved")
	main.interact(main.loot.drops.keys()[0])
	# A v0.4 save (plain item counts) still loads.
	data.erase("inventory")
	data.loot["inventory"] = {"wood": 7}
	main.apply_save_data(data)
	check(real.count_of("wood") == 7, "v0.4 saves keep their items")
	real.load_data({})
	main.loot.load_data({})
	_test_survival()


## Hunger, thirst, heat, shade, eating, damage, death and respawn.
func _test_survival() -> void:
	var Survival = load("res://scripts/survival.gd")
	var a = Survival.new()
	var b = Survival.new()
	a.tick(60.0, 13.0, false, false)
	b.tick(60.0, 13.0, false, true)
	check(a.water < b.water and a.hot and not b.hot, "midday sun drains water faster than shade (%.1f vs %.1f)" % [a.water, b.water])
	var c = Survival.new()
	c.tick(60.0, 9.0, true, false)
	check(c.food < b.food, "sprinting makes you hungrier")
	a.water = 0.0
	a.tick(10.0, 9.0, false, false)
	check(a.health < Survival.MAX, "no water hurts")
	a.consume("water")
	check(a.water >= 40.0, "drinking restores water")
	a.fall(20.0)
	check(a.health < 20.0, "a long fall hurts a lot (%.0f)" % a.health)
	a.free(); b.free(); c.free()
	# Eat from the hotbar.
	var inv = main.inventory
	inv.load_data({})
	inv.add("canned_food", 2)
	inv.selected = 0
	main.survival.food = 30.0
	main.use_selected()
	check(main.survival.food > 60.0 and inv.count_of("canned_food") == 1, "eating from the hotbar uses one can")
	inv.add("scrap", 1)
	inv.selected = 1
	main.use_selected()
	check(inv.count_of("scrap") == 1, "scrap can't be eaten")
	# Shade: under a wreck at noon vs open sand.
	main.day_night.restore(1, 13.0)
	main.player.position = Vector3(0, main.terrain.surface_height(0, 20), 20)
	check(not main._check_shade(), "open sand at noon is in the sun")
	# Die and respawn with items.
	main.survival.damage(500.0)
	check(main.survival.dead and main.death_screen.is_open() and paused, "dying shows the death screen")
	main.respawn()
	check(not paused and main.survival.health == Survival.MAX, "respawn restores health")
	check(main.player.position.distance_to(main.player.spawn_point) < 0.1, "respawn at the base")
	check(inv.count_of("scrap") == 1, "items kept after death")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	main.survival.water = 10.0
	saved.survival.water = 42.0
	main.apply_save_data(saved)
	check(absf(main.survival.water - 42.0) < 0.01, "needs are saved")
	inv.load_data({})
	_test_map_and_refill()


## Discovery, morning refill, supply crates and the map screen.
func _test_map_and_refill() -> void:
	var loot = main.loot
	var place: Dictionary = main.places[0]
	main.player.position = place.pos + Vector3(5, 1, 0)
	main._discover_nearby()
	check(main.discovered.has(place.key), "walking near a wreck discovers it")
	check(main.place_has_loot(place), "an unsearched wreck has loot")
	for id in loot.containers.keys():
		if id.begins_with(place.key + "_"):
			main.interact(id)
	check(not main.place_has_loot(place), "searched wreck is empty")
	var searched := 0
	for id in loot.containers:
		if loot.containers[id].opened:
			searched += 1
	check(loot.refill(2, 99) == searched and main.place_has_loot(place), "refill restocks searched spots")
	var first_id: String = place.key + "_trunk"
	loot.open(first_id)
	loot.refill(3, 99)
	check(not loot.open(first_id).is_empty(), "a refilled container can be searched again")
	# Supply crate: spawn, search, save, removed next morning.
	loot.spawn_supply("supply_test", Vector3(10, main.terrain.surface_height(10, 30), 30))
	check(loot.containers.has("supply_test") and loot.prompt("supply_test") == "[E] Search supply crate", "supply crate spawned")
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	main.interact("supply_test")
	check(main.inventory.count_of("nails") >= 8, "supply crates have better loot")
	main.discovered = {}
	main.apply_save_data(data)
	check(loot.supplies.has("supply_test") and not loot.is_opened("supply_test"), "supply crates are saved")
	check(main.discovered.has(place.key), "discovered places are saved")
	loot.open("supply_test")
	loot.remove_empty_supplies()
	check(not loot.supplies.has("supply_test") and not loot.containers.has("supply_test"), "empty supply crates go away in the morning")
	main._on_morning(5)
	main.map_ui.toggle()
	check(main.map_ui.is_open(), "map opens")
	main.inventory.load_data({})
	_test_starter_crates()
	main.inventory.load_data({})
	_test_backpacks()
	main.inventory.load_data({})
	_test_building()


## v2.10.1: the three brown crates by the flag are a one-time starter kit.
func _test_starter_crates() -> void:
	var loot = main.loot
	var id: String = main.props.STARTER_ID
	check(loot.containers.has(id) and loot.containers[id].kind == "starter", "the crates by the flag are a container")
	loot.containers[id].opened = false
	# Stand 2 m in front of the stack (south side) and look at it.
	var stack: Node3D = main.props.get_node("StarterCrates")
	var player = main.player
	var target := stack.global_position + Vector3(0, 0.8, 0)
	player.position = target + Vector3(0, 0, 2.0) - Vector3(0, player.EYE_HEIGHT, 0)
	player.rotation.y = 0.0
	player.head.rotation.x = 0.0
	player.head.position.y = player.EYE_HEIGHT
	var seen: String = player.interact_target()
	check(seen == id, "crosshair finds the starter crates (%s)" % seen)
	check(loot.prompt(id).begins_with("[E] Search the starter crates"), "prompt: " + loot.prompt(id))
	var lid: Node3D = loot.containers[id].lid
	var lid_at: Vector3 = lid.position
	var inv = main.inventory
	main.interact(id)
	var got := {}
	for item in ["wood", "nails", "cloth", "water", "canned_food"]:
		got[item] = inv.count_of(item)
	check(got == {"wood": 6, "nails": 8, "cloth": 2, "water": 2, "canned_food": 2}, "the starter kit is fixed: %s" % str(got))
	check(lid.position != lid_at, "the lid comes off when searched")
	check(loot.prompt(id).begins_with("Starter crates (empty"), "empty prompt: " + loot.prompt(id))
	check(loot.open(id).is_empty(), "searched once only")
	loot.refill(40, 999)
	check(loot.is_opened(id), "the starter crates never refill in the morning")
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	loot.containers[id].opened = false
	main.apply_save_data(data)
	check(loot.is_opened(id), "searched starter crates are saved")
	# An older save (before v2.10.1) never lists them: they can be searched.
	var old: Dictionary = data.duplicate(true)
	old.loot.opened = (old.loot.opened as Array).filter(func(o): return o != id)
	main.apply_save_data(old)
	check(not loot.is_opened(id), "an older save loads with the starter crates unsearched")


## v2.10.4: backpacks worn with F give more slots and a higher weight limit.
func _test_backpacks() -> void:
	var Inventory = main.Inventory
	var Items = main.Items
	var inv = main.inventory
	check(inv.pockets and inv.bag == 0 and inv.slots.size() == Inventory.SIZE and inv.max_weight() == 50.0, "no backpack: 30 slots, 50 kg")
	check(Items.RECIPES.has("backpack") and Items.recipe_tier("backpack") == 1 and Items.recipe_tier("frame_backpack") == 2, "cloth backpack at the workbench, frame backpack at tier 2")
	inv.add_all({"cloth": 8, "nails": 4})
	check(Items.craft("backpack", inv) is Dictionary and inv.count_of("backpack") == 1, "crafting a cloth backpack")
	# Not a backpack: F does nothing new.
	check(inv.wear_bag(1) == "", "an empty or other slot is not worn")
	inv.selected = 0
	inv.move(inv.slots.find(inv.slots.filter(func(x): return not x.is_empty() and x.item == "backpack")[0]), 0)
	main.use_selected()
	check(inv.bag == 1 and inv.slots.size() == Inventory.SIZE + 10 and inv.count_of("backpack") == 0, "F wears it and uses it up (%d slots)" % inv.slots.size())
	check(is_equal_approx(inv.max_weight(), 65.0), "a cloth backpack carries 15 kg more")
	inv.add("scrap", 40)  # 60 kg: too heavy without one, fine with it
	check(not inv.overloaded() and not main.player.overloaded, "60 kg is fine with a cloth backpack")
	inv.remove("scrap", 40)
	# The extra slots really hold things: 39 stacks of water fill past 30.
	for i in 39:
		inv.add("water", 10)
	check(inv.slots[38].get("item", "") == "water", "items go into the backpack slots")
	var ui = main.inventory_ui
	ui.open()
	var shown := 0
	for b in ui._buttons:
		if b.visible:
			shown += 1
	check(shown == Inventory.SIZE + 10, "the inventory screen shows the backpack slots (%d)" % shown)
	check(ui._weight.text.contains("cloth backpack") and ui._weight.text.contains("/ 65 kg"), "weight line: " + ui._weight.text)
	ui.close()
	inv.remove("water", 390)
	# Same or lower tier is refused and kept.
	inv.add("backpack", 1)
	inv.move(inv.slots.find(inv.slots.filter(func(x): return not x.is_empty() and x.item == "backpack")[0]), 0)
	check(inv.wear_bag(0).begins_with("You already wear") and inv.count_of("backpack") == 1, "a second cloth backpack is not used up")
	inv.take_slot(0)
	# Saved and loaded with the game.
	inv.add("water", 10)
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	inv.add("frame_backpack", 1)
	inv.move(inv.slots.find(inv.slots.filter(func(x): return not x.is_empty() and x.item == "frame_backpack")[0]), 0)
	main.use_selected()
	check(inv.bag == 2 and inv.slots.size() == Inventory.SIZE + 20 and is_equal_approx(inv.max_weight(), 80.0), "the frame backpack: 50 slots, 80 kg")
	main.apply_save_data(data)
	check(inv.bag == 1 and inv.slots.size() == Inventory.SIZE + 10, "the backpack is saved (loading puts the cloth one back)")
	# An older save has no "bag": no backpack, 30 slots; broken values too.
	var old: Dictionary = data.duplicate(true)
	old.inventory.erase("bag")
	main.apply_save_data(old)
	check(inv.bag == 0 and inv.slots.size() == Inventory.SIZE, "an older save loads with no backpack")
	old.inventory.bag = "lots"
	main.apply_save_data(old)
	check(inv.bag == 0, "a broken backpack value falls back to none")
	old.inventory.bag = 99
	main.apply_save_data(old)
	check(inv.bag == 2 and inv.slots.size() == Inventory.MAX_SIZE, "a too-big tier is clamped to the best backpack")
	# Chests never wear backpacks and keep their size when loaded.
	var chest = Inventory.new(20)
	chest.load_data({"slots": [], "bag": 2})
	check(chest.slots.size() == 20 and chest.bag == 0 and not chest.save_data().has("bag"), "chests don't wear backpacks")
	check(main.shop.CATALOG.any(func(e): return e.items.has("frame_backpack")), "the shop sells a frame backpack")
	inv.load_data({})


## Build mode: preview, cost, foundation and wall, overlap, refund, saving.
func _test_building() -> void:
	var bm = main.build_mode
	var b = main.building
	var inv = main.inventory
	var player = main.player
	var terrain = main.terrain
	player.position = Vector3(7, terrain.surface_height(7, 15), 15)
	player.rotation.y = 0.0
	player.head.rotation.x = -0.6
	player.head.position.y = player.EYE_HEIGHT
	inv.load_data({})
	bm.toggle()
	check(bm.active, "B turns build mode on")
	bm.select(0)
	bm.update_preview()
	check(bm.slot.get("kind", "") == "cell" and bm.slot.cz == 6, "preview snaps to the grid cell in front (%s)" % str(bm.slot))
	check(not bm.can_build and bm.reason == "Not enough materials", "no materials, no building")
	inv.add_all({"wood": 20, "nails": 20})
	bm.update_preview()
	check(bm.can_build, "foundation can be built on flat sand (%s)" % bm.reason)
	check(bm.try_place() and inv.count_of("wood") == 16 and inv.count_of("nails") == 16, "building a foundation costs 4 wood and 4 nails")
	var fkey: String = b.slot_key(bm.slot)
	bm.update_preview()
	check(not bm.can_build, "can't build twice in one spot")
	# Wall on the foundation edge.
	bm.select(1)
	bm.update_preview()
	check(bm.slot.kind == "edge", "walls snap to cell edges")
	var wall_slot := {"kind": "edge", "cx": 3, "cz": 6, "dir": 0}
	var ev: Dictionary = b.evaluate("wall", wall_slot)
	check(absf(ev.y - b.pieces[fkey].y) < 0.001, "a wall stands on the foundation")
	b.place("wall", wall_slot, ev.y)
	bm.rotate_piece()
	check(bm.dir == 1, "R turns the wall")
	# The player's own cell is blocked by the player.
	var mine := {"kind": "cell", "cx": 3, "cz": 7, "dir": 0}
	check(b.blocks_person("foundation", mine, b.evaluate("foundation", mine).y, player.position), "can't build on top of yourself")
	check(not b.blocks_person("foundation", {"kind": "cell", "cx": 3, "cz": 5, "dir": 0}, 0.0, player.position), "a cell further away is fine")
	# Save, wipe, load.
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	b.load_data([])
	check(b.pieces.is_empty(), "pieces cleared")
	main.apply_save_data(data)
	check(b.pieces.size() == 2 and b.pieces.has(fkey), "buildings are saved and loaded")
	# Take down the foundation: full refund.
	bm.looking_at_piece = fkey
	check(bm.try_remove() == "foundation" and inv.count_of("wood") == 20, "taking a piece down refunds it")
	_test_more_pieces()
	_test_tiers()
	_test_base()
	_test_melee()
	_test_mutants()
	b.load_data([])
	bm.toggle()
	inv.load_data({})


## v0.9 pieces: doorway gate, window, upper levels and support, stairs.
func _test_more_pieces() -> void:
	var b = main.building
	b.load_data([])
	var f := {"kind": "cell", "cx": 3, "cz": 4, "dir": 0, "level": 0}
	var fy: float = b.evaluate("foundation", f).y
	b.place("foundation", f, fy)
	var edges: Array = b.cell_edges(3, 4, 0)
	var floor_slot := {"kind": "cell", "cx": 3, "cz": 4, "dir": 0, "level": 1}
	check(not b.evaluate("floor", floor_slot).ok, "a floor upstairs needs support")
	b.place("doorway", edges[0], b.evaluate("doorway", edges[0]).y)
	b.place("window", edges[1], b.evaluate("window", edges[1]).y)
	b.place("wall", edges[2], b.evaluate("wall", edges[2]).y)
	var ev: Dictionary = b.evaluate("floor", floor_slot)
	check(ev.ok and absf(ev.y - (fy + b.WALL_H)) < 0.001, "walls hold up a floor one level up")
	b.place("floor", floor_slot, ev.y)
	var up: Dictionary = edges[2].duplicate()
	up.level = 1
	check(b.evaluate("wall", up).ok, "walls stack on walls")
	var roof_next := {"kind": "cell", "cx": 4, "cz": 4, "dir": 0, "level": 1}
	check(b.evaluate("roof", roof_next).ok, "a roof can hang off a floor next to it")
	check(b.level_for("wall", up, fy + 2.3) == 1, "aiming at the floor above picks level 1")
	check(b.pieces[b.slot_key(edges[1])].node.get_children().filter(func(n): return n is CollisionShape3D).size() == 4, "a window wall has a hole in it")
	# Gate.
	var gate_id: String = "gate:" + b.slot_key(edges[0])
	check(main._prompt_for(gate_id) == "[E] Open gate", "gate prompt")
	main.interact(gate_id)
	check(b.pieces[b.slot_key(edges[0])].open, "E opens the gate")
	var data: Array = JSON.parse_string(JSON.stringify(b.save_data()))
	b.load_data(data)
	check(b.pieces[b.slot_key(edges[0])].open and b.pieces.size() == 5, "gate state and upper floors are saved")
	main.interact(gate_id)
	check(not b.pieces[b.slot_key(edges[0])].open, "E closes it again")
	# Stairs take two squares; removing frees both.
	var st := {"kind": "cell", "cx": 6, "cz": 4, "dir": 0, "level": 0}
	var sk: String = b.place("stairs", st, b.evaluate("stairs", st).y)
	check(b.occupied.has(b.cell_key(6, 3, 0)), "stairs take up the square they climb into")
	check(not b.evaluate("floor", {"kind": "cell", "cx": 6, "cz": 3, "dir": 0, "level": 0}).ok, "can't build on top of the stairs")
	b.remove(b.cell_key(6, 3, 0))
	check(not b.occupied.has(b.cell_key(6, 4, 0)) and not b.pieces.has(sk), "taking down stairs frees both squares")
	b.load_data([])


## v0.10: tiers, hit points, cracks, hammer repair/upgrade/demolish, undo.
func _test_tiers() -> void:
	var b = main.building
	var inv = main.inventory
	var was_building: bool = main.build_mode.active
	main.build_mode.active = false
	b.load_data([])
	inv.load_data({})
	var slot := {"kind": "edge", "cx": 3, "cz": 4, "dir": 0, "level": 0}
	var key: String = b.place("wall", slot, b.evaluate("wall", slot).y)
	var rec: Dictionary = b.pieces[key]
	check(rec.tier == 0 and rec.hp == 250.0, "new walls are wood with 250 hp")
	check(b.base_tier("roof") == 1, "roofs start as scrap metal")
	b.damage(key, 100.0)
	check(b.crack_stage(rec) == 1 and rec.cracks.get_child(0).visible, "damage shows cracks")
	check(b.repair_cost(rec) == {"wood": 2}, "repair costs wood by missing hp %s" % str(b.repair_cost(rec)))
	inv.add("hammer", 1)
	inv.selected = 0
	check(main.holding_hammer(), "holding the hammer")
	main.hammer_use(key)
	check(rec.hp == 150.0, "no wood, no repair")
	inv.add_all({"wood": 5, "scrap": 20, "nails": 10, "cement": 10, "stone": 6, "clay": 2})
	main.hammer_use(key)
	check(rec.hp == 250.0 and inv.count_of("wood") == 3, "hammer repairs for 2 wood")
	main.hammer_use(key)
	check(rec.tier == 1 and rec.hp == 600.0 and inv.count_of("scrap") == 16, "hammer upgrades wood to scrap metal (4 scrap)")
	main.hammer_use(key)
	check(rec.tier == 2 and rec.hp == 1000.0 and inv.count_of("stone") == 1 and inv.count_of("clay") == 1, "then scrap metal to stone (5 stone, 1 clay)")
	check(b.describe(rec) == "Stone wall", "a stone wall: " + b.describe(rec))
	main.hammer_use(key)
	check(rec.tier == 3 and rec.hp == 1500.0 and inv.count_of("cement") == 7, "and stone to concrete (3 cement)")
	check(b.upgrade_cost(rec).is_empty(), "concrete is the top tier")
	check(main.hammer_prompt(key).contains("Fully upgraded"), "prompt: " + main.hammer_prompt(key).replace("\n", " | "))
	# Saved with tier and hit points.
	b.damage(key, 400.0)
	var data: Array = JSON.parse_string(JSON.stringify(b.save_data()))
	b.load_data(data)
	rec = b.pieces[key]
	check(rec.tier == 3 and rec.hp == 1100.0, "tier and hit points are saved")
	# Saves from before the stone tier: their concrete (tier 2) stays concrete.
	var old: Array = data.duplicate(true)
	old[0].tier = 2
	b.load_data(old, true)
	check(b.pieces[key].tier == 3, "an older save's concrete wall is still concrete")
	var full: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	check(int(full.get("tiers", 0)) == 4, "saves say how many tiers there are")
	full.erase("tiers")
	full.buildings[0].tier = 1
	main.apply_save_data(full)
	check(b.pieces[key].tier == 1, "older saves keep scrap metal as scrap metal")
	full.buildings[0].tier = 2
	main.apply_save_data(full)
	check(b.pieces[key].tier == 3, "and concrete as concrete")
	rec = b.pieces[key]
	# Too late to undo in build mode; the hammer demolishes for half back.
	rec.built_at -= 61000
	main.build_mode.active = true
	main.build_mode.looking_at_piece = key
	check(main.build_mode.try_remove() == "old", "build-mode undo only right after building")
	main.build_mode.active = false
	var refund: Dictionary = b.refund(rec)
	check(refund == {"wood": 1, "nails": 2, "scrap": 2, "cement": 1, "stone": 2}, "demolish refunds half %s" % str(refund))
	check(not main.hammer_demolish(key) and b.pieces.has(key), "first right click only arms demolish")
	check(main.hammer_demolish(key) and not b.pieces.has(key), "second right click demolishes")
	# Breaking a piece.
	var k2: String = b.place("wall", slot, 0.0)
	var broke := []
	b.piece_destroyed.connect(func(k, t): broke.append(t), CONNECT_ONE_SHOT)
	check(b.damage(k2, 999.0) and broke == ["wall"] and not b.pieces.has(k2), "a piece at 0 hp breaks")
	inv.load_data({})
	b.load_data([])
	main.build_mode.active = was_building


## Ramp: walk up it for real.
var ramp_top := 0.0
var chase_walker: Node
var march_walker: Node
var break_wall := ""
var spit_seen := false
var turret_key := ""
var turret_near: Node
var turret_far: Node
var ramp_base := 0.0
## v0.11: base zone, storage chest, workbench crafting, bandages, spike barricade.
func _test_base() -> void:
	var b = main.building
	var inv = main.inventory
	var ui = main.inventory_ui
	var player = main.player
	var far := {"kind": "cell", "cx": 20, "cz": 0, "dir": 0, "level": 0}
	var ev_far: Dictionary = b.evaluate("foundation", far)
	check(not ev_far.ok and ev_far.reason.begins_with("Outside the base zone"), "can't build outside the base zone (%s)" % ev_far.reason)
	check(b.in_zone("wall", {"kind": "edge", "cx": 3, "cz": 3, "dir": 0, "level": 0}), "near the flag is inside the zone")
	check(main.base_zone.get_child_count() == 3, "zone stakes, rags and edge line exist")
	main.base_zone.set_highlight(true)
	check(main.base_zone.highlighted(), "zone edge lights up in build mode")
	main.base_zone.set_highlight(false)

	# A chest on a foundation.
	var f := {"kind": "cell", "cx": -5, "cz": -5, "dir": 0, "level": 0}
	var fy: float = b.evaluate("foundation", f).y
	b.place("foundation", f, fy)
	var cs := {"kind": "obj", "cx": -5, "cz": -5, "dir": 1, "level": 0}
	var cev: Dictionary = b.evaluate("chest", cs)
	check(cev.ok and is_equal_approx(cev.y, fy), "a chest stands on a foundation (%s)" % cev.reason)
	var ck: String = b.place("chest", cs, cev.y)
	check(not b.evaluate("chest", cs).ok, "one object per square")
	check(b.prompt("chest:" + ck).contains("storage chest"), "chest prompt")
	check(b.upgrade_cost(b.pieces[ck]).is_empty() and b.describe(b.pieces[ck]) == "Storage chest", "chests have no tiers")
	player.position = Vector3(-9, main.terrain.surface_height(-9, -7.5) + 0.7, -7.5)
	main.interact("chest:" + ck)
	check(ui.is_open() and ui.chest == b.storage_of(ck), "E opens the chest screen")
	inv.load_data({})
	inv.add("wood", 10)
	ui.click(inv.HOTBAR)  # v2.23: wood goes past the hotbar
	ui.click(3, true)
	check(ui.chest.slots[3].get("item", "") == "wood" and inv.count_of("wood") == 0, "move a stack into the chest")
	inv.add("nails", 5)
	inv.transfer(inv.HOTBAR, ui.chest)
	check(ui.chest.count_of("nails") == 5 and ui.chest.count_of("wood") == 10, "right-click moves a whole stack across")
	ui.chest.transfer(3, inv)
	check(inv.count_of("wood") == 10 and ui.chest.count_of("wood") == 0, "and back to the pockets")
	ui.chest.add("wood", 7)
	player.position += Vector3(10, 0, 0)
	main._check_station_reach()
	check(not ui.is_open(), "walking away closes the chest")
	var saved: Array = b.save_data()
	b.load_data(saved)
	check(b.storage_of(ck) != null and b.storage_of(ck).count_of("wood") == 7 and b.storage_of(ck).count_of("nails") == 5, "chest contents are saved")
	var drops_before: int = main.loot.drops.size()
	b.remove(ck)
	check(main.loot.drops.size() == drops_before + 1, "a chest taken down spills its contents into a bag")

	# Workbench crafting.
	var ws := {"kind": "obj", "cx": -4, "cz": -5, "dir": 0, "level": 0}
	var wev: Dictionary = b.evaluate("workbench", ws)
	check(wev.ok, "a workbench can stand on the sand (%s)" % wev.reason)
	var wk: String = b.place("workbench", ws, wev.y)
	player.position = Vector3(-7, main.terrain.surface_height(-7, -7.5) + 0.7, -7.5)
	main.interact("bench:" + wk)
	check(ui.is_open() and ui.bench_key == wk, "E opens the workbench")
	inv.load_data({})
	inv.add("cloth", 4)
	ui.craft("spike_barricade")
	check(inv.count_of("spike_barricade") == 0, "no crafting without materials")
	ui.craft("bandage")
	check(inv.count_of("bandage") == 1 and inv.count_of("cloth") == 2, "2 cloth make a bandage")
	inv.add_all({"scrap": 2, "wood": 6, "nails": 4})
	ui.craft("hammer")
	ui.craft("spike_barricade")
	check(inv.count_of("hammer") == 1 and inv.count_of("spike_barricade") == 1 and inv.count_of("wood") == 0, "craft a hammer and a spike barricade")
	ui.close()
	main.survival.health = 50.0
	for i in inv.HOTBAR:
		if inv.slots[i].get("item", "") == "bandage":
			inv.selected = i
	main.use_selected()
	check(is_equal_approx(main.survival.health, 80.0) and inv.count_of("bandage") == 0, "a bandage heals 30")

	# Spike barricade piece: costs the crafted item, comes back whole.
	var ss := {"kind": "obj", "cx": -6, "cz": -5, "dir": 1, "level": 0}
	var sk: String = b.place("spikes", ss, b.evaluate("spikes", ss).y)
	check(b.refund(b.pieces[sk]) == {"spike_barricade": 1}, "demolishing spikes gives the barricade back")
	check(main.hammer_prompt(wk).begins_with("Workbench"), "hammer prompt on a workbench: " + main.hammer_prompt(wk).replace("\n", " | "))
	b.remove(sk)
	b.remove(wk)
	b.remove(b.cell_key(-5, -5, 0))


## v0.12: hands, pipe and machete swings, stamina cost, training dummy.
func _test_melee() -> void:
	var m = main.melee
	var d = main.dummy
	var inv = main.inventory
	var player = main.player
	player.position = Vector3(-3, main.terrain.surface_height(-3, 5.6), 5.6)
	player.rotation.y = 0.0
	player.head.rotation.x = 0.0
	player.head.position.y = player.EYE_HEIGHT
	inv.load_data({})
	inv.add_all({"pipe": 1, "machete": 1})
	m.set_item("pipe")
	check(m.visible and m.item == "pipe", "hands show the rusty pipe")
	player.stamina = 100.0
	check(m.try_swing() and is_equal_approx(player.stamina, 88.0), "a pipe swing costs 12 stamina")
	check(not m.try_swing(), "no new swing until the last one is done")
	var r: Dictionary = m.strike()
	check(r.kind == "target" and d.hits == 1 and is_equal_approx(d.total_damage, 25.0), "the pipe hits the dummy for 25 (%s)" % r.kind)
	check(d._wobble_vel.length() > 0.5, "the dummy wobbles when hit")
	check(d.get_children().any(func(c): return c is Label3D and c.text == "25"), "the damage floats up over the dummy")
	m.set_item("machete")
	player.stamina = 5.0
	check(not m.try_swing(), "too out of breath to swing")
	player.stamina = 100.0
	check(m.try_swing() and is_equal_approx(player.stamina, 91.0), "a machete swing costs 9 stamina")
	m.strike()
	check(is_equal_approx(d.total_damage, 65.0), "the machete hits for 40")
	player.rotation.y = PI
	check(m.strike().kind == "", "swinging at thin air hits nothing")
	m.set_item("water")
	check(not m.visible, "hands hide with a water bottle")
	m.set_item("hammer")
	check(m.visible and not m.try_swing(), "the hammer is held but not swung as a weapon")
	m.set_item("")
	inv.load_data({})
	inv.add("cloth", 1)
	inv.add("scrap", 3)
	inv.add("wood", 1)
	check(main.Items.craft("machete", inv) != null and inv.count_of("machete") == 1, "the workbench makes a machete")
	inv.load_data({})
	main.apply_save_data(main.collect_save_data())
	check(inv.count_of("pipe") == 1, "older saves get a rusty pipe")


## v0.13: the Walker. Sight, hearing, hits, death, saving, spawning.
func _test_mutants() -> void:
	var ms = main.mutants
	var player = main.player
	check(ms.alive().size() == ms.WANDERERS, "a new game has %d walkers roaming (%d)" % [ms.WANDERERS, ms.alive().size()])
	check(ms.alive().all(func(m): return Vector2(m.position.x, m.position.z).length() >= ms.MIN_BASE_DIST - 0.1), "walkers start far from the base")
	var data: Dictionary = main.collect_save_data()
	ms.clear()
	var py: float = main.terrain.surface_height(8, -8)
	player.position = Vector3(8, py, -8)
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	player.head.rotation.x = 0.0
	var w = ms.spawn("walker", Vector3(8, 0, -20))
	w.rotation.y = PI  # facing the player (+Z)
	check(w.notices_target(false), "a walker 12 m away sees you in daylight")
	w.rotation.y = 0.0
	check(not w.notices_target(false), "it doesn't see you behind its back")
	w.position = Vector3(8, py, -14)
	player.velocity = Vector3(0, 0, 3.0)  # walking
	check(w.notices_target(false), "but it hears your footsteps when you are close")
	player.crouching = true
	check(not w.notices_target(false), "crouching keeps you quiet")
	player.crouching = false
	player.velocity = Vector3.ZERO
	check(not w.notices_target(false), "and so does standing still (v2.10)")
	w.position = Vector3(8, py, -34)
	w.rotation.y = PI
	check(not w.notices_target(false), "26 m away it doesn't notice you")
	check(w.notices_target(false) == false and not w.notices_target(true), "at night it sees less far")
	# Saving.
	ms.clear()
	var a = ms.spawn("walker", Vector3(100, 0, 40), 60.0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	ms.clear()
	main.apply_save_data(saved)
	var back: Array = ms.alive()
	check(back.size() == 1 and back[0].position.distance_to(a.position) < 0.2 and is_equal_approx(back[0].health, 60.0), "walkers are saved with position and health")
	saved.erase("mutants")
	main.apply_save_data(saved)
	check(ms.alive().size() == 1, "older saves keep the walkers already there")
	ms.clear()
	check(ms.top_up(2) == ms.WANDERERS and ms.alive().size() == ms.WANDERERS, "each morning the walkers are topped up")
	# v2.10.2: a fixed number of spawns, not "until the count goes up".
	check(ms.top_up(3) == 0 and ms.alive().size() == ms.WANDERERS, "a full desert gets no more walkers")
	ms.clear()
	ms.spawn("walker", Vector3(80, 0, 80))
	ms.spawn("walker", Vector3(-80, 0, 80)).guard_of = 0  # a guard doesn't count as a wanderer
	check(ms.top_up(4) == ms.WANDERERS - 1 and ms.alive().size() == ms.WANDERERS + 1, "top-up only adds the missing wanderers")
	ms.peaceful = true
	check(ms.top_up(5) == 0, "no top-up in peaceful mode")
	ms.peaceful = false
	ms.clear()
	ms.top_up(2)  # back to the desert the checks below had before
	# Death by walker.
	main.survival.health = 5.0
	main._on_player_hit(12.0, player.global_position + Vector3(0, 0, -2))
	check(main.survival.dead and main.death_screen.is_open(), "a walker can kill you")
	check(main.death_screen._cause.text.contains("walker"), "the death screen says what got you: " + main.death_screen._cause.text)
	main.respawn()
	main.apply_save_data(data)
	ms.clear()


## Melee on the walker that just chased you down.
func _test_walker_hits() -> void:
	var ms = main.mutants
	var player = main.player
	var w = chase_walker
	var py: float = player.position.y
	w.health = 100.0
	player.rotation.y = 0.0
	player.head.rotation.x = -0.1
	# Hits from the pipe.
	main.melee.set_item("pipe")
	player.rotation.y = 0.0  # looking at -Z, at the walker
	var r: Dictionary = main.melee.strike()
	check(r.kind == "target" and r.node == w and is_equal_approx(w.health, 75.0), "the pipe hits a walker for 25 (%s, %.0f)" % [r.kind, w.health])
	check(w.state == w.State.CHASE, "a hit makes it chase you")
	var kills: int = ms.kills
	w.take_hit(80.0, w.global_position, Vector3(0, 0, -1))
	check(w.is_dead() and w.collision_layer == 0 and ms.kills == kills + 1, "at 0 health it dies and stops blocking")
	check(not ms.alive().has(w), "dead walkers don't count as alive")
	w.take_hit(25.0, w.global_position, Vector3(0, 0, -1))
	check(ms.kills == kills + 1, "hitting a corpse does nothing")
	main.melee.set_item("")


## v0.14: siren, wave size, spawning at the edge, clearing, dawn, summary, saving.
func _test_waves() -> void:
	var wv = main.waves
	var ms = main.mutants
	var Waves = load("res://scripts/waves.gd")
	check(Waves.wave_size(1) == 4 and Waves.wave_size(5) == 12 and Waves.wave_size(40) == Waves.MAX_SIZE, "waves grow by 2 each night up to %d" % Waves.MAX_SIZE)
	var got_siren := [false]
	wv.siren.connect(func(): got_siren[0] = true, CONNECT_ONE_SHOT)
	wv.on_dusk(1)
	check(got_siren[0], "the siren sounds at dusk")
	ms.clear()
	main.day_night.restore(main.day_night.day, 21.0)
	var n0: int = wv.wave
	wv.start_wave()
	check(wv.active and wv.wave == n0 + 1 and wv.remaining() == Waves.wave_size(wv.wave), "night starts wave %d with %d mutants" % [wv.wave, wv.remaining()])
	var size: int = wv.remaining()
	for i in 40:
		wv._process(1.0)
	check(wv.to_spawn == 0 and wv.hunters().size() == size, "the whole wave arrives in groups (%d)" % wv.hunters().size())
	check(wv.hunters().all(func(m): return Vector2(m.position.x, m.position.z).length() > 195.0), "they come in from the edge of the map")
	main.hud._process(0.0)
	check(main.hud.clock.text.contains("Wave %d: %d left" % [wv.wave, size]), "the HUD shows the wave counter: " + main.hud.clock.text.replace("\n", " | "))
	# Save in the middle of the night.
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	var ended := []
	wv.wave_ended.connect(func(s): ended.append(s))
	main._on_player_hit(5.0, main.player.global_position)
	for m in wv.hunters():
		m.take_hit(500.0, m.global_position, Vector3.FORWARD)
	wv._process(0.1)
	check(not wv.active and ended.size() == 1 and ended[0].cleared and ended[0].kills == size, "killing them all ends the wave (%s)" % str(ended))
	check(int(ended[0].damage) == 5, "the summary counts damage taken")
	check(main.hud.summary.visible and Waves.summary_lines(ended[0])[0] == "Wave %d cleared!" % wv.wave, "the summary card shows")
	main.apply_save_data(data)
	check(wv.active and wv.hunters().size() == size and wv.wave == n0 + 1, "a wave in progress is saved and loaded")
	wv.on_dawn(3)
	check(not wv.active and wv.hunters().is_empty() and not ended[1].cleared, "dawn ends the wave and the rest crumble")
	check(Waves.summary_lines(ended[1])[0].begins_with("Dawn"), "dawn summary: " + Waves.summary_lines(ended[1])[0])
	check(ms.alive().size() == 0, "crumbled mutants don't count as alive")
	data.erase("waves")
	main.day_night.restore(6, 10.0)
	main.apply_save_data(data)
	main.day_night.restore(6, 10.0)
	check(not wv.active, "older saves load without a wave running")
	main.survival.health = 100.0
	ms.clear()
	march_walker = ms.spawn("walker", Vector3(0, 0, 40))
	march_walker.make_hunter(Vector3.ZERO)
	main.player.position = Vector3(60, main.terrain.surface_height(60, -60), -60)


## v0.15: collapsing upper floors, finding pieces from colliders, spikes biting back.
func _test_breaking() -> void:
	var b = main.building
	var ms = main.mutants
	b.load_data([])
	var w := {"kind": "edge", "cx": 5, "cz": -3, "dir": 0, "level": 0}
	var wk: String = b.place("wall", w, b.evaluate("wall", w).y)
	var f := {"kind": "cell", "cx": 5, "cz": -3, "dir": 0, "level": 1}
	var fev: Dictionary = b.evaluate("floor", f)
	var fk: String = b.place("floor", f, fev.y)
	var f2 := {"kind": "cell", "cx": 6, "cz": -3, "dir": 0, "level": 1}
	var f2k: String = b.place("floor", f2, b.evaluate("floor", f2).y)
	check(fev.ok and b.pieces.has(f2k), "a floor held up by one wall, with an overhang")
	var collapsed := []
	b.piece_collapsed.connect(func(k, _t): collapsed.append(k))
	b.damage(wk, 9999.0)
	check(not b.pieces.has(fk) and not b.pieces.has(f2k) and collapsed.size() == 2, "when the wall breaks the floors above collapse (%d)" % collapsed.size())
	var d := {"kind": "edge", "cx": 5, "cz": -5, "dir": 0, "level": 0}
	var dk: String = b.place("doorway", d, b.evaluate("doorway", d).y)
	var gate_body: Node = b.pieces[dk].hinge.get_child(0)
	check(b.piece_key_of(gate_body) == dk, "a gate counts as part of its doorway")
	var ss := {"kind": "obj", "cx": 7, "cz": -6, "dir": 0, "level": 0}
	var sk: String = b.place("spikes", ss, b.evaluate("spikes", ss).y)
	var m = ms.spawn("walker", Vector3(15, 0, -11))
	m.break_key = sk
	m.state = m.State.BREAK
	for i in 20:
		m._break(0.05)
	check(b.pieces[sk].hp < b.max_hp(b.pieces[sk]) and is_equal_approx(m.health, 100.0 - m.SPIKE_DAMAGE), "clawing at spikes hurts the mutant (%.0f)" % m.health)
	b.remove(sk)
	m._break(0.05)
	check(m.state != m.State.BREAK, "when the piece is gone it moves on")
	# Nobody home: a wave mutant at the base goes for the nearest building.
	var lone := {"kind": "edge", "cx": 1, "cz": 1, "dir": 0, "level": 0}
	var lk: String = b.place("wall", lone, b.evaluate("wall", lone).y)
	var h = ms.spawn("walker", Vector3(6, 0, 4))
	h.make_hunter(Vector3.ZERO)
	check(h._wreck_target(0.1) and h._wreck_key == lk, "a wave mutant at an empty base heads for the nearest wall")
	b.remove(lk)
	ms.clear()
	b.load_data([])


## v0.16: runner, brute and spitter stats, wave mixes, acid arcs, saving types.
func _test_types() -> void:
	var ms = main.mutants
	var T: Dictionary = ms.Mutant.TYPES
	check(T.has("runner") and T.has("brute") and T.has("spitter"), "four mutant types")
	check(T.runner.run > main.player.WALK_SPEED and T.runner.run < main.player.SPRINT_SPEED, "runners outrun your walk but not your sprint")
	check(T.runner.health < T.walker.health and T.brute.health >= 4.0 * T.walker.health, "runners are weak, brutes are tanky")
	check(T.brute.wall_damage >= 4.0 * T.walker.wall_damage and T.brute.run < T.walker.run, "brutes are slow and wreck walls")
	var Waves = load("res://scripts/waves.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var m1: Array = Waves.wave_mix(1, rng)
	check(m1.size() == 4 and m1.all(func(t): return t == "walker"), "night 1 is all walkers")
	check(Waves.wave_mix(2, rng).has("runner"), "runners join on night 2")
	check(Waves.wave_mix(3, rng).has("spitter"), "spitters join on night 3")
	var m4: Array = Waves.wave_mix(4, rng)
	check(m4.has("brute") and m4.size() == Waves.wave_size(4), "brutes join on night 4: " + Waves.mix_text(m4))
	var late: Array = Waves.wave_mix(12, rng)
	check(late.filter(func(t): return t != "walker").size() > late.size() / 3, "later waves are mostly the nasty ones: " + Waves.mix_text(late))
	check(Waves.mix_text(["walker", "walker", "brute"]) == "2 walkers, 1 brute", "wave banner text")
	# The lob lands where it aims.
	var from := Vector3(0, 3, 0)
	var to := Vector3(11, 2, -6)
	var v: Vector3 = ms.Mutant.launch_velocity(from, to, 15.0)
	var p := from
	var best := 99.0
	for i in 240:
		v.y -= 9.8 / 120.0
		p += v / 120.0
		best = minf(best, p.distance_to(to))
	check(best < 0.3, "acid arcs land on target (misses by %.2f m)" % best)
	# Brutes barely flinch.
	ms.clear()
	var b = ms.spawn("brute", Vector3(60, 0, 60))
	var w = ms.spawn("walker", Vector3(64, 0, 60))
	b.take_hit(25.0, b.global_position, Vector3.FORWARD)
	w.take_hit(25.0, w.global_position, Vector3.FORWARD)
	check(b.knock.length() < w.knock.length() * 0.5 and b.stagger_t < w.stagger_t * 0.5, "brutes barely flinch when hit")
	check(b.get_child_count() > 2 and b._shape.shape.radius > w._shape.shape.radius, "brutes are bigger")
	ms.spawn("spitter", Vector3(70, 0, 60))
	ms.spawn("runner", Vector3(74, 0, 60))
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	ms.clear()
	main.apply_save_data(data)
	var kinds: Array = ms.alive().map(func(m): return m.type)
	kinds.sort()
	check(kinds == ["brute", "runner", "spitter", "walker"], "mutant types are saved: " + str(kinds))
	# Wave queue saved.
	main.day_night.restore(main.day_night.day, 21.0)
	main.waves.start_wave()
	var q: Array = main.waves.queue.duplicate()
	data = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	main.waves.end_wave(true)
	main.apply_save_data(data)
	check(main.waves.queue == q and main.waves.active, "the wave's lineup is saved")
	main.waves.end_wave(true)
	main.day_night.restore(main.day_night.day, 10.0)
	main.survival.health = 5.0
	main._on_player_hit(30.0, main.player.global_position, "brute")
	check(main.death_screen._cause.text == "A brute got you.", "death screen names the brute: " + main.death_screen._cause.text)
	main.respawn()
	ms.clear()


## v0.17: the pistol. Crafting, reloading, firing, rate, kick, aiming, noise, saving.
func _test_pistol() -> void:
	var g = main.guns
	var inv = main.inventory
	var player = main.player
	var d = main.dummy
	inv.load_data({})
	inv.add_all({"scrap": 10, "wood": 2, "nails": 6})
	check(main.Items.craft("pistol", inv) != null and inv.count_of("pistol") == 1, "the workbench makes a pistol")
	inv.add_all({"scrap": 2, "nails": 3})
	main.Items.craft("ammo_9mm", inv)
	check(inv.count_of("ammo_9mm") == 8, "and 8 rounds of 9mm")
	inv.selected = inv.slots.find(inv.slots.filter(func(x): return x.get("item", "") == "pistol")[0])
	main._process(0.0)
	check(g.item == "pistol" and g.visible and not main.melee.visible, "holding the pistol shows it in both hands")
	g.mag = {}
	g._cooldown = 0.0
	check(not g.try_fire().fired and g.reload_t < 0.0, "a gun can't fire while it is still coming up")
	g._process(g.RAISE_TIME + 0.01)
	var r: Dictionary = g.try_fire()
	check(not r.fired and g.reload_t >= 0.0, "an empty pistol clicks and starts reloading")
	for i in 16:
		g._process(0.1)
	check(g.loaded("pistol") == 8 and inv.count_of("ammo_9mm") == 0, "reloading takes rounds from your pockets (%d loaded)" % g.loaded("pistol"))
	check(not g.start_reload(), "no reload without spare ammo")
	inv.add("ammo_9mm", 30)
	check(g.start_reload(), "reload with ammo")
	for i in 16:
		g._process(0.1)
	check(g.loaded("pistol") == 12 and inv.count_of("ammo_9mm") == 26, "a full magazine holds 12")
	main.hud._process(0.0)
	check(main.hud.ammo_label.text.begins_with("Pistol  12 / 26"), "the HUD shows the ammo: " + main.hud.ammo_label.text.replace("\n", " | "))
	# Aim at the dummy from 10 m.
	player.position = Vector3(-3, main.terrain.surface_height(-3, 14), 14)
	player.rotation.y = 0.0
	player.head.rotation.x = -0.03
	player.head.position.y = player.EYE_HEIGHT
	g.set_ads(true)
	for i in 5:
		g._process(0.1)
	check(g.ads_amount > 0.99 and player.camera.fov < root.get_node("Settings").fov * 0.8, "aiming down the sights zooms in (fov %.0f)" % player.camera.fov)
	var before: float = d.total_damage
	var pitch: float = player.head.rotation.x
	var shots := 0
	for i in 3:
		r = g.try_fire()
		g._cooldown = 0.0
		player.head.rotation.x = -0.03
		player.rotation.y = 0.0
		shots += 1 if r.kind == "target" else 0
	check(shots == 3 and is_equal_approx(d.total_damage - before, 34.0 * 3), "aimed shots hit the dummy at 10 m for 34 each (%d hits, %.0f)" % [shots, d.total_damage - before])
	check(g.loaded("pistol") == 9, "each shot uses a round")
	g.try_fire()
	check(player.head.rotation.x > -0.03 + 0.02, "each shot kicks the view up")
	check(not g.try_fire().fired, "one shot at a time (rate limit)")
	g._process(0.25)
	g.set_ads(false)
	# A shot brings a wandering walker running.
	var ms = main.mutants
	ms.clear()
	var w = ms.spawn("walker", player.position + Vector3(25, 0, 10))
	w.rotation.y = atan2(-1, 0)  # looking away
	check(w.state == w.State.WANDER, "the walker is minding its own business")
	g.try_fire()
	check(w.state == w.State.SEARCH and w.last_known.distance_to(player.global_position) < 0.5, "a gunshot 27 m away brings it to look where it came from: " + w.debug_line())
	ms.clear()
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	g.mag = {}
	main.apply_save_data(data)
	check(g.loaded("pistol") == 7, "rounds in the magazine are saved (%d)" % g.loaded("pistol"))
	inv.load_data({})
	main._process(0.0)
	check(g.item == "" and not g.visible, "putting the pistol away hides it")
	for i in 5:
		g._process(0.1)
	check(is_equal_approx(player.camera.fov, root.get_node("Settings").fov), "the view zooms back out")


## v0.18: shotgun pellets, rifle scope, headshots, switching, new ammo.
func _test_long_guns() -> void:
	var g = main.guns
	var inv = main.inventory
	var player = main.player
	var d = main.dummy
	var Items = main.Items
	inv.load_data({})
	inv.add_all({"scrap": 40, "wood": 10, "nails": 30, "cloth": 4})
	for id in ["shotgun", "shells", "rifle", "ammo_762"]:
		Items.craft(id, inv)
	check(inv.count_of("shotgun") == 1 and inv.count_of("rifle") == 1 and inv.count_of("shells") == 6 and inv.count_of("ammo_762") == 5, "the workbench makes a shotgun, a rifle and their ammo")
	main.inventory_ui.open_bench("x")
	check(main.inventory_ui._recipe_buttons.size() == Items.RECIPES.size(), "all %d recipes are on the workbench" % Items.RECIPES.size())
	main.inventory_ui.close()
	# Headshot with the rifle on a walker 14 m away.
	var w = chase_walker
	g.set_item("rifle")
	check(g.raise_t > 0.0 and not g.try_fire().fired, "switching weapons takes a moment")
	g._process(g.RAISE_TIME + 0.01)
	g.mag["rifle"] = 5
	g.set_ads(true)
	for i in 5:
		g._process(0.1)
	main.hud._update_ammo()
	check(main.hud.scope.visible and not g._models.rifle.visible, "the rifle scope fills the view when aiming")
	check(player.camera.fov < root.get_node("Settings").fov * 0.4, "and zooms in a lot (fov %.0f)" % player.camera.fov)
	var head: Vector3 = w.global_position + Vector3(0, 1.68, 0)
	var eye: Vector3 = player.camera.global_position
	var to := head - eye
	player.head.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	player.rotation.y = atan2(-to.x, -to.z)
	var r: Dictionary = g.try_fire()
	check(r.kind == "head" and w.is_dead(), "a rifle headshot kills a walker outright (%s, %.0f damage)" % [r.kind, r.get("damage", 0.0)])
	check(is_equal_approx(r.get("damage", 0.0), g.GUNS.rifle.damage * g.HEADSHOT), "headshots do double damage")
	g.set_ads(false)
	main.mutants.clear()
	# Shotgun on the dummy: close up most pellets hit, far away few do.
	g._rng.seed = 42
	g.set_item("shotgun")
	g._process(g.RAISE_TIME + 0.01)
	var totals: Array = []
	for dist in [4.0, 26.0]:
		player.position = Vector3(-3, main.terrain.surface_height(-3, 4 + dist), 4 + dist)
		var aim: Vector3 = d.global_position + Vector3(0, 1.3, 0) - (player.position + Vector3(0, player.EYE_HEIGHT, 0))
		player.rotation.y = 0.0
		player.head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())
		var sum := 0.0
		for i in 4:
			g.mag["shotgun"] = 6
			g._cooldown = 0.0
			var hits_before: int = d.hits
			var before: float = d.total_damage
			g.try_fire()
			sum += d.total_damage - before
			if i == 0 and dist < 5.0:
				check(d.hits == hits_before + 1, "pellets on one target add up to a single hit")
		totals.append(sum)
	check(totals[0] > 13.0 * 4 * 2 and totals[0] > totals[1] * 2.0, "the shotgun is deadly close up and weak far away (%.0f vs %.0f)" % [totals[0], totals[1]])
	check(g.loaded("shotgun") == 5, "each blast uses one shell")
	g.set_item("")


## v0.19: spike strip, barbed wire and landmine.
func _test_traps() -> void:
	var b = main.building
	var ms = main.mutants
	var tr = main.traps
	var player = main.player
	b.load_data([])
	ms.clear()
	var keys := {}
	var cx := 3
	for t in ["spike_strip", "barbed_wire", "landmine"]:
		var slot := {"kind": "obj", "cx": cx, "cz": -8, "dir": 0, "level": 0}
		var ev: Dictionary = b.evaluate(t, slot)
		check(ev.ok, "a %s can be built on the sand (%s)" % [t, ev.reason])
		keys[t] = b.place(t, slot, ev.y)
		cx += 3
	check(b.pieces[keys.spike_strip].node.collision_layer == b.TRAP_LAYER, "traps don't block you or the mutants")
	# Spike strip.
	var strip: Vector3 = b.pieces[keys.spike_strip].node.global_position
	var w = ms.spawn("walker", strip)
	w.global_position = strip
	tr.tick(0.1)
	check(is_equal_approx(w.health, 100.0 - tr.STRIP_DAMAGE) and w.slow_mult < 1.0, "a spike strip bites a mutant walking over it (%.0f)" % w.health)
	check(b.pieces[keys.spike_strip].hp < b.max_hp(b.pieces[keys.spike_strip]), "and wears down")
	tr.tick(0.1)
	check(is_equal_approx(w.health, 100.0 - tr.STRIP_DAMAGE), "but not every tick")
	# Barbed wire.
	w.global_position = b.pieces[keys.barbed_wire].node.global_position
	w.slow_mult = 1.0
	var hp: float = w.health
	for i in 10:
		tr.tick(0.1)
	check(w.slow_mult <= tr.WIRE_SLOW + 0.01 and hp - w.health > 3.0, "barbed wire slows a mutant and cuts it (%.1f damage)" % (hp - w.health))
	var py: float = main.terrain.surface_height(-20, 20)
	player.position = Vector3(-20, py, 20)
	# Landmine: a walker on it, another 3.5 m away, a brute close by.
	var mine: Vector3 = b.pieces[keys.landmine].node.global_position
	w.global_position = mine
	w.health = 100.0
	var w2 = ms.spawn("walker", mine)
	w2.global_position = mine + Vector3(3.5, 0, 0)
	var br = ms.spawn("brute", mine)
	br.global_position = mine + Vector3(0, 0, 1.5)
	var booms := []
	tr.exploded.connect(func(p): booms.append(p), CONNECT_ONE_SHOT)
	tr.tick(0.1)
	check(booms.is_empty() and b.pieces.has(keys.landmine), "a mine beeps and waits a moment")
	tr._physics_process(0.3)
	check(booms.size() == 1 and not b.pieces.has(keys.landmine), "then it goes off and is gone")
	check(w.is_dead(), "the walker on it is blown apart")
	check(not w2.is_dead() and w2.health < 100.0, "one 3.5 m away is hurt (%.0f left)" % w2.health)
	check(not br.is_dead() and br.health < br.stats.health, "a brute survives a mine (%.0f left)" % br.health)
	check(main.survival.health >= 100.0, "you were far enough away")
	# A mine next to you hurts.
	var slot := {"kind": "obj", "cx": -10, "cz": 9, "dir": 0, "level": 0}
	var mk: String = b.place("landmine", slot, b.evaluate("landmine", slot).y)
	player.position = b.pieces[mk].node.global_position + Vector3(2, 0, 0)
	main.survival.health = 100.0
	tr.detonate(mk)
	check(main.survival.health < 100.0 and main.survival.cause.contains("landmine"), "standing next to a mine when it blows hurts (%.0f)" % main.survival.health)
	# Wearing out.
	ms.clear()
	var w3 = ms.spawn("brute", strip)
	w3.global_position = strip
	for i in 30:
		tr._bites.clear()
		tr.tick(0.1)
	check(not b.pieces.has(keys.spike_strip), "a spike strip wears out after enough bites")
	ms.clear()
	b.load_data([])
	main.survival.health = 100.0


## v0.20: generator fuel, power range, floodlights, electric fence, fire pit.
func _test_power() -> void:
	var b = main.building
	var ms = main.mutants
	var pw = main.power
	var tr = main.traps
	var inv = main.inventory
	b.load_data([])
	ms.clear()
	inv.load_data({})
	var place := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		check(ev.ok, "a %s can be built (%s)" % [t, ev.reason])
		return b.place(t, slot, ev.y)
	var gk: String = place.call("generator", {"kind": "obj", "cx": 2, "cz": 2, "dir": 0, "level": 0})
	var near: String = place.call("floodlight", {"kind": "obj", "cx": 5, "cz": 2, "dir": 0, "level": 0})
	var far: String = place.call("floodlight", {"kind": "obj", "cx": -9, "cz": -4, "dir": 0, "level": 0})
	var fk: String = place.call("electric_fence", {"kind": "edge", "cx": 3, "cz": 5, "dir": 0, "level": 0})
	var pk: String = place.call("fire_pit", {"kind": "obj", "cx": -3, "cz": 6, "dir": 0, "level": 0})
	check(not pw.add_fuel(gk, inv), "no fuel cans, no fuel")
	inv.add("fuel", 12)
	for i in 12:
		pw.add_fuel(gk, inv)
	check(is_equal_approx(b.pieces[gk].fuel, b.GEN_TANK) and inv.count_of("fuel") == 2, "the tank takes %d cans" % int(b.GEN_TANK))
	check(main._prompt_for("gen:" + gk).contains("10/10 cans"), "generator prompt: " + main._prompt_for("gen:" + gk))
	main.day_night.restore(main.day_night.day, 12.0)
	pw.tick(0.25)
	check(not b.pieces[gk].running and not b.pieces[near].powered, "by day the generator stays off")
	# Power goes by cable (v1.8).
	check(b.connect_cable(gk, near) and b.connect_cable(gk, fk), "cables from the generator to a floodlight and the fence")
	main.day_night.restore(main.day_night.day, 22.0)
	pw.tick(0.25)
	check(b.pieces[gk].running and b.pieces[near].powered and b.pieces[near].light.visible, "at night it runs and a floodlight cabled to it lights up")
	check(not b.pieces[far].powered, "a floodlight %d m away without a cable stays dark" % int(b.pieces[far].node.global_position.distance_to(b.pieces[gk].node.global_position)))
	check(b.pieces[fk].powered, "the electric fence is live")
	var before: float = b.pieces[gk].fuel
	pw.tick(pw.FUEL_SECONDS)
	check(is_equal_approx(before - b.pieces[gk].fuel, 1.0), "a can lasts %d seconds" % int(pw.FUEL_SECONDS))
	# Shock a walker against the fence.
	var fpos: Vector3 = b.pieces[fk].node.global_position
	var w = ms.spawn("walker", fpos)
	w.global_position = fpos + Vector3(0, 0, -0.5)
	tr.tick(0.1)
	check(is_equal_approx(w.health, 100.0 - tr.SHOCK_DAMAGE), "a live fence shocks a mutant touching it (%.0f)" % w.health)
	# Run dry.
	b.pieces[gk].fuel = 0.01
	pw.tick(1.0)
	check(not b.pieces[gk].running and not b.pieces[near].powered and not b.pieces[fk].powered, "out of fuel, the power goes off")
	tr._bites.clear()
	var hp: float = w.health
	tr.tick(0.1)
	check(is_equal_approx(w.health, hp), "a dead fence doesn't shock")
	# Fire pit.
	check(main._prompt_for("fire:" + pk) == "[E] Light the fire (1 wood)", "fire pit prompt")
	inv.add("wood", 2)
	main.interact("fire:" + pk)
	check(b.pieces[pk].burn > 0.0 and b.pieces[pk].flame.visible and inv.count_of("wood") == 1, "a piece of wood lights the fire")
	w.global_position = b.pieces[pk].node.global_position
	hp = w.health
	for i in 10:
		tr.tick(0.1)
	check(w.health < hp - 10.0, "mutants walking through the fire get burned (%.0f)" % (hp - w.health))
	b.pieces[gk].fuel = 3.5
	var data: Array = b.save_data()
	b.load_data(data)
	check(is_equal_approx(b.pieces[gk].fuel, 3.5) and b.pieces[pk].burn > 50.0, "fuel and fire are saved")
	pw.tick(61.0)
	check(not b.pieces[pk].flame.visible, "the fire burns out")
	main.day_night.restore(main.day_night.day, 10.0)
	ms.clear()
	b.load_data([])


## v0.21: a turret with a range circle while placing, loading and a real fight.
func _start_turret() -> void:
	var b = main.building
	var bm = main.build_mode
	var inv = main.inventory
	b.load_data([])
	main.mutants.clear()
	inv.load_data({})
	inv.add_all({"scrap": 18, "nails": 10, "wood": 2, "ammo_9mm": 30})
	var player = main.player
	player.position = Vector3(-3, main.terrain.surface_height(-3, -10), -10)
	player.rotation.y = PI
	player.head.rotation.x = -0.5
	bm.active = true
	bm.select(b.ORDER.find("turret"))
	bm.update_preview()
	check(bm.range_ring.visible, "placing a turret shows its range circle")
	var t0: Vector3 = bm.ring_points[0]
	var c: Vector3 = bm._ghost.global_position
	check(absf(Vector2(t0.x - c.x, t0.z - c.z).length() - b.TURRET_RANGE) < 0.1, "the circle is %d m round the turret" % int(b.TURRET_RANGE))
	check(bm.status_text().contains("up to 22 m"), "the build line says the turret's reach")
	# v2.8.5: sprinklers, dew collectors and weather stations show their reach too.
	var ring_cases := {"sprinkler": 5.0, "dew_collector": 8.0, "weather_station": 40.0}
	var ring_cols := {}
	for rt in ring_cases:
		bm.select(b.ORDER.find(rt))
		bm.update_preview()
		check(bm.range_ring.visible, "placing a %s shows its reach circle" % rt)
		var rp: Vector3 = bm.ring_points[0]
		var rc: Vector3 = bm._ghost.global_position
		var rr := Vector2(rp.x - rc.x, rp.z - rc.z).length()
		check(absf(rr - float(ring_cases[rt])) < 0.1, "the %s circle is %d m round it (%.2f)" % [rt, int(ring_cases[rt]), rr])
		check(bm.status_text().contains("up to %d m" % int(ring_cases[rt])), "the build line says the %s's reach" % rt)
		ring_cols[bm.range_ring.material_override.albedo_color.to_html()] = true
	check(ring_cols.size() == 3, "each kind of circle has its own colour")
	bm.select(b.ORDER.find("wall"))
	bm.update_preview()
	check(not bm.range_ring.visible, "a wall shows no circle")
	check(not bm.status_text().contains("(the circle)"), "and its build line says nothing about one")
	bm.select(b.ORDER.find("sprinkler"))
	bm.update_preview()
	player.head.rotation.x = 1.4  # look up at the sky: no preview, no circle
	bm.update_preview()
	check(not bm.range_ring.visible, "looking at the sky hides the circle with the preview")
	player.head.rotation.x = -0.5
	bm.select(b.ORDER.find("turret"))
	bm.update_preview()
	bm.toggle()
	check(not bm.range_ring.visible, "and hides when you stop building")
	var slot := {"kind": "obj", "cx": -2, "cz": -8, "dir": 0, "level": 0}
	turret_key = b.place("turret", slot, b.evaluate("turret", slot).y)
	# v2.8.6: the hammer at a built turret / sprinkler shows its reach circle.
	bm.show_reach_of(turret_key)
	check(bm.range_ring.visible, "the hammer at a built turret shows its range circle")
	var tc: Vector3 = b.pieces[turret_key].node.global_position
	var rtp: Vector3 = bm.ring_points[0]
	check(absf(Vector2(rtp.x - tc.x, rtp.z - tc.z).length() - b.TURRET_RANGE) < 0.1, "round the built turret")
	check(main.hammer_prompt(turret_key).contains("up to 22 m"), "and the hammer prompt says its reach: " + main.hammer_prompt(turret_key))
	bm.show_reach_of("")
	check(not bm.range_ring.visible, "looking away hides the built turret's circle")
	var sslot: Dictionary = b.slot_for("sprinkler", Vector3(6, 0, -14), 0)
	var skey: String = b.place("sprinkler", sslot, b.evaluate("sprinkler", sslot).y)
	bm.show_reach_of(skey)
	var sc: Vector3 = b.pieces[skey].node.global_position
	var sp: Vector3 = bm.ring_points[0]
	check(bm.range_ring.visible and absf(Vector2(sp.x - sc.x, sp.z - sc.z).length() - 5.0) < 0.1, "a built sprinkler shows its 5 m circle")
	check(bm.range_ring.material_override.albedo_color.is_equal_approx(bm.REACH_RINGS.sprinkler[1]), "in the sprinkler's colour")
	var wslot: Dictionary = b.slot_for("wall", Vector3(-6, 0, -16), 0)
	var wkey: String = b.place("wall", wslot, b.evaluate("wall", wslot).y)
	bm.show_reach_of(wkey)
	check(not bm.range_ring.visible, "a built wall shows no circle")
	check(not main.hammer_prompt(wkey).contains("(the circle)"), "and its hammer prompt says nothing about one")
	bm.show_reach_of(skey)
	b.remove(skey)
	bm.show_reach_of(skey)
	check(not bm.range_ring.visible, "a circle goes when its piece is taken down")
	b.remove(wkey)
	# v2.8.7: placing a sprinkler shows the built sprinklers' and dew collectors' circles.
	var near_keys: Array = []
	for pos in [Vector3(4, 0, -18), Vector3(-10, 0, -20), Vector3(12, 0, -6)]:
		var ns: Dictionary = b.slot_for("sprinkler", pos, 0)
		near_keys.append(b.place("sprinkler", ns, b.evaluate("sprinkler", ns).y))
	var dws: Dictionary = b.slot_for("dew_collector", Vector3(-12, 0, -4), 0)
	var dkey: String = b.place("dew_collector", dws, b.evaluate("dew_collector", dws).y)
	var fs: Dictionary = b.slot_for("sprinkler", Vector3(-3, 0, -110), 0)
	var fkey: String = b.place("sprinkler", fs, b.evaluate("sprinkler", fs).y)
	check(near_keys.all(func(k): return k != "") and dkey != "" and fkey != "", "built three sprinklers, a dew collector and a far sprinkler")
	bm.toggle()
	bm.select(b.ORDER.find("sprinkler"))
	bm.update_preview()
	var oc_types := {}
	for oc in bm.other_centres:
		oc_types[oc[1]] = int(oc_types.get(oc[1], 0)) + 1
	check(bm.other_rings.visible and oc_types.get("sprinkler", 0) == 3 and oc_types.get("dew_collector", 0) == 1, "placing a sprinkler shows the 3 built sprinklers' and the dew collector's circles: %s" % str(oc_types))
	check(not oc_types.has("turret"), "but not the turret's")
	var far_shown: bool = bm.other_centres.any(func(oc): return (oc[0] as Vector3).distance_to(b.pieces[fkey].node.global_position) < 0.1)
	check(not far_shown, "a sprinkler 100 m off gets no circle")
	check(bm.other_rings.multimesh.visible_instance_count == 4 * bm.OTHER_DASHES, "%d dashes for 4 circles" % bm.other_rings.multimesh.visible_instance_count)
	var dew_i := 0
	for i in bm.other_centres.size():
		if bm.other_centres[i][1] == "dew_collector":
			dew_i = i
	var dc: Vector3 = b.pieces[dkey].node.global_position
	var dp: Vector3 = bm.other_centres[dew_i][2]
	check(absf(Vector2(dp.x - dc.x, dp.z - dc.z).length() - 8.0) < 0.1, "the dew collector's circle is 8 m round it")
	check((bm.other_centres[dew_i][3] as Color).g > (bm.other_centres[1 if dew_i == 0 else 0][3] as Color).g, "in a teal, not the sprinkler's blue")
	b.remove(near_keys[2])
	bm.update_preview()
	check(bm.other_centres.size() == 3, "a sprinkler taken down loses its circle at once (%d)" % bm.other_centres.size())
	bm.select(b.ORDER.find("dew_collector"))
	bm.update_preview()
	check(bm.other_centres.size() == 3, "placing a dew collector shows the sprinklers' and dew collector's circles too")
	bm.select(b.ORDER.find("turret"))
	bm.update_preview()
	check(bm.other_centres.size() == 1 and bm.other_centres[0][1] == "turret", "placing a turret shows only the built turret's circle")
	bm.select(b.ORDER.find("wall"))
	bm.update_preview()
	check(not bm.other_rings.visible, "a wall shows no built circles")
	bm.select(b.ORDER.find("sprinkler"))
	bm.update_preview()
	bm.toggle()
	check(not bm.other_rings.visible, "and they hide when you stop building")
	# v2.8.8: the build line counts the squares a new sprinkler would add.
	var s0: Vector3 = b.pieces[near_keys[0]].node.global_position
	var on_top: Vector2i = bm.count_squares("sprinkler", s0)
	check(on_top.x == 0 and on_top.y == bm.Water.spray_cells(s0).size(), "a sprinkler on top of a built one adds no new squares (%s)" % str(on_top))
	var lone := Vector3(60, 0, 60)
	var lone_n: Vector2i = bm.count_squares("sprinkler", lone)
	check(lone_n.y == 0 and lone_n.x == bm.Water.spray_cells(lone).size() and lone_n.x > 0, "one far from the others waters only new squares (%s)" % str(lone_n))
	var half: Vector2i = bm.count_squares("sprinkler", s0 + Vector3(4, 0, 0))
	check(half.x > 0 and half.y > 0, "one 4 m from a built one shares some squares (%s)" % str(half))
	var dc0: Vector3 = b.pieces[dkey].node.global_position
	var dew_n: Vector2i = bm.count_squares("dew_collector", dc0)
	check(dew_n.x == 0 and dew_n.x + dew_n.y == bm.Weather.cells_within(Vector2(dc0.x, dc0.z), bm.Weather.DEW_R).size(), "a dew collector counts its 8 m of squares (%s)" % str(dew_n))
	check(bm.count_squares("sprinkler", dc0 + Vector3(9, 0, 0)).y > 0, "a sprinkler at the dew collector's edge counts its squares as already watered")
	check(bm.count_squares("turret", s0) == Vector2i(-1, -1), "a turret counts no squares")
	bm.toggle()
	bm.select(b.ORDER.find("sprinkler"))
	bm.update_preview()
	check(bm.status_text().contains("Waters %d squares" % (bm.square_counts.x + bm.square_counts.y)), "the build line counts the squares: " + bm.status_text().get_slice("\n", 2))
	var before_n: int = bm.square_counts.x
	var ps: Dictionary = b.slot_for("sprinkler", bm._ghost.global_position, 0)
	var pkey: String = b.place("sprinkler", ps, b.evaluate("sprinkler", ps).y)
	bm.update_preview()
	check(pkey != "" and bm.square_counts.x < before_n, "after building one there, the same spot adds fewer new squares (%d, was %d)" % [bm.square_counts.x, before_n])
	b.remove(pkey)
	bm.select(b.ORDER.find("wall"))
	bm.update_preview()
	check(not bm.status_text().contains("squares"), "a wall's build line counts no squares")
	bm.toggle()
	# v2.8.9: the hammer at a built sprinkler counts the squares only it waters.
	var far_own: Vector2i = bm.own_squares(fkey)
	check(far_own.y == 0 and far_own.x == bm.Water.spray_cells(b.pieces[fkey].node.global_position).size(), "a lone built sprinkler waters only its own squares (%s)" % str(far_own))
	check(main.hammer_prompt(fkey).contains("no other waters them"), "and the hammer says so: " + main.hammer_prompt(fkey).get_slice("\n", 1))
	var tslot: Dictionary = b.slot_for("sprinkler", b.pieces[fkey].node.global_position + Vector3(4, 0, 0), 0)
	var tkey: String = b.place("sprinkler", tslot, b.evaluate("sprinkler", tslot).y)
	var shared: Vector2i = bm.own_squares(fkey)
	check(tkey != "" and shared.x > 0 and shared.y > 0, "a sprinkler built 4 m away shares some of its squares (%s)" % str(shared))
	check(main.hammer_prompt(fkey).contains("%d only by it, %d by another too" % [shared.x, shared.y]), "the hammer prompt splits the count: " + main.hammer_prompt(fkey).get_slice("\n", 1))
	check(shared.x + shared.y == far_own.x, "the total stays the same")
	var dup: Dictionary = b.slot_for("sprinkler", b.pieces[fkey].node.global_position + Vector3(0, 0, 4), 0)
	var dupkey: String = b.place("sprinkler", dup, b.evaluate("sprinkler", dup).y)
	check(dupkey != "" and bm.own_squares(fkey).y > shared.y, "another neighbour takes more of its squares (%s)" % str(bm.own_squares(fkey)))
	b.remove(tkey)
	b.remove(dupkey)
	check(bm.own_squares(fkey) == far_own, "taking the neighbours down gives its squares back at once")
	check(bm.own_squares(dkey).x >= 0 and main.hammer_prompt(dkey).contains("Waters %d squares" % bm.Weather.cells_within(Vector2(dc0.x, dc0.z), bm.Weather.DEW_R).size()), "a built dew collector counts its squares too: " + main.hammer_prompt(dkey).get_slice("\n", 1))
	check(bm.own_squares(turret_key) == Vector2i(-1, -1) and not main.hammer_prompt(turret_key).contains("squares"), "a turret's hammer prompt counts no squares")
	for k in near_keys.slice(0, 2) + [dkey, fkey]:
		b.remove(k)
	check(main._prompt_for("turret:" + turret_key).contains("0/%d rounds, EMPTY" % b.TURRET_AMMO), "turret prompt: " + main._prompt_for("turret:" + turret_key))
	main.interact("turret:" + turret_key)
	check(b.pieces[turret_key].ammo == 30 and inv.count_of("ammo_9mm") == 0, "E loads your 9mm rounds into it")
	var data: Array = b.save_data()
	b.load_data(data)
	turret_key = b.slot_key(slot)
	check(b.pieces[turret_key].ammo == 30, "its rounds are saved")
	var tp: Vector3 = b.pieces[turret_key].node.global_position
	turret_near = main.mutants.spawn("walker", tp + Vector3(4, 0, -11))
	turret_near.set_physics_process(false)
	turret_far = main.mutants.spawn("walker", tp + Vector3(-10, 0, 28))
	turret_far.set_physics_process(false)
	player.position = Vector3(20, main.terrain.surface_height(20, 20), 20)


## v0.22: cash per wave and the shop terminal.
func _test_shop() -> void:
	var sh = main.shop
	var ui = main.shop_ui
	var inv = main.inventory
	var Waves = load("res://scripts/waves.gd")
	sh.cash = sh.START_CASH
	check(main._prompt_for("shop") == "[E] Use the shop terminal   ($%d)" % sh.START_CASH, "the terminal by the flag: " + main._prompt_for("shop"))
	main.interact("shop")
	check(ui.is_open() and ui._cash.text == "Cash: $%d" % sh.START_CASH, "E opens the shop with your cash")
	var water: int = sh.CATALOG.map(func(e): return e.name).find("3 water bottles")
	var rifle: int = sh.CATALOG.map(func(e): return e.name).find("Hunting rifle")
	check(ui._buttons[rifle].disabled and not ui._buttons[water].disabled, "things you can't afford are greyed out")
	inv.load_data({})
	ui.buy(water)
	check(inv.count_of("water") == 3 and sh.cash == sh.START_CASH - 15, "buying 3 water bottles for $15")
	check(sh.buy(rifle, inv) == null and inv.count_of("rifle") == 0, "no rifle without $380")
	ui.close()
	check(not ui.is_open(), "the shop closes")
	# Cash for a night.
	var c: Dictionary = Waves.cash_for({"wave": 3, "bounty": 50, "pieces": 10, "lost": 2, "cleared": false})
	check(c.cash == 50 + 55 + 48 and c.cash_base == 48, "a night pays kills + survival + base condition ($%d)" % c.cash)
	check(Waves.cash_for({"wave": 3, "bounty": 50, "pieces": 10, "lost": 2, "cleared": true}).cash == int(round(153 * 1.25)), "clearing the whole wave pays a quarter more")
	check(Waves.cash_for({"wave": 1, "bounty": 0, "pieces": 0, "lost": 0, "cleared": false}).cash == 35, "even with no base, surviving pays")
	# A real (short) wave.
	var wv = main.waves
	main.mutants.clear()
	main.day_night.restore(main.day_night.day, 21.0)
	wv.start_wave()
	for i in 40:
		wv._process(1.0)
	var size: int = wv.hunters().size()
	var bounty := 0
	for m in wv.hunters():
		bounty += wv.BOUNTY[m.type]
		m.take_hit(9999.0, m.global_position, Vector3.FORWARD)
	var before: int = sh.cash
	var ended := []
	wv.wave_ended.connect(func(s): ended.append(s), CONNECT_ONE_SHOT)
	wv._process(0.1)
	check(ended.size() == 1 and ended[0].cash_kills == bounty and sh.cash == before + ended[0].cash, "clearing wave %d (%d mutants) pays $%d" % [wv.wave, size, ended[0].get("cash", 0)])
	check(Waves.summary_lines(ended[0])[-1] == "Cash earned: $%d" % ended[0].cash, "the summary shows the cash")
	main.hud._process(0.0)
	check(main.hud.clock.text.begins_with("$%d" % sh.cash), "the HUD shows your cash: " + main.hud.clock.text.split("\n")[0])
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	var cash: int = sh.cash
	sh.cash = 0
	main.apply_save_data(data)
	check(sh.cash == cash, "cash is saved")
	data.erase("shop")
	main.apply_save_data(data)
	check(sh.cash == sh.START_CASH + 40 * wv.wave, "older saves get pay for the nights already survived")
	main.day_night.restore(main.day_night.day, 10.0)
	inv.load_data({})


## v0.23: landing pad, drone orders and flights, blueprints unlocking builds.
func _test_drone() -> void:
	var sh = main.shop
	var dr = main.drone
	var b = main.building
	var bm = main.build_mode
	var ui = main.shop_ui
	b.load_data([])
	main.loot.load_data({})
	sh.unlocked = {}
	sh.cash = 1000
	dr.load_data({})
	check(not sh.is_unlocked("turret", b.PIECES) and sh.is_unlocked("wall", b.PIECES), "turrets need a blueprint, walls don't")
	var player = main.player
	player.position = Vector3(-3, main.terrain.surface_height(-3, -10), -10)
	player.rotation.y = PI
	player.head.rotation.x = -0.5
	main.inventory.load_data({})
	main.inventory.add_all({"scrap": 40, "nails": 20, "wood": 6})
	bm.active = true
	bm.select(b.ORDER.find("turret"))
	bm.update_preview()
	check(not bm.can_build and bm.reason.begins_with("Locked"), "a locked piece can't be built: " + bm.reason)
	bm.toggle()
	var bp: int = sh.DRONE.map(func(e): return e.name).find("Blueprint: Auto-turret")
	var wood: int = sh.DRONE.map(func(e): return e.name).find("40 wood")
	check(not sh.can_order(bp), "no drone orders without a landing pad")
	var slot := {"kind": "obj", "cx": 6, "cz": 6, "dir": 0, "level": 0}
	var ev: Dictionary = b.evaluate("landing_pad", slot)
	check(ev.ok, "a landing pad can be built (%s)" % ev.reason)
	b.place("landing_pad", slot, ev.y)
	ui.open()
	ui.show_page(true)
	check(not ui.drone_buttons[bp].disabled and ui._drone_note.text.begins_with("Orders are flown"), "with a pad the drone page opens up")
	ui.order(bp)
	check(sh.cash == 850 and sh.blueprint_owned("bp_turret") and not sh.can_order(bp), "ordering a blueprint ($150), only once")
	ui.order(wood)
	ui.close()
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	# Fly it for real (in big steps).
	var got := []
	dr.delivered.connect(func(items, pos): got.append(items.duplicate()), CONNECT_ONE_SHOT)
	var t := 0.0
	dr._process(0.1)
	check(dr.phase == "in", "the drone takes off with both orders")
	while dr.phase != "idle" and t < 60.0:
		dr._process(0.1)
		t += 0.1
	check(got.size() == 1 and got[0].has("wood"), "it arrives and lowers a parcel (%.0f s)" % t)
	check(sh.unlocked.has("turret"), "the blueprint is learned on delivery")
	check(main.loot.drops.size() == 1 and main.loot.drops.values()[0].items.get("wood", 0) == 40, "the wood is in a bag on the pad")
	check(sh.is_unlocked("turret", b.PIECES), "now turrets can be built")
	# A parcel still in the air is saved.
	main.loot.load_data({})
	main.apply_save_data(data)
	check(dr.orders.size() == 2 and not sh.unlocked.has("turret"), "orders not yet delivered are saved")
	dr.finish_now()
	check(sh.unlocked.has("turret") and main.loot.drops.size() == 1, "and delivered after loading")
	data.erase("shop")
	main.apply_save_data(data)
	check(sh.unlocked.has("sandbags") and sh.unlocked.has("electric_fence"), "older saves keep every build")
	var sb := {"kind": "edge", "cx": 4, "cz": 6, "dir": 0, "level": 0}
	var sk: String = b.place("sandbags", sb, b.evaluate("sandbags", sb).y)
	check(b.max_hp(b.pieces[sk]) == 900.0, "a sandbag wall has 900 hit points")
	b.load_data([])
	main.loot.load_data({})
	dr.load_data({})
	main.inventory.load_data({})


## Feedback (v1.14): the workbench and chest screens fit a 1280x720 window,
## and the recipes (or chest slots) scroll when there isn't room for them all.
func _test_screen_fit() -> void:
	var ui = main.inventory_ui
	var Items = main.Items
	ui.close()
	ui.window_height_override = 720.0
	ui.open_bench("x")
	check(ui.panel_height() <= 720.0, "the workbench screen fits a 720 px window (%d px)" % ui.panel_height())
	check(not ui.list_fits() and ui._help.text.contains("scrolls the recipes"), "the recipes scroll there, and the help line says so")
	var inside := 0
	for id in ui._recipe_buttons:
		if ui._recipe_scroll.is_ancestor_of(ui._recipe_buttons[id]):
			inside += 1
	check(inside == Items.RECIPES.size(), "every recipe is in the scroll list (%d)" % inside)
	ui.close()
	ui.window_height_override = 1200.0
	ui.open_bench("x")
	check(ui.list_fits() and not ui._help.text.contains("scrolls"), "a tall window shows every recipe without scrolling")
	ui.close()
	ui.window_height_override = 720.0
	var Inventory = load("res://scripts/inventory.gd")
	var big = Inventory.new(ui.MAX_CHEST)
	big.add_all({"ammo_9mm": 90, "shells": 20, "cement": 4})  # wrapped three-line labels
	ui.open_chest("x", big)
	check(ui.panel_height() <= 720.0, "the biggest chest screen fits a 720 px window too (%d px)" % ui.panel_height())
	ui.close()
	ui.open()
	check(ui.panel_height() <= 720.0, "the plain inventory fits as well")
	ui.close()
	ui.window_height_override = 0.0


## v0.24: base upgrades (zone, storage, workbench tiers, radio) and medkits.
func _test_upgrades() -> void:
	var sh = main.shop
	var b = main.building
	var ui = main.inventory_ui
	var inv = main.inventory
	var Items = main.Items
	main.apply_save_data(JSON.parse_string(JSON.stringify(main.collect_save_data())))
	for id in sh.upgrades:
		sh.upgrades[id] = 0
	main.apply_upgrades()
	sh.cash = 3000
	b.load_data([])
	inv.load_data({})
	inv.add_all({"scrap": 30, "wood": 10, "nails": 20, "cloth": 4})
	ui.open_bench("x")
	check(ui._recipe_buttons.shotgun.disabled and ui._recipe_buttons.shotgun.text.contains("tier 2"), "a new workbench can't make a shotgun yet")
	ui.craft("shotgun")
	check(inv.count_of("shotgun") == 0, "no shotgun from a tier 1 bench")
	ui.close()
	check(sh.buy_upgrade("bench") and ui.bench_tier == 2 and sh.cash == 2800, "workbench tier 2 for $200")
	ui.open_bench("x")
	ui.craft("shotgun")
	check(inv.count_of("shotgun") == 1, "now it makes a shotgun")
	check(ui._recipe_buttons.rifle.disabled, "the rifle needs tier 3")
	ui.close()
	# Zone.
	var far := {"kind": "cell", "cx": 14, "cz": 0, "dir": 0, "level": 0}
	check(not b.in_zone("foundation", far), "29 m out is outside the starting zone")
	sh.buy_upgrade("zone")
	check(b.zone_radius == 34.0 and b.in_zone("foundation", far) and main.base_zone.radius == 34.0, "a bigger zone: 34 m")
	check(main.base_zone.get_child_count() == 3, "the stakes moved out")
	sh.buy_upgrade("zone")
	check(b.zone_radius == 42.0 and sh.next_level("zone").is_empty() and not sh.can_upgrade("zone"), "42 m is the biggest")
	# Storage.
	var cs := {"kind": "obj", "cx": -5, "cz": 5, "dir": 0, "level": 0}
	var ck: String = b.place("chest", cs, b.evaluate("chest", cs).y)
	check(b.storage_of(ck).slots.size() == 20, "chests start with 20 slots")
	sh.buy_upgrade("storage")
	check(b.storage_of(ck).slots.size() == 30, "a storage upgrade grows every chest to 30")
	b.storage_of(ck).slots[27] = {"item": "wood", "count": 5}
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	main.apply_save_data(data)
	check(b.storage_of(ck).count_of("wood") == 5 and sh.upgrades.storage == 1 and b.zone_radius == 42.0, "upgrades and big chests are saved")
	main.interact("chest:" + ck)
	check(ui._chest_buttons[29].visible and not ui._chest_buttons[30].visible, "the chest screen shows 30 slots")
	ui.close()
	# Radio.
	var wv = main.waves
	sh.buy_upgrade("radio")
	check(sh._radio.visible, "a radio sits on the terminal")
	main.hud.banner.text = ""
	wv.on_dusk(1)
	var preview: Array = wv.preview_next()
	check(main.hud.banner.text.begins_with("Radio: wave %d tonight" % (wv.wave + 1)), "at dusk the radio says what is coming: " + main.hud.banner.text)
	main.day_night.restore(main.day_night.day, 21.0)
	wv.start_wave()
	check(wv.queue == preview, "and it is right")
	wv.end_wave(true)
	main.mutants.clear()
	main.day_night.restore(main.day_night.day, 10.0)
	# Medkit.
	inv.load_data({})
	inv.add("medkit", 1)
	main.survival.health = 20.0
	inv.selected = 0
	main.use_selected()
	check(is_equal_approx(main.survival.health, 90.0), "a medkit heals 70")
	data.shop.erase("upgrades")
	main.apply_save_data(data)
	check(ui.bench_tier == 3, "older saves keep every recipe (tier 3 bench)")
	b.load_data([])
	inv.load_data({})


## v1.0: difficulty levels and first-time hints.
func _test_difficulty_and_hints() -> void:
	var Waves = load("res://scripts/waves.gd")
	var rng := RandomNumberGenerator.new()
	check(game.difficulty == "normal" and game.diff("waves") == 1.0, "the default difficulty is normal")
	check(Waves.wave_mix(5, rng, game.DIFFICULTIES.hard.waves).size() == 17 and Waves.wave_mix(5, rng, game.DIFFICULTIES.easy.waves).size() == 8, "hard waves are bigger, easy ones smaller (night 5: 17 / 12 / 8)")
	game.difficulty = "easy"
	main.survival.health = 100.0
	main._on_player_hit(10.0, main.player.global_position)
	check(is_equal_approx(main.survival.health, 94.0), "on easy a 10 damage claw does 6")
	check(game.save_game("test") and game.read_slot("test").get("difficulty", "") == "easy", "the difficulty is saved with the game")
	game.delete_slot("test")
	game.difficulty = "normal"
	main.survival.health = 100.0
	var s = root.get_node("Settings")
	var was: bool = s.hints
	s.hints = true
	s.hints_seen = []
	main.hud._hint_queue.clear()
	main.hud._hint_time = 0.0
	check(main.hints.show_hint("gun") and main.hud.hint_box.visible and main.hud._hint_label.text.contains("reload"), "a first-time hint shows: " + main.hud._hint_label.text)
	check(not main.hints.show_hint("gun"), "only the first time")
	main.hud._hint_time = 0.0
	main.hints.show_hint("build")
	main.hints.show_hint("hammer")
	check(main.hud._hint_queue.size() == 1, "hints wait their turn (%s)" % str(main.hud._hint_queue))
	s.hints = false
	check(not main.hints.show_hint("mutant"), "no hints when they are turned off")
	s.hints = was
	s.hints_seen = []
	s.save_settings()
	# The temporary test box.
	if main.test_box:
		main.shop.cash = 0
		main.interact("testbox")
		check(main.inventory_ui.is_open() and main.test_storage.count_of("rifle") == 1 and main.test_storage.count_of("wood") == 20, "the test box holds a stack of every item")
		check(main.shop.cash == main.TEST_CASH, "and tops the cash up to $%d" % main.TEST_CASH)
		main.test_storage.transfer(0, main.inventory)
		main._check_station_reach()
		check(main.inventory_ui.is_open(), "it doesn't close by itself")
		main.inventory_ui.close()
		main.inventory.load_data({})
	# Controls page in the pause menu.
	main.pause_menu.open()
	main.pause_menu.show_page("controls")
	check(main.pause_menu._col.get_child(1) is GridContainer and main.pause_menu._col.get_child(1).get_child_count() == main.pause_menu.CONTROLS.size() * 2, "the pause menu lists the controls")
	main.pause_menu.resume()
	# Graphics quality.
	var q: int = s.quality
	s.set_value("quality", 0)
	check(not main.sun.shadow_enabled and main.player.camera.far < 500.0 and main.get_viewport().scaling_3d_scale < 1.0, "low quality: no sun shadows, shorter view, lower render scale")
	s.set_value("quality", 2)
	check(main.sun.shadow_enabled and main.player.camera.far == 900.0 and main.get_viewport().msaa_3d == Viewport.MSAA_2X, "high quality: shadows, full view, anti-aliasing")
	s.set_value("quality", q)


func _start_spitter() -> void:
	var player = main.player
	var py: float = main.terrain.surface_height(8, -8)
	player.position = Vector3(8, py, -8)
	player.velocity = Vector3.ZERO
	main.survival.health = 100.0
	chase_walker = main.mutants.spawn("spitter", Vector3(8, 0, -21))
	chase_walker.make_hunter(Vector3.ZERO)
	chase_walker.rotation.y = PI


## A wave mutant smells you behind a wall and breaks through it. You are shut
## in a 2 x 2 m box (since v1.10 they walk round a lone wall); the wall facing
## it is the weak one, so that is the way in.
func _start_break_in() -> void:
	var b = main.building
	var player = main.player
	var slot := {"kind": "edge", "cx": 0, "cz": -2, "dir": 0, "level": 0}
	break_wall = b.place("wall", slot, b.evaluate("wall", slot).y, false, 0, 60.0)
	for e in b.cell_edges(0, -2, 0):
		if b.slot_key(e) != break_wall:
			b.place("wall", e, b.evaluate("wall", e).y)
	player.position = Vector3(1, main.terrain.surface_height(1, -3.45), -3.45)
	player.velocity = Vector3.ZERO
	main.survival.health = 100.0
	chase_walker = main.mutants.spawn("walker", Vector3(1, 0, -12))
	chase_walker.make_hunter(Vector3.ZERO)
	chase_walker.rotation.y = PI


## Real chase over many frames: it walks up to the player and claws.
func _start_chase() -> void:
	var ms = main.mutants
	var player = main.player
	main.day_night.restore(main.day_night.day, 10.0)
	var py: float = main.terrain.surface_height(8, -8)
	player.position = Vector3(8, py, -8)
	player.velocity = Vector3.ZERO
	main.survival.health = 100.0
	chase_walker = ms.spawn("walker", Vector3(8, 0, -20))
	chase_walker.rotation.y = PI


func _start_ramp_walk() -> void:
	var b = main.building
	var player = main.player
	var slot := {"kind": "cell", "cx": 3, "cz": 4, "dir": 0, "level": 0}
	var ev: Dictionary = b.evaluate("ramp", slot)
	check(ev.ok, "ramp fits on the sand (%s)" % ev.reason)
	b.place("ramp", slot, ev.y)
	ramp_base = ev.y
	ramp_top = -INF
	player.position = Vector3(7, main.terrain.surface_height(7, 11.5) + 0.05, 11.5)
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	Input.action_press("move_forward")


var pit_center := Vector3.ZERO


## v1.1: deformable ground and the shovel (the parts that need no physics steps).
func _test_digging() -> void:
	var t = main.terrain
	var b = main.building
	var inv = main.inventory
	var Items = load("res://scripts/items.gd")
	var Shop = load("res://scripts/shop.gd")
	check(Items.ITEMS.has("shovel") and Items.ITEMS.has("sand"), "shovel and sand are items")
	check(Items.RECIPES.has("shovel") and Items.recipe_tier("shovel") == 1, "the workbench makes a shovel")
	check(Shop.CATALOG.map(func(e): return e.name).has("Shovel"), "the shop sells a shovel")
	main.open_test_box()
	check(main.test_storage.count_of("shovel") == 1 and main.test_storage.count_of("sand") == 20, "the test box has a shovel and sand")
	main.inventory_ui.close()
	check(t.has_node("Ground_0_0") and t.has_node("Ground_5_5"), "the base area is a grid of ground chunks")
	# The fine grid sampler matches its own vertices and the old ground.
	check(absf(t.surface_height(12.0, -12.0) - t.vertex_height(60, 36)) < 0.001, "height at a grid point is the vertex height")
	check(absf(t.surface_height(12.5, -12.5) - t.BASE_HEIGHT) < 0.01, "the base clearing is still flat (%.3f)" % t.surface_height(12.5, -12.5))
	check(t.dig_blocked(100.0, 0.0) != "" and t.dig_blocked(12.5, -12.5) == "", "you can only dig near the base")
	check(t.dig_blocked(main.shop.position.x, main.shop.position.z) != "", "not under the shop terminal")
	check(t.dig_blocked(0.2, 0.2) != "", "not under the flag")
	inv.load_data({})
	inv.add("shovel", 1)
	inv.selected = 0
	check(main.holding_shovel(), "holding the shovel")
	var p := Vector3(12.5, 0, -12.5)
	var h0: float = t.surface_height(p.x, p.z)
	check(main.dig_at(p) == "" and inv.count_of("sand") == 1, "a dig gives a bag of sand")
	check(absf(t.surface_height(p.x, p.z) - (h0 - t.DIG_STEP)) < 0.001, "and lowers the cell %.2f m" % t.DIG_STEP)
	for i in 3:
		main.dig_at(p)
	check(absf(t.cell_depth(t.dig_cell(p.x, p.z)) - 1.0) < 0.001 and inv.count_of("sand") == 4, "four digs make a 1 m hole and 4 sand")
	check(main.dig_at(p, true) == "" and inv.count_of("sand") == 3, "filling uses a bag of sand")
	check(absf(t.surface_height(p.x, p.z) - (h0 - 0.75)) < 0.001, "and raises the cell back up")
	inv.remove("sand", 3)
	check(main.dig_at(p, true) != "", "no filling without sand")
	# Bedrock (solid stone above it needs the pickaxe).
	for i in 30:
		main.dig_at(p, false, "pickaxe")
	var sand_at_bottom: int = inv.count_of("sand")
	check(t.at_bedrock(p.x, p.z) and absf(t.cell_depth(t.dig_cell(p.x, p.z)) - t.BEDROCK) < 0.001, "bedrock stops the shovel %.0f m down" % t.BEDROCK)
	check(main.dig_at(p, false, "pickaxe").begins_with("Bedrock") and inv.count_of("sand") == sand_at_bottom, "no sand from bedrock")
	# A row of single digs makes a level trench.
	t.load_data({})
	for x in [8.5, 9.5, 10.5]:
		main.dig_at(Vector3(x, 0, -4.5))
	var c: Array = t.cell_corners(t.dig_cell(9.5, -4.5))
	check(absf(c.max() - c.min()) < 0.001 and absf(c[0] - (h0 - t.DIG_STEP)) < 0.001, "a row of digs makes a level trench")
	# Piling sand stops at the limit.
	inv.add("sand", 20)
	var piled := 0
	for i in 12:
		if main.dig_at(Vector3(10.5, 0, -8.5), true) == "":
			piled += 1
	check(piled == int(t.MAX_RAISE / t.DIG_STEP), "sand piles up to %.0f m (%d fills)" % [t.MAX_RAISE, piled])
	# Prompt when looking at the ground.
	var player = main.player
	player.position = Vector3(20.5, t.surface_height(20.5, -10.0), -10.0)
	player.rotation.y = 0.0
	player.head.rotation.x = -0.9
	player.head.position.y = player.EYE_HEIGHT
	var prompt: String = main.shovel_prompt()
	check(prompt.begins_with("Sand") and "[LMB] Dig" in prompt, "shovel prompt: " + prompt.replace("\n", " / "))
	main._update_dig_marker()
	check(main._dig_marker.visible, "a marker shows the cell the shovel will dig")
	check(main.hints.HINTS.has("shovel"), "there is a first-time hint for the shovel")
	# Saved as height deltas.
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	check(data.has("terrain") and data.terrain.deltas.size() > 0, "dug ground goes in the save (%d numbers)" % data.terrain.deltas.size())
	var before: float = t.surface_height(9.5, -4.5)
	t.load_data({})
	check(absf(t.surface_height(9.5, -4.5) - h0) < 0.001, "cleared")
	main.apply_save_data(data)
	check(absf(t.surface_height(9.5, -4.5) - before) < 0.002, "dug ground is loaded")
	data.erase("terrain")
	main.apply_save_data(data)
	check(absf(t.surface_height(9.5, -4.5) - h0) < 0.001, "older saves load flat ground")
	# Undermining: a wall on the sand falls when the ground next to it is dug out.
	b.load_data([])
	var wall_slot := {"kind": "edge", "cx": 8, "cz": -4, "dir": 0}  # x 16..18 along z = -8
	b.place("wall", wall_slot, b.evaluate("wall", wall_slot).y)
	var wkey: String = b.slot_key(wall_slot)
	var chest_slot := {"kind": "obj", "cx": 10, "cz": -4, "dir": 0}  # x 20..22, z -8..-6
	b.place("chest", chest_slot, b.evaluate("chest", chest_slot).y)
	var ckey: String = b.slot_key(chest_slot)
	var far_slot := {"kind": "edge", "cx": 8, "cz": -10, "dir": 0}
	b.place("wall", far_slot, b.evaluate("wall", far_slot).y)
	main.dig_at(Vector3(16.5, 0, -8.5))
	check(b.pieces.has(wkey), "one dig next to a wall is fine")
	for i in 3:
		main.dig_at(Vector3(16.5, 0, -8.5))
		main.dig_at(Vector3(17.5, 0, -8.5))
	check(not b.pieces.has(wkey), "a wall falls when the sand under it is dug out")
	check(b.pieces.has(b.slot_key(far_slot)), "a wall further away stands")
	var cy: float = b.pieces[ckey].y
	main.dig_at(Vector3(20.5, 0, -7.5))
	check(b.pieces[ckey].y < cy - 0.1, "a chest on the sand settles into the hole (%.2f -> %.2f)" % [cy, b.pieces[ckey].y])
	# A foundation with a wall and a floor on top: dig it out and all of it comes down.
	b.load_data([])
	var f_slot := {"kind": "cell", "cx": 9, "cz": 3, "dir": 0}  # x 18..20, z 6..8
	b.place("foundation", f_slot, b.evaluate("foundation", f_slot).y)
	var fw_slot := {"kind": "edge", "cx": 9, "cz": 3, "dir": 0}
	b.place("wall", fw_slot, b.evaluate("wall", fw_slot).y)
	var up_slot := {"kind": "cell", "cx": 9, "cz": 3, "dir": 0, "level": 1}
	b.place("floor", up_slot, b.evaluate("floor", up_slot).y)
	check(b.pieces.size() == 3, "foundation, wall and floor built")
	for i in 4:
		for cell in [Vector3(18.5, 0, 6.5), Vector3(19.5, 0, 6.5), Vector3(18.5, 0, 7.5), Vector3(19.5, 0, 7.5)]:
			main.dig_at(cell)
	check(b.pieces.size() == 3, "a foundation takes 1 m of digging under it")
	for i in 4:
		for cell in [Vector3(18.5, 0, 6.5), Vector3(19.5, 0, 6.5), Vector3(18.5, 0, 7.5), Vector3(19.5, 0, 7.5)]:
			main.dig_at(cell)
	check(b.pieces.is_empty(), "dug out further, it falls with everything on it (%d left)" % b.pieces.size())
	# A bag dropped in a hole settles to the bottom.
	t.load_data({})
	var bag: String = main.loot.spawn_drop({"wood": 1}, Vector3(26.5, t.surface_height(26.5, 4.5), 4.5))
	main.dig_at(Vector3(26.5, 0, 4.5))
	check(absf(main.loot.drops[bag].node.position.y - t.surface_height(26.5, 4.5)) < 0.001, "a dropped bag settles into the hole")
	main.loot.set_drop_items(bag, {})
	# Physics next: a 2 m wide, 1 m deep pit for the player to fall into.
	pit_center = Vector3(14.0, 0, 10.0)
	for i in 4:
		for o in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
			main.dig_at(Vector3(pit_center.x + o.x, 0, pit_center.z + o.y))
	player.position = Vector3(pit_center.x, h0 + 0.2, pit_center.z)
	player.velocity = Vector3.ZERO
	player.head.rotation.x = 0.0


## v1.1, after some physics frames: the new ground collides where it is drawn.
func _check_digging() -> void:
	var t = main.terrain
	var player = main.player
	var bottom: float = t.surface_height(pit_center.x, pit_center.z)
	check(absf(bottom - (t.BASE_HEIGHT - 1.0)) < 0.01, "the pit is 1 m deep (%.2f)" % bottom)
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(pit_center.x + 0.3, 50, pit_center.z - 0.2), Vector3(pit_center.x + 0.3, -50, pit_center.z - 0.2), 1, [player.get_rid()])
	var hit := space.intersect_ray(q)
	check(not hit.is_empty() and hit.collider == t and absf(hit.position.y - t.surface_height(pit_center.x + 0.3, pit_center.z - 0.2)) < 0.01, "collision follows the dug ground")
	check(player.is_on_floor() and absf(player.position.y - bottom) < 0.1, "you fall into the pit and stand on its floor (y %.2f)" % player.position.y)
	main.inventory.add("sand", 1)
	main.dig_at(Vector3(pit_center.x - 0.5, 0, pit_center.z - 0.5), true)
	main.dig_at(Vector3(pit_center.x + 0.5, 0, pit_center.z - 0.5), true)
	check(player.position.y >= t.surface_height(player.position.x, player.position.z) - 0.001, "filling under you lifts you out of the sand")
	t.load_data({})
	main.building.load_data([])
	main.inventory.load_data({})
	main.player.position = main.player.spawn_point


var pit_walker: Node
var deep_walker: Node
var nav_walker: Node
var nav_inside := Vector3.ZERO


## A ring of walls round squares cx0..cx0+2, cz0..cz0+2 (6 x 6 m), with a
## doorway in the middle of the south side. Returns {"door", "east" (middle of
## the east side), "walls": [keys]}.
func _nav_box(cx0: int, cz0: int, door_open: bool, foundations := false) -> Dictionary:
	var b = main.building
	var out := {"walls": []}
	if foundations:
		for dz in 3:
			for dx in 3:
				var f := {"kind": "cell", "cx": cx0 + dx, "cz": cz0 + dz, "dir": 0, "level": 0}
				b.place("foundation", f, b.evaluate("foundation", f).y)
	for k in 3:
		var sides := [
			{"kind": "edge", "cx": cx0 + k, "cz": cz0, "dir": 0, "level": 0},
			{"kind": "edge", "cx": cx0 + k, "cz": cz0 + 3, "dir": 0, "level": 0},
			{"kind": "edge", "cx": cx0, "cz": cz0 + k, "dir": 1, "level": 0},
			{"kind": "edge", "cx": cx0 + 3, "cz": cz0 + k, "dir": 1, "level": 0},
		]
		for i in 4:
			var e: Dictionary = sides[i]
			var door: bool = i == 1 and k == 1
			var key: String = b.place("doorway" if door else "wall", e, b.evaluate("wall", e).y, door and door_open)
			if door:
				out.door = key
			else:
				out.walls.append(key)
			if i == 3 and k == 1:
				out.east = key
	return out


## v1.10: the nav grid and its flow fields (worked out on the spot, no physics).
func _test_nav() -> void:
	var b = main.building
	var t = main.terrain
	var nav = main.nav
	main.mutants.clear()
	b.load_data([])
	t.load_data({})
	check(nav != null and nav.get_parent() == main, "the game has a nav grid")
	# A 6 x 6 m walled yard at x -12..-6, z 4..10, the gate in the south side open.
	var box := _nav_box(-6, 2, true)
	var inside := Vector3(-9, 0, 6)
	var f = nav.compute_now("player", inside)
	check(nav.n >= 2 * int(b.zone_radius) and f.ready, "the grid covers the build zone (%d x %d m)" % [nav.n, nav.n])
	var north := Vector3(-9, 0, -4)
	var path: Array = nav.trace(f, north)
	var crossed: Array = nav.pieces_on(path)
	check(path.size() > 14 and crossed == ["gate"], "from outside, the path goes round to the open gate (%d cells, %s)" % [path.size(), str(crossed)])
	var straight: float = north.distance_to(inside)
	check(f.dist[nav.cell_of(north.x, north.z).y * nav.n + nav.cell_of(north.x, north.z).x] > straight + 6.0, "the way round is longer than straight through, but cheaper than a wall")
	var d: Vector3 = nav.direction("player", Vector3(-9, 0, 1))
	check(d != Vector3.ZERO and absf(d.x) > 0.5, "a mutant facing the north wall is sent sideways round it (%s)" % str(d))
	var s0: Vector3 = nav.cell_point(nav.cell_of(-9, 12))
	var at_gate: Vector3 = nav.direction("player", s0)
	check(at_gate.z < -0.7, "just outside the gate it heads in through it (%s)" % str(at_gate))
	# Close the gate: now the way in is the weakest piece.
	var rev: int = b.revision
	b.set_gate(box.door, false)
	check(b.revision > rev and nav.map_stale(), "closing a gate marks the paths out of date")
	b.damage(box.east, 210.0)
	f = nav.compute_now("player", inside)
	var from_n: Array = nav.pieces_on(nav.trace(f, north))
	var from_e: Array = nav.pieces_on(nav.trace(f, Vector3(4, 0, 2)))
	var from_s: Array = nav.pieces_on(nav.trace(f, Vector3(-9, 0, 18)))
	check(from_n == [box.east], "with the gate shut, it goes for the damaged wall (%s)" % str(from_n))
	check(from_e == [box.east] and from_s == [box.east], "and so does everyone, from every side (%s, %s)" % [str(from_e), str(from_s)])
	b.repair(box.east)
	f = nav.compute_now("player", inside)
	from_n = nav.pieces_on(nav.trace(f, north))
	check(from_n.size() == 1 and from_n[0] != box.east, "repaired, it picks another wall (%s)" % str(from_n))
	var lk: String = b.slot_key({"kind": "edge", "cx": -5, "cz": 2, "dir": 0, "level": 0})
	b.upgrade(lk)
	b.upgrade(lk)
	f = nav.compute_now("player", inside)
	check(not lk in nav.pieces_on(nav.trace(f, north)), "but never the stone wall right in front")
	# Brutes don't use it.
	var brute = main.mutants.spawn("brute", north)
	brute.set_physics_process(false)
	check(brute._nav_want("player", Vector3.FORWARD) == Vector3.FORWARD and brute.nav_field == "", "Brutes go straight through")
	var w = main.mutants.spawn("walker", north)
	w.set_physics_process(false)
	var wd: Vector3 = w._nav_want("player", Vector3.FORWARD)
	check(w.nav_field == "player" and wd != Vector3.FORWARD, "Walkers follow the path (%s)" % str(wd))
	main.mutants.clear()
	b.load_data([])
	# Traps cost something; open sand nothing.
	var ws := {"kind": "obj", "cx": 8, "cz": -8, "dir": 0, "level": 0}
	b.place("barbed_wire", ws, b.evaluate("barbed_wire", ws).y)
	nav.rebuild_map()
	var wc: Vector2i = nav.cell_of(16.5, -15.5)
	var oc: Vector2i = nav.cell_of(20.5, -15.5)
	check(nav.cell_cost[wc.y * nav.n + wc.x] > 3.0 and nav.cell_cost[oc.y * nav.n + oc.x] == 0.0, "barbed wire makes a square dearer to cross")
	b.load_data([])
	# A deep trench from x -24 to -6 at z -6: the path goes round its end.
	for k in 10:
		_dig_pit(-23.0 + k * 2.0, -6.0, 9)
	var goal := Vector3(-14, 0, 2)
	f = nav.compute_now("base", goal)
	var south := Vector3(-14, 0, -14)
	path = nav.trace(f, south)
	var lowest := INF
	for c in path:
		lowest = minf(lowest, nav.cell_point(c).y)
	check(path.size() > 18 and lowest > t.BASE_HEIGHT - 1.0, "a 2.25 m trench is walked round, not through (%d cells, lowest %.2f)" % [path.size(), lowest])
	var pc: Vector2i = nav.cell_of(-14.5, -6.5)
	check(is_inf(f.dist[pc.y * nav.n + pc.x]), "and there is no way out of it")
	t.load_data({})
	nav.rebuild_map()
	check(not nav.map_stale(), "the map is up to date after a rebuild")


## v1.10, real physics: a walker goes round a walled yard on foundations, in
## through the open gate (stepping up onto the foundation), without touching a wall.
func _start_nav_walk() -> void:
	var b = main.building
	main.mutants.clear()
	b.load_data([])
	main.terrain.load_data({})
	main.day_night.restore(main.day_night.day, 11.0)
	var box := _nav_box(5, 5, true, true)  # x 10..16, z 10..16, gate at x 13, z 16
	var top: float = b.foundation_top(6, 6)
	nav_inside = Vector3(13, top, 11.6)
	main.player.position = nav_inside
	main.player.velocity = Vector3.ZERO
	main.survival.health = 100.0
	main.survival.dead = false
	nav_walker = main.mutants.spawn("walker", Vector3(13, 0, 3))
	nav_walker.make_hunter(Vector3.ZERO)
	nav_walker.rotation.y = PI


func _check_nav_walk() -> void:
	var b = main.building
	var p: Vector3 = nav_walker.global_position
	var hurt: Array = b.pieces.values().filter(func(r): return r.hp < b.max_hp(r))
	print("    nav walker at ", p, "  player health ", main.survival.health)
	var in_yard: bool = p.x > 10.0 and p.x < 16.0 and p.z > 10.0 and p.z < 16.0
	check(in_yard and p.y > b.foundation_top(6, 6) - 0.2, "a walker goes round the walls and in through the open gate, onto the foundations")
	check(hurt.is_empty() and b.pieces.size() == 21, "without tearing at a wall (%d damaged)" % hurt.size())
	check(main.survival.health < 100.0, "and gets to you (health %.0f)" % main.survival.health)
	main.mutants.clear()
	b.load_data([])
	main.survival.health = 100.0
	main.player.position = main.player.spawn_point


## Digs a 2 x 2 m pit centred on (x, z), `times` digs deep.
func _dig_pit(x: float, z: float, times: int) -> void:
	for i in times:
		for o in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
			main.dig_at(Vector3(x + o.x, 0, z + o.y))


## v1.2: trenches and pits. A walker in a 1.5 m pit and one in a 2.25 m pit.
func _start_pits() -> void:
	main.inventory.load_data({})
	main.mutants.clear()
	main.terrain.load_data({})
	main.building.load_data([])
	main.player.position = Vector3(-30, main.terrain.surface_height(-30, 30), 30)
	_dig_pit(14.0, -14.0, 6)
	_dig_pit(-14.0, -14.0, 9)
	check(absf(main.terrain.cell_depth(main.terrain.dig_cell(-14.5, -14.5)) - 2.25) < 0.01, "a 2.25 m pit dug")
	pit_walker = main.mutants.spawn("walker", Vector3(14.0, 0, -14.0))
	pit_walker.make_hunter(Vector3(14.0, 0, -26.0))
	deep_walker = main.mutants.spawn("walker", Vector3(-14.0, 0, -14.0))
	deep_walker.make_hunter(Vector3(-14.0, 0, -26.0))


func _check_pits() -> void:
	var t = main.terrain
	var d1: float = Vector2(pit_walker.global_position.x - 14.0, pit_walker.global_position.z + 14.0).length()
	print("    pit walker at ", pit_walker.global_position, "  deep walker at ", deep_walker.global_position)
	check(d1 > 2.5 and pit_walker.global_position.y > t.BASE_HEIGHT - 0.3, "a walker climbs out of a 1.5 m pit (%.1f m from it)" % d1)
	var d2: float = Vector2(deep_walker.global_position.x + 14.0, deep_walker.global_position.z + 14.0).length()
	check(d2 < 1.6 and deep_walker.global_position.y < t.BASE_HEIGHT - 1.5, "but a 2.25 m pit holds one (y %.2f)" % deep_walker.global_position.y)
	main.mutants.clear()


## v1.2: spiked pit, ladder, sandbags and foundations levelling the sand (no physics needed).
func _test_trench_pieces() -> void:
	var b = main.building
	var t = main.terrain
	main.inventory.load_data({})
	check(b.PIECES.sandbags.cost.has("sand") and b.PIECES.sandbags.cost.has("cloth"), "sandbags are made of sand and cloth")
	# Spiked pit: only in a hole.
	var ps := {"kind": "obj", "cx": 5, "cz": -8, "dir": 0}  # x 10..12, z -16..-14
	var ev: Dictionary = b.evaluate("spiked_pit", ps)
	check(not ev.ok and ev.reason.begins_with("Dig a pit"), "a spiked pit needs a hole: " + ev.reason)
	_dig_pit(11.0, -15.0, 4)
	ev = b.evaluate("spiked_pit", ps)
	check(ev.ok and absf(ev.y - (t.BASE_HEIGHT - 1.0)) < 0.01, "and fits in a 1 m pit (%s)" % ev.reason)
	var pk: String = b.place("spiked_pit", ps, ev.y)
	var m = main.mutants.spawn("walker", Vector3(11.0, 0, -15.0))
	m.set_physics_process(false)
	main.traps.tick(0.1)
	check(m.health < 100.0 and m.slow_mult < 1.0, "the stakes hurt and slow a mutant in the pit (%.0f)" % m.health)
	var hp: float = m.health
	main.traps.tick(0.1)
	check(is_equal_approx(m.health, hp), "once a second, not every tick")
	check(b.pieces[pk].hp < b.max_hp(b.pieces[pk]), "the stakes wear out")
	main.mutants.clear()
	# Ladder: stands in a pit, you climb it from in front.
	var ls := {"kind": "obj", "cx": 6, "cz": -8, "dir": 0}  # next to the spiked pit, on the slope
	_dig_pit(13.0, -15.0, 4)
	ev = b.evaluate("ladder", ls)
	check(ev.ok, "a ladder can stand in a pit (%s)" % ev.reason)
	b.place("ladder", ls, ev.y)
	check(b.on_ladder(Vector3(13.0, ev.y, -15.3)) and not b.on_ladder(Vector3(13.0, ev.y, -13.0)) and not b.on_ladder(Vector3(14.0, ev.y, -15.3)), "you are on the ladder only right in front of it")
	check(b.on_ladder(Vector3(13.0, ev.y + 2.0, -15.6)), "and on the way up")
	# Foundations fill the sand under them.
	t.load_data({})
	b.load_data([])
	for i in 2:
		main.dig_at(Vector3(16.5, 0, 16.5))
	var fs := {"kind": "cell", "cx": 8, "cz": 8, "dir": 0}  # x 16..18, z 16..18
	ev = b.evaluate("foundation", fs)
	var fk: String = b.place("foundation", fs, ev.y)
	b.level_under(fk)
	var bottom: float = ev.y - b.FOUNDATION_H
	check(t.surface_height(16.0, 16.0) > bottom - 0.001 and t.surface_height(17.0, 17.0) > bottom - 0.001, "a foundation fills the hole under it up to its bottom (%.2f)" % t.surface_height(16.5, 16.5))
	check(absf(t.surface_height(15.0, 16.0) - t.BASE_HEIGHT) < 0.01, "and nothing outside it")
	var bm_src: String = FileAccess.get_file_as_string("res://scripts/build_mode.gd")
	check("level_under" in bm_src, "building a foundation levels the sand")
	b.load_data([])
	t.load_data({})


var ladder_top := 0.0


## v1.2 physics: climbing a ladder out of a 2.25 m pit.
func _start_ladder() -> void:
	var b = main.building
	_dig_pit(-7.0, 11.0, 9)
	var ls := {"kind": "obj", "cx": -4, "cz": 5, "dir": 0}  # x -8..-6, z 10..12
	var ev: Dictionary = b.evaluate("ladder", ls)
	b.place("ladder", ls, ev.y)
	ladder_top = main.terrain.surface_height(-7.0, 8.5)
	var p = main.player
	p.position = Vector3(-7.0, ev.y + 0.05, 11.2)
	p.velocity = Vector3.ZERO
	p.rotation.y = 0.0  # facing north, the ladder
	Input.action_press("move_forward")


func _check_ladder() -> void:
	Input.action_release("move_forward")
	var p = main.player
	check(p.position.y > ladder_top - 0.2 and p.position.z < 10.0, "you climb a ladder out of a 2.25 m pit (y %.2f, z %.2f)" % [p.position.y, p.position.z])
	main.building.load_data([])
	main.terrain.load_data({})
	p.position = p.spawn_point


## v1.3: layers under the sand, the pickaxe and rocks, buried caches and the metal detector.
func _test_mining() -> void:
	var t = main.terrain
	var inv = main.inventory
	var Items = load("res://scripts/items.gd")
	t.load_data({})
	main.building.load_data([])
	inv.load_data({})
	check(Items.RECIPES.has("pickaxe") and Items.RECIPES.has("metal_detector"), "the workbench makes a pickaxe and a metal detector")
	main.open_test_box()
	check(main.test_storage.count_of("pickaxe") == 1 and main.test_storage.count_of("metal_detector") == 1 and main.test_storage.count_of("stone") == 20, "the test box has them, and stone and clay")
	main.inventory_ui.close()
	# Sand, then clay, then stone that only the pickaxe gets through.
	var p := Vector3(-10.5, 0, -6.5)
	check(t.next_layer(p.x, p.z) == "sand", "digging starts in sand")
	for i in 6:
		main.dig_at(p)
	check(t.next_layer(p.x, p.z) == "clay" and inv.count_of("sand") == 6, "below 1.5 m comes clay")
	for i in 5:
		main.dig_at(p)
	check(inv.count_of("clay") == 5 and t.next_layer(p.x, p.z) == "stone", "below 2.75 m, solid stone")
	check(main.dig_at(p).begins_with("Solid stone") and inv.count_of("stone") == 0, "the shovel can't dig stone")
	check(main.dig_at(p, false, "pickaxe") == "" and inv.count_of("stone") == 1, "the pickaxe can, and gives stone")
	inv.add("shovel", 1)
	for i in inv.slots.size():
		if not inv.slots[i].is_empty() and inv.slots[i].item == "shovel" and i < 9:
			inv.selected = i
	var player = main.player
	player.position = Vector3(-10.5, t.surface_height(-10.5, -4.0), -4.0)
	player.rotation.y = 0.0
	player.head.rotation.x = -1.2
	player.head.position.y = player.EYE_HEIGHT
	var prompt: String = main.ground_prompt(p, "shovel")
	check("pickaxe" in prompt and prompt.begins_with("Stone"), "the shovel prompt says stone needs a pickaxe: " + prompt.replace("\n", " / "))
	# Rocks.
	var props = main.props
	check(props.rocks.size() > 100, "rocks can be broken (%d)" % props.rocks.size())
	var id := 0
	var rock: Node3D = props.rocks[id].node
	var r: float = rock.get_child(1).shape.radius
	var cam_y: float = player.EYE_HEIGHT
	var away := Vector3(1, 0, 0)
	player.position = rock.global_position + away * (r + 1.3)
	player.position.y = t.surface_height(player.position.x, player.position.z)
	player.rotation.y = atan2(away.x, away.z)
	var dy: float = rock.global_position.y - (player.position.y + cam_y)
	player.head.rotation.x = atan2(dy, r + 1.3)
	inv.load_data({})
	inv.add("pickaxe", 1)
	inv.selected = 0
	check(main.dig_tool() == "pickaxe" and main.rock_under_crosshair() == id, "the pickaxe finds the rock under the crosshair (%d)" % main.rock_under_crosshair())
	check(main.shovel_prompt().begins_with("Rock"), "rock prompt: " + main.shovel_prompt().replace("\n", " / "))
	var hits: int = props.rocks[id].hits
	main.mine_rock(id)
	check(inv.count_of("stone") == 1 and main.rock_hits_left(id) == hits - 1 or hits == 1, "a hit gives a stone")
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	for i in hits:
		main.mine_rock(id)
	check(inv.count_of("stone") == hits and main.broken_rocks.has(id) and not rock.visible and rock.collision_layer == 0, "the rock breaks after %d hits, a stone each" % hits)
	check(main.mine_rock(id) == 0, "a broken rock gives nothing")
	var data2: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	main.apply_save_data(data)
	check(rock.visible and (hits == 1 or main.rock_hits_left(id) == hits - 1), "loading brings back the rock as it was, hits included")
	main.apply_save_data(data2)
	check(not rock.visible and main.broken_rocks.has(id), "broken rocks are saved")
	data2.erase("mining")
	main.apply_save_data(data2)
	check(rock.visible, "older saves have every rock")
	# Caches and the metal detector.
	var c = main.caches
	t.load_data({})
	check(c.caches.size() >= 6, "caches are buried near the base (%d)" % c.caches.size())
	var cache: Dictionary = {}
	for e in c.caches:
		if not e.found:
			cache = e
			break
	inv.load_data({})
	inv.add("metal_detector", 1)
	inv.selected = 0
	player.position = Vector3(cache.x, t.surface_height(cache.x, cache.z), cache.z)
	var close_text: String = main.detector_text()
	check(main.holding("metal_detector") and close_text.contains("steady tone"), "right over a cache: " + close_text)
	player.position = Vector3(cache.x + 300.0, 0, cache.z)
	check(main.detector_text().contains("no signal"), "far away: no signal")
	var hidden: int = c.hidden_count()
	var bags: int = main.loot.drops.size()
	for i in 3:
		main.dig_at(Vector3(cache.x, 0, cache.z))
	check(not cache.found, "not found until 1 m down")
	main.dig_at(Vector3(cache.x, 0, cache.z))
	check(cache.found and c.hidden_count() == hidden - 1 and main.loot.drops.size() == bags + 1, "dug 1 m down, the cache comes up in a bag")
	data = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	cache.found = false
	main.apply_save_data(data)
	check(c.hidden_count() == hidden - 1, "found caches are saved")
	data.erase("caches")
	main.apply_save_data(data)
	check(c.caches.size() == 6 and c.hidden_count() == 6, "older saves get a fresh set of caches")
	for id2 in main.loot.drops.keys():
		main.loot.set_drop_items(id2, {})
	t.load_data({})
	inv.load_data({})


## v1.4: the water well over a 3.5 m shaft, stamina for hard work.
func _test_well() -> void:
	var t = main.terrain
	var b = main.building
	var inv = main.inventory
	t.load_data({})
	b.load_data([])
	inv.load_data({})
	var ws := {"kind": "obj", "cx": -6, "cz": -3, "dir": 0}  # x -12..-10, z -6..-4, centre (-11, -5)
	var ev: Dictionary = b.evaluate("well", ws)
	check(not ev.ok and ev.reason.begins_with("Dig a pit at least 3.5 m"), "a well needs a deep shaft: " + ev.reason)
	for i in 14:
		main.dig_at(Vector3(-10.5, 0, -4.5), false, "pickaxe")
	check(t.depth_at(-11.0, -5.0) >= 3.5 - 0.001, "a 1 m shaft 3.5 m deep, into the stone")
	# Looking steeply down into the shaft reaches its bottom.
	var player = main.player
	player.position = Vector3(-10.5, t.surface_height(-10.5, -3.6), -3.6)
	player.rotation.y = 0.0
	player.head.rotation.x = -1.35
	player.head.position.y = player.EYE_HEIGHT
	var dp = main.dig_point()
	check(dp != null and dp.y < t.BASE_HEIGHT - 3.0, "looking down a shaft, the shovel reaches the bottom (%s)" % str(dp))
	player.head.rotation.x = 0.0
	ev = b.evaluate("well", ws)
	check(ev.ok and absf(ev.y - t.BASE_HEIGHT) < 0.01, "then a well stands over it at ground level (%s %.2f)" % [ev.reason, ev.y])
	var wk: String = b.place("well", ws, ev.y)
	b.level_under(wk)
	check(t.depth_at(-11.0, -5.0) >= 3.5 - 0.001 and t.depth_at(-10.0, -4.0) < 0.01, "its footprint is filled in round the shaft")
	check(b.prompt("well:" + wk).begins_with("Water well: filling"), "well prompt: " + b.prompt("well:" + wk))
	main.power.tick(b.WELL_SECONDS)
	check(b.prompt("well:" + wk).begins_with("[E] Take water"), "a bottle every %.0f s: %s" % [b.WELL_SECONDS, b.prompt("well:" + wk)])
	check(main.take_water(wk) == 1 and inv.count_of("water") == 1, "E takes the water")
	check(main.take_water(wk) == 0, "then it fills again")
	main.power.tick(b.WELL_SECONDS * 20.0)
	check(is_equal_approx(b.pieces[wk].water, b.WELL_MAX), "it holds up to %d bottles" % int(b.WELL_MAX))
	main.dig_at(Vector3(-9.5, 0, -4.5))
	check(absf(b.pieces[wk].y - ev.y) < 0.001, "digging next to it doesn't drop it into its shaft")
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	b.pieces[wk].water = 0.0
	main.apply_save_data(data)
	check(is_equal_approx(b.pieces[wk].water, b.WELL_MAX), "the water in a well is saved")
	# Stamina.
	player.stamina = 5.0
	check(not main.use_stamina(main.STAMINA_DIG) and is_equal_approx(player.stamina, 5.0), "too tired to dig with 5 stamina")
	player.stamina = 50.0
	check(main.use_stamina(main.STAMINA_DIG) and is_equal_approx(player.stamina, 50.0 - main.STAMINA_DIG), "a dig costs %.0f stamina" % main.STAMINA_DIG)
	player.stamina = player.STAMINA_MAX
	b.load_data([])
	t.load_data({})
	inv.load_data({})


## v1.5: structural support: overhangs, heavier tiers, collapse with rigid debris.
func _test_stability() -> void:
	var b = main.building
	main.terrain.load_data({})
	b.load_data([])
	for e in b.cell_edges(6, -6, 0):
		b.place("wall", e, b.evaluate("wall", e).y)
	var keys := []
	for i in 4:
		var s := {"kind": "cell", "cx": 6 + i, "cz": -6, "dir": 0, "level": 1}
		var ev: Dictionary = b.evaluate("floor", s)
		check(ev.ok, "floor %d out can be built (%s)" % [i, ev.reason])
		keys.append(b.place("floor", s, ev.y))
	var sup: Array = keys.map(func(k): return b.support[k])
	check(is_equal_approx(sup[0], 90.0) and is_equal_approx(sup[1], 90.0) and is_equal_approx(sup[2], 65.0) and is_equal_approx(sup[3], 40.0), "support: 90%% on walls, then 65%% and 40%% further out (%s)" % str(sup))
	var far := {"kind": "cell", "cx": 10, "cz": -6, "dir": 0, "level": 1}
	var ev5: Dictionary = b.evaluate("floor", far)
	check(not ev5.ok and ev5.reason.begins_with("Too far from support (15%)"), "the next floor out is too far: " + ev5.reason)
	var up := {"kind": "edge", "cx": 6, "cz": -6, "dir": 0, "level": 1}
	check(is_equal_approx(b.evaluate("wall", up).support, 90.0), "a wall on a wall: 90%")
	check(main.hammer_prompt(keys[2]).contains("support 65%"), "the hammer shows support: " + main.hammer_prompt(keys[2]).replace("\n", " | "))
	# Heavier tiers need more support.
	for i in 2:
		b.upgrade(keys[1])
		b.upgrade(keys[2])
	b.upgrade(keys[3])
	keys = keys.slice(1)
	sup = keys.map(func(k): return b.support[k])
	check(is_equal_approx(sup[0], 86.0) and is_equal_approx(sup[1], 51.0) and is_equal_approx(sup[2], 22.25), "stone floors weigh more: 86%%, 51%%, 22%% (%s)" % str(sup))
	var problem: String = b.upgrade_problem(keys[2])
	check(problem.begins_with("Too heavy"), "a stone floor that far out would fall: " + problem)
	var inv = main.inventory
	inv.load_data({})
	inv.add_all({"hammer": 1, "stone": 20, "clay": 5})
	inv.selected = 0
	main.hammer_use(keys[2])
	check(b.pieces[keys[2]].tier == 1 and inv.count_of("stone") == 20, "so the hammer won't upgrade it, and takes nothing")
	check(b.upgrade_problem(keys[0]) == "", "the stone floor on the walls can go up to concrete")
	# Take a wall down: the floors still stand on the other three... until they don't.
	var walls: Array = b.keys_of(["wall"])
	var collapsed := []
	b.piece_collapsed.connect(func(k, _t): collapsed.append(k))
	for k in walls:
		b.damage(k, 99999.0)
	check(b.pieces.is_empty() and collapsed.size() == 4, "with the walls gone, all four floors come down (%d)" % collapsed.size())
	var chunks: Array = main.get_tree().get_nodes_in_group("debris")
	check(chunks.size() > 0 and chunks[0] is RigidBody3D, "collapses throw rigid debris (%d chunks)" % chunks.size())
	check(chunks.size() <= b.MAX_DEBRIS, "but never more than %d at once" % b.MAX_DEBRIS)
	inv.load_data({})


## A few seconds later: the debris has landed on the ground and lies still.
func _check_debris() -> void:
	var chunks: Array = main.get_tree().get_nodes_in_group("debris").filter(func(c): return not c.is_queued_for_deletion())
	var worst := 0.0
	var fastest := 0.0
	var unsettled := 0
	for c in chunks:
		var under: float = main.terrain.surface_height(c.global_position.x, c.global_position.z) - c.global_position.y
		var speed: float = c.linear_velocity.length()
		worst = maxf(worst, under)
		fastest = maxf(fastest, speed)
		if under >= 0.3 or speed >= 1.5:
			unsettled += 1
	# v2.22.1: rubble flies with plain randomness, so now and then one chunk out of
	# ~65 is still rolling or slipping into the sand (debris.gd's safety net puts
	# those away within half a second), which made this check fail now and then. The pile
	# as a whole must lie still and no chunk may be a metre under.
	check(chunks.size() > 0 and unsettled <= maxi(1, chunks.size() / 20) and worst < 1.0, "debris settles on the sand (%d chunks, %d still moving, deepest %.2f m under, fastest %.2f m/s)" % [chunks.size(), unsettled, worst, fastest])


## True if a point (in a piece's local space) is inside one of its colliders.
func _inside_collider(type: String, p: Vector3) -> bool:
	var b = main.building
	for c in b.piece_colliders(type):
		var half: Vector3 = c[0] * 0.5
		var d: Vector3 = (p - c[1]).abs()
		if d.x <= half.x and d.y <= half.y and d.z <= half.z:
			return true
	return false


## v1.6: more pieces.
func _test_more_pieces_2() -> void:
	var b = main.building
	main.terrain.load_data({})
	b.load_data([])
	for t in ["half_wall", "low_wall", "slit_wall", "pillar", "trapdoor", "tri_foundation", "tri_roof", "metal_door"]:
		check(b.PIECES.has(t) and t in b.ORDER, "%s is in the build list" % t)
	# Half and low walls: you can shoot over them, they hold nothing up.
	var hs := {"kind": "edge", "cx": -8, "cz": 7, "dir": 0, "level": 0}
	var hk: String = b.place("half_wall", hs, b.evaluate("half_wall", hs).y)
	check(_inside_collider("half_wall", Vector3(0, 1.0, 0)) and not _inside_collider("half_wall", Vector3(0, 1.3, 0)), "a half wall is %.1f m high, below your eyes (%.2f)" % [b.HALF_H, main.player.EYE_HEIGHT])
	check(not _inside_collider("low_wall", Vector3(0, 0.8, 0)) and _inside_collider("low_wall", Vector3(0, 0.5, 0)), "a low wall is %.1f m high" % b.LOW_H)
	check(not b.evaluate("floor", {"kind": "cell", "cx": -8, "cz": 7, "dir": 0, "level": 1}).ok, "a half wall can't hold a floor up")
	check(b.describe(b.pieces[hk]) == "Wood half wall" and not b.upgrade_cost(b.pieces[hk]).is_empty(), "half walls have tiers: " + b.describe(b.pieces[hk]))
	# Gun slit: a gap at eye height to shoot through, otherwise a full wall.
	var sy: float = b.SLIT_Y + b.SLIT_H * 0.5
	check(not _inside_collider("slit_wall", Vector3(0, sy, 0)) and _inside_collider("slit_wall", Vector3(0.8, sy, 0)) and _inside_collider("slit_wall", Vector3(0, 1.0, 0)) and _inside_collider("slit_wall", Vector3(0, 2.0, 0)), "a gun slit wall has a slot at %.2f m" % sy)
	b.load_data([])
	# Pillars stand on grid corners and hold up floors.
	var ps: Dictionary = b.slot_for("pillar", Vector3(-11.8, 0, 16.3), 0)
	check(ps.kind == "post" and ps.cx == -6 and ps.cz == 8, "a pillar snaps to the nearest grid corner (%s)" % str(ps))
	var pk: Array = []
	for o in [Vector2i(0, 0), Vector2i(1, 0)]:
		var s := {"kind": "post", "cx": -6 + o.x, "cz": 8 + o.y, "dir": 0, "level": 0}
		var ev: Dictionary = b.evaluate("pillar", s)
		check(ev.ok, "a pillar on the sand (%s)" % ev.reason)
		pk.append(b.place("pillar", s, ev.y))
	var fs := {"kind": "cell", "cx": -6, "cz": 8, "dir": 0, "level": 1}  # its north-west corner is pillar 0
	var fev: Dictionary = b.evaluate("floor", fs)
	check(fev.ok and is_equal_approx(fev.support, 90.0) and absf(fev.y - (b.pieces[pk[0]].y + b.WALL_H)) < 0.001, "pillars hold a floor up (%s, %s)" % [fev.reason, str(fev.get("support"))])
	var fk: String = b.place("floor", fs, fev.y)
	var up := {"kind": "post", "cx": -6, "cz": 8, "dir": 0, "level": 1}
	check(b.evaluate("pillar", up).ok, "pillars stack")
	var save: Array = JSON.parse_string(JSON.stringify(b.save_data()))
	b.load_data(save)
	check(b.pieces.has(pk[0]) and b.pieces.has(fk), "pillars are saved")
	b.damage(pk[0], 99999.0)
	check(b.pieces.has(fk), "one pillar is enough")
	b.damage(pk[1], 99999.0)
	check(not b.pieces.has(fk), "with both gone the floor falls")
	b.load_data([])
	# Trapdoor: a floor with a hatch that opens.
	for e in b.cell_edges(-6, 8, 0):
		b.place("wall", e, b.evaluate("wall", e).y)
	var ts := {"kind": "cell", "cx": -6, "cz": 8, "dir": 0, "level": 1}
	var tev: Dictionary = b.evaluate("trapdoor", ts)
	check(tev.ok, "a trapdoor goes upstairs like a floor (%s)" % tev.reason)
	var tk: String = b.place("trapdoor", ts, tev.y)
	check(b.evaluate("floor", {"kind": "cell", "cx": -5, "cz": 8, "dir": 0, "level": 1}).ok, "it holds up a floor next to it")
	check(not _inside_collider("trapdoor", Vector3(0, -0.07, -0.45)) and _inside_collider("trapdoor", Vector3(0, -0.07, 0.6)), "its frame has a hole for the hatch")
	var hid: String = "hatch:" + tk
	check(main._prompt_for(hid) == "[E] Open trapdoor", "trapdoor prompt")
	main.interact(hid)
	check(b.pieces[tk].open and absf(b.pieces[tk].hinge.rotation.x) > 1.0, "E opens the hatch")
	save = JSON.parse_string(JSON.stringify(b.save_data()))
	b.load_data(save)
	check(b.pieces[tk].open, "an open trapdoor is saved open")
	b.load_data([])
	# Triangle foundation and roof.
	var tf := {"kind": "cell", "cx": -8, "cz": 8, "dir": 1}
	var tfev: Dictionary = b.evaluate("tri_foundation", tf)
	check(tfev.ok and absf(tfev.y - (main.terrain.BASE_HEIGHT + 0.12)) < 0.01, "a triangle foundation sits like a foundation (%s)" % tfev.reason)
	var tfk: String = b.place("tri_foundation", tf, tfev.y)
	var shape = b.pieces[tfk].node.get_children().filter(func(n): return n is CollisionShape3D)[0].shape
	check(shape is ConvexPolygonShape3D and shape.points.size() == 6, "it has a triangular collider")
	var we := {"kind": "edge", "cx": -8, "cz": 8, "dir": 0}
	check(absf(b.evaluate("wall", we).y - tfev.y) < 0.001, "walls stand on it")
	var wk: String = b.place("wall", we, b.evaluate("wall", we).y)
	var tr := {"kind": "cell", "cx": -8, "cz": 8, "dir": 1, "level": 1}
	check(b.evaluate("tri_roof", tr).ok, "a triangle roof goes on top")
	main.build_mode._rebuild_ghost("tri_roof")
	check(main.build_mode._ghost.get_child_count() >= 1, "build mode shows the triangle")
	b.load_data([])
	# Metal door.
	var ds := {"kind": "edge", "cx": -6, "cz": 8, "dir": 0}
	var dk: String = b.place("metal_door", ds, b.evaluate("metal_door", ds).y)
	var drec: Dictionary = b.pieces[dk]
	check(drec.hp == 1400.0 and b.describe(drec) == "Metal door" and b.upgrade_cost(drec).is_empty(), "a metal door: 1400 hp, no tiers")
	check(main._prompt_for("gate:" + dk).begins_with("[E] Open door"), "door prompt: " + main._prompt_for("gate:" + dk))
	main.interact("gate:" + dk)
	check(drec.open, "E opens it")
	check(b.evaluate("floor", {"kind": "cell", "cx": -6, "cz": 8, "dir": 0, "level": 1}).ok, "it holds up a floor like a wall")
	b.load_data([])


## v1.7: lines of pieces, area repair and upgrade, moving pieces.
func _test_fast_building() -> void:
	var b = main.building
	var bm = main.build_mode
	var inv = main.inventory
	var player = main.player
	main.terrain.load_data({})
	b.load_data([])
	inv.load_data({})
	player.position = Vector3(-14, main.terrain.surface_height(-14, 12), 12)
	player.stamina = player.STAMINA_MAX
	# Line geometry.
	var a := {"kind": "edge", "cx": -8, "cz": 2, "dir": 0, "level": 0}
	var e := {"kind": "edge", "cx": -4, "cz": 2, "dir": 0, "level": 0}
	var line: Array = bm.line_slots("wall", a, e)
	check(line.size() == 5 and line[4].cx == -4 and line[2].cz == 2, "a dragged wall line covers every edge between (5)")
	var c1 := {"kind": "cell", "cx": -8, "cz": 0, "dir": 0, "level": 0}
	var c2 := {"kind": "cell", "cx": -6, "cz": -5, "dir": 0, "level": 0}
	line = bm.line_slots("foundation", c1, c2)
	check(line.size() == 6 and line.all(func(s): return s.cx == -8), "squares go along the longer way (%d)" % line.size())
	check(bm.line_slots("wall", a, {"kind": "edge", "cx": 40, "cz": 2, "dir": 0, "level": 0}).size() == bm.LINE_MAX, "at most %d in a line" % bm.LINE_MAX)
	check(bm.line_slots("chest", c1, c2).size() == 1, "objects don't make lines")
	# Building a line: paid piece by piece, stops when the materials run out.
	bm.toggle()
	bm.select(Building_index("wall"))
	inv.add_all({"wood": 9, "nails": 9})
	bm.drag_start = a
	bm.slot = e
	var built: int = bm.end_drag()
	check(built == 3 and inv.count_of("wood") == 0, "a line of 5 walls with wood for 3 builds 3 (%d)" % built)
	check(b.pieces.has(b.slot_key(a)) and b.pieces.has(b.slot_key({"kind": "edge", "cx": -6, "cz": 2, "dir": 0, "level": 0})), "starting at the first one")
	# Area repair, paid from a chest within reach.
	var walls: Array = b.keys_of(["wall"])
	for k in walls:
		b.damage(k, 120.0)
	var cs := {"kind": "obj", "cx": -7, "cz": 5, "dir": 0, "level": 0}
	var ck: String = b.place("chest", cs, b.evaluate("chest", cs).y)
	b.storage_of(ck).add("wood", 20)
	player.position = Vector3(-13, main.terrain.surface_height(-13, 9), 9)
	check(main.has_near({"wood": 20}) and not main.has_near({"wood": 21}), "chests within reach count as yours for the hammer")
	bm.toggle()
	var fixed: int = main.area_repair(player.global_position)
	check(fixed == 3 and walls.all(func(k): return b.pieces[k].hp == b.max_hp(b.pieces[k])), "R with the hammer repairs all 3 walls (%d)" % fixed)
	check(b.storage_of(ck).count_of("wood") == 14, "paid with wood from the chest (%d left)" % b.storage_of(ck).count_of("wood"))
	# Area upgrade.
	inv.add_all({"scrap": 8, "nails": 4})
	var up: int = main.area_upgrade(walls[0])
	check(up == 2 and inv.count_of("scrap") == 0, "G upgrades every wood wall near it while the scrap lasts (%d)" % up)
	check(main.area_upgrade(walls[0]) == 0, "and nothing without materials")
	# Moving a piece: a chest keeps what is in it, and it costs nothing.
	b.storage_of(ck).add("nails", 7)
	bm.toggle()
	inv.load_data({})
	check(bm.pick_up(ck) == "" and not b.pieces.has(ck) and bm.current_type() == "chest", "G picks up the chest")
	check(bm.status_text().begins_with("MOVING"), "build mode says so")
	var to := {"kind": "obj", "cx": -9, "cz": 5, "dir": 0, "level": 0}
	bm.slot = to
	bm.base_y = b.evaluate("chest", to).y
	bm.can_build = true
	check(bm.try_place() and bm.carrying.is_empty(), "left click puts it down")
	var nk: String = b.slot_key(to)
	check(b.pieces.has(nk) and b.storage_of(nk).count_of("nails") == 7 and b.storage_of(nk).count_of("wood") == 14, "with everything still in it, for free")
	# A wall holding up a floor stays; a carried piece goes back when you stop.
	var f1 := {"kind": "cell", "cx": -8, "cz": 2, "dir": 0, "level": 1}
	b.place("floor", f1, b.evaluate("floor", f1).y)
	check(bm.pick_up(b.slot_key(a)) == "Something rests on it", "a wall holding up a floor can't be moved")
	check(bm.pick_up(nk) == "", "picked up the chest again")
	bm.toggle()
	check(b.pieces.has(nk) and b.storage_of(nk).count_of("nails") == 7, "leaving build mode puts it back")
	b.load_data([])
	inv.load_data({})
	player.stamina = player.STAMINA_MAX


## v2.4: ready-made buildings laid in a chosen material (G in build mode).
func _test_blueprint_tiers() -> void:
	var b = main.building
	var bm = main.build_mode
	var inv = main.inventory
	var player = main.player
	var Prefabs = load("res://scripts/prefabs.gd")
	main.terrain.load_data({})
	b.load_data([])
	b.sites_load_data([])
	inv.load_data({})
	player.position = Vector3(-14, main.terrain.surface_height(-14, 12), 12)
	var W: Dictionary = b.PIECES.wall.cost
	check(b.cost_at_tier("wall", 0) == W, "a wooden wall costs what it always did")
	var stone: Dictionary = b.cost_at_tier("wall", 2)
	var by_hand: Dictionary = W.duplicate()
	for t in 2:
		var up: Dictionary = b.upgrade_cost({"type": "wall", "tier": t})
		for item in up:
			by_hand[item] = int(by_hand.get(item, 0)) + up[item]
	check(stone == by_hand, "a stone wall costs the wood one plus both hammer upgrades (%s)" % str(stone))
	check(b.tier_for("ladder", 3) == 0 and b.cost_at_tier("ladder", 3) == b.PIECES.ladder.cost, "ladders and other fixed pieces keep their own material")
	check(b.tier_for("roof", 0) == 1 and b.tier_for("roof", 2) == 2, "roofs are never below scrap metal")
	check(b.prefab_cost("cabin", 0) == Prefabs.total_cost("cabin", b.PIECES), "a wooden blueprint costs the same as before")
	check(b.prefab_cost("cabin", 3).has("cement") and not b.prefab_cost("cabin", 1).has("cement"), "a concrete one needs cement, a scrap one doesn't")
	# Picking the material in build mode.
	bm.toggle()
	if not bm.prefab_mode:
		bm.toggle_prefabs()
	bm.select(Prefabs.ORDER.find("shelter"))
	check(bm.prefab_tier == 0 and bm.status_text().contains("Shelter (1×1) in wood"), "blueprints start out in wood")
	bm.cycle_prefab_tier()
	bm.cycle_prefab_tier()
	check(bm.prefab_tier == 2 and bm.status_text().contains("in stone") and bm.status_text().contains(" stone"), "G twice picks stone, and the HUD shows the stone cost")
	check(bm.keys_text().contains("[G] material"), "the key help lists G")
	var ev: Dictionary = bm.evaluate_prefab("shelter", -5, -5, 0)
	check(ev.ok, "a shelter fits (%s)" % ev.reason)
	bm.can_build = true
	bm.prefab_plan = ev.plan
	bm.prefab_y = ev.y
	var sid: int = bm.place_prefab()
	check(sid > 0 and b.site_tier(sid) == 2, "the blueprint is laid in stone")
	check(b.site_cost(sid) == b.prefab_cost("shelter", 2), "it needs the stone price (%s)" % str(b.site_cost(sid)))
	var pr: String = b.site_prompt(sid, main._cost_text)
	check(pr.contains("Shelter (1×1) in stone") and pr.contains("next stone foundation"), "the prompt names the material: " + pr)
	var need: Dictionary = b.site_cost(sid)
	var short: Dictionary = b.cost_at_tier("foundation", 2)
	inv.add_all(b.PIECES.foundation.cost)
	check(main.build_site_step(sid) == "", "the wood alone isn't enough for a stone foundation")
	inv.load_data({})
	inv.add_all(need)
	var n := 0
	for i in 40:
		player.stamina = player.STAMINA_MAX
		if not b.sites.has(sid) or main.build_site_step(sid) == "":
			break
		n += 1
	check(not b.sites.has(sid) and n == Prefabs.entries("shelter").size(), "the stone shelter goes up in full (%d pieces)" % n)
	var all_stone := true
	for k in b.pieces:
		var r: Dictionary = b.pieces[k]
		if not b.PIECES[r.type].get("fixed", false) and (r.tier != 2 or r.hp < b.max_hp(r)):
			all_stone = false
	check(all_stone, "every piece stands in stone at full strength")
	check(inv.weight() < 0.01, "and it used up exactly the stone price (%.1f kg left)" % inv.weight())
	check(short.has("stone"), "a stone foundation costs stone")
	# Saving keeps the material; older saves and broken values load as wood.
	b.load_data([])
	var pev: Dictionary = bm.evaluate_prefab("cabin", -11, 0, 0)
	check(pev.ok, "a cabin fits (%s)" % pev.reason)
	var s3: int = b.add_site("cabin", pev.plan, pev.y, 3)
	var data: Dictionary = main.collect_save_data()
	b.sites_load_data([])
	main.apply_save_data(JSON.parse_string(JSON.stringify(data)))
	check(b.sites.size() == 1 and b.site_tier(b.sites.keys()[0]) == 3, "a concrete blueprint stays concrete through a save")
	var old: Array = b.sites_save_data()
	old[0].erase("tier")
	b.sites_load_data(old)
	check(b.site_tier(b.sites.keys()[0]) == 0, "a blueprint from an older save is wood")
	old[0]["tier"] = "lots"
	b.sites_load_data(old)
	check(b.site_tier(b.sites.keys()[0]) == 0, "a broken tier falls back to wood")
	old[0]["tier"] = 9
	b.sites_load_data(old)
	check(b.site_tier(b.sites.keys()[0]) == 3, "a tier past concrete is clamped")
	bm.cycle_prefab_tier()
	bm.cycle_prefab_tier()
	check(bm.prefab_tier == 0, "G goes round back to wood")
	bm.toggle_prefabs()
	bm.toggle()
	b.sites_load_data([])
	b.load_data([])
	inv.load_data({})
	player.stamina = player.STAMINA_MAX


func _action(name: String) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = true
	return ev


## v2.6: the blueprint menu with pictures (build mode, T).
func _test_blueprint_menu() -> void:
	var bm = main.build_mode
	var menu = main.blueprint_menu
	var Prefabs = load("res://scripts/prefabs.gd")
	var Picture = load("res://scripts/blueprint_picture.gd")
	check(menu != null and menu.cards.size() == Prefabs.ORDER.size(), "the menu has a card for every ready-made building")
	# Pictures: every building draws, fits its box and is drawn back to front.
	var box := Vector2(184, 112)
	var all_ok := true
	for id in Prefabs.ORDER:
		var raw: Array = Picture.shapes(id, 0)
		if raw.size() < Prefabs.entries(id).size():
			all_ok = false
			print("  too few shapes for ", id)
		for i in range(1, raw.size()):
			if raw[i].band < raw[i - 1].band or (raw[i].band == raw[i - 1].band and raw[i].depth < raw[i - 1].depth):
				all_ok = false
				print("  shapes out of order for ", id)
				break
		for s in Picture.fit(raw, box):
			for pt in s.pts:
				if not (pt.x >= Picture.MARGIN - 0.01 and pt.y >= Picture.MARGIN - 0.01 and pt.x <= box.x - Picture.MARGIN + 0.01 and pt.y <= box.y - Picture.MARGIN + 0.01):
					all_ok = false
	check(all_ok, "every building's picture has a shape per piece, is drawn back to front and fits its box")
	var wood: Array = Picture.shapes("shelter", 0)
	var stone: Array = Picture.shapes("shelter", 2)
	check(wood.size() == stone.size() and wood[0].color != stone[0].color, "the picture takes the material's colour")
	var see_well := false
	for s in Picture.shapes("bunker", 0):
		if s.color == Picture.WATER and s.band >= 2:
			see_well = true
	check(see_well, "the bunker's well is marked on its roof in the picture")
	check(Picture.shapes("nothing", 0).is_empty() and Picture.fit([], box).is_empty(), "an unknown building draws nothing")
	# Opening it: T in single pieces mode.
	if not bm.active:
		bm.toggle()
	if bm.prefab_mode:
		bm.toggle_prefabs()
	bm.prefab_tier = 0
	check(main._build_input(_action("build_menu")) and not bm.prefab_mode and main.build_manual.is_open() and not menu.is_open(), "v2.10.6: T with single pieces opens the building manual")
	main.build_manual.close()
	bm.toggle_prefabs()
	check(main._build_input(_action("build_menu")) and bm.prefab_mode and menu.is_open(), "T in ready-made mode opens the blueprint menu")
	check(menu.cards[bm.prefab_index].button_pressed, "the building picked is highlighted")
	check(menu._costs[0].text.begins_with("%d pieces" % Prefabs.entries(Prefabs.ORDER[0]).size()) and menu._costs[0].text.contains("wood"), "a card shows pieces and price: " + menu._costs[0].text)
	var active_before: bool = bm.active
	main._unhandled_input(_action("build"))
	check(bm.active == active_before, "B does nothing while the menu is up")
	var ci: int = Prefabs.ORDER.find("compound")
	menu.pick(ci)
	check(not menu.is_open() and bm.current_prefab() == "compound" and bm.status_text().contains("Walled compound"), "clicking a card picks that building and closes the menu")
	menu.open()
	check(menu.cards[ci].button_pressed and not menu.cards[0].button_pressed, "reopened, the menu highlights the new pick")
	menu.set_tier(2)
	check(bm.prefab_tier == 2 and menu.tier_buttons[2].button_pressed and menu._costs[ci].text.contains("stone"), "the material row picks stone and the prices follow")
	check(menu.pictures[ci].tier == 2, "the pictures redraw in stone")
	menu._unhandled_input(_action("move_piece"))
	check(bm.prefab_tier == 3, "G in the menu picks the next material")
	menu._unhandled_input(_action("hotbar_2"))
	check(not menu.is_open() and bm.prefab_index == 1, "a number key picks that building")
	menu.open()
	menu._unhandled_input(_action("pause"))
	check(not menu.is_open() and bm.prefab_mode, "Esc closes the menu and keeps the building")
	menu.open()
	menu._unhandled_input(_action("build_menu"))
	check(not menu.is_open() and not bm.prefab_mode, "T in the menu goes back to single pieces")
	bm.toggle_prefabs()
	main._build_input(_action("build_menu"))
	bm.toggle()
	menu._process(0.0)
	check(not menu.is_open(), "the menu closes when build mode ends")
	bm.prefab_tier = 0
	if bm.prefab_mode:
		bm.toggle_prefabs()
	bm.prefab_index = 0


## v2.10.6: the building manual (build mode, T): every piece by category.
func _test_build_manual() -> void:
	var bm = main.build_mode
	var man = main.build_manual
	var inv = main.inventory
	var B = load("res://scripts/building.gd")
	var Prefabs = load("res://scripts/prefabs.gd")
	var Manual = load("res://scripts/build_manual.gd")
	# Every piece is in exactly one category, and has a line saying what it is for.
	var seen := {}
	var dup := false
	for cat in Manual.CATEGORIES:
		for t in cat[2]:
			if seen.has(t) or not B.PIECES.has(t):
				dup = true
			seen[t] = true
	var missing: Array = B.ORDER.filter(func(t): return not seen.has(t))
	check(not dup and missing.is_empty(), "every piece is in exactly one category (missing %s)" % str(missing))
	var no_desc: Array = (B.ORDER + Prefabs.ORDER).filter(func(t): return String(Manual.DESC.get(t, "")) == "")
	check(no_desc.is_empty(), "every piece and building has a description (missing %s)" % str(no_desc))
	check(Manual.category_index("traps") >= 0 and "landmine" in Manual.CATEGORIES[Manual.category_index("traps")][2], "there is a Traps category with the landmine")
	# Opening: T in single pieces mode, on the category of the piece in hand.
	if not bm.active:
		bm.toggle()
	if bm.prefab_mode:
		bm.toggle_prefabs()
	bm.select(B.ORDER.find("barbed_wire"))
	check(main._build_input(_action("build_menu")) and man.is_open(), "T opens the building manual")
	check(man.category == Manual.category_index("traps"), "it opens on the category of the piece in hand (Traps)")
	var bw := -1
	for i in man.cards.size():
		if man.cards[i][0] == "barbed_wire":
			bw = i
	check(bw >= 0 and man.cards[bw][1].button_pressed, "the piece in hand is highlighted")
	inv.load_data({})
	inv.add_all({"scrap": 5, "nails": 2})
	man.show_category(man.category)
	var t: String = man.card_text("barbed_wire")
	check(t.begins_with("Barbed wire\n") and t.contains("3 scrap metal (5)") and t.contains("4 nails (2)"), "a card shows name, use and price with what you carry: " + t.replace("\n", " | "))
	check(not man.can_afford("barbed_wire"), "not enough nails: can't afford it")
	inv.add("nails", 2)
	check(man.can_afford("barbed_wire"), "with 4 nails you can")
	# Locked pieces say they need a blueprint.
	var was_unlocked: bool = main.shop.unlocked.has("turret")
	main.shop.unlocked.erase("turret")
	check(man.locked("turret") and man.card_text("turret").contains("blueprint"), "a turret without its blueprint says it needs one")
	if was_unlocked:
		main.shop.unlocked["turret"] = true
	# Number keys switch category, and don't pick a piece underneath.
	var before: String = bm.current_type()
	man._unhandled_input(_action("hotbar_2"))
	check(man.is_open() and man.category == 1 and man.cards.size() == Manual.CATEGORIES[1][2].size(), "2 shows Walls and doors (%d cards)" % man.cards.size())
	check(bm.current_type() == before, "the number key didn't change the piece")
	man.pick("metal_door")
	check(not man.is_open() and bm.current_type() == "metal_door" and not bm.prefab_mode, "clicking a card picks that piece and closes the manual")
	# Ready-made buildings.
	man.open()
	man.show_category(Manual.category_index(Manual.READY))
	check(man.cards.size() == Prefabs.ORDER.size() + 1, "the ready-made page has every building and the blueprint menu button")
	check(Manual.prefab_text("platform").begins_with("Raised platform") and Manual.prefab_text("platform").contains("wood"), "the platform card: " + Manual.prefab_text("platform").replace("\n", " | "))
	man.pick_prefab("watchtower")
	check(not man.is_open() and bm.prefab_mode and bm.current_prefab() == "watchtower", "a building card picks it in ready-made mode")
	bm.toggle_prefabs()
	man.open()
	man.open_blueprints()
	check(not man.is_open() and main.blueprint_menu.is_open() and bm.prefab_mode, "the pictures button opens the blueprint menu")
	main.blueprint_menu.close()
	bm.toggle_prefabs()
	man.open()
	man._unhandled_input(_action("build_menu"))
	check(not man.is_open(), "T closes the manual")
	man.open()
	bm.toggle()
	man._process(0.0)
	check(not man.is_open(), "the manual closes when build mode ends")
	inv.load_data({})
	bm.select(0)


## v2.10.6: something on a corner where a ready-made building's pillar stands
## refuses the blueprint (it could never be finished), not only something on
## a foundation square. Two halves: the physics world needs a step to see the
## new body.
var _post_blocker: StaticBody3D
func _start_post_block() -> void:
	var b = main.building
	var post_c: Vector3 = b.slot_center({"kind": "post", "cx": -2, "cz": 0, "dir": 0, "level": 0})
	_post_blocker = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 3.0, 0.3)
	cs.shape = box
	_post_blocker.add_child(cs)
	main.add_child(_post_blocker)
	_post_blocker.global_position = Vector3(post_c.x, main.terrain.surface_height(post_c.x, post_c.z) + 1.0, post_c.z)


func _check_post_block() -> void:
	var b = main.building
	var bm = main.build_mode
	b.load_data([])
	for id in b.sites.keys():
		b.remove_site(id)
	var blocked: Dictionary = bm.evaluate_prefab("platform", -4, -2, 0)
	check(not blocked.ok and blocked.reason == "Something is in the way", "a crate on a pillar's corner refuses the platform (%s)" % blocked.reason)
	_post_blocker.free()


## v2.5: the walled compound and the bunker with a well.
func _test_compound_bunker() -> void:
	var b = main.building
	var bm = main.build_mode
	var inv = main.inventory
	var player = main.player
	var t = main.terrain
	var Prefabs = load("res://scripts/prefabs.gd")
	t.load_data({})
	b.load_data([])
	b.sites_load_data([])
	inv.load_data({})
	check(Prefabs.ORDER.has("compound") and Prefabs.ORDER.has("bunker"), "the compound and the bunker are in the list")
	# The compound: 16 foundations round an open 3 x 3 yard, 20 walls with a gate.
	var ce: Array = Prefabs.entries("compound")
	var count := func(list: Array, type: String) -> int: return list.filter(func(e): return e.type == type).size()
	check(count.call(ce, "foundation") == 16 and count.call(ce, "doorway") == 1 and count.call(ce, "slit_wall") == 3 and count.call(ce, "wall") == 16, "a compound is 16 foundations, 16 walls, 3 gun slits and a gate")
	check(not ce.any(func(e): return e.type == "foundation" and e.cx in [1, 2, 3] and e.cz in [1, 2, 3]), "its yard is left open")
	var cev: Dictionary = bm.evaluate_prefab("compound", -5, -11, 0)
	check(cev.ok, "a compound fits in the base (%s)" % cev.reason)
	if cev.ok:
		var cid: int = b.add_site("compound", cev.plan, cev.y)
		inv.add_all(b.site_cost(cid))
		player.position = Vector3(-14, t.surface_height(-14, -16), -16)
		var n := 0
		for i in 60:
			player.stamina = player.STAMINA_MAX
			if not b.sites.has(cid) or main.build_site_step(cid) == "":
				break
			n += 1
		check(not b.sites.has(cid) and n == ce.size(), "the compound goes up in full (%d of %d)" % [n, ce.size()])
		var standing: Array = b.keys_of(["wall", "slit_wall", "doorway"])
		check(standing.size() == 20 and standing.all(func(k): return b.support.get(k, 0.0) >= b.MIN_SUPPORT), "all 20 of its walls stand (%d)" % standing.size())
		check(inv.weight() < 0.01, "it used up exactly its price")
	b.load_data([])
	t.load_data({})
	inv.load_data({})
	# The bunker: everything but the well goes up; the well waits for its shaft.
	var be: Array = Prefabs.entries("bunker")
	check(be.back().type == "well" and be.back().cx == 1 and be.back().cz == 1 and count.call(be, "foundation") == 8 and count.call(be, "metal_door") == 1 and count.call(be, "roof") == 9, "a bunker is 8 foundations round a well, a metal door and a full roof")
	var at := Vector2i(7, -3)  # clear of earlier tests' pieces (their bodies go at the end of the frame)
	var bev: Dictionary = bm.evaluate_prefab("bunker", at.x, at.y, 0)
	check(bev.ok, "a bunker fits in the base (%s)" % bev.reason)
	if not bev.ok:
		return
	var bid: int = b.add_site("bunker", bev.plan, bev.y)
	inv.add_all(b.site_cost(bid))
	check(b.site_cost(bid).get("stone", 0) == 8, "its price includes the well's stone")
	player.position = Vector3(12, t.surface_height(12, -8), -8)
	var m := 0
	for i in 60:
		player.stamina = player.STAMINA_MAX
		if not b.sites.has(bid) or main.build_site_step(bid) == "":
			break
		m += 1
	check(m == be.size() - 1 and b.sites.has(bid) and b.sites[bid].todo.size() == 1, "all but the well goes up (%d of %d)" % [m, be.size()])
	check(b.site_prompt(bid, main._cost_text).contains("Dig a pit at least 3.5 m"), "the blueprint says to dig the shaft: " + b.site_prompt(bid, main._cost_text))
	# Dig the shaft in the middle square from inside, then the well goes up.
	var mid := Vector2((at.x + 1) * b.CELL + b.CELL * 0.5, (at.y + 1) * b.CELL + b.CELL * 0.5)
	var left: Dictionary = b.site_cost(bid)
	check(inv.count_of("wood") == left.get("wood", 0) and inv.count_of("stone") == left.get("stone", 0) and inv.count_of("nails") == 0, "only the well's materials are left in your pockets")
	inv.load_data({})
	for i in 20:
		player.stamina = player.STAMINA_MAX
		main.dig_at(Vector3(mid.x + 0.5, 0, mid.y + 0.5), false, "pickaxe")
	inv.load_data({})
	inv.add_all(left)
	check(t.depth_at(mid.x, mid.y) >= b.WELL_DEPTH - 0.001, "a shaft dug in the middle (%.2f m)" % t.depth_at(mid.x, mid.y))
	check(b.keys_of(["foundation"]).size() == 8 and b.keys_of(["roof"]).size() == 9, "digging it doesn't bring the bunker down")
	player.stamina = player.STAMINA_MAX
	var wk: String = main.build_site_step(bid)
	check(wk != "" and b.pieces[wk].type == "well" and not b.sites.has(bid), "then E puts the well up and the bunker is done")
	check(inv.weight() < 0.01, "it used up exactly its price")
	# Saved like any other blueprint.
	var ev2: Dictionary = bm.evaluate_prefab("bunker", 4, 4, 1)
	var s2: int = b.add_site("bunker", ev2.plan, ev2.y)
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	b.sites_load_data([])
	main.apply_save_data(data)
	check(b.sites.size() == 1 and b.sites.values()[0].prefab == "bunker" and b.sites.values()[0].todo.size() == be.size(), "a bunker blueprint is saved and loaded")
	b.remove_site(s2)
	b.sites_load_data([])
	b.load_data([])
	t.load_data({})
	inv.load_data({})
	player.stamina = player.STAMINA_MAX


## v1.9: free turning, ready-made buildings (blueprints) and the horde button.
func _test_building_v19() -> void:
	var b = main.building
	var bm = main.build_mode
	var inv = main.inventory
	var player = main.player
	var Prefabs = load("res://scripts/prefabs.gd")
	main.terrain.load_data({})
	b.load_data([])
	inv.load_data({})
	player.position = Vector3(-14, main.terrain.surface_height(-14, 12), 12)
	# Turning a grid slot four times brings it back; walls stay round their squares.
	var ok_turns := true
	for e in Prefabs.entries("long_cabin") + Prefabs.entries("watchtower"):
		var sl: Dictionary = {"kind": e.kind, "cx": e.cx, "cz": e.cz, "dir": e.dir, "level": e.level}
		var t: Dictionary = sl
		for i in 4:
			t = Prefabs.turn_slot(t)
		if t.cx != sl.cx or t.cz != sl.cz or posmod(int(t.dir), 4) != posmod(int(sl.dir), 4):
			ok_turns = false
	check(ok_turns, "a blueprint slot turned four times comes back to where it was")
	var all_round := true
	for turns in 4:
		var plan: Array = Prefabs.placed("cabin", 3, -2, turns, b.PIECES)
		var cells := {}
		for e in plan:
			if e.type == "foundation":
				cells[Vector2i(e.slot.cx, e.slot.cz)] = true
		for e in plan:
			if e.slot.kind == "edge" and e.slot.level == 0:
				if not b.edge_cells(e.slot).any(func(c): return cells.has(c)):
					all_round = false
			if e.slot.kind == "cell" and not cells.has(Vector2i(e.slot.cx, e.slot.cz)):
				all_round = false
		if cells.size() != 4:
			all_round = false
	check(all_round, "a turned cabin keeps its walls and roof on its own squares (all 4 ways)")
	# Laying a blueprint is free; E builds it piece by piece.
	bm.toggle()
	bm.toggle_prefabs()
	check(bm.prefab_mode and bm.status_text().begins_with("BUILDING: Shelter"), "T switches build mode to ready-made buildings")
	bm.select(Prefabs.ORDER.find("cabin"))
	var ev: Dictionary = bm.evaluate_prefab("cabin", 4, -7, 1)
	check(ev.ok, "a cabin fits on open sand in the base (%s)" % ev.reason)
	bm.dir = 1
	bm.can_build = true
	bm.prefab_plan = ev.plan
	bm.prefab_y = ev.y
	var sid: int = bm.place_prefab()
	check(sid > 0 and b.sites.has(sid) and b.pieces.is_empty(), "left click lays its blueprint and builds nothing yet")
	check(inv.weight() < 0.01, "laying a blueprint costs nothing")
	check(not bm.evaluate_prefab("cabin", 4, -7, 1).ok, "a second one can't go on top of it")
	check(b.sites[sid].node.get_child_count() == Prefabs.entries("cabin").size(), "every piece shows as a blue blueprint (%d)" % b.sites[sid].node.get_child_count())
	var cost: Dictionary = b.site_cost(sid)
	check(cost == Prefabs.total_cost("cabin", b.PIECES), "the blueprint needs %s" % str(cost))
	check(main.build_site_step(sid) == "", "without materials nothing goes up")
	check(b.site_prompt(sid, main._cost_text).contains("next wooden foundation"), "the prompt names the next piece: " + b.site_prompt(sid, main._cost_text))
	inv.add_all({"wood": 4, "nails": 4})
	player.stamina = player.STAMINA_MAX
	var k1: String = main.build_site_step(sid)
	check(k1 != "" and b.pieces.has(k1) and b.pieces[k1].type == "foundation" and inv.count_of("wood") == 0, "E builds the first foundation and pays for it")
	check(b.sites[sid].todo.size() == Prefabs.entries("cabin").size() - 1, "and it comes off the blueprint")
	# The rest: wood and nails in a chest in reach, scrap for the roof in pockets.
	var need: Dictionary = b.site_cost(sid)
	var cs := {"kind": "obj", "cx": -7, "cz": 5, "dir": 0, "level": 0}
	var ck: String = b.place("chest", cs, b.evaluate("chest", cs).y)
	b.storage_of(ck).add_all({"wood": need.get("wood", 0), "nails": need.get("nails", 0)})
	player.position = Vector3(-13, main.terrain.surface_height(-13, 9), 9)
	inv.add("scrap", need.get("scrap", 0))
	var built := 1
	for i in 60:
		player.stamina = player.STAMINA_MAX
		if not b.sites.has(sid) or main.build_site_step(sid) == "":
			break
		built += 1
	check(not b.sites.has(sid) and built == Prefabs.entries("cabin").size(), "holding E builds the whole cabin (%d of %d pieces)" % [built, Prefabs.entries("cabin").size()])
	check(b.storage_of(ck).count_of("wood") == 0 and inv.count_of("scrap") == 0, "paid from the chest and your pockets")
	var roofs: Array = b.keys_of(["roof"])
	check(roofs.size() == 4 and roofs.all(func(k): return b.support.get(k, 0.0) >= b.MIN_SUPPORT), "its roof stands on the walls (%d squares)" % roofs.size())
	check(b.keys_of(["doorway"]).size() == 1 and b.keys_of(["window"]).size() == 1, "with a door and a window")
	# Every ready-made building can be built in full.
	var spots := {"shelter": Vector2i(-2, -10), "watchtower": Vector2i(1, 4), "gatehouse": Vector2i(-9, -4), "long_cabin": Vector2i(3, 2), "platform": Vector2i(-4, -2)}
	for id in spots:
		var at: Vector2i = spots[id]
		var pev: Dictionary = bm.evaluate_prefab(id, at.x, at.y, 0)
		if not pev.ok:
			check(false, "%s fits (%s)" % [id, pev.reason])
			continue
		var site: int = b.add_site(id, pev.plan, pev.y)
		inv.load_data({})
		inv.add_all(b.site_cost(site))
		var n := 0
		for i in 80:
			player.stamina = player.STAMINA_MAX
			if not b.sites.has(site) or main.build_site_step(site) == "":
				break
			n += 1
		check(not b.sites.has(site), "the %s goes up in full (%d of %d)" % [id, n, Prefabs.entries(id).size()])
	# Blueprints are saved.
	var pev2: Dictionary = bm.evaluate_prefab("shelter", -6, 8, 2)
	var s2: int = b.add_site("shelter", pev2.plan, pev2.y)
	inv.load_data({})
	inv.add_all({"wood": 4, "nails": 4})
	main.build_site_step(s2)
	var data: Dictionary = main.collect_save_data()
	b.sites_load_data([])
	main.apply_save_data(JSON.parse_string(JSON.stringify(data)))
	check(b.sites.size() == 1 and b.sites.values()[0].todo.size() == Prefabs.entries("shelter").size() - 1, "a half-built blueprint is saved and loaded")
	bm.toggle_prefabs()
	# Walls meeting at a corner both fit (the room check left room for the corner).
	var wa := {"kind": "edge", "cx": -10, "cz": 10, "dir": 1, "level": 0}
	b.place("wall", wa, b.evaluate("wall", wa).y)
	var wb := {"kind": "edge", "cx": -11, "cz": 10, "dir": 0, "level": 0}
	check(b.space_free("wall", wb, b.evaluate("wall", wb).y), "a wall fits against the end of another at a corner")
	b.remove(b.slot_key(wa), false)
	# Free turning: objects in 15° steps, walls a quarter at a time.
	bm.select(Building_index("chest"))
	bm.dir = 0
	bm.turn = 0
	bm.fine_turn(1)
	check(bm.dir == 0 and bm.turn == 1 and bm.heading() == 15, "X turns a chest 15°")
	bm.fine_turn(-1)
	bm.fine_turn(-1)
	check(bm.dir == 3 and bm.turn == 5 and bm.heading() == 345, "Z turns it back past north (%d°)" % bm.heading())
	var ts := {"kind": "obj", "cx": -9, "cz": 9, "dir": 1, "level": 0, "turn": 2}
	var tk: String = b.place("chest", ts, b.evaluate("chest", ts).y)
	var yaw: float = b.pieces[tk].node.rotation.y
	check(absf(angle_difference(yaw, -PI / 2 - PI / 6)) < 0.01, "a chest turned 90° + 30° stands that way (%.2f)" % yaw)
	data = main.collect_save_data()
	b.load_data([])
	main.apply_save_data(JSON.parse_string(JSON.stringify(data)))
	check(b.pieces.has(tk) and absf(angle_difference(b.pieces[tk].node.rotation.y, yaw)) < 0.01, "and stays turned after loading")
	bm.select(Building_index("wall"))
	bm.dir = 0
	bm.fine_turn(1)
	check(bm.dir == 1 and bm.turn == 0, "walls turn a quarter with X")
	check(bm.status_text().contains("[T] building manual"), "build mode lists its keys")
	bm.toggle()
	# The horde button.
	var w = main.waves
	main.day_night.restore(main.day_night.day, 10.0)
	main.mutants.clear()
	check(main.horde_stand != null and main.horde_prompt().begins_with("[E] Press the red button"), "the horde stand by the spawn point: " + main.horde_prompt())
	var cash0: int = main.shop.cash
	check(main.press_horde_button() and w.active and w.called and w.to_spawn > 0, "pressing it calls a horde by day (%d mutants)" % w.to_spawn)
	var out0: int = w.remaining()
	check(main.press_horde_button() and w.remaining() > out0 and w.stats.size == w.remaining(), "pressing it again while the horde is out sends more (%d -> %d)" % [out0, w.remaining()])
	check(main.horde_prompt().begins_with("[E] Press again"), "and the prompt says so: " + main.horde_prompt())
	check(w.boosted and w.called, "the extra mutants come in faster groups")
	w.to_spawn = w.HORDE_CAP
	check(not main.press_horde_button() and main.horde_prompt().contains("the most at once"), "but no more than %d at once" % w.HORDE_CAP)
	w.to_spawn = w.queue.size()
	w._spawn_group()
	var stand: Vector3 = main.horde_stand.global_position
	var near: Array = main.mutants.alive().filter(func(m): return m.hunter and Vector2(m.position.x - stand.x, m.position.z - stand.z).length() < w.CALL_RADIUS + 8.0)
	check(not near.is_empty() and near.size() == w.hunters().size(), "they come from about %d m away (%d so far)" % [int(w.CALL_RADIUS), near.size()])
	data = main.collect_save_data()
	main.apply_save_data(JSON.parse_string(JSON.stringify(data)))
	check(w.active and w.called, "a horde out by day is saved and loaded")
	var c: Dictionary = w.cash_for({"called": true, "bounty": 30, "wave": 5, "pieces": 10, "cleared": false})
	check(c.cash == 30 and c.cash_night == 0, "a horde pays only the bounty (%d)" % c.cash)
	check(w.summary_lines({"called": true, "cleared": true})[0] == "Horde wiped out!", "and has its own summary")
	w.end_wave(false)
	main.mutants.clear()
	check(main.shop.cash >= cash0, "the horde ends")
	b.load_data([])
	b.sites_load_data([])
	inv.load_data({})
	player.stamina = player.STAMINA_MAX


## v1.11: trees and the axe, loose stones, machines, log stakes.
func _test_resources() -> void:
	var b = main.building
	var inv = main.inventory
	var props = main.props
	var player = main.player
	var Items = load("res://scripts/items.gd")
	b.load_data([])
	inv.load_data({})
	main.mutants.clear()
	# Trees and stones in the world.
	check(props.trees.size() >= 80, "trees grow in groves and alone (%d)" % props.trees.size())
	var nearest := INF
	for t in props.trees:
		nearest = minf(nearest, Vector2(t.node.position.x, t.node.position.z).length())
	check(nearest > 42.0, "none inside the biggest build zone (nearest %.0f m)" % nearest)
	var close: int = props.pebbles.filter(func(pb): return Vector2(pb.pos.x, pb.pos.z).length() < 41.0).size()
	check(props.pebbles.size() >= 150 and close >= 20, "loose stones lie about, %d near the base" % close)
	# Aiming at a tree with the axe.
	var tid := 0
	var tn: Node3D = props.trees[tid].node
	var tp: Vector3 = tn.global_position
	player.position = Vector3(tp.x + 1.6, main.terrain.surface_height(tp.x + 1.6, tp.z), tp.z)
	player.rotation.y = PI * 0.5  # facing -x, the tree
	player.head.rotation.x = 0.0
	inv.add("axe", 1)
	inv.selected = 0
	check(main.tree_under_crosshair() == tid, "the axe finds the tree in front of you (%d)" % main.tree_under_crosshair())
	check(main.axe_prompt().contains("[LMB] Chop"), "prompt: " + main.axe_prompt().replace("\n", " / "))
	# Chopping it down.
	var hits: int = props.trees[tid].hits
	var logs := 0
	for i in hits - 1:
		logs += main.chop_tree(tid)
	check(logs == 0 and main.tree_hits_left(tid) == 1, "each blow brings it closer (%d hits)" % hits)
	var data: Dictionary = main.collect_save_data()
	main.apply_save_data(JSON.parse_string(JSON.stringify(data)))
	check(main.tree_hits_left(tid) == 1, "a half-chopped tree is saved")
	logs = main.chop_tree(tid)
	check(logs == props.trees[tid].logs and inv.count_of("log") == logs and main.felled_trees.has(tid), "the last blow fells it: %d logs" % logs)
	check(main.tree_under_crosshair() == -1, "a felled tree can't be chopped again")
	data = main.collect_save_data()
	main.felled_trees = {}
	main.apply_save_data(JSON.parse_string(JSON.stringify(data)))
	check(main.felled_trees.has(tid) and not props.trees[tid].node.visible, "felled trees stay felled after loading")
	var day: int = main.day_night.day
	main._regrow(day + 2)
	check(main.felled_trees.has(tid), "not grown back after 2 days")
	main._regrow(day + 3)
	check(not main.felled_trees.has(tid) and props.trees[tid].node.visible and props.trees[tid].node.collision_layer == 1, "grown back after 3")
	# Logs: split by hand at the workbench, or 5 wood each at a sawmill.
	check(Items.RECIPES.has("axe") and Items.RECIPES.wood.cost == {"log": 1} and Items.RECIPES.wood.count == 2, "the workbench makes axes and splits logs into 2 wood")
	# Loose stones.
	var pid := 0
	var stone0: int = inv.count_of("stone")
	check(main._prompt_for("pebble:0") == "[E] Pick up stone", "loose stones say E picks them up")
	check(main.pick_pebble(pid) and inv.count_of("stone") == stone0 + 1, "E picks a stone up")
	check(not main.pick_pebble(pid), "and it is gone")
	data = main.collect_save_data()
	main.taken_pebbles = {}
	main.apply_save_data(JSON.parse_string(JSON.stringify(data)))
	check(main.taken_pebbles.has(pid), "picked stones stay picked after loading")
	main._regrow(day + 2)
	check(not main.taken_pebbles.has(pid) and props.pebbles[pid].area.collision_layer != 0, "and turn up again two days later")
	# Machines come by drone.
	var kits := {}
	for e in main.shop.DRONE:
		for it in e.items:
			if it.begins_with("kit_"):
				kits[it] = e.price
	check(kits.has("kit_sawmill") and kits.has("kit_crusher") and kits.has("kit_press"), "the drone flies in a sawmill, a rock crusher and a nail press (%s)" % str(kits))
	# A sawmill next to a fuelled generator, by day.
	main.day_night.restore(day, 10.0)
	var gs := {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0}
	var gk: String = b.place("generator", gs, b.evaluate("generator", gs).y)
	b.pieces[gk].fuel = 2.0
	var ss := {"kind": "obj", "cx": -8, "cz": 9, "dir": 0, "level": 0}
	var sk: String = b.place("sawmill", ss, b.evaluate("sawmill", ss).y)
	main.power.tick(0.25)
	check(not b.pieces[gk].running, "by day an idle generator stays off")
	inv.load_data({})
	inv.add("log", 4)
	check(main._prompt_for("machine:" + sk).contains("[E] Load log"), "the sawmill prompt: " + main._prompt_for("machine:" + sk).replace("\n", " / "))
	var r: Array = main.use_machine(sk)
	check(r[0] == 4 and b.pieces[sk].input == 4 and inv.count_of("log") == 0, "E loads the logs into it")
	main.power.tick(0.25)
	check(b.pieces[gk].running and b.pieces[sk].powered, "the generator starts up for it, by day")
	for i in 24:
		main.power.tick(0.25)
	check(b.pieces[sk].output == 5 and b.pieces[sk].input == 3, "a log becomes 5 wood in 6 s (%d)" % b.pieces[sk].output)
	data = main.collect_save_data()
	b.load_data([])
	main.apply_save_data(JSON.parse_string(JSON.stringify(data)))
	check(b.pieces.has(sk) and b.pieces[sk].output == 5 and b.pieces[sk].input == 3, "what is in a machine is saved")
	r = main.use_machine(sk)
	check(r[1] == 5 and inv.count_of("wood") == 5, "E takes the wood")
	# A crusher out of reach of power does nothing.
	var cs := {"kind": "obj", "cx": -14, "cz": 9, "dir": 0, "level": 0}
	var ck: String = b.place("crusher", cs, b.evaluate("crusher", cs).y)
	inv.add("stone", 6)
	main.use_machine(ck)
	for i in 70:
		main.power.tick(0.25)
	check(b.pieces[ck].output == 0 and main._prompt_for("machine:" + ck).contains("no power"), "a crusher without power waits")
	b.connect_cable(gk, ck)
	b.pieces[gk].fuel = 2.0
	for i in 70:
		main.power.tick(0.25)
	check(b.pieces[ck].output == 1 and b.pieces[ck].input == 3, "cabled up it grinds 3 stone into a cement bag in 15 s")
	# Demolishing gives the machine back in its crate.
	inv.load_data({})
	main.hammer_demolish(ck)
	main.hammer_demolish(ck)
	check(inv.count_of("kit_crusher") == 1, "demolished, the crusher goes back in its crate")
	# Log stakes.
	var ls := {"kind": "obj", "cx": -12, "cz": 12, "dir": 0, "level": 0}
	var lk: String = b.place("log_stakes", ls, b.evaluate("log_stakes", ls).y)
	check(b.PIECES.log_stakes.cost.has("log"), "log stakes are made of logs")
	var w = main.mutants.spawn("walker", b.pieces[lk].node.global_position)
	w.set_physics_process(false)
	main.traps.tick(0.1)
	check(w.health < 100.0, "log stakes bite a mutant on them (%.0f)" % w.health)
	main.mutants.clear()
	b.load_data([])
	inv.load_data({})
	main.day_night.restore(day, 10.0)
	# Build mode colours a weakly held piece.
	var bm = main.build_mode
	bm.can_build = true
	bm.support_preview = 90.0
	var solid = bm.ghost_material()
	bm.support_preview = 40.0
	var mid = bm.ghost_material()
	bm.support_preview = 22.0
	var weak = bm.ghost_material()
	check(solid != mid and mid != weak and weak != bm._bad_mat, "the preview goes green, yellow, orange as support drops")
	bm.support_preview = -INF
	bm.can_build = false


func Building_index(t: String) -> int:
	return main.building.ORDER.find(t)


## v1.8: cables and switches, powered turrets, gates closing at night, the lock.
func _test_wiring() -> void:
	var b = main.building
	var pw = main.power
	var inv = main.inventory
	var player = main.player
	main.terrain.load_data({})
	b.load_data([])
	inv.load_data({})
	var put := func(t: String, slot: Dictionary) -> String:
		return b.place(t, slot, b.evaluate(t, slot).y)
	var gk: String = put.call("generator", {"kind": "obj", "cx": -9, "cz": 2, "dir": 0})
	var sk: String = put.call("switch", {"kind": "obj", "cx": -9, "cz": 5, "dir": 0})
	var lk: String = put.call("floodlight", {"kind": "obj", "cx": -9, "cz": 8, "dir": 0})
	var plug: String = put.call("floodlight", {"kind": "obj", "cx": -8, "cz": 2, "dir": 0})
	var tk: String = put.call("turret", {"kind": "obj", "cx": -5, "cz": 5, "dir": 0})
	var ck: String = put.call("chest", {"kind": "obj", "cx": -7, "cz": 5, "dir": 0})
	b.pieces[gk].fuel = 5.0
	main.day_night.restore(main.day_night.day, 22.0)
	pw.tick(0.25)
	check(b.pieces[plug].powered, "a floodlight right next to a generator is plugged in")
	check(not b.pieces[lk].powered, "one further away needs a cable")
	# Laying cable by hand.
	inv.add("cable", 40)
	inv.selected = 0
	check(main.holding("cable"), "holding the cable")
	check(main.cable_click(ck) != "", "chests can't be cabled")
	check(main.cable_click(gk) == "" and main.cable_from == gk, "click the generator to start a cable")
	var cost: int = b.cable_cost(gk, sk)
	check(main.cable_click(sk) == "" and b.cables.size() == 1 and inv.count_of("cable") == 40 - cost, "then the switch to connect it (%d cable)" % cost)
	main.cable_click(sk)
	main.cable_click(lk)
	main.cable_click(sk)
	main.cable_click(tk)
	check(b.cables.size() == 3, "switch to floodlight and switch to turret (%d cables)" % b.cables.size())
	check(main.cable_prompt(lk).begins_with("Floodlight"), "cable prompt: " + main.cable_prompt(lk).replace("\n", " / "))
	pw.tick(0.25)
	check(not b.pieces[lk].powered and not b.pieces[tk].powered, "with the switch off, no power gets past it")
	check(main._prompt_for("switch:" + sk).begins_with("[E] Turn on"), "switch prompt: " + main._prompt_for("switch:" + sk))
	main.interact("switch:" + sk)
	check(b.pieces[sk].open and b.pieces[lk].powered and b.pieces[lk].light.visible and b.pieces[tk].powered, "switched on, the floodlight lights and the turret has power")
	var far := {"kind": "obj", "cx": -9, "cz": 22, "dir": 0}
	var fk2: String = put.call("floodlight", far)
	check(b.cable_problem(lk, fk2).begins_with("Too far"), "a cable can only be so long: " + b.cable_problem(lk, fk2))
	# Saved, and older saves get cables in the old reach.
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	check(data.cables.size() == 3, "cables are saved")
	main.apply_save_data(data)
	check(b.cables.size() == 3 and b.pieces[sk].open, "and loaded, switch still on")
	data.erase("cables")
	main.apply_save_data(data)
	check(b.cables.size() == 2 and b.cables.all(func(c): return gk in c), "older saves: the generator is cabled to both lights within 18 m (%d)" % b.cables.size())
	# Taking cables up gives the cable back.
	var had: int = inv.count_of("cable")
	check(main.cable_click(gk, true) == "" and b.cables_of(gk).is_empty() and inv.count_of("cable") > had, "right click takes up a piece's cables and gives them back")
	b.load_data([])
	# Gates close by themselves at night; the metal door locks.
	var gate := {"kind": "edge", "cx": -9, "cz": 4, "dir": 0}
	var dk: String = put.call("doorway", gate)
	b.set_gate(dk, true)
	player.position = Vector3(-30, main.terrain.surface_height(-30, 30), 30)
	main.day_night.restore(main.day_night.day, 12.0)
	pw.tick(b.AUTO_CLOSE + 1.0)
	check(b.pieces[dk].open, "by day an open gate stays open")
	main.day_night.restore(main.day_night.day, 22.0)
	player.global_position = b.pieces[dk].node.global_position
	pw.tick(1.0)
	check(b.pieces[dk].open, "at night it waits while you stand in it")
	player.position = Vector3(-30, main.terrain.surface_height(-30, 30), 30)
	pw.tick(1.0)
	check(not b.pieces[dk].open, "and closes by itself once you have gone")
	var md := {"kind": "edge", "cx": -7, "cz": 4, "dir": 0}
	var mk: String = put.call("metal_door", md)
	check(main.lock_door("gate:" + mk) and b.pieces[mk].locked, "R locks a shut metal door")
	main.interact("gate:" + mk)
	check(not b.pieces[mk].open and main._prompt_for("gate:" + mk).contains("locked"), "a locked door won't open")
	b.damage(mk, 200.0)
	check(is_equal_approx(b.pieces[mk].hp, 1300.0), "and takes half damage (%.0f)" % b.pieces[mk].hp)
	var bsave: Array = JSON.parse_string(JSON.stringify(b.save_data()))
	b.load_data(bsave)
	check(b.pieces[mk].get("locked", false), "the lock is saved")
	main.lock_door("gate:" + mk)
	main.interact("gate:" + mk)
	check(not b.pieces[mk].locked and b.pieces[mk].open, "unlocked, it opens")
	check(not main.lock_door("gate:" + mk) or b.pieces[mk].get("locked", false) == false, "an open door can't be locked")
	b.load_data([])
	inv.load_data({})
	main.day_night.restore(main.day_night.day, 12.0)


## v2.0 physics pass: knockback, stagger, blasts, falls, debris, shoves.
var phys := {}


## Weapon tuning and the instant effects of hits and shoves.
func _test_physics() -> void:
	var ms = main.mutants
	var W: Dictionary = main.melee.WEAPONS
	var G: Dictionary = main.guns.GUNS
	ms.clear()
	check(W.pipe.knock > W.axe.knock and W.axe.knock > W.machete.knock and W.pipe.stagger > W.machete.stagger, "the pipe shoves and staggers most, the machete least")
	check(G.shotgun.knock * G.shotgun.pellets > G.rifle.knock and G.rifle.knock > G.pistol.knock, "a full shotgun blast shoves more than a rifle round, a pistol least")
	var a = ms.spawn("walker", Vector3(70, 0, 70))
	var c = ms.spawn("walker", Vector3(74, 0, 70))
	a.take_hit(W.pipe.damage, a.global_position, Vector3.RIGHT, W.pipe.knock, W.pipe.stagger)
	c.take_hit(W.machete.damage, c.global_position, Vector3.RIGHT, W.machete.knock, W.machete.stagger)
	check(a.knock.x > c.knock.x * 2.0 and a.stagger_t > c.stagger_t, "a pipe hit knocks a walker back further and longer than a machete (%.1f / %.1f m/s)" % [a.knock.x, c.knock.x])
	c.state = c.State.ATTACK
	c._attack_t = 0.2
	c.take_hit(1.0, c.global_position, Vector3.RIGHT, 2.0, 0.4)
	check(c.state == c.State.CHASE and c._attack_t < 0.0, "a stagger cuts its swing short")
	var t: float = c.stagger_t
	c.take_hit(1.0, c.global_position, Vector3.RIGHT, 0.8, 0.0)
	check(is_equal_approx(c.stagger_t, t), "turret-style hits with no stagger don't stunlock it")
	var r = ms.spawn("runner", Vector3(78, 0, 70))
	r.take_hit(1.0, r.global_position, Vector3.RIGHT, 9.0, 9.0)
	check(r.stagger_t <= r.STAGGER_MAX + 0.001, "a stagger never lasts longer than %.1f s" % r.STAGGER_MAX)
	var br = ms.spawn("brute", Vector3(82, 0, 70))
	br.blast(br.global_position - Vector3(2, 0, 0), 11.0, 6.5, 1.2)
	a.blast(a.global_position - Vector3(2, 0, 0), 11.0, 6.5, 1.2)
	check(a.velocity.y > 5.0 and br.velocity.y < 2.0 and br.knock.x < a.knock.x * 0.4, "a blast throws a walker up and away, a brute barely moves")
	ms.clear()
	# A Brute's fist shoves you, a walker's claw a little, acid not at all.
	var p = main.player
	p.knock = Vector3.ZERO
	main.survival.health = 100.0
	main._on_player_hit(5.0, p.global_position + Vector3(-1, 0, 0), "spitter")
	check(p.knock == Vector3.ZERO, "acid doesn't shove you")
	main._on_player_hit(5.0, p.global_position + Vector3(-1, 0, 0), "walker")
	var wk: float = p.knock.x
	p.knock = Vector3.ZERO
	main._on_player_hit(5.0, p.global_position + Vector3(-1, 0, 0), "brute")
	check(wk > 0.5 and p.knock.x > wk * 3.0, "a brute's fist shoves you much harder than a walker's claw (%.1f / %.1f m/s)" % [p.knock.x, wk])
	p.knock = Vector3.ZERO
	p.velocity = Vector3.ZERO
	main.survival.health = 100.0


## Sets up the moving tests: walkers to hit, one dropped off a roof-high
## ledge, one from a step, a mine with walkers and debris round it, and you.
func _start_physics() -> void:
	var b = main.building
	var ms = main.mutants
	ms.clear()
	b.load_data([])
	main.terrain.load_data({})
	main.day_night.restore(main.day_night.day, 11.0)
	var slot := {"kind": "obj", "cx": -6, "cz": -10, "dir": 0, "level": 0}
	phys.mine_key = b.place("landmine", slot, b.evaluate("landmine", slot).y)
	var mine: Vector3 = b.pieces[phys.mine_key].node.global_position
	phys.mine = mine
	var pp := mine + Vector3(45, 0, 45)
	main.player.position = Vector3(pp.x, main.terrain.surface_height(pp.x, pp.z), pp.z)
	main.player.velocity = Vector3.ZERO
	main.player.knock = Vector3.ZERO
	phys.pipe = ms.spawn("walker", mine + Vector3(0, 0, 14))
	phys.machete = ms.spawn("walker", mine + Vector3(4, 0, 14))
	phys.near = ms.spawn("walker", mine + Vector3(3, 0, 0))     # 3 m from the mine
	phys.on = ms.spawn("walker", mine)                          # on it
	for k in ["high", "low"]:
		var at: Vector3 = mine + (Vector3(-10, 0, 14) if k == "high" else Vector3(-14, 0, 14))
		var w = ms.spawn("walker", at)
		w.global_position.y += 6.5 if k == "high" else 1.5
		phys[k] = w
	# A loose chunk of debris lying 2 m from the mine.
	var chunk := RigidBody3D.new()
	chunk.collision_layer = b.DEBRIS_LAYER
	chunk.collision_mask = 1
	chunk.mass = 4.0
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = Vector3(0.4, 0.2, 0.3)
	chunk.add_child(col)
	main.add_child(chunk)
	chunk.add_to_group("debris")
	chunk.global_position = mine + Vector3(-2, 0.4, 0)
	phys.chunk = chunk
	main.survival.health = 100.0


func _kick_physics() -> void:
	var W: Dictionary = main.melee.WEAPONS
	for k in ["pipe", "machete"]:
		var w = phys[k]
		phys[k + "_from"] = w.global_position
		w.take_hit(W[k].damage, w.global_position + Vector3(0, 1, 0), Vector3.LEFT, W[k].knock, W[k].stagger)
	phys.near_from = phys.near.global_position
	phys.on_from = phys.on.global_position
	phys.chunk_from = phys.chunk.global_position
	phys.near_top = phys.near.global_position.y
	main.traps.detonate(phys.mine_key)
	var p = main.player
	phys.player_from = p.global_position
	main._on_player_hit(10.0, p.global_position + Vector3(-1, 0, 0), "brute")


func _check_knockback() -> void:
	var pipe: float = phys.pipe_from.x - phys.pipe.global_position.x
	var machete: float = phys.machete_from.x - phys.machete.global_position.x
	check(pipe > 0.5 and pipe > machete * 2.0, "a pipe hit knocks a walker back %.2f m, a machete %.2f m" % [pipe, machete])
	var near: Vector3 = phys.near.global_position - phys.near_from
	check(near.x > 1.0 and phys.near_top > phys.near_from.y + 0.1, "the mine throws a walker 3 m away up and back (%.1f m)" % near.x)


func _check_physics() -> void:
	var hi = phys.high
	var lo = phys.low
	check(hi.last_fall_damage > 50.0 and hi.health < 100.0 and not hi.is_dead(), "a walker falling 6.5 m off a roof gets hurt (%.0f damage)" % hi.last_fall_damage)
	check(is_equal_approx(lo.health, 100.0), "a 1.5 m drop doesn't hurt")
	var thrown: float = phys.on.global_position.distance_to(phys.on_from)
	check(phys.on.is_dead() and thrown > 0.5, "the walker on the mine is blown apart and its body thrown (%.1f m)" % thrown)
	var cm: float = phys.chunk.global_position.distance_to(phys.chunk_from)
	check(cm > 1.0, "the blast scatters loose debris (%.1f m)" % cm)
	var pm: float = main.player.global_position.x - phys.player_from.x
	check(pm > 1.0, "a brute's fist knocks you back (%.1f m)" % pm)
	check(main.player.knock.length() < 0.5, "and the shove fades out")
	phys.chunk.queue_free()
	main.mutants.clear()
	main.building.load_data([])
	main.survival.health = 100.0
	main.player.position = main.player.spawn_point


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 1:
		# v2.23: the test crates and the horde button are developer mode's;
		# the tests run a normal game with them added.
		main.add_dev_tools()
	var player = main.player
	var terrain = main.terrain
	if frame > 2010 and frame < 2250 and not main.mutants.spits().is_empty():
		spit_seen = true
	if frame > 3920 and frame < 3990 and phys.has("near"):
		phys.near_top = maxf(phys.near_top, phys.near.global_position.y)
	if frame > 720 and frame < 811:
		ramp_top = maxf(ramp_top, player.position.y - ramp_base)
	if frame > 4290 and frame < 4600:
		_track_move_feel()
	if frame > 4590 and frame < 5730:
		_track_crowd()
	if frame > 5730 and frame < 6495:
		_track_attacks()
	if frame > 6940 and frame < 7900:
		main.survival.health = main.survival.MAX  # the pocket walker: only its way there matters
	match frame:
		2:
			check(main.has_method("collect_save_data") and player != null, "game scripts compiled and the world was built")
			if player == null:
				quit(1)
				return true
			check(terrain.get_child_count() >= 2, "terrain has mesh and collision")
			var mesh: Mesh = terrain.get_node("TerrainMesh").mesh
			var arrays := mesh.surface_get_arrays(0)
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var down := 0
			for n in normals:
				if n.y < 0.0:
					down += 1
			check(down == 0, "all terrain normals face up (%d down)" % down)
			check(main.props.get_child_count() > 300, "props spawned (%d)" % main.props.get_child_count())
			check(main.props.wreck_positions.size() > 0, "wrecks placed")
		120:
			var ground: float = terrain.height_at(player.position.x, player.position.z)
			check(player.is_on_floor(), "player standing on the ground after spawn")
			check(absf(player.position.y - ground) < 1.0, "player at ground height (y=%.2f ground=%.2f)" % [player.position.y, ground])
			player.rotation.y = PI  # face away from the flag pole
			start_pos = player.position
			# The exact height sampler must match the collision surface.
			var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
			var worst := 0.0
			var hits := 0
			var rng := RandomNumberGenerator.new()
			rng.seed = 5
			for i in 200:
				var x := rng.randf_range(-200, 200)
				var z := rng.randf_range(-200, 200)
				var q := PhysicsRayQueryParameters3D.create(Vector3(x, 200, z), Vector3(x, -50, z))
				q.collision_mask = 1
				q.exclude = [main.player.get_rid()]
				var hit := space.intersect_ray(q)
				if hit and hit.collider == terrain:
					hits += 1
					worst = maxf(worst, absf(hit.position.y - terrain.surface_height(x, z)))
			check(hits > 150 and worst < 0.05, "surface_height matches terrain collision (%d hits, worst %.3f m)" % [hits, worst])
			Input.action_press("move_forward")
		300:
			Input.action_release("move_forward")
			var moved := Vector2(player.position.x - start_pos.x, player.position.z - start_pos.z).length()
			check(moved > 8.0, "player walked forward (%.1f m)" % moved)
			check(player.position.y > -1.0, "player did not fall through the world")
			# Teleport to the edge and push outward: must stay inside the ring.
			player.position = Vector3(0, terrain.height_at(0, -224) + 1.0, -224)
			player.velocity = Vector3.ZERO
			Input.action_press("move_forward")
			Input.action_press("sprint")
		480:
			Input.action_release("move_forward")
			Input.action_release("sprint")
			var r := Vector2(player.position.x, player.position.z).length()
			check(r <= terrain.PLAY_RADIUS + 0.5, "player kept inside play area (r=%.1f)" % r)
			check(player.stamina < player.STAMINA_MAX, "sprinting uses stamina")
			# Crouch.
			player.position = Vector3(0, terrain.surface_height(0, 12) + 0.5, 12)
			player.velocity = Vector3.ZERO
			Input.action_press("crouch")
		540:
			check(player.crouching and player.head.position.y < 1.2, "crouch lowers the view")
			Input.action_release("crouch")
		570:
			check(not player.crouching, "stands up again after crouch")
			# Day/night: fast-forward and count the events.
			main.day_night.dusk_started.connect(func(_d): events.append("dusk"))
			main.day_night.night_started.connect(func(_d): events.append("night"))
			main.day_night.day_started.connect(func(_d): events.append("day"))
			main.day_night.time_scale = 400.0
		700:
			main.day_night.time_scale = 1.0
			check(events == ["dusk", "night", "day"], "day/night cycle fires dusk, night, day (%s)" % str(events))
			check(main.day_night.day == 2, "day counter advanced to 2")
			# Pause menu.
			main.pause_menu.open()
			check(paused, "pause menu pauses the game")
			main.pause_menu.resume()
			check(not paused, "resume unpauses")
			# Save -> change state -> load restores it.
			player.position = Vector3(30, terrain.surface_height(30, -40) + 0.01, -40)
			player.rotation.y = 1.25
			main.day_night.restore(4, 21.5)
			check(game.save_game("test"), "save_game writes a slot")
			var data: Dictionary = game.read_slot("test")
			check(not data.is_empty() and int(data.world.day) == 4, "saved slot reads back (day 4)")
			check(game.describe_slot("test").contains("Day 4 21:30"), "slot description: " + game.describe_slot("test"))
			player.position = Vector3(0, 50, 0)
			player.rotation.y = 0.0
			main.day_night.restore(1, 8.0)
			main.apply_save_data(data)
			check(player.position.distance_to(Vector3(30, terrain.surface_height(30, -40), -40)) < 0.1, "load restores player position")
			check(absf(player.rotation.y - 1.25) < 0.001, "load restores facing")
			check(main.day_night.day == 4 and absf(main.day_night.hour - 21.5) < 0.01, "load restores day and time")
			check(main.day_night.is_night(), "restored time is night")
			game.delete_slot("test")
			check(game.read_slot("test").is_empty(), "slot deleted")
			_test_loot()
			check(game.read_slot("does_not_exist").is_empty(), "missing slot reads as empty")
			# Title screen builds without errors.
			title = load("res://scenes/title.tscn").instantiate()
			root.add_child(title)
		705:
			main.map_ui.toggle()
			check(not main.map_ui.is_open(), "map closes")
		710:
			check(title.world.menu_mode and title.world.player == null, "title screen shows the world without a player")
			check(title._col.get_child_count() >= 5, "title menu has its buttons")
			title.show_page("new")
			var names: Array = title._col.get_children().filter(func(c): return c is Button).map(func(c): return c.text)
			check(names.has("Developer") and names.has("Peaceful"), "New game offers the developer mode: " + str(names))
			title.queue_free()
			check(title.world.test_box == null and title.world.horde_stand == null, "the title's world has no test crates or horde button")
		720:
			_start_ramp_walk()
		811:
			Input.action_release("move_forward")
			check(ramp_top > 1.8, "the player can walk up a ramp (climbed %.2f m)" % ramp_top)
			main.building.load_data([])
			_start_chase()
		900:
			var d: float = chase_walker.global_position.distance_to(main.player.global_position)
			check(chase_walker.state != chase_walker.State.WANDER and d < 8.0, "the walker spots you and chases (%.1f m away)" % d)
		1100:
			check(main.survival.health < 100.0, "the walker reaches you and claws (health %.0f)" % main.survival.health)
			_test_walker_hits()
			main.mutants.clear()
			main.survival.health = 100.0
			_test_waves()
		1220:
			var d := Vector2(march_walker.position.x, march_walker.position.z).length()
			check(d < 38.0, "a wave mutant marches on the base (%.1f m from the flag, started at 40)" % d)
			main.mutants.clear()
			_test_breaking()
			_start_break_in()
		1500:
			var b = main.building
			check(chase_walker.state == chase_walker.State.BREAK and chase_walker.break_key == break_wall, "a mutant blocked by a wall claws at it (state %d)" % chase_walker.state)
			check(b.pieces.has(break_wall) and b.pieces[break_wall].hp < 60.0, "the wall takes damage (%.0f hp)" % b.pieces.get(break_wall, {}).get("hp", 0.0))
			check(main.survival.health >= 100.0, "it can't claw you through the wall (health %.0f)" % main.survival.health)
		1800:
			check(not main.building.pieces.has(break_wall), "the wall breaks")
			check(main.building.find_children("*", "CPUParticles3D", true, false).size() > 0, "a broken wall leaves dust and debris")
		2000:
			check(main.survival.health < 100.0, "then the mutant gets through to you (health %.0f)" % main.survival.health)
			main.mutants.clear()
			main.building.load_data([])
			main.survival.health = 100.0
			_test_types()
			_start_spitter()
		2250:
			check(spit_seen, "the spitter lobs acid from a distance")
			check(main.survival.health < 100.0, "the acid burns you (health %.0f)" % main.survival.health)
			var d: float = chase_walker.global_position.distance_to(main.player.global_position)
			check(d > 5.0, "the spitter keeps its distance (%.1f m)" % d)
			main.mutants.clear()
			main.survival.health = 100.0
			var py: float = main.terrain.surface_height(8, -8)
			main.player.position = Vector3(8, py, -8)
			chase_walker = main.mutants.spawn("runner", Vector3(8, 0, -28))
			chase_walker.make_hunter(Vector3.ZERO)
			chase_walker.rotation.y = PI
		2350:
			var d: float = chase_walker.global_position.distance_to(main.player.global_position)
			check(d < 13.0, "a runner closes 20 m in under 2 seconds (%.1f m left)" % d)
			main.mutants.clear()
			main.survival.health = 100.0
			_test_pistol()
			var p = main.player
			p.position = Vector3(30, main.terrain.surface_height(30, -30), -30)
			p.rotation.y = 0.0
			chase_walker = main.mutants.spawn("walker", Vector3(30, 0, -44))
			chase_walker.rotation.y = 0.0  # looking away
			chase_walker.set_physics_process(false)
		2362:
			_test_long_guns()
			_test_traps()
			_test_power()
			_test_shop()
			_test_drone()
			_test_upgrades()
			_test_screen_fit()
			_test_difficulty_and_hints()
		2370:
			_start_turret()
		2490:
			var b = main.building
			var rec: Dictionary = b.pieces[turret_key]
			check(turret_near.health < 100.0, "the turret shoots a walker 12 m away (%.0f left)" % turret_near.health)
			check(rec.ammo < 30, "using rounds from its ammo box (%d left)" % rec.ammo)
			check(is_equal_approx(turret_far.health, 100.0), "but leaves one 30 m away alone")
			main.mutants.clear()
			rec.ammo = 0
			turret_near = main.mutants.spawn("walker", rec.node.global_position + Vector3(0, 0, -8))
			turret_near.set_physics_process(false)
		2560:
			check(is_equal_approx(turret_near.health, 100.0), "an empty turret doesn't shoot")
			main.mutants.clear()
			main.building.load_data([])
		2570:
			_test_digging()
		2640:
			_check_digging()
		2650:
			_start_pits()
		3130:
			_check_pits()
		3135:
			_test_trench_pieces()
			_test_mining()
			_test_well()
			_test_stability()
			_test_more_pieces_2()
			_test_fast_building()
			_test_wiring()
			_test_building_v19()
			_test_blueprint_tiers()
			_test_compound_bunker()
			_test_blueprint_menu()
			_test_build_manual()
			_start_post_block()
			_test_resources()
			_test_water()
			_test_farming()
			_test_market()
			_start_ladder()
		3300:
			_check_post_block()
			_check_debris()
			_check_ladder()
			_test_nav()
			_start_nav_walk()
		3900:
			_check_nav_walk()
			_test_physics()
			_start_physics()
		3920:
			_kick_physics()
		3950:
			_check_knockback()
		4010:
			_check_physics()
			_test_life()
			_start_life()
		4070:
			_check_life()
			_test_livable()
			_test_oases()
			_test_goals()
		4080:
			_test_throwables()
			_start_throws()
		4270:
			_check_throws()
			_test_survival_depth()
			_test_crafting_chain()
			_test_chest_feed()
			_test_purifier()
			_test_oil()
			_test_drone_weapons()
			_test_light_and_sky()
			_test_spring_sprinklers()
			_test_piped_purifier()
			_test_water_map()
			_test_base_status()
			_test_base_status_defences()
			_test_problem_marks()
			_test_spare_sprinklers()
			_test_map_outpost_focus()
			_test_status_outposts()
			_test_dusk_warning()
			_test_dusk_low_fuel()
			_test_low_gen_marks()
			_test_dusk_guide()
			_test_guide_me()
			_test_guide_marker()
			_test_guide_beep()
			_test_guide_fixed_count()
			_test_guide_ignore()
			_test_ignored_map_marks()
			_test_spare_guide()
			_test_turret_top_up()
			_test_generator_top_up()
			_test_top_up_places()
			_test_senses()
			_test_events()
			_start_shelter()
		4280:
			_check_shelter()
			_start_object_anim()
		4286:
			_check_object_anim()
		4290:
			_test_move_feel()
			_start_step(0.3)
		4380:
			_check_step(0.3)
			_start_step(0.5)
		4450:
			_check_step(0.5)
			_start_coyote()
		4590:
			_check_coyote()
			_test_crowd_maths()
			_test_ground_look()
			_test_piece_look()
			_test_nature_look()
			_test_water_look()
			_test_mutant_body()
			_test_effects()
			_test_fire_storm_look()
			_test_view_shake()
			_test_presets()
			_test_fps_bench()
			_test_debris()
			_test_lost_names()
			_start_pack()
		5070:
			_check_pack()
			_start_flank()
		5430:
			_check_flank()
			_start_line_of_fire()
		5730:
			_check_line_of_fire()
			_test_attack_maths()
			_start_swing("stand")
		5775:
			_check_swing("stand")
			_start_swing("circle")
		5820:
			_check_swing("circle")
			_start_swing("back")
		5865:
			_check_swing("back")
			_start_charge(false)
		6000:
			_check_charge(false)
			_start_charge(true)
		6200:
			_check_charge(true)
			_start_slam()
		6265:
			_check_slam()
			_start_acid()
		6280:
			_check_acid(false)
		6485:
			_check_acid(true)
			_start_corpses()
		6715:
			_check_corpses()
		6810:
			_check_corpse_drop()
			_start_rubble()
		6815:
			_drop_rubble()
		6935:
			_check_rubble()
		6940:
			_check_crush()
			_test_unstuck_maths()
			_test_nav_blocks()
			_start_pocket()
		7900:
			_check_pocket()
		7905:
			_test_quiet_quit()
			for e in catcher.errors:
				print("  ERROR ", e)
			check(catcher.errors.is_empty(), "Godot reported no errors while the tests ran (%d)" % catcher.errors.size())
			if failures.is_empty():
				print("== ALL TESTS PASSED ==")
			else:
				print("== %d TEST(S) FAILED ==" % failures.size())
			# Sounds still playing at quit were reported as leaked objects.
			game.quiet_then_quit(self, 0 if failures.is_empty() else 1)
	return false

## v2.12: speeding up and stopping, the air, the landing dip and the step glide
## (the parts that need no physics frames).
func _test_move_feel() -> void:
	var player = main.player
	var P = load("res://scripts/player.gd")
	var dt := 1.0 / 60.0
	var v := Vector2.ZERO
	for i in 6:
		v = P.approach(v, Vector2(0, -5), true, dt)
	check(v.length() > 3.0 and v.length() < 4.9, "walking speeds up over a moment, not at once (%.2f m/s after 0.1 s)" % v.length())
	for i in 6:
		v = P.approach(v, Vector2(0, -5), true, dt)
	check(absf(v.length() - 5.0) < 0.01, "and reaches walking speed within 0.2 s (%.2f)" % v.length())
	var stop_t := 0.0
	var dist := 0.0
	while v.length() > 0.0 and stop_t < 2.0:
		v = P.approach(v, Vector2.ZERO, true, dt)
		dist += v.length() * dt
		stop_t += dt
	check(stop_t > 0.08 and stop_t < 0.3 and dist < 0.6, "letting go stops you quickly but not dead (%.2f s, %.2f m)" % [stop_t, dist])
	var sv := Vector2(8.5, 0)
	sv = P.approach(sv, Vector2(5, 0), true, dt)
	check(sv.x < 8.5 and sv.x > 7.5, "stopping a sprint slows you down smoothly (%.2f m/s)" % sv.x)
	var air := Vector2(8.5, 0)
	for i in 60:
		air = P.approach(air, Vector2.ZERO, false, dt)
	check(air.length() > 7.0, "a running jump keeps its speed in the air (%.1f m/s after 1 s)" % air.length())
	var steer: Vector2 = P.approach(Vector2(5, 0), Vector2(0, 5), false, 0.1)
	check(steer.y > 0.3 and steer.length() <= 5.001, "you can steer a little in the air, without gaining speed (%s)" % str(steer))
	# Landing dip: a hard landing sinks the view and it springs back.
	player.land_dip = 0.0
	player._dip_speed = 0.0
	player._dip_on_landing(1.5)
	check(player._dip_speed == 0.0, "a small hop doesn't dip the view")
	player._dip_on_landing(10.0)
	var lowest := 0.0
	for i in 12:
		player._update_view(dt, 0.0)
		lowest = minf(lowest, player.land_dip)
	check(lowest < -0.05, "a hard landing dips the view (%.2f m)" % lowest)
	check(player.camera.rotation.x < 0.0 or player.land_dip > -0.01, "and nods it down a little")
	for i in 60:
		player._update_view(dt, 0.0)
	check(absf(player.land_dip) < 0.01, "then the view comes back up (%.3f)" % player.land_dip)
	# Step glide: the view starts low after a step up and glides up without a jump.
	player.step_offset = -0.3
	player._step_speed = 0.0
	player._update_view(dt, 0.0)
	var first: float = player.step_offset + 0.3
	var above := false
	for i in 40:
		player._update_view(dt, 0.0)
		above = above or player.step_offset > 0.0
	check(first < 0.03, "after a step up the view starts gently (%.3f m in the first frame)" % first)
	check(player.step_offset > -0.01 and not above, "and glides up to eye height without overshooting (%.3f)" % player.step_offset)
	player.step_offset = 0.0
	player._step_speed = 0.0
	player.land_dip = 0.0
	player._dip_speed = 0.0


var move := {}


## A plain box `h` high across the path, and the player walking at it.
func _start_step(h: float) -> void:
	var player = main.player
	main.building.load_data([])
	main.mutants.clear()
	if main.has_node("TestStep"):
		main.get_node("TestStep").free()
	var body := StaticBody3D.new()
	body.name = "TestStep"
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, h, 3.0)
	col.shape = box
	body.add_child(col)
	main.add_child(body)
	var gy: float = main.terrain.surface_height(7, 8.5)
	body.global_position = Vector3(7, gy + h * 0.5, 8.5)
	player.position = Vector3(7, main.terrain.surface_height(7, 12.5) + 0.05, 12.5)
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	player.head.rotation.x = 0.0
	move = {"kind": "step", "ground": gy, "eye": [], "bob": 0.0}
	Input.action_press("move_forward")


func _track_move_feel() -> void:
	var player = main.player
	match move.get("kind", ""):
		"step":
			move.eye.append(player.head.global_position.y + player.step_offset)
			move.bob = maxf(move.bob, player.bob_amount)
			move.top = maxf(move.get("top", -INF), player.position.y)
		"coyote":
			if not move.has("left") and not player.is_on_floor():
				move.left = frame
			if move.has("left") and frame == move.left + 6:
				Input.action_press("jump")
			if move.has("left") and frame == move.left + 8:
				Input.action_release("jump")
			if move.has("left") and frame > move.left + 6:
				move.up = maxf(move.get("up", 0.0), player.velocity.y)
			move.dip = minf(move.get("dip", 0.0), player.land_dip)


func _check_step(h: float) -> void:
	Input.action_release("move_forward")
	var player = main.player
	var eye: Array = move.eye
	var biggest := 0.0
	for i in range(10, eye.size()):
		biggest = maxf(biggest, eye[i] - eye[i - 1])
	var over: bool = player.position.z < 7.0
	if h < player.STEP_HEIGHT:
		check(over and move.top > move.ground + h - 0.05, "you walk up a %.1f m step without jumping (z %.2f, up to %.2f m)" % [h, player.position.z, move.top - move.ground])
		check(biggest < 0.04, "and the view glides up instead of popping (biggest jump %.3f m a frame)" % biggest)
		check(move.bob > 0.6, "the head bobs while you walk (%.2f)" % move.bob)
	else:
		check(not over, "a %.1f m block still stops you (z %.2f)" % [h, player.position.z])
	main.get_node("TestStep").free()


## Walk off the top of a flight of stairs and jump 0.1 s after leaving it.
func _start_coyote() -> void:
	var b = main.building
	var player = main.player
	var slot := {"kind": "cell", "cx": 3, "cz": 4, "dir": 0, "level": 0}
	var ev: Dictionary = b.evaluate("stairs", slot)
	b.place("stairs", slot, ev.y)
	player.position = Vector3(7, ev.y + 2.0, 6.8)
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	move = {"kind": "coyote"}
	Input.action_press("move_forward")


func _check_coyote() -> void:
	Input.action_release("move_forward")
	Input.action_release("jump")
	var player = main.player
	check(move.has("left"), "you walk off the top of the stairs")
	check(move.get("up", 0.0) > 3.0, "a jump pressed 0.1 s after the edge still works (coyote time, %.1f m/s up)" % move.get("up", 0.0))
	check(move.get("dip", 0.0) < -0.03, "landing from the jump dips the view (%.2f m)" % move.get("dip", 0.0))
	move = {}
	main.building.load_data([])
	player.position = player.spawn_point
	player.velocity = Vector3.ZERO


## v2.9.1: quitting stops every sound first, so none is left held at exit.
func _test_quiet_quit() -> void:
	var ap := AudioStreamPlayer3D.new()
	var wav := AudioStreamWAV.new()
	var data := PackedByteArray()
	data.resize(22050 * 2)
	wav.data = data
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	ap.stream = wav
	main.add_child(ap)
	ap.play()
	check(ap.playing, "a test sound plays")
	check(game.stop_all_sounds(root) >= 1 and not ap.playing, "stopping all sounds before quitting stops it")
	ap.queue_free()


## v2.9: the base status page lists the machines and why they're idle.
func _test_base_status() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	var inv = main.inventory
	b.load_data([])
	inv.load_data({})
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	check(BS.entries(b, main.water, main.oases).is_empty() and BS.summary([]).begins_with("No machines"), "with nothing built the page says so")
	var gs := {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0}
	var gk: String = b.place("generator", gs, b.evaluate("generator", gs).y)
	var g: Dictionary = b.pieces[gk]
	g.fuel = 0.0
	var ss := {"kind": "obj", "cx": -6, "cz": 9, "dir": 0, "level": 0}
	var sk: String = b.place("sawmill", ss, b.evaluate("sawmill", ss).y)
	var saw: Dictionary = b.pieces[sk]
	var find := func(key: String) -> Dictionary:
		for e in BS.entries(b, main.water, main.oases):
			if e.key == key:
				return e
		return {}
	main.power.tick(0.25)
	var e: Dictionary = find.call(sk)
	check(e.get("state") == BS.STUCK and e.text.contains("empty: load log"), "an empty sawmill is stuck for logs: " + str(e.get("text")))
	check(e.name == "Sawmill" and e.where.contains("south-west"), "it says what and where: %s, %s" % [e.name, e.where])
	saw.input = 2
	main.power.tick(0.25)
	e = find.call(sk)
	check(e.state == BS.STUCK and e.text.contains("cable it to a generator"), "with logs but no cable (6 m off the generator): " + e.text)
	check(b.connect_cable(gk, sk), "a cable to the generator")
	main.power.tick(0.25)
	e = find.call(sk)
	check(e.state == BS.STUCK and e.text.contains("generator is out of fuel"), "cabled to an empty generator: " + e.text)
	check(find.call(gk).state == BS.STUCK and find.call(gk).text.contains("out of fuel"), "and the generator says it's out of fuel")
	g.fuel = 3.0
	main.power.tick(0.25)
	e = find.call(sk)
	check(saw.powered and e.state == BS.RUNNING and e.text.contains("2 log in"), "with fuel it runs: " + e.text)
	check(find.call(gk).state == BS.RUNNING and find.call(gk).text.contains("3/10 cans"), "and so does the generator: " + find.call(gk).text)
	# Through a switch.
	b.disconnect_all(sk)
	var ws := {"kind": "obj", "cx": -7, "cz": 7, "dir": 0, "level": 0}
	var wk: String = b.place("switch", ws, b.evaluate("switch", ws).y)
	check(b.connect_cable(gk, wk) and b.connect_cable(wk, sk), "cables through a switch")
	b.pieces[wk].open = false
	main.power.tick(0.25)
	e = find.call(sk)
	check(not saw.powered and e.state == BS.STUCK and e.text.contains("switch on its cable is off"), "a switch turned off says so: " + e.text)
	b.pieces[wk].open = true
	main.power.tick(0.25)
	check(find.call(sk).state == BS.RUNNING, "turned on, it runs again")
	# Full, then full with a full chest next to it.
	saw.output = b.MACHINE_OUT_MAX
	e = find.call(sk)
	check(e.state == BS.STUCK and e.text.contains("set a chest next to it"), "a full sawmill: " + e.text)
	var cs := {"kind": "obj", "cx": -5, "cz": 9, "dir": 0, "level": 0}
	var ck: String = b.place("chest", cs, b.evaluate("chest", cs).y)
	var store = b.storage_of(ck)
	for i in store.slots.size():
		store.slots[i] = {"item": "sand", "count": 99}
	e = find.call(sk)
	check(e.state == BS.STUCK and e.text.contains("so is the chest next to it"), "with the chest next to it full too: " + e.text)
	# Problems come first.
	var list: Array = BS.entries(b, main.water, main.oases)
	check(list[0].state == BS.STUCK and list[list.size() - 1].state != BS.STUCK, "stuck ones are listed first: " + str(list.map(func(x): return x.state)))
	saw.output = 0
	store.load_data({})
	saw.input = 0
	main.power.tick(0.25)
	main.power.tick(0.25)
	check(find.call(gk).state == BS.IDLE and find.call(gk).text.contains("standing by"), "with no work by day the generator stands by: " + find.call(gk).text)
	# A furnace.
	var fs := {"kind": "obj", "cx": -9, "cz": 5, "dir": 0, "level": 0}
	var fk: String = b.place("furnace", fs, b.evaluate("furnace", fs).y)
	var f: Dictionary = b.pieces[fk]
	check(find.call(fk).state == BS.IDLE and find.call(fk).text.contains("nothing loaded"), "an empty furnace is idle: " + find.call(fk).text)
	f.smelt = "clay"
	f.load = 4
	f.heat = 0.0
	check(find.call(fk).state == BS.STUCK and find.call(fk).text.contains("out of fuel"), "loaded with no fuel it's stuck: " + find.call(fk).text)
	f.heat = 100.0
	check(find.call(fk).state == BS.RUNNING and find.call(fk).text.contains("clay to bricks"), "with fuel it smelts: " + find.call(fk).text)
	# A purifier far from water.
	var ps := {"kind": "obj", "cx": -11, "cz": 2, "dir": 0, "level": 0}
	var pk: String = b.place("purifier", ps, b.evaluate("purifier", ps).y)
	main.power.tick(0.25)
	check(find.call(pk).state == BS.STUCK and find.call(pk).text.contains("set it by the main well"), "a purifier away from water: " + find.call(pk).text)
	# Where.
	check(BS.where(Vector3(3.0, 0, -3.0)) == "by the main well" and BS.where(Vector3(0, 0, -20)) == "20 m north" and BS.where(Vector3(15, 0, 0)) == "15 m east", "places: %s, %s, %s" % [BS.where(Vector3(3.0, 0, -3.0)), BS.where(Vector3(0, 0, -20)), BS.where(Vector3(15, 0, 0))])
	# The page.
	var ui = main.base_status_ui
	if main.map_ui.is_open():
		main.map_ui.toggle()
	ui._unhandled_input(_action("base_status"))
	check(ui.is_open() and ui.list.size() == 4, "J opens the page with the 4 machines (%d)" % ui.list.size())
	main.map_ui.toggle()
	check(main.map_ui.is_open() and not ui.is_open(), "opening the map closes it")
	ui.toggle()
	check(ui.is_open() and not main.map_ui.is_open(), "and opening it closes the map")
	ui._unhandled_input(_action("base_status"))
	check(not ui.is_open(), "J closes it")
	b.load_data([])
	inv.load_data({})
	main.day_night.restore(day, 10.0)


## v2.9.3: stuck pieces from the base status page get red marks on the map.
func _test_problem_marks() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	b.load_data([])
	main.mutants.clear()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	check(BS.problem_marks(BS.entries(b, main.water, main.oases)).is_empty(), "nothing built: no marks")
	var tk: String = put.call("turret", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	var gk: String = put.call("generator", {"kind": "obj", "cx": -7, "cz": 5, "dir": 0, "level": 0})
	b.pieces[gk].fuel = 3.0
	var f1: String = put.call("electric_fence", {"kind": "edge", "cx": -12, "cz": 3, "dir": 0, "level": 0})
	var f2: String = put.call("electric_fence", {"kind": "edge", "cx": -13, "cz": 3, "dir": 0, "level": 0})
	check(tk != "" and gk != "" and f1 != "" and f2 != "", "a turret, a generator and two fence pieces are built")
	main.power.tick(0.25)
	var marks: Array = BS.problem_marks(BS.entries(b, main.water, main.oases))
	# Stuck: the empty turret and both uncabled fence pieces; the fuelled generator isn't.
	check(marks.size() == 3, "three marks: the empty turret and both uncabled fence pieces (%d)" % marks.size())
	var at := func(key: String) -> bool:
		var p: Vector3 = b.pieces[key].node.global_position
		return marks.any(func(m): return m.pos.distance_to(p) < 0.01)
	check(at.call(tk) and at.call(f1) and at.call(f2) and not at.call(gk), "each mark stands on its piece, none on the generator")
	var fence_marks: Array = marks.filter(func(m): return m.name.begins_with("Electric fence"))
	check(fence_marks.size() == 2 and fence_marks.filter(func(m): return m.first).size() == 1, "the fence line's two marks name it once")
	b.pieces[tk].ammo = b.TURRET_AMMO
	check(b.connect_cable(gk, f1) and b.connect_cable(gk, f2), "cable the fence")
	main.power.tick(0.25)
	check(BS.problem_marks(BS.entries(b, main.water, main.oases)).is_empty(), "loaded and cabled: the marks go")
	# The map works them out when it opens.
	b.pieces[tk].ammo = 0
	var ui = main.map_ui
	if ui.is_open():
		ui.toggle()
	ui.toggle()
	check(ui.is_open() and ui.problems.size() == 1 and ui.problems[0].name == "Auto-turret", "opening the map marks the empty turret (%d)" % ui.problems.size())
	b.pieces[tk].ammo = 100
	ui._process(0.3)
	check(ui.problems.is_empty(), "and the mark goes within a quarter second of loading it")
	ui.toggle()
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v2.9.15: the map rings sprinklers and dew collectors whose squares others water too.
func _test_spare_sprinklers() -> void:
	var SW = load("res://scripts/spare_water.gd")
	var BM = load("res://scripts/build_mode.gd")
	var nodes: Array = []
	var rec := func(type: String, pos: Vector3) -> Dictionary:
		var n := Node3D.new()
		root.add_child(n)
		n.global_position = pos
		nodes.append(n)
		return {"type": type, "node": n}
	var p0 := Vector3(2, 0, 2)
	check(SW.find({}).is_empty() and SW.count_line([]) == "", "nothing built: nothing spare, no line")
	var lone: Array = SW.find({"a": rec.call("sprinkler", p0)})
	check(lone.is_empty(), "a lone sprinkler isn't spare")
	var twins: Array = SW.find({"b": rec.call("sprinkler", p0), "a": rec.call("sprinkler", p0)})
	check(twins.size() == 1 and twins[0].key == "a", "two on the same spot: only one is spare, so moving every marked one keeps the squares (%s)" % str(twins.map(func(m): return m.key)))
	var under: Array = SW.find({"a": rec.call("sprinkler", p0), "b": rec.call("dew_collector", p0)})
	var under2: Array = SW.find({"b": rec.call("sprinkler", p0), "a": rec.call("dew_collector", p0)})
	check(under.size() == 1 and under[0].type == "sprinkler" and under2.size() == 1 and under2[0].type == "sprinkler", "a sprinkler inside a dew collector's reach is spare, the dew collector (with squares of its own) isn't, whichever comes first")
	var apart: Array = SW.find({"a": rec.call("sprinkler", p0), "b": rec.call("sprinkler", p0 + Vector3(4, 0, 0))})
	check(apart.is_empty(), "two 4 m apart each water squares of their own: neither is spare")
	var others: Array = SW.find({"a": rec.call("turret", p0), "b": rec.call("sprinkler", p0), "c": rec.call("generator", p0)})
	check(others.is_empty(), "turrets and other pieces don't count as watering")
	var ring: Dictionary = {"m": rec.call("sprinkler", p0)}
	var i := 0
	for d in [Vector3(4, 0, 0), Vector3(-4, 0, 0), Vector3(0, 0, 4), Vector3(0, 0, -4), Vector3(4, 0, 4), Vector3(-4, 0, -4), Vector3(4, 0, -4), Vector3(-4, 0, 4)]:
		ring["r%d" % i] = rec.call("sprinkler", p0 + d)
		i += 1
	var ringed: Array = SW.find(ring)
	var covered := true
	var mine: Array = BM.watered_cells("sprinkler", p0)
	var left := {}
	for k in ring.keys():
		if not ringed.any(func(m): return m.key == k):
			for c in BM.watered_cells("sprinkler", ring[k].node.global_position):
				left[c] = true
	for k in ring.keys():
		for c in BM.watered_cells("sprinkler", ring[k].node.global_position):
			covered = covered and left.has(c)
	check(ringed.any(func(m): return m.key == "m") and covered, "one ringed by eight others is spare, and without every spare one each square is still watered (%d spare)" % ringed.size())
	check(mine.size() > 0 and SW.count_line([{}]).begins_with("1 spare (yellow ring)") and SW.count_line([{}, {}]).begins_with("2 spare (yellow rings)"), "the map line counts them: " + SW.count_line([{}, {}]))
	for n in nodes:
		n.free()
	# In play: the map rings a built sprinkler next to a dew collector.
	var b = main.building
	b.load_data([])
	var ss: Dictionary = b.slot_for("sprinkler", Vector3(-12, 0, -4), 0)
	var sk: String = b.place("sprinkler", ss, b.evaluate("sprinkler", ss).y)
	var ui = main.map_ui
	if ui.is_open():
		ui.toggle()
	ui.toggle()
	check(sk != "" and ui.is_open() and ui.spare.is_empty(), "the map: a lone built sprinkler has no ring")
	ui.toggle()
	var ds: Dictionary = b.slot_for("dew_collector", Vector3(-10, 0, -4), 0)
	var dk: String = b.place("dew_collector", ds, b.evaluate("dew_collector", ds).y)
	ui.toggle()
	check(dk != "" and ui.spare.size() == 1 and ui.spare[0].key == sk, "build a dew collector 2 m off and opening the map rings the sprinkler (%d)" % ui.spare.size())
	check(main.build_mode.own_squares(sk).x == 0, "the hammer calls it spare too")
	b.remove(dk)
	ui._process(0.3)
	check(ui.spare.is_empty(), "take the dew collector down and the ring goes within a quarter second")
	ui.toggle()
	b.load_data([])


## v2.9.16: O on the map centres a zoomed map on each claimed outpost, then the base.
func _test_map_outpost_focus() -> void:
	var ui = main.map_ui
	var oa = main.oases
	var was: Array = []
	for o in oa.list:
		was.append(o.claimed)
		o.claimed = false
	if ui.is_open():
		ui.toggle()
	ui.zoom = 1.0
	ui.focus = -1
	ui.toggle()
	check(ui.outposts().is_empty() and ui.next_focus() == -1 and ui.zoom == 1.0 and ui.centre() == Vector3.ZERO, "no outposts: O keeps the map on the base, unzoomed")
	check(ui.to_map(Vector3.ZERO).is_equal_approx(ui._canvas.size * 0.5), "the base sits in the middle")
	check(oa.list.size() >= 2, "at least two oases to claim (%d)" % oa.list.size())
	if oa.list.size() < 2:
		ui.toggle()
		return
	oa.list[0].claimed = true
	oa.list[1].claimed = true
	check(ui.outposts() == [0, 1], "two claimed outposts in order")
	check(ui.next_focus() == 0 and ui.zoom == 4.0, "O: centred on outpost 1 and zoomed to x4 (x%d)" % int(ui.zoom))
	check(ui.centre() == oa.list[0].post_pos and ui.to_map(oa.list[0].post_pos).is_equal_approx(ui._canvas.size * 0.5), "outpost 1's post is in the middle of the map")
	check(ui.focus_line() == "Outpost 1   (O: next outpost)", "the line over the map names it: " + ui.focus_line())
	var off: Vector3 = oa.list[0].post_pos + Vector3(3, 0, 4)
	var px: float = ui.to_map(off).distance_to(ui._canvas.size * 0.5)
	check(absf(px - 5.0 * absf(ui.map_scale())) < 0.01, "a sprinkler 5 m from the post is 5 m off the middle at the map's scale (%.2f px, %.2f px a metre)" % [px, ui.map_scale()])
	ui.zoom_step(1)
	check(ui.zoom == 8.0 and ui.centre() == oa.list[0].post_pos, "the mouse wheel zooms round the outpost")
	ui.zoom = 1.0
	check(ui.centre() == Vector3.ZERO and ui.focus_line() == "", "zoomed right out the whole map shows, the base in the middle")
	check(ui.next_focus() == 1 and ui.zoom == 4.0 and ui.centre() == oa.list[1].post_pos, "O again: outpost 2, zoomed in again")
	check(ui.focus_line().ends_with("(O: back to the base)"), "the last one says O goes back: " + ui.focus_line())
	check(ui.next_focus() == -1 and ui.centre() == Vector3.ZERO and ui.zoom == 4.0, "O after the last: back on the base, still zoomed")
	ui.next_focus()
	oa.list[0].claimed = false
	check(ui.centre() == Vector3.ZERO and ui.focus_line() == "", "an outpost that is no longer held falls back to the base")
	check(ui.next_focus() == 1, "and O goes on to the one still held")
	ui.focus = 99
	check(ui.centre() == Vector3.ZERO and ui.next_focus() == 1, "a focus past the list is the base, O starts from the first outpost")
	# The O key reaches the map while it is open.
	ui.focus = -1
	var ev := InputEventAction.new()
	ev.action = "map_focus"
	ev.pressed = true
	ui._input(ev)
	check(ui.focus == 1, "pressing O on the open map moves it to the outpost")
	ui._canvas.queue_redraw()
	ui.toggle()
	ui._input(ev)
	check(ui.focus == 1, "with the map closed O does nothing")
	for i in was.size():
		oa.list[i].claimed = was[i]
	ui.focus = -1
	ui.zoom = 1.0


## v2.9.18: the base status page lists each outpost's pieces under its own heading.
func _test_status_outposts() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	var oa = main.oases
	b.load_data([])
	main.mutants.clear()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var was: Array = []
	for o in oa.list:
		was.append(o.claimed)
		o.claimed = false
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var gk: String = put.call("generator", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	var bf: String = put.call("electric_fence", {"kind": "edge", "cx": -12, "cz": 3, "dir": 0, "level": 0})
	check(gk != "" and bf != "", "a generator and a fence piece at the base")
	main.power.tick(0.25)
	var list: Array = BS.entries(b, main.water, oa)
	check(list.all(func(e): return e.outpost == -1 and not e.has("near")), "with no outposts everything is at the base")
	check(BS.page_rows(list) == list, "only base pieces: no headings, the page looks as before")
	oa.list[0].claimed = true
	oa._apply_zones()
	var post: Vector3 = oa.list[0].post_pos
	var pond: Vector3 = oa.list[0].pos
	var away := Vector2(post.x - pond.x, post.z - pond.z).normalized()
	# Find free squares near the post, away from the pond.
	var near_slot := func(t: String, kind: String, dist: float) -> String:
		for turn in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.0, -2.0]:
			for extra in [0.0, 2.0, 4.0]:
				var d: Vector2 = away.rotated(float(turn)) * (dist + float(extra))
				var slot := {"kind": kind, "cx": int(floor((post.x + d.x) / b.CELL)), "cz": int(floor((post.z + d.y) / b.CELL)), "dir": 0, "level": 0}
				var k: String = put.call(t, slot)
				if k != "":
					return k
		return ""
	var ok: String = near_slot.call("generator", "obj", 4.0)
	var of: String = near_slot.call("electric_fence", "edge", 8.0)
	check(ok != "" and of != "", "a generator and a fence piece at outpost 1")
	if ok == "" or of == "":
		for i in was.size():
			oa.list[i].claimed = was[i]
		oa._apply_zones()
		b.load_data([])
		return
	b.pieces[ok].fuel = 0.0
	b.pieces[gk].fuel = 3.0
	main.power.tick(0.25)
	list = BS.entries(b, main.water, oa)
	var find := func(key: String) -> Dictionary:
		for e in list:
			if e.key == key or e.get("keys", []).has(key):
				return e
		return {}
	var oe: Dictionary = find.call(ok)
	check(oe.outpost == 0 and oe.where == "at outpost 1", "the outpost's generator knows its outpost: %s, %s" % [oe.get("outpost"), oe.get("where")])
	check(oe.get("near", "").ends_with("of the post") or oe.get("near", "") == "by the post", "and where it stands from the post: " + str(oe.get("near")))
	var p: Vector3 = b.pieces[ok].node.global_position
	check(BS.near_post(post + Vector3(0, 0, -9), post) == "9 m north of the post" and BS.near_post(post + Vector3(1, 0, 1), post) == "by the post", "near_post: %s, %s" % [BS.near_post(post + Vector3(0, 0, -9), post), BS.near_post(post + Vector3(1, 0, 1), post)])
	check(absf(float(oe.post_dist) - Vector2(p.x - post.x, p.z - post.z).length()) < 0.01, "its distance is from the post")
	var fb: Dictionary = find.call(bf)
	var fo: Dictionary = find.call(of)
	check(not fb.is_empty() and not fo.is_empty() and fb != fo and fb.state == fo.state and fb.text == fo.text, "the same stuck fence at the base and the outpost makes two lines, not one")
	check(fb.outpost == -1 and fo.outpost == 0 and fo.has("near"), "each in its own place")
	var parts: Array = BS.sections(list)
	check(parts.size() == 2 and parts[0].outpost == -1 and parts[1].outpost == 0, "two parts: the base first, then outpost 1")
	check(parts[0].entries.size() == 2 and parts[1].entries.size() == 2, "two pieces in each")
	check(parts[1].entries[0].state == BS.STUCK, "stuck ones first at the outpost too")
	check(parts[0].title == "BASE  (2 pieces: 1 stuck)" and parts[1].title == "OUTPOST 1  (2 pieces: 2 stuck)", "titles: %s / %s" % [parts[0].title, parts[1].title])
	var rows: Array = BS.page_rows(list)
	check(rows.size() == 6 and rows[0].has("heading") and rows[3].has("heading") and rows[3].heading.begins_with("OUTPOST 1"), "the rows: BASE, its 2, OUTPOST 1, its 2")
	# Nothing at the base but at an outpost: still headed.
	var only: Array = list.filter(func(e): return e.outpost == 0)
	var r2: Array = BS.page_rows(only)
	check(r2.size() == 3 and r2[0].heading.begins_with("OUTPOST 1"), "only outpost pieces: one heading")
	check(BS.section_title(-1, []) == "BASE  (0 pieces: none stuck)", "an empty title doesn't break")
	# The page.
	var ui = main.base_status_ui
	if main.map_ui.is_open():
		main.map_ui.toggle()
	if not ui.is_open():
		ui.toggle()
	ui.refresh()
	check(ui.rows.size() == ui.list.size() + 2 and ui.rows[0].has("heading"), "the page draws the headings (%d rows for %d lines)" % [ui.rows.size(), ui.list.size()])
	var hi: int = -1
	for i in ui.rows.size():
		if i > 0 and ui.rows[i].has("heading"):
			hi = i
	check(hi > 0 and ui.visible_rows(hi + 1) == hi and ui.visible_rows(99) == ui.rows.size() and ui.visible_rows(1) == 0, "a heading never ends the page without its lines (%d, %d)" % [ui.visible_rows(hi + 1), ui.visible_rows(1)])
	ui._canvas.queue_redraw()
	ui.toggle()
	for i in was.size():
		oa.list[i].claimed = was[i]
	oa._apply_zones()
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v2.9.4: the siren warns about defences that won't be ready for the night.
func _test_dusk_warning() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	b.load_data([])
	main.mutants.clear()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var warn := func() -> String:
		main.power.tick(0.25)
		return BS.dusk_warning(BS.entries(b, main.water, main.oases))
	check(warn.call() == "", "nothing built: no dusk warning")
	var mk: String = put.call("sawmill", {"kind": "obj", "cx": -3, "cz": 12, "dir": 0, "level": 0})
	check(mk == "" or warn.call() == "", "an empty sawmill doesn't warn at dusk")
	var t1: String = put.call("turret", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	var t2: String = put.call("turret", {"kind": "obj", "cx": -5, "cz": 9, "dir": 0, "level": 0})
	var gk: String = put.call("generator", {"kind": "obj", "cx": -7, "cz": 5, "dir": 0, "level": 0})
	var f1: String = put.call("electric_fence", {"kind": "edge", "cx": -12, "cz": 3, "dir": 0, "level": 0})
	var f2: String = put.call("electric_fence", {"kind": "edge", "cx": -13, "cz": 3, "dir": 0, "level": 0})
	check(t1 != "" and t2 != "" and gk != "" and f1 != "" and f2 != "", "two turrets, a generator and two fence pieces are built (%s)" % [[mk, t1, t2, gk, f1, f2]])
	if t1 == "" or t2 == "" or gk == "" or f1 == "" or f2 == "":
		return
	b.pieces[gk].fuel = 0.0
	b.pieces[t2].ammo = 10
	check(b.connect_cable(gk, f1) and b.connect_cable(gk, f2), "cable the fence to the dry generator")
	var w: String = warn.call()
	check(w.contains("1 turret has no rounds") and w.contains("1 turret is low on rounds"), "empty and low turrets are told apart: " + w)
	check(w.contains("2 fence pieces have no power") and w.contains("generator they need is out of fuel"), "the fence pieces are counted and the dry generator named: " + w)
	check(w.begins_with("Before night:") and w.ends_with("Press J to see why."), "it points at the J page: " + w)
	b.pieces[t1].ammo = b.TURRET_AMMO
	b.pieces[t2].ammo = b.TURRET_AMMO
	b.pieces[gk].fuel = 5.0
	check(warn.call() == "", "loaded and fuelled: no warning (%s)" % warn.call())
	# The siren shows it on the HUD.
	b.pieces[t1].ammo = 0
	main.hud._warning_time = 0.0
	main.waves.siren.emit()
	check(main.hud._warning_time > 0.0 and main.hud.warning.text.contains("1 turret has no rounds"), "the siren shows the warning: " + main.hud.warning.text)
	b.pieces[t1].ammo = b.TURRET_AMMO
	main.hud._warning_time = 0.0
	main.waves.siren.emit()
	check(main.hud._warning_time == 0.0, "all ready: the siren shows no warning")
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v2.9.7: the dusk warning also names generators under 3 cans that defences hang on.
func _test_dusk_low_fuel() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	b.load_data([])
	main.mutants.clear()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var warn := func() -> String:
		main.power.tick(0.25)
		return BS.dusk_warning(BS.entries(b, main.water, main.oases))
	var gk: String = put.call("generator", {"kind": "obj", "cx": -7, "cz": 5, "dir": 0, "level": 0})
	check(gk != "", "a generator is built")
	if gk == "":
		return
	b.pieces[gk].fuel = 2.0
	check(warn.call() == "", "a low generator that feeds no defence doesn't warn (%s)" % warn.call())
	check(BS.generator_defences(b, gk) == 0, "it feeds no defences")
	var f1: String = put.call("electric_fence", {"kind": "edge", "cx": -12, "cz": 3, "dir": 0, "level": 0})
	var f2: String = put.call("electric_fence", {"kind": "edge", "cx": -13, "cz": 3, "dir": 0, "level": 0})
	check(f1 != "" and f2 != "" and b.connect_cable(gk, f1) and b.connect_cable(gk, f2), "two fence pieces cabled to it")
	check(BS.generator_defences(b, gk) == 2, "it feeds the two fence pieces (%d)" % BS.generator_defences(b, gk))
	var w: String = warn.call()
	check(w == "Before night: 1 generator is under 3 cans of fuel. Press J to see why.", "2 cans and a fence on it: warned (%s)" % w)
	var gline: Array = BS.entries(b, main.water, main.oases).filter(func(e): return e.key == gk)
	check(gline.size() == 1 and gline[0].text.contains("2/10 cans, low: a night burns about 3"), "the J page says why: %s" % [gline])
	b.pieces[gk].fuel = 3.0
	check(warn.call() == "", "3 cans: enough for the night, no warning (%s)" % warn.call())
	# A second low generator with a floodlight plugged straight in (no cable).
	var g2: String = put.call("generator", {"kind": "obj", "cx": 3, "cz": 5, "dir": 0, "level": 0})
	var fl: String = put.call("floodlight", {"kind": "obj", "cx": 3, "cz": 6, "dir": 0, "level": 0})
	check(g2 != "" and fl != "", "a second generator with a floodlight next to it")
	if g2 != "" and fl != "":
		b.pieces[g2].fuel = 1.0
		b.pieces[gk].fuel = 0.5
		check(BS.generator_defences(b, g2) == 1, "the plugged-in floodlight counts (%d)" % BS.generator_defences(b, g2))
		w = warn.call()
		check(w.contains("2 generators are under 3 cans of fuel"), "both low generators counted: " + w)
		b.pieces[gk].fuel = 0.0
		w = warn.call()
		check(w.contains("2 fence pieces have no power") and w.contains("generator they need is out of fuel") and w.contains("1 generator is under 3 cans"), "a dry one and a low one are told apart: " + w)
	b.pieces[gk].fuel = 2.0
	main.hud._warning_time = 0.0
	main.waves.siren.emit()
	check(main.hud._warning_time > 0.0 and main.hud.warning.text.contains("under 3 cans of fuel"), "the siren shows it: " + main.hud.warning.text)
	main.hud._warning_time = 0.0
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v2.9.9: from the siren to nightfall a line under the compass points to the
## nearest defence the dusk warning counts.
func _test_dusk_guide() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	var hud = main.hud
	b.load_data([])
	main.mutants.clear()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var targets := func() -> Array:
		main.power.tick(0.25)
		return BS.dusk_targets(BS.entries(b, main.water, main.oases))
	check(targets.call().is_empty(), "nothing built: nothing to point at")
	hud.stop_guide()
	main.waves.siren.emit()
	check(not hud.guide.visible and not hud._guide_on, "nothing to fix: the siren starts no guide")
	check(BS.guide_line([], Vector3.ZERO, 0.0) == "", "no targets: no line")
	var tk: String = put.call("turret", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	var gk: String = put.call("generator", {"kind": "obj", "cx": -7, "cz": 5, "dir": 0, "level": 0})
	check(tk != "" and gk != "", "a turret and a generator are built")
	if tk == "" or gk == "":
		return
	b.pieces[tk].ammo = 0
	b.pieces[gk].fuel = 0.0
	var t: Array = targets.call()
	check(t.size() == 1 and t[0].label == "Auto-turret (no rounds)", "an empty turret is a target, the dry generator with nothing on it isn't: %s" % [t])
	var tp: Vector3 = b.pieces[tk].node.global_position
	var south := tp + Vector3(0, 0, 10)  # 10 m south of the turret (north is -z)
	check(BS.guide_line(t, south, 0.0) == "Fix next: Auto-turret (no rounds), 10 m N, ahead", "facing north, it's ahead: " + BS.guide_line(t, south, 0.0))
	check(BS.guide_line(t, south, 180.0).ends_with("10 m N, behind you"), "facing south, it's behind you: " + BS.guide_line(t, south, 180.0))
	check(BS.guide_line(t, south, 90.0).ends_with("on your left"), "facing east, it's on your left: " + BS.guide_line(t, south, 90.0))
	check(BS.guide_line(t, south, 270.0).ends_with("on your right"), "facing west, it's on your right: " + BS.guide_line(t, south, 270.0))
	check(BS.guide_line(t, tp + Vector3(1, 0, 1), 0.0) == "Fix next: Auto-turret (no rounds), right here", "next to it: right here: " + BS.guide_line(t, tp + Vector3(1, 0, 1), 0.0))
	b.pieces[tk].ammo = 10
	t = targets.call()
	check(t.size() == 1 and t[0].label == "Auto-turret (low on rounds)", "a low turret: %s" % [t])
	# Two fence pieces on the dry generator: the generator and both pieces count.
	var f1: String = put.call("electric_fence", {"kind": "edge", "cx": -12, "cz": 3, "dir": 0, "level": 0})
	var f2: String = put.call("electric_fence", {"kind": "edge", "cx": -13, "cz": 3, "dir": 0, "level": 0})
	check(f1 != "" and f2 != "" and b.connect_cable(gk, f1) and b.connect_cable(gk, f2), "two fence pieces cabled to the dry generator")
	t = targets.call()
	var labels: Array = t.map(func(x): return x.label)
	check(t.size() == 4 and labels.count("Electric fence (no power)") == 2 and labels.has("Fuel generator (out of fuel)"), "turret, dry generator and both fence pieces: %s" % [labels])
	var gp: Vector3 = b.pieces[gk].node.global_position
	var at_gen: String = BS.guide_line(t, gp + Vector3(0.5, 0, 0), 0.0)
	check(at_gen == "Fix next: Fuel generator (out of fuel), right here  (+3 more)", "the nearest wins and the rest are counted: " + at_gen)
	b.pieces[gk].fuel = 2.0
	t = targets.call()
	labels = t.map(func(x): return x.label)
	check(t.size() == 2 and labels.has("Fuel generator (low on fuel)"), "2 cans: the generator is low, the fence is ready: %s" % [labels])
	# The siren starts it on the HUD; fixing everything turns it green, then it fades.
	hud.stop_guide()
	main.waves.siren.emit()
	check(hud._guide_on and hud.guide.visible, "the siren starts the guide")
	hud._update_guide(0.01)
	check(hud.guide.text.begins_with("Fix next: ") and hud.guide.text.contains("(+1 more)"), "it names the nearest of two: " + hud.guide.text)
	b.pieces[tk].ammo = b.TURRET_AMMO
	hud._update_guide(0.6)
	check(hud._guide_on and hud.guide.text.begins_with("Fix next: Fuel generator (low on fuel)"), "the turret loaded: it moves on to the generator: " + hud.guide.text)
	b.pieces[gk].fuel = 5.0
	main.power.tick(0.25)
	hud._update_guide(0.6)
	check(not hud._guide_on and hud.guide.text == "All defences ready for the night  (2 fixed)", "all fixed: the green line counts both: " + hud.guide.text)
	hud._update_guide(5.0)
	check(not hud.guide.visible, "then it fades")
	# Night ends it.
	b.pieces[tk].ammo = 0
	main.waves.siren.emit()
	check(hud._guide_on, "an empty turret again: the guide is back")
	main.day_night.restore(day, 21.0)
	hud._update_guide(0.01)
	check(not hud._guide_on and not hud.guide.visible, "nightfall ends the guide")
	hud.stop_guide()
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v2.9.10: K on the J page guides you to the nearest problem at any time of day.
func _test_guide_me() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	var hud = main.hud
	var ui = main.base_status_ui
	b.load_data([])
	main.mutants.clear()
	hud.stop_guide()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var targets := func() -> Array:
		main.power.tick(0.25)
		return BS.problem_targets(BS.entries(b, main.water, main.oases))
	if not ui.is_open():
		ui.toggle()
	check(not ui.guide_me() and not hud.guide_is_on() and ui.note == "Nothing needs fixing: no guide" and ui.is_open(), "nothing built: K says so, no guide, the page stays open")
	var sk: String = put.call("sawmill", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	var gk: String = put.call("generator", {"kind": "obj", "cx": -7, "cz": 5, "dir": 0, "level": 0})
	check(sk != "" and gk != "", "a sawmill and a generator are built")
	if sk == "" or gk == "":
		ui.toggle()
		return
	b.pieces[gk].fuel = 0.0
	var t: Array = targets.call()
	var labels: Array = t.map(func(x): return x.label)
	check(t.size() == 2 and labels.has("Sawmill (empty)") and labels.has("Fuel generator (out of fuel)"), "an empty sawmill and a dry generator with nothing on it are both problems (not just defences): %s" % [labels])
	var marks: Array = BS.problem_marks(BS.entries(b, main.water, main.oases))
	check(marks.size() == t.size(), "one target for each map mark (%d, %d)" % [marks.size(), t.size()])
	check(BS.dusk_targets(BS.entries(b, main.water, main.oases)).is_empty(), "the siren's guide would skip both")
	# K starts it, by day, and closes the page so you can follow it.
	ui._unhandled_input(_action("guide_me"))
	check(hud.guide_is_on() and hud.guide_manual and hud.guide.visible and not ui.is_open(), "K starts the guide and closes the page")
	main.player.global_position = b.pieces[gk].node.global_position + Vector3(0.5, 0, 0)
	hud._update_guide(0.6)
	check(hud.guide.text == "Fix next: Fuel generator (out of fuel), right here  (+1 more)", "it names the nearest: " + hud.guide.text)
	# Nightfall doesn't end it; the siren leaves it alone.
	main.day_night.restore(day, 21.0)
	main.waves.siren.emit()
	hud._update_guide(0.6)
	check(hud.guide_is_on() and hud.guide_manual, "night and the siren leave the K guide on")
	main.day_night.restore(day, 10.0)
	b.pieces[gk].fuel = 2.0
	hud._update_guide(0.6)
	check(hud.guide.text.begins_with("Fix next: Sawmill (empty), ") and not hud.guide.text.contains("more"), "fuelled: it moves on to the sawmill: " + hud.guide.text)
	# K on the page again turns it off.
	ui.toggle()
	check(not ui.guide_me() and not hud.guide_is_on() and not hud.guide.visible and ui.note == "Guide off", "K again turns it off")
	check(ui.guide_me() and hud.guide_is_on(), "and K turns it on again")
	b.pieces[sk].input = 5
	check(b.connect_cable(gk, sk), "the sawmill cabled to the generator")
	b.pieces[gk].fuel = 5.0
	main.power.tick(0.25)
	hud._update_guide(0.6)
	check(not hud.guide_is_on() and hud.guide.text == "Nothing left to fix at your base  (1 fixed)" and not hud.guide_manual, "all fixed: the green line: " + hud.guide.text)
	hud._update_guide(5.0)
	check(not hud.guide.visible, "then it fades")
	if ui.is_open():
		ui.toggle()
	hud.stop_guide()
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v2.9.11: a floating ! hangs over the piece the compass guide points to.
func _test_guide_marker() -> void:
	var BS = load("res://scripts/base_status.gd")
	var GM = load("res://scripts/guide_marker.gd")
	var b = main.building
	var hud = main.hud
	var ui = main.base_status_ui
	b.load_data([])
	main.mutants.clear()
	hud.stop_guide()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	check(hud.marker != null and not hud.marker.visible, "no guide: no marker")
	check(BS.nearest([], Vector3.ZERO).is_empty(), "nearest of nothing is empty")
	check(is_equal_approx(GM.scale_for(5.0), 1.0) and is_equal_approx(GM.scale_for(24.0), 2.0) and is_equal_approx(GM.scale_for(500.0), GM.MAX_SCALE), "size: 1 close up, grows with distance, capped")
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var sk: String = put.call("sawmill", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	var gk: String = put.call("generator", {"kind": "obj", "cx": -7, "cz": 5, "dir": 0, "level": 0})
	check(sk != "" and gk != "", "a sawmill and a generator are built")
	if sk == "" or gk == "":
		return
	b.pieces[gk].fuel = 0.0
	main.power.tick(0.25)
	var gp: Vector3 = b.pieces[gk].node.global_position
	var sp: Vector3 = b.pieces[sk].node.global_position
	main.player.global_position = gp + Vector3(1.0, 0, 0)
	if not ui.is_open():
		ui.toggle()
	check(ui.guide_me(), "K starts the guide")
	hud._update_guide(0.6)
	var m: Node3D = hud.marker
	var flat := func(a: Vector3, c: Vector3) -> float: return Vector2(a.x - c.x, a.z - c.z).length()
	check(m.visible and flat.call(m.global_position, gp) < 0.01 and m.global_position.y > gp.y + 2.5, "the ! hangs over the nearest (the generator): %s" % [m.global_position])
	check(hud.guide.text.begins_with("Fix next: Fuel generator"), "and the line names the same piece: " + hud.guide.text)
	# v2.9.12: Settings can turn the ! off; the line stays, and turning it back on brings it back.
	var settings = root.get_node("Settings")
	var was_on: bool = settings.guide_marker
	settings.guide_marker = false
	hud._update_guide(0.6)
	check(not m.visible and hud.guide_is_on() and hud.guide.text.begins_with("Fix next:"), "! off in Settings: no !, the line still shows")
	settings.guide_marker = true
	hud._update_guide(0.6)
	check(m.visible, "! back on: it shows again")
	var cfg := ConfigFile.new()
	cfg.set_value("game", "guide_marker", "nope")
	cfg.set_value("audio", "volume", "loud")
	cfg.set_value("video", "fov", 90)
	var SettingsScript = load("res://scripts/settings.gd")
	check(SettingsScript.read_bool(cfg, "game", "guide_marker", true) == true and SettingsScript.read_bool(cfg, "game", "missing", false) == false, "hand-edited or missing true/false settings fall back to the default")
	cfg.set_value("game", "guide_marker", false)
	check(SettingsScript.read_bool(cfg, "game", "guide_marker", true) == false, "a saved 'off' reads back as off")
	check(is_equal_approx(SettingsScript.read_float(cfg, "audio", "volume", 0.8), 0.8) and is_equal_approx(SettingsScript.read_float(cfg, "video", "fov", 75.0), 90.0), "a non-number setting falls back; whole numbers read fine")
	main.player.global_position = sp + Vector3(0.5, 0, 30.0)
	hud._update_guide(0.6)
	check(flat.call(m.global_position, sp) < 0.01 and m.scale.x > 2.0, "walk away past the sawmill: it moves there and grows (%.2f)" % m.scale.x)
	b.pieces[gk].fuel = 2.0
	b.pieces[sk].input = 5
	b.connect_cable(gk, sk)
	b.pieces[gk].fuel = 5.0
	main.power.tick(0.25)
	hud._update_guide(0.6)
	check(not hud.guide_is_on() and not m.visible, "all fixed: the ! goes with the green line")
	if ui.is_open():
		ui.toggle()
	# The siren's guide shows it too, and nightfall takes it away.
	hud.stop_guide()
	b.load_data([])
	var tk: String = put.call("turret", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	main.power.tick(0.25)
	check(tk != "" and hud.start_guide(func(): return BS.dusk_targets(BS.entries(b, main.water, main.oases))), "the siren's guide starts for an empty turret")
	hud._update_guide(0.6)
	check(m.visible and flat.call(m.global_position, b.pieces[tk].node.global_position) < 0.01 if tk != "" else false, "the ! hangs over the turret")
	main.day_night.restore(day, 21.0)
	hud._update_guide(0.6)
	check(not hud.guide_is_on() and not m.visible, "nightfall ends the siren's guide and its !")
	hud.stop_guide()
	settings.guide_marker = was_on
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v2.9.13: a beep when the guide's piece is fixed and it moves on, a chime when all is fixed.
func _test_guide_beep() -> void:
	var BS = load("res://scripts/base_status.gd")
	var GB = load("res://scripts/guide_beep.gd")
	var b = main.building
	var hud = main.hud
	var ui = main.base_status_ui
	var settings = root.get_node("Settings")
	var was_on: bool = settings.guide_beep
	settings.guide_beep = true
	var a := {"pos": Vector3(1, 0, 1), "label": "Turret (empty)"}
	var c := {"pos": Vector3(9, 0, 1), "label": "Sawmill (no input)"}
	check(not BS.moved_on({}, [a]) and not BS.moved_on(a, []), "moved_on: nothing before or nothing left is not a move")
	check(not BS.moved_on(a, [a, c]) and not BS.moved_on(a, [{"pos": Vector3(1, 0, 1), "label": "Turret (low ammo)"}, c]), "same spot (even with a new problem) is not a move")
	check(BS.moved_on(a, [c]), "its spot gone from the list: moved on")
	var wav: AudioStreamWAV = GB.make_tones([440.0, 880.0], 0.1)
	check(wav.data.size() == int(GB.MIX_RATE * 0.1) * 2 * 2, "two tones make the right number of samples")
	b.load_data([])
	main.mutants.clear()
	hud.stop_guide()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var sk: String = put.call("sawmill", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	var gk: String = put.call("generator", {"kind": "obj", "cx": -7, "cz": 5, "dir": 0, "level": 0})
	check(sk != "" and gk != "", "a sawmill and a generator are built")
	if sk == "" or gk == "":
		return
	b.pieces[gk].fuel = 0.0
	main.power.tick(0.25)
	main.player.global_position = b.pieces[gk].node.global_position + Vector3(1.0, 0, 0)
	if not ui.is_open():
		ui.toggle()
	var beeper = hud.beeper
	var beeps0: int = beeper.beeps
	var chimes0: int = beeper.chimes
	check(ui.guide_me(), "K starts the guide")
	hud._update_guide(0.6)
	hud._update_guide(0.6)
	check(beeper.beeps == beeps0 and hud.guide.text.begins_with("Fix next: Fuel generator"), "no beep while the first piece is still to fix")
	b.pieces[gk].fuel = 5.0
	main.power.tick(0.25)
	hud._update_guide(0.6)
	check(beeper.beeps == beeps0 + 1 and hud.guide.text.begins_with("Fix next: Sawmill"), "generator fuelled: one beep, the guide names the sawmill: " + hud.guide.text)
	hud._update_guide(0.6)
	main.player.global_position = b.pieces[sk].node.global_position + Vector3(0, 0, 20.0)
	hud._update_guide(0.6)
	check(beeper.beeps == beeps0 + 1, "no more beeps while the sawmill waits, even walking about")
	b.pieces[sk].input = 5
	b.connect_cable(gk, sk)
	main.power.tick(0.25)
	hud._update_guide(0.6)
	check(not hud.guide_is_on() and beeper.chimes == chimes0 + 1 and beeper.beeps == beeps0 + 1, "all fixed: a chime, not a beep")
	hud._update_guide(0.6)
	check(beeper.chimes == chimes0 + 1, "the chime plays once")
	# Settings off: silent, the guide still works.
	b.pieces[gk].fuel = 0.0
	main.power.tick(0.25)
	settings.guide_beep = false
	check(ui.guide_me() or hud.guide_is_on(), "the guide starts again for the dry generator")
	hud._update_guide(0.6)
	b.pieces[gk].fuel = 5.0
	main.power.tick(0.25)
	hud._update_guide(0.6)
	check(beeper.chimes == chimes0 + 1 and beeper.beeps == beeps0 + 1 and not hud.guide_is_on(), "beeps off in Settings: silent, the guide still finishes")
	var cfg := ConfigFile.new()
	cfg.set_value("game", "guide_beep", 3)
	var SettingsScript = load("res://scripts/settings.gd")
	check(SettingsScript.read_bool(cfg, "game", "guide_beep", true) == true, "a hand-edited beep setting falls back to on")
	if ui.is_open():
		ui.toggle()
	hud.stop_guide()
	settings.guide_beep = was_on
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v2.9.14: the green "all ready" line counts the pieces fixed while the guide ran.
## v2.9.19: N while a guide points at a piece ignores that problem.
func _test_guide_ignore() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	var hud = main.hud
	var ui = main.base_status_ui
	check(BS.issue_key("empty: load logs with E") == "empty" and BS.issue_key("low, 10/200 rounds: load 9mm") == "low" and BS.issue_key("out of fuel with 3 iron ore in: burn wood") == "out of fuel" and BS.issue_key("full (6 planks ready): take them") == "full" and BS.issue_key("waiting for water from the spring") == "waiting for water from the spring", "issue keys drop the counts")
	check(BS.ignore(null, {}) == 0 and BS.ignore(b, {"keys": ["nope"], "issue": "empty"}) == 0 and BS.ignore(b, {"keys": [], "issue": ""}) == 0 and BS.clear_ignores(null) == 0, "bad input marks nothing")
	b.load_data([])
	main.mutants.clear()
	hud.stop_guide()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var sk: String = put.call("sawmill", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	var tk: String = put.call("turret", {"kind": "obj", "cx": -6, "cz": 9, "dir": 0, "level": 0})
	var f1: String = put.call("electric_fence", {"kind": "edge", "cx": -12, "cz": 3, "dir": 0, "level": 0})
	var f2: String = put.call("electric_fence", {"kind": "edge", "cx": -12, "cz": 4, "dir": 0, "level": 0})
	check(sk != "" and tk != "" and f1 != "" and f2 != "", "a sawmill, a turret and two fence pieces are built")
	if sk == "" or tk == "" or f1 == "" or f2 == "":
		b.load_data([])
		return
	b.pieces[tk].ammo = 0
	main.power.tick(0.25)
	var list: Array = BS.entries(b, main.water, main.oases)
	check(list.size() == 3 and list.all(func(e): return e.state == BS.STUCK and not e.ignored and e.issue != ""), "three stuck lines, none ignored: " + str(list.map(func(e): return e.issue)))
	var tgt: Array = BS.problem_targets(list)
	check(tgt.size() == 4 and tgt.all(func(x): return x.has("keys") and x.has("issue")), "four targets, each with its line's keys and issue")
	# The guide names the sawmill; N skips it.
	if ui.is_open():
		ui.toggle()
	main.player.global_position = b.pieces[sk].node.global_position + Vector3(0.5, 0, 0)
	if not ui.is_open():
		ui.toggle()
	check(ui.guide_me() and hud.guide_is_on() and not ui.is_open(), "K starts the guide")
	hud._update_guide(0.6)
	check(hud.guide.text.begins_with("Fix next: Sawmill (empty), right here") and hud.current_target().get("keys", []) == [sk], "it names the sawmill: " + hud.guide.text)
	ui._unhandled_input(_action("ignore_problem"))
	check(str(b.pieces[sk].get("ignore", "")) == "empty", "N marks the sawmill's problem ignored")
	hud._update_guide(0.6)
	check(hud.guide_is_on() and not hud.guide.text.contains("Sawmill") and hud.guide.text.contains("(+2 more)"), "the guide moves on without it: " + hud.guide.text)
	check(hud.guide_fixed == 0, "skipping isn't counted as fixed")
	list = BS.entries(b, main.water, main.oases)
	var last: Dictionary = list[list.size() - 1]
	check(last.key == sk and last.ignored and BS.rank(last) == 1, "the page lists it after the stuck ones, ignored")
	check(BS.problem_targets(list).size() == 3 and BS.problem_marks(list).size() == 3 and BS.summary(list) == "3 pieces: 2 stuck, 1 ignored", "the map marks and the guide skip it: " + BS.summary(list))
	check(BS.section_title(-1, list) == "BASE  (3 pieces: 2 stuck, 1 ignored)", "the heading counts it: " + BS.section_title(-1, list))
	# A fence line: one N marks every piece of it.
	main.player.global_position = b.pieces[f1].node.global_position + Vector3(0.3, 0, 0.3)
	hud._update_guide(0.6)
	check(hud.guide.text.begins_with("Fix next: Electric fence"), "now the fence: " + hud.guide.text)
	check(ui.ignore_current() == 2 and str(b.pieces[f2].get("ignore", "")) == "no power", "N on a fence piece marks both pieces")
	hud._update_guide(0.6)
	check(hud.guide.text.begins_with("Fix next: Auto-turret") or hud.guide.text.begins_with("Fix next: Turret"), "then the turret: " + hud.guide.text)
	list = BS.entries(b, main.water, main.oases)
	check(BS.dusk_warning(list) == "Before night: 1 turret has no rounds. Press J to see why.", "the dusk warning leaves the fence out: " + BS.dusk_warning(list))
	check(BS.dusk_targets(list).size() == 1, "and so does the siren's guide")
	# Saved with the piece; junk is ignored.
	var saved: Array = b.save_data()
	b.load_data(saved)
	var sk2 := ""
	for k in b.pieces:
		if b.pieces[k].type == "sawmill":
			sk2 = k
	check(sk2 != "" and str(b.pieces[sk2].get("ignore", "")) == "empty", "the ignore mark is saved and loaded")
	var junk: Dictionary = b.piece_data(sk2)
	junk.ignore = 5
	b.remove(sk2)
	var jk: String = b.restore_piece(junk)
	check(jk != "" and not b.pieces[jk].has("ignore"), "a junk mark in a save is dropped")
	hud.stop_guide()
	# Another problem wakes the mark: the turret ignored with no rounds, then low.
	var tk2 := ""
	for k in b.pieces:
		if b.pieces[k].type == "turret":
			tk2 = k
	b.pieces[tk2].ignore = "no rounds"
	main.power.tick(0.25)
	list = BS.entries(b, main.water, main.oases)
	check(BS.problem_targets(list).filter(func(x): return x.keys == [tk2]).is_empty(), "the empty turret is ignored")
	b.pieces[tk2].ammo = 10
	list = BS.entries(b, main.water, main.oases)
	check(BS.problem_targets(list).filter(func(x): return x.keys == [tk2]).size() == 1, "low on rounds is a new problem: it shows again")
	# All ignored: the guide ends without counting them as fixed.
	b.pieces[tk2].ignore = "low"
	b.pieces[jk].ignore = "empty"
	for k in b.pieces:
		if b.pieces[k].type == "electric_fence":
			b.pieces[k].ignore = "no power"
	main.power.tick(0.25)
	if not ui.is_open():
		ui.toggle()
	check(not ui.guide_me(), "everything ignored: K has nothing to guide you to")
	# N on the page clears the marks.
	ui._unhandled_input(_action("ignore_problem"))
	check(ui.note == "Cleared 4 ignore marks" and BS.ignored_count(ui.list) == 0, "N on the page clears them: " + ui.note)
	check(BS.clear_ignores(b) == 0, "nothing left to clear")
	check(ui.guide_me() and hud.guide_is_on(), "and K guides you again")
	b.pieces[tk2].ignore = "low"
	main.power.tick(0.25)
	hud._update_guide(0.6)
	var before: int = BS.problem_targets(BS.entries(b, main.water, main.oases)).size()
	hud.stop_guide()
	check(before == 3, "a mark set by hand is honoured at once (%d)" % before)
	# Ignoring the last one ends the guide with the green line, 0 fixed.
	for k in b.pieces:
		if b.pieces[k].type == "electric_fence":
			b.pieces[k].ignore = "no power"
	b.pieces[jk].erase("ignore")
	if not ui.is_open():
		ui.toggle()
	check(ui.guide_me(), "K guides you to the last one")
	hud._update_guide(0.6)
	check(ui.ignore_current() == 1, "N skips it")
	hud._update_guide(0.6)
	check(not hud.guide_is_on() and hud.guide.text == "Nothing left to fix at your base", "nothing left: the green line, nothing counted fixed: " + hud.guide.text)
	# The spare guide has nothing to ignore; no guide, N does nothing.
	hud.stop_guide()
	check(ui.ignore_current() == 0, "no guide: N marks nothing")
	if ui.is_open():
		ui.toggle()
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v2.9.20: pieces you told the guide to skip show on the map as grey marks.
func _test_ignored_map_marks() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	var mp = main.map_ui
	check(BS.ignored_marks([]).is_empty() and BS.ignored_line(0, true) == "" and BS.ignored_line(-3, false) == "", "nothing ignored: no grey marks, no line")
	check(BS.ignored_line(1, false) == "1 ignored (grey): N on the J page clears it" and BS.ignored_line(2, false) == "2 ignored (grey): N on the J page clears them" and BS.ignored_line(2, true) == "  (+2 ignored)", "the grey line's words")
	check(BS.ignored_marks([{"ignored": true, "name": "X"}]).is_empty(), "a line with no spots gives no marks")
	b.load_data([])
	main.mutants.clear()
	main.hud.stop_guide()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var sk: String = put.call("sawmill", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	var f1: String = put.call("electric_fence", {"kind": "edge", "cx": -12, "cz": 3, "dir": 0, "level": 0})
	var f2: String = put.call("electric_fence", {"kind": "edge", "cx": -12, "cz": 4, "dir": 0, "level": 0})
	check(sk != "" and f1 != "" and f2 != "", "a sawmill and two fence pieces are built")
	if sk == "" or f1 == "" or f2 == "":
		b.load_data([])
		return
	main.power.tick(0.25)
	if not mp.is_open():
		mp.toggle()
	check(mp.problems.size() == 3 and mp.ignored.is_empty() and mp.ignored_lines == 0, "nothing ignored: three red marks, no grey (%d, %d)" % [mp.problems.size(), mp.ignored.size()])
	b.pieces[sk].ignore = "empty"
	mp.refresh_problems()
	check(mp.problems.size() == 2 and mp.ignored.size() == 1 and mp.ignored_lines == 1, "the ignored sawmill moves from red to grey")
	check(mp.ignored[0].name == "Sawmill" and mp.ignored[0].first and Vector2(mp.ignored[0].pos.x, mp.ignored[0].pos.z).distance_to(Vector2(b.pieces[sk].node.global_position.x, b.pieces[sk].node.global_position.z)) < 2.0, "the grey mark sits on the sawmill: " + str(mp.ignored[0]))
	b.pieces[f1].ignore = "no power"
	b.pieces[f2].ignore = "no power"
	mp.refresh_problems()
	check(mp.problems.is_empty() and mp.ignored.size() == 3 and mp.ignored_lines == 2, "the fence too: three grey marks on two lines (%d, %d)" % [mp.ignored.size(), mp.ignored_lines])
	check(mp.ignored.filter(func(m): return m.first).size() == 2, "one name per line")
	check(BS.problem_count_line(mp.problems) == "" and BS.ignored_line(mp.ignored_lines, false) == "2 ignored (grey): N on the J page clears them", "only the grey line above the map")
	BS.clear_ignores(b)
	mp.refresh_problems()
	check(mp.ignored.is_empty() and mp.problems.size() == 3, "cleared: all red again")
	if mp.is_open():
		mp.toggle()
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


func _test_guide_fixed_count() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	var hud = main.hud
	var ui = main.base_status_ui
	var a := {"pos": Vector3(1, 0, 1), "label": "Turret (empty)"}
	var c := {"pos": Vector3(9, 0, 1), "label": "Sawmill (empty)"}
	var d := {"pos": Vector3(4, 0, 7), "label": "Furnace (no fuel)"}
	var seen := {}
	check(BS.count_fixed(seen, [a, c]) == 0 and seen.size() == 2, "count_fixed: the first list fixes nothing and is remembered")
	check(BS.count_fixed(seen, [a, c]) == 0, "the same list again: nothing fixed")
	check(BS.count_fixed(seen, [{"pos": Vector3(1, 0, 1), "label": "Turret (low on rounds)"}, c]) == 0, "a problem that only changes keeps its spot: not fixed")
	check(BS.count_fixed(seen, [c, d]) == 1 and seen.size() == 2, "the turret gone, a furnace new: 1 fixed, the furnace remembered")
	check(BS.count_fixed(seen, []) == 2 and seen.is_empty(), "all gone: both fixed")
	check(BS.done_line(false, 3) == "All defences ready for the night  (3 fixed)" and BS.done_line(true, 1) == "Nothing left to fix at your base  (1 fixed)", "done lines with a count: " + BS.done_line(false, 3))
	check(BS.done_line(false, 0) == "All defences ready for the night", "nothing fixed: no count")
	# In play: three problems, fixed in two steps, a fourth one turns up on the way.
	b.load_data([])
	main.mutants.clear()
	hud.stop_guide()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var s1: String = put.call("sawmill", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	var s2: String = put.call("sawmill", {"kind": "obj", "cx": -3, "cz": 12, "dir": 0, "level": 0})
	var gk: String = put.call("generator", {"kind": "obj", "cx": -7, "cz": 5, "dir": 0, "level": 0})
	check(s1 != "" and s2 != "" and gk != "", "two sawmills and a generator are built (%s, %s, %s)" % [s1, s2, gk])
	if s1 == "" or s2 == "" or gk == "":
		return
	b.pieces[gk].fuel = 0.0
	main.power.tick(0.25)
	main.player.global_position = b.pieces[gk].node.global_position + Vector3(1.0, 0, 0)
	if not ui.is_open():
		ui.toggle()
	check(ui.guide_me() and hud.guide_fixed == 0, "K starts the guide with nothing fixed yet")
	hud._update_guide(0.6)
	b.pieces[gk].fuel = 5.0
	main.power.tick(0.25)
	hud._update_guide(0.6)
	main.player.global_position = b.pieces[s1].node.global_position + Vector3(0, 0, 15.0)
	hud._update_guide(0.6)
	check(hud.guide_is_on() and hud.guide_fixed == 1, "the generator fuelled: 1 fixed, walking about adds none (%d)" % hud.guide_fixed)
	var s3: String = put.call("sawmill", {"kind": "obj", "cx": 0, "cz": 12, "dir": 0, "level": 0})
	check(s3 != "", "a third sawmill is built")
	if s3 == "":
		hud.stop_guide()
		return
	hud._update_guide(0.6)
	check(hud.guide.text.contains("(+2 more)"), "a new empty sawmill joins the list: " + hud.guide.text)
	for k in [s1, s2, s3]:
		b.pieces[k].input = 5
		b.connect_cable(gk, k)
	main.power.tick(0.25)
	hud._update_guide(0.6)
	check(not hud.guide_is_on() and hud.guide.text == "Nothing left to fix at your base  (4 fixed)", "all fixed at once: the green line counts all four: " + hud.guide.text)
	# Stopped and started again: the count starts over.
	b.pieces[gk].fuel = 0.0
	main.power.tick(0.25)
	if not ui.is_open():
		ui.toggle()
	check(ui.guide_me() and hud.guide_fixed == 0, "a new guide starts counting from 0")
	hud.stop_guide()
	if ui.is_open():
		ui.toggle()
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v2.9.17: K on the map (or on a J page with nothing to fix) guides you to the spare sprinklers.
func _test_spare_guide() -> void:
	var SW = load("res://scripts/spare_water.gd")
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	var hud = main.hud
	var ui = main.map_ui
	var page = main.base_status_ui
	var t: Array = SW.targets([{"type": "sprinkler", "pos": Vector3(1, 0, 2)}, {"type": "dew_collector", "pos": Vector3(3, 0, 4)}])
	check(t.size() == 2 and t[0].label.begins_with("Sprinkler (spare") and t[1].label.begins_with("Dew collector (spare") and t[1].pos == Vector3(3, 0, 4), "targets: one per spare piece, named by type: " + str(t.map(func(x): return x.label)))
	check(BS.guide_line(t, Vector3(1, 0, 2), 0.0, "Move next").begins_with("Move next: Sprinkler (spare") and BS.guide_line(t, Vector3(1, 0, 2), 0.0).begins_with("Fix next:"), "the guide line starts with the verb given (Fix next by default)")
	check(BS.done_line(true, 2, "spare") == "No spare sprinklers left  (2 moved)" and BS.done_line(true, 0, "spare") == "No spare sprinklers left", "spare done lines: " + BS.done_line(true, 2, "spare"))
	check(SW.toggle_guide(null, b) == "none", "no HUD: no guide, no crash")
	# In play.
	b.load_data([])
	main.mutants.clear()
	hud.stop_guide()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	if page.is_open():
		page.toggle()
	if not ui.is_open():
		ui.toggle()
	check(ui.guide_spare() == "none" and ui.is_open() and not hud.guide_is_on() and ui.guide_note.begins_with("No spare sprinklers"), "nothing spare: K on the map says so and the map stays open")
	var ss: Dictionary = b.slot_for("sprinkler", Vector3(-12, 0, -4), 0)
	var sk: String = b.place("sprinkler", ss, b.evaluate("sprinkler", ss).y)
	var ds: Dictionary = b.slot_for("dew_collector", Vector3(-10, 0, -4), 0)
	var dk: String = b.place("dew_collector", ds, b.evaluate("dew_collector", ds).y)
	check(sk != "" and dk != "", "a sprinkler and a dew collector 2 m off are built")
	if sk == "" or dk == "":
		if ui.is_open():
			ui.toggle()
		b.load_data([])
		return
	ui.refresh_problems()
	check(ui.spare.size() == 1, "the map rings the sprinkler (%d)" % ui.spare.size())
	main.player.global_position = Vector3(-12, 0, 6)
	check(ui.guide_spare() == "on" and not ui.is_open() and hud.guide_is_on() and hud.guide_kind == "spare" and hud.guide_manual, "K on the map: the spare guide is on and the map closes to follow it")
	hud._update_guide(0.6)
	check(hud.guide.text.begins_with("Move next: Sprinkler (spare") and hud.guide.text.contains(" N,"), "the line points north to the sprinkler: " + hud.guide.text)
	ui.toggle()
	check(ui.guide_spare() == "off" and not hud.guide_is_on() and ui.is_open() and ui.guide_note == "Guide off", "K on the map again turns it off")
	ui.toggle()
	check(ui.guide_note == "", "closing the map clears its note")
	# The siren's guide takes over from the spare one (the night matters more).
	check(SW.toggle_guide(hud, b) == "on", "the spare guide is on again")
	var fake := func() -> Array: return [{"pos": Vector3(1, 0, 1), "label": "Turret (no rounds)"}]
	check(hud.start_guide(fake, false) and hud.guide_kind == "" and not hud.guide_manual, "the siren's guide replaces the spare guide")
	hud._update_guide(0.6)
	check(hud.guide.text.begins_with("Fix next: Turret"), "and says Fix next: " + hud.guide.text)
	hud.stop_guide()
	# Picking the sprinkler up (G in build mode takes it off the base) finishes the guide.
	check(SW.toggle_guide(hud, b) == "on", "spare guide on")
	hud._update_guide(0.6)
	b.remove(sk)
	hud._update_guide(0.6)
	check(not hud.guide_is_on() and hud.guide.text == "No spare sprinklers left  (1 moved)" and hud.guide_kind == "", "the sprinkler moved: the green line says none are left, 1 moved: " + hud.guide.text)
	# The J page: nothing to fix, so K guides you to the spare ones.
	sk = b.place("sprinkler", ss, b.evaluate("sprinkler", ss).y)
	main.power.tick(0.25)
	var stuck: Array = BS.problem_targets(BS.entries(b, main.water, main.oases))
	if not page.is_open():
		page.toggle()
	if stuck.is_empty():
		check(page.guide_me() and hud.guide_kind == "spare" and not page.is_open(), "J page with nothing to fix: K guides you to the spare sprinkler")
	else:
		check(page.guide_me() and hud.guide_kind == "", "J page with something to fix: K guides you to that first (%d)" % stuck.size())
	hud.stop_guide()
	if page.is_open():
		page.toggle()
	b.remove(dk)
	if not page.is_open():
		page.toggle()
	check(not page.guide_me() and page.note.begins_with("Nothing needs fixing") if BS.problem_targets(BS.entries(b, main.water, main.oases)).is_empty() else true, "nothing to fix and nothing spare: the J page says so")
	hud.stop_guide()
	if page.is_open():
		page.toggle()
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v2.9.8: a generator defences hang on that is under 3 cans gets an amber map mark.
func _test_low_gen_marks() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	b.load_data([])
	main.mutants.clear()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var marks := func() -> Array:
		main.power.tick(0.25)
		return BS.problem_marks(BS.entries(b, main.water, main.oases))
	check(BS.problem_count_line([]) == "", "no marks: no line")
	var gk: String = put.call("generator", {"kind": "obj", "cx": -7, "cz": 5, "dir": 0, "level": 0})
	check(gk != "", "a generator is built")
	if gk == "":
		return
	b.pieces[gk].fuel = 2.0
	check(marks.call().is_empty(), "low but nothing hangs on it: no mark")
	var f1: String = put.call("electric_fence", {"kind": "edge", "cx": -12, "cz": 3, "dir": 0, "level": 0})
	check(f1 != "" and b.connect_cable(gk, f1), "a fence piece cabled to it")
	var m: Array = marks.call()
	var gp: Vector3 = b.pieces[gk].node.global_position
	check(m.size() == 1 and m[0].low and m[0].first and m[0].pos.distance_to(gp) < 0.01, "one amber mark on the generator: %s" % [m])
	check(m.size() == 1 and m[0].text.contains("low: a night burns about 3"), "its text says why")
	check(BS.problem_count_line(m) == "1 generator runs low on fuel: J says why", "the map's line: " + BS.problem_count_line(m))
	b.pieces[gk].fuel = 3.0
	check(marks.call().is_empty(), "3 cans: the mark goes")
	# A stuck turret and the low generator together.
	b.pieces[gk].fuel = 1.0
	var tk: String = put.call("turret", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	m = marks.call()
	check(tk != "" and m.size() == 2 and m.filter(func(x): return x.low).size() == 1, "an empty turret (red) and the low generator (amber): %d" % m.size())
	check(BS.problem_count_line(m) == "1 piece needs you, 1 generator runs low: J says why", "both on the line: " + BS.problem_count_line(m))
	b.pieces[gk].fuel = 0.0
	m = marks.call()
	check(m.filter(func(x): return x.low).is_empty() and m.any(func(x): return x.pos.distance_to(gp) < 0.01), "dry: the generator's mark turns red (stuck), not amber")
	# The map picks it up when opened.
	b.pieces[gk].fuel = 2.0
	if tk != "":
		b.pieces[tk].ammo = b.TURRET_AMMO
	var ui = main.map_ui
	if ui.is_open():
		ui.toggle()
	ui.toggle()
	check(ui.problems.size() == 1 and ui.problems[0].low, "the open map shows the amber mark (%d)" % ui.problems.size())
	ui.toggle()
	b.load_data([])
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v2.9.5: L on the base status page loads every turret near you from your pockets.
func _test_turret_top_up() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	var inv = main.inventory
	var ui = main.base_status_ui
	b.load_data([])
	inv.load_data({})
	var keep_pos: Vector3 = main.player.global_position
	main.player.global_position = Vector3(0, keep_pos.y, 0)
	var put := func(slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate("turret", slot)
		return b.place("turret", slot, ev.y) if ev.ok else ""
	var r: Dictionary = ui.top_up()
	check(r.rounds == 0 and ui.note == "You have no turrets yet", "no turrets: nothing to load (%s)" % ui.note)
	var t1: String = put.call({"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	var t2: String = put.call({"kind": "obj", "cx": -5, "cz": 9, "dir": 0, "level": 0})
	var t3: String = put.call({"kind": "obj", "cx": -1, "cz": 9, "dir": 0, "level": 0})
	check(t1 != "" and t2 != "" and t3 != "", "three turrets are built (%s)" % [[t1, t2, t3]])
	if t1 == "" or t2 == "" or t3 == "":
		main.player.global_position = keep_pos
		return
	b.pieces[t1].ammo = 0
	b.pieces[t2].ammo = 30
	b.pieces[t3].ammo = 200
	var order: Array = BS.turrets_to_top_up(b, Vector3.ZERO).keys
	check(order == [t1, t2, t3], "emptiest first: %s" % [order])
	r = ui.top_up()
	check(r.rounds == 0 and ui.note.begins_with("You have no 9mm rounds"), "no rounds in your pockets: " + ui.note)
	# 50 rounds: both low turrets get to 40 before any fills up.
	inv.add("ammo_9mm", 50)
	r = ui.top_up()
	check(b.pieces[t1].ammo == 40 and b.pieces[t2].ammo == 40 and b.pieces[t3].ammo == 200, "a short supply covers the low ones first: %d, %d, %d" % [b.pieces[t1].ammo, b.pieces[t2].ammo, b.pieces[t3].ammo])
	check(r.rounds == 50 and r.turrets == 2 and r.short == 0 and inv.count_of("ammo_9mm") == 0, "50 rounds went into 2 turrets (%s)" % [r])
	check(ui.note == "Loaded 50 rounds into 2 turrets", "the page says so: " + ui.note)
	# Plenty: every turret fills, the rest stays in your pockets.
	inv.add("ammo_9mm", 600)
	r = ui.top_up()
	var full: int = b.TURRET_AMMO
	check(b.pieces[t1].ammo == full and b.pieces[t2].ammo == full and b.pieces[t3].ammo == full, "all three are full")
	check(r.rounds == 3 * full - 280 and inv.count_of("ammo_9mm") == 600 - r.rounds, "only what fits is taken (%d, %d left)" % [r.rounds, inv.count_of("ammo_9mm")])
	r = ui.top_up()
	check(r.rounds == 0 and ui.note == "Every turret in reach is full", "full: " + ui.note)
	# Too few rounds to bring every empty one to 40.
	b.pieces[t1].ammo = 0
	b.pieces[t2].ammo = 0
	inv.load_data({})
	inv.add("ammo_9mm", 25)
	r = ui.top_up()
	check(r.short == 2 and ui.note.contains("out of 9mm, 2 turrets are still under 40"), "it says when you ran out: " + ui.note)
	# Too far away.
	main.player.global_position = Vector3(200, keep_pos.y, 0)
	inv.add("ammo_9mm", 100)
	r = ui.top_up()
	check(r.rounds == 0 and r.far == 3 and ui.note.begins_with("No turrets within 60 m"), "far from the base: " + ui.note)
	main.player.global_position = Vector3(0, keep_pos.y, 0)
	# The key works only while the page is open.
	if main.map_ui.is_open():
		main.map_ui.toggle()
	var before: int = b.pieces[t1].ammo + b.pieces[t2].ammo
	ui._unhandled_input(_action("top_up"))
	check(not ui.is_open() and b.pieces[t1].ammo + b.pieces[t2].ammo == before, "L does nothing with the page shut")
	ui.toggle()
	ui._unhandled_input(_action("top_up"))
	check(b.pieces[t1].ammo + b.pieces[t2].ammo == before + 100, "L on the open page loads them (%d to %d)" % [before, b.pieces[t1].ammo + b.pieces[t2].ammo])
	ui.toggle()
	# Loading by hand still fills to full.
	b.pieces[t1].ammo = 0
	inv.add("ammo_9mm", 300)
	check(main.load_turret(t1) == full and b.pieces[t1].ammo == full, "E still fills a turret to full")
	main.player.global_position = keep_pos
	b.load_data([])
	inv.load_data({})


## v2.9.6: L on the base status page also fuels the generators near you.
func _test_generator_top_up() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	var inv = main.inventory
	var ui = main.base_status_ui
	b.load_data([])
	inv.load_data({})
	var keep_pos: Vector3 = main.player.global_position
	main.player.global_position = Vector3(0, keep_pos.y, 0)
	var put := func(type: String, cx: int) -> String:
		var slot := {"kind": "obj", "cx": cx, "cz": -9, "dir": 0, "level": 0}
		var ev: Dictionary = b.evaluate(type, slot)
		return b.place(type, slot, ev.y) if ev.ok else ""
	var g1: String = put.call("generator", -8)
	var g2: String = put.call("generator", -4)
	var g3: String = put.call("generator", 0)
	check(g1 != "" and g2 != "" and g3 != "", "three generators are built (%s)" % [[g1, g2, g3]])
	if g1 == "" or g2 == "" or g3 == "":
		main.player.global_position = keep_pos
		return
	b.pieces[g1].fuel = 0.0
	b.pieces[g2].fuel = 1.5
	b.pieces[g3].fuel = 8.0
	var order: Array = BS.generators_to_fuel(b, Vector3.ZERO).keys
	check(order == [g1, g2, g3], "driest first: %s" % [order])
	var r: Dictionary = ui.top_up()
	check(r.fuel.cans == 0 and ui.note == "You have no fuel cans to pour in", "no turrets, no fuel cans: " + ui.note)
	# 4 cans: the dry one gets 3 (to the night mark), the half-empty one the last (to 2.5).
	inv.add("fuel", 4)
	r = ui.top_up()
	var f1: float = b.pieces[g1].fuel
	var f2: float = b.pieces[g2].fuel
	check(is_equal_approx(f1, 3.0) and is_equal_approx(f2, 2.5) and is_equal_approx(b.pieces[g3].fuel, 8.0), "a short supply goes to the driest first: %.1f, %.1f, %.1f" % [f1, f2, b.pieces[g3].fuel])
	check(r.fuel.cans == 4 and r.fuel.gens == 2 and r.fuel.short == 1 and inv.count_of("fuel") == 0, "4 cans into 2 generators, one still short (%s)" % [r.fuel])
	check(ui.note == "Poured 4 fuel cans into 2 generators; out of fuel cans, 1 generator is still under 3 cans", "the page says so: " + ui.note)
	# Plenty: each fills as far as E would (a can goes in while there's room for a whole one).
	inv.add("fuel", 30)
	r = ui.top_up()
	var tank: float = b.GEN_TANK
	for k in [g1, g2, g3]:
		check(b.pieces[k].fuel > tank - 1.0 and b.pieces[k].fuel <= tank, "%s is full (%.1f)" % [k, b.pieces[k].fuel])
	check(inv.count_of("fuel") == 30 - r.fuel.cans and r.fuel.cans == 7 + 7 + 2, "only what fits is taken (%d cans, %d left)" % [r.fuel.cans, inv.count_of("fuel")])
	r = ui.top_up()
	check(r.fuel.cans == 0 and ui.note == "Every generator in reach is full", "full: " + ui.note)
	# With turrets too, both halves are on one line.
	var ts := {"kind": "obj", "cx": 4, "cz": -9, "dir": 0, "level": 0}
	var t: String = b.place("turret", ts, b.evaluate("turret", ts).y)
	b.pieces[t].ammo = 0
	b.pieces[g1].fuel = 0.0
	inv.add("ammo_9mm", 20)
	r = ui.top_up()
	check(b.pieces[t].ammo == 20 and is_equal_approx(b.pieces[g1].fuel, tank), "one press loads the turret and fuels the generator")
	check(ui.note.begins_with("Loaded 20 rounds into 1 turret; out of 9mm") and ui.note.ends_with(". Poured 10 fuel cans into 1 generator"), "both on one line: " + ui.note)
	# Too far away.
	main.player.global_position = Vector3(200, keep_pos.y, 0)
	b.pieces[g1].fuel = 0.0
	r = ui.top_up()
	check(r.fuel.cans == 0 and r.fuel.far == 3 and ui.note.contains("No generators within 60 m"), "far from the base: " + ui.note)
	main.player.global_position = Vector3(0, keep_pos.y, 0)
	# The page names L for a dry generator; E still pours one can.
	var gl: Array = BS.generator_state(b, b.pieces[g1])
	check(gl[0] == BS.STUCK and gl[1].contains("or L on this page"), "a dry generator's line names L: " + gl[1])
	check(main.power.add_fuel(g1, inv) and is_equal_approx(b.pieces[g1].fuel, 1.0), "E still pours one can")
	main.player.global_position = keep_pos
	b.load_data([])
	inv.load_data({})


## v2.9.21: L on the base status page says where the pieces it served stand once
## you have an outpost (and reads as before without one).
func _test_top_up_places() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	var inv = main.inventory
	var ui = main.base_status_ui
	var oa = main.oases
	b.load_data([])
	inv.load_data({})
	var was: Array = []
	for o in oa.list:
		was.append(o.claimed)
		o.claimed = false
	oa._apply_zones()
	var keep_pos: Vector3 = main.player.global_position
	var restore := func() -> void:
		for i in was.size():
			oa.list[i].claimed = was[i]
		oa._apply_zones()
		main.player.global_position = keep_pos
		b.load_data([])
		inv.load_data({})
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var tb: String = put.call("turret", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	check(tb != "", "a turret at the base")
	check(BS.served_place(b, [tb], oa) == "", "no outpost claimed: no place on the line")
	check(BS.served_place(b, [tb], null) == "" and BS.served_place(b, [], oa) == "", "no oases or nothing served: no place")
	# The plain line is unchanged without an outpost.
	main.player.global_position = Vector3(0, keep_pos.y, 0)
	b.pieces[tb].ammo = 0
	inv.add("ammo_9mm", 50)
	var r: Dictionary = ui.top_up()
	check(ui.note == "Loaded 50 rounds into 1 turret", "without outposts the line reads as before: " + ui.note)
	oa.list[0].claimed = true
	oa._apply_zones()
	var post: Vector3 = oa.list[0].post_pos
	var pond: Vector3 = oa.list[0].pos
	var away := Vector2(post.x - pond.x, post.z - pond.z).normalized()
	var near_slot := func(t: String, dist: float) -> String:
		for turn in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.0, -2.0]:
			for extra in [0.0, 2.0, 4.0]:
				var d: Vector2 = away.rotated(float(turn)) * (dist + float(extra))
				var slot := {"kind": "obj", "cx": int(floor((post.x + d.x) / b.CELL)), "cz": int(floor((post.z + d.y) / b.CELL)), "dir": 0, "level": 0}
				var k: String = put.call(t, slot)
				if k != "":
					return k
		return ""
	var to: String = near_slot.call("turret", 4.0)
	var go: String = near_slot.call("generator", 7.0)
	check(to != "" and go != "", "a turret and a generator at outpost 1 (%s, %s)" % [to, go])
	if to == "" or go == "":
		restore.call()
		return
	check(BS.served_place(b, [tb], oa) == "at the base", "the base turret: " + BS.served_place(b, [tb], oa))
	check(BS.served_place(b, [to, go], oa) == "at outpost 1", "the outpost's pieces: " + BS.served_place(b, [to, go], oa))
	check(BS.served_place(b, [to, tb], oa) == "at the base and outpost 1", "both: " + BS.served_place(b, [to, tb], oa))
	# Standing at the outpost, L serves its pieces and says so.
	main.player.global_position = Vector3(post.x, keep_pos.y, post.z)
	b.pieces[to].ammo = 0
	b.pieces[go].fuel = 0.0
	inv.add("ammo_9mm", 30)
	inv.add("fuel", 2)
	r = ui.top_up()
	check(r.place == "at outpost 1" and r.fuel.place == "at outpost 1", "both halves served outpost 1 (%s / %s)" % [r.place, r.fuel.place])
	check(ui.note.begins_with("Loaded 30 rounds into 1 turret at outpost 1;") and ui.note.contains("Poured 2 fuel cans into 1 generator at outpost 1"), "the line names the outpost: " + ui.note)
	# A long line is split after its sentences so it fits on the page.
	var font := ThemeDB.fallback_font
	var size_was: Vector2 = ui._canvas.size
	ui._canvas.size = Vector2(1280, 720)  # v2.23.8: the headless window is tiny; lay out as on a real screen
	var room: float = maxf(ui._canvas.size.x - 160.0, 200.0)
	ui._say(ui.note + ". " + ui.note)
	var nl: Array = ui.note_lines()
	check(nl.size() >= 2 and " ".join(nl) == ui.note, "a long note is split into %d lines without losing words" % nl.size())
	check(nl.all(func(l): return font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x <= room or not l.contains(". ")), "each line fits across the page (%d px)" % int(room))
	ui._say("Every turret in reach is full")
	check(ui.note_lines() == ["Every turret in reach is full"], "a short note stays one line")
	ui._say("")
	check(ui.note_lines().is_empty(), "no note: no lines")
	ui._canvas.size = size_was
	# More than one outpost, with stand-in pieces at each post.
	if oa.list.size() >= 3:
		oa.list[1].claimed = true
		oa.list[2].claimed = true
		var fake := {"pieces": {}}
		var nodes: Array = []
		for i in 3:
			var n := Node3D.new()
			main.add_child(n)
			n.global_position = oa.list[i].post_pos
			nodes.append(n)
			fake.pieces["p%d" % i] = {"node": n}
		var h := Node3D.new()
		main.add_child(h)
		h.global_position = Vector3(0, 0, 0)
		nodes.append(h)
		fake.pieces["home"] = {"node": h}
		check(BS.served_place(fake, ["p2", "p0"], oa) == "at outposts 1 and 3", "two outposts: " + BS.served_place(fake, ["p2", "p0"], oa))
		check(BS.served_place(fake, ["p1", "home", "p2", "p0"], oa) == "at the base and outposts 1, 2 and 3", "the base and three: " + BS.served_place(fake, ["p1", "home", "p2", "p0"], oa))
		check(BS.served_place(fake, ["gone"], oa) == "", "a piece that is gone: no place")
		for n in nodes:
			n.free()
	restore.call()


## v2.9.2: turrets, floodlights and electric fences on the base status page.
func _test_base_status_defences() -> void:
	var BS = load("res://scripts/base_status.gd")
	var b = main.building
	var inv = main.inventory
	b.load_data([])
	inv.load_data({})
	main.mutants.clear()
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		check(ev.ok, "a %s can be built (%s)" % [t, ev.reason])
		return b.place(t, slot, ev.y)
	var find := func(key: String) -> Dictionary:
		for e in BS.entries(b, main.water, main.oases):
			if e.key == key or e.get("keys", []).has(key):
				return e
		return {}
	var tk: String = put.call("turret", {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0})
	var t: Dictionary = b.pieces[tk]
	main.power.tick(0.25)
	var e: Dictionary = find.call(tk)
	check(e.get("state") == BS.STUCK and e.text.contains("no rounds"), "an empty turret is stuck: " + str(e.get("text")))
	check(e.name == "Auto-turret", "it's named: " + str(e.get("name")))
	t.ammo = 12
	e = find.call(tk)
	check(e.state == BS.STUCK and e.text.contains("low, 12/%d rounds" % b.TURRET_AMMO), "a turret low on rounds is flagged: " + e.text)
	t.ammo = 200
	e = find.call(tk)
	check(e.state == BS.RUNNING and e.text.contains("200/") and e.text.contains("no power"), "loaded with no power it's ready, and says power helps: " + e.text)
	var fl: String = put.call("floodlight", {"kind": "obj", "cx": -5, "cz": 9, "dir": 0, "level": 0})
	main.power.tick(0.25)
	e = find.call(fl)
	check(e.state == BS.STUCK and e.text.contains("cable it to a generator"), "a floodlight with no cable: " + e.text)
	var gk: String = put.call("generator", {"kind": "obj", "cx": -7, "cz": 5, "dir": 0, "level": 0})
	b.pieces[gk].fuel = 0.0
	check(b.connect_cable(gk, fl) and b.connect_cable(gk, tk), "cables to the floodlight and the turret")
	main.power.tick(0.25)
	e = find.call(fl)
	check(e.state == BS.STUCK and e.text.contains("out of fuel"), "cabled to an empty generator: " + e.text)
	check(find.call(tk).text.contains("out of fuel") and find.call(tk).state == BS.RUNNING, "the turret still fires, and says its generator is empty: " + find.call(tk).text)
	b.pieces[gk].fuel = 2.0
	main.power.tick(0.25)
	e = find.call(fl)
	check(not b.pieces[fl].powered and e.state == BS.IDLE and e.text.contains("runs at night"), "by day with a fuelled generator it waits for the night: " + e.text)
	# Fence pieces, grouped.
	var f1: String = put.call("electric_fence", {"kind": "edge", "cx": -9, "cz": 3, "dir": 0, "level": 0})
	var f2: String = put.call("electric_fence", {"kind": "edge", "cx": -8, "cz": 3, "dir": 0, "level": 0})
	var f3: String = put.call("electric_fence", {"kind": "edge", "cx": -12, "cz": 3, "dir": 0, "level": 0})
	check(b.connect_cable(gk, f1) and b.connect_cable(gk, f2), "cables to two fence pieces")
	main.power.tick(0.25)
	var list: Array = BS.entries(b, main.water, main.oases)
	var fence_lines: Array = list.filter(func(x): return x.name.begins_with("Electric fence"))
	check(fence_lines.size() == 2, "fences group into one line per state (%d lines)" % fence_lines.size())
	e = find.call(f1)
	check(e.name == "Electric fence (2 pieces)" and e.state == BS.IDLE and e.where.begins_with("nearest "), "the two cabled pieces share a line: %s, %s: %s" % [e.name, e.where, e.text])
	var lone: Dictionary = find.call(f3)
	check(lone.name == "Electric fence" and lone.state == BS.STUCK and lone.text.contains("cable it"), "the lone piece without a cable: %s: %s" % [lone.name, lone.text])
	# Night: the generator runs and they work.
	main.day_night.restore(day, 22.0)
	main.power.tick(0.25)
	check(find.call(fl).state == BS.RUNNING and find.call(fl).text == "lit", "at night the floodlight is lit: " + find.call(fl).text)
	check(find.call(f1).state == BS.RUNNING and find.call(f1).text == "live", "and the fence is live: " + find.call(f1).text)
	check(find.call(tk).text.contains("on power"), "and the turret is on power: " + find.call(tk).text)
	# Plugged straight in (within PLUG_RANGE of a generator, no cable).
	b.disconnect_all(tk)
	var ts2 := {"kind": "obj", "cx": -8, "cz": 6, "dir": 0, "level": 0}
	var tk2: String = put.call("turret", ts2)
	b.pieces[tk2].ammo = 100
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)
	check(find.call(tk2).text.contains("power at night"), "a turret right next to the generator is plugged in: " + find.call(tk2).text)
	check(BS.summary(list).begins_with("%d pieces" % list.size()), "the summary counts defences too: " + BS.summary(list))
	b.load_data([])
	inv.load_data({})
	main.day_night.restore(day, 10.0)
	main.power.tick(0.25)


## v1.13: the main well, the watering can, soil turning green, pipes and sprinklers.
func _test_water() -> void:
	var w = main.water
	var b = main.building
	var inv = main.inventory
	var sh = main.shop
	var player = main.player
	var W = load("res://scripts/water.gd")
	b.load_data([])
	inv.load_data({})
	main.mutants.clear()
	for id in sh.upgrades:
		sh.upgrades[id] = 0
	main.apply_upgrades()
	w.load_data({})
	check(w.well.position.distance_to(Vector3(0, w.well.position.y, 0)) < 5.0, "the main well stands by the flag (%s)" % str(w.well.position))
	check(is_equal_approx(w.store, W.STORE_BASE) and w.cells.is_empty(), "it starts full (%d L) and the sand is dry" % int(w.store))
	# Look at it.
	player.position = Vector3(w.well.position.x, w.well.position.y, w.well.position.z + 2.6)
	player.rotation.y = 0.0
	player.head.rotation.x = -0.5
	player.head.position.y = player.EYE_HEIGHT
	check(player.interact_target() == "mainwell", "the crosshair finds the main well (%s)" % player.interact_target())
	check(main._prompt_for("mainwell").contains("You need a watering can"), "without a can: " + main._prompt_for("mainwell").replace("\n", " / "))
	check(w.use_well() == 0.0, "and E gives nothing")
	inv.add("watering_can", 1)
	check(main._prompt_for("mainwell").contains("[E] Fill the watering can"), "with a can: " + main._prompt_for("mainwell").replace("\n", " / "))
	main.interact("mainwell")
	check(is_equal_approx(w.can, W.CAN_MAX) and is_equal_approx(w.store, W.STORE_BASE - W.CAN_MAX), "E fills the can (%.0f L) from the well (%.0f L left)" % [w.can, w.store])
	check(main._prompt_for("mainwell").contains("is full"), "a full can says so")
	# Pour on the sand.
	var p := Vector3(14.5, 0, 14.5)
	var c: Vector2i = W.cell_of(p.x, p.z)
	check(w.ground_prompt(p).begins_with("Dry sand"), "dry sand: " + w.ground_prompt(p).replace("\n", " / "))
	check(w.pour(p) == "" and is_equal_approx(w.can, W.CAN_MAX - W.POUR), "a pour uses %.0f L of the can" % W.POUR)
	check(not w.is_soil(c) and w.ground_prompt(p).begins_with("Damp sand"), "damp sand isn't soil yet: " + w.ground_prompt(p).replace("\n", " / "))
	w.pour(p)
	w.pour(p)
	check(w.is_soil(c) and w.soil_count() == 1, "%.0f L turns the square to soil" % W.SOIL_NEED)
	w.pour(p)
	check(w.pour(p) == "This ground is soaked for today" and is_equal_approx(w.cell_info(c).wet, W.WET_MAX), "a square soaks up %.0f L a day at most" % W.WET_MAX)
	check(is_equal_approx(w.can, 2.0), "the can has 2 L left")
	# Another square only gets a little.
	var p2 := Vector3(22.5, 0, 14.5)
	var c2: Vector2i = W.cell_of(p2.x, p2.z)
	w.pour(p2)
	check(w.pour(p2).begins_with("The watering can is empty"), "an empty can says where to fill it")
	w.redraw()
	check((w._soil.mesh != null or w._soil_edge.mesh != null) and w._grass.multimesh.instance_count == 0, "soil shows on the ground, no grass yet")
	main.day_night.day_started.emit(main.day_night.day)
	check(is_equal_approx(w.green_of(c), W.GROW) and is_equal_approx(w.cell_info(c).wet, 0.0), "next morning the watered soil is greener (%.2f) and dry again" % w.green_of(c))
	check(w.green_of(c2) == 0.0 and not w.is_soil(c2), "the damp sand next to it didn't green")
	check(is_equal_approx(w.store, W.STORE_BASE), "and the main well is full again")
	w.redraw()
	check(w._grass.multimesh.instance_count > 0, "grass comes up (%d tufts)" % w._grass.multimesh.instance_count)
	for i in 6:
		w.water_cell(c, W.DAY_NEED)
		w.on_morning()
	check(is_equal_approx(w.green_of(c), 1.0), "five well-watered mornings make it fully green")
	w.redraw()
	check(w._plants.multimesh.instance_count > 0, "with small plants (%d)" % w._plants.multimesh.instance_count)
	w.on_morning()
	check(is_equal_approx(w.green_of(c), 1.0 - W.WILT), "a dry morning wilts it a little (%.2f)" % w.green_of(c))
	# Saved.
	w.can = 4.0
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	w.load_data({})
	check(w.cells.is_empty() and w.can == 0.0, "an old save has dry sand and an empty can")
	w.load_data({"store": "lots", "can": null, "cells": [[1, 2, "x", 9.0, 0.5, 0], "junk", [3]], "pipes": 7})
	check(is_equal_approx(w.store, W.STORE_BASE) and w.can == 0.0 and w.cells.size() == 1 and w.pipes.is_empty(), "a broken save loads with sensible defaults")
	main.apply_save_data(data)
	check(is_equal_approx(w.green_of(c), 1.0 - W.WILT) and w.is_soil(c) and is_equal_approx(w.can, 4.0), "soil, green and the can are saved")
	# Bare soil left dry goes back to sand.
	w.cells = {}
	w.water_cell(c2, W.SOIL_NEED)
	w.cells[c2].wet = 0.0
	for i in W.SAND_DAYS:
		w.on_morning()
	check(not w.cells.has(c2), "bare soil dry for %d mornings is sand again" % W.SAND_DAYS)
	# Sprinklers and pipes.
	w.cells = {}
	sh.cash = 2000
	var ss := {"kind": "obj", "cx": 4, "cz": 4, "dir": 0}  # centre (9, 9)
	var ev: Dictionary = b.evaluate("sprinkler", ss)
	check(ev.ok, "a sprinkler can be built in the base (%s)" % ev.reason)
	var sk: String = b.place("sprinkler", ss, ev.y)
	check(w.sprinkler_prompt(sk).contains("no hand pump"), "it needs the hand pump: " + w.sprinkler_prompt(sk).replace("\n", " / "))
	check(sh.buy_upgrade("pump") and w.pump and w._pump_node.visible, "the hand pump upgrade puts a pump on the well")
	check(w.sprinkler_prompt(sk).contains("lay a water pipe"), "then it needs a pipe: " + w.sprinkler_prompt(sk).replace("\n", " / "))
	inv.add("water_pipe", 3)
	var cost: int = w.pipe_cost("main", sk)
	check(w.pipe_click("main") == "" and w.pipe_from == "main", "click the well to start a pipe")
	check(w.pipe_click(sk).begins_with("Not enough water pipe"), "a %d-pipe run needs the pipes" % cost)
	inv.add("water_pipe", 20)
	w.pipe_click(sk)
	check(w.pipes.size() == 1 and inv.count_of("water_pipe") == 23 - cost and w.fed_sprinklers().has(sk), "then a sprinkler is piped to it (%d pipes)" % cost)
	check(w.sprinkler_prompt(sk).begins_with("Sprinkler: watering"), "and waters: " + w.sprinkler_prompt(sk).replace("\n", " / "))
	var near: Array = W.spray_cells(b.pieces[sk].node.global_position)
	check(near.size() >= 4, "it covers %d squares" % near.size())
	w.tick(0.5, true)
	w.tick(0.6, false)
	check(w.cells.is_empty(), "not at night")
	var before: float = w.store
	w.tick(50.0, true)
	var wet: float = w.cell_info(near[0]).wet
	check(is_equal_approx(wet, 1.0) and is_equal_approx(before - w.store, near.size() * 1.0), "by day it waters every square round it (%.2f L each, %.1f L from the well)" % [wet, before - w.store])
	check(b.pieces[sk].spray.emitting, "throwing droplets")
	w.tick(1000.0, true)
	check(is_equal_approx(w.cell_info(near[0]).wet, W.SPRAY_TO), "up to %.0f L a square a day" % W.SPRAY_TO)
	before = w.store
	w.tick(10.0, true)
	check(is_equal_approx(before, w.store) and not b.pieces[sk].spray.emitting, "then it stops using water")
	main.interact("sprinkler:" + sk)
	check(w.sprinkler_prompt(sk).contains("turned off"), "E turns it off")
	# A second sprinkler chained on from the first, too far for one pipe from the well.
	var ss2 := {"kind": "obj", "cx": 12, "cz": 4, "dir": 0}  # centre (25, 9), 24.2 m from the well
	var sk2: String = b.place("sprinkler", ss2, ev.y)
	check(w.pipe_problem("main", sk2).begins_with("Too far"), "a pipe is %d m at most" % int(W.PIPE_MAX))
	check(w.connect_pipe(sk, sk2) and w.fed_sprinklers().has(sk2), "sprinklers pass water on to the next")
	data = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	w.pipes = []
	main.apply_save_data(data)
	check(w.pipes.size() == 2 and not b.pieces[sk].open and b.pieces[sk2].open, "pipes and the valve are saved")
	b.remove(sk)
	w.prune_pipes()
	check(w.pipes.is_empty(), "taking a sprinkler down takes its pipes")
	check(sh.buy_upgrade("well") and is_equal_approx(w.capacity, 350.0), "deepening the main well holds more (%.0f L)" % w.capacity)
	w.on_morning()
	check(is_equal_approx(w.store, 350.0), "and fills it each morning")
	# Clean up.
	for id in sh.upgrades:
		sh.upgrades[id] = 0
	main.apply_upgrades()
	b.load_data([])
	w.load_data({})
	inv.load_data({})


## v1.14: seeds, seed beds, growing over days with water, the midday heat, harvests.
func _test_farming() -> void:
	var f = main.farming
	var w = main.water
	var inv = main.inventory
	var player = main.player
	var F = load("res://scripts/farming.gd")
	var W = load("res://scripts/water.gd")
	var Items = load("res://scripts/items.gd")
	var Shop = load("res://scripts/shop.gd")
	main.building.load_data([])
	main.mutants.clear()
	inv.load_data({})
	w.load_data({})
	f.load_data({})
	# Seeds by drone, for every crop.
	var seeds := {}
	for e in Shop.DRONE:
		for item in e.items:
			if F.crop_of_seed(item) != "":
				seeds[F.crop_of_seed(item)] = true
	check(seeds.size() == F.CROPS.size(), "the drone sells seeds for all %d crops" % seeds.size())
	var kinds := {}
	for c in F.CROPS:
		kinds[F.CROPS[c].kind] = true
		for item in F.CROPS[c].yield:
			if not Items.ITEMS.has(item) or not Items.ITEMS.has(F.seed_of(c)):
				check(false, "%s's seed and harvest (%s) are real items" % [c, item])
	check(kinds.size() == 5, "crops of every kind: food, resource, flower, fruit tree, exotic")
	# Planting needs soil.
	var p := Vector3(14.5, 0, 14.5)
	p.y = main.terrain.surface_height(p.x, p.z)
	var s: Vector2i = F.spot_of(p.x, p.z)
	var c: Vector2i = F.cell_of_spot(s)
	check(f.plant(p, "millet").begins_with("You have no"), "no seeds, no planting")
	inv.add("seed_millet", 3)
	check(f.plant(p, "millet").begins_with("Seeds need soil"), "seeds don't go in sand: " + f.plant(p, "millet"))
	w.water_cell(c, W.SOIL_NEED)
	check(f.plant(p, "millet") == "" and f.plants.has(s) and inv.count_of("seed_millet") == 2, "on soil a seed bed is dug and planted (one seed used)")
	check(f.plant(p, "millet") == "There is already a plant here", "one plant to a bed")
	check(f.plant_problem(Vector3(W.WELL_POS.x, 0, W.WELL_POS.y)) != "", "not in the main well")
	w.cells[c].wet = 0.0
	check(f.plant_prompt(s).contains("day 1 of 3") and f.plant_prompt(s).contains("needs 4 L"), "its prompt: " + f.plant_prompt(s).replace("\n", " / "))
	# Growing a day per watered morning.
	w.on_morning()
	check(f.plants[s].grow == 0.0, "a dry day: no growth")
	w.water_cell(c, 4.0)
	check(f.plant_prompt(s).contains("watered today"), "watered: " + f.plant_prompt(s).replace("\n", " / "))
	w.on_morning()
	check(is_equal_approx(f.plants[s].grow, 1.0), "a watered day: one day grown")
	for i in 2:
		w.water_cell(c, 4.0)
		w.on_morning()
	check(f.is_ripe(f.plants[s]) and f.plant_prompt(s).contains("[E] Harvest (4 millet)"), "ripe after 3 days: " + f.plant_prompt(s).replace("\n", " / "))
	f.redraw()
	check(f._beds.multimesh.instance_count == 1 and f._stalks.multimesh.instance_count >= 6, "a bed and stalks are drawn")
	# Harvest by looking at it and pressing E.
	var cc: Vector2 = F.spot_center(s)
	var g: float = main.terrain.surface_height(cc.x, cc.y)
	player.position = Vector3(cc.x, g, cc.y + 2.4)
	player.rotation.y = 0.0
	player.head.rotation.x = -0.55
	player.head.position.y = player.EYE_HEIGHT
	check(f.look_spot() == s, "the crosshair finds the plant (%s)" % str(f.look_spot()))
	main.interact("")
	check(inv.count_of("millet") == 4 and not f.plants.has(s), "E harvests 4 millet and the bed is free again")
	var food0: float = main.survival.food
	main.survival.food = 50.0
	main.survival.consume("millet")
	check(main.survival.food > 50.0, "millet is food")
	main.survival.food = food0
	# The midday heat.
	f.plant(p, "millet")
	w.cells[c].wet = 0.0
	main.day_night.hour_changed.emit(main.day_night.day, F.HEAT_HOUR)
	check(is_equal_approx(f.plants[s].hp, 1.0 - F.HEAT_HARM) and f.plant_prompt(s).contains("wilting"), "a dry plant wilts in the midday heat")
	f.midday()
	check(f.plants[s].dead and f.plant_prompt(s).begins_with("Dead millet"), "a second dry midday kills it: " + f.plant_prompt(s).replace("\n", " / "))
	f.harvest(s)
	check(not f.plants.has(s), "E clears a dead plant")
	f.plant(p, "millet")
	w.water_cell(c, 4.0)
	f.midday()
	check(is_equal_approx(f.plants[s].hp, 1.0), "watered before noon: no harm")
	f.plants.erase(s)
	# Agave is hardy; saffron needs shade and hates too much water.
	var s2: Vector2i = s + Vector2i(-1, 0)  # the other bed on the same square
	var p2 := Vector3(F.spot_center(s2).x, 0, F.spot_center(s2).y)
	inv.add("seed_agave", 1)
	inv.add("seed_saffron", 1)
	w.cells[c].wet = 0.0
	f.plant(p, "agave")
	f.plant(p2, "saffron")
	f.midday()
	check(is_equal_approx(f.plants[s].hp, 1.0), "agave doesn't mind the heat")
	check(f.plants[s2].dead, "saffron, dry and in the sun, is hurt twice over and dies")
	f.plants[s2].dead = false
	f.plants[s2].hp = 1.0
	w.water_cell(c, 4.0)
	check(f.plant_prompt(s2).contains("needs shade"), "saffron wants shade: " + f.plant_prompt(s2).replace("\n", " / "))
	f.midday()
	check(is_equal_approx(f.plants[s2].hp, 1.0 - F.HEAT_HARM), "watered but in the sun it is still hurt")
	w.water_cell(c, 3.0)
	f.plants[s2].hp = 1.0
	w.on_morning()
	check(f.plants[s2].grow == 0.0 and f.plants[s2].hp < 1.0, "saffron rots with more than 6 L a day")
	f.plants.erase(s)
	f.plants.erase(s2)
	# Flowers make crops near them grow faster and come back after picking.
	inv.add("seed_marigold", 1)
	inv.add("seed_millet", 1)
	f.plant(p, "marigold")
	f.plant(p2, "millet")
	for i in 2:
		w.water_cell(c, 4.0)
		w.on_morning()
	check(f.is_ripe(f.plants[s]) and is_equal_approx(f.plants[s2].grow, 2.0), "marigolds bloom in 2 days")
	w.cells[c].green = 0.2
	var green0: float = w.green_of(c)
	w.water_cell(c, 4.0)
	w.on_morning()
	check(is_equal_approx(f.plants[s2].grow, 3.0) or f.is_ripe(f.plants[s2]), "the millet next to them grows faster (%.1f)" % f.plants[s2].grow)
	check(w.green_of(c) > green0 + W.GROW + 0.05, "and the soil round blooming flowers greens faster (%.2f to %.2f)" % [green0, w.green_of(c)])
	var got: Dictionary = f.harvest(s)
	check(got.get("flowers", 0) == 2 and f.plants.has(s) and f.plants[s].fruited and not f.is_ripe(f.plants[s]), "picked marigolds grow back")
	f.plants.erase(s)
	f.plants.erase(s2)
	# A grown date palm shades saffron and spreads soil round it.
	inv.add("seed_date_palm", 1)
	f.plant(p, "date_palm")
	f.plants[s].grow = float(F.CROPS.date_palm.days)
	inv.add("seed_saffron", 1)
	f.plant(p2, "saffron")
	check(f.shaded(s2), "a grown date palm shades the saffron beside it")
	var far: Vector2i = c + Vector2i(1, 1)
	check(not w.is_soil(far), "the sand beyond is dry")
	for i in int(W.SOIL_NEED / F.TREE_SOIL):
		w.on_morning()
	check(w.is_soil(far), "after %d mornings the palm has turned the sand round it to soil" % int(W.SOIL_NEED / F.TREE_SOIL))
	check(f.harvest(s).get("dates", 0) == 4 and f.plants[s].fruited, "it gives dates and keeps fruiting")
	for i in 3:
		f.midday()
	check(not f.plants[s].dead, "a grown palm survives dry middays")
	# Saved.
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	var n: int = f.plants.size()
	f.load_data({})
	check(f.plants.is_empty(), "an old save has no plants")
	f.load_data({"plants": [[1, 2, "millet", "x", null, 0, 0], [1, 2, "triffid", 1, 1, false, false], "junk", 5]})
	check(f.plants.size() == 1 and f.plants[Vector2i(1, 2)].grow == 0.0 and f.plants[Vector2i(1, 2)].hp == 1.0, "a broken save loads with sensible defaults")
	main.apply_save_data(data)
	check(f.plants.size() == n and f.plants[s].crop == "date_palm" and f.plants[s].fruited, "plants, growth and fruiting are saved")
	# Digging uproots.
	f.on_ground_changed(Rect2(cc.x - 0.5, cc.y - 0.5, 1.0, 1.0))
	check(not f.plants.has(s) and f.plants.has(s2), "digging a bed up uproots its plant only")
	# Crafting and the test boxes.
	inv.load_data({})
	inv.add("cotton", 3)
	Items.craft("cloth", inv)
	check(inv.count_of("cloth") == 2, "3 cotton spin into 2 cloth")
	main.open_test_box(1)
	check(main.test_storage.count_of("seed_dragon_fruit") > 0, "the second test box holds the newer items (seeds)")
	main.inventory_ui.close()
	f.load_data({})
	w.load_data({})
	inv.load_data({})


## v1.15: the market at the shop terminal: daily prices, gluts, selling and buying food.
func _test_market() -> void:
	var m = main.market
	var shop = main.shop
	var inv = main.inventory
	var ui = main.shop_ui
	var Market = load("res://scripts/market.gd")
	var Items = load("res://scripts/items.gd")
	var F = load("res://scripts/farming.gd")
	inv.load_data({})
	m.load_data({}, 3)
	# Every harvest has a buyer, and exotic crops are worth the most.
	var missing: Array = []
	for c in F.CROPS:
		for item in F.CROPS[c].yield:
			if not Market.GOODS.has(item):
				missing.append(item)
	check(missing.is_empty(), "the market buys every harvest %s" % [missing])
	for item in Market.GOODS:
		if not Items.ITEMS.has(item):
			check(false, "market good %s is a real item" % item)
	var top := 0
	for item in Market.GOODS:
		if item != "saffron" and item != "dragon_fruit" and item != "crude_oil":  # oil isn't a crop (v2.10.7)
			top = maxi(top, Market.GOODS[item].base)
	check(Market.GOODS.saffron.base > Market.GOODS.dragon_fruit.base and Market.GOODS.dragon_fruit.base > top, "exotic crops are worth the most of the crops and goods")
	check(Market.GOODS.rope.base * 1 > Market.GOODS.fibre.base * 3, "rope sells for more than the fibre it is made of")
	# Daily prices: repeatable for a seed and day, different on other days.
	var p3: int = m.price("saffron")
	var m2 = Market.new()
	m2.world_seed = m.world_seed
	m2.day = 3
	check(m2.price("saffron") == p3, "the same world and day give the same price ($%d)" % p3)
	var seen := {}
	for d in range(1, 11):
		m2.day = d
		seen[m2.price("saffron")] = true
		var f: float = m2.daily_factor("millet")
		if f < 0.7 or f > 1.3:
			check(false, "daily millet price stays within its swing (%.2f)" % f)
	check(seen.size() >= 4, "saffron's price changes from day to day (%d prices in 10 days)" % seen.size())
	# Selling: cash in, items out, the price drops with each one sold.
	shop.cash = 0
	inv.add("millet", 30)
	var first: int = m.price("millet")
	var all_value: int = m.sale_value("millet", 30)
	check(all_value < first * 30, "selling a lot gets less than the first price for each ($%d for 30)" % all_value)
	var got: int = m.sell("millet", 10, inv, shop)
	check(got > 0 and shop.cash == got and inv.count_of("millet") == 20, "selling 10 millet pays $%d and takes them" % got)
	check(m.price("millet") < first, "the millet price drops after selling ($%d to $%d)" % [first, m.price("millet")])
	check(m.sell("millet", 99, inv, shop) > 0 and inv.count_of("millet") == 0, "you can only sell what you have")
	check(m.sell("millet", 1, inv, shop) == 0, "nothing left, nothing sold")
	check(m.sell("scrap", 1, inv, shop) == 0 and m.price("scrap") == 0, "the market doesn't buy scrap")
	var low: int = m.price("millet")
	m.on_morning(4)
	m.day = 3  # same day's prices, to see only the glut wear off
	check(m.price("millet") > low, "the glut wears off overnight ($%d to $%d)" % [low, m.price("millet")])
	for i in 10:
		m.on_morning(4 + i)
	check(not m.glut.has("millet"), "after a few days it is gone")
	# Saved, and broken saves load.
	m.day = 3
	m.glut = {"melon": 12.0}
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	m.glut = {}
	main.apply_save_data(data)
	check(is_equal_approx(float(m.glut.get("melon", 0.0)), 12.0), "the glut is saved")
	check(m.day == main.day_night.day, "loading sets today's prices from the saved day")
	m.load_data({"glut": {"melon": "lots", "triffid": 3, "dates": -4, "rope": 2}}, 2)
	check(m.glut.size() == 1 and m.glut.has("rope"), "a broken market save loads what it can")
	m.load_data({"glut": "junk"}, 2)
	check(m.glut.is_empty(), "a junk market save loads empty")
	# Buying food.
	inv.load_data({})
	shop.cash = 0
	check(not m.buy("melon", inv, shop), "no cash, no melon")
	shop.cash = 100
	var bp: int = m.buy_price("melon")
	check(bp >= Market.GOODS.melon.base, "food costs more to buy than it sells for ($%d)" % bp)
	check(m.buy("melon", inv, shop) and inv.count_of("melon") == 1 and shop.cash == 100 - bp, "buying a melon takes $%d" % bp)
	check(not m.buy("saffron", inv, shop), "the market doesn't sell saffron")
	# The shop screen's market page.
	inv.load_data({})
	inv.add("dates", 8)
	shop.cash = 0
	ui.open()
	ui.show_page(3)
	var row: Dictionary = ui.market_rows["dates"]
	check(ui._market_page.visible and not ui._counter.visible, "the market tab shows the market page")
	check(row.name.text.contains("8") and not row.all.disabled and ui.market_rows["saffron"].all.disabled, "rows show what you have: " + row.name.text)
	var expect: int = m.sale_value("dates", 8)
	check(row.all.text.contains("$%d" % expect), "sell all shows the total: " + row.all.text)
	row.all.pressed.emit()
	check(inv.count_of("dates") == 0 and shop.cash == expect, "the sell all button sells them ($%d)" % shop.cash)
	check(ui.market_buy_buttons.size() == Market.FOR_SALE.size(), "the market sells %d foods" % ui.market_buy_buttons.size())
	ui.close()
	inv.load_data({})
	m.load_data({}, main.day_night.day)


## v1.16: animals drawn by green land and water, hunting, cooking, and mutants
## drawn to the main well and the fields.
func _test_life() -> void:
	var an = main.animals
	var rd = main.raids
	var w = main.water
	var f = main.farming
	var inv = main.inventory
	var player = main.player
	var A = load("res://scripts/animals.gd")
	var Animal = load("res://scripts/animal.gd")
	var R = load("res://scripts/raids.gd")
	var W = load("res://scripts/water.gd")
	var F = load("res://scripts/farming.gd")
	var Waves = load("res://scripts/waves.gd")
	var Items = load("res://scripts/items.gd")
	main.building.load_data([])
	main.mutants.clear()
	an.clear()
	inv.load_data({})
	w.load_data({})
	f.load_data({})
	main.day_night.restore(main.day_night.day, 10.0)
	player.position = Vector3(0, main.terrain.surface_height(0, 60) + 0.1, 60)
	# How many animals the land draws.
	check(A.wanted(0.0).values().all(func(n): return n == 0), "dead sand draws no animals")
	var wd: Dictionary = A.wanted(12.0)
	check(wd.gazelle == 3 and wd.jackal == 1 and wd.bird == 6, "12 green draws 3 gazelles, a jackal and 6 birds (%s)" % str(wd))
	var big: Dictionary = A.wanted(500.0)
	check(big.gazelle + big.jackal == A.MAX_GROUND and big.bird == A.MAX_BIRDS, "and no more than %d grazers and %d birds" % [A.MAX_GROUND, A.MAX_BIRDS])
	check(an.try_spawn(10.0) == "" and an.alive().is_empty(), "no green, no animals")
	# Green some land by the base.
	for x in range(2, 6):
		for z in range(2, 5):
			var c := Vector2i(x, z)
			w.water_cell(c, W.SOIL_NEED)
			w.cells[c].green = 1.0
	check(is_equal_approx(w.green_total(), 12.0) and an.life_score() >= 12.0, "12 green squares give a life score of %.1f" % an.life_score())
	check(an.try_spawn(20.0) == "", "no animals come in at night")
	an.day = 4
	an.spawned_today = 0
	check(an.try_spawn(10.0) == "gazelle" and an.count_of("gazelle") == 1, "by day a gazelle comes in")
	var g = an.alive()[0]
	var first: Vector3 = g.position
	var first_goal: Vector3 = g.goal
	check(Vector2(g.position.x, g.position.z).length() > A.SPAWN_MIN - 5.0, "from out in the desert (%.0f m)" % Vector2(g.position.x, g.position.z).length())
	var well: Vector3 = R.well_goal()
	var on_green: bool = w.cells.keys().any(func(c): return W.cell_center(c).distance_to(Vector2(g.goal.x, g.goal.z)) < 4.5)
	check(on_green or Vector2(g.goal.x - well.x, g.goal.z - well.z).length() < 6.0, "heading for the green land or the main well")
	an.clear()
	an.spawned_today = 0
	an.try_spawn(10.0)
	check(an.alive()[0].position.is_equal_approx(first) and an.alive()[0].goal.is_equal_approx(first_goal), "the same world and day bring the same animal")
	var kinds := []
	for i in 12:
		var k: String = an.try_spawn(10.0)
		if k != "":
			kinds.append(k)
	var want: Dictionary = A.wanted(an.life_score())
	check(an.count_of("gazelle") == want.gazelle and an.count_of("jackal") == want.jackal and an.count_of("bird") == want.bird and want.bird % A.FLOCK == 0,
		"then the rest come in (%s), birds in flocks of %d" % [", ".join(kinds), A.FLOCK])
	check(an.try_spawn(10.0) == "", "until the land is full")
	# Shy gazelles, bold jackals.
	an.clear()
	var ga = an.spawn("gazelle", Vector3(30, 0, 60), Vector3(30, 0, 40))
	ga.set_physics_process(false)
	player.position = Vector3(30, ga.position.y, 50)
	player.crouching = true
	ga._decide()
	check(ga.state != Animal.State.FLEE, "crouching, you can creep 10 m from a gazelle")
	player.crouching = false
	ga._decide()
	check(ga.state == Animal.State.FLEE, "standing up, it bolts")
	var ja = an.spawn("jackal", Vector3(34, 0, 50), Vector3(30, 0, 40))
	ja.set_physics_process(false)
	ja._decide()
	check(ja.state == Animal.State.ATTACK, "a jackal comes for you when you're close")
	main.survival.health = 100.0
	ja.global_position = player.global_position + Vector3(1.0, 0, 0)
	ja._physics_process(0.05)
	check(main.survival.health < 100.0, "and bites (health %d)" % int(main.survival.health))
	ja.take_hit(25.0, ja.global_position, Vector3.FORWARD)
	ja._decide()
	check(ja.state == Animal.State.FLEE, "hurt badly, it runs off")
	var bird = an.spawn("bird", Vector3(36, 0, 70), Vector3(30, 0, 40))
	bird.set_physics_process(false)
	check(an.alert(Vector3(36, 0, 72), 30.0) >= 1 and bird.state == Animal.State.FLEE, "a gunshot scares the birds off")
	# Hunting: a body to butcher.
	ga.take_hit(200.0, ga.global_position, Vector3.FORWARD)
	check(ga.is_dead() and ga.collision_layer == Animal.DEAD_LAYER, "a shot gazelle falls over")
	check(an.prompt("animal:" + ga.name) == "[E] Butcher the gazelle (3 raw meat)", "its prompt: " + an.prompt("animal:" + ga.name))
	check(main._prompt_for("animal:" + ga.name).begins_with("[E] Butcher"), "the crosshair prompt shows it")
	main.interact("animal:" + ga.name)
	check(inv.count_of("raw_meat") == 3 and an.find(ga.name) == null, "butchering gives 3 raw meat and the body is gone")
	check(not main.survival.can_consume("raw_meat") and main.survival.can_consume("cooked_meat"), "raw meat must be cooked before you can eat it")
	check(Items.ITEMS.has("raw_meat") and main.test_items().has("cooked_meat"), "meat is in the test boxes")
	# Cooking at a fire pit.
	var b = main.building
	var ev: Dictionary = b.evaluate("fire_pit", {"kind": "obj", "cx": -3, "cz": 6, "dir": 0, "level": 0})
	var pk: String = b.place("fire_pit", {"kind": "obj", "cx": -3, "cz": 6, "dir": 0, "level": 0}, ev.y)
	var rec: Dictionary = b.pieces[pk]
	check(main._prompt_for("fire:" + pk).contains("Light the fire to cook"), "a cold fire can't cook: " + main._prompt_for("fire:" + pk).replace("\n", " / "))
	inv.add("wood", 1)
	main.interact("fire:" + pk)
	check(rec.burn > 0.0 and inv.count_of("raw_meat") == 3, "E with wood lights it (the meat waits)")
	var burn: float = rec.burn
	check(main._prompt_for("fire:" + pk).contains("[E] Cook 3 raw meat"), "then: " + main._prompt_for("fire:" + pk).replace("\n", " / "))
	main.interact("fire:" + pk)
	check(inv.count_of("raw_meat") == 0 and inv.count_of("cooked_meat") == 3, "E cooks the meat")
	check(is_equal_approx(rec.burn, burn - 3 * load("res://scripts/camp.gd").COOK_EACH), "cooking burns the fire down")
	main.survival.food = 20.0
	main.survival.consume("cooked_meat")
	check(main.survival.food > 55.0, "cooked meat is a good meal (food %d)" % int(main.survival.food))
	# Dusk and night.
	var gz = an.spawn("gazelle", Vector3(20, 0, 20), Vector3(10, 0, 10))
	var dead = an.spawn("gazelle", Vector3(22, 0, 20), Vector3(10, 0, 10))
	dead.take_hit(500.0, dead.global_position, Vector3.FORWARD)
	an.on_dusk()
	check(gz.state == Animal.State.LEAVE, "at dusk the animals head back out")
	# Saving.
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	var n_all: int = an.all().size()
	an.clear()
	main.apply_save_data(data)
	main.day_night.restore(main.day_night.day, 10.0)
	check(an.all().size() == n_all and an.all().filter(func(a): return a.is_dead()).size() == 1, "animals and bodies are saved (%d)" % an.all().size())
	check(an.alive().any(func(a): return a.state == Animal.State.LEAVE), "and still leaving")
	an.load_data({"list": [{"type": "unicorn", "pos": [0, 0, 0], "goal": [0, 0]}, {"type": "gazelle", "pos": "x"}, 7,
		{"type": "jackal", "pos": [1, 0, 1], "goal": [0, 0], "hp": "lots"}], "spawned": "many"}, main.day_night.day)
	check(an.all().size() == 1 and is_equal_approx(an.all()[0].health, 40.0), "broken animal entries are skipped or fixed")
	data.erase("animals")
	main.apply_save_data(data)
	main.day_night.restore(main.day_night.day, 10.0)
	check(an.all().is_empty(), "older saves load with no animals")
	an.on_dusk()
	an.spawn("gazelle", Vector3(20, 0, 20), Vector3(10, 0, 10))
	an.on_night()
	check(an.alive().is_empty(), "by nightfall they're gone")
	an.clear()
	# --- The night side: the lure, the well, the fields and pipes ---
	check(R.lure_for(0.0, 0.0) == 0 and R.lure_for(80.0, 8.5) == 4 and R.lure_for(5000.0, 0.0) == R.LURE_MAX,
		"water drawn and green land draw extra mutants (80 L + 8.5 green = 4, at most %d)" % R.LURE_MAX)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	check(Waves.wave_mix(1, rng, 1.0, 3).size() == Waves.wave_size(1) + 3, "the lure adds to the wave")
	w.store = w.capacity - 80.0
	check(rd.lure() == 2 + 3, "today: 80 L drawn and 12 green squares draw 5 (%d)" % rd.lure())
	var wv = main.waves
	wv.on_dusk(main.day_night.day)
	check(wv.lure == 5 and wv.preview_next().size() == Waves.wave_size(wv.wave + 1) + 5, "the siren works out tonight's lure")
	main.hud.banner.text = ""
	main.shop.upgrades.radio = 1
	wv.siren.emit()
	check(main.hud.banner.text.contains("draw 5 of them"), "the radio says so: " + main.hud.banner.text)
	main.shop.upgrades.radio = 0
	# Plants for the raiders.
	inv.add("seed_millet", 10)
	var spots: Array = []
	for x in [9.0, 11.0, 13.0]:
		var p := Vector3(x, 0, 9.0)
		p.y = main.terrain.surface_height(p.x, p.z)
		check(f.plant(p, "millet") == "", "millet planted at %.0f, 9" % x)
		spots.append(F.spot_of(p.x, p.z))
	main.mutants.clear()
	main.day_night.restore(main.day_night.day, 21.0)
	wv.start_wave()
	check(wv.remaining() == Waves.wave_size(wv.wave) + 5, "the night wave is %d bigger (%d)" % [5, wv.remaining()])
	check(wv.stats.lure == 5, "and the wave remembers why")
	for i in 30:
		wv._process(1.0)
	var homes := {}
	for m in wv.hunters():
		var to_well: bool = Vector2(m.home.x - well.x, m.home.z - well.z).length() < 0.1
		var to_field: bool = spots.any(func(s): return F.spot_center(s).distance_to(Vector2(m.home.x, m.home.z)) < 0.1)
		homes["well" if to_well else ("field" if to_field else "other")] = true
		if not m.base_goal.is_equal_approx(well):
			homes.bad_base = true
	check(homes.has("well") and homes.has("field") and not homes.has("other") and not homes.has("bad_base"),
		"night waves march on the main well, and some groups go for the fields (%s)" % str(homes.keys()))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	var raider = wv.hunters()[0]
	# Wrecking: a wave mutant at the base picks the nearest plant.
	raider.global_position = Vector3(10.0, main.terrain.surface_height(10, 12), 12.0)
	raider.home = raider.global_position
	raider._wreck_t = 0.0
	check(raider._wreck_target(0.1) and raider._wreck_key == raider.RAID_KEY, "a wave mutant goes for the nearest plant")
	var c0: Vector2 = F.spot_center(spots[0])
	check(Vector2(raider._wander_to.x, raider._wander_to.z).distance_to(F.spot_center(spots[0])) < 0.1 \
			or Vector2(raider._wander_to.x, raider._wander_to.z).distance_to(F.spot_center(spots[1])) < 0.1, "the closest one")
	# Trampling.
	for m in wv.hunters():
		if m != raider:
			m.global_position = Vector3(-60, 0, -60)
	raider.global_position = Vector3(c0.x, raider.global_position.y, c0.y)
	rd.trampled = 0
	rd.tick(0.5)
	check(not f.plants[spots[0]].dead, "a moment on a plant doesn't kill it")
	rd.tick(0.5)
	check(f.plants[spots[0]].dead and rd.trampled == 1 and int(wv.stats.trampled) == 1, "standing on it tramples it dead")
	check(not f.plants[spots[1]].dead, "the plant next to it is fine")
	# Pipes.
	main.shop.cash = 2000
	main.shop.buy_upgrade("pump")
	var ss := {"kind": "obj", "cx": -4, "cz": 4, "dir": 0}
	var sev: Dictionary = b.evaluate("sprinkler", ss)
	var sk: String = b.place("sprinkler", ss, sev.y)
	check(w.connect_pipe("main", sk), "a pipe from the well to a sprinkler")
	var mid: Vector3 = (w.pipe_anchor("main") + w.pipe_anchor(sk)) * 0.5
	raider.global_position = Vector3(mid.x, raider.global_position.y, mid.z)
	check(rd.raid_point(raider.global_position).distance_to(Vector3(mid.x, 0, mid.z)) < 0.2, "pipes are raid targets too")
	rd.tick(1.0)
	check(w.pipes.size() == 1, "a moment on a pipe doesn't break it")
	rd.tick(1.0)
	check(w.pipes.is_empty() and rd.pipes_broken == 1 and int(wv.stats.pipes) == 1, "a mutant on a pipe tears it up")
	wv.stats.size = 1
	check("Plants trampled: 1" in Waves.summary_lines(wv.stats) and "Water pipes torn up: 1" in Waves.summary_lines(wv.stats), "the summary counts them")
	# Nothing left to wreck: on to the well.
	for s in f.plants.keys():
		f.plants[s].dead = true
	raider.home = Vector3(40, 0, 40)
	raider.global_position = Vector3(40, raider.global_position.y, 40)
	raider._wreck_t = 0.0
	check(not raider._wreck_target(0.1) and raider.home.is_equal_approx(well), "a field wrecked, they move on to the main well")
	# Saving a wave with its lure and raiders.
	main.apply_save_data(saved)
	check(wv.active and wv.lure == 5 and wv.hunters().all(func(m): return m.base_goal.is_equal_approx(well)), "the lure and where they're headed are saved")
	var old: Dictionary = saved.duplicate(true)
	old.waves.erase("lure")
	for e in old.mutants.list:
		e.erase("base")
	main.apply_save_data(old)
	check(wv.lure == 0 and wv.hunters().all(func(m): return m.base_goal.is_equal_approx(m.home)), "older saves load with no lure")
	wv.end_wave(false)
	main.mutants.clear()
	f.load_data({})
	w.load_data({})
	b.load_data([])
	main.day_night.restore(main.day_night.day, 10.0)


var life := {}

## Animals moving in real frames, and the weapons hitting them.
func _start_life() -> void:
	var an = main.animals
	var player = main.player
	an.clear()
	main.day_night.restore(main.day_night.day, 10.0)
	player.position = Vector3(-60, main.terrain.surface_height(-60, 60) + 0.1, 60)
	player.rotation.y = 0.0
	player.head.rotation.x = 0.0
	life.walker = an.spawn("gazelle", Vector3(40, 0, 60), Vector3(40, 0, 20))
	life.walker_d = life.walker.position.distance_to(Vector3(40, life.walker.position.y, 20))
	life.bird = an.spawn("bird", Vector3(50, 0, 60), Vector3(50, 0, 0))
	# A gazelle right in front of you (held still), for the gun.
	var eye: Vector3 = player.camera.global_position
	life.target = an.spawn("gazelle", Vector3(eye.x, 0, eye.z - 6.0), Vector3(eye.x, 0, eye.z - 6.0))
	life.target.set_physics_process(false)
	life.target.position.y = eye.y - 1.0


func _check_life() -> void:
	var player = main.player
	var w = life.walker
	var d: float = w.position.distance_to(Vector3(40, w.position.y, 20))
	check(d < life.walker_d - 1.5, "a gazelle walks in towards the green (%.1f m nearer)" % (life.walker_d - d))
	var g: float = main.terrain.surface_height(life.bird.position.x, life.bird.position.z)
	check(life.bird.position.y > g + 2.0, "birds fly in (%.1f m up)" % (life.bird.position.y - g))
	var t = life.target
	var hp: float = t.health
	var gun = main.guns
	main.inventory.add("rifle", 1)
	gun.set_item("rifle")
	gun.mag.rifle = 5
	gun.raise_t = 0.0
	gun._cooldown = 0.0
	gun.ads_amount = 1.0
	var res: Dictionary = gun.try_fire()
	check(res.get("node") == t and t.health < hp, "a rifle shot hits the gazelle (%s)" % str(res.get("kind", "")))
	gun.set_item("")
	main.animals.clear()


## v1.17: the green % of the map, the livable score of the base, milestones and
## their comforts, green land and palms spreading, saving.
func _test_livable() -> void:
	var lv = main.livable
	var w = main.water
	var f = main.farming
	var b = main.building
	var sv = main.survival
	var player = main.player
	var L = load("res://scripts/livable.gd")
	var W = load("res://scripts/water.gd")
	var F = load("res://scripts/farming.gd")
	var Prefabs = load("res://scripts/prefabs.gd")
	var banners: Array = []
	lv.message.connect(func(t): banners.append(t))
	b.load_data([])
	w.load_data({})
	f.load_data({})
	main.shop.upgrades.well = 0
	main.shop.upgrades.pump = 0
	main.shop.upgrades.zone = 0
	main.apply_upgrades()
	lv.load_data({})
	check(L.land_squares() > 9000 and L.land_squares() < 11000, "the map has %d ground squares" % L.land_squares())
	check(lv.green_percent() == 0.0 and lv.hud_text().begins_with("Green 0.00%"), "dead desert: 0%% green (%s)" % lv.hud_text())
	check(lv.score == 6 and lv.parts.water == 6 and lv.parts.shade == 0 and lv.parts.shelter == 0, "a bare base is only the main well: livable %d (%s)" % [lv.score, str(lv.parts)])
	check(lv.level() == 0 and lv.reached == 0, "no milestone yet")
	# Green land near the base and far out.
	for x in range(0, 5):
		for z in range(3, 5):
			var c := Vector2i(x, z)
			w.water_cell(c, W.SOIL_NEED)
			w.cells[c].green = 1.0
	var far := Vector2i(30, 30)
	w.water_cell(far, W.SOIL_NEED)
	w.cells[far].green = 1.0
	lv.refresh()
	check(absf(lv.green_percent() - 11.0 / L.land_squares() * 100.0) < 0.0001, "green %% counts the whole map (%s)" % lv.percent_text())
	check(lv.parts.plants == 20, "10 green squares in the build zone give full plant points, the far one doesn't count (%d)" % lv.parts.plants)
	main.hud._process(0.0)
	check(main.hud.clock.text.contains(lv.hud_text()), "the HUD shows it: " + lv.hud_text())
	# Food plants, a fire pit, palms for shade.
	var spots := [Vector2i(2, 7), Vector2i(3, 7), Vector2i(4, 7), Vector2i(5, 7)]
	for s in spots:
		f.plants[s] = {"crop": "melon", "grow": 1.0, "hp": 1.0, "dead": false, "fruited": false}
	f.plants[Vector2i(6, 7)] = {"crop": "date_palm", "grow": 6.0, "hp": 1.0, "dead": false, "fruited": true}
	f.plants[Vector2i(7, 7)] = {"crop": "millet", "grow": 1.0, "hp": 1.0, "dead": true, "fruited": false}
	var fs := {"kind": "obj", "cx": -3, "cz": 6, "dir": 0, "level": 0}
	b.place("fire_pit", fs, b.evaluate("fire_pit", fs).y)
	lv.refresh()
	check(lv.parts.food == 16, "4 melons, a date palm and a fire pit: food %d (dead plants don't count)" % lv.parts.food)
	check(lv.parts.shade == 4, "a grown date palm gives shade (%d)" % lv.parts.shade)
	check(lv.score == 46 and lv.level() == 1 and lv.reached == 1, "livable %d reaches the first milestone" % lv.score)
	check(banners.size() == 1 and banners[0].contains("Settled"), "and it is announced: " + (banners[0] if banners.size() > 0 else "nothing"))
	lv.refresh()
	check(banners.size() == 1, "only once")
	# Comforts: faster healing at the base.
	player.position = Vector3(0, main.terrain.surface_height(0, 8), 8)
	lv._apply_comforts()
	check(sv.regen_mult == L.HEAL_MULT and not sv.heat_shelter, "settled: you heal twice as fast at the base, but still feel the heat")
	sv.stop_bleeding()  # v2.1: claws and bites earlier in the run left a wound
	sv.health = 50.0
	sv.food = 100.0
	sv.water = 100.0
	sv.tick(4.0, 9.0, false, false)
	check(absf(sv.health - (50.0 + sv.REGEN * 2.0 * 4.0)) < 0.01, "healing %.1f in 4 s" % (sv.health - 50.0))
	player.position = Vector3(0, main.terrain.surface_height(0, 60), 60)
	lv._apply_comforts()
	check(sv.regen_mult == 1.0, "away from the base, normal healing")
	# A cabin, its roof and walls: shelter and shade.
	var at := Vector2i(-8, -8)
	for e in Prefabs.entries("cabin"):
		var slot: Dictionary = {"kind": e.kind, "cx": e.cx + at.x, "cz": e.cz + at.y, "dir": e.dir, "level": e.level}
		var ev: Dictionary = b.evaluate(e.type, slot)
		if ev.ok:
			b.place(e.type, slot, ev.y)
	var cs := {"kind": "obj", "cx": -2, "cz": -9, "dir": 0, "level": 0}
	b.place("chest", cs, b.evaluate("chest", cs).y)
	lv.refresh()
	check(b.keys_of(["roof"]).size() == 4 and lv.parts.shade == 12, "the cabin's 4 roofs add shade (%d)" % lv.parts.shade)
	check(lv.parts.shelter >= 14, "its walls, roof and a chest give shelter (%d)" % lv.parts.shelter)
	check(lv.level() == 2 and banners.size() == 2 and banners[1].contains("Cool camp"), "livable %d: Cool camp" % lv.score)
	player.position = Vector3(0, main.terrain.surface_height(0, 8), 8)
	lv._apply_comforts()
	sv.tick(1.0, 13.0, false, false)
	check(sv.heat_shelter and not sv.hot, "at the base you rest through the midday heat")
	player.position = Vector3(0, main.terrain.surface_height(0, 60), 60)
	lv._apply_comforts()
	sv.tick(1.0, 13.0, false, false)
	check(sv.hot, "out in the desert the heat still gets you")
	# Water upgrades.
	main.shop.upgrades.well = 3
	main.shop.upgrades.pump = 1
	main.apply_upgrades()
	lv.refresh()
	check(lv.parts.water == 18, "a deep well and a pump: water %d" % lv.parts.water)
	check(lv.level() == 3 and banners[-1].contains("Homestead"), "livable %d: Homestead" % lv.score)
	# Homestead: buildings mend each morning.
	var wk: String = b.keys_of(["wall"])[0]
	var top: float = b.max_hp(b.pieces[wk])
	b.pieces[wk].hp = top * 0.5
	lv.on_morning(0)
	check(absf(b.pieces[wk].hp - top * 0.6) < 0.5, "a damaged wall mends 10%% in the morning (%d / %d)" % [int(b.pieces[wk].hp), int(top)])
	check(lv.summary_lines().any(func(l): return l.begins_with("[x] 75")), "the map lists the milestones reached")
	# Saving.
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	check(int(data.livable.reached) == 3, "the milestones reached are saved")
	var n := banners.size()
	main.apply_save_data(data)
	check(lv.reached == 3 and lv.score > 75 and banners.size() == n, "and load back without announcing them again (%d)" % lv.score)
	data.erase("livable")
	main.apply_save_data(data)
	check(lv.reached == 3 and banners.size() == n, "an older save takes the milestones it has as already reached")
	lv.load_data({"reached": "lots"})
	check(lv.reached == 3, "a broken save falls back to the score")
	# Greening spreads round a fully green square.
	b.load_data([])
	w.load_data({})
	f.load_data({})
	main.shop.upgrades.well = 0
	main.shop.upgrades.pump = 0
	main.apply_upgrades()
	var core := Vector2i(10, 10)
	w.water_cell(core, W.SOIL_NEED)
	w.cells[core].green = 1.0
	for i in 3:
		w.water_cell(core, W.DAY_NEED)
		w.on_morning()
	var ring := [core + Vector2i(1, 0), core + Vector2i(-1, 0), core + Vector2i(0, 1), core + Vector2i(0, -1)]
	check(ring.all(func(c): return w.is_soil(c)), "a watered, fully green square turns the sand next to it to soil in 3 mornings")
	check(not w.is_soil(core + Vector2i(1, 1)) and not w.is_soil(core + Vector2i(2, 0)), "only the squares right next to it")
	for i in 6:
		w.water_cell(core, W.DAY_NEED)
		w.on_morning()
	check(ring.all(func(c): return w.is_soil(c) and w.green_of(c) < 0.01), "it stays soil while the green holds, but needs your water to go green")
	for i in 6:
		w.on_morning()
	check(w.green_of(core) < 0.999 and not ring.any(func(c): return w.cells.has(c)), "left dry, the green fades and the soil round it goes back to sand")
	# Palms drop saplings on watered soil.
	w.load_data({})
	f.load_data({})
	for x in range(4, 8):
		for z in range(4, 8):
			w.water_cell(Vector2i(x, z), W.SOIL_NEED)
	var palm: Vector2i = F.spot_of(4.0 * 5 + 2.0, 4.0 * 5 + 2.0)
	f.plants[palm] = {"crop": "date_palm", "grow": 6.0, "hp": 1.0, "dead": false, "fruited": true}
	var first_day := -1
	var first: Array = []
	for d in range(1, 40):
		f.plants = {palm: {"crop": "date_palm", "grow": 6.0, "hp": 1.0, "dead": false, "fruited": true}}
		for x in range(4, 8):
			for z in range(4, 8):
				w.cells[Vector2i(x, z)].wet = W.DAY_NEED
		var got: Array = lv.sprout_palms(d)
		if not got.is_empty():
			first_day = d
			first = got
			break
	check(first_day > 0 and first.size() == 1, "a grown palm drops a sapling now and then (day %d)" % first_day)
	if first_day > 0:
		var sp: Vector2i = first[0]
		check(f.plants.has(sp) and f.plants[sp].crop == "date_palm" and f.plants[sp].grow == 0.0, "a young date palm comes up")
		check(absi(sp.x - palm.x) <= L.SPROUT_REACH and absi(sp.y - palm.y) <= L.SPROUT_REACH, "next to its parent")
		f.plants = {palm: {"crop": "date_palm", "grow": 6.0, "hp": 1.0, "dead": false, "fruited": true}}
		check(lv.sprout_palms(first_day) == first, "the same world and day drop it in the same spot")
		f.plants = {palm: {"crop": "date_palm", "grow": 6.0, "hp": 1.0, "dead": false, "fruited": true}}
		for c in w.cells:
			w.cells[c].wet = 0.0
		check(lv.sprout_palms(first_day).is_empty(), "but only on watered soil")
	check(not f.sprout(F.spot_of(W.WELL_POS.x, W.WELL_POS.y), "date_palm") and not f.sprout(Vector2i(60, 60), "date_palm"), "never on the main well or on sand")
	lv.message.disconnect(lv.message.get_connections().back().callable)
	w.load_data({})
	f.load_data({})
	lv.refresh(false)


## v1.18: hidden oases with springs, reeds, clay and a stash, guards and nests, claimed as outposts.
func _test_oases() -> void:
	var oa = main.oases
	var w = main.water
	var b = main.building
	var inv = main.inventory
	var sv = main.survival
	var mu = main.mutants
	var O = load("res://scripts/oases.gd")
	var W = load("res://scripts/water.gd")
	var B = load("res://scripts/building.gd")
	var banners: Array = []
	oa.message.connect(func(t): banners.append(t))
	b.load_data([])
	mu.clear()
	inv.load_data({})
	w.load_data({})
	main.farming.load_data({})
	oa.load_data({})
	var n: int = oa.count()
	check(n >= 3 and n <= 5, "%d oases in this world" % n)
	var far_ok := true
	var apart_ok := true
	for i in n:
		var p: Vector3 = oa.list[i].pos
		far_ok = far_ok and Vector2(p.x, p.z).length() >= O.MIN_R - 0.01 and Vector2(p.x, p.z).length() <= O.MAX_R + 0.01
		for j in range(i + 1, n):
			apart_ok = apart_ok and Vector2(p.x, p.z).distance_to(Vector2(oa.list[j].pos.x, oa.list[j].pos.z)) >= O.SPACING
	check(far_ok and apart_ok, "out in the desert (%d to %d m from the base) and far apart" % [int(O.MIN_R), int(O.MAX_R)])
	var again: Array = O.find_spots(main.world_seed, main.terrain, oa._avoid)
	check(again.size() == n and again.all(func(q): return oa.list.any(func(o): return o.pos.distance_to(q) < 0.01)), "the same world has the same oases")
	var other: Array = O.find_spots(main.world_seed + 99, main.terrain, oa._avoid)
	check(not other.is_empty() and not (other.size() == n and other.all(func(q): return oa.list.any(func(o): return o.pos.distance_to(q) < 0.01))), "another world has others")
	check(not oa.list[0].has_nest and oa.list.any(func(o): return o.has_nest), "the nearest has no nest, but at least one has (%s)" % str(oa.list.map(func(o): return o.has_nest)))
	var clear_ok := true
	for o in oa.list:
		for v in oa._avoid:
			if Vector2(v.x, v.z).distance_to(Vector2(o.pos.x, o.pos.z)) < O.CLEAR_R:
				clear_ok = false
	check(clear_ok, "no rock, tree or wreck in the ponds")
	var wild: int = 0
	var nest_i: int = -1
	for i in n:
		if oa.list[i].has_nest:
			nest_i = i if nest_i < 0 else nest_i
	var wp: Vector3 = oa.list[wild].pos
	var wc: Vector2i = W.cell_of(wp.x, wp.z)
	check(w.is_soil(wc) and w.green_of(wc) > 0.5, "a wild spring keeps the land round it green (%.2f)" % w.green_of(wc))
	var np: Vector3 = oa.list[nest_i].pos
	check(not w.cells.has(W.cell_of(np.x, np.z)), "a nest's oasis is dead sand")
	check(oa.wild_green() > 1.0 and main.raids.lure() == 0, "wild oasis green doesn't draw the waves (wild %.1f, lure %d)" % [oa.wild_green(), main.raids.lure()])
	# Finding it.
	main.player.global_position = wp + Vector3(0, 1, O.FIND_R - 5.0)
	mu.clear()
	oa.list[wild].guards = 0  # guards are tested below
	oa.tick(0.5)
	check(oa.list[wild].found and banners.size() > 0 and banners.back().contains("found an oasis"), "walking up finds it: " + (banners.back() if banners.size() > 0 else ""))
	# The spring.
	sv.water = 30.0
	check(oa.prompt("oasis:spring:%d" % wild).contains("[E] Drink"), "spring: " + oa.prompt("oasis:spring:%d" % wild).replace("\n", " / "))
	inv.add("watering_can", 1)
	w.can = 0.0
	check(oa.prompt("oasis:spring:%d" % wild).contains("fill the watering can"), "with a can it fills that too")
	main.interact("oasis:spring:%d" % wild)
	check(is_equal_approx(sv.water, sv.MAX) and is_equal_approx(w.can, W.CAN_MAX), "E: drunk your fill (%.0f) and the can is full (%.0f L)" % [sv.water, w.can])
	check(oa.prompt("oasis:spring:%d" % wild).contains("had your fill"), "then: had your fill")
	# Reeds and clay.
	var got := 0
	for k in 6:
		got += oa.take(wild, "reeds")
	check(got == O.REEDS_DAY and inv.count_of("reeds") == O.REEDS_DAY, "cut %d reeds a day" % got)
	check(oa.prompt("oasis:reeds:%d" % wild).contains("Cut for today"), "then: " + oa.prompt("oasis:reeds:%d" % wild).replace("\n", " / "))
	main.interact("oasis:clay:%d" % wild)
	check(inv.count_of("clay") == O.TAKE and oa.prompt("oasis:clay:%d" % wild).contains("%d left" % (O.CLAY_DAY - O.TAKE)), "E digs %d clay" % O.TAKE)
	var Items = load("res://scripts/items.gd")
	check(Items.can_craft("fibre", inv), "reeds strip into fibre at the workbench")
	oa.on_tally()
	check(oa.list[wild].reeds == 0 and oa.list[wild].clay == 0, "they come back by morning")
	# The stash.
	check(oa.prompt("oasis:stash:%d" % wild).contains("Search it"), "an old stash")
	main.interact("oasis:stash:%d" % wild)
	check(inv.count_of("seed_saffron") >= 2 and inv.count_of("seed_dragon_fruit") >= 1, "it holds rare seeds (%d saffron, %d dragon fruit)" % [inv.count_of("seed_saffron"), inv.count_of("seed_dragon_fruit")])
	check(oa.search_stash(wild).is_empty() and oa.prompt("oasis:stash:%d" % wild) == "" and not oa._nodes[wild].stash.visible, "once")
	# Guards.
	oa.list[wild].guards = O.GUARDS
	main.player.global_position = wp + Vector3(0, 1, O.WAKE_R - 5.0)
	mu.top_up(1)
	var wanderers: int = mu.alive().filter(func(m): return m.guard_of < 0).size()
	oa.tick(0.5)
	var gs: Array = oa.guards_of(wild)
	check(gs.size() == O.GUARD_CAP and oa.list[wild].guards == O.GUARDS - O.GUARD_CAP, "coming close wakes %d guards" % gs.size())
	check(gs.all(func(m): return Vector2(m.position.x - wp.x, m.position.z - wp.z).length() < 8.0 and Vector2(m.home.x, m.home.z).distance_to(Vector2(wp.x, wp.z)) < 0.01), "they guard the pond")
	check(mu.top_up(2) == 0 and mu.alive().filter(func(m): return m.guard_of < 0).size() == wanderers, "guards don't count as the desert's wanderers")
	check(oa.prompt("oasis:post:%d" % wild).contains("Kill the guards first (3 left)"), "claim post: " + oa.prompt("oasis:post:%d" % wild).replace("\n", " / "))
	check(not oa.claim(wild), "can't claim it while they're about")
	var saved_guard: Dictionary = gs[0].save_data()
	for m in gs:
		m.take_hit(1000.0, m.global_position, Vector3.FORWARD)
	check(oa.guards_of(wild).is_empty(), "guards killed")
	check(oa.prompt("oasis:post:%d" % wild).contains("You need 6 wood, 2 cloth"), "then it needs materials: " + oa.prompt("oasis:post:%d" % wild).replace("\n", " / "))
	inv.add("wood", 6)
	inv.add("cloth", 2)
	check(oa.prompt("oasis:post:%d" % wild).contains("[E] Claim it"), "with them: [E] Claim it")
	var wg_before: float = oa.wild_green()
	main.interact("oasis:post:%d" % wild)
	check(oa.list[wild].claimed and inv.count_of("wood") == 0 and inv.count_of("cloth") == 0, "claimed (paid)")
	check(b.outposts.size() == 1 and oa._nodes[wild].zone != null and oa._nodes[wild].flag.visible, "it gets a build zone, a ring of stakes and a flag")
	var post: Vector3 = oa.list[wild].post_pos
	var fslot: Dictionary = B.slot_for("foundation", post + Vector3(4, 0, 0), 0)
	var ev: Dictionary = b.evaluate("foundation", fslot)
	check(b.in_zone("foundation", fslot) and ev.ok, "a foundation can go down at the outpost (%s)" % ev.reason)
	var far_slot: Dictionary = B.slot_for("foundation", post + Vector3(O.OUTPOST_R + 6.0, 0, 0), 0)
	check(not b.in_zone("foundation", far_slot), "but not past its zone")
	var fkey: String = b.place("foundation", fslot, ev.y)
	check(b.pieces.has(fkey), "built a foundation at the outpost")
	main.livable.refresh(false)
	var shelter_before: int = int(main.livable.parts.shelter)
	var wslot: Dictionary = B.slot_for("wall", post + Vector3(4, 0, 0), 0)
	var wev: Dictionary = b.evaluate("wall", wslot)
	var wkey: String = b.place("wall", wslot, wev.y) if wev.ok else ""
	main.livable.refresh(false)
	check(wkey != "" and int(main.livable.parts.shelter) == shelter_before, "a wall at the outpost doesn't count for the base's livable score (%s, shelter %d -> %d)" % [wev.reason, shelter_before, int(main.livable.parts.shelter)])
	main._process(0.0)
	check(oa._nodes[wild].zone.highlighted() == false, "the ring lights only in build mode")
	oa.set_highlight(true)
	check(oa._nodes[wild].zone.highlighted(), "and lights in build mode")
	oa.set_highlight(false)
	check(oa.wild_green() < wg_before - 1.0, "a claimed oasis' green is yours: it counts for the lure (wild green %.1f, was %.1f)" % [oa.wild_green(), wg_before])
	# A claimed spring waters further.
	var edge: Vector2i = W.cell_of(wp.x + O.SPRING_R + 2.0, wp.z)
	w.clear_cell(edge)
	oa.on_tally()
	check(w.is_soil(edge) and w.cell_info(edge).wet >= W.DAY_NEED - 0.01, "a claimed spring waters the land further out (%.1f L)" % w.cell_info(edge).wet)
	# The nest.
	var no: Dictionary = oa.list[nest_i]
	var nc: Vector2i = W.cell_of(no.nest_pos.x, no.nest_pos.z)
	w.add_life(nc, W.SOIL_NEED, 0.5)
	oa.on_tally()
	check(not w.cells.has(nc), "a living nest kills the land round it every morning")
	check(oa._nodes[nest_i].stumps.visible and not oa._nodes[nest_i].palms.visible, "its palms are dead stumps")
	check(oa.prompt("oasis:post:%d" % nest_i).contains("Burn out the mutant nest first"), "claim post: burn the nest first")
	inv.remove("fuel", inv.count_of("fuel"))
	check(oa.prompt("oasis:nest:%d" % nest_i).contains("You need a fuel can"), "nest without fuel: " + oa.prompt("oasis:nest:%d" % nest_i).replace("\n", " / "))
	check(not oa.burn_nest(nest_i), "can't burn it without fuel")
	var g0: int = no.guards
	no.guards = 1
	oa.tick(O.NEST_BREED)
	check(no.guards == 2, "a nest breeds more guards (%d)" % no.guards)
	no.guards = g0
	inv.add("fuel", 1)
	check(oa.prompt("oasis:nest:%d" % nest_i).contains("[E] Burn it"), "with a fuel can: [E] Burn it")
	main.interact("oasis:nest:%d" % nest_i)
	check(no.nest == "burning" and inv.count_of("fuel") == 0 and oa._nodes[nest_i].flames.visible, "it burns (one fuel can)")
	var sd: Dictionary = oa.save_data()
	check(sd.list[nest_i].nest == "gone", "saved while burning, it counts as burned")
	oa._process(O.BURN_TIME + 0.1)
	check(no.nest == "gone" and not oa._nodes[nest_i].nest.visible and oa._nodes[nest_i].palms.visible, "it burns out and the palms come back")
	oa.on_tally()
	var npc: Vector2i = W.cell_of(no.pos.x, no.pos.z)
	check(w.is_soil(npc) and w.cell_info(npc).wet >= W.DAY_NEED - 0.01, "the spring starts bringing the land back")
	for k in 3:
		w.on_morning()
	check(w.green_of(npc) > 0.3, "and it greens over the mornings (%.2f)" % w.green_of(npc))
	# Saving and loading.
	sd = oa.save_data()
	var mud: Dictionary = mu.save_data()
	oa.load_data({"list": []})
	check(not oa.list[wild].claimed and b.outposts.is_empty() and oa._nodes[wild].zone == null, "(reset)")
	oa.load_data(sd)
	check(oa.list[wild].claimed and oa.list[wild].stash and oa.list[wild].found and b.outposts.size() == 1 and oa._nodes[wild].zone != null, "loading brings the outpost back")
	check(oa.list[nest_i].nest == "gone" and not oa._nodes[nest_i].nest.visible, "and the burned nest stays burned")
	check(saved_guard.get("guard", -1) == wild, "guards are saved as guards")
	mu.load_data({"list": [saved_guard]})
	check(mu.alive().size() == 1 and mu.alive()[0].guard_of == wild, "and load as guards")
	w.load_data({})
	oa.load_data({})
	check(not oa.list[wild].claimed and not oa.list[wild].found and oa.list[nest_i].nest == "alive" and w.green_of(wc) > 0.5, "an older save gets a new world's oases, green round the wild springs")
	oa.load_data({"list": [5, "x", {"guards": "a", "claimed": "yes", "nest": 3, "reeds": 999}]})
	check(oa.count() == n and oa.list[2].guards == (O.NEST_GUARDS if oa.list[2].has_nest else O.GUARDS) and not oa.list[2].claimed and oa.list[2].reeds == O.REEDS_DAY, "a broken save falls back to defaults")
	oa.load_data({})
	check(main.collect_save_data().has("oases"), "the game saves the oases")
	# Map.
	oa.list[wild].found = true
	main.map_ui.toggle()
	check(main.map_ui.is_open(), "the map opens with a found oasis on it")
	main.map_ui.toggle()
	oa.message.disconnect(oa.message.get_connections().back().callable)
	inv.load_data({})
	mu.clear()
	b.load_data([])
	w.load_data({})
	oa.load_data({"list": []})


## Fills `n` squares far from the base fully green (for the green %).
func _green_squares(w, n: int) -> void:
	w.cells = {}
	var i := 0
	var x := -40
	while i < n:
		for z in range(-40, 40):
			if i >= n:
				break
			w.cells[Vector2i(x, z)] = {"wet": 0.0, "total": 24.0, "green": 1.0, "dry": 0}
			i += 1
		x += 1


## v1.19: green milestones, new seeds and machines, the weather station and rain,
## the ending, and peaceful mode.
func _test_goals() -> void:
	var g = main.goals
	var w = main.water
	var b = main.building
	var sh = main.shop
	var we = main.weather
	var fa = main.farming
	var lv = main.livable
	var G = load("res://scripts/goals.gd")
	var W = load("res://scripts/water.gd")
	var WE = load("res://scripts/weather.gd")
	var F = load("res://scripts/farming.gd")
	var I = load("res://scripts/items.gd")
	var M = load("res://scripts/market.gd")
	var S = load("res://scripts/survival.gd")
	var banners: Array = []
	g.message.connect(func(t): banners.append(t))
	var ended := [0]
	g.ended.connect(func(): ended[0] += 1)
	b.load_data([])
	fa.load_data({})
	w.load_data({})
	we.load_data({})
	g.load_data({})
	check(G.level_of(0.99) == 0 and G.level_of(1.0) == 1 and G.level_of(4.0) == 2 and G.level_of(50.0) == G.GOALS.size(), "green milestones at %s" % str(G.GOALS.map(func(e): return e.at)))
	check(G.at_text(2) == "2.5%" and G.at_text(1) == "1%", "milestone text: %s, %s" % [G.at_text(1), G.at_text(2)])
	check(g.reached == 0 and sh.goal_level == 0 and lv.next_goal == 1.0, "a dead desert has no milestones")
	var locked := []
	for i in sh.DRONE.size():
		if int(sh.DRONE[i].get("goal", 0)) > 0:
			locked.append(i)
	check(locked.size() == 5 and locked.all(func(i): return not sh.order_unlocked(i)), "5 drone orders wait for milestones")
	sh.cash = 5000
	check(not sh.can_order(locked[0]), "a locked order can't be bought, cash or not")
	main.shop_ui.refresh()
	check(main.shop_ui.drone_buttons[locked[0]].text.contains("Locked: reach 1% green"), "the drone page says so: " + main.shop_ui.drone_buttons[locked[0]].text.replace("\n", " / "))
	# The first milestone.
	var land: int = lv.land_squares()
	_green_squares(w, int(ceil(land * 0.01)) + 1)
	g.check()
	check(g.reached == 1 and banners.size() == 1 and banners[0].contains("First green"), "1%% green: the first milestone (%s)" % str(banners))
	check(sh.goal_level == 1 and sh.order_unlocked(locked[0]) and sh.order_unlocked(locked[1]) and not sh.order_unlocked(locked[2]), "it unlocks the new seeds only")
	lv.refresh(false)
	check(lv.hud_text().contains("/ 2.5%"), "the HUD shows the next milestone: " + lv.hud_text())
	g.check()
	check(banners.size() == 1, "a milestone is announced once")
	_green_squares(w, int(ceil(land * 0.05)) + 1)
	g.check()
	check(g.reached == 3 and banners.size() == 3 and sh.order_unlocked(locked[3]) and sh.order_unlocked(locked[4]), "5%%: the dew collector, the water purifier and the weather station (%d banners)" % banners.size())
	check(ended[0] == 0 and not we.rain_back, "no ending yet")
	var lines: Array = g.summary_lines()
	check(lines.size() == G.GOALS.size() and lines[2].begins_with("[x]") and lines[3].begins_with("[ ]"), "the map lists them: " + " | ".join(lines))
	_green_squares(w, 10)
	g.check()
	check(g.reached == 3, "milestones stay reached when the green fades")
	# New seeds.
	var ok := true
	for crop in F.CROPS:
		ok = ok and I.ITEMS.has(F.seed_of(crop))
		for y in F.CROPS[crop].yield:
			ok = ok and I.ITEMS.has(y) and M.GOODS.has(y)
	check(ok, "every crop has a seed item and its harvest sells at the market")
	check(F.CROPS.olive.kind == "tree" and F.CROPS.prickly_pear.get("hardy", false) and S.CONSUMABLES.has("olives") and S.CONSUMABLES.has("prickly_pear"), "olive trees (fruit tree) and prickly pears (hardy), both good to eat")
	fa.plants = {Vector2i(30, 30): {"crop": "olive", "grow": 7.0, "hp": 1.0, "dead": false, "fruited": true}}
	check(fa.shaded(Vector2i(31, 30)), "a grown olive tree shades the plants next to it")
	fa.redraw()
	fa.plants = {}
	# The dew collector.
	w.cells = {}
	var ds := {"kind": "obj", "cx": 6, "cz": -6, "dir": 0}
	var ev: Dictionary = b.evaluate("dew_collector", ds)
	check(ev.ok, "a dew collector can be built in the base (%s)" % ev.get("reason", ""))
	var dk: String = b.place("dew_collector", ds, ev.y)
	var dp: Vector3 = b.pieces[dk].node.global_position
	check(we.prompt(dk).begins_with("Dew collector") and main._prompt_for("weather:" + dk) == we.prompt(dk), "its prompt: " + we.prompt(dk).replace("\n", " / "))
	var n: int = we.dew()
	var dc: Vector2i = W.cell_of(dp.x, dp.z)
	check(n >= 9 and is_equal_approx(w.cell_info(dc).wet, WE.DEW_L), "every morning it waters %d squares round it (%.1f L)" % [n, w.cell_info(dc).wet])
	check(w.cell_info(W.cell_of(dp.x + 14.0, dp.z)).wet == 0.0, "but not further out")
	b.remove(dk)
	# The weather station.
	w.cells = {}
	check(we.chance() == 0.0, "no rain without a station")
	var ws := {"kind": "obj", "cx": -6, "cz": 6, "dir": 0}
	ev = b.evaluate("weather_station", ws)
	check(ev.ok, "a weather station can be built (%s)" % ev.get("reason", ""))
	var wk: String = b.place("weather_station", ws, ev.y)
	var wp: Vector3 = b.pieces[wk].node.global_position
	check(is_equal_approx(we.chance(), WE.SHOWER_CHANCE), "with one, a %d%% chance of rain each morning" % int(we.chance() * 100))
	var wet_days := []
	var dry_days := []
	for d in range(1, 41):
		if we.rains_on(d):
			wet_days.append(d)
		else:
			dry_days.append(d)
	check(wet_days.size() > 15 and wet_days.size() < 35 and wet_days.all(func(d): return we.rains_on(d)), "it rains on %d of 40 mornings, the same ones every time" % wet_days.size())
	var far: Vector2i = W.cell_of(wp.x + 30.0, wp.z)
	var out: Vector2i = W.cell_of(wp.x + 50.0, wp.z)
	var sq: int = we.rain(wet_days[0])
	check(sq > 250 and w.is_soil(far) and is_equal_approx(w.cell_info(far).wet, WE.RAIN_L), "a shower waters %d squares and turns sand 30 m away to soil" % sq)
	check(w.cell_info(out).wet == 0.0, "but not 50 m away")
	check(we.prompt(wk).contains("60% chance"), "station prompt: " + we.prompt(wk).replace("\n", " / "))
	var dn = main.day_night
	var day0: int = dn.day
	var hour0: float = dn.hour
	dn.day = we.rain_day
	dn.hour = 8.0
	main.player.global_position = wp + Vector3(5, 0, 0)
	we._process(0.1)
	check(we.is_raining() and we.raining_here() and we._rain.emitting, "it rains in the morning by the station")
	main.player.global_position = wp + Vector3(120, 0, 0)
	check(not we.raining_here(), "but not far from it")
	dn.hour = 11.0
	check(not we.is_raining(), "and the rain stops at %d:00" % int(WE.RAIN_END))
	w.cells = {}
	w.on_morning()
	we.on_morning(dry_days[0])
	check(not w.cells.has(far), "a dry morning brings no rain")
	we.on_morning(wet_days[1])
	check(w.is_soil(far) and we.rain_day == wet_days[1], "a rainy morning does (day %d)" % wet_days[1])
	var sd: Dictionary = we.save_data()
	we.load_data({})
	check(we.rain_day == -1, "(reset)")
	we.load_data(JSON.parse_string(JSON.stringify(sd)))
	check(we.rain_day == wet_days[1], "the last rain is saved")
	we.load_data({"rain_day": "x", "rain_wide": 3})
	check(we.rain_day == -1 and not we.rain_wide, "a broken weather save falls back")
	b.remove(wk)
	# The ending.
	_green_squares(w, int(ceil(land * 0.1)) + 1)
	banners.clear()
	g.check()
	check(g.is_over() and ended[0] == 1 and we.rain_back and banners.size() == 1, "10%% green: the rain returns (%s)" % str(banners))
	check(main.ending_ui.is_open() and main.get_tree().paused, "the ending screen opens")
	check(we.rain_day == dn.day and we.rain_wide, "and the first rain falls over the whole desert")
	main.ending_ui.close()
	check(not main.ending_ui.is_open() and not main.get_tree().paused, "Keep playing goes on")
	check(we.chance() >= WE.RAIN_BACK_CHANCE and lv.next_goal < 0.0 and not lv.hud_text().contains("/"), "rain comes without a station now, and the HUD has no next goal")
	var c0: Vector2i = w.cells.keys()[0]
	w.cells[c0].wet = 0.0
	we.rain(dn.day)
	check(is_equal_approx(w.cell_info(c0).wet, WE.RAIN_L), "rain falls on every green square on the map")
	# Saving.
	var gsd: Dictionary = g.save_data()
	w.cells = {}
	g.load_data({})
	check(g.reached == 0 and not we.rain_back and sh.goal_level == 0, "(reset)")
	_green_squares(w, int(ceil(land * 0.1)) + 1)
	g.load_data(JSON.parse_string(JSON.stringify(gsd)))
	check(g.reached == G.GOALS.size() and we.rain_back and ended[0] == 1 and not main.ending_ui.is_open(), "goals are saved, and loading doesn't show the ending again")
	w.cells = {}
	g.load_data(gsd)
	check(g.reached == G.GOALS.size(), "reached milestones load even with the green gone")
	_green_squares(w, int(ceil(land * 0.025)) + 1)
	banners.clear()
	g.load_data({})
	check(g.reached == 2 and banners.is_empty(), "an older save gets the milestones its land reaches, quietly")
	g.load_data({"reached": "lots"})
	check(g.reached == 2, "a broken save falls back to what the land reaches")
	var data: Dictionary = main.collect_save_data()
	check(data.has("goals") and data.has("weather"), "the game saves goals and weather")
	main.map_ui.toggle()
	check(main.map_ui.is_open(), "the map opens with the goals panel")
	main.map_ui.toggle()
	# Peaceful mode.
	check(game.DIFFICULTIES.has("peaceful"), "a peaceful difficulty")
	game.difficulty = "peaceful"
	check(game.is_peaceful(), "peaceful mode is on")
	var wv = main.waves
	var mu = main.mutants
	var oa = main.oases
	wv.peaceful = true
	mu.peaceful = true
	oa.peaceful = true
	mu.clear()
	check(mu.top_up(dn.day) == 0 and mu.alive().is_empty(), "no mutants roam the desert")
	var wave0: int = wv.wave
	var summaries: Array = []
	wv.wave_ended.connect(func(s): summaries.append(s))
	wv.on_dusk(dn.day)
	wv.start_wave()
	check(not wv.active and wv.wave == wave0 + 1 and mu.alive().is_empty(), "nightfall brings no wave")
	var cash0: int = sh.cash
	wv.on_dawn(dn.day + 1)
	check(summaries.size() == 1 and summaries[0].get("quiet", false) and int(summaries[0].cash) > 0 and sh.cash > cash0, "a quiet night still pays at dawn ($%d)" % (sh.cash - cash0))
	check(load("res://scripts/waves.gd").summary_lines(summaries[0])[0].begins_with("Dawn: a quiet night"), "the summary says so")
	check(not wv.call_horde(Vector3.ZERO) and main.horde_prompt().contains("peaceful"), "the horde button does nothing: " + main.horde_prompt())
	var ni := -1
	for i in oa.count():
		if oa.list[i].has_nest:
			ni = i
	oa.load_data({})
	check(oa.wake_guards(0) == 0 and mu.alive().is_empty(), "no oasis guards come out")
	if ni >= 0:
		var gg: int = oa.list[ni].guards
		oa.tick(100.0)
		check(oa.list[ni].guards == gg, "nests don't breed")
	main.inventory.add("wood", 6)
	main.inventory.add("cloth", 2)
	check(oa.claim_problem(0) == "", "an oasis can be claimed without fighting: '%s'" % oa.claim_problem(0))
	wv.wave_ended.disconnect(wv.wave_ended.get_connections().back().callable)
	game.difficulty = "normal"
	wv.peaceful = false
	mu.peaceful = false
	oa.peaceful = false
	oa.load_data({})
	main.inventory.load_data({})
	dn.day = day0
	dn.hour = hour0
	g.message.disconnect(g.message.get_connections().back().callable)
	g.ended.disconnect(g.ended.get_connections().back().callable)
	w.load_data({})
	g.load_data({})
	we.load_data({})
	b.load_data([])


## v2.0: throwables (stones, molotovs, pipe bombs) and bags as physics props.
var throw := {}

func _test_throwables() -> void:
	var th = main.throwables
	var inv = main.inventory
	var Items = load("res://scripts/items.gd")
	var Throwables = load("res://scripts/throwables.gd")
	main.mutants.clear()
	main.building.load_data([])
	main.terrain.load_data({})
	check(Throwables.is_throwable("stone") and Throwables.is_throwable("molotov") and Throwables.is_throwable("pipe_bomb") and not Throwables.is_throwable("wood"), "stones, molotovs and pipe bombs can be thrown, wood can't")
	check(Items.RECIPES.has("molotov") and Items.RECIPES.has("pipe_bomb") and Items.recipe_tier("pipe_bomb") == 2, "molotovs are made at the workbench, pipe bombs at tier 2")
	check(main.melee.TOOLS.has("molotov") and main.melee._models.has("pipe_bomb"), "the hands hold a throwable")
	# Drawing back: a click lobs it, holding throws hard.
	th.charge = -1.0
	check(is_equal_approx(th.power(), th.MIN_POWER), "a quick click throws at %.0f%% power" % (th.power() * 100.0))
	th.charge = th.CHARGE_TIME * 2.0
	check(is_equal_approx(th.power(), 1.0), "held long enough, full power")
	inv.load_data({})
	inv.add_all({"stone": 3})
	inv.selected = 0
	check(main.holding_throwable() and th.held_prompt("stone").contains("Throw:"), "the prompt shows the draw: " + th.held_prompt("stone").replace("\n", " / "))
	th.charge = -1.0
	check(th.held_prompt("stone").contains("[LMB] Throw"), "and how to throw: " + th.held_prompt("stone").replace("\n", " / "))
	var body = th.throw_held("stone", 1.0)
	check(body is RigidBody3D and inv.count_of("stone") == 2 and th.flying.size() == 1, "throwing takes one from your hands and sends it flying")
	check(body.linear_velocity.length() > 15.0 and body.linear_velocity.normalized().dot(-main.player.camera.global_transform.basis.z) > 0.9, "where you look, fast (%.1f m/s)" % body.linear_velocity.length())
	check(body.is_in_group("loose_props"), "a blast can throw it about")
	inv.load_data({})
	check(th.throw_held("stone", 1.0) == null and th.flying.size() == 1, "nothing to throw with empty hands")
	# A landed stone lies on the ground to pick up again, and piles up.
	var bags_before: int = main.loot.drops.size()
	var spot := Vector3(-40, main.terrain.surface_height(-40, 30), 30)
	th.flying[0].node.global_position = spot + Vector3(0, 0.09, 0)
	th.land_stone(th.flying[0])
	check(th.flying.is_empty() and main.loot.drops.size() == bags_before + 1, "a stone that stops becomes a stone on the ground")
	var sid: String = main.loot.drops.keys().back()
	check(main.loot.drops[sid].items == {"stone": 1} and main.loot.prompt(sid) == "[E] Pick up 1 stone", "picked up like a bag: " + main.loot.prompt(sid))
	th.throw("stone", spot + Vector3(0.4, 1.0, 0), Vector3.ZERO)
	th.land_stones()
	check(main.loot.drops.size() == bags_before + 1 and main.loot.drops[sid].items.get("stone", 0) == 2, "a second stone lands on the pile (%s)" % str(main.loot.drops[sid].items))
	main.interact(sid)
	check(inv.count_of("stone") == 2 and not main.loot.drops.has(sid), "E picks the stones up again")
	# Saving with a stone in the air: it lands, nothing is lost.
	th.throw("stone", spot + Vector3(0, 3.0, 0), Vector3(0, 5, 0))
	var data: Dictionary = main.collect_save_data()
	check(th.flying.is_empty() and data.loot.drops.any(func(b): return b.items.has("stone")), "saving lands stones still in the air")
	th.ignite(spot)
	th.throw("pipe_bomb", spot + Vector3(0, 3.0, 0), Vector3.ZERO)
	main.apply_save_data(JSON.parse_string(JSON.stringify(data)))
	check(th.fires.is_empty() and th.flying.is_empty(), "loading puts fires out and drops what's in the air")
	for id in main.loot.drops.keys():
		main.loot.set_drop_items(id, {})
	# Fire burns you (now and then, not every frame).
	var p = main.player
	main.survival.health = 100.0
	th.ignite(p.global_position)
	th._player_burn = 0.0
	th._burn(0.1)
	th._burn(0.1)
	var burnt: float = 100.0 - main.survival.health
	check(burnt > 0.0 and burnt <= th.FIRE_PLAYER_DAMAGE + 0.01, "standing in your own fire burns (%.0f)" % burnt)
	th.clear()
	main.survival.health = 100.0
	# Fire sets a nest alight with no fuel can, and a fuel can is still needed by hand.
	var oa = main.oases
	var saved: Dictionary = oa.save_data()
	var k := -1
	for i in oa.count():
		if oa.list[i].nest == "alive":
			k = i
	if k >= 0:
		inv.load_data({})
		check(not oa.burn_nest(k), "without a fuel can E still can't burn a nest")
		th.ignite(oa.list[k].nest_pos + Vector3(2.0, 0, 0))
		check(oa.list[k].nest == "burning", "a molotov's fire 2 m from a nest sets it alight")
		th.clear()
		oa.load_data(JSON.parse_string(JSON.stringify(saved)))
	else:
		check(false, "the world has a nest to burn")
	# Bags are physics props now: they rest on what's under them and blasts throw them.
	var b = main.building
	var slot := {"kind": "cell", "cx": 5, "cz": 5, "dir": 0, "level": 0}
	var fk: String = b.place("foundation", slot, b.evaluate("foundation", slot).y)
	var fpos: Vector3 = b.pieces[fk].node.global_position
	var bag: String = main.loot.spawn_drop({"wood": 2}, Vector3(fpos.x, main.terrain.surface_height(fpos.x, fpos.z), fpos.z))
	var bn = main.loot.drops[bag].node
	check(bn is RigidBody3D and bn.is_in_group("loose_props"), "a dropped bag is a physics prop")
	var top: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(fpos + Vector3(0, 3, 0), fpos - Vector3(0, 2, 0), 1))
	check(not top.is_empty() and bn.global_position.y > top.position.y - 0.05, "a bag spilled on a foundation sits on top of it, not inside (%.2f / %.2f)" % [bn.global_position.y, top.get("position", Vector3.ZERO).y])
	main.loot.set_drop_items(bag, {})
	b.load_data([])
	var tossed: String = main.loot.toss_drop({"cloth": 1}, Vector3(-40, 5, 40), Vector3(2, 1, 0))
	check(main.loot.drops[tossed].node.linear_velocity.x > 1.0, "a bag dropped with G is tossed forward")
	main.loot.set_drop_items(tossed, {})


## Starts the moving throws: a stone at a walker, a molotov among two more,
## a pipe bomb next to one, with a bag lying beside it.
func _start_throws() -> void:
	var th = main.throwables
	var ms = main.mutants
	ms.clear()
	var t = main.terrain
	main.player.position = Vector3(-30, t.surface_height(-30, -55), -55)
	main.player.velocity = Vector3.ZERO
	main.survival.health = 100.0
	main.survival.stop_bleeding()
	var c := Vector3(-30, 0, -30)
	var g := func(v: Vector3) -> Vector3: return Vector3(v.x, t.surface_height(v.x, v.z), v.z)
	throw.stone_w = ms.spawn("walker", c + Vector3(12, 0, 0))
	throw.stone_w.set_physics_process(false)
	var sw: Vector3 = throw.stone_w.global_position
	throw.stone = th.throw("stone", sw + Vector3(0, 1.3, -4.0), Vector3(0, 0, 18))
	# A row of walkers, each hit by the same full-speed throw: continuous
	# collision slows a stone a frame before it reports the touch, which used
	# to make about one throw in fourteen do no harm.
	throw.row = []
	for i in 16:
		var rw = ms.spawn("walker", Vector3(-75 + i * 5.0, 0, -8))
		rw.set_physics_process(false)
		throw.row.append(rw)
		th.throw("stone", rw.global_position + Vector3(0, 1.3, -4.0), Vector3(0, 0, 18))
	# v2.9.1: a stone whose touch is never reported (as continuous collision
	# sometimes does) still hurts, as the stone sweeps ahead of itself.
	throw.quiet_w = ms.spawn("walker", Vector3(-75, 0, 4))
	throw.quiet_w.set_physics_process(false)
	var qs: RigidBody3D = th.throw("stone", throw.quiet_w.global_position + Vector3(0, 1.3, -4.0), Vector3(0, 0, 18))
	for cn in qs.body_entered.get_connections():
		qs.body_entered.disconnect(cn.callable)
	throw.fire_in = ms.spawn("walker", c + Vector3(0.8, 0, 0))
	throw.fire_out = ms.spawn("walker", c + Vector3(6, 0, 0))
	for w in [throw.fire_in, throw.fire_out]:
		w.set_physics_process(false)
	th.throw("molotov", g.call(c) + Vector3(0, 2.0, 0), Vector3(0, -6, 0))
	var bc := c + Vector3(-12, 0, 0)
	throw.bomb_w = ms.spawn("walker", bc + Vector3(2.5, 0, 0))
	throw.bomb_w.set_physics_process(false)
	throw.bomb = th.throw("pipe_bomb", g.call(bc) + Vector3(0, 1.5, 0), Vector3(0, -3, 0))
	# The throw gives the bomb a random spin; one drop in a few dozen rolled it
	# 3-4 m off and the blast check below failed. This check is about the blast.
	throw.bomb.angular_velocity = Vector3.ZERO
	throw.bomb_top = 0.0
	throw.bag = main.loot.spawn_drop({"wood": 1}, g.call(bc + Vector3(0, 0, 2.0)))
	throw.bag_from = main.loot.drops[throw.bag].node.global_position


func _check_throws() -> void:
	var th = main.throwables
	var sw = throw.stone_w
	check(sw.health < 100.0, "a thrown stone hits a walker (%.0f health left)" % sw.health)
	var missed: Array = throw.row.filter(func(w): return w.health >= 100.0)
	check(missed.is_empty(), "every one of %d full-speed stones hurts the walker it hits (%d did no harm)" % [throw.row.size(), missed.size()])
	check(throw.quiet_w.health < 100.0, "a stone hurts a walker even when its touch isn't reported (%.0f left)" % throw.quiet_w.health)
	check(not th.flying.any(func(r): return r.node == throw.stone) and main.loot.drops.values().any(func(d): return d.items.has("stone")), "and then lies on the sand as a stone")
	var rolling: Array = th.flying.filter(func(r): return r.item == "stone")
	check(rolling.is_empty(), "all 18 thrown stones have tumbled to a stop within 3 s, none still skipping over the sand (%d moving)" % rolling.size())
	check(throw.fire_in.health < 40.0, "a molotov's fire burns a walker standing in it (%.0f left)" % throw.fire_in.health)
	check(is_equal_approx(throw.fire_out.health, 100.0), "but not one 6 m away")
	check(th.fires.size() == 1, "the fire is still burning after 3 s")
	check(not is_instance_valid(throw.bomb) or throw.bomb.is_queued_for_deletion(), "the pipe bomb went off after its fuse")
	check(throw.bomb_w.health < 30.0 or throw.bomb_w.is_dead(), "and its blast hurt the walker 2.5 m away (%.0f left)" % throw.bomb_w.health)
	var moved: float = main.loot.drops[throw.bag].node.global_position.distance_to(throw.bag_from) if main.loot.drops.has(throw.bag) else 0.0
	check(moved > 0.5, "the blast threw the bag lying beside it (%.1f m)" % moved)
	check(is_equal_approx(main.survival.health, 100.0), "you were far enough away (health %.0f)" % main.survival.health)
	th.clear()
	main.mutants.clear()
	for id in main.loot.drops.keys():
		main.loot.set_drop_items(id, {})


## v2.1: warmth and cold nights, bleeding wounds, cooking, food going bad, heavy loads.
func _test_survival_depth() -> void:
	var Survival = load("res://scripts/survival.gd")
	var Camp = load("res://scripts/camp.gd")
	# Warmth.
	var a = Survival.new()
	var b = Survival.new()
	a.tick(60.0, 23.0, false, false)
	b.shelter = 1.0
	b.tick(60.0, 23.0, false, false)
	check(a.warmth < 70.0 and is_equal_approx(b.warmth, 100.0), "a cold night chills you in the open (%.0f), not indoors (%.0f)" % [a.warmth, b.warmth])
	check(Survival.is_cold_hour(2.0) and Survival.is_cold_hour(21.5) and not Survival.is_cold_hour(13.0) and not Survival.is_cold_hour(20.5), "the cold hours are 21:00 to 05:00")
	var c = Survival.new()
	c.shelter = 0.4
	c.tick(60.0, 23.0, false, false)
	check(c.warmth > a.warmth and c.warmth < 100.0, "a roof alone keeps some of the cold off (%.0f)" % c.warmth)
	a.near_fire = true
	var before: float = a.warmth
	a.tick(5.0, 23.0, false, false)
	check(a.warmth > before + 25.0, "a fire warms you up fast (%.0f to %.0f)" % [before, a.warmth])
	a.near_fire = false
	a.warmth = 50.0
	a.tick(10.0, 10.0, false, true)
	check(a.warmth > 60.0, "the day warms you back up (%.0f)" % a.warmth)
	# Cold: hungrier, no healing; no warmth at all hurts.
	var warm = Survival.new()
	var cold = Survival.new()
	warm.health = 50.0
	cold.health = 50.0
	cold.warmth = 20.0
	cold.tick(4.0, 13.0, false, true)
	warm.tick(4.0, 13.0, false, true)
	check(cold.is_cold() and not warm.is_cold(), "below %d warmth you are cold" % int(Survival.COLD_AT))
	check(100.0 - cold.food > (100.0 - warm.food) * 1.4, "being cold makes you hungrier")
	check(is_equal_approx(cold.health, 50.0) and warm.health > 50.0, "and you don't heal while cold (%.1f vs %.1f)" % [cold.health, warm.health])
	cold.warmth = 0.0
	cold.tick(4.0, 2.0, false, false)
	check(cold.health < 49.0 and cold.cause == "The cold got you.", "freezing hurts (%.1f)" % cold.health)
	check(cold.status_text().contains("Freezing"), "and the HUD says so: " + cold.status_text())
	c.warmth = 20.0
	check(c.status_text().contains("Cold"), "cold: " + c.status_text())
	# Bleeding.
	var w = Survival.new()
	var warned := []
	w.warning.connect(func(t): warned.append(t))
	check(not w.wound(12.0) and not w.bleeding(), "one claw doesn't open a wound yet")
	check(w.wound(12.0) and w.bleeding() and warned.any(func(t): return t.contains("bleeding")), "a second one does, with a warning")
	w.health = 80.0
	w.tick(10.0, 10.0, false, true)
	check(w.health < 80.0 - Survival.BLEED * 9.0, "a wound bleeds (%.1f)" % w.health)
	check(w.status_text().contains("Bleeding"), "the HUD says: " + w.status_text())
	for i in 10:
		w.wound(20.0)
	check(w.wounds.size() == Survival.WOUND_MAX, "at most %d wounds" % Survival.WOUND_MAX)
	w.consume("bandage")
	check(not w.bleeding(), "a bandage stops the bleeding")
	w.wound(25.0)
	w.health = 100.0
	w.tick(Survival.WOUND_TIME + 1.0, 10.0, false, true)
	check(not w.bleeding() and w.health > 50.0, "a wound closes on its own in time (%.0f health)" % w.health)
	w.wound(25.0)
	w.damage(500.0)
	w.respawn()
	check(not w.bleeding() and w.warmth >= 60.0, "respawning clears wounds and warms you")
	# Rotten food: a desperate meal.
	w.health = 5.0
	w.food = 10.0
	w.consume("rotten_food")
	check(w.food > 15.0 and w.health >= 1.0 and w.health < 5.0, "rotten food fills you a little and makes you sick")
	check(Survival.can_consume("flatbread") and Survival.can_consume("stew"), "flatbread and stew can be eaten")
	a.free(); b.free(); c.free(); warm.free(); cold.free(); w.free()
	# Claws open wounds, a brute's fist and acid don't.
	var sv = main.survival
	sv.health = 100.0
	sv.stop_bleeding()
	var near: Vector3 = main.player.global_position + Vector3(1, 0, 0)
	main._on_player_hit(30.0, near, "brute")
	main._on_player_hit(14.0, near, "spitter")
	check(not sv.bleeding(), "a brute's fist and acid don't make you bleed")
	sv.health = 100.0
	main._on_player_hit(12.0, near, "walker")
	main._on_player_hit(12.0, near, "walker")
	check(sv.bleeding(), "two walker claws do")
	sv.stop_bleeding()
	sv.health = 100.0
	# Saving.
	sv.warmth = 33.0
	sv.wound(25.0)
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	sv.warmth = 100.0
	sv.stop_bleeding()
	main.apply_save_data(data)
	check(is_equal_approx(sv.warmth, 33.0) and sv.wounds.size() == 1, "warmth and wounds are saved")
	data.survival.erase("warmth")
	data.survival.erase("wounds")
	main.apply_save_data(data)
	check(is_equal_approx(sv.warmth, 100.0) and not sv.bleeding(), "older saves load warm and unhurt")
	data.survival["warmth"] = "toasty"
	data.survival["wounds"] = [5.0, "x", -3, 9999.0, 1.0, 2.0]
	main.apply_save_data(data)
	check(is_equal_approx(sv.warmth, 100.0) and sv.wounds.size() == Survival.WOUND_MAX and sv.wounds[1] <= Survival.WOUND_TIME, "broken values fall back (%s)" % str(sv.wounds))
	sv.stop_bleeding()
	sv.health = 100.0
	sv.warmth = 100.0
	# Cooking at a fire pit.
	var cp = main.camp
	var bd = main.building
	var inv = main.inventory
	bd.load_data([])
	inv.load_data({})
	var fs := {"kind": "obj", "cx": -3, "cz": 6, "dir": 0, "level": 0}
	var pk: String = bd.place("fire_pit", fs, bd.evaluate("fire_pit", fs).y)
	var rec: Dictionary = bd.pieces[pk]
	inv.add_all({"raw_meat": 3, "millet": 5, "water": 2, "melon": 1})
	check(main._prompt_for("fire:" + pk).contains("Light the fire to cook"), "a cold fire can't cook")
	rec.burn = 200.0
	var pr: String = main._prompt_for("fire:" + pk)
	check(pr.contains("[E] Cook 3 raw meat, 4 flatbread"), "the fire pit offers what you can cook: " + pr.replace("\n", " / "))
	main.interact("fire:" + pk)
	check(inv.count_of("raw_meat") == 0 and inv.count_of("cooked_meat") == 3 and inv.count_of("flatbread") == 4, "E cooks the meat and bakes flatbread")
	check(inv.count_of("millet") == 1 and inv.count_of("water") == 0, "using 4 millet and 2 water")
	check(is_equal_approx(rec.burn, 200.0 - 5 * Camp.COOK_EACH), "each batch burns the fire down (%.0f)" % rec.burn)
	pr = main._prompt_for("fire:" + pk)
	check(pr.contains("[E] Cook 2 stew"), "cooked meat and a melon make stew: " + pr.replace("\n", " / "))
	main.interact("fire:" + pk)
	check(inv.count_of("stew") == 2 and inv.count_of("cooked_meat") == 2 and inv.count_of("melon") == 0, "two bowls of stew")
	check(cp.cook_prompt(rec) == "", "nothing left to cook")
	inv.load_data({})
	inv.add("raw_meat", 7)
	check(cp.cook_plan() == [[0, Camp.COOK_MAX]], "at most %d at a time" % Camp.COOK_MAX)
	# Warm by the fire.
	var fpos: Vector3 = rec.node.global_position
	check(cp.fire_near(fpos + Vector3(2, 0, 0)), "a burning fire warms you 2 m away")
	check(not cp.fire_near(fpos + Vector3(8, 0, 0)), "but not 8 m away")
	rec.burn = 0.0
	check(not cp.fire_near(fpos + Vector3(2, 0, 0)), "nor once it is out")
	# Food going bad.
	var Inv = load("res://scripts/inventory.gd")
	var i1 = Inv.new(60)
	var i2 = Inv.new(60)
	for x in [i1, i2]:
		x.add_all({"raw_meat": 40, "canned_food": 10, "dates": 10, "flatbread": 10})
	var n1: int = cp.spoil(i1, 1.0, "test", 4)
	var n2: int = cp.spoil(i2, 1.0, "test", 4)
	check(n1 > 8 and n1 < 32 and i1.count_of("raw_meat") == 40 - n1, "raw meat rots overnight (%d of 40)" % n1)
	check(i1.count_of("rotten_food") == n1, "into rotten food")
	check(i1.count_of("canned_food") == 10 and i1.count_of("dates") == 10 and i1.count_of("flatbread") == 10, "canned food, dates and flatbread keep")
	check(n1 == n2, "the same world and day rot the same food (%d, %d)" % [n1, n2])
	var pockets := 0
	var chests := 0
	for d in 20:
		var p = Inv.new(60)
		p.add("raw_meat", 40)
		pockets += cp.spoil(p, 1.0, "p", d)
		var q = Inv.new(60)
		q.add("raw_meat", 40)
		chests += cp.spoil(q, Camp.CHEST_KEEP, "q", d)
	check(chests < pockets * 0.7, "food keeps longer in a chest (%d vs %d rotted)" % [chests, pockets])
	inv.load_data({})
	inv.add("raw_meat", 10)
	var cs := {"kind": "obj", "cx": 2, "cz": 7, "dir": 0, "level": 0}
	var ck: String = bd.place("chest", cs, bd.evaluate("chest", cs).y)
	bd.storage_of(ck).add("raw_meat", 10)
	var rotted: int = cp.on_morning(main.day_night.day + 1)
	check(rotted > 0 and inv.count_of("raw_meat") + bd.storage_of(ck).count_of("raw_meat") == 20 - rotted, "each morning food rots in your pockets and chests (%d)" % rotted)
	# Heavy loads.
	check(Camp.load_factor(10.0, 50.0) == 1.0 and Camp.load_factor(25.0, 50.0) == 1.0, "a light load is no trouble")
	check(is_equal_approx(Camp.load_factor(50.0, 50.0), Camp.LOAD_FULL) and Camp.load_factor(60.0, 50.0) == Camp.LOAD_OVER, "a full bag makes work and climbing harder, too heavy even more")
	inv.load_data({})
	check(is_equal_approx(main.player.load_mult, 1.0), "empty pockets: climbing at full speed")
	inv.add("log", 10)
	inv.add("stone", 20)
	check(main.player.load_mult > 1.2 and cp.load_mult() == main.player.load_mult, "a heavy load slows climbing (x%.2f, %.0f kg)" % [main.player.load_mult, inv.weight()])
	inv.load_data({})
	bd.load_data([])


## v2.7: machines and furnaces put what they make into a chest next to them.
func _test_chest_feed() -> void:
	var ChestFeed = load("res://scripts/chest_feed.gd")
	var Furnace = load("res://scripts/furnace.gd")
	var b = main.building
	var inv = main.inventory
	b.load_data([])
	inv.load_data({})
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var gs := {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0}
	var gk: String = b.place("generator", gs, b.evaluate("generator", gs).y)
	b.pieces[gk].fuel = 3.0
	var ss := {"kind": "obj", "cx": -8, "cz": 9, "dir": 0, "level": 0}
	var sk: String = b.place("sawmill", ss, b.evaluate("sawmill", ss).y)
	var saw: Dictionary = b.pieces[sk]
	check(ChestFeed.chest_for(b, saw) == "" and not main._prompt_for("machine:" + sk).contains("chest"), "a sawmill with no chest by it keeps its wood")
	# A chest two squares away is too far.
	var far := {"kind": "obj", "cx": -8, "cz": 11, "dir": 0, "level": 0}
	var fark: String = b.place("chest", far, b.evaluate("chest", far).y)
	check(ChestFeed.chest_for(b, saw) == "", "a chest two squares away doesn't count")
	# One on the corner next to it does.
	var cs := {"kind": "obj", "cx": -7, "cz": 10, "dir": 0, "level": 0}
	var ck: String = b.place("chest", cs, b.evaluate("chest", cs).y)
	check(ChestFeed.chest_for(b, saw) == ck, "a chest on the corner square next to it does")
	saw.input = 2
	for i in 25:
		main.power.tick(0.25)
	var store = b.storage_of(ck)
	check(saw.output == 0 and store.count_of("wood") == 5 and b.storage_of(fark).count_of("wood") == 0, "the sawmill's wood goes into that chest (%d in the chest, %d in the mill)" % [store.count_of("wood"), saw.output])
	check(main._prompt_for("machine:" + sk).contains("feeding the chest next to it"), "its prompt says so: " + main._prompt_for("machine:" + sk).replace("\n", " / "))
	check(saw.input == 1, "it never takes from the chest (%d logs in)" % saw.input)
	store.add("log", 10)
	for i in 30:
		main.power.tick(0.25)
	check(store.count_of("log") == 10 and saw.input == 0 and store.count_of("wood") == 10, "logs kept in the chest stay there (%d)" % store.count_of("log"))
	# A full chest: the goods wait in the machine, and nothing is lost.
	store.load_data({})
	for i in store.slots.size():
		store.slots[i] = {"item": "sand", "count": 99}
	saw.input = 3
	for i in 80:
		main.power.tick(0.25)
	check(saw.output == 15 and store.count_of("wood") == 0, "with the chest full the wood waits in the sawmill (%d)" % saw.output)
	store.slots[0] = {}
	main.power.tick(0.25)
	check(saw.output == 0 and store.count_of("wood") == 15, "and goes in as soon as there's room")
	# The machine keeps going past its own tray: 60 is its limit, the chest takes more.
	store.load_data({})
	saw.input = 14
	for i in 14 * 24 + 4:
		main.power.tick(0.25)
	check(store.count_of("wood") == 70 and saw.output == 0, "a fed sawmill works past its own %d (%d wood in the chest)" % [b.MACHINE_OUT_MAX, store.count_of("wood")])
	# A furnace next to a chest.
	var fs := {"kind": "obj", "cx": -6, "cz": 9, "dir": 0, "level": 0}
	var fk: String = b.place("furnace", fs, b.evaluate("furnace", fs).y)
	var f: Dictionary = b.pieces[fk]
	check(ChestFeed.chest_for(b, f) == ck, "a furnace next to the chest finds it")
	store.load_data({})
	f.heat = 100.0
	f.smelt = "clay"
	f.load = 4
	for i in 25:
		main.furnace.tick(0.25)
	check(store.count_of("brick") == 2 and f.made.is_empty(), "the furnace's bricks go into the chest (%d, %s)" % [store.count_of("brick"), str(f.made)])
	check(Furnace.prompt(f, "", b).contains("feeding the chest next to it") and main._prompt_for("furnace:" + fk).contains("feeding the chest"), "its prompt says so too")
	b.remove(ck)
	check(ChestFeed.chest_for(b, saw) == "" and ChestFeed.feed(b, saw).is_empty(), "with the chest gone, nothing is fed")
	b.load_data([])
	inv.load_data({})
	main.day_night.restore(day, 10.0)


## v2.8: the water purifier filters main-well water (or a can's) into bottles.
func _test_purifier() -> void:
	var Purifier = load("res://scripts/purifier.gd")
	var b = main.building
	var inv = main.inventory
	var w = main.water
	var sh = main.shop
	b.load_data([])
	inv.load_data({})
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	var old_store: float = w.store
	var old_can: float = w.can
	w.store = w.capacity
	# Bought by drone with the dew collector, and in the test box.
	var oi := -1
	for i in sh.DRONE.size():
		if sh.DRONE[i].items.has("kit_purifier"):
			oi = i
	check(oi >= 0 and int(sh.DRONE[oi].get("goal", 0)) == 2, "the water purifier is a drone order unlocked at 2.5% green")
	check(main.test_items().has("kit_purifier") and b.PIECES.purifier.cost.has("kit_purifier"), "its crate builds it and is in the test box")
	var ps := {"kind": "obj", "cx": 3, "cz": -2, "dir": 0, "level": 0}
	var ev: Dictionary = b.evaluate("purifier", ps)
	check(ev.ok, "a purifier can stand by the main well (%s)" % ev.get("reason", ""))
	var pk: String = b.place("purifier", ps, ev.y)
	var pur: Dictionary = b.pieces[pk]
	check(Purifier.near_well(pur), "it is close enough to draw from the main well")
	# Without power it still fills its tank from the well, but makes nothing.
	var before: float = w.store
	main.power.tick(0.25)
	check(pur.input == b.MACHINE_IN_MAX and is_equal_approx(w.store, before - b.MACHINE_IN_MAX) and pur.output == 0, "with no power it fills its %d L tank from the well (%d L, the well %d L)" % [b.MACHINE_IN_MAX, pur.input, int(w.store)])
	check(main._prompt_for("machine:" + pk).contains("no power") and main._prompt_for("machine:" + pk).contains("drawing from the main well"), "its prompt says so: " + main._prompt_for("machine:" + pk).replace("\n", " / "))
	check(w.drawn_today() >= b.MACHINE_IN_MAX - 0.01, "what it draws counts as water taken from the well today")
	# With power: 2 L a bottle every 12 s, the tank topped up as it goes.
	var gs := {"kind": "obj", "cx": 5, "cz": -1, "dir": 0, "level": 0}
	var gk: String = b.place("generator", gs, b.evaluate("generator", gs).y)
	b.pieces[gk].fuel = 3.0
	b.connect_cable(gk, pk)
	before = w.store
	for i in 4 * 36 + 1:
		main.power.tick(0.25)
	check(pur.output == 3 and pur.input == b.MACHINE_IN_MAX, "powered, it makes a bottle every 12 s (%d in 36 s) and keeps its tank full (%d L)" % [pur.output, pur.input])
	check(is_equal_approx(w.store, before - 6.0), "the 6 L those took came out of the main well (%.1f L less)" % (before - w.store))
	check(main._prompt_for("machine:" + pk).contains("running") and main._prompt_for("machine:" + pk).contains("[E] Take the water bottles"), "running, bottles to take: " + main._prompt_for("machine:" + pk).replace("\n", " / "))
	var got: Array = main.use_machine(pk)
	check(got[1] == 3 and inv.count_of("water") == 3 and pur.output == 0, "E takes the bottles (%s)" % str(got))
	# A dry well: the tank runs down and nothing more comes.
	w.store = 0.0
	pur.input = 3
	for i in 4 * 30:
		main.power.tick(0.25)
	check(pur.output == 1 and pur.input == 1 and w.store == 0.0, "with the well dry it uses what's left in the tank and stops (%d L, %d made)" % [pur.input, pur.output])
	check(main._prompt_for("machine:" + pk).contains("waiting for water"), "and says it's waiting for water")
	# A chest next to it takes the bottles.
	var cs := {"kind": "obj", "cx": 4, "cz": -2, "dir": 0, "level": 0}
	var ck: String = b.place("chest", cs, b.evaluate("chest", cs).y)
	main.power.tick(0.25)
	check(ck != "" and b.storage_of(ck).count_of("water") == 1 and pur.output == 0, "a chest next to it gets the bottles")
	# Saved and loaded with the game's pieces.
	pur.input = 17
	pur.output = 4
	var saved: Dictionary = b.piece_data(pk)
	b.remove(pk, false)
	b.remove(ck, false)
	var rk: String = b.restore_piece(saved)
	check(rk != "" and b.pieces[rk].type == "purifier" and b.pieces[rk].input == 17 and b.pieces[rk].output == 4, "a purifier's tank and bottles are saved")
	b.remove(rk, false)
	# Far from the well: fill it from a watering can.
	var fs := {"kind": "obj", "cx": -9, "cz": 9, "dir": 0, "level": 0}
	var fk: String = b.place("purifier", fs, b.evaluate("purifier", fs).y)
	var far: Dictionary = b.pieces[fk]
	w.store = w.capacity
	main.power.tick(0.25)
	check(not Purifier.near_well(far) and far.input == 0, "one far from the main well draws nothing")
	check(main._prompt_for("machine:" + fk).contains("within %d m of the main well" % int(Purifier.REACH)), "and its prompt says how to fill it: " + main._prompt_for("machine:" + fk).replace("\n", " / "))
	inv.add("watering_can", 1)
	w.can = 10.0
	check(main._prompt_for("machine:" + fk).contains("[E] Pour in the watering can (10 L)"), "with a full can the prompt offers to pour it in")
	got = main.use_machine(fk)
	check(got[0] == 10 and far.input == 10 and w.can < 0.01, "E pours the can into its tank (%s, can %.1f L)" % [str(got), w.can])
	far.input = 25
	w.can = 10.0
	got = main.use_machine(fk)
	check(got[0] == 5 and far.input == b.MACHINE_IN_MAX and is_equal_approx(w.can, 5.0), "only as much as the tank takes (%d L, %.1f left in the can)" % [got[0], w.can])
	b.remove(fk, false)
	# v2.8.1: by a claimed outpost's spring it fills from the spring, not the well.
	var oa = main.oases
	var was_claimed: bool = oa.list[0].claimed
	oa.list[0].claimed = true
	oa._apply_zones()
	var pond: Vector3 = oa.list[0].pos
	var post: Vector3 = oa.list[0].post_pos
	var away := Vector2(post.x - pond.x, post.z - pond.z).normalized()
	var sk := ""
	for dist in [7.0, 6.0, 8.0, 5.5]:
		for turn in [0.0, 0.5, -0.5, 1.0, -1.0]:
			if sk != "":
				break
			var d: Vector2 = away.rotated(float(turn)) * float(dist)
			var ss := {"kind": "obj", "cx": int(floor((pond.x + d.x) / b.CELL)), "cz": int(floor((pond.z + d.y) / b.CELL)), "dir": 0, "level": 0}
			var sev: Dictionary = b.evaluate("purifier", ss)
			if sev.ok:
				sk = b.place("purifier", ss, sev.y)
	check(sk != "", "a purifier can stand by an outpost's spring")
	# Bug fix (v2.8.1): nothing can be built in the pond itself.
	var mid := {"kind": "obj", "cx": int(floor(pond.x / b.CELL)), "cz": int(floor(pond.z / b.CELL)), "dir": 0, "level": 0}
	var pev: Dictionary = b.evaluate("chest", mid)
	check(not pev.ok and "pond" in str(pev.reason), "nothing can be built in an outpost's pond (%s)" % pev.reason)
	var fmid: Dictionary = {"kind": "cell", "cx": mid.cx, "cz": mid.cz, "dir": 0, "level": 0}
	check(not b.evaluate("foundation", fmid).ok, "not even a foundation")
	if sk != "":
		var sp: Dictionary = b.pieces[sk]
		check(Purifier.near_spring(sp, oa.claimed_springs()) and not Purifier.near_well(sp), "it is by the spring (%.1f m from the pond's middle)" % Vector2(sp.node.global_position.x - pond.x, sp.node.global_position.z - pond.z).length())
		w.store = 50.0
		var drawn: float = w.drawn_today()
		main.power.tick(0.25)
		check(sp.input == b.MACHINE_IN_MAX and is_equal_approx(w.store, 50.0) and is_equal_approx(w.drawn_today(), drawn), "it fills its tank from the spring, leaving the main well alone (%d L, well %.0f L)" % [sp.input, w.store])
		check(main._prompt_for("machine:" + sk).contains("drawing from the outpost's spring"), "its prompt says so: " + main._prompt_for("machine:" + sk).replace("\n", " / "))
		check(main.power.machines_have_work(), "a full tank is work, so a generator would start for it by day")
		sp.input = 0
		oa.list[0].claimed = false
		main.power.tick(0.25)
		check(sp.input == 0 and not Purifier.near_spring(sp, oa.claimed_springs()), "a spring that isn't a claimed outpost's gives nothing")
	check(Purifier.near_spring({}, [pond]) == false and Purifier.near_spring(b.pieces.get(sk, {}), ["junk", 3]) == false, "bad input is ignored")
	oa.list[0].claimed = was_claimed
	oa._apply_zones()
	b.load_data([])
	inv.load_data({})
	w.store = old_store
	w.can = old_can
	main.day_night.restore(day, 10.0)


## v2.10.7: oil seeps and the pumpjack, the big money maker.
## v2.10.8: weapons by drone (tabs on the drone page), three new guns,
## automatic fire, burst bloom, the gun's action, spent cases and the ammo HUD.
func _test_drone_weapons() -> void:
	var g = main.guns
	var sh = main.shop
	var ui = main.shop_ui
	var inv = main.inventory
	var b = main.building
	var player = main.player
	var d = main.dummy
	var Items = main.Items
	var G: Dictionary = g.GUNS
	b.load_data([])
	inv.load_data({})
	main.mutants.clear()
	# Every gun is an item; every drone order sits under a tab and sells real items.
	var ok := true
	for id in G:
		ok = ok and Items.ITEMS.has(id) and Items.ITEMS.has(G[id].ammo)
	check(ok and G.size() == 6, "all %d guns and their ammo are items" % G.size())
	var bad := []
	for e in sh.DRONE:
		if not e.get("cat", "") in sh.DRONE_CATS:
			bad.append(e.name)
		for it in e.items:
			if not Items.ITEMS.has(it):
				bad.append(it)
	check(bad.is_empty(), "every drone order is under a tab and sells real items %s" % str(bad))
	var by_gun := {}
	for i in sh.DRONE.size():
		for it in sh.DRONE[i].items:
			if G.has(it) and sh.DRONE[i].cat == "Weapons":
				by_gun[it] = i
	check(by_gun.has("smg") and by_gun.has("assault_rifle") and by_gun.has("double_barrel") and by_gun.has("shotgun") and by_gun.has("rifle"), "the drone flies in guns: %s" % str(by_gun.keys()))
	var smg_i: int = by_gun.get("smg", 0)
	check(sh.DRONE[smg_i].items.get("ammo_9mm", 0) > 0 and sh.DRONE[by_gun.get("assault_rifle", 0)].items.get("ammo_762", 0) > 0, "each gun comes with ammo")
	# The drone page's tabs.
	var slot := {"kind": "obj", "cx": 6, "cz": 6, "dir": 0, "level": 0}
	b.place("landing_pad", slot, b.evaluate("landing_pad", slot).y)
	sh.cash = 2000
	ui.open()
	ui.show_page(1)
	ui.show_drone_cat("Weapons")
	var shown := []
	for i in ui.drone_buttons.size():
		if ui.drone_buttons[i].visible:
			shown.append(i)
	check(shown.size() >= 8 and shown.all(func(i): return sh.DRONE[i].cat == "Weapons") and shown.has(smg_i), "the Weapons tab shows only weapon orders (%d)" % shown.size())
	check(ui._drone_tabs[sh.DRONE_CATS.find("Weapons")].button_pressed and ui._drone_tabs[1].text.begins_with("Weapons ("), "its tab is lit and counts them: " + ui._drone_tabs[1].text)
	var most := 0
	for c in sh.DRONE_CATS:
		most = maxi(most, sh.DRONE.filter(func(e): return e.cat == c).size())
	check(most <= 12, "no tab has more than 12 orders, so it fits a 720 px window (%d)" % most)
	ui.show_drone_cat("Nonsense")
	check(ui.drone_cat == "Supplies", "an unknown tab falls back to Supplies")
	ui.show_drone_cat("Weapons")
	ui.order(smg_i)
	var queued := false
	for o in main.drone.orders:
		queued = queued or o.has("smg")
	check(queued and sh.cash == 2000 - int(sh.DRONE[smg_i].price), "ordering the SMG sends it on the drone ($%d)" % int(sh.DRONE[smg_i].price))
	ui.close()
	ui.show_drone_cat("Supplies")
	main.drone.orders.clear()
	b.load_data([])
	# Automatic fire: the SMG keeps firing while the trigger is held.
	player.position = Vector3(-3, main.terrain.surface_height(-3, 14), 14)
	player.rotation.y = 0.0
	player.head.rotation.x = -0.03
	inv.add_all({"smg": 1, "ammo_9mm": 60})
	g.set_item("smg")
	g._process(g.RAISE_TIME + 0.01)
	g.mag["smg"] = 30
	g._cooldown = 0.0
	g.trigger = true
	for i in 30:
		g._process(1.0 / 60.0)
	var fired: int = 30 - g.loaded("smg")
	check(fired >= 5 and fired <= 7, "holding the trigger fires the SMG on its own (%d shots in 0.5 s)" % fired)
	check(g.bloom > 0.5 and g.current_spread() > G.smg.spread_hip + 0.5, "a burst opens up the spread (%.1f°)" % g.current_spread())
	g.trigger = false
	var left: int = g.loaded("smg")
	for i in 60:
		g._process(1.0 / 60.0)
	check(g.loaded("smg") == left, "letting go stops it")
	check(is_zero_approx(g.bloom), "and the spread settles again")
	# The mouse: pressing pulls the trigger, letting go releases it.
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	g.trigger = true
	main._gun_input(up)
	check(not g.trigger, "releasing left click lets go of the trigger")
	# Empty: one click, then it lets go (no rattle of clicks).
	g.mag["smg"] = 0
	inv.load_data({})
	inv.add("smg", 1)
	g._cooldown = 0.0
	g.trigger = true
	g._process(1.0 / 60.0)
	check(not g.trigger and g.loaded("smg") == 0, "an empty automatic clicks once and lets go")
	# A semi-automatic doesn't fire on its own.
	inv.add_all({"pistol": 1})
	g.set_item("pistol")
	g._process(g.RAISE_TIME + 0.01)
	g.mag["pistol"] = 12
	g.trigger = true
	for i in 60:
		g._process(1.0 / 60.0)
	check(g.loaded("pistol") == 12, "holding the trigger on the pistol fires nothing more")
	g.trigger = false
	# The slide works back and comes home.
	var slide: Node3D = g._action.pistol[0]
	var rest: Vector3 = g._action.pistol[1]
	g._cooldown = 0.0
	g.try_fire()
	g._process(0.03)
	check(g.action_amount() > 0.5 and slide.position.z > rest.z + 0.01, "a shot kicks the pistol's slide back (%.2f)" % g.action_amount())
	for i in 6:
		g._process(0.05)
	check(slide.position.is_equal_approx(rest) and g.action_amount() == 0.0, "and it runs home")
	var q: int = root.get_node("Settings").quality
	if q > 0:
		g._cooldown = 0.0
		g.try_fire()
		check(g.cases_flying() >= 1, "a spent case flies out")
		for i in 12:
			g._process(0.1)
		check(g.cases_flying() == 0, "and is gone a moment later")
	# The double-barrel: two shells, a hard blast, breaks open to reload.
	check(G.double_barrel.pellets * G.double_barrel.damage > G.shotgun.pellets * G.shotgun.damage, "the double-barrel hits harder per blast than the pump shotgun")
	inv.add_all({"double_barrel": 1, "shells": 10})
	g.set_item("double_barrel")
	g._process(g.RAISE_TIME + 0.01)
	g.mag["double_barrel"] = 2
	var aim: Vector3 = d.global_position + Vector3(0, 1.3, 0) - (Vector3(-3, main.terrain.surface_height(-3, 8), 8) + Vector3(0, player.EYE_HEIGHT, 0))
	player.position = Vector3(-3, main.terrain.surface_height(-3, 8), 8)
	player.head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())
	player.rotation.y = 0.0
	var before: float = d.total_damage
	g._cooldown = 0.0
	g.try_fire()
	check(d.total_damage - before > 80.0, "a double-barrel blast at 4 m tears into the dummy (%.0f)" % (d.total_damage - before))
	g._cooldown = 0.0
	g.try_fire()
	g._cooldown = 0.0
	var r: Dictionary = g.try_fire()
	check(not r.fired and g.reload_t >= 0.0, "after two shots it clicks and breaks open to reload")
	g._process(G.double_barrel.reload * 0.5)
	check(g._barrels.rotation.x < -0.4, "the barrels tip down while reloading (%.2f)" % g._barrels.rotation.x)
	g._process(G.double_barrel.reload * 0.6)
	check(g.loaded("double_barrel") == 2 and is_zero_approx(g._barrels.rotation.x), "two shells in and it snaps shut")
	# The assault rifle on the dummy, aimed (from 4 m: pieces cleared this frame still stand further back).
	inv.add_all({"assault_rifle": 1, "ammo_762": 30})
	g.set_item("assault_rifle")
	g._process(g.RAISE_TIME + 0.01)
	g.mag["assault_rifle"] = 30
	player.position = Vector3(-3, main.terrain.surface_height(-3, 8), 8)
	aim = d.global_position + Vector3(0, 1.3, 0) - (player.position + Vector3(0, player.EYE_HEIGHT, 0))
	player.rotation.y = 0.0
	player.head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())
	g.set_ads(true)
	for i in 5:
		g._process(0.1)
	before = d.total_damage
	g._cooldown = 0.0
	r = g.try_fire()
	check(r.kind == "target" and is_equal_approx(d.total_damage - before, G.assault_rifle.damage), "an aimed assault rifle round hits the dummy for %.0f" % (d.total_damage - before))
	# The HUD: pips, the fire mode and a crosshair that opens with the spread.
	main.hud._update_ammo()
	var tight: float = main.hud.spread_pixels()
	check(main.hud.ammo_pips.visible and main.hud.gun_cross.visible and not main.hud._cross.visible, "with a gun the HUD shows ammo pips and the spread crosshair")
	check(main.hud.ammo_label.text.begins_with("Assault rifle  29 / 30"), "and the count: " + main.hud.ammo_label.text.replace("\n", " | "))
	g.set_ads(false)
	for i in 5:
		g._process(0.1)
	g.set_item("double_barrel")
	g._process(g.RAISE_TIME + 0.01)
	main.hud._update_ammo()
	check(main.hud.spread_pixels() > tight * 4.0, "the crosshair is wide for the double-barrel at the hip, tight for the aimed rifle (%.0f vs %.0f px)" % [main.hud.spread_pixels(), tight])
	# Saved rounds in the new guns.
	g.mag["smg"] = 17
	var data: Dictionary = JSON.parse_string(JSON.stringify(g.save_data()))
	g.mag = {}
	g.load_data(data)
	check(g.loaded("smg") == 17 and g.loaded("double_barrel") == 2, "rounds in the new guns are saved")
	g.load_data({"mag": {"smg": 999, "assault_rifle": "x"}})
	check(g.loaded("smg") == 30 and g.loaded("assault_rifle") == 0, "a hand-edited save can't overfill a magazine")
	g.set_item("")
	main.hud._update_ammo()
	check(not main.hud.ammo_pips.visible and main.hud._cross.visible, "putting the gun away brings the plain crosshair back")
	inv.load_data({})
	sh.cash = sh.START_CASH
	main.senses._flash_t = 0.0  # the muzzle flashes no longer light you up for the tests after
	main.senses.local_light = 0.0


## v2.11: sky colours through the day, a darker moonlit night, haze, glow and
## SSAO by quality level, glowing fires and muzzle flashes.
func _test_light_and_sky() -> void:
	var dn = main.day_night
	var env: Environment = main.env
	var s = root.get_node("Settings")
	var q: int = s.quality
	var day: int = dn.day
	var hour: float = dn.hour
	var ts: float = dn.time_scale
	dn.time_scale = 0.0
	# Keyframes run from 0 to 24 in order and start and end the same.
	var ordered := true
	for i in dn.KEYS.size() - 1:
		if dn.KEYS[i][0] >= dn.KEYS[i + 1][0] or dn.KEYS[i].size() != 8:
			ordered = false
	check(ordered and dn.KEYS[0][0] == 0.0 and dn.KEYS[-1][0] == 24.0 and dn.KEYS[0][1] == dn.KEYS[-1][1], "sky keyframes run 0-24 in order and wrap round")
	# Midday: a deep blue sky top (more blue than red), strong sun, no moon.
	s.set_value("quality", 2)
	dn.restore(day, 13.0)
	var top: Color = main.sky_mat.sky_top_color
	var noon_haze: float = env.fog_height_density
	var noon_ambient: float = env.ambient_light_energy
	check(top.b > top.r * 3.0 and main.sun.light_energy > 1.0 and not main.moon.visible and not dn.moon_disc.visible, "midday: a blue sky, strong sun, no moon")
	check(is_equal_approx(env.ambient_light_sky_contribution, 1.0), "by day all the ambient light comes from the sky")
	# Dawn: warm horizon and thicker haze in the hollows.
	dn.restore(day, 6.1)
	var hz: Color = main.sky_mat.sky_horizon_color
	check(hz.r > hz.b * 1.5 and env.fog_height_density > noon_haze * 3.0, "dawn: a warm horizon and haze in the hollows (%.3f vs %.3f at noon)" % [env.fog_height_density, noon_haze])
	# Golden hour is warmer than midday.
	dn.restore(day, 18.2)
	var gold: Color = main.sun.light_color
	check(gold.b < 0.55 and main.sun.light_energy > 0.6, "golden hour: a low, orange sun")
	# Night: dark sky, moonlight and a moonlit blue in the ambient, moon disc up.
	dn.restore(day, 23.0)
	var ntop: Color = main.sky_mat.sky_top_color
	check(ntop.get_luminance() < 0.04 and env.ambient_light_energy < noon_ambient, "night: a dark sky and less ambient light")
	check(main.moon.visible and main.moon.light_energy > 0.3, "night: moonlight (%.2f)" % main.moon.light_energy)
	check(env.ambient_light_sky_contribution < 0.7 and env.ambient_light_color.b > env.ambient_light_color.r, "night: part of the ambient light is a moonlit blue, so it stays readable")
	var cam: Camera3D = main.get_viewport().get_camera_3d()
	var to_moon: Vector3 = (dn.moon_disc.global_position - cam.global_position).normalized()
	check(dn.moon_disc.visible and to_moon.dot(main.moon.global_transform.basis.z.normalized()) > 0.99 and to_moon.y > 0.0, "the moon's disc is in the sky where its light comes from")
	dn.overcast = 1.0
	dn._apply()
	var cloudy_moon: float = main.moon.light_energy
	dn.overcast = 0.0
	dn._apply()
	check(cloudy_moon < main.moon.light_energy * 0.5, "clouds dim the moonlight")
	# By day the moon disc hides.
	dn.restore(day, 11.0)
	check(not dn.moon_disc.visible, "no moon disc by day")
	# Quality levels: Low turns the new parts off, Medium and High on.
	s.set_value("quality", 0)
	dn.restore(day, 6.1)
	check(not env.glow_enabled and not env.ssao_enabled and env.fog_height_density == 0.0, "low quality: no glow, SSAO or haze")
	s.set_value("quality", 1)
	check(env.glow_enabled and env.ssao_enabled and env.fog_height_density > 0.0, "medium quality: glow, SSAO and haze")
	s.set_value("quality", 2)
	check(env.glow_enabled and env.ssao_enabled and env.glow_hdr_threshold <= 1.0, "high quality: glow and SSAO")
	for i in 3:
		var about: String = s.QUALITY[i].get("about", "")
		check(about.length() > 20, "quality %s has a line saying what it does" % s.QUALITY[i].name)
	# Fire, embers and the muzzle flash glow brighter than 1.0, so they bloom.
	var flame: StandardMaterial3D = main.building._mats.flame
	var ember: StandardMaterial3D = main.building._mats.ember
	check(flame.emission_enabled and flame.emission.r * flame.emission_energy_multiplier > 1.5 and ember.emission_energy_multiplier > 1.0, "fire and embers glow above 1.0 (they bloom)")
	var fl = main.guns._flash.get_child(0) as MeshInstance3D
	var fm: StandardMaterial3D = fl.material_override
	check(fm.emission_enabled and fm.emission_energy_multiplier > 2.0, "the muzzle flash glows")
	s.set_value("quality", q)
	dn.restore(day, hour)
	dn.time_scale = ts


func _test_oil() -> void:
	var Oil = load("res://scripts/oil.gd")
	var b = main.building
	var inv = main.inventory
	var sh = main.shop
	var oil = main.oil
	var oa = main.oases
	b.load_data([])
	inv.load_data({})
	var day: int = main.day_night.day
	main.day_night.restore(day, 10.0)
	# Where the seeps lie.
	check(oil != null and oil.seeps.size() == oa.list.size() + 1, "one oil seep at the base and one by each oasis (%d)" % (oil.seeps.size() if oil else 0))
	var base: Vector3 = oil.seeps[0]
	var bd := Vector2(base.x, base.z).length()
	check(bd >= Oil.BASE_MIN - 1.5 and bd <= Oil.BASE_MAX + 1.5 and bd < b.zone_radius, "the base seep is in the base zone, %.1f m from the flag" % bd)
	check(Vector2(base.x, base.z).distance_to(main.water.WELL_POS) >= Oil.WELL_CLEAR, "and away from the main well")
	var in_zones := true
	var off_ponds := true
	for i in oa.list.size():
		var sp: Vector3 = oil.seeps[i + 1]
		if Vector2(sp.x, sp.z).distance_to(Vector2(oa.list[i].post_pos.x, oa.list[i].post_pos.z)) > oa.OUTPOST_R - 2.0:
			in_zones = false
		if Vector2(sp.x, sp.z).distance_to(Vector2(oa.list[i].pos.x, oa.list[i].pos.z)) < oa.POND_R + 3.0:
			off_ponds = false
	check(in_zones and off_ponds, "each oasis seep is inside its outpost zone and out of the pond")
	var again: Array = Oil.find_seeps(main.world_seed, main.terrain, oa.list, [])
	var other: Array = Oil.find_seeps(main.world_seed + 1, main.terrain, oa.list, [])
	check(again.size() == oil.seeps.size() and Vector2(again[1].x, again[1].z).is_equal_approx(Vector2(oil.seeps[1].x, oil.seeps[1].z)), "the same seed gives the same seeps")
	var same0: bool = Vector2(other[0].x, other[0].z).is_equal_approx(Vector2(base.x, base.z))
	var same1: bool = other.size() > 1 and Vector2(other[1].x, other[1].z).is_equal_approx(Vector2(oil.seeps[1].x, oil.seeps[1].z))
	check(not (same0 and same1), "another seed moves them")
	check(oil.seep_at(base + Vector3(0.6, 0, -0.6)) == 0 and oil.seep_at(base + Vector3(2.5, 0, 0)) == -1, "a seep fills one building square")
	var was_found: bool = oa.list[0].found
	oa.list[0].found = false
	check(oil.known(0, oa.list) and not oil.known(1, oa.list), "the base seep is on the map from the start, an oasis one isn't")
	oa.list[0].found = true
	check(oil.known(1, oa.list), "until you find that oasis")
	oa.list[0].found = was_found
	check(Oil.compass(Vector3.ZERO, Vector3(0, 0, -10)) == "north" and Oil.compass(Vector3.ZERO, Vector3(10, 0, 10)) == "south-east", "compass directions (north is -z)")
	# Bought by drone, sold at the market.
	var di := -1
	for i in sh.DRONE.size():
		if sh.DRONE[i].items.has("kit_pumpjack"):
			di = i
	check(di >= 0 and int(sh.DRONE[di].price) >= 500 and sh.order_unlocked(di), "the pumpjack is a big drone order ($%d), open from the start" % (int(sh.DRONE[di].price) if di >= 0 else 0))
	check(main.market.GOODS.has("crude_oil") and main.market.GOODS.crude_oil.base >= 25, "the market buys crude oil, its best-paying everyday good")
	check(main.test_items().has("kit_pumpjack") and b.PIECES.pumpjack.cost.has("kit_pumpjack"), "its crate builds it and is in the test box")
	# Only on a seep.
	var shift := -3 if base.x > 0.0 else 3  # towards the flag, so still in the zone
	var off := {"kind": "obj", "cx": int(floor(base.x / b.CELL)) + shift, "cz": int(floor(base.z / b.CELL)), "dir": 0, "level": 0}
	var oev: Dictionary = b.evaluate("pumpjack", off)
	check(not oev.ok and str(oev.reason).contains("oil seep") and str(oev.reason).contains("nearest is 6 m " + ("east" if shift < 0 else "west")), "off a seep it can't be built, and says where the nearest is (%s)" % oev.reason)
	var on := {"kind": "obj", "cx": int(floor(base.x / b.CELL)), "cz": int(floor(base.z / b.CELL)), "dir": 1, "level": 0}
	var ev: Dictionary = b.evaluate("pumpjack", on)
	check(ev.ok, "on the base seep it can (%s)" % ev.get("reason", ""))
	var pk: String = b.place("pumpjack", on, ev.y)
	var pj: Dictionary = b.pieces.get(pk, {})
	check(pk != "" and pj.has("rotor") and pj.has("crank"), "a pumpjack with a walking beam and a crank")
	# No power: the well fills but nothing comes up.
	main.power.tick(0.25)
	check(pj.input == b.MACHINE_IN_MAX and pj.output == 0, "with no power it pumps nothing")
	check(main._prompt_for("machine:" + pk).contains("no power"), "its prompt says so: " + main._prompt_for("machine:" + pk).replace("\n", " / "))
	check(main.power.machines_have_work(), "a pumpjack on a seep is work, so a generator starts for it by day")
	# With power: a can every 40 s.
	var gs := {"kind": "obj", "cx": on.cx + 2, "cz": on.cz, "dir": 0, "level": 0}
	var gev: Dictionary = b.evaluate("generator", gs)
	var gk: String = b.place("generator", gs, gev.y) if gev.ok else ""
	check(gk != "", "a generator next to it (%s)" % gev.get("reason", ""))
	if gk != "":
		b.pieces[gk].fuel = 5.0
		b.connect_cable(gk, pk)
	for i in 4 * 81 + 1:
		main.power.tick(0.25)
	check(pj.output == 2 and pj.input == b.MACHINE_IN_MAX, "powered, it pumps a can of crude oil every 40 s (%d in 81 s), and the seep never runs dry" % pj.output)
	var pr: String = main._prompt_for("machine:" + pk)
	check(pr.contains("running") and pr.contains("2 cans of crude oil") and pr.contains("[E] Take the crude oil"), "its prompt: " + pr.replace("\n", " / "))
	var bs: Array = load("res://scripts/base_status.gd").machine_state(b, main.water, pj, pk, {}, [])
	check(str(bs[1]).contains("pumping from the seep"), "the base status page: " + str(bs[1]))
	# The beam nods while it works and rests when it stops.
	var r0: float = pj.rotor.rotation.x
	main.power._process(0.4)
	check(absf(pj.rotor.rotation.x - r0) > 0.01, "the walking beam nods while it works (%.2f to %.2f)" % [r0, pj.rotor.rotation.x])
	pj.working = false
	for i in 60:
		main.power._nod(pj, 0.1)
	check(absf(pj.rotor.rotation.x) < 0.01, "and comes to rest level when it stops (%.3f)" % pj.rotor.rotation.x)
	var got: Array = main.use_machine(pk)
	check(got[1] == 2 and inv.count_of("crude_oil") == 2 and pj.output == 0, "E takes the crude oil (%s)" % str(got))
	var cash: int = sh.cash
	var made: int = main.market.sell("crude_oil", 2, inv, sh)
	check(made >= 30 and sh.cash == cash + made and inv.count_of("crude_oil") == 0, "two cans sell for $%d" % made)
	# Saved and loaded with the pieces (nothing new to save: seeps come from the seed).
	pj.output = 7
	var saved: Dictionary = b.piece_data(pk)
	b.remove(pk, false)
	var rk: String = b.restore_piece(saved)
	check(rk != "" and b.pieces[rk].type == "pumpjack" and b.pieces[rk].output == 7 and b.pieces[rk].has("rotor"), "a pumpjack and its oil are saved")
	check(oil.draw(b, {}) == 0, "bad input is ignored")
	b.load_data([])
	inv.load_data({})
	main.day_night.restore(day, 10.0)


## v2.8.2: sprinklers at a claimed outpost run on its spring (no hand pump, no main-well water).
func _test_spring_sprinklers() -> void:
	var b = main.building
	var w = main.water
	var oa = main.oases
	b.load_data([])
	w.pipes = []
	var old_store: float = w.store
	var old_pump: bool = w.pump
	w.set_pump(false)
	var was_claimed: bool = oa.list[0].claimed
	oa.list[0].claimed = true
	oa._apply_zones()
	var pond: Vector3 = oa.list[0].pos
	var post: Vector3 = oa.list[0].post_pos
	var away := Vector2(post.x - pond.x, post.z - pond.z).normalized()
	var place_at := func(dists: Array) -> String:
		for dist in dists:
			for turn in [0.0, 0.3, -0.3, 0.6, -0.6]:
				var d: Vector2 = away.rotated(float(turn)) * float(dist)
				var ss := {"kind": "obj", "cx": int(floor((pond.x + d.x) / b.CELL)), "cz": int(floor((pond.z + d.y) / b.CELL)), "dir": 0, "level": 0}
				var ev: Dictionary = b.evaluate("sprinkler", ss)
				if ev.ok:
					return b.place("sprinkler", ss, ev.y)
		return ""
	var sk: String = place_at.call([7.0, 6.0, 8.0])
	check(sk != "", "a sprinkler can stand by an outpost's spring")
	if sk == "":
		oa.list[0].claimed = was_claimed
		oa._apply_zones()
		return
	check(w.spring_sprinklers().has(sk) and not w.fed_sprinklers().has(sk), "the spring feeds it, with no pipe from the main well")
	check(w.sprinkler_prompt(sk).contains("watering by day from the outpost's spring"), "its prompt says so, even without the hand pump: " + w.sprinkler_prompt(sk).replace("\n", " / "))
	var cells: Array = w.spray_cells(b.pieces[sk].node.global_position)
	var wet_sum := func() -> float:
		var t := 0.0
		for c in cells:
			t += float(w.cell_info(c).wet)
		return t
	for c in cells:
		if w.cells.has(c):
			w.cells[c].wet = 0.0
	w.store = 50.0
	var drawn: float = w.drawn_today()
	w.tick(1.0, true)
	var got: float = wet_sum.call()
	check(got > 0.05 and is_equal_approx(w.store, 50.0) and is_equal_approx(w.drawn_today(), drawn), "by day it waters the land round it (%.2f L) without touching the main well (%.0f L)" % [got, w.store])
	w.store = 0.0
	w.tick(1.0, true)
	check(wet_sum.call() > got + 0.05, "and keeps going when the main well is dry")
	got = wet_sum.call()
	w.tick(1.0, false)
	check(is_equal_approx(wet_sum.call(), got), "not at night")
	# A second sprinkler further out in the zone, piped on from the first.
	var sk2: String = place_at.call([15.0, 14.0, 16.0, 13.0])
	check(sk2 != "", "a second sprinkler in the outpost's zone, away from the pond")
	if sk2 != "":
		check(not w.spring_sprinklers().has(sk2) and w.sprinkler_prompt(sk2).contains("within %d m of the spring" % int(w.SPRING_REACH)), "on its own it says how to get water: " + w.sprinkler_prompt(sk2).replace("\n", " / "))
		check(w.connect_pipe(sk, sk2) and w.spring_sprinklers().has(sk2), "piped to the first, the spring feeds it too")
		# Spring water stays in the outpost's zone: shrink the zone so the second one is outside it.
		var zones: Array = b.outposts.duplicate(true)
		b.outposts = [[zones[0][0], 0.5]]
		check(w.spring_sprinklers().has(sk) and not w.spring_sprinklers().has(sk2), "but spring water isn't piped on out of the zone")
		b.outposts = zones
	# Bug fix (v2.8.2): a stale "machine:" id (a machine picked up, a sprinkler now on its square) gave a script error.
	check(main._prompt_for("machine:" + sk) == "", "a machine prompt for a piece that isn't a machine is empty")
	check(main._prompt_for("furnace:" + sk) == "", "and a furnace prompt for one that isn't a furnace")
	b.pieces[sk].open = false
	check(w.sprinkler_prompt(sk).contains("turned off"), "E still turns it off")
	b.pieces[sk].open = true
	oa.list[0].claimed = false
	check(w.spring_sprinklers().is_empty(), "a spring that isn't a claimed outpost's feeds nothing")
	var keep: Callable = w.springs
	w.springs = func(): return ["junk", 3]
	check(w.spring_sprinklers().is_empty(), "junk spring data is ignored")
	w.springs = func(): return 5
	check(w.spring_sprinklers().is_empty(), "and so is a spring list that isn't a list")
	w.springs = keep
	oa.list[0].claimed = was_claimed
	oa._apply_zones()
	w.pipes = []
	b.load_data([])
	w.store = old_store
	w.set_pump(old_pump)


## v2.8.3: a water pipe from the main well (or a spring's sprinkler) feeds a purifier anywhere.
func _test_piped_purifier() -> void:
	var Purifier = load("res://scripts/purifier.gd")
	var b = main.building
	var w = main.water
	var oa = main.oases
	b.load_data([])
	w.pipes = []
	var old_store: float = w.store
	var old_pump: bool = w.pump
	w.set_pump(false)
	w.store = 50.0
	var put := func(type: String, cx: int, cz: int) -> String:
		var ps := {"kind": "obj", "cx": cx, "cz": cz, "dir": 0, "level": 0}
		var ev: Dictionary = b.evaluate(type, ps)
		return b.place(type, ps, ev.y) if ev.ok else ""
	var pk: String = put.call("purifier", -5, 5)
	check(pk != "" and not Purifier.near_well(b.pieces[pk]), "a purifier out of the main well's reach")
	if pk == "":
		w.store = old_store
		w.set_pump(old_pump)
		return
	var pur: Dictionary = b.pieces[pk]
	check(w.pipe_problem("main", pk) == "" and w.pipe_prompt(pk).begins_with("Water purifier"), "a water pipe can end at it: " + w.pipe_prompt(pk).replace("\n", " / "))
	check(w.connect_pipe("main", pk), "piped from the main well")
	main.power.tick(0.25)
	check(pur.input == 0 and w.fed_purifiers().is_empty(), "without the hand pump the pipe brings nothing")
	check(main._prompt_for("machine:" + pk).contains("need its hand pump"), "and its prompt says why: " + main._prompt_for("machine:" + pk).replace("\n", " / "))
	w.set_pump(true)
	var drawn: float = w.drawn_today()
	main.power.tick(0.25)
	check(w.fed_purifiers().has(pk) and pur.input == b.MACHINE_IN_MAX and is_equal_approx(w.store, 50.0 - b.MACHINE_IN_MAX), "with the hand pump it fills its tank from the main well's store (%d L, well %.0f L)" % [pur.input, w.store])
	check(w.drawn_today() >= drawn + b.MACHINE_IN_MAX - 0.01, "and that counts as water drawn today")
	check(main._prompt_for("machine:" + pk).contains("piped from the main well"), "its prompt says so: " + main._prompt_for("machine:" + pk).replace("\n", " / "))
	check(not w.fed_sprinklers().has(pk), "a purifier isn't counted as a sprinkler")
	w.tick(1.0, true)
	check(b.pieces.has(pk) and w.pipes.size() == 1, "the sprinklers' tick leaves its pipe alone")
	# A purifier keeps its water: a sprinkler piped only from it gets none.
	var sk: String = put.call("sprinkler", -5, 7)
	if sk != "":
		check(w.connect_pipe(pk, sk) and not w.fed_sprinklers().has(sk), "it doesn't pass water on to a sprinkler")
		w.take_up(pk)
		check(w.connect_pipe("main", sk) and w.connect_pipe(sk, pk) and w.fed_purifiers().has(pk), "but a sprinkler passes main-well water on to it")
	var pk2: String = put.call("purifier", -7, 5)
	if pk2 != "":
		check(w.pipe_problem(pk, pk2).contains("Two purifiers"), "two purifiers can't be piped together: " + w.pipe_problem(pk, pk2))
	# A dry well gives nothing.
	pur.input = 0
	w.store = 0.0
	main.power.tick(0.25)
	check(pur.input == 0, "with the main well dry it gets nothing")
	# Saved and loaded with the pipes.
	var wd: Dictionary = w.save_data()
	w.load_data(wd)
	check(w.fed_purifiers().has(pk), "its pipe is saved and loaded")
	# Picked up: its pipes go.
	b.remove(pk, false)
	w.prune_pipes()
	check(w.pipes_of(pk).is_empty(), "when it's gone its pipes go too")
	if pk2 != "":
		b.remove(pk2, false)
	if sk != "":
		b.remove(sk, false)
	w.pipes = []
	# At an outpost: piped from a spring's sprinkler inside the zone, it gets spring water.
	var was_claimed: bool = oa.list[0].claimed
	oa.list[0].claimed = true
	oa._apply_zones()
	var pond: Vector3 = oa.list[0].pos
	var post: Vector3 = oa.list[0].post_pos
	var away := Vector2(post.x - pond.x, post.z - pond.z).normalized()
	var place_at := func(type: String, dists: Array) -> String:
		for dist in dists:
			for turn in [0.0, 0.3, -0.3, 0.6, -0.6]:
				var d: Vector2 = away.rotated(float(turn)) * float(dist)
				var k: String = put.call(type, int(floor((pond.x + d.x) / b.CELL)), int(floor((pond.z + d.y) / b.CELL)))
				if k != "":
					return k
		return ""
	var ssk: String = place_at.call("sprinkler", [7.0, 6.0, 8.0])
	var spk: String = place_at.call("purifier", [14.0, 13.0, 15.0, 12.0])
	check(ssk != "" and spk != "", "a spring sprinkler and a purifier further out in the outpost's zone")
	if ssk != "" and spk != "":
		var sp: Dictionary = b.pieces[spk]
		check(not Purifier.near_spring(sp, oa.claimed_springs()), "the purifier is too far from the pond to draw by itself")
		check(w.connect_pipe(ssk, spk) and w.spring_purifiers().has(spk), "piped to the spring's sprinkler, the spring feeds it")
		w.store = 40.0
		drawn = w.drawn_today()
		main.power.tick(0.25)
		check(sp.input == b.MACHINE_IN_MAX and is_equal_approx(w.store, 40.0) and is_equal_approx(w.drawn_today(), drawn), "it fills from the spring, leaving the main well alone (%d L)" % sp.input)
		check(main._prompt_for("machine:" + spk).contains("spring through a pipe"), "its prompt says so: " + main._prompt_for("machine:" + spk).replace("\n", " / "))
	oa.list[0].claimed = was_claimed
	oa._apply_zones()
	w.pipes = []
	b.load_data([])
	w.store = old_store
	w.set_pump(old_pump)


## v2.8.4: the water network on the map (water.map_marks()).
func _test_water_map() -> void:
	var b = main.building
	var w = main.water
	b.load_data([])
	w.pipes = []
	var old_store: float = w.store
	var old_pump: bool = w.pump
	w.set_pump(false)
	w.store = 50.0
	var put := func(type: String, cx: int, cz: int) -> String:
		var ps := {"kind": "obj", "cx": cx, "cz": cz, "dir": 0, "level": 0}
		var ev: Dictionary = b.evaluate(type, ps)
		return b.place(type, ps, ev.y) if ev.ok else ""
	var find := func(marks: Dictionary, type: String) -> Array:
		return marks.ends.filter(func(e): return e[1] == type)
	var sk: String = put.call("sprinkler", 3, -4)
	var pk: String = put.call("purifier", 3, -8)
	var nk: String = put.call("purifier", 1, 1)
	check(sk != "" and pk != "" and nk != "", "a sprinkler and two purifiers for the map")
	if sk == "" or pk == "" or nk == "":
		w.store = old_store
		w.set_pump(old_pump)
		b.load_data([])
		return
	check(w.connect_pipe("main", sk) and w.connect_pipe(sk, pk), "piped main well to sprinkler to purifier")
	var m: Dictionary = w.map_marks()
	check(m.pipes.size() == 2 and m.ends.size() == 3, "the map gets 2 pipes and 3 ends (%d, %d)" % [m.pipes.size(), m.ends.size()])
	check(m.pipes.all(func(l): return not l[2]), "without the hand pump the pipes show dry")
	check(find.call(m, "sprinkler")[0][2] == "dry", "and so does the sprinkler")
	var sp: Vector3 = b.pieces[sk].node.global_position
	check(m.pipes.any(func(l): return l[1].distance_to(sp) < 0.5 or l[0].distance_to(sp) < 0.5), "a pipe ends at the sprinkler")
	var near: Array = find.call(m, "purifier").filter(func(e): return e[0].distance_to(b.pieces[nk].node.global_position) < 0.1)
	check(near.size() == 1 and near[0][2] == "wet", "a purifier by the well shows water with no pipe")
	w.set_pump(true)
	m = w.map_marks()
	check(m.pipes.all(func(l): return l[2]), "with the hand pump both pipes show wet")
	check(find.call(m, "sprinkler")[0][2] == "wet" and find.call(m, "purifier").all(func(e): return e[2] == "wet"), "and the sprinkler and purifiers too")
	w.toggle_sprinkler(sk)
	m = w.map_marks()
	check(find.call(m, "sprinkler")[0][2] == "off" and m.pipes.all(func(l): return l[2]), "a sprinkler turned off shows off (it still passes water on)")
	w.toggle_sprinkler(sk)
	w.store = 0.0
	m = w.map_marks()
	check(m.pipes.all(func(l): return not l[2]) and find.call(m, "purifier").all(func(e): return e[2] == "dry"), "a dry main well shows everything dry")
	w.store = 50.0
	# Junk pipes in a save are dropped on loading, so the map only gets real ones.
	var wd: Dictionary = w.save_data()
	wd.pipes = wd.pipes + [["main"], ["nope", sk], 42]
	w.load_data(wd)
	m = w.map_marks()
	check(m.pipes.size() == 2, "junk pipes in a save are left off the map (%d)" % m.pipes.size())
	# A piece gone: its pipe goes from the map at once.
	b.remove(pk, false)
	m = w.map_marks()
	check(m.pipes.size() == 1 and find.call(m, "purifier").size() == 1, "a purifier taken down leaves the map")
	check(main.weather.collectors() is Array, "dew collectors are listed for the map")
	# Zoom (mouse wheel while the map is open).
	var mu = main.map_ui
	mu.zoom = 1.0
	var s1: float = mu.map_scale()
	mu.zoom_step(1)
	mu.zoom_step(1)
	check(mu.zoom == 4.0 and is_equal_approx(mu.map_scale(), s1 * 4.0), "two zoom steps in show the map 4 times bigger")
	for i in 5:
		mu.zoom_step(1)
	check(mu.zoom == 8.0, "zoom stops at x8")
	for i in 5:
		mu.zoom_step(-1)
	check(mu.zoom == 1.0, "and at x1 going out")
	check(mu.to_map(Vector3.ZERO).is_equal_approx(mu._canvas.size * 0.5), "the base stays in the middle")
	w.pipes = []
	b.load_data([])
	w.store = old_store
	w.set_pump(old_pump)


## v2.2 crafting chain: the furnace, brick pieces, glass panes and steel tools.
func _test_crafting_chain() -> void:
	var Furnace = load("res://scripts/furnace.gd")
	var Items = load("res://scripts/items.gd")
	var Melee = load("res://scripts/melee.gd")
	var Building = load("res://scripts/building.gd")
	var bd = main.building
	var inv = main.inventory
	bd.load_data([])
	inv.load_data({})
	var fs := {"kind": "obj", "cx": -4, "cz": 6, "dir": 0, "level": 0}
	var ev: Dictionary = bd.evaluate("furnace", fs)
	check(ev.ok, "a furnace can be built on open sand (%s)" % ev.get("reason", ""))
	var fk: String = bd.place("furnace", fs, ev.y)
	var f: Dictionary = bd.pieces[fk]
	check(f.node.get_meta("interact_id") == "furnace:" + fk and f.heat == 0.0 and f.load == 0, "a new furnace is cold and empty")
	check(main._prompt_for("furnace:" + fk).contains("Bring scrap, sand or clay"), "its prompt says what to hold: " + main._prompt_for("furnace:" + fk).replace("\n", " / "))
	inv.add_all({"clay": 40, "wood": 20, "sand": 9, "scrap": 4})
	var lines: Array = Furnace.use(f, inv, "clay")
	check(f.smelt == "clay" and f.load == Furnace.LOAD_MAX and inv.count_of("clay") == 40 - Furnace.LOAD_MAX, "E with clay in hand loads the hopper, up to %d (%s)" % [Furnace.LOAD_MAX, str(lines)])
	lines = Furnace.use(f, inv, "sand")
	check(f.smelt == "clay" and inv.count_of("sand") == 9 and lines[0].begins_with("!"), "one kind at a time: %s" % str(lines))
	check(not Furnace.work(f, 10.0) and f.made.is_empty(), "no fuel, no smelting")
	check(Furnace.prompt(f, "").contains("out of fuel"), "and the prompt says it's out of fuel")
	Furnace.use(f, inv, "wood")
	check(is_equal_approx(f.heat, Furnace.HEAT_MAX) and inv.count_of("wood") == 20 - int(Furnace.HEAT_MAX / Furnace.FUEL.wood), "E with wood burns it, up to %d s of fuel (%.0f)" % [int(Furnace.HEAT_MAX), f.heat])
	for i in 30:
		Furnace.work(f, 0.5)  # 15 s at 6 s a batch: 2 batches
	check(int(f.made.get("brick", 0)) == 4 and f.load == Furnace.LOAD_MAX - 4, "2 clay make 2 bricks every 6 s (%s, %d left)" % [str(f.made), f.load])
	check(is_equal_approx(f.heat, Furnace.HEAT_MAX - 15.0), "burning fuel only while it smelts (%.1f)" % f.heat)
	check(Furnace.prompt(f, "").contains("smelting clay to bricks") and Furnace.prompt(f, "").contains("4 bricks ready"), "the prompt: " + Furnace.prompt(f, "").replace("\n", " / "))
	# The furnace node does the same four times a second, shows its glow and warms you.
	main.furnace.tick(0.25)
	check(f.working and f.glow.visible, "a working furnace glows")
	check(main.camp.fire_near(f.node.global_position + Vector3(2, 0, 0)), "and keeps you warm like a fire pit")
	lines = Furnace.use(f, inv, "")
	check(inv.count_of("brick") == 4 and f.made.is_empty() and lines.size() == 1, "E takes out what's ready (%s)" % str(lines))
	for i in 200:
		Furnace.work(f, 1.0)
	check(f.load == 0 and f.smelt == "" and int(f.made.get("brick", 0)) == 26, "it smelts the whole load and then rests (%s)" % str(f.made))
	check(not Furnace.work(f, 1.0) and Furnace.prompt(f, "").contains("cold"), "an empty furnace is idle")
	# Full: it stops until you take things out.
	Furnace.use(f, inv, "sand")
	f.made = {"glass": Furnace.MADE_MAX}
	check(not Furnace.can_work(f) and Furnace.prompt(f, "").contains("full"), "a full furnace stops: " + Furnace.prompt(f, "").replace("\n", " / "))
	f.made = {}
	for i in 30:
		Furnace.work(f, 1.0)
	check(int(f.made.get("glass", 0)) == 3 and f.load == 0, "3 sand make a glass (%s)" % str(f.made))
	Furnace.use(f, inv, "scrap")
	for i in 30:
		Furnace.work(f, 1.0)
	check(int(f.made.get("metal_plate", 0)) == 2 and inv.count_of("scrap") == 0, "2 scrap make a metal plate (%s)" % str(f.made))
	check(inv.count_of("glass") == 3, "loading the scrap took out the glass")
	# Saving.
	Furnace.use(f, inv, "clay")
	Furnace.work(f, 2.0)
	f.made = {"glass": 2}
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.collect_save_data()))
	main.apply_save_data(data)
	var fk2: Array = bd.keys_of(["furnace"])
	var g: Dictionary = bd.pieces[fk2[0]] if fk2.size() == 1 else {}
	check(not g.is_empty() and g.smelt == "clay" and g.load == 10 and int(g.made.get("glass", 0)) == 2 and absf(g.heat - f.heat) < 0.01 and absf(g.progress - 2.0) < 0.01, "a furnace's fuel, load, progress and finished goods are saved")
	check(g.has("glow") and g.node.get_meta("interact_id") == "furnace:" + fk2[0], "and it loads as a working furnace")
	var broken := {"heat": "hot", "smelt": "gold", "load": 5, "made": {"brick": "lots", "nope": 3, "glass": 999}, "progress": [1]}
	var h := {}
	Furnace.restore(h, broken)
	check(h.heat == 0.0 and h.smelt == "" and h.load == 0 and h.made == {"glass": Furnace.MADE_MAX} and h.progress == 0.0, "a broken furnace in a save falls back (%s)" % str(h))
	var old := {}
	Furnace.restore(old, {})
	check(old.smelt == "" and old.made.is_empty(), "missing fields load as an empty furnace")
	# Brick pieces.
	bd.load_data([])
	inv.load_data({})
	var ws: Dictionary = Building.slot_for("brick_wall", Vector3(-6, 0, 10), 0)
	var wev: Dictionary = bd.evaluate("brick_wall", ws)
	var wk: String = bd.place("brick_wall", ws, wev.y)
	var w: Dictionary = bd.pieces[wk]
	check(is_equal_approx(bd.max_hp(w), 1200.0) and bd.describe(w) == "Brick wall" and bd.upgrade_cost(w).is_empty(), "a brick wall: 1200 hit points, no tiers")
	bd.damage(wk, 400.0)
	check(bd.repair_cost(w) == {"brick": 2}, "it is mended with bricks (%s)" % str(bd.repair_cost(w)))
	check(bd.refund(w) == {"brick": 6, "clay": 1}, "and knocked down for half its bricks back (%s)" % str(bd.refund(w)))
	check("brick_wall" in Building.WALLISH and "glass_window" in Building.WALLISH, "brick walls hold up floors like walls")
	var gs: Dictionary = Building.slot_for("glass_window", Vector3(-4, 0, 10), 0)
	var gk: String = bd.place("glass_window", gs, bd.evaluate("glass_window", gs).y)
	var has_glass: bool = bd.pieces[gk].node.get_children().any(func(c): return c is MeshInstance3D and c.get_meta("mat", "") == "glass")
	check(has_glass and Building.piece_colliders("glass_window").size() == 1, "the glass window wall has a pane and is solid all over")
	check("furnace" in Building.ORDER and "brick_wall" in Building.ORDER and "glass_window" in Building.ORDER, "the new pieces are in build mode")
	# Workbench parts and tools.
	inv.add_all({"glass": 2, "metal_plate": 7, "wood": 6, "cloth": 1})
	check(Items.craft("glass_pane", inv) != null and inv.count_of("glass_pane") == 1, "2 glass and a piece of wood make a glass pane")
	check(Items.craft("steel_shovel", inv) != null and Items.craft("sledgehammer", inv) != null, "metal plates make a steel shovel and a sledgehammer")
	check(Melee.is_weapon("sledgehammer") and "steel_shovel" in Melee.TOOLS, "the sledgehammer is a weapon, the steel shovel a tool")
	# The steel shovel digs faster.
	inv.selected = inv.slots.find(inv.slots.filter(func(sl): return not sl.is_empty() and sl.item == "steel_shovel")[0])
	check(main.dig_tool() == "shovel" and is_equal_approx(main.dig_speed(), 2.0), "the steel shovel is a shovel that digs twice as fast")
	# A sledgehammer blow knocks a piece down at once, with the half refund.
	inv.selected = inv.slots.find(inv.slots.filter(func(sl): return not sl.is_empty() and sl.item == "sledgehammer")[0])
	main.melee.swing_time = -1.0
	main.player.stamina = 100.0
	var bricks: int = inv.count_of("brick")
	check(main.sledge.blow(wk) and not bd.pieces.has(wk) and inv.count_of("brick") == bricks + 6, "one sledgehammer blow knocks the brick wall down (+6 bricks)")
	check(main.sledge.blow(gk) and bd.pieces.has(gk), "the next blow waits for the swing")
	main.melee.swing_time = -1.0
	var rock := -1
	for i in main.props.rocks.size():
		if not main.broken_rocks.has(i) and main.rock_hits_left(i) > _sledge_rock_hits():
			rock = i
			break
	var stones: int = inv.count_of("stone")
	var hits: int = main.rock_hits_left(rock) if rock >= 0 else 0
	check(rock >= 0 and main.sledge.blow("", rock) and inv.count_of("stone") == stones + _sledge_rock_hits() and main.rock_hits_left(rock) == hits - _sledge_rock_hits(), "a blow at a rock smashes off %d stone" % _sledge_rock_hits())
	if rock >= 0:
		main.rock_hits.erase(rock)
	main.melee.swing_time = -1.0
	inv.load_data({})
	bd.load_data([])


func _sledge_rock_hits() -> int:
	return load("res://scripts/sledge.gd").ROCK_HITS


var shelter := {}

## Builds a cabin to stand in for the shelter check (its bodies need a physics frame).
func _start_shelter() -> void:
	var b = main.building
	var Prefabs = load("res://scripts/prefabs.gd")
	b.load_data([])
	var at := Vector2i(-8, -8)
	for e in Prefabs.entries("cabin"):
		var slot: Dictionary = {"kind": e.kind, "cx": e.cx + at.x, "cz": e.cz + at.y, "dir": e.dir, "level": e.level}
		var ev: Dictionary = b.evaluate(e.type, slot)
		if ev.ok:
			b.place(e.type, slot, ev.y)
	var mid := Vector3.ZERO
	var roofs: Array = b.keys_of(["roof"])
	for k in roofs:
		mid += b.pieces[k].node.global_position
	mid /= maxf(roofs.size(), 1)
	shelter.mid = mid
	shelter.roofs = roofs.size()


func _check_shelter() -> void:
	var cp = main.camp
	var player = main.player
	var mid: Vector3 = shelter.mid
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var down: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(mid.x, mid.y - 0.5, mid.z), Vector3(mid.x, mid.y - 8.0, mid.z), 1))
	player.position = down.get("position", Vector3(mid.x, main.terrain.surface_height(mid.x, mid.z), mid.z)) + Vector3(0, 0.05, 0)
	var inside: float = cp.shelter_at(player)
	check(shelter.roofs > 0 and inside > 0.8, "inside a cabin you are sheltered (%.2f)" % inside)
	player.position = Vector3(40, main.terrain.surface_height(40, 90), 90)
	var open: float = cp.shelter_at(player)
	check(open < 0.2, "on open sand you are not (%.2f)" % open)
	main.building.load_data([])
	player.position = Vector3(0, main.terrain.surface_height(0, 8), 8)


## v2.3 events: sandstorms, the Behemoth and day raids on outposts.
func _test_events() -> void:
	var Events = load("res://scripts/events.gd")
	var Waves = load("res://scripts/waves.gd")
	var Mutant = load("res://scripts/mutant.gd")
	var ev = main.events
	var dn = main.day_night
	var mu = main.mutants
	var t = main.terrain
	main.building.load_data([])
	mu.clear()
	# Planning: the same world and day always plan the same.
	check(Events.plan_for(7, 12, [0]) == Events.plan_for(7, 12, [0]), "the same seed and day plan the same events")
	var storms := 0
	var raids := 0
	var early := false
	var in_range := true
	for d in range(1, 101):
		var p: Dictionary = Events.plan_for(99, d, [1])
		if p.has("storm"):
			storms += 1
			early = early or d < Events.STORM_FIRST_DAY
			in_range = in_range and p.storm.start >= Events.STORM_FROM and p.storm.end <= Events.STORM_TO + Events.STORM_MAX_H and p.storm.end < 18.5
		if p.has("raid"):
			raids += 1
			in_range = in_range and p.raid.outpost == 1 and p.raid.hour >= Events.RAID_FROM and p.raid.hour <= Events.RAID_TO
	check(storms > 15 and storms < 50 and not early, "storms blow on some days, never on the first two (%d in 100)" % storms)
	check(raids > 20 and raids < 60, "outposts are raided on some days (%d in 100)" % raids)
	check(in_range, "storms and raids keep to their hours (and storms are over before dusk)")
	var none := true
	for d in range(1, 60):
		none = none and not Events.plan_for(99, d, []).has("raid") and not Events.plan_for(99, d, [0], true).has("raid")
	check(none, "no raids without an outpost, nor in peaceful mode")
	var st := {"start": 10.0, "end": 13.0, "dir": 0.0}
	check(Events.strength_at(st, 9.9) == 0.0 and Events.strength_at(st, 11.5) == 1.0 and Events.strength_at(st, 10.2) > 0.0 and Events.strength_at(st, 10.2) < 1.0, "a storm builds up, blows and dies down")
	check(Events.dir_name(PI) == "west" and Events.dir_name(0.0) == "east", "wind directions are named")
	# A storm blowing now.
	var base_fog: float = main.env.fog_density
	dn.hour = 11.0
	ev.plan_day(dn.day)
	ev.plan = {"storm": {"start": 10.0, "end": 13.0, "dir": 0.0}}
	var msgs: Array = []
	var grab := func(text): msgs.append(text)
	ev.message.connect(grab)
	ev.tick(0.25)
	check(ev.strength == 1.0 and is_equal_approx(main.env.fog_density, Events.STORM_FOG) and dn.dust == 1.0, "in a storm the fog closes in and the sky turns brown")
	check(mu.storm and main.ambience.storm == 1.0 and ev._sand.blowing(), "mutants see less, the wind howls and sand blows past")
	var band: Array = ev.band("storm")
	check(band.size() == Events.storm_size_for(dn.day) and band.all(func(m): return m.hunter and m.global_position.x > 100.0), "a band of %d mutants comes in on the wind (from the east)" % band.size())
	check(msgs.any(func(m): return "sandstorm" in m.to_lower()), "a banner warns of the storm")
	check("Sandstorm" in ev.hud_text(), "the HUD says there is a sandstorm")
	# Saving and loading keeps who came with the storm.
	var md: Dictionary = mu.save_data()
	mu.load_data(md)
	check(ev.band("storm").size() == band.size(), "storm mutants stay storm mutants when saved and loaded")
	var sd: Dictionary = ev.save_data()
	ev.load_data(sd)
	check(ev.storm_spawned and ev.warned and ev.day == dn.day, "the day's events are saved")
	check(main.collect_save_data().get("events", {}).get("storm_spawned", false) == true, "and go into the save file")
	ev.plan = {"storm": {"start": 10.0, "end": 13.0, "dir": 0.0}}
	ev.load_data({"day": "x", "storm_spawned": 3, "raid": 5})
	check(not ev.storm_spawned and ev.raid_state == "", "a broken events save falls back to a fresh day")
	ev.load_data({})
	check(ev.day == dn.day and ev.raid_state == "", "an older save without events plans the day it loads into")
	ev.plan = {"storm": {"start": 10.0, "end": 13.0, "dir": 0.0}}
	ev.storm_spawned = true
	ev.warned = true
	ev.tick(0.25)
	# Drifting sand fills dug holes, never above the old ground.
	t.load_data({})
	var hole := Vector2(14.5, 14.5)
	for i in 4:
		t.dig(hole.x, hole.y)
	var c: Vector2i = t.dig_cell(hole.x, hole.y)
	check(t.dug_cells().has(hole), "the dug hole is found")
	var depth0: float = t.cell_depth(c)
	check(ev.drift() >= 1 and t.cell_depth(c) < depth0 - 0.2, "a drift of sand fills the hole a step (%.2f m to %.2f m)" % [depth0, t.cell_depth(c)])
	for i in 12:
		ev.drift()
	check(absf(t.cell_depth(c)) < 0.01 and t.dug_cells().is_empty(), "drifts fill it up to the old ground and no higher")
	check(not t.silt(20.5, 20.5), "flat ground gets no sand piled on it")
	for i in 4:
		t.dig(hole.x, hole.y)
	var fs := {"kind": "obj", "cx": 7, "cz": 7, "dir": 0, "level": 0}
	var bev: Dictionary = main.building.evaluate("chest", fs)
	var ck: String = main.building.place("chest", fs, bev.y) if bev.ok else ""
	var near: bool = ck != "" and Vector2(main.building.pieces[ck].node.global_position.x, main.building.pieces[ck].node.global_position.z).distance_to(hole) < 1.6
	var d1: float = t.cell_depth(c)
	ev.drift()
	check(not near or absf(t.cell_depth(c) - d1) < 0.001, "holes right by a building piece are left alone (%s)" % ("tested" if near else "chest elsewhere"))
	main.building.load_data([])
	t.load_data({})
	# The storm passes: its mutants sink into the sand and the sky clears.
	dn.hour = 13.5
	ev.tick(0.25)
	check(ev.strength == 0.0 and ev.band("storm").is_empty() and is_equal_approx(main.env.fog_density, base_fog) and dn.dust == 0.0, "when the storm passes its mutants go and the fog lifts")
	check(not mu.storm and msgs.any(func(m): return "passed" in m), "and a banner says it has passed")
	mu.clear()
	# A day raid on an outpost.
	var oa = main.oases
	var was_claimed: bool = oa.list[0].claimed
	oa.list[0].claimed = true
	dn.hour = 12.0
	ev.plan_day(dn.day)
	ev.plan = {"raid": {"outpost": 0, "hour": 11.5, "size": 4}}
	ev.tick(0.25)
	var post: Vector3 = oa.list[0].post_pos
	var raiders: Array = ev.band("raid")
	check(ev.raid_state == "on" and raiders.size() == 4, "raiders come for the outpost (%s, %d)" % [ev.raid_state, raiders.size()])
	check(raiders.all(func(m): return m.hunter and Vector2(m.home.x - post.x, m.home.z - post.z).length() < 0.1 and Vector2(m.base_goal.x - post.x, m.base_goal.z - post.z).length() < 0.1), "and stay at the outpost")
	check(raiders.all(func(m): return Vector2(m.global_position.x - post.x, m.global_position.z - post.z).length() > 40.0), "they start out in the desert")
	check("Raid on outpost 1: 4 left" in ev.hud_text(), "the HUD counts the raiders")
	var cash: int = main.shop.cash
	for m in raiders:
		m.hurt(99999.0)
	ev.tick(0.25)
	check(ev.raid_state == "won" and main.shop.cash == cash + Events.RAID_PAY + 4 * Events.RAID_PAY_EACH, "driving them off pays $%d" % (main.shop.cash - cash))
	ev.tick(0.25)
	check(ev.band("raid").is_empty() and ev.raid_state == "won", "a raid happens once a day")
	ev.plan_day(dn.day)
	ev.plan = {"raid": {"outpost": 0, "hour": 11.5, "size": 3}}
	ev.tick(0.25)
	dn.hour = 19.2
	ev.tick(0.25)
	check(ev.raid_state == "gone" and ev.band("raid").is_empty(), "raiders still about at dusk slink off")
	oa.list[0].claimed = false
	ev.plan_day(dn.day)
	ev.plan = {"raid": {"outpost": 0, "hour": 11.5, "size": 3}}
	dn.hour = 12.0
	ev.tick(0.25)
	check(ev.raid_state == "gone" and ev.band("raid").is_empty(), "no raid on an outpost that isn't claimed")
	oa.list[0].claimed = was_claimed
	mu.clear()
	# The Behemoth.
	check(Waves.boss_night(10) and Waves.boss_night(20) and not Waves.boss_night(9) and not Waves.boss_night(0), "a Behemoth comes every tenth night")
	var wv = main.waves
	var w0: int = wv.wave
	wv.wave = 9
	var lineup: Array = wv.preview_next()
	check(lineup.count("behemoth") == 1 and lineup.back() == "behemoth", "night 10's wave ends with a Behemoth (%s)" % Waves.mix_text(lineup))
	wv.wave = 10
	check(not wv.preview_next().has("behemoth"), "night 11 has none")
	wv.wave = 9
	check(ev.boss_tonight(), "the dusk before night 10 warns of it")
	wv.wave = w0
	check("behemoth" in Mutant.WRECKERS and Waves.BOUNTY.behemoth >= 200, "it walks through walls and is worth a big bounty")
	var b = mu.spawn("behemoth", Vector3(30, 0, 60))
	check(is_equal_approx(b.health, Mutant.TYPES.behemoth.health * mu.health_mult) and b.stats.wall_damage > 200.0, "a Behemoth has %d health" % int(b.health))
	check("Behemoth: " in ev.hud_text(), "its health shows on the HUD")
	var drops: Array = []
	var grab2 := func(items, _pos): drops.append(items)
	ev.spilled.connect(grab2)
	b.hurt(99999.0)
	check(drops.size() == 1 and drops[0].get("metal_plate", 0) > 0, "it drops a pile of scrap and metal plates")
	ev.spilled.disconnect(grab2)
	ev.message.disconnect(grab)
	mu.clear()
	ev.plan_day(dn.day)
	dn.hour = 9.0
	ev.tick(0.25)


## v2.10: mutant senses. Light on you (day, shade, storm, moon, fires,
## floodlights, your muzzle flash), footsteps and noises, searching where it
## last knew you were.
func _test_senses() -> void:
	const Senses = preload("res://scripts/senses.gd")
	const Mutant = preload("res://scripts/mutant.gd")
	var ms = main.mutants
	var sn = main.senses
	var b = main.building
	var player = main.player
	b.load_data([])
	ms.clear()
	var was_shade: bool = main.in_shade
	# The numbers.
	check(is_equal_approx(Senses.ambient(false, 0.0, false, false), 1.0) and is_equal_approx(Senses.ambient(false, 0.0, false, true), Senses.SHADE_LIGHT), "full sun 1.0, shade %.1f" % Senses.SHADE_LIGHT)
	check(is_equal_approx(Senses.ambient(false, 0.0, true, false), Senses.STORM_LIGHT) and Senses.ambient(true, 1.0, false, false) < Senses.STORM_LIGHT, "a sandstorm dims it, a moonlit night more")
	check(Senses.ambient(true, 0.0, false, false) < Senses.ambient(true, 1.0, false, false), "the moon helps them see")
	var day_ok := true
	for t in Mutant.TYPES:
		var st: Dictionary = Mutant.TYPES[t]
		if not is_equal_approx(Senses.sight_range(st.sight, st.sight_night, 1.0, false), st.sight):
			day_ok = false
		# Old hearing: hear x1.6 sprinting, x1 walking, x0.5 crouching.
		if Senses.hear_range(Senses.footstep_noise(true, false, true), st.hear) > st.hear * 1.6 or Senses.hear_range(Senses.footstep_noise(true, false, false), st.hear) > st.hear or Senses.hear_range(Senses.footstep_noise(true, true, false), st.hear) > st.hear * 0.5:
			day_ok = false
	check(day_ok, "by day in the open every type sees as far as before and hears no further (day play no harder)")
	var w_st: Dictionary = Mutant.TYPES.walker
	check(Senses.sight_range(w_st.sight, w_st.sight_night, 0.1, false) < w_st.sight_night * 0.7, "a dark night hides you (walker sight %.1f m)" % Senses.sight_range(w_st.sight, w_st.sight_night, 0.1, false))
	check(Senses.sight_range(w_st.sight, w_st.sight_night, 1.0, true) < w_st.sight * 0.75, "crouching makes you harder to spot")
	check(Senses.fire_light(2.0) > 0.7 and Senses.fire_light(Senses.FIRE_REACH) == 0.0, "a fire lights you up close, not far off")
	check(Senses.flood_light(Vector3(0, 0, -10), Vector3(0, 0, -1)) >= 0.99 and Senses.flood_light(Vector3(0, 0, 10), Vector3(0, 0, -1)) == 0.0 and Senses.flood_light(Vector3(2, 0, 2), Vector3(0, 0, -1)) > 0.5, "a floodlight shows you in its beam and right under it, not behind it")
	# In play: a dark night.
	var py: float = main.terrain.surface_height(8, -8)
	player.position = Vector3(8, py, -8)
	player.velocity = Vector3.ZERO
	player.crouching = false
	sn.update()
	sn.moon = 0.0
	var w = ms.spawn("walker", Vector3(8, 0, -20))
	w.rotation.y = PI  # facing you
	check(not w.notices_target(true), "on a dark night it misses you standing still 12 m away: " + w.debug_line())
	check(w.notices_target(false), "by day it sees you there: " + w.debug_line())
	w.position = Vector3(8, py, -17)
	check(w.notices_target(true), "on a dark night it still sees you 9 m away")
	w.position = Vector3(8, py, -27)
	# A lit fire pit beside you.
	var slot := {"kind": "obj", "cx": 2, "cz": -2, "dir": 0, "level": 0}
	var fk: String = b.place("fire_pit", slot, b.evaluate("fire_pit", slot).y)
	b.pieces[fk].burn = 300.0
	main.power.tick(0.25)
	var fire: Vector3 = b.pieces[fk].node.global_position
	player.position = Vector3(fire.x + 1.2, main.terrain.surface_height(fire.x + 1.2, fire.z), fire.z)
	w.position = player.position + Vector3(0, 0, -19)
	sn.update()
	sn.moon = 0.0
	check(sn.local_light > 0.7 and w.notices_target(true), "by a lit fire it sees you 19 m away at night: " + w.debug_line())
	b.pieces[fk].burn = 0.0
	main.power.tick(0.25)
	sn.update()
	check(not w.notices_target(true), "the fire out, it doesn't: " + w.debug_line())
	# Your muzzle flash.
	sn.flash()
	check(w.notices_target(true), "a shot lights you up for a moment")
	sn._process(Senses.FLASH_SECONDS + 0.05)
	sn.update()
	check(not w.notices_target(true), "and then you are dark again")
	b.load_data([])
	# A floodlight shining on you.
	slot = {"kind": "obj", "cx": 2, "cz": -2, "dir": 0, "level": 0}
	var lk: String = b.place("floodlight", slot, b.evaluate("floodlight", slot).y)
	var lamp: Dictionary = b.pieces[lk]
	b.set_powered(lamp, true)
	var fwd: Vector3 = -lamp.light.global_transform.basis.z
	fwd = Vector3(fwd.x, 0, fwd.z).normalized()
	var spot: Vector3 = lamp.light.global_position + fwd * 10.0
	player.position = Vector3(spot.x, main.terrain.surface_height(spot.x, spot.z), spot.z)
	w.position = player.position + fwd * 19.0
	w.rotation.y = atan2(fwd.x, fwd.z)  # facing back down the beam
	sn.update()
	sn.moon = 0.0
	check(w.notices_target(true), "in a floodlight's beam it sees you 19 m away at night: " + w.debug_line())
	b.set_powered(lamp, false)
	sn.update()
	check(not w.notices_target(true), "the light off, it doesn't")
	b.load_data([])
	# Shade and storms by day.
	player.position = Vector3(8, py, -8)
	w.position = Vector3(8, py, -29)
	w.rotation.y = PI
	main.in_shade = true
	sn.update()
	check(not w.notices_target(false), "in the shade it misses you 21 m away by day: " + w.debug_line())
	main.in_shade = false
	sn.update()
	check(w.notices_target(false), "in full sun it sees you there")
	ms.storm = true
	check(not w.notices_target(false), "a sandstorm hides you too")
	ms.storm = false
	# Footsteps.
	w.rotation.y = 0.0  # its back to you
	w.position = Vector3(8, py, -18)
	player.velocity = Vector3(0, 0, 3.0)
	check(not w.notices_target(false), "walking 10 m behind it, it doesn't hear you")
	player.sprinting = true
	check(w.notices_target(false), "sprinting, it does: " + w.debug_line())
	player.sprinting = false
	player.velocity = Vector3.ZERO
	ms.clear()
	# Noises: go and look.
	w = ms.spawn("walker", Vector3(8, py, -38))
	check(ms.alert(Vector3(8, py, -8), 45.0) == 1 and w.state == Mutant.State.SEARCH and w.last_known.distance_to(Vector3(8, py, -8)) < 0.1, "a pistol shot 30 m away: it comes to look (" + w.debug_line() + ")")
	var left: float = w._search_left
	w._search_left -= 3.0
	w.hear_noise(Vector3(9, py, -9))
	check(is_equal_approx(w._search_left, left - 3.0), "the same noise again doesn't start the search over")
	w._search_to = w.global_position
	w._search(0.1)
	check(w._search_arrived and is_equal_approx(w._search_left, Mutant.SEARCH_SECONDS), "at the spot it searches for %.0f s" % Mutant.SEARCH_SECONDS)
	w._search(Mutant.SEARCH_SECONDS + 0.1)
	check(w.state == Mutant.State.WANDER and w.home.distance_to(w.global_position) < 0.1, "then gives up and wanders there")
	ms.clear()
	w = ms.spawn("walker", Vector3(8, py, -20))
	var w2 = ms.spawn("walker", Vector3(8, py, -30))
	check(sn.noise(Vector3(8, py, -8), "dig") == 1 and w.state == Mutant.State.SEARCH and w2.state == Mutant.State.WANDER, "digging is heard 12 m away, not 22")
	ms.clear()
	slot = {"kind": "obj", "cx": 2, "cz": -2, "dir": 0, "level": 0}
	var gk: String = b.place("generator", slot, b.evaluate("generator", slot).y)
	b.pieces[gk].running = true
	var gp: Vector3 = b.pieces[gk].node.global_position
	w = ms.spawn("walker", gp + Vector3(10, 0, 0))
	var h = ms.spawn("walker", gp + Vector3(0, 0, 10))
	h.make_hunter(Vector3.ZERO)
	sn.hum()
	check(w.state == Mutant.State.SEARCH and h.state == Mutant.State.WANDER, "a running generator draws a wanderer 10 m off; wave mutants ignore the hum")
	b.load_data([])
	ms.clear()
	# Losing you: it searches where it last knew you were.
	player.position = Vector3(8, py, -8)
	w = ms.spawn("walker", Vector3(8, py, -13))
	w.rotation.y = PI
	sn.update()
	sn.moon = 0.0
	w._decide(true)
	check(w.state == Mutant.State.CHASE, "a walker 5 m off spots you at night")
	var seen_at: Vector3 = player.global_position
	player.position = Vector3(8, main.terrain.surface_height(8, 12), 12)  # off into the dark, 25 m away
	for i in 17:
		w._decide(true)
	check(w.state == Mutant.State.SEARCH and w.last_known.distance_to(seen_at) < 0.1, "out of sight and earshot for %.0f s it goes to search where it last saw you: %s" % [Mutant.MEMORY, w.debug_line()])
	h = ms.spawn("walker", Vector3(8, py, -8))
	h.make_hunter(Vector3(200, 0, 200))
	h._set_state(Mutant.State.CHASE)
	for i in 17:
		h._decide(true)
	check(h.state == Mutant.State.CHASE, "a wave mutant within %.0f m still smells you in the dark" % Mutant.SMELL)
	ms.clear()
	main.in_shade = was_shade
	player.position = Vector3(8, py, -8)


## v2.10.5 object animations: gates, hatches, levers, chest lids, crate lids
## and the well bucket move over a few frames instead of snapping; the game
## state changes at once; loading snaps; finish_all ends every move.
var anim := {}

func _start_object_anim() -> void:
	var ObjectAnim = load("res://scripts/object_anim.gd")
	ObjectAnim.instant = false
	var b = main.building
	b.load_data([])
	var d := {"kind": "edge", "cx": -12, "cz": 10, "dir": 0, "level": 0}
	anim.gate = b.place("doorway", d, b.evaluate("doorway", d).y)
	check(absf(b.pieces[anim.gate].hinge.rotation.y) < 0.001, "a new gate stands shut")
	b.toggle_gate(anim.gate)
	check(b.pieces[anim.gate].open and absf(b.pieces[anim.gate].hinge.rotation.y) < 0.01, "E: the gate counts as open at once, but starts its swing from shut")
	var sw := {"kind": "obj", "cx": -14, "cz": 10, "dir": 0, "level": 0}
	anim.switch = b.place("switch", sw, b.evaluate("switch", sw).y)
	anim.lever0 = b.pieces[anim.switch].lever.rotation.x
	b.toggle_switch(anim.switch)
	var cs := {"kind": "obj", "cx": -16, "cz": 10, "dir": 0, "level": 0}
	anim.chest = b.place("chest", cs, b.evaluate("chest", cs).y)
	var lid: Node3D = b.pieces[anim.chest].get("lid")
	check(lid != null and lid.get_child_count() == 2, "the chest's lid and latch sit on a hinge")
	# Stand by it, or the screen closes again (walked off).
	var cpos: Vector3 = b.pieces[anim.chest].node.global_position
	main.player.position = cpos + Vector3(0, 0.05, 1.5)
	main.interact("chest:" + anim.chest)
	check(main.inventory_ui.chest_key == anim.chest, "E opens the chest screen")
	# A crate lid, and the well bucket.
	var loot = main.loot
	var crate: Dictionary = main.props.containers.filter(func(c): return c.kind == "crate" and c.lid != null)[0]
	anim.crate = crate.id
	loot.containers[crate.id].opened = false
	loot.containers[crate.id].lid.transform = loot.containers[crate.id].lid_rest
	loot.open(crate.id)
	check(loot.is_opened(crate.id), "a searched crate counts as searched at once")
	main.water.bucket.position.y = main.water.BUCKET_UP
	main.water._dip_bucket()
	# Loading snaps: a gate saved open is open with no swing.
	var d2 := {"kind": "edge", "cx": -12, "cz": 14, "dir": 0, "level": 0}
	anim.loaded = b.place("doorway", d2, b.evaluate("doorway", d2).y, true)
	check(absf(b.pieces[anim.loaded].hinge.rotation.y + PI * 0.5) < 0.001, "a gate placed or loaded open is open at once (no swing)")


func _check_object_anim() -> void:
	var ObjectAnim = load("res://scripts/object_anim.gd")
	var b = main.building
	var loot = main.loot
	var hinge: Node3D = b.pieces[anim.gate].hinge
	var gy: float = hinge.rotation.y
	check(gy < -0.05 and gy > -PI * 0.5 + 0.02, "a few frames on, the gate is part-way open (%.2f)" % gy)
	check(ObjectAnim.moving(hinge, "rotation:y"), "and still moving")
	var lever: Node3D = b.pieces[anim.switch].lever
	var lid: Node3D = b.pieces[anim.chest].lid
	check(lid.rotation.x > 0.1, "the chest lid is lifting (%.2f)" % lid.rotation.x)
	var c: Dictionary = loot.containers[anim.crate]
	var rest: Vector3 = c.lid_rest.origin
	check(c.lid.position != rest and c.lid.position.distance_to(rest + loot.LID_OFF) > 0.05, "the crate lid is on its way off")
	var by: float = main.water.bucket.position.y
	check(by < main.water.BUCKET_UP - 0.01 and by > main.water.BUCKET_DOWN, "the well bucket is going down (%.2f)" % by)
	ObjectAnim.finish_all()
	check(absf(hinge.rotation.y + PI * 0.5) < 0.001 and not ObjectAnim.moving(hinge, "rotation:y"), "the gate ends fully open (%.2f)" % hinge.rotation.y)
	check(is_equal_approx(lever.rotation.x, -anim.lever0) and b.pieces[anim.switch].open, "the lever ends flipped")
	check(is_equal_approx(lid.rotation.x, 1.75), "the chest lid ends up (%.2f)" % lid.rotation.x)
	check(c.lid.position.is_equal_approx(rest + loot.LID_OFF) and c.lid.rotation.is_equal_approx(loot.LID_OFF_ROT), "the crate lid ends lying where it always did")
	check(is_equal_approx(main.water.bucket.position.y, main.water.BUCKET_UP), "the bucket comes back up")
	# Shutting swings back; closing the chest screen lowers the lid.
	b.toggle_gate(anim.gate)
	main.inventory_ui.close()
	check(not b.pieces[anim.gate].open and ObjectAnim.moving(hinge, "rotation:y") and ObjectAnim.moving(lid, "rotation:x"), "shutting the gate and closing the chest start their moves back")
	# Taking a piece down mid-swing leaves no error behind (the tween dies with it).
	b.remove(anim.gate)
	ObjectAnim.finish_all()
	check(is_equal_approx(lid.rotation.x, 0.0), "the chest lid ends shut")
	# Save and load: a saved chest still opens and shuts its lid; nothing saved changed.
	var data = JSON.parse_string(JSON.stringify(b.save_data()))
	b.load_data(data)
	var ck: String = b.keys_of(["chest"])[0]
	check(b.pieces[ck].has("lid") and is_equal_approx(b.pieces[ck].lid.rotation.x, 0.0), "a loaded chest has its lid, shut")
	# A refilled crate gets its lid back even mid-tumble.
	c.opened = false
	c.lid.transform = c.lid_rest
	loot.open(anim.crate)
	loot.refill(99, 999999)
	ObjectAnim.finish_all()
	check(not c.opened and c.lid.transform.is_equal_approx(c.lid_rest), "a refill puts the lid back on, even mid-tumble")
	# A running generator rattles and smokes; a stopped one sits still.
	var gs := {"kind": "obj", "cx": -18, "cz": 10, "dir": 0, "level": 0}
	var gk: String = b.place("generator", gs, b.evaluate("generator", gs).y)
	var g: Dictionary = b.pieces[gk]
	g.running = true
	main.power._flicker = 0.3
	main.power._rattle(g)
	var moved := false
	for p in g.rattle:
		moved = moved or p[0].position != p[1]
	check(g.rattle.size() == 2 and moved and g.smoke.emitting == (root.get_node("Settings").quality > 0), "a running generator shakes its tank and pipe and smokes")
	g.running = false
	main.power._rattle(g)
	var still := true
	for p in g.rattle:
		still = still and p[0].position == p[1]
	check(still and not g.smoke.emitting, "a stopped one sits still")
	b.load_data([])
	ObjectAnim.instant = true


## v2.13 mutant groups: the crowd maths (no physics).
var crowd := {}


func _test_crowd_maths() -> void:
	var C = load("res://scripts/crowd.gd")
	var p := Vector3(5, 0, 5)
	var push: Vector3 = C.push_apart(p, [Vector3(5.5, 0, 5)] as Array[Vector3], 1.25)
	check(push.x < -0.3 and absf(push.z) < 0.001, "a friend close by pushes a mutant away from it (%s)" % str(push))
	check(C.push_apart(p, [Vector3(7, 0, 5)] as Array[Vector3], 1.25) == Vector3.ZERO, "a friend further off doesn't")
	var same: Vector3 = C.push_apart(p, [p] as Array[Vector3], 1.25)
	check(same.length() > 0.5 and same == C.push_apart(p, [p] as Array[Vector3], 1.25), "two on the same spot are split, the same way every time")
	var bunch := []
	for i in 7:
		bunch.append(1.0 + i * 0.01)
	var gap := 1.0 / 1.25
	var spread: Array[float] = C.spread_angles(bunch, gap)
	var sorted := spread.duplicate()
	sorted.sort()
	var worst := TAU
	for i in sorted.size():
		var nxt: float = sorted[(i + 1) % sorted.size()] + (TAU if i == sorted.size() - 1 else 0.0)
		worst = minf(worst, nxt - sorted[i])
	check(worst > gap - 0.02, "7 mutants bunched on one side are spread round you (closest %.0f deg apart, want %.0f)" % [rad_to_deg(worst), rad_to_deg(gap)])
	var order: Array = range(7)
	order.sort_custom(func(x, y): return spread[x] < spread[y])
	var at: int = order.find(0)
	var kept := true
	for k in 7:
		kept = kept and order[(at + k) % 7] == k
	check(kept, "and keep their order round you (%s)" % str(order))
	var angles: Array[float] = []
	var dists: Array[float] = []
	for i in 10:
		angles.append(0.1 * i)
		dists.append(2.0 + i * 0.3)
	var slots: Array[Vector2] = C.assign(angles, dists)
	var inner := slots.filter(func(v): return is_equal_approx(v.y, C.RING[0])).size()
	check(inner == 7 and is_equal_approx(slots[0].y, C.RING[0]) and is_equal_approx(slots[9].y, C.RING[1]), "the 7 closest of 10 get the inner ring, the rest wait on the outer one (%d inner)" % inner)
	var a := Vector3(0, 0, 0)
	var b := Vector3(0, 0, 12)
	check(not C.clear_of(a, b, [Vector3(0.3, 0, 6)] as Array[Vector3], C.FIRE_CLEAR), "a friend in the middle of the line of fire blocks it")
	check(C.clear_of(a, b, [Vector3(1.5, 0, 6)] as Array[Vector3], C.FIRE_CLEAR), "a friend off to the side doesn't")
	var fp: Vector3 = C.flank_point(Vector3.ZERO, Vector3(0, 0, -1), 1.0)
	var off := rad_to_deg(Vector2(0, -1).angle_to(Vector2(fp.x, fp.z)))
	check(absf(absf(off) - 110.0) < 1.0 and absf(fp.length() - 3.5) < 0.01, "a Runner's flank point is 110 deg off the way you face (%.0f)" % off)


## v2.14 the ground: soft edges of the watered ground, dug layers by depth, damp rings, quality.
func _test_ground_look() -> void:
	var GL = load("res://scripts/ground_look.gd")
	var all: int = GL.neighbour_mask(func(_o: Vector2i) -> bool: return true)
	var none: int = GL.neighbour_mask(func(_o: Vector2i) -> bool: return false)
	var full := true
	for j in 5:
		for i in 5:
			full = full and is_equal_approx(GL.edge_alpha(i, j, 4, all), 1.0)
	check(full, "a watered square with watered squares all round is solid everywhere")
	check(GL.edge_alpha(0, 2, 4, none) == 0.0 and GL.edge_alpha(2, 2, 4, none) == 1.0 and is_equal_approx(GL.edge_alpha(1, 2, 4, none), 0.7) and GL.edge_alpha(4, 4, 4, none) == 0.0,
		"a lone square fades out to its edges and corners and is solid in the middle")
	var left_only: int = GL.neighbour_mask(func(o: Vector2i) -> bool: return o == Vector2i(-1, 0))
	check(GL.edge_alpha(0, 2, 4, left_only) == 1.0 and GL.edge_alpha(4, 2, 4, left_only) == 0.0, "the side next to a watered square stays solid, the far side fades")
	var W = load("res://scripts/water.gd")
	var looks := {Vector2i(0, 0): Color(1, 0, 0, 0), Vector2i(1, 0): Color(0, 1, 0, 1)}
	var mid: Color = W._corner_look(looks, 4.0, 2.0)
	check(mid.is_equal_approx(Color(0.5, 0.5, 0, 0.5)), "colour and wetness blend between square centres (%s)" % str(mid))
	var lone: Color = W._corner_look({Vector2i(0, 0): Color(0.2, 0.4, 0.1, 0.3)}, 0.0, 0.0)
	check(lone.is_equal_approx(Color(0.2, 0.4, 0.1, 0.3)), "a missing square takes its neighbours' value")
	check(GL.detail_for(0) == 0.0 and GL.detail_for(1) == 1.0 and GL.detail_for(2) == 1.0, "ground detail is off on Low, on for Medium and High")
	# Dug ground: each vertex carries the original height, so the shader colours a pit wall by depth.
	var t = main.terrain
	var x := -30.5
	var z := 30.5
	for k in 8:
		t.dig(x, z)
	var c: Vector2i = t.dig_cell(x, z)
	var ch: Dictionary = t._chunks[Vector2i(c.x / t.CHUNK, c.y / t.CHUNK)]
	var arr: Array = ch.mesh.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var deepest := 0.0
	var match_base := true
	for i in verts.size():
		deepest = maxf(deepest, uvs[i].x - verts[i].y)
		if absf(verts[i].x - x) > 3.0 or absf(verts[i].z - z) > 3.0:
			match_base = match_base and absf(uvs[i].x - verts[i].y) < 0.001
	check(uvs.size() == verts.size() and deepest > 1.9 and match_base, "dug ground knows how deep it is (%.2f m), the rest is at its own height" % deepest)
	for k in 8:
		t.fill(x, z)
	check(t.depth_at(x, z) < 0.01, "(the test pit is filled in again)")
	# Damp rings.
	check(t.wet_spots.has("main_well") and t.wet_spots.keys().filter(func(k): return String(k).begins_with("oasis_")).size() == main.oases.list.size(),
		"damp rings round the main well and every oasis pond (%d)" % t.wet_spots.size())
	var saved: Dictionary = t.wet_spots.duplicate()
	t.clear_wet_spots("oasis_")
	var arr4: PackedVector4Array = t._mat.get_shader_parameter("wet_spots")
	check(t.wet_spots.size() == 1 and int(t._mat.get_shader_parameter("wet_count")) == 1 and arr4.size() == GL.MAX_WET, "rebuilding the oases clears only their rings")
	for k in saved:
		var v: Vector4 = saved[k]
		t.set_wet_spot(k, Vector2(v.x, v.y), v.z, v.w)
	# Soft edges on the watered ground, and none on Low.
	var w = main.water
	var s = root.get_node("Settings")
	var q: int = s.quality
	var spot := Vector2i(-9, 9)
	var had: bool = w.cells.has(spot)
	if not had:
		w.cells[spot] = {"wet": 4.0, "total": 8.0, "green": 0.5, "dry": 0}
	s.quality = 1
	s.changed.emit()
	w.redraw()
	check(w._soil_edge.mesh != null and float(w._soil_mat.get_shader_parameter("detail")) == 1.0, "watered ground gets a soft see-through rim on Medium")
	s.quality = 0
	s.changed.emit()
	w.redraw()
	check(w._soil_edge.mesh == null and w._soil.mesh != null and float(t._mat.get_shader_parameter("detail")) == 0.0, "and hard squares, flat sand, on Low")
	s.quality = q
	s.changed.emit()
	if not had:
		w.cells.erase(spot)
	w.redraw()


func _crowd_spot(x: float, z: float) -> Vector3:
	return Vector3(x, main.terrain.surface_height(x, z), z)


## A pack of 8 walkers and 2 runners comes at you from one side.
func _start_pack() -> void:
	var ms = main.mutants
	ms.clear()
	main.day_night.restore(main.day_night.day, 11.0)
	var player = main.player
	player.position = _crowd_spot(60, 60)
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	crowd = {"kind": "pack", "pack": [], "pressed": 0, "samples": 0}
	for i in 10:
		var m = ms.spawn("runner" if i >= 8 else "walker", Vector3(60 + (i % 4) * 0.9 - 1.4, 0, 74 + int(i / 4) * 0.9))
		m.rotation.y = 0.0
		crowd.pack.append(m)


func _track_crowd() -> void:
	main.survival.health = main.survival.MAX
	var player = main.player
	player.velocity = Vector3.ZERO
	match crowd.get("kind", ""):
		"pack":
			if frame < 4590 + 120:
				return
			crowd.samples += 1
			var pk: Array = crowd.pack
			for i in pk.size():
				for j in range(i + 1, pk.size()):
					var d := Vector2(pk[i].global_position.x - pk[j].global_position.x, pk[i].global_position.z - pk[j].global_position.z).length()
					if d < 0.6:
						crowd.pressed += 1
		"flank":
			if crowd.angle < 0.0:
				var to: Vector3 = crowd.runner.global_position - player.global_position
				if Vector2(to.x, to.z).length() < 2.2:
					var f: Vector3 = -player.global_transform.basis.z
					crowd.angle = absf(rad_to_deg(Vector2(f.x, f.z).angle_to(Vector2(to.x, to.z))))
		"fire":
			var r = crowd.runner
			if is_instance_valid(r) and r.retreat_t > 0.0:
				crowd.runner_far = maxf(crowd.get("runner_far", 0.0), Vector2(r.global_position.x - 60, r.global_position.z - 60).length())


func _check_pack() -> void:
	var player = main.player
	var ms = main.mutants
	var sides := {}
	var near := 0
	for m in crowd.pack:
		var to: Vector3 = m.global_position - player.global_position
		if Vector2(to.x, to.z).length() < 2.0:
			near += 1
			sides[floori(fposmod(atan2(to.z, to.x) + PI / 4.0, TAU) / (PI / 2.0))] = true
	var pressed: float = 100.0 * crowd.pressed / maxf(crowd.samples, 1.0)
	check(pressed < 2.0, "a pack of 10 no longer squeezes into each other (pairs under 0.6 m in %.1f%% of frames, was about 50%%)" % pressed)
	check(near >= 5 and sides.size() >= 3, "it spreads out round you: %d close, on %d of 4 sides" % [near, sides.size()])
	var slotted: int = crowd.pack.filter(func(m): return ms.crowd.has_slot(m)).size()
	check(slotted >= 8, "the mutants round you have surround slots (%d)" % slotted)
	ms.clear()


## A Runner 15 m in front of you, with you facing it.
func _start_flank() -> void:
	var ms = main.mutants
	var player = main.player
	player.position = _crowd_spot(60, 60)
	player.rotation.y = PI  # facing +z
	var r = ms.spawn("runner", Vector3(60, 0, 75))
	r.rotation.y = 0.0
	crowd = {"kind": "flank", "runner": r, "angle": -1.0}


func _check_flank() -> void:
	var r = crowd.runner
	check(crowd.angle > 55.0, "a Runner swings round to your side instead of coming head-on (reached you %.0f deg off your facing)" % crowd.angle)
	# Badly hurt: it backs off for a moment, then comes again.
	var player = main.player
	r.take_hit(r.health - r.stats.health * 0.3, r.global_position + Vector3(0, 1, 0), (r.global_position - player.global_position).normalized(), 0.0, 0.0)
	check(r.retreat_t > 0.0, "a Runner hit below half health backs off (for %.1f s)" % r.retreat_t)
	main.mutants.clear()


## A Spitter with a walker standing still in its line of fire.
func _start_line_of_fire() -> void:
	var ms = main.mutants
	var player = main.player
	player.position = _crowd_spot(60, 60)
	var sp = ms.spawn("spitter", Vector3(60, 0, 72))
	sp.rotation.y = 0.0
	var w = ms.spawn("walker", Vector3(60, 0, 66))
	w.stats = w.stats.duplicate()
	w.stats.walk = 0.0
	w.stats.run = 0.0
	w.stats.march = 0.0
	crowd = {"kind": "fire", "spitter": sp, "walker": w, "blocked": 0, "shots": 0}
	sp.spat.connect(func(from, _v, _m):
		crowd.shots += 1
		var C = load("res://scripts/crowd.gd")
		if not C.clear_of(from, player.global_position, [w.global_position] as Array[Vector3], 0.6):
			crowd.blocked += 1)
	# A hurt Runner backing off, beside them.
	var r = ms.spawn("runner", Vector3(66, 0, 62))
	r._set_state(r.State.CHASE)
	r.take_hit(r.health * 0.7, r.global_position + Vector3(0, 1, 0), Vector3(1, 0, 0), 0.0, 0.0)
	crowd.runner = r
	crowd.runner_d0 = Vector2(r.global_position.x - 60, r.global_position.z - 60).length()
	# A glob that flies into a friend splashes on it and does it no harm.
	var friend = ms.spawn("walker", Vector3(52, 0, 60))
	friend.stats = w.stats
	var hp: float = friend.health
	var g = load("res://scripts/spit.gd").new()
	g.velocity = Vector3(-8, 0, 0)
	g.target = player
	ms.add_child(g)
	g.global_position = friend.global_position + Vector3(1.2, 1.0, 0)
	crowd.glob = g
	crowd.friend = friend
	crowd.friend_hp = hp


func _check_line_of_fire() -> void:
	var sp = crowd.spitter
	check(crowd.blocked == 0, "a Spitter doesn't lob acid into a friend's back (%d of %d globs)" % [crowd.blocked, crowd.shots])
	check(crowd.shots >= 1 and absf(sp.global_position.x - 60.0) > 0.6, "it sidesteps until the line is clear, then fires (%d globs, moved %.1f m)" % [crowd.shots, absf(sp.global_position.x - 60.0)])
	var r = crowd.runner
	var d := Vector2(r.global_position.x - 60, r.global_position.z - 60).length()
	check(crowd.get("runner_far", 0.0) > crowd.runner_d0 + 1.5, "the hurt Runner backs away from you (%.1f m to %.1f m)" % [crowd.runner_d0, crowd.get("runner_far", 0.0)])
	check(r.retreat_t == 0.0 and d < crowd.get("runner_far", 0.0), "then comes at you again (now %.1f m)" % d)
	check(not is_instance_valid(crowd.glob) and is_equal_approx(crowd.friend.health, crowd.friend_hp), "a glob that hits a friend splashes on it and does no harm")
	main.mutants.clear()


## v2.15: the maths behind swings, turning while winding up, the Spitter's
## lead and the Brute's charge range, plus the wind-up pose.
func _test_attack_maths() -> void:
	var A = load("res://scripts/attacks.gd")
	var M = main.mutants.Mutant
	var o := Vector3.ZERO
	var f := Vector3(0, 0, -1)
	check(A.in_swing(o, f, Vector3(0, 0, -1.8), 1.7, 50.0) and not A.in_swing(o, f, Vector3(0, 0, -2.2), 1.7, 50.0), "a swing reaches its reach plus your half-width, not further")
	check(not A.in_swing(o, f, Vector3(1.3, 0, -0.4), 1.7, 50.0) and not A.in_swing(o, f, Vector3(0, 0, 1.2), 1.7, 50.0), "it misses you beside or behind it")
	check(A.in_swing(o, f, Vector3(0.9, 0, -1.2), 1.7, 50.0) and not A.in_swing(o, f, Vector3(0, 2.5, -1.0), 1.7, 50.0), "it hits a little to the side, not someone on a roof above")
	var yaw: float = A.turn_toward(0.0, PI * 0.9, 0.1)
	check(is_equal_approx(yaw, 0.1) and is_equal_approx(A.turn_toward(0.0, -0.05, 0.1), -0.05), "winding up, it turns by at most its turn rate")
	check(A.turn_toward(3.0, -3.0, 0.5) > 3.0, "and the short way round")
	var from := Vector3(0, 1.5, 0)
	var still: Vector3 = A.lead_point(from, Vector3(0, 1, -12), Vector3.ZERO, 15.0)
	check(still.is_equal_approx(Vector3(0, 1, -12)), "a Spitter aims straight at you when you stand still")
	# You run sideways at 4.5 m/s, 12 m away: the glob must come down where you will be.
	var pos := Vector3(0, 1, -12)
	var vel := Vector3(4.5, 0, 0)
	var aim: Vector3 = A.lead_point(from, pos, vel, 15.0)
	var lv: Vector3 = M.launch_velocity(from, aim, 15.0)
	var t: float = A.flight_time(from, aim, 15.0)
	var lands := from + lv * t + Vector3(0, -0.5 * 9.8 * t * t, 0)
	var you := pos + vel * t
	var unled: float = (pos - you).length()
	check(lands.distance_to(you) < 0.4 and unled > 2.0, "leading you, it lands %.2f m from where you are (aiming at you would miss by %.1f m)" % [lands.distance_to(you), unled])
	check(A.lead_point(from, pos, Vector3(40, 0, 0), 15.0).distance_to(pos) <= A.LEAD_MAX + 0.01, "it leads by %.0f m at most" % A.LEAD_MAX)
	check(A.wants_charge(o, Vector3(0, 0, -9)) and not A.wants_charge(o, Vector3(0, 0, -3)) and not A.wants_charge(o, Vector3(0, 0, -20)) and not A.wants_charge(o, Vector3(0, 3, -9)), "a Brute charges from %.0f to %.0f m on level ground" % [A.CHARGE_MIN, A.CHARGE_MAX])
	var wind: Vector3 = M.attack_pose(0.9, 0.55)
	var blow: Vector3 = M.attack_pose(1.0 + 0.12 / 0.55, 0.55)
	check(wind.x > 1.3 and wind.y > 0.1 and wind.z > 0.8, "winding up: arms raised high, leaning back, eyes flaring")
	check(blow.x < 0.0 and blow.y < 0.0, "the blow: arms slam down and it lunges forward")
	check(M.TYPES.walker.windup >= 0.5 and M.TYPES.runner.windup >= 0.3, "wind-ups are long enough to see (walker %.2f s, runner %.2f s)" % [M.TYPES.walker.windup, M.TYPES.runner.windup])


var atk := {}

## A walker 1.3 m in front of you starts a swing; you stand still, circle
## round it or back off.
func _start_swing(how: String) -> void:
	var ms = main.mutants
	ms.clear()
	main.day_night.restore(main.day_night.day, 11.0)
	var player = main.player
	player.position = _crowd_spot(60, 60)
	player.velocity = Vector3.ZERO
	var w = ms.spawn("walker", Vector3(60, 0, 61.3))
	w.rotation.y = 0.0  # facing -z, at you
	w._set_state(w.State.CHASE)
	w.state = w.State.ATTACK
	w._attack_t = 0.0
	atk = {"kind": how, "w": w, "hits": 0, "t": 0.0, "eyes": 0.0}
	w.attacked.connect(func(_d, _f, _k): atk.hits += 1)


func _check_swing(how: String) -> void:
	var w = atk.w
	match how:
		"stand":
			check(w.swings == 1 and atk.hits == 1, "a walker's swing hits you if you stand still (%d of %d)" % [atk.hits, w.swings])
			check(atk.eyes > 8.0, "its eyes flare as it winds up (glow %.1f)" % atk.eyes)
		"circle":
			check(w.swings == 1 and atk.hits == 0, "stepping round it as it winds up gets you out of the swing (%d hits)" % atk.hits)
		"back":
			check(w.swings == 1 and atk.hits == 0, "so does stepping back out of reach (%d hits)" % atk.hits)
	main.mutants.clear()


## A Brute 10 m in front of you, in plain sight. dodge: you step aside once it rushes.
func _start_charge(dodge: bool) -> void:
	var ms = main.mutants
	ms.clear()
	var player = main.player
	player.position = _crowd_spot(60, 60)
	player.velocity = Vector3.ZERO
	player.knock = Vector3.ZERO  # the last charge threw you
	var b = ms.spawn("brute", Vector3(60, 0, 70))
	b.rotation.y = 0.0
	b._set_state(b.State.CHASE)
	b._charge_cd = 0.0
	atk = {"kind": "charge", "dodge": dodge, "b": b, "hits": 0, "dmg": 0.0, "pawed": 0, "rush_start": -1.0, "rush_end": Vector3.ZERO, "t": 0.0, "max_speed": 0.0}
	b.attacked.connect(func(d, _f, _k):
		atk.hits += 1
		atk.dmg = d)


func _check_charge(dodge: bool) -> void:
	var b = atk.b
	if not dodge:
		check(atk.pawed >= 40, "a Brute that sees you lowers its head and paws the sand before charging (%.2f s)" % (atk.pawed / 60.0))
		check(atk.max_speed > 7.0, "then rushes at you (%.1f m/s)" % atk.max_speed)
		check(atk.hits == 1 and atk.dmg > b.stats.damage, "the charge hits you hard (%.0f, a punch is %.0f)" % [atk.dmg, b.stats.damage])
	else:
		check(atk.hits == 0, "stepping aside as it rushes makes it miss (%d hits)" % atk.hits)
		check(b._charge_cd > 0.0 and b.charge_phase != 2, "and it can't charge again at once (%.1f s; %s, rushed %s)" % [b._charge_cd, b.debug_line(), str(atk.rush_start > 0.0)])
	main.mutants.clear()


## A Brute rushing head-first into a concrete wall, you far behind it.
func _start_slam() -> void:
	var ms = main.mutants
	var b = main.building
	ms.clear()
	b.load_data([])
	var player = main.player
	player.position = _crowd_spot(60, 20)
	var slot := {"kind": "edge", "cx": 30, "cz": 30, "dir": 0, "level": 0}
	var key: String = b.place("wall", slot, b.evaluate("wall", slot).y, false, 2)
	var node: Node3D = b.pieces[key].node
	var n: Vector3 = node.global_transform.basis.z
	n = Vector3(n.x, 0, n.z).normalized()
	var br = ms.spawn("brute", node.global_position + n * 3.5)
	br.rotation.y = atan2(n.x, n.z)  # facing the wall
	br._set_state(br.State.CHASE)
	br.state = br.State.CHARGE
	br.charge_phase = 2
	br._charge_t = 0.0
	br._charge_dir = -n
	atk = {"kind": "slam", "b": br, "key": key, "hp": b.pieces[key].hp, "stunned": false}


func _check_slam() -> void:
	var b = main.building
	var br = atk.b
	var hp: float = b.pieces[atk.key].hp if b.pieces.has(atk.key) else 0.0
	var want: float = br.stats.wall_damage * br.Attacks.CHARGE_WALL
	check(absf(atk.hp - hp - want) < 1.0, "a Brute charging into a wall slams it hard (%.0f of %.0f hp, wants %.0f)" % [atk.hp - hp, atk.hp, want])
	check(atk.stunned, "and stands stunned for a moment")
	main.mutants.clear()


## Globs of acid: one into a wall, one into the sand next to you.
func _start_acid() -> void:
	var b = main.building
	var ms = main.mutants
	for s in get_nodes_in_group_safe("acid_splats"):
		s.queue_free()
	var node: Node3D = b.pieces[atk.key].node
	var n: Vector3 = node.global_transform.basis.z
	n = Vector3(n.x, 0, n.z).normalized()
	b.pieces[atk.key].hp = b.max_hp(b.pieces[atk.key])
	var g = load("res://scripts/spit.gd").new()
	g.velocity = -n * 12.0
	g.target = main.player
	g.building = b
	g.wall_damage = 25.0
	ms.add_child(g)
	g.global_position = node.global_position + n * 1.5 + Vector3(0, 0.3, 0)
	var player = main.player
	var g2 = load("res://scripts/spit.gd").new()
	g2.velocity = Vector3(0, -10, 0)
	g2.target = player
	g2.building = b
	ms.add_child(g2)
	g2.global_position = player.global_position + Vector3(0.9, 1.2, 0)
	atk = {"kind": "acid", "key": atk.key, "hp": b.pieces[atk.key].hp, "splash": 0.0}
	g2.hit_player.connect(func(d, _f): atk.splash += d)


func get_nodes_in_group_safe(g: String) -> Array:
	return root.get_tree().get_nodes_in_group(g)


func _check_acid(late: bool) -> void:
	var b = main.building
	var rec: Dictionary = b.pieces[atk.key]
	var lost: float = atk.hp - rec.hp
	var splats: Array = get_nodes_in_group_safe("acid_splats").filter(func(s): return s.piece_key == atk.key)
	if not late:
		check(splats.size() == 1, "a glob that hits a wall leaves acid on it (%d)" % splats.size())
		check(absf(lost - 15.0) < 0.5, "it eats 60%% of its damage in at once (%.1f of 25)" % lost)
		check(get_nodes_in_group_safe("acid_splats").size() == 2, "a glob in the sand leaves acid there too")
		check(absf(atk.splash - 14.0 * 0.4) < 0.1, "and splashes you when it lands beside you (%.1f)" % atk.splash)
	else:
		check(absf(lost - 25.0) < 0.5, "the acid eats in the rest over a few seconds (%.1f of 25)" % lost)
		b.damage(atk.key, 99999.0)
		check(not b.pieces.has(atk.key), "the wall is gone")
		b.load_data([])
		main.mutants.clear()


func _track_attacks() -> void:
	main.survival.health = main.survival.MAX
	var player = main.player
	var dt := 1.0 / 60.0
	match atk.get("kind", ""):
		"stand", "circle", "back":
			var w = atk.w
			atk.eyes = maxf(atk.eyes, w._eye.emission_energy_multiplier)
			atk.t += dt
			var c := Vector3(60, 0, 61.3)
			if atk.kind == "circle":
				var a: float = -PI * 0.5 + atk.t * 4.5 / 1.3  # round it at 4.5 m/s
				player.position = Vector3(c.x + cos(a) * 1.3, player.position.y, c.z + sin(a) * 1.3)
			elif atk.kind == "back":
				player.position.z = 60.0 - atk.t * 4.0
			player.velocity = Vector3.ZERO
		"charge":
			var b = atk.b
			player.velocity = Vector3.ZERO
			if b.charge_phase == 1:
				atk.pawed += 1
			if b.charge_phase == 2:
				atk.max_speed = maxf(atk.max_speed, Vector2(b.velocity.x, b.velocity.z).length())
				if atk.dodge and atk.rush_start < 0.0:
					atk.rush_start = 1.0
					player.position.x += 3.0  # a quick step to the side
			if atk.hits == 0:
				player.position.z = 60.0
		"slam":
			if atk.b.stagger_t > 0.3:
				atk.stunned = true


## v2.16: pieces wear patterned materials for their tier, in a colour variant,
## worn by their damage stage, and plain ones on Low.
func _test_piece_look() -> void:
	var PL = load("res://scripts/piece_look.gd")
	var b = main.building
	var st = root.get_node("Settings")
	var q: int = st.quality
	st.quality = 2
	st.changed.emit()
	check(PL.kind_of("plank")[0] == PL.Kind.WOOD and PL.kind_of("rust")[0] == PL.Kind.METAL and PL.kind_of("stone_dark")[0] == PL.Kind.STONE
		and PL.kind_of("concrete")[0] == PL.Kind.CONCRETE and PL.kind_of("brick")[0] == PL.Kind.BRICK and PL.kind_of("glass")[0] == PL.Kind.PLAIN,
		"each material key has its pattern (glass stays plain)")
	check(b.tier_key(0, "wood") == "wood" and b.tier_key(1, "wood") == "metal" and b.tier_key(2, "wood_dark") == "stone_dark" and b.tier_key(3, "plank") == "concrete" and b.tier_key(3, "glass") == "glass",
		"parts designed in wood swap to the tier's material")
	var vs := {}
	for i in 40:
		vs[PL.variant_for("edge:%d:3:0:0" % i)] = true
	check(vs.size() == PL.VARIANTS and PL.variant_for("edge:1:3:0:0") == PL.variant_for("edge:1:3:0:0"), "pieces spread over %d colour variants, the same each time" % vs.size())
	var keys: Array = []
	var kinds: Array = []
	for i in 4:
		var slot := {"kind": "edge", "cx": 40 + i, "cz": 40, "dir": 0, "level": 0}
		var k: String = b.place("wall", slot, b.evaluate("wall", slot).y, false, i)
		keys.append(k)
		var mi: MeshInstance3D = b._meshes(b.pieces[k].node)[0]
		var m = mi.material_override
		kinds.append(int(m.get_shader_parameter("kind")) if m is ShaderMaterial else -1)
	check(kinds == [PL.Kind.WOOD, PL.Kind.METAL, PL.Kind.STONE, PL.Kind.CONCRETE], "a wall in each tier wears wood, scrap metal, stone and concrete (%s)" % str(kinds))
	var made: int = b._look.cache_size()
	for i in 4:
		var slot := {"kind": "edge", "cx": 40 + i, "cz": 41, "dir": 0, "level": 0}
		keys.append(b.place("wall", slot, b.evaluate("wall", slot).y, false, i))
	check(b._look.cache_size() <= made + 4 * 3 * PL.VARIANTS, "more walls share the materials (%d made for 8 walls)" % b._look.cache_size())
	var k0: String = keys[0]
	var mi0: MeshInstance3D = b._meshes(b.pieces[k0].node)[0]
	check(float(mi0.material_override.get_shader_parameter("wear")) == 0.0, "a whole wall shows no wear")
	b.damage(k0, b.max_hp(b.pieces[k0]) * 0.5)
	var w1 := float(mi0.material_override.get_shader_parameter("wear"))
	b.damage(k0, b.max_hp(b.pieces[k0]) * 0.3)
	var w2 := float(mi0.material_override.get_shader_parameter("wear"))
	check(w1 == 0.5 and w2 == 1.0, "damage wears it: cracked %.1f, badly cracked %.1f" % [w1, w2])
	b.repair(k0)
	check(float(mi0.material_override.get_shader_parameter("wear")) == 0.0, "repairing it cleans it up")
	b.upgrade(k0)
	check(int(mi0.material_override.get_shader_parameter("kind")) == PL.Kind.METAL, "upgrading it to scrap metal swaps the pattern")
	st.quality = 0
	st.changed.emit()
	check(mi0.material_override is StandardMaterial3D and mi0.material_override == b._mats.metal, "on Low it wears the plain material")
	st.quality = q
	st.changed.emit()
	check(mi0.material_override is ShaderMaterial == (q > 0), "and patterns come back with the quality")
	for k in keys:
		b.remove(k, false)



## v2.16.2: rocks, cacti, shrubs, stones and trees wear the nature shader, with
## colour variants per tree and per shrub/stone, shared materials, off on Low.
func _test_nature_look() -> void:
	var NL = load("res://scripts/nature_look.gd")
	var props = main.props
	var st = root.get_node("Settings")
	var q: int = st.quality
	st.quality = 2
	st.changed.emit()
	var rock_m = (props.rocks[0].node.get_child(0) as MeshInstance3D).material_override
	check(rock_m is ShaderMaterial and int(rock_m.get_shader_parameter("kind")) == NL.Kind.ROCK and float(rock_m.get_shader_parameter("detail")) == 1.0,
		"rocks wear the rock pattern")
	var kinds := {}
	var variants := {}
	for t in props.trees:  # about 110 trees, once
		var parts: Array = []
		for c in t.node.get_children():
			if c is MeshInstance3D:
				parts.append(c)
		var trunk_m = parts[0].material_override
		var top_m = parts[parts.size() - 1].material_override
		kinds["%s:%d:%d" % [t.kind, int(trunk_m.get_shader_parameter("kind")), int(top_m.get_shader_parameter("kind"))]] = true
		variants[NL.variant_at(t.node.position)] = true
	check(kinds.has("palm:%d:%d" % [NL.Kind.BARK, NL.Kind.LEAF]) and kinds.has("acacia:%d:%d" % [NL.Kind.BARK, NL.Kind.CANOPY]) and kinds.size() == 2,
		"palms have ringed bark and fronds, acacias cracked bark and a leafy crown (%s)" % str(kinds.keys()))
	check(variants.size() == NL.VARIANTS, "trees spread over all %d colour sets (%d)" % [NL.VARIANTS, variants.size()])
	var acacia_bark = null
	var palm_bark = null
	for t in props.trees:
		var m = (t.node.get_child(0) as MeshInstance3D).material_override
		if t.kind == "acacia" and acacia_bark == null:
			acacia_bark = m
		if t.kind == "palm" and palm_bark == null:
			palm_bark = m
	check(float(acacia_bark.get_shader_parameter("dry")) == 1.0 and float(palm_bark.get_shader_parameter("dry")) == 0.0, "acacia bark is cracked, palm bark ringed")
	var p := Vector3(12.3, 0, -40.7)
	check(NL.variant_at(p) == NL.variant_at(p) and NL.pebble_color(p) == NL.pebble_color(p) and NL.shrub_color(p, 0.5) == NL.shrub_color(p, 0.5),
		"colours come from the spot, the same every time")
	var shr := {}
	var peb := {}
	for i in 200:
		var at := Vector3(i * 3.7 - 300.0, 0, i * 1.9 - 150.0)
		shr[NL.shrub_color(at, 0.5).to_html(false)] = true
		peb[NL.pebble_color(at).to_html(false)] = true
	check(shr.size() >= 4 and peb.size() >= 4, "shrubs (%d shades) and stones (%d) vary" % [shr.size(), peb.size()])
	check(props.look.cache_size() <= 3 + 1 + 2 + 4 * 4 + 5, "the whole desert shares %d materials" % props.look.cache_size())
	check(main.oases.look == props.look, "the oases' stones, reeds and palms share the desert's materials")
	var mm: MultiMesh = props.pebble_mm
	check(mm.use_colors, "loose stones are coloured one by one")
	st.quality = 0
	st.changed.emit()
	check(float(rock_m.get_shader_parameter("detail")) == 0.0 and float(palm_bark.get_shader_parameter("detail")) == 0.0, "Low turns the patterns off")
	st.quality = 2
	st.changed.emit()
	check(float(rock_m.get_shader_parameter("detail")) == 1.0, "and they come back with the quality")
	st.quality = q
	st.changed.emit()


## v2.16.3: the main well, dug wells and the oasis ponds wear the water shader,
## sprinklers throw round drops with a mist and splashes; ripples, mist and
## splashes are off on Low.
func _test_water_look() -> void:
	var WL = load("res://scripts/water_look.gd")
	var st = root.get_node("Settings")
	var q: int = st.quality
	st.quality = 2
	st.changed.emit()
	var wm = main.water._water_surface.material_override
	check(wm is ShaderMaterial and float(wm.get_shader_parameter("detail")) == 1.0 and float(wm.get_shader_parameter("use_origin")) == 1.0
		and float(wm.get_shader_parameter("foam")) == 0.0, "the main well's water ripples (round its own middle, no foam)")
	var ponds := 0
	var right := 0
	for i in main.oases.list.size():  # 3 to 5 oases
		var root_n: Node = main.oases._nodes[i].root
		var pond := root_n.get_node_or_null("Pond") as MeshInstance3D
		if pond == null:
			continue
		ponds += 1
		var pm = pond.material_override
		var c: Vector3 = main.oases.list[i].pos
		if pm is ShaderMaterial and float(pm.get_shader_parameter("foam")) == 1.0 and (pm.get_shader_parameter("centre") as Vector2).distance_to(Vector2(c.x, c.z)) < 0.01 \
				and is_equal_approx(float(pm.get_shader_parameter("radius")), main.oases.POND_R):
			right += 1
	check(ponds >= 3 and right == ponds, "every oasis pond wears the water shader, centred on its spring with foam at the bank (%d of %d)" % [right, ponds])
	# Bug found by the v2.16.3 run: grass and bushes from the green round a spring grew on the pond's water.
	var W = load("res://scripts/water.gd")
	var pc: Vector2 = main.building.ponds[0][0]
	var added: Array = []
	for dx in range(-3, 4):  # green squares over the whole first pond
		for dz in range(-3, 4):
			var cc: Vector2i = W.cell_of(pc.x + dx * W.CELL, pc.y + dz * W.CELL)
			if not main.water.cells.has(cc):
				added.append(cc)
				main.water.cells[cc] = {"wet": 1.0, "total": W.SOIL_NEED, "green": 1.0, "dry": 0}
	main.water.redraw()
	var wet_tufts := 0
	var tufts := 0
	for list in [main.water.last_grass, main.water.last_plants]:  # (the headless renderer keeps no MultiMesh data)
		for it in list:  # every greening tuft and bush, once
			var at: Vector3 = it[0]
			tufts += 1
			for pd in main.building.ponds:
				if Vector2(at.x, at.z).distance_to(pd[0]) < float(pd[1]) - 0.1:
					wet_tufts += 1
	check(tufts > 0 and wet_tufts == 0, "no grass or bushes grow on the ponds' water (%d of %d)" % [wet_tufts, tufts])
	for cc in added:
		main.water.cells.erase(cc)
	main.water.redraw()
	var b = main.building
	var wslot: Dictionary = b.slot_for("well", Vector3(-60, 0, 70), 0)
	var wk: String = b.place("well", wslot, b.evaluate("well", wslot).y)
	var wwater = null
	for mi in b._meshes(b.pieces[wk].node):
		if mi.get_meta("mat") == "water":
			wwater = mi.material_override
	check(wwater is ShaderMaterial and float(wwater.get_shader_parameter("square")) == 1.0, "a dug well's water ripples too (a square shaft)")
	var w2slot: Dictionary = b.slot_for("well", Vector3(-66, 0, 70), 0)
	var wk2: String = b.place("well", w2slot, b.evaluate("well", w2slot).y)
	var wwater2 = null
	for mi in b._meshes(b.pieces[wk2].node):
		if mi.get_meta("mat") == "water":
			wwater2 = mi.material_override
	check(wwater2 == wwater, "dug wells share one water material")
	var sslot: Dictionary = b.slot_for("sprinkler", Vector3(-60, 0, 78), 0)
	var sk: String = b.place("sprinkler", sslot, b.evaluate("sprinkler", sslot).y)
	var spray = b.pieces[sk].spray
	var mist = spray.get_node_or_null("Mist")
	var splash = spray.get_node_or_null("Splash")
	check(spray is CPUParticles3D and spray.mesh is QuadMesh and spray.color_ramp != null and mist is CPUParticles3D and splash is CPUParticles3D,
		"a sprinkler throws round drops that fade, with a mist and splashes on the ground")
	check(not spray.emitting and not mist.emitting and not splash.emitting, "it is quiet until it waters")
	WL.set_spraying(spray, true)
	check(spray.emitting and mist.emitting and splash.emitting, "watering: drops, mist and splashes")
	WL.set_spraying(spray, true, false)
	check(spray.emitting and not mist.emitting and not mist.visible and not splash.emitting, "on Low only the drops")
	WL.set_spraying(spray, false)
	check(not spray.emitting and not mist.emitting and not splash.emitting, "turned off, all of it stops")
	WL.set_spraying(null, true)  # a freed sprinkler must not crash
	st.quality = 0
	st.changed.emit()
	var pond0 = (main.oases._nodes[0].root.get_node("Pond") as MeshInstance3D).material_override
	var well_plain = null
	for mi in b._meshes(b.pieces[wk].node):
		if mi.get_meta("mat") == "water":
			well_plain = mi.material_override
	check(float(wm.get_shader_parameter("detail")) == 0.0 and float(pond0.get_shader_parameter("detail")) == 0.0 and not (well_plain is ShaderMaterial),
		"Low turns the ripples off (dug wells go back to the plain colour)")
	st.quality = 2
	st.changed.emit()
	check(float(wm.get_shader_parameter("detail")) == 1.0 and float(pond0.get_shader_parameter("detail")) == 1.0, "and they come back with the quality")
	st.quality = q
	st.changed.emit()
	for k in [wk, wk2, sk]:
		b.remove(k, false)


## v2.18: jointed bodies per type, walk and run cycles, a flinch and a flash
## on each hit, and a death fall along the blow.
func _test_mutant_body() -> void:
	var ms = main.mutants
	var p = main.player
	var keep: Vector3 = p.position
	var at := Vector3(70, 0, 70)
	p.position = at + Vector3(0, 0, 5)
	var built := 0
	var draws := 0
	for kind in ["walker", "runner", "brute", "spitter", "behemoth"]:
		var m = ms.spawn(kind, at)
		m.set_physics_process(false)
		var bd = m.body
		if bd.hips.size() == 2 and bd.knees.size() == 2 and bd.shoulders.size() == 2 and bd.elbows.size() == 2 and bd.jaw != null:
			built += 1
		draws = maxi(draws, m.find_children("*", "MeshInstance3D", true, false).size())
		m.queue_free()
	check(built == 5, "every type has knees, elbows and a jaw (%d of 5)" % built)
	check(draws <= 18, "a mutant is at most %d meshes (the boxes of each joint are baked into one)" % draws)
	# Same type and colour set share their meshes; the colour set comes from the seed.
	var a = ms.spawn("walker", at)
	var looks := {}
	var shared := 0
	var same_seed := true
	for i in 16:
		var w = ms.spawn("walker", at + Vector3(i, 0, 0))
		looks[w.body.look] = true
		if w.body.look == a.body.look:
			var m1: MeshInstance3D = a.body.torso.get_child(0)
			var m2: MeshInstance3D = w.body.torso.get_child(0)
			shared += 1 if m1.mesh == m2.mesh and m1.material_override != m2.material_override else 0
		var MB = load("res://scripts/mutant_body.gd")
		var again = MB.new()
		var holder := Node3D.new()
		again.build(holder, "walker", w.stats, w._look_seed)
		same_seed = same_seed and again.look == w.body.look and again.limp_leg == w.body.limp_leg
		holder.free()
		w.queue_free()
	check(looks.size() >= 3, "walkers come in %d of the 4 colour sets" % looks.size())
	check(shared >= 1, "walkers of one colour set share meshes but each has its own material (for the flash)")
	check(same_seed, "the same seed gives the same colour set and limp")
	# Walking: legs swing against each other, the forward-swinging knee bends, arms swing against the legs.
	a.set_physics_process(false)
	var bd = a.body
	a.state = a.State.CHASE
	a._attack_t = -1.0
	a._anim_t = PI * 0.5 - 0.3  # left leg forward and still swinging forward, right leg back
	a._animate(0.0, float(a.stats.walk))
	var h0: float = bd.hips[0].rotation.x
	var h1: float = bd.hips[1].rotation.x
	check(h0 > 0.15 and h1 < -0.15, "walking: one leg forward (%.2f), the other back (%.2f)" % [h0, h1])
	check(bd.knees[0].rotation.x < bd.knees[1].rotation.x - 0.1, "the leg swinging forward bends its knee (%.2f vs %.2f)" % [bd.knees[0].rotation.x, bd.knees[1].rotation.x])
	check(bd.shoulders[1].rotation.x > bd.shoulders[0].rotation.x, "the right arm swings forward with the left leg")
	var walk_stride := absf(h0 - h1)
	var walk_lean: float = bd.torso.rotation.x
	a._animate(0.0, float(a.stats.run))
	var run_stride: float = absf(bd.hips[0].rotation.x - bd.hips[1].rotation.x)
	check(run_stride > walk_stride * 1.4 and bd.torso.rotation.x < walk_lean - 0.1, "running: longer strides (%.2f vs %.2f) and a forward lean" % [run_stride, walk_stride])
	check(bd.run_blend(float(a.stats.walk), float(a.stats.run)) == 0.0 and bd.run_blend(float(a.stats.run), float(a.stats.run)) == 1.0, "it walks at walking speed and runs at running speed")
	var rate: float = bd.phase_rate(float(a.stats.walk), float(a.stats.run), 1.0)
	check(is_equal_approx(rate / PI * float(bd.GAITS.walker.step), float(a.stats.walk)), "the steps keep pace with its speed (no skating feet)")
	a._animate(0.0, 0.0)
	check(absf(bd.hips[0].rotation.x) < 0.01 and absf(bd.hips[1].rotation.x) < 0.01, "standing still, its legs are straight")
	# A hit from the front: a flash and a flinch back; from its left: a flinch to the right.
	var mat: StandardMaterial3D = bd.mat
	a.take_hit(10.0, a.global_position + Vector3(0, 1.2, 0), a.global_transform.basis.z)
	a._animate(1.0 / 60.0, 0.0)
	check(mat.emission.r > 0.2, "a hit makes it flash")
	check(bd.torso.rotation.x > bd.hunch + 0.1, "hit from the front, it flinches back (%.2f, hunch %.2f)" % [bd.torso.rotation.x, bd.hunch])
	for i in 24:
		a._animate(1.0 / 60.0, 0.0)
	check(mat.emission == Color.BLACK and mat.albedo_color == Color.WHITE, "the flash is gone in a moment")
	check(bd.flinch == 0.0 and absf(bd.torso.rotation.z) < 0.01, "and so is the flinch")
	a.take_hit(10.0, a.global_position + Vector3(0, 1.2, 0), a.global_transform.basis.x)
	a._animate(1.0 / 60.0, 0.0)
	check(bd.torso.rotation.z < -0.1, "hit from its left, it flinches to the right")
	# Death: it falls the way the blow pushed it.
	var falls := 0
	var names := []
	for dir_name in ["back", "left", "front"]:
		var m = ms.spawn("walker", at + Vector3(0, 0, -3))
		m.set_physics_process(false)
		var push: Vector3 = {"back": m.global_transform.basis.z, "left": -m.global_transform.basis.x, "front": -m.global_transform.basis.z}[dir_name]
		var up0: Vector3 = m.body.model.basis.y
		m.take_hit(9999.0, m.global_position + Vector3(0, 1.2, 0), push)
		m._pose_dead(0.1)
		var early: Vector3 = m.body.model.basis.y
		for i in 120:
			m._pose_dead(1.0 / 60.0)
		var up: Vector3 = m.global_transform.basis * m.body.model.basis.y
		var lying := up.dot(push.normalized())
		if lying > 0.9 and early.dot(up0) > 0.95:
			falls += 1
		else:
			names.append("%s %.2f" % [dir_name, lying])
		if dir_name == "front":
			check(m._eye.emission_energy_multiplier < 0.1, "the light goes out of its eyes")
		m.queue_free()
	check(falls == 3, "dead, it buckles first, then lies the way the blow pushed it (back, sideways, forward) %s" % [names])
	var settle: Array = []
	var MB2 = load("res://scripts/mutant_body.gd")
	var probe = MB2.new()
	probe._buckle = 0.15
	probe._fall_time = 0.55
	for t in [0.0, 0.1, 0.3, 0.5, 0.7, 0.8, 1.0, 2.0]:
		settle.append(probe.fall_angle(t))
	check(settle[1] < 0.1 and settle[2] < settle[3] and settle[3] < settle[4] and settle[5] < settle[4] + 0.01 and absf(settle[7] - 1.48) < 0.01,
		"the fall: knees give way, it topples faster and faster, bounces once and settles %s" % [settle])
	# Dawn: it sinks to its knees and falls on its face.
	var c = ms.spawn("walker", at + Vector3(3, 0, 0))
	c.set_physics_process(false)
	c.crumble()
	c._pose_dead(0.4)
	var kneel_angle: float = acos(clampf(c.body.model.basis.y.y, -1.0, 1.0))
	for i in 150:
		c._pose_dead(1.0 / 60.0)
	check(kneel_angle < 0.2 and c.body.pelvis.position.y < c.body.LEG - 0.03 and c.body.model.basis.y.z < -0.9, "at dawn they sink to their knees, then fall on their faces")
	c.queue_free()
	# Far away it is posed every third frame only.
	p.position = at + Vector3(0, 0, 80)
	var idle0: float = bd._idle
	var posed := 0
	for i in 6:
		var before: float = bd._idle
		a._animate(1.0 / 60.0, 1.0)
		posed += 1 if bd._idle != before else 0
	check(posed == 2 and bd._idle - idle0 > 3.9 / 60.0 and bd._idle - idle0 < 6.1 / 60.0, "80 m away its body is posed every third frame (%d of 6), with the time it missed" % posed)
	a.queue_free()
	p.position = keep


## v2.20.1: what hits throw up (effects.gd): surfaces, pooled emitters, marks, Low, feet and shovel.
func _test_effects() -> void:
	var E = load("res://scripts/effects.gd")
	var fx = main.effects
	var b = main.building
	var p = main.player
	var keep: Vector3 = p.position
	fx.quality = 2
	fx.clear()
	check(main.guns.effects == fx and main.melee.effects == fx and main.turrets.effects == fx, "guns, blows and turrets all throw up hit effects")
	# What things are made of.
	b.load_data([])
	var tiers: Array = []
	for i in 4:
		var slot := {"kind": "edge", "cx": 1 + i, "cz": 6, "dir": 0, "level": 0}
		var k: String = b.place("wall", slot, b.evaluate("wall", slot).y, false, i)
		tiers.append(fx.surface_of(b.pieces[k].node))
	check(tiers == ["wood", "metal", "stone", "concrete"], "a piece throws up its material by tier %s" % [tiers])
	var wreck := ""
	var ruin := ""
	for c in main.props.get_children():
		if c.has_meta("surface") and str(c.get_meta("surface")) == "metal":
			wreck = fx.surface_of(c)
		if c.has_meta("surface") and str(c.get_meta("surface")) == "concrete":
			ruin = fx.surface_of(c)
	var m = main.mutants.spawn("walker", keep + Vector3(30, 0, 30))
	m.set_physics_process(false)
	var others := [fx.surface_of(main.props.rocks[0].node), fx.surface_of(main.props.trees[0].node), wreck, ruin,
		fx.surface_of(main.terrain), fx.surface_of(m), fx.surface_of(main.dummy)]
	check(others == ["stone", "wood", "metal", "concrete", "sand", "flesh", "cloth"], "rocks, trees, wrecks, ruins, sand, mutants and the dummy each have their surface %s" % [others])
	# A hit uses the surface's layers, coloured by it.
	var wall: Node3D = b.pieces[b.slot_key({"kind": "edge", "cx": 1, "cz": 6, "dir": 0, "level": 0})].node
	var at: Vector3 = wall.global_position + Vector3(0, 1.2, 0)
	var spark0: int = fx._next.get(E.Layer.SPARK, 0)
	fx.hit_collider(at, Vector3(0, 0, 1), wall)
	var sp = fx._pools[E.Layer.SPLINTER][posmod(fx._next[E.Layer.SPLINTER] - 1, E.POOL)]
	var dust = fx._pools[E.Layer.DUST][posmod(fx._next[E.Layer.DUST] - 1, E.POOL)]
	check(sp.emitting and dust.emitting and sp.global_position.distance_to(at) < 0.01 and sp.color == E.SURFACES.wood.bits
		and fx._next.get(E.Layer.SPARK, 0) == spark0, "a bullet in a wooden wall throws splinters and dust where it hit, no sparks")
	check(fx.mark_count() == 1 and fx._marks[0][0].get_parent() == wall, "it leaves a mark on the wall itself (so it goes with the wall)")
	var mk: Node3D = fx._marks[0][0]
	check(mk.global_transform.basis.z.normalized().dot(Vector3(0, 0, 1)) > 0.99 and (mk.global_position - at).dot(Vector3(0, 0, 1)) > 0.0,
		"the mark faces out of the wall, a hair in front of it")
	fx.hit(at, Vector3(0, 0, 1), "metal", null)
	check(fx._next.get(E.Layer.SPARK, 0) == (spark0 + 1) % E.POOL and fx._pools[E.Layer.SPARK][spark0].emitting, "metal throws sparks")
	var drop0: int = fx._next.get(E.Layer.DROP, 0)
	fx.hit(m.global_position + Vector3(0, 1.4, 0), Vector3(1, 0, 0), "flesh", m)
	check(fx._next.get(E.Layer.DROP, 0) == (drop0 + 1) % E.POOL and fx.mark_count() == 1, "a mutant bleeds and gets no mark (only solid things keep marks)")
	# Pools stay small however long the fight.
	for i in 100:
		fx.hit_collider(at + Vector3(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4), 0), Vector3(0, 0, 1), wall)
	check(fx.pool_size(E.Layer.DUST) == E.POOL and fx.pool_size(E.Layer.SPLINTER) == E.POOL, "100 hits reuse the same %d emitters per kind" % E.POOL)
	check(fx.mark_count() == E.MARKS_MAX[2], "at most %d marks on High (%d)" % [E.MARKS_MAX[2], fx.mark_count()])
	fx.quality = 1
	fx.hit_collider(at, Vector3(0, 0, 1), wall)
	check(fx.mark_count() == E.MARKS_MAX[1] and int(fx._pools[E.Layer.SPLINTER][posmod(fx._next[E.Layer.SPLINTER] - 1, E.POOL)].amount) == int(E.SURFACES.wood.bits_n * 0.6),
		"Medium keeps %d marks and throws fewer bits" % E.MARKS_MAX[1])
	fx._process(E.MARK_LIFE - 1.0)
	var shrunk: float = fx._marks[0][0].basis.get_scale().x
	fx._process(2.0)
	check(shrunk < 0.7 and fx._marks.is_empty(), "old marks shrink away (%.2f) and are gone after %d s" % [shrunk, int(E.MARK_LIFE)])
	# Low: only a few grains, as before.
	fx.quality = 0
	fx.clear()
	var dust_next: int = fx._next[E.Layer.DUST]
	var grain_next: int = fx._next.get(E.Layer.GRAIN, 0)
	fx.hit_collider(at, Vector3(0, 0, 1), wall)
	check(fx._next[E.Layer.DUST] == dust_next and fx._next[E.Layer.GRAIN] == (grain_next + 1) % E.POOL and fx.mark_count() == 0,
		"on Low a hit is only a few grains: no dust, no sparks, no marks")
	# Feet and shovel.
	b.load_data([])
	fx.quality = 2
	p.position = Vector3(6.5, main.terrain.surface_height(6.5, 9.0), 9.0)
	var d0: int = fx._next[E.Layer.DUST]
	var under: String = fx.ground_surface()
	fx.on_footstep(true)
	check(under == "sand" and fx._next[E.Layer.DUST] == (d0 + 1) % E.POOL, "a step on sand kicks up dust (%s)" % under)
	fx.on_landed(2.0)
	check(fx._next[E.Layer.DUST] == (d0 + 1) % E.POOL, "a soft landing kicks up nothing")
	fx.on_landed(9.0)
	check(fx._next[E.Layer.DUST] == (d0 + 2) % E.POOL, "a hard landing kicks up a ring of dust")
	fx.quality = 0
	fx.on_footstep(true)
	check(fx._next[E.Layer.DUST] == (d0 + 2) % E.POOL, "no foot dust on Low")
	fx.quality = 2
	main.terrain.load_data({})
	main.inventory.load_data({})
	main.inventory.add("shovel", 1)
	var g0: int = fx._next[E.Layer.GRAIN]
	var why: String = main.dig_at(Vector3(6.5, 0, 9.0))
	var gp = fx._pools[E.Layer.GRAIN][g0]
	check(why == "" and gp.emitting and gp.color == E.DIG_COLOURS.sand, "a shovel stroke throws a clod of sand (%s)" % why)
	main.terrain.load_data({})
	main.inventory.load_data({})
	m.queue_free()
	fx.clear()
	fx.quality = -1
	p.position = keep


## v2.20.2: fire smoke and embers (fire_look.gd) on fire pits, molotov pools and
## burning nests, and the sandstorm's layers (storm_look.gd).
func _test_fire_storm_look() -> void:
	var FL = load("res://scripts/fire_look.gd")
	var SL = load("res://scripts/storm_look.gd")
	var settings = root.get_node("Settings")
	var q0: int = settings.quality
	settings.quality = 2
	var b = main.building
	b.load_data([])
	# A fire pit: smoke, embers and coals while it burns.
	var slot: Dictionary = b.slot_for("fire_pit", Vector3(3.5, 0, 6.5), 0)
	var k: String = b.place("fire_pit", slot, b.evaluate("fire_pit", slot).y)
	var rec: Dictionary = b.pieces[k]
	var fx = rec.get("fire_fx")
	check(fx != null and fx.get_node_or_null("Smoke") and fx.get_node_or_null("Embers") and fx.get_node_or_null("Coals"),
		"a fire pit has smoke, embers and a bed of coals")
	main.power._process(0.016)
	check(not FL.is_smoking(fx) and not fx.get_node("Embers").emitting and not fx.get_node("Coals").visible, "an unlit fire pit gives off nothing")
	main.inventory.load_data({})
	main.inventory.add("wood", 2)
	main.power.add_wood(k, main.inventory)
	main.power._process(0.016)
	var high_n: int = fx.get_node("Smoke").amount
	check(FL.is_smoking(fx) and fx.get_node("Embers").emitting and fx.get_node("Coals").visible, "a lit fire pit smokes, throws embers and its coals glow")
	check(fx.get_parent() == rec.node and fx.get_parent() != rec.flame, "the smoke sits beside the flames (so it can drift on when they go out)")
	settings.quality = 1
	main.power._process(0.016)
	var mid_n: int = fx.get_node("Smoke").amount
	check(FL.is_smoking(fx) and mid_n < high_n, "Medium gives off less smoke (%d, High %d)" % [mid_n, high_n])
	settings.quality = 0
	main.power._process(0.016)
	check(not FL.is_smoking(fx) and not fx.get_node("Embers").emitting and fx.get_node("Coals").visible, "on Low there is no smoke or embers (the coals stay)")
	settings.quality = 2
	main.power._process(0.016)
	check(FL.is_smoking(fx), "back on High the smoke comes back")
	rec.burn = 0.0
	main.power.tick(0.25)
	main.power._process(0.016)
	check(not rec.flame.visible and not FL.is_smoking(fx) and not fx.get_node("Coals").visible, "a fire pit that burns out stops smoking")
	FL.set_burning(null, true)  # must not crash
	b.load_data([])
	main.inventory.load_data({})
	# A molotov pool: a big column that drifts on for a moment after it goes out.
	var th = main.throwables
	var at: Vector3 = main.player.global_position + Vector3(20, 0, 20)
	at.y = main.terrain.surface_height(at.x, at.z)
	th.ignite(at)
	var f: Dictionary = th.fires.back()
	var pfx = f.get("fx")
	check(pfx != null and FL.is_smoking(pfx) and pfx.get_meta("size") > 1.0, "a molotov's pool of fire sends up a big column of smoke")
	f.left = 0.05
	th._burn(0.1)
	check(not th.fires.has(f) and is_instance_valid(pfx) and pfx.get_parent() == th and not FL.is_smoking(pfx),
		"when the pool burns out, its smoke is left to drift off")
	pfx.queue_free()
	# A burning nest.
	var oa = main.oases
	var ni := -1
	for i in oa.list.size():  # 3 to 5 oases
		if oa.list[i].has_nest:
			ni = i
	if ni >= 0:
		var was: String = oa.list[ni].nest
		oa.list[ni].nest = "alive"
		oa._refresh(ni)
		var nfx = oa._nodes[ni].get("fire_fx")
		var before: bool = FL.is_smoking(nfx)
		oa.burn_nest(ni, true)
		check(nfx != null and not before and FL.is_smoking(nfx), "a burning nest smokes (a living one doesn't)")
		oa.finish_burn(ni)
		check(not FL.is_smoking(nfx), "the burnt-out nest stops smoking")
		oa.list[ni].nest = was
		oa._refresh(ni)
	else:
		check(false, "this world has a nest to burn")
	# The sandstorm's layers.
	var st = SL.new()
	main.add_child(st)
	st.quality = 2
	st.set_strength(0.0)
	check(not st.blowing(), "no storm, nothing blows")
	st.set_strength(0.3)
	var thin: float = st._cloud_mat.albedo_color.a
	check(st.streaks.emitting and st.clouds.emitting and st.skim.emitting, "a storm blows streaks, rolling dust clouds and sand along the ground")
	st.set_strength(1.0)
	check(st._cloud_mat.albedo_color.a > thin + 0.2 and st._streak_mat.albedo_color.a > 0.5, "the dust thickens as the storm builds (%.2f to %.2f)" % [thin, st._cloud_mat.albedo_color.a])
	st.wind = Vector3(0, 0, 1)
	st.follow(Vector3(10, 0, 10))
	check(st.streaks.global_position.z < 10.0 and st.clouds.global_position.z < st.streaks.global_position.z and st.skim.direction.is_equal_approx(Vector3(0, 0, 1)),
		"the layers start upwind of you and blow along the wind")
	st.quality = 1
	st.set_strength(1.0)
	check(st.clouds.amount == SL.CLOUDS[1] and st.skim.amount == SL.SKIM[1] and st.clouds.amount < SL.CLOUDS[2], "Medium rolls fewer clouds and wisps")
	st.quality = 0
	st.set_strength(1.0)
	check(st.streaks.emitting and not st.clouds.emitting and not st.skim.emitting and not st.clouds.visible, "on Low only the streaks blow (as before)")
	st.set_strength(0.1)
	check(not st.blowing(), "at the very edge of a storm nothing blows yet")
	st.queue_free()
	settings.quality = q0


## v2.20.3: screen shake (view_shake.gd): trauma that fades, a punch away from
## the side a blow came from, blasts felt by distance, Brutes rumbling, and the
## Settings slider scaling it all.
## v2.19.1: rubble per material, sized by the piece, pooled, dust, sinking.
func _test_debris() -> void:
	var D = load("res://scripts/debris.gd")
	var b = main.building
	var d = b.debris
	d.quality = 2
	d.clear()
	check(d.effects == main.effects, "rubble throws its bits through the hit effects")
	var kinds: Array = []
	for t in 4:
		kinds.append(D.kind_for("wall", t))
	check(kinds == ["wood", "metal", "stone", "concrete"], "a wall breaks into its tier's rubble %s" % [kinds])
	check(D.kind_for("brick_wall", 0) == "brick" and D.kind_for("glass_window", 0) == "glass" and D.kind_for("sandbags", 0) == "sand" and D.kind_for("generator", 0) == "metal",
		"brick walls into bricks, glass windows into bricks and glass, sandbags into bags, a generator into scrap")
	var wall_size: Vector3 = b.piece_bounds("wall")[0]
	var chest_size: Vector3 = b.piece_bounds("chest")[0]
	var found_size: Vector3 = b.piece_bounds("foundation")[0]
	check(D.chunk_count(found_size, 2) >= D.chunk_count(wall_size, 2) and D.chunk_count(wall_size, 2) > D.chunk_count(chest_size, 2),
		"bigger pieces break into more chunks (foundation %d, wall %d, chest %d)" % [D.chunk_count(found_size, 2), D.chunk_count(wall_size, 2), D.chunk_count(chest_size, 2)])
	check(D.chunk_count(wall_size, 1) < D.chunk_count(wall_size, 2) and D.chunk_count(wall_size, 0) <= 6, "Medium throws fewer, Low at most 6")
	# A wooden wall breaks into planks, a stone one into blocks.
	var at := Transform3D(Basis(), Vector3(60, main.terrain.surface_height(60, 60), 60))
	d.burst("wall", 0, at, b.piece_bounds("wall"))
	var n: int = d.active_count()
	var chunks: Array = d.active_chunks()
	check(n == D.chunk_count(wall_size, 2) and chunks.all(func(c): return c is RigidBody3D and c.is_in_group("debris") and c.visible), "a wooden wall falls apart into %d rigid chunks" % n)
	var mesh_ok := chunks.all(func(c): return (c.get_child(0) as MeshInstance3D).mesh is ArrayMesh)
	var cols := {}
	for c in chunks:
		var m: Mesh = (c.get_child(0) as MeshInstance3D).mesh
		cols[(m.surface_get_material(0) as StandardMaterial3D).albedo_color] = true
	check(mesh_ok and (cols.has(D.COLOURS.plank) or cols.has(D.COLOURS.wood_dark)) and not cols.has(D.COLOURS.metal), "shaped like planks and stubs, in wood colours")
	var longest := 0.0
	for c in chunks:
		var aabb: AABB = (c.get_child(0) as MeshInstance3D).mesh.get_aabb()
		longest = maxf(longest, aabb.size.x * (c.get_child(0) as Node3D).scale.x)
	check(longest > 0.6, "with long boards among them (%.2f m)" % longest)
	var cloud: CPUParticles3D = d._dust.cloud[(d._dust_next.cloud + D.DUST_POOL - 1) % D.DUST_POOL]
	var ring: CPUParticles3D = d._dust.ring[(d._dust_next.ring + D.DUST_POOL - 1) % D.DUST_POOL]
	check(cloud.emitting and ring.emitting and is_equal_approx(cloud.color.r, D.KINDS.wood.dust.r), "with a cloud and a ring of dust in its colour")
	d.clear()
	d.burst("wall", 2, at, b.piece_bounds("wall"))
	cols = {}
	for c in d.active_chunks():
		cols[((c.get_child(0) as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D).albedo_color] = true
	check((cols.has(D.COLOURS.stone) or cols.has(D.COLOURS.stone_dark)) and not cols.has(D.COLOURS.plank), "a stone wall falls into stone blocks")
	d.clear()
	d.burst("brick_wall", 0, at, b.piece_bounds("brick_wall"))
	cols = {}
	for c in d.active_chunks():
		cols[((c.get_child(0) as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D).albedo_color] = true
	check(cols.has(D.COLOURS.brick) or cols.has(D.COLOURS.brick_dark), "a brick wall into bricks")
	# Pooled: a big collapse reuses the oldest chunks, never makes more than the cap.
	d.clear()
	for i in 20:
		d.burst("foundation", 3, at, b.piece_bounds("foundation"))
	check(d.made_count() <= D.MAX_CHUNKS and d.active_count() <= D.MAX_CHUNKS and main.get_tree().get_nodes_in_group("debris").size() <= D.MAX_CHUNKS,
		"20 foundations at once: at most %d chunks ever made (%d)" % [D.MAX_CHUNKS, d.made_count()])
	var made: int = d.made_count()
	d.clear()
	d.burst("wall", 0, at, b.piece_bounds("wall"))
	check(d.made_count() == made, "the next collapse reuses them")
	# Landing: a chunk that was falling fast and stops kicks up a puff.
	var i0: int = d._order[0]
	d._state[i0].vy = -6.0
	(d._chunks[i0] as RigidBody3D).linear_velocity = Vector3.ZERO
	d._physics_process(0.016)
	check(d._state[i0].landed, "a chunk that hits the ground lands with a puff")
	# Lying, then sinking into the sand, then put away.
	for c in d._order:
		d._state[c].age = 99.0
	d._physics_process(0.016)
	check(d.active_count() > 0 and d.active_chunks().all(func(c): return not c.is_in_group("debris") and c.freeze), "after a few seconds the rubble stops and sinks")
	for k in 70:
		d._physics_process(0.016)
	check(d.active_count() == 0 and d.made_count() == made and main.get_tree().get_nodes_in_group("debris").size() == 0, "and is gone into the sand, back in the pool")
	# Low: the old plain boxes, fewer, no dust ring.
	d.quality = 0
	ring.emitting = false
	d.burst("wall", 1, at, b.piece_bounds("wall"))
	cols = {}
	for c in d.active_chunks():
		cols[((c.get_child(0) as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D).albedo_color] = true
	check(d.active_count() <= 6 and cols.size() == 1 and cols.has(D.TIER_COLOURS[1]) and not ring.emitting, "Low: up to 6 plain boxes in the tier's colour and no ground dust (%d)" % d.active_count())
	d.clear()
	d.quality = -1


## v2.19.1 bug: the message when a piece breaks or falls named every wall
## "Wooden wall", whatever it was made of.
func _test_lost_names() -> void:
	var b = main.building
	var hud = main.hud
	b.load_data([])
	var w := {"kind": "edge", "cx": 20, "cz": 20, "dir": 0, "level": 0}
	var k: String = b.place("wall", w, b.evaluate("wall", w).y, false, 1)
	b.damage(k, 999999.0)
	var last = hud.pickups.get_child(hud.pickups.get_child_count() - 1)
	check(last.text == "Scrap metal wall was destroyed!", "a broken scrap wall is named by its material (%s)" % last.text)
	check(last.text != "Wooden wall was destroyed!", "not a wooden one")
	# Four stone walls hold up a stone floor; take the walls away and it falls.
	var walls: Array = []
	for e in [[20, 20, 0], [20, 21, 0], [20, 20, 1], [21, 20, 1]]:
		var es := {"kind": "edge", "cx": e[0], "cz": e[1], "dir": e[2], "level": 0}
		walls.append(b.place("wall", es, b.evaluate("wall", es).y, false, 2))
	var g := {"kind": "cell", "cx": 20, "cz": 20, "dir": 0, "level": 1}
	b.place("floor", g, b.evaluate("floor", g).y, false, 2)
	for wk in walls:
		b.damage(wk, 999999.0)
	var texts: Array = hud.pickups.get_children().map(func(l): return l.text)
	check(texts.has("Stone floor collapsed") and texts.has("Stone wall was destroyed!"), "and so is one that falls %s" % [texts.slice(-3)])
	b.load_data([])
	b.debris.clear()


func _test_view_shake() -> void:
	var VS = load("res://scripts/view_shake.gd")
	var settings = root.get_node("Settings")
	var s0: float = settings.screen_shake
	settings.screen_shake = 1.0
	var dt := 1.0 / 60.0
	var sh = VS.new()
	sh.update(dt, 1.0)
	check(sh.rot == Vector3.ZERO and sh.pos == Vector3.ZERO, "no trauma, no shake")
	sh.add(0.5)
	sh.add(0.5)
	check(is_equal_approx(sh.trauma, 1.0), "trauma adds up (%.2f)" % sh.trauma)
	sh.add(0.3)
	check(sh.trauma <= 1.0, "but never past 1")
	sh.clear()
	for i in 20:
		sh.add(0.15, 0.4)
	check(is_equal_approx(sh.trauma, 0.4), "a fast gun's shake stops at its cap (%.2f)" % sh.trauma)
	sh.add(0.1, 0.3)
	check(is_equal_approx(sh.trauma, 0.4), "a lower cap leaves bigger trauma alone")
	# Big shakes rattle much harder than small ones (trauma squared).
	var peak := func(amount: float) -> float:
		var t = VS.new()
		t.add(amount)
		var most := 0.0
		for i in 20:
			t.update(dt, 1.0)
			most = maxf(most, absf(t.rot.x) + absf(t.rot.y) + absf(t.rot.z))
		return most
	var small: float = peak.call(0.2)
	var big: float = peak.call(1.0)
	check(big > small * 8.0 and big > 0.03 and big < 0.25, "a big shake rattles far more than a small one (%.4f vs %.4f rad)" % [big, small])
	# It fades out by itself.
	sh.clear()
	sh.add(1.0)
	var moved := false
	var last := Vector3.ZERO
	for i in 6:
		sh.update(dt, 1.0)
		moved = moved or not sh.rot.is_equal_approx(last)
		last = sh.rot
	check(moved, "the shake wobbles from frame to frame")
	for i in 45:
		sh.update(dt, 1.0)
	check(sh.trauma == 0.0 and sh.rot.length() < 0.0001, "and is gone within a second (%.3f left)" % sh.trauma)
	# Setting at 0: nothing; at half: half as much.
	sh.add(1.0)
	sh.update(dt, 0.0)
	check(sh.rot == Vector3.ZERO and sh.pos == Vector3.ZERO, "Screen shake at 0% turns it off")
	var a = VS.new()
	var b = VS.new()
	a.add(1.0)
	b.add(1.0)
	a.update(dt, 1.0)
	b.update(dt, 0.5)
	check(b.rot.is_equal_approx(a.rot * 0.5), "at 50% it shakes half as much")
	# A blow throws the view away from its side.
	var r = VS.new()
	r.hit(0.6, PI * 0.5)
	var roll := 0.0
	for i in 6:
		r.update(dt, 1.0)
		roll += r.punch.y
	check(roll > 0.0 and absf(r.punch.x) < absf(r.punch.y), "a blow from the right tips the view to the left (roll %.3f)" % roll)
	var f = VS.new()
	f.hit(0.6, 0.0)
	f.update(dt, 1.0)
	f.update(dt, 1.0)
	check(f.punch.x > 0.0 and absf(f.punch.y) < 0.001, "a blow from ahead snaps the head back")
	for i in 90:
		f.update(dt, 1.0)
	check(f.punch == Vector2.ZERO, "and the punch springs back to rest")
	# The amounts.
	check(VS.blast_amount(0.0, 5.0) >= 1.0 and VS.blast_amount(12.0, 5.0) > 0.1 and VS.blast_amount(26.0, 5.0) == 0.0
		and VS.blast_amount(4.0, 5.0) > VS.blast_amount(8.0, 5.0), "a blast shakes hard close up, a little 12 m off, not at all past 25 m")
	check(VS.landing_amount(5.0) == 0.0 and VS.landing_amount(12.0) > 0.2 and VS.landing_amount(40.0) <= 0.7, "a hop doesn't shake, a long drop does")
	check(VS.gun_amount(0.13, 0.0) > VS.gun_amount(0.035, 0.0) * 1.5 and VS.gun_amount(0.035, 1.0) < VS.gun_amount(0.035, 0.0),
		"a shotgun shakes more than a pistol, aiming steadies it")
	check(VS.crash_amount(3.0) > 0.2 and VS.crash_amount(20.0) == 0.0, "a wall crashing down beside you shakes, far off it doesn't")
	# In the game.
	var p = main.player
	var keep: Vector3 = p.position
	p.shake.clear()
	main.traps.blast_at(p.global_position + Vector3(0, 0, -30), main.traps.MINE_BLAST, "test")
	check(p.shake.trauma == 0.0, "a mine 30 m off isn't felt")
	main.traps.blast_at(p.global_position + Vector3(9, 0, 0), main.traps.MINE_BLAST, "test")
	check(p.shake.trauma > 0.3, "a mine 9 m off shakes you (%.2f)" % p.shake.trauma)
	p.shake.clear()
	var hp: float = main.survival.health
	main._on_player_hit(5.0, p.global_position - p.global_transform.basis.z * 2.0, "brute")
	var brute: float = p.shake.trauma
	p.shake.clear()
	main._on_player_hit(5.0, p.global_position - p.global_transform.basis.z * 2.0, "spitter")
	check(brute >= 0.6 and p.shake.trauma < brute * 0.5, "a Brute's fist shakes you far more than acid (%.2f vs %.2f)" % [brute, p.shake.trauma])
	main.survival.health = hp
	p.knock = Vector3.ZERO
	p.velocity = Vector3.ZERO
	p.position = keep
	# A wall smashed beside you.
	p.shake.clear()
	var bl = main.building
	bl.load_data([])
	var slot := {"kind": "edge", "cx": 1, "cz": 6, "dir": 0, "level": 0}
	var k: String = bl.place("wall", slot, bl.evaluate("wall", slot).y, false)
	var wall_pos: Vector3 = bl.pieces[k].node.global_position
	p.global_position = wall_pos + Vector3(2.5, 0, 0)
	bl.damage(k, 99999.0)
	check(p.shake.trauma > 0.1, "a wall smashed beside you shakes the view (%.2f)" % p.shake.trauma)
	p.position = keep
	bl.load_data([])
	# Brutes rumble while they rush you, not while they stand.
	var m = main.mutants.spawn("brute", p.global_position + Vector3(8, 0, 0))
	m.set_physics_process(false)
	check(VS.rumble_from([m], p.global_position) == 0.0, "a Brute standing near doesn't rumble")
	m.charge_phase = 2
	var near: float = VS.rumble_from([m], p.global_position)
	check(near > 0.2, "a Brute charging 8 m off makes the ground rumble (%.2f)" % near)
	check(VS.rumble_from([m], p.global_position + Vector3(40, 0, 0)) == 0.0, "but not from 40 m")
	m.queue_free()
	# The view: the shake goes on top of the lean and the landing nod, and stops at 0%.
	p.shake.clear()
	p.land_dip = 0.0
	p._dip_speed = 0.0
	p.shake.add(1.0)
	p._update_view(dt, 0.0)
	check(p.camera.rotation.length() > 0.005, "the camera shakes (%.3f rad)" % p.camera.rotation.length())
	settings.screen_shake = 0.0
	p.shake.add(1.0)
	p._update_view(dt, 0.0)
	check(p.camera.rotation.length() < 0.0001 and p.camera.position.length() < 0.05, "at 0% the camera keeps still")
	settings.screen_shake = 1.0
	p.shake.add(1.0)
	main.respawn()
	check(p.shake.trauma == 0.0, "respawning stops the shaking")
	p.position = keep
	p.shake.clear()
	settings.screen_shake = s0


## v2.22.1: graphics presets (Ultra), render scale with FSR on Forward+, the FPS counter.
func _test_presets() -> void:
	var s = root.get_node("Settings")
	var q: int = s.quality
	var rs: float = s.render_scale
	var fps_on: bool = s.show_fps
	var vp := main.get_viewport()
	check(s.QUALITY.size() == 4 and s.QUALITY[3].name == "Ultra", "four presets: Low, Medium, High, Ultra")
	for i in s.QUALITY.size():
		check(str(s.QUALITY[i].get("about", "")).length() > 20, "preset %s says what it does" % s.QUALITY[i].name)
	check(s.fx_for(0) == 0 and s.fx_for(1) == 1 and s.fx_for(2) == 2 and s.fx_for(3) == 2 and s.fx_for(9) == 2, "Ultra uses High's effects (no fourth column in the effect tables)")
	s.set_value("quality", 3)
	check(main.sun.shadow_enabled and main.sun.directional_shadow_max_distance > 200.0 and main.player.camera.far > 1000.0, "ultra: longer shadows and view than high")
	check(vp.msaa_3d == Viewport.MSAA_4X and is_equal_approx(vp.scaling_3d_scale, 1.0), "ultra: 4x anti-aliasing at full resolution")
	check(main.building.debris.level() == 2 and main.effects.level() == 2 and main.events._sand.level() == 2 and load("res://scripts/fire_look.gd").quality() == 2, "on Ultra rubble, hits, storms and fires run at the High level")
	check(main.day_night.env.glow_enabled and main.day_night.env.ssao_enabled, "ultra: glow and SSAO")
	# A preset sets its render scale; the slider changes it after.
	s.set_value("quality", 0)
	check(is_equal_approx(s.render_scale, 0.75) and is_equal_approx(vp.scaling_3d_scale, 0.75), "picking Low sets 75% render scale")
	s.set_value("render_scale", 0.6)
	check(is_equal_approx(vp.scaling_3d_scale, 0.6) and s.quality == 0, "the render scale slider changes it without changing the preset")
	s.set_value("render_scale", 0.1)
	check(is_equal_approx(s.render_scale, 0.5) and is_equal_approx(vp.scaling_3d_scale, 0.5), "render scale stops at 50%")
	s.set_value("render_scale", 7.0)
	check(is_equal_approx(s.render_scale, 1.0), "and at 100%")
	s.set_value("quality", 2)
	check(is_equal_approx(s.render_scale, 1.0), "picking High goes back to full resolution")
	check(s.upscaler_for(0.75, "forward_plus") == Viewport.SCALING_3D_MODE_FSR, "Forward+ scales up with FSR")
	check(s.upscaler_for(0.75, "gl_compatibility") == Viewport.SCALING_3D_MODE_BILINEAR, "Compatibility scales up plainly (it has no FSR)")
	check(s.upscaler_for(1.0, "forward_plus") == Viewport.SCALING_3D_MODE_BILINEAR, "no upscaler at full resolution")
	check(vp.scaling_3d_mode == s.upscaler_for(s.render_scale, s.renderer()), "the viewport uses the right upscaler for this renderer (%s)" % s.renderer())
	check(s.upscaler_name() == "full resolution", "the slider line says full resolution at 100%")
	# The settings page: four preset buttons and the render scale line.
	var col := VBoxContainer.new()
	root.add_child(col)
	load("res://scripts/menu_ui.gd").settings_page(col)
	var presets := 0
	var scale_line := false
	var fps_toggle := false
	for n in col.find_children("*", "", true, false):
		if n is Button and not (n is CheckButton) and n.toggle_mode:
			presets += 1
		if n is Label and n.text.begins_with("Render scale: 100%"):
			scale_line = true
		if n is CheckButton and n.text == "Show FPS":
			fps_toggle = true
	check(presets == 4 and scale_line and fps_toggle, "the settings page has 4 preset buttons (%d), the render scale line and Show FPS" % presets)
	col.queue_free()
	# The FPS counter.
	var fc = s.fps_counter
	s.set_value("show_fps", true)
	check(fc.visible, "Show FPS shows the counter")
	fc.show_numbers(59.6, 21.0)
	check(fc.label.text == "60 FPS  (slowest 21 ms)", "it shows the frame rate and the slowest frame (%s)" % fc.label.text)
	check(fc.colour_for(60.0).g > 0.9 and fc.colour_for(40.0).r > 0.9 and fc.colour_for(40.0).g > 0.7 and fc.colour_for(20.0).g < 0.5, "green when smooth, amber when playable, red when slow")
	s.set_value("show_fps", false)
	check(not fc.visible, "and turning it off hides it")
	s.show_fps = fps_on
	s.set_value("quality", q)
	s.set_value("render_scale", rs)



## v2.22.2: the FPS benchmark's numbers and verdict, and SSAO only asked of Forward+.
func _test_fps_bench() -> void:
	var fb = load("res://tools/fps_bench.gd")
	var times: Array = []
	for i in 99:
		times.append(10.0)
	times.append(50.0)
	var r: Dictionary = fb.summarize(times)
	check(absf(r.avg - 100000.0 / 1040.0) < 0.01 and r.frames == 100, "bench: average FPS is frames over time (%.1f)" % r.avg)
	check(is_equal_approx(r.low, 100.0) and is_equal_approx(r.worst, 50.0), "bench: 1%% low is the frame 99%% beat (%.0f FPS), slowest frame 50 ms" % r.low)
	times.append(40.0)
	check(fb.summarize(times).low < 30.0, "bench: two slow frames in 101 drag the 1% low down")
	check(fb.summarize([]).avg == 0.0, "bench: an empty run gives zeros, no crash")
	var fast := {"avg": 90.0, "low": 60.0}
	var slow := {"avg": 48.0, "low": 30.0}
	var stutter := {"avg": 80.0, "low": 20.0}
	check(fb.recommend([{"preset": 0, "runs": [fast, fast]}, {"preset": 1, "runs": [fast, fast]}, {"preset": 2, "runs": [fast, slow]}, {"preset": 3, "runs": [slow, slow]}]) == 1, "bench: recommends the highest preset smooth in every run")
	check(fb.recommend([{"preset": 0, "runs": [fast, stutter]}]) == -1, "bench: a preset that stutters isn't smooth, even with a high average")
	check(fb.recommend([{"preset": 2, "runs": []}]) == -1, "bench: a preset with no runs isn't recommended")
	var dn = load("res://scripts/day_night.gd")
	check(dn.ssao_for({"ssao": true}, "forward_plus") and not dn.ssao_for({"ssao": true}, "gl_compatibility") and not dn.ssao_for({"ssao": false}, "forward_plus"), "SSAO only on Forward+ (Compatibility warned about it every time)")


## v2.19.3: corpses come to rest on what is under them.
var corpse := {}

## A spot on a dune slope (0.35-0.7 m per m, about the same 1.5 m each way).
func _corpse_slope() -> Dictionary:
	var t = main.terrain
	var best := {}
	for ix in 30:
		for iz in 30:
			var x := -150.0 + ix * 5.0
			var z := -150.0 + iz * 5.0
			var gr := func(px: float, pz: float) -> Vector2:
				return Vector2(t.surface_height(px + 0.5, pz) - t.surface_height(px - 0.5, pz), t.surface_height(px, pz + 0.5) - t.surface_height(px, pz - 0.5))
			var g: Vector2 = gr.call(x, z)
			if g.length() < 0.35 or g.length() > 0.7:
				continue
			var even := true
			for o in [Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
				if (gr.call(x + o.x, z + o.y) - g).length() > 0.12:
					even = false
			if even and (best.is_empty() or g.length() > best.s):
				best = {"p": Vector3(x, t.surface_height(x, z), z), "down": Vector3(-g.x, 0, -g.y).normalized(), "s": g.length()}
	return best


## Head and middle of a lying body over the ground under them (+ above).
func _corpse_gaps(m) -> Vector2:
	var mdl: Node3D = m.body.model
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var out := Vector2.ZERO
	var i := 0
	for h in [1.55, 0.8]:
		var p: Vector3 = mdl.global_transform * Vector3(0, h, 0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 3, 0), p - Vector3(0, 4, 0), 1))
		var gy: float = hit.position.y if hit else main.terrain.surface_height(p.x, p.z)
		out[i] = p.y - 0.12 - gy  # 0.12: about half the body's thickness
		i += 1
	return out


func _start_corpses() -> void:
	var ms = main.mutants
	ms.clear()
	main.building.load_data([])
	var t = main.terrain
	main.player.position = Vector3(0, t.surface_height(0, 60), 60)
	corpse = {"slope": _corpse_slope(), "on": []}
	var sl: Dictionary = corpse.slope
	check(not sl.is_empty(), "the world has a dune slope to die on")
	if sl.is_empty():
		return
	var down: Vector3 = sl.down
	var across := Vector3(-down.z, 0, down.x)
	var k := 0
	for n in ["downhill", "uphill", "across"]:
		var dir: Vector3 = {"downhill": down, "uphill": -down, "across": across}[n]
		var m = ms.spawn("walker", sl.p + across * (k - 1) * 3.0)
		m.take_hit(9999.0, m.global_position + Vector3(0, 1.2, 0), dir, 0.5)
		corpse.on.append([n, m])
		k += 1
	# One on flat sand in the base, where the sand will be dug from under it.
	corpse.dug = ms.spawn("walker", Vector3(12, t.surface_height(12, -14), -14))
	corpse.dug.take_hit(9999.0, corpse.dug.global_position + Vector3(0, 1.2, 0), Vector3.RIGHT, 0.5)
	# A sledgehammer kill: off its feet at once and lifted as it is thrown.
	var sh = ms.spawn("walker", Vector3(-12, t.surface_height(-12, 30), 30))
	var y0: float = sh.global_position.y
	var W = load("res://scripts/melee.gd").WEAPONS
	sh.take_hit(9999.0, sh.global_position + Vector3(0, 1.2, 0), Vector3.RIGHT, W.sledgehammer.knock, 0.0)
	check(sh.velocity.y > 0.5, "a sledgehammer kill lifts the body off its feet (%.1f m/s up)" % sh.velocity.y)
	var soft = ms.spawn("walker", Vector3(-16, t.surface_height(-16, 30), 30))
	soft.take_hit(9999.0, soft.global_position + Vector3(0, 1.2, 0), Vector3.RIGHT, 0.5)
	check(soft.velocity.y <= 0.0 and sh.body._buckle < soft.body._buckle * 0.5 and sh.body._fall_time < soft.body._fall_time,
		"a hard blow knocks it over at once and faster (knees %.2f s vs %.2f s, fall %.2f s vs %.2f s); a soft one doesn't lift it" % [sh.body._buckle, soft.body._buckle, sh.body._fall_time, soft.body._fall_time])
	corpse.sledge = sh
	corpse.sledge_from = sh.global_position


func _check_corpses() -> void:
	if corpse.slope.is_empty():
		return
	var bad := []
	for e in corpse.on:
		var g: Vector2 = _corpse_gaps(e[1])
		if absf(g.x) > 0.3 or absf(g.y) > 0.25:
			bad.append("%s: head %+.2f, middle %+.2f" % [e[0], g.x, g.y])
	check(bad.is_empty(), "on a dune slope (%.2f m per m) corpses lie along the sand, falling uphill, downhill or across, not sticking out of it or into it %s" % [corpse.slope.s, bad])
	var sh = corpse.sledge
	var thrown: float = sh.global_position.distance_to(corpse.sledge_from)
	var gs: Vector2 = _corpse_gaps(sh)
	check(thrown > 0.8 and absf(gs.x) < 0.2, "the sledgehammer threw it %.1f m and it lies flat on the sand (head %+.2f)" % [thrown, gs.x])
	# Now dig the sand out from under the settled one in the base.
	var d = corpse.dug
	corpse.dug_y = d.global_position.y
	var fp: Vector3 = d.global_position
	corpse.cells = []
	for dx in [-1.0, 0.0, 1.0, 2.0]:
		for dz in [-1.0, 0.0, 1.0]:
			for i in 4:
				main.terrain.dig(fp.x + dx, fp.z + dz)
			corpse.cells.append(Vector2(fp.x + dx, fp.z + dz))


func _check_corpse_drop() -> void:
	var d = corpse.get("dug")
	if d == null:
		return
	var p: Vector3 = d.global_position
	var sand: float = main.terrain.surface_height(p.x, p.z)
	var g: Vector2 = _corpse_gaps(d)
	check(corpse.dug_y - p.y > 0.6 and absf(p.y - sand) < 0.15 and absf(g.x) < 0.25,
		"a corpse whose sand is dug away falls into the hole instead of hanging in the air (fell %.2f m, feet %+.2f, head %+.2f)" % [corpse.dug_y - p.y, p.y - sand, g.x])
	for c in corpse.cells:
		for i in 4:
			main.terrain.fill(c.x, c.y)
	main.mutants.clear()


## v2.19.2: rubble that comes down fast hurts. A two-room shed with a floor
## upstairs loses its walls: the floor and the upper walls come down on a walker
## in one room and on you in the other, and dent the foundations they land on.
## A ground wall knocked down beside a second foundation doesn't chip it, and a
## walker 6 m away is untouched.
var rubble := {}

func _start_rubble() -> void:
	var b = main.building
	var t = main.terrain
	b.load_data([])
	b.debris.clear()
	b.debris.quality = 2
	main.mutants.clear()
	main.survival.dead = false
	main.survival.health = 100.0
	var cx := 40
	var cz := 40
	var founds: Array = []
	for c in [[cx, cz], [cx + 1, cz], [cx + 5, cz]]:
		var fs := {"kind": "cell", "cx": c[0], "cz": c[1], "dir": 0, "level": 0}
		founds.append(b.place("foundation", fs, b.evaluate("foundation", fs).y, false, 2))
	var walls: Array = []
	for e in [[cx, cz, 0], [cx, cz + 1, 0], [cx, cz, 1], [cx + 1, cz, 1], [cx + 1, cz, 0], [cx + 1, cz + 1, 0], [cx + 2, cz, 1]]:
		var es := {"kind": "edge", "cx": e[0], "cz": e[1], "dir": e[2], "level": 0}
		walls.append(b.place("wall", es, b.evaluate("wall", es).y, false, 2))
	# Out here (past the base zone) evaluate() gives the sand's height, so the
	# upstairs goes a wall's height over the foundations.
	var up_y: float = b.pieces[founds[0]].y + b.WALL_H
	var ups: Array = []
	for c in [[cx, cz], [cx + 1, cz]]:
		var gs := {"kind": "cell", "cx": c[0], "cz": c[1], "dir": 0, "level": 1}
		ups.append(b.place("floor", gs, up_y, false, 3))
	for e in [[cx, cz, 0], [cx + 1, cz, 0], [cx, cz, 1]]:
		var es := {"kind": "edge", "cx": e[0], "cz": e[1], "dir": e[2], "level": 1}
		ups.append(b.place("wall", es, up_y, false, 3))
	# A lone ground wall on the far foundation (control).
	var ls := {"kind": "edge", "cx": cx + 5, "cz": cz, "dir": 0, "level": 0}
	var lone: String = b.place("wall", ls, b.evaluate("wall", ls).y, false, 2)
	var top: float = b.pieces[founds[0]].y
	var w1 = main.mutants.spawn("walker", Vector3(cx * 2.0 + 1.0, top, cz * 2.0 + 1.0))
	var far = main.mutants.spawn("walker", Vector3(cx * 2.0 + 1.0, t.surface_height(cx * 2.0 + 1.0, cz * 2.0 + 9.0), cz * 2.0 + 9.0))
	w1.global_position.y = top  # spawn puts it on the sand, under the foundation
	for m in [w1, far]:
		m.set_physics_process(false)
		m.rotation.y = 0.0
	main.player.global_position = Vector3(cx * 2.0 + 3.0, top, cz * 2.0 + 1.0)
	main.player.velocity = Vector3.ZERO
	rubble = {"founds": founds, "ups": ups, "lone": lone, "w1": w1, "far": far,
		"full": [b.pieces[founds[0]].hp, b.pieces[founds[1]].hp, b.pieces[founds[2]].hp]}
	rubble.walls = walls
	check(ups.all(func(k): return k != "") and walls.all(func(k): return k != "") and lone != "", "a shed with a concrete floor and walls upstairs stands")


## A few frames later (the walkers are in the physics world by then).
func _drop_rubble() -> void:
	var b = main.building
	var ups: Array = rubble.ups
	var walls: Array = rubble.walls
	var lone: String = rubble.lone
	main.player.global_position = Vector3(83.0, b.pieces[rubble.founds[0]].y, 81.0)
	b.damage(lone, 999999.0)
	# The ground walls are taken away whole (no rubble of their own, so the
	# upstairs' rubble is all that falls), then the upstairs comes down.
	for k in walls:
		b.remove(k)
	b.collapse_unsupported()
	check(ups.all(func(k): return not b.pieces.has(k)), "knocking out its walls brings the upper floor down")


func _check_rubble() -> void:
	var b = main.building
	var w1 = rubble.w1
	var far = rubble.far
	var f: Array = rubble.founds
	check(w1.health < 100.0, "falling rubble hurts the walker under it (%.0f left)" % w1.health)
	check(main.survival.health < 94.0 and main.survival.health > 40.0, "and you, but not to death (%.0f left)" % main.survival.health)
	check(far.health >= 100.0, "a walker 8 m away is untouched (%.0f)" % far.health)
	var dented: bool = b.pieces[f[0]].hp < rubble.full[0] or b.pieces[f[1]].hp < rubble.full[1]
	check(dented, "the upstairs rubble dents the foundations it lands on (%.0f, %.0f of %.0f)" % [b.pieces[f[0]].hp, b.pieces[f[1]].hp, rubble.full[0]])
	check(is_equal_approx(b.pieces[f[2]].hp, rubble.full[2]), "a ground wall falling doesn't chip the foundation it stood on (%.0f)" % b.pieces[f[2]].hp)
	# Each chunk hits a body once, and slow rubble is harmless.
	var d = b.debris
	d.clear()
	var at := Transform3D(Basis(), far.global_position + Vector3(0, 0.3, 0))
	var hp0: float = far.health
	d.burst("wall", 0, at, [Vector3(0.3, 0.3, 0.3), Vector3.ZERO])
	for i in 3:
		d._physics_process(0.016)
	var i0: int = d._order[0]
	var ch: RigidBody3D = d._chunks[i0]
	ch.global_position = far.global_position + Vector3(0, 1.0, 0)
	ch.linear_velocity = Vector3(1.5, 0, 0)
	d._state[i0].pv = ch.linear_velocity
	d._state[i0].age = 1.0
	d._physics_process(0.016)
	check(is_equal_approx(far.health, hp0), "rubble bursting out or rolling slowly does no harm (%.0f)" % far.health)
	ch.global_position = far.global_position + Vector3(0, 1.0, 0)
	d._strike(ch, d._state[i0], Vector3(0, -8.0, 0))
	var once: float = far.health
	d._strike(ch, d._state[i0], Vector3(0, -8.0, 0))
	check(once < hp0 and is_equal_approx(far.health, once), "a fast chunk hits a walker once (%.0f -> %.0f -> %.0f)" % [hp0, once, far.health])
	d.clear()
	# A wall breaking upstairs doesn't crush a walker in the room under the
	# floor it stood on, which still stands.
	b.load_data([])
	main.mutants.clear()
	var fs := {"kind": "cell", "cx": 50, "cz": 50, "dir": 0, "level": 0}
	b.place("foundation", fs, b.evaluate("foundation", fs).y, false, 2)
	for e in [[50, 50, 0], [50, 51, 0], [50, 50, 1], [51, 50, 1]]:
		var es := {"kind": "edge", "cx": e[0], "cz": e[1], "dir": e[2], "level": 0}
		b.place("wall", es, b.evaluate("wall", es).y, false, 2)
	var up_y: float = b.foundation_top(50, 50) + b.WALL_H
	var gs := {"kind": "cell", "cx": 50, "cz": 50, "dir": 0, "level": 1}
	var fl: String = b.place("floor", gs, up_y, false, 3)
	var us := {"kind": "edge", "cx": 50, "cz": 50, "dir": 0, "level": 1}
	var uw: String = b.place("wall", us, up_y, false, 3)
	var inside = main.mutants.spawn("walker", Vector3(101, 0, 100.5))
	inside.global_position.y = b.foundation_top(50, 50)
	inside.set_physics_process(false)
	rubble.inside = inside
	rubble.uw = uw
	rubble.fl = fl


## The walker is in the physics world now: break the wall upstairs, then the floor.
func _check_crush() -> void:
	var b = main.building
	var d = b.debris
	var inside = rubble.inside
	var uw: String = rubble.uw
	var fl: String = rubble.fl
	b.damage(uw, 999999.0)
	check(not b.pieces.has(uw) and b.pieces.has(fl) and is_equal_approx(inside.health, 100.0), "a wall breaking upstairs doesn't crush a walker under the floor that still stands (%.0f)" % inside.health)
	# Take that floor's walls away: the floor comes down on it.
	for k in b.pieces.keys():
		if b.pieces.has(k) and b.pieces[k].type == "wall":
			b.remove(k)
	b.collapse_unsupported()
	check(not b.pieces.has(fl) and inside.health <= 100.0 - d.CRUSH[3] + 0.01, "but a concrete floor coming down hits it at once for %.0f (%.0f left)" % [d.CRUSH[3], inside.health])
	d.clear()
	# v2.23.5: a heavy chunk from upstairs only knocks pieces near where it fell
	# from. One shot sideways out of a piece it started in (the flaky rubble
	# test's 20 hp chip on a foundation 6 m away) flies past them harmlessly.
	var fk: String = ""
	for k in b.pieces:
		if b.pieces[k].type == "foundation":
			fk = k
	var top: float = b.foundation_top(50, 50)
	var far_hit := _smash_from(fk, Vector3(101.0 + d.SMASH_SPREAD + 3.0, top + 3.5, 101.0), Vector3(12.0, -4.0, 0.0))
	check(fk != "" and far_hit == 0.0, "a chunk thrown sideways from %.0f m away doesn't chip a foundation (%.0f hp off)" % [d.SMASH_SPREAD + 3.0, far_hit])
	var near_hit := _smash_from(fk, Vector3(101.0, top + 3.5, 101.0), Vector3(0.0, -8.0, 0.0))
	check(near_hit > 0.0, "one falling straight down onto it still does (%.0f hp off)" % near_hit)
	d.clear()
	d.quality = -1
	b.load_data([])
	main.mutants.clear()
	main.survival.health = 100.0


## A heavy chunk from a piece upstairs that burst at `from` arrives just over
## the foundation `key` (x 101, z 101) moving at v: hit points it takes off.
func _smash_from(key: String, from: Vector3, v: Vector3) -> float:
	var b = main.building
	var d = b.debris
	if key == "":
		return -1.0
	d.clear()
	var hp0: float = b.pieces[key].hp
	d.burst("wall", 3, Transform3D(Basis(), from), [Vector3(0.3, 0.3, 0.3), Vector3.ZERO])
	var i0: int = d._order[0]
	var ch: RigidBody3D = d._chunks[i0]
	var st: Dictionary = d._state[i0]
	ch.mass = 12.0
	ch.global_position = Vector3(101.0, b.foundation_top(50, 50) + 0.2, 101.0)
	st.high = true
	st.age = 1.0
	st.start_y = from.y
	d._strike(ch, st, v)
	d._apply_smashes()
	return hp0 - float(b.pieces[key].hp) if b.pieces.has(key) else hp0


## v2.17: the stuck check and the wall following (no physics: a fake probe).
func _test_unstuck_maths() -> void:
	var U = load("res://scripts/unstuck.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# A wall along x = 1 (east of the mutant at 0,0): anything with x > 0.4 is blocked.
	var wall_east := func(d: Vector3, dist: float) -> bool: return d.normalized().x * dist < 0.4
	var h: Vector3 = U.sweep(Vector3(0, 0, -1), -1.0, wall_east)
	check(h.x <= 0.01 and h.z < -0.4, "wall following with the wall on its right walks along it, not into it (%s)" % str(h.snapped(Vector3.ONE * 0.01)))
	var boxed := func(_d: Vector3, _dist: float) -> bool: return false
	check(U.sweep(Vector3(0, 0, -1), 1.0, boxed).is_equal_approx(Vector3(0, 0, 1)), "boxed in all round: it backs out")
	var open := func(_d: Vector3, _dist: float) -> bool: return true
	var bend: Vector3 = U.sweep(Vector3(0, 0, -1), 1.0, open)
	check(absf(bend.angle_to(Vector3(0, 0, -1)) - PI / 4.0) < 0.01, "round the end of a wall it bends 45 deg, it doesn't spin on the spot")
	# Pushing into something with the goal straight ahead: a detour after about 1.25 s.
	var u = U.new()
	var blocked_ahead := func(d: Vector3, _dist: float) -> bool: return d.normalized().z > -0.5
	var goal := Vector3(0, 0, -10)
	var t := 0.0
	var dir := Vector3(0, 0, -1)
	while not u.active and t < 3.0:
		dir = u.steer(0.05, Vector3.ZERO, Vector3(0, 0, -1), goal, INF, blocked_ahead, rng)
		t += 0.05
	check(u.active and t > 1.0 and t < 1.8, "no closer with something in front: it starts walking round it (after %.2f s)" % t)
	check(dir.z > -0.5, "and heads off along it, not into it (%s)" % str(dir.snapped(Vector3.ONE * 0.01)))
	# Closer than where it got stuck and the way is open: back to its own way.
	var back: Vector3 = u.steer(0.05, Vector3(0, 0, -5), Vector3(0, 0, -1), goal, INF, open, rng)
	check(not u.active and back.is_equal_approx(Vector3(0, 0, -1)), "past it and closer to its goal, it leaves the wall")
	# Walking freely (getting closer) never starts a detour, even next to a wall.
	var u2 = U.new()
	var pos := Vector3.ZERO
	for i in 80:
		u2.steer(0.05, pos, Vector3(0, 0, -1), goal, INF, blocked_ahead, rng)
		pos.z -= 0.05
	check(u2.detours == 0, "a mutant that keeps getting closer is never taken for stuck")
	# Not getting closer but nothing in front (you walked away from it): no detour.
	var u3 = U.new()
	for i in 80:
		u3.steer(0.05, Vector3.ZERO, Vector3(0, 0, -1), goal, INF, open, rng)
	check(u3.detours == 0, "no closer with the way open (its goal moved) is not stuck")
	# On a nav path: first it asks the nav to lead round the spot (twice), then it walks round.
	var u4 = U.new()
	var asks := 0
	t = 0.0
	while not u4.active and t < 10.0:
		u4.steer(0.05, Vector3.ZERO, Vector3(0, 0, -1), goal, 12.0, blocked_ahead, rng)
		if u4.block_ahead:
			u4.block_ahead = false
			asks += 1
		t += 0.05
	check(asks == U.PATH_TRIES and u4.active, "on a nav path it asks for a way round %d times, then walks round (%d asks, %.1f s)" % [U.PATH_TRIES, asks, t])
	# Both sides tried and still stuck: it rests from detours for a while.
	var u5 = U.new()
	t = 0.0
	while t < 30.0 and u5._rest <= 0.0:
		u5.steer(0.05, Vector3.ZERO, Vector3(0, 0, -1), goal, INF, blocked_ahead, rng)
		t += 0.05
	check(not u5.active and u5._rest > 0.0 and t > U.DETOUR_MAX * 2.0, "a detour that gets nowhere on either side gives up for a while (after %.0f s)" % t)


## v2.17: the nav learns where mutants got stuck, and keeps clear of an open gate's leaf.
func _test_nav_blocks() -> void:
	var nav = main.nav
	var b = main.building
	b.load_data([])
	nav.blocked.clear()
	nav.rebuild_map()
	var c: Vector2i = nav.cell_of(4.5, 7.5)
	var ci: int = c.y * nav.n + c.x
	var before: float = nav.cell_cost[ci]
	check(nav.block(Vector3(4.5, 0, 7.5)) and nav.map_stale(), "a stuck spot is marked on the nav map and the map is redone")
	nav.rebuild_map()
	check(nav.cell_cost[ci] >= before + nav.BLOCK_COST - 0.01, "that cell costs more, so paths go round it (%.0f)" % nav.cell_cost[ci])
	check(not nav.block(Vector3(5000, 0, 5000)), "a spot outside the nav grid isn't marked")
	nav.blocked[ci] = 0.01
	nav._physics_process(0.02)
	nav.rebuild_map()
	check(not nav.blocked.has(ci) and is_equal_approx(nav.cell_cost[ci], before), "the mark wears off after a while")
	for i in nav.BLOCK_MAX + 5:
		nav.block(Vector3(-20.5 + (i % 40), 0, -20.5 + int(i / 40)))
	check(nav.blocked.size() == nav.BLOCK_MAX, "at most %d marks at once (%d)" % [nav.BLOCK_MAX, nav.blocked.size()])
	nav.blocked.clear()
	# An open gate: the leaf swings out in front of the doorway's hinge side.
	for t in b.PIECES:
		main.shop.unlocked[t] = true
	var slot := {"kind": "edge", "cx": 0, "cz": 3, "dir": 0, "level": 0}
	var gk: String = b.place("doorway", slot, b.evaluate("doorway", slot).y, true)
	nav.rebuild_map()
	var leaf: Vector3 = b.pieces[gk].hinge.global_position
	var out: Vector3 = b.pieces[gk].node.global_transform.basis.z.normalized()
	var lc: Vector2i = nav.cell_of(leaf.x + out.x * 0.6, leaf.z + out.z * 0.6)
	var mid: Vector3 = b.slot_center(slot) + out * 0.6
	var mc: Vector2i = nav.cell_of(mid.x + 0.3, mid.z)
	check(nav.cell_cost[lc.y * nav.n + lc.x] > 0.0, "the cells the open leaf stands in are dear")
	check(nav.cell_cost[mc.y * nav.n + mc.x] == 0.0, "the way in through the open half of the doorway is not")
	b.set_gate(gk, false)
	nav.rebuild_map()
	check(nav.cell_cost[lc.y * nav.n + lc.x] == 0.0, "a shut gate has no leaf sticking out")
	b.load_data([])
	nav.rebuild_map()


## v2.17: a wave walker comes at you out in the desert, behind a U of rock slabs
## that opens towards it, so it walks into the pocket. Before v2.17 it pushed
## into the back of the U for good.
func _start_pocket() -> void:
	var player = main.player
	main.mutants.clear()
	var c := _crowd_spot(80, 80)
	var slabs: Array = []
	for d in [[Vector3(0, 0, 2), Vector3(5, 2.6, 0.6)], [Vector3(-2.2, 0, 3.6), Vector3(0.6, 2.6, 3.4)], [Vector3(2.2, 0, 3.6), Vector3(0.6, 2.6, 3.4)]]:
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = d[1]
		col.shape = box
		body.add_child(col)
		main.add_child(body)
		body.global_position = c + d[0] + Vector3(0, d[1].y * 0.5 - 0.3, 0)
		slabs.append(body)
	player.position = c + Vector3(0, 0.2, 0)
	player.velocity = Vector3.ZERO
	var w = main.mutants.spawn("walker", c + Vector3(0.3, 0, 12))
	w.make_hunter(player.position, player.position)
	# A Brute standing at the outside corner of two walls (checked with the pocket).
	var b = main.building
	b.load_data([])
	for t2 in b.PIECES:
		main.shop.unlocked[t2] = true
	var ws := {"kind": "edge", "cx": 4, "cz": 4, "dir": 0, "level": 0}
	var wk: String = b.place("wall", ws, b.evaluate("wall", ws).y)
	var ws2 := {"kind": "edge", "cx": 4, "cz": 4, "dir": 1, "level": 0}
	b.place("wall", ws2, b.evaluate("wall", ws2).y)
	var brute = main.mutants.spawn("brute", Vector3(7.3, 0, 7.3))
	brute.set_physics_process(false)
	crowd = {"kind": "pocket", "walker": w, "slabs": slabs, "brute": brute, "wall": wk}


func _check_pocket() -> void:
	var w = crowd.walker
	var p: Vector3 = main.player.global_position
	var d := Vector2(p.x - w.global_position.x, p.z - w.global_position.z).length()
	check(is_instance_valid(w) and w.swings > 0, "a walker that walks into a dead end of rocks finds its way round to you (%.1f m from you after 16 s, %d swings, %d detours)" % [d, w.swings, w.unstuck.detours])
	check(w.unstuck.detours >= 1, "it noticed it was stuck and went round")
	# A Brute stuck at a corner (no path to follow) finds the piece in front of it to wreck.
	var key: String = crowd.brute._piece_near(Vector3(1, 0, 1).normalized())
	check(key != "" and main.building.pieces.has(key), "a Brute stuck at the corner of two walls finds a wall right in front of it to wreck (%s)" % key)
	check(crowd.brute._piece_near(Vector3(-1, 0, -1).normalized()) == "", "but not behind it")
	main.building.load_data([])
	for sl in crowd.slabs:
		sl.queue_free()
	main.mutants.clear()
	main.survival.health = 100.0
