extends CanvasLayer
## Esc menu: resume, save, load, settings, main menu, quit to desktop.
## Pages are rebuilt each time they open so save slots are always current.

const UI = preload("res://scripts/menu_ui.gd")

var _root: Control
var _col: VBoxContainer
var _page := "main"
var _shot: Image  # the game frame from just before the menu opened
var _dim: ColorRect

const CONTROLS := [
	["W A S D", "Move"], ["Shift", "Sprint"], ["Space", "Jump"], ["Ctrl / C", "Crouch (quieter)"],
	["Left click", "Swing, shoot, build (drag for a line), hammer, dig"], ["Right click", "Aim; hammer: demolish; shovel: fill; build: undo"],
	["R", "Reload; turn piece; hammer: repair nearby; lock a metal door"], ["G", "Build mode: move a piece; hammer: upgrade all like it nearby"], ["Z / X", "Build mode: turn the piece (objects 15°)"], ["T", "Build mode: blueprint menu (T again: single pieces)"], ["E", "Search, open, use"], ["Tab", "Inventory: weapons & tools"], ["I", "Inventory: resources"],
	["1-9, wheel", "Hotbar (build mode: piece)"], ["F", "Eat, drink, bandage, medkit, wear backpack"], ["Q", "Drop stack"],
	["B", "Build mode"], ["M", "Map"], ["J", "Base status: machines, defences and why they are idle"], ["L (on J)", "Load turrets and fuel generators near you"], ["F5 / F9", "Quicksave / quickload"], ["F11", "Fullscreen"],
]


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_dim = ColorRect.new()
	_dim.color = Color(0.05, 0.03, 0.02, 0.6)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_dim)
	_col = UI.panel(_root, 560.0)
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause"):
		return
	if not is_open():
		open()
	elif _page != "main":
		show_page("main")
	else:
		resume()
	get_viewport().set_input_as_handled()


func open() -> void:
	if DisplayServer.get_name() != "headless":
		_shot = get_viewport().get_texture().get_image()
	get_tree().paused = true
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show_page("main")
	UI.pop_in(_col, _dim)


func resume() -> void:
	get_tree().paused = false
	_root.visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func show_page(page: String) -> void:
	_page = page
	UI.clear(_col)
	match page:
		"main":
			UI.title(_col, "PAUSED", 34)
			UI.button(_col, "Resume", resume)
			UI.button(_col, "Save game", func(): show_page("save"))
			UI.button(_col, "Load game", func(): show_page("load"), Game.has_any_save())
			UI.button(_col, "Settings", func(): show_page("settings"))
			UI.button(_col, "Controls", func(): show_page("controls"))
			UI.button(_col, "Main menu", Game.go_to_title)
			UI.button(_col, "Quit to desktop", Game.quit_to_desktop)
			UI.note(_col, "Main menu and Quit autosave your game.\nF5 quicksave   F9 quickload\nDifficulty: %s" % Game.DIFFICULTIES[Game.difficulty].name)
		"save":
			UI.title(_col, "SAVE GAME", 28)
			UI.slot_list(_col, "save", func(slot: String):
				Game.save_game(slot, _shot)
				show_page("saved"))
			UI.button(_col, "Back", func(): show_page("main"))
		"saved":
			UI.title(_col, "Game saved", 28)
			UI.button(_col, "Resume", resume)
			UI.button(_col, "Back", func(): show_page("main"))
		"load":
			UI.title(_col, "LOAD GAME", 28)
			UI.note(_col, "Unsaved progress will be lost.")
			UI.slot_list(_col, "load", func(slot: String): Game.load_game(slot))
			UI.button(_col, "Back", func(): show_page("main"))
		"controls":
			UI.title(_col, "CONTROLS", 28)
			var grid := GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 24)
			grid.add_theme_constant_override("v_separation", 3)
			_col.add_child(grid)
			for row in CONTROLS:
				for i in 2:
					var l := Label.new()
					l.text = row[i]
					l.add_theme_font_size_override("font_size", 15)
					if i == 0:
						l.add_theme_color_override("font_color", UI.ACCENT)
					grid.add_child(l)
			UI.button(_col, "Back", func(): show_page("main"))
		"settings":
			UI.title(_col, "SETTINGS", 28)
			UI.settings_page(_col)
			UI.button(_col, "Back", func(): show_page("main"))
	UI.animate_page(_col)
