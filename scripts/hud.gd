extends CanvasLayer
## On-screen info: crosshair, compass, distance to base, stamina, controls help.

const Items = preload("res://scripts/items.gd")
const ItemIcon = preload("res://scripts/item_icon.gd")
const BaseStatus = preload("res://scripts/base_status.gd")
const GuideMarker = preload("res://scripts/guide_marker.gd")
const GuideBeep = preload("res://scripts/guide_beep.gd")
const NeedBar = preload("res://scripts/need_bar.gd")
const PickupFeed = preload("res://scripts/pickup_feed.gd")
const PromptCard = preload("res://scripts/prompt_card.gd")
const BuildCard = preload("res://scripts/build_card.gd")
const KeyStrip = preload("res://scripts/key_strip.gd")
## v2.23.6: the controls help shown for the first seconds of a game, as key caps.
const HELP_KEYS := "[WASD] move  [Shift] sprint  [Space] jump  [Ctrl] crouch  [E] use  [LMB] attack  [RMB] aim  [R] reload  [Tab] gear  [I] resources  [Q] drop  [F] eat  [M] map  [J] status  [B] build  [F5] save"
const HELP_TIME := 12.0
const DIRS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

var player: Node
var base_position := Vector3.ZERO
var compass: Label
var base_label: Label
var stamina_bar: ProgressBar
var help: Control  # KeyStrip (v2.23.6: key caps that wrap to the screen)
var clock: Label
var banner: Label
var day_night  # DayNight
var waves  # Waves
var guns  # Guns
var shop  # Shop
var livable  # Livable: green % and the livable score (v1.17)
var events  # Events: sandstorms, raids and the Behemoth (v2.3)
var hint_box: PanelContainer
var _hint_label: Label
var _hint_queue: Array = []
var _hint_time := 0.0
var ammo_label: Label
var ammo_pips: Control      # v2.10.8: a pip per round in the magazine, reload bar, SEMI / AUTO
var gun_cross: Control      # v2.10.8: four ticks round the aim point that open with the spread
var _pip_flash := 0.0       # the newest spent pip glows for a moment
var _last_loaded := -1
var scope: Control
var _cross: Label
var summary: PanelContainer
var _summary_lines: VBoxContainer
var _summary_time := 0.0
var prompt: Control  # PromptCard (v2.23.3: key caps, fades in and out, glides between targets)
var hitmarker: Label
var damage_vignette: TextureRect
var damage_arrow: Control
var pickups: Control  # PickupFeed (v2.23.2: cards that slide in, icons, merged gains)
var inventory  # Inventory
var survival  # Survival
var _need_bars: Array = []  # NeedBar (v2.23.1: a trail on a loss, a shine on a gain)
var _needs_snapped := false
var heat_label: Label
var build_card: Control  # BuildCard (v2.23.6: build mode as a card with key caps)
var hotbar: HBoxContainer
var _hotbar_icons: Array = []
var _hotbar_panels: Array[Panel] = []
var _slot_style: StyleBoxFlat
var _slot_selected_style: StyleBoxFlat
## v2.23.1: hotbar slots grow when picked and bump when what's in them grows.
const SLOT_PICKED_SCALE := 1.08
const SLOT_POP := 0.16      # extra scale right after a pick or a pickup
var _slot_scale: Array[float] = []
var _slot_pop: Array[float] = []
var _slot_last: Array = []   # [id, count] per slot, to see a stack grow
var _last_selected := -1
var _banner_time := 0.0
var warning: Label          # v2.9.4: the dusk warning about defences that aren't ready
var _warning_time := 0.0
var guide: Label            # v2.9.9: "Fix next: ..." under the compass from the siren to nightfall
var _guide_source: Callable # returns base_status.dusk_targets()
var _guide_on := false
var _guide_targets: Array = []
var _guide_refresh := 0.0
var _guide_done_time := 0.0 # the green "all ready" line fades out
var guide_manual := false   # v2.9.10: started with K on the J page (any time, not ended by nightfall)
var marker: Node3D          # v2.9.11: the floating ! over the piece the guide points to (guide_marker.gd)
var beeper: Node            # v2.9.13: beep when the guide moves on, chime when all is fixed (guide_beep.gd)
var _guide_last: Dictionary = {}  # v2.9.13: the piece the line named last ({} before the first)
var _guide_seen: Dictionary = {}  # v2.9.14: spots the guide has listed (base_status.count_fixed())
var guide_fixed := 0              # v2.9.14: pieces fixed since the guide started
var guide_kind := ""              # v2.9.17: "spare" while K guides you to the spare sprinklers, else ""


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var cross := _label("+", 26)
	_cross = cross
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cross.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cross.size = Vector2(40, 40)
	cross.position = -cross.size / 2
	root.add_child(cross)

	hitmarker = _label("X", 30)
	hitmarker.set_anchors_preset(Control.PRESET_CENTER)
	hitmarker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hitmarker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hitmarker.size = Vector2(40, 40)
	hitmarker.position = -hitmarker.size / 2
	hitmarker.modulate.a = 0.0
	root.add_child(hitmarker)

	_build_damage(root)
	ammo_label = _label("", 26)
	ammo_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.size = Vector2(460, 40)  # "Double-barrel shotgun  2 / 22" fits
	ammo_label.position = Vector2(-480, -150)
	root.add_child(ammo_label)
	ammo_pips = Control.new()
	ammo_pips.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_pips.size = Vector2(300, 26)
	ammo_pips.position = Vector2(-320, -178)
	ammo_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_pips.visible = false
	ammo_pips.draw.connect(_draw_pips)
	root.add_child(ammo_pips)
	gun_cross = Control.new()
	gun_cross.set_anchors_preset(Control.PRESET_FULL_RECT)
	gun_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gun_cross.visible = false
	gun_cross.draw.connect(_draw_gun_cross)
	root.add_child(gun_cross)
	scope = Control.new()
	scope.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scope.visible = false
	scope.draw.connect(_draw_scope)
	root.add_child(scope)
	root.move_child(scope, 0)
	_build_summary(root)
	hint_box = PanelContainer.new()
	var hs := StyleBoxFlat.new()
	hs.bg_color = Color(0.1, 0.07, 0.04, 0.8)
	hs.border_color = Color(0.95, 0.75, 0.4, 0.9)
	hs.set_border_width_all(1)
	hs.border_width_left = 4
	hs.set_corner_radius_all(4)
	hs.set_content_margin_all(12)
	hint_box.add_theme_stylebox_override("panel", hs)
	hint_box.position = Vector2(20, 52)
	hint_box.custom_minimum_size = Vector2(400, 0)
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_box.visible = false
	root.add_child(hint_box)
	_hint_label = _label("", 17)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.custom_minimum_size = Vector2(376, 0)
	hint_box.add_child(_hint_label)

	var title := _label("DESERT FORTRESS  v%s" % ProjectSettings.get_setting("application/config/version", ""), 18)
	title.position = Vector2(20, 16)
	root.add_child(title)

	compass = _label("N", 24)
	compass.set_anchors_preset(Control.PRESET_CENTER_TOP)
	compass.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	compass.size = Vector2(240, 34)
	compass.position = Vector2(-120, 14)
	root.add_child(compass)

	base_label = _label("", 16)
	base_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	base_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	base_label.size = Vector2(300, 24)
	base_label.position = Vector2(-150, 48)
	root.add_child(base_label)

	guide = _label("", 18)
	guide.set_anchors_preset(Control.PRESET_CENTER_TOP)
	guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide.size = Vector2(800, 26)
	guide.position = Vector2(-400, 74)
	guide.visible = false
	root.add_child(guide)
	# A Node3D under the HUD still draws in the game's 3D world (same viewport).
	marker = GuideMarker.new()
	marker.name = "GuideMarker"
	add_child(marker)
	beeper = GuideBeep.new()
	beeper.name = "GuideBeep"
	add_child(beeper)

	stamina_bar = ProgressBar.new()
	stamina_bar.show_percentage = false
	stamina_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	stamina_bar.size = Vector2(260, 10)
	stamina_bar.position = Vector2(-130, -40)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.95, 0.80, 0.45)
	stamina_bar.add_theme_stylebox_override("background", bg)
	stamina_bar.add_theme_stylebox_override("fill", fill)
	root.add_child(stamina_bar)

	help = KeyStrip.new()
	help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help.position = Vector2(KeyStrip.MARGIN, -8)
	help.size = Vector2.ZERO
	root.add_child(help)
	help.show_keys(HELP_KEYS, HELP_TIME)

	clock = _label("Day 1  09:00", 20)
	clock.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock.size = Vector2(320, 60)
	clock.position = Vector2(-340, 14)
	root.add_child(clock)

	prompt = PromptCard.new()
	prompt.set_anchors_preset(Control.PRESET_CENTER)
	prompt.size = Vector2.ZERO
	root.add_child(prompt)
	prompt.set_base_y(34.0)

	pickups = PickupFeed.new()
	pickups.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	pickups.size = Vector2(300, 260)
	pickups.position = Vector2(-320, -40)
	root.add_child(pickups)

	_build_hotbar(root)
	_build_needs(root)

	build_card = BuildCard.new()
	build_card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	build_card.base_y = -116.0  # its bottom edge just above the hotbar; it grows upwards
	root.add_child(build_card)

	banner = _label("", 34)
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.size = Vector2(1000, 50)
	banner.position = Vector2(-500, 150)
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner.modulate.a = 0.0
	root.add_child(banner)

	warning = _label("", 24)
	warning.set_anchors_preset(Control.PRESET_CENTER_TOP)
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning.size = Vector2(1000, 40)
	warning.position = Vector2(-500, 250)
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	warning.add_theme_color_override("font_outline_color", Color(0.15, 0.02, 0.0, 0.9))
	warning.add_theme_constant_override("outline_size", 6)
	warning.modulate.a = 0.0
	root.add_child(warning)

	if day_night:
		day_night.dusk_started.connect(func(_d): show_banner("The sun is setting. Night is coming."))
		day_night.night_started.connect(func(d): show_banner("Night %d" % d))
		day_night.day_started.connect(func(d): show_banner("Day %d" % d))

	if player and player.has_signal("stamina_changed"):
		player.stamina_changed.connect(_on_stamina_changed)


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1, 0.97, 0.9))
	l.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.03))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _process(delta: float) -> void:
	_update_needs()
	step_hotbar(delta)
	_update_ammo()
	if player == null:
		return
	var deg: float = player.heading_degrees()
	var dir: String = DIRS[int(round(deg / 45.0)) % 8]
	compass.text = "%s  %03d°" % [dir, int(deg)]
	var to_base: Vector3 = base_position - player.global_position
	to_base.y = 0
	var dist := to_base.length()
	if dist < 25.0:
		base_label.text = "At base"
	else:
		var bdeg := fposmod(rad_to_deg(atan2(to_base.x, -to_base.z)), 360.0)
		base_label.text = "Base: %d m  %s" % [int(dist), DIRS[int(round(bdeg / 45.0)) % 8]]
	_update_guide(delta)
	if day_night:
		var text: String = "Day %d  %s" % [day_night.day, day_night.clock_text()]
		if shop:
			text = "$%d     " % shop.cash + text
		if livable:
			text += "\n" + livable.hud_text()
		var left: float = day_night.seconds_until_night()
		if day_night.is_night():
			text += "\nNight"
		elif left < 120.0:
			text += "\nNight in %d:%02d" % [int(left) / 60, int(left) % 60]
		if events:
			var et: String = events.hud_text()
			if et != "":
				text += "\n" + et
		if waves and waves.active:
			text += ("\nHorde: %d left" % waves.remaining()) if waves.called else ("\nWave %d: %d left" % [waves.wave, waves.remaining()])
		clock.text = text
	if _banner_time > 0.0:
		_banner_time -= delta
		banner.modulate.a = clampf(minf(_banner_time, 5.0 - _banner_time) * 1.5, 0.0, 1.0)
		banner.scale = Vector2.ONE * banner_scale(5.0 - _banner_time)
	if _warning_time > 0.0:
		_warning_time -= delta
		warning.modulate.a = clampf(minf(_warning_time, WARNING_TIME - _warning_time) * 1.5, 0.0, 1.0)
	if _hint_time > 0.0:
		_hint_time -= delta
		hint_box.modulate.a = clampf(minf(_hint_time, 10.0 - _hint_time) * 2.0, 0.0, 1.0)
		if _hint_time <= 0.0:
			hint_box.visible = false
	elif not _hint_queue.is_empty():
		_show_next_hint()
	if _summary_time > 0.0:
		_summary_time -= delta
		summary.modulate.a = clampf(minf(_summary_time, 10.0 - _summary_time) * 2.0, 0.0, 1.0)
		summary.visible = _summary_time > 0.0


const WARNING_TIME := 12.0


## v2.9.4: a red line under the banner for 12 s (the dusk defence check).
func show_warning(text: String) -> void:
	if text == "":
		return
	warning.text = text
	_warning_time = WARNING_TIME


const GUIDE_REFRESH := 0.5
const GUIDE_DONE_TIME := 4.0
const GUIDE_COLOR := Color(1.0, 0.72, 0.3)
const GUIDE_DONE_COLOR := Color(0.6, 1.0, 0.6)


## v2.9.9: after the siren, point to the nearest defence the dusk warning
## counts until nightfall. `source` returns base_status.dusk_targets(); it is
## asked again twice a second, so fixing one moves the guide to the next and
## fixing the last shows a green "All defences ready" line with how many were
## fixed (v2.9.14). Nothing to fix: no guide.
## v2.9.10: `manual` is K on the J page (base_status.problem_targets()): it runs at
## any time of day until everything is fixed or K turns it off, and the siren
## leaves it alone (it already covers what the siren's guide would).
## v2.9.17: `kind` "spare" is K on the map (or on a J page with nothing to fix):
## it guides you to the spare sprinklers ("Move next: ..."). The siren's guide
## replaces it, since the night's defences matter more.
## Returns whether a guide is now on.
func start_guide(source: Callable, manual := false, kind := "") -> bool:
	if not source.is_valid():
		return false
	if guide_manual and _guide_on and not manual and guide_kind == "":
		return true
	var targets: Array = source.call()
	if targets.is_empty():
		return false
	guide_manual = manual
	guide_kind = kind
	_guide_source = source
	_guide_targets = targets
	_guide_last = {}
	_guide_seen = {}
	BaseStatus.count_fixed(_guide_seen, targets)
	guide_fixed = 0
	_guide_on = true
	_guide_refresh = GUIDE_REFRESH
	_guide_done_time = 0.0
	guide.add_theme_color_override("font_color", GUIDE_COLOR)
	guide.modulate.a = 1.0
	guide.visible = true
	return true


func guide_is_on() -> bool:
	return _guide_on


func stop_guide() -> void:
	_guide_on = false
	guide_manual = false
	guide_kind = ""
	_guide_targets = []
	_guide_last = {}
	_guide_seen = {}
	guide_fixed = 0
	_guide_done_time = 0.0
	guide.visible = false
	marker.visible = false


func _update_guide(delta: float) -> void:
	if _guide_done_time > 0.0:
		_guide_done_time -= delta
		guide.modulate.a = clampf(_guide_done_time, 0.0, 1.0)
		if _guide_done_time <= 0.0:
			guide.visible = false
		return
	if not _guide_on:
		return
	if (not guide_manual and day_night and day_night.is_night()) or not _guide_source.is_valid():
		stop_guide()
		return
	_guide_refresh -= delta
	if _guide_refresh <= 0.0:
		_guide_refresh = GUIDE_REFRESH
		_guide_targets = _guide_source.call()
		guide_fixed += BaseStatus.count_fixed(_guide_seen, _guide_targets)
		if _guide_targets.is_empty():
			_guide_on = false
			_guide_last = {}
			beeper.chime()
			guide.text = BaseStatus.done_line(guide_manual, guide_fixed, guide_kind)
			guide_manual = false
			guide_kind = ""
			guide.add_theme_color_override("font_color", GUIDE_DONE_COLOR)
			_guide_done_time = GUIDE_DONE_TIME
			marker.visible = false
			return
		# v2.9.13: the piece it named is fixed and it points to another: beep.
		if BaseStatus.moved_on(_guide_last, _guide_targets):
			beeper.beep()
	guide.text = BaseStatus.guide_line(_guide_targets, player.global_position, player.heading_degrees(), "Move next" if guide_kind == "spare" else "Fix next")
	var best: Dictionary = BaseStatus.nearest(_guide_targets, player.global_position)
	_guide_last = best
	# v2.9.12: Settings can turn the ! off (the line still shows).
	if best.is_empty() or not Settings.guide_marker:
		marker.visible = false
	else:
		marker.point_at(best.pos, player.global_position)


## v2.9.19: the target the guide names now ({} with no guide): the one it
## named last, or the nearest if it hasn't drawn a line yet.
func current_target() -> Dictionary:
	if not _guide_on or _guide_targets.is_empty():
		return {}
	if not _guide_last.is_empty():
		return _guide_last
	return BaseStatus.nearest(_guide_targets, player.global_position)


## v2.9.19: after N marked a piece ignored: asks for the targets again at
## once, and forgets the skipped spots without counting them as fixed (and
## without a beep). Nothing left: the next update shows the green line.
func resync_guide() -> void:
	if not _guide_on or not _guide_source.is_valid():
		return
	_guide_targets = _guide_source.call()
	var now := {}
	for t in _guide_targets:
		now[BaseStatus.spot_key(t.pos)] = true
	for k in _guide_seen.keys():
		if not now.has(k):
			_guide_seen.erase(k)
	_guide_last = {}
	_guide_refresh = 0.0


func show_banner(text: String) -> void:
	banner.text = text
	_banner_time = 5.0
	banner.pivot_offset = banner.size * 0.5
	banner.scale = Vector2.ONE * banner_scale(0.0)


## v2.23.2: the banner comes in a little big and settles with a small
## overshoot in its first half second. t: seconds since it came up.
static func banner_scale(t: float) -> float:
	if t >= 0.5:
		return 1.0
	var k := t / 0.5
	return 1.0 + 0.25 * exp(-6.0 * k) * cos(k * PI * 1.5)


func _build_hotbar(root: Control) -> void:
	_slot_style = StyleBoxFlat.new()
	_slot_style.bg_color = Color(0.1, 0.07, 0.04, 0.55)
	_slot_style.border_color = Color(0.85, 0.62, 0.35, 0.5)
	_slot_style.set_border_width_all(1)
	_slot_style.set_corner_radius_all(4)
	_slot_selected_style = _slot_style.duplicate()
	_slot_selected_style.border_color = Color(1.0, 0.9, 0.55)
	_slot_selected_style.set_border_width_all(3)
	hotbar = HBoxContainer.new()
	hotbar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar.add_theme_constant_override("separation", 4)
	hotbar.size = Vector2(9 * 68 + 8 * 4, 56)
	hotbar.position = Vector2(-hotbar.size.x / 2, -108)
	hotbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hotbar)
	for i in 9:
		var p := Panel.new()
		p.custom_minimum_size = Vector2(68, 56)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hotbar.add_child(p)
		p.pivot_offset = p.custom_minimum_size / 2.0  # grows from its middle
		_slot_scale.append(1.0)
		_slot_pop.append(0.0)
		_slot_last.append(["", 0])
		var icon := ItemIcon.new()  # v2.23: a drawn picture, the key and the count
		p.add_child(icon)
		_hotbar_panels.append(p)
		_hotbar_icons.append(icon)
	if inventory:
		inventory.changed.connect(refresh_hotbar)
	refresh_hotbar()


## Health, food and water bars in the bottom-left corner.
func _build_needs(root: Control) -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	box.position = Vector2(20, -172)
	box.size = Vector2(230, 112)
	box.alignment = BoxContainer.ALIGNMENT_END  # the bars stay put at the bottom
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN  # more status lines grow upwards
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	heat_label = _label("Hot sun: find shade", 15)
	heat_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.4))
	heat_label.visible = false
	box.add_child(heat_label)
	for spec in [["Health", Color(0.85, 0.22, 0.18)], ["Food", Color(0.9, 0.6, 0.25)], ["Water", Color(0.3, 0.6, 0.95)], ["Warmth", Color(0.95, 0.85, 0.55)]]:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(row)
		var l := _label(spec[0], 14)
		l.custom_minimum_size = Vector2(60, 0)
		row.add_child(l)
		var bar := NeedBar.new()
		bar.custom_minimum_size = Vector2(160, 12)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.fill_color = spec[1]
		row.add_child(bar)
		_need_bars.append(bar)
	box.visible = survival != null


func _update_needs() -> void:
	if survival == null:
		return
	var values := [survival.health, survival.food, survival.water, survival.warmth]
	for i in values.size():
		if _needs_snapped:
			_need_bars[i].value = values[i]
		else:
			_need_bars[i].snap(values[i])  # the first reading: no trail from a full bar
		# Blink when low.
		var low: bool = values[i] < 25.0
		_need_bars[i].modulate.a = 0.4 + 0.6 * absf(sin(Time.get_ticks_msec() * 0.006)) if low else 1.0
	# v2.1: the heat, the cold and bleeding share the line above the bars.
	var status: String = survival.status_text()
	heat_label.text = status
	heat_label.visible = status != ""
	heat_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4) if survival.bleeding() else
		(Color(0.6, 0.8, 1.0) if survival.is_cold() else Color(1.0, 0.75, 0.4)))
	# Warmth: icy blue when cold.
	_need_bars[3].fill_color = Color(0.45, 0.7, 1.0) if survival.is_cold() else Color(0.95, 0.85, 0.55)
	_needs_snapped = true


## v2.23.1: after a load or a respawn the bars jump to the new values instead of draining.
func snap_needs() -> void:
	_needs_snapped = false


func refresh_hotbar() -> void:
	if inventory == null:
		hotbar.visible = false
		return
	for i in 9:
		var s: Dictionary = inventory.slots[i]
		_hotbar_icons[i].key = str(i + 1)
		_hotbar_icons[i].stack = s
		_hotbar_panels[i].add_theme_stylebox_override("panel", _slot_selected_style if i == inventory.selected else _slot_style)
		# A stack that grew (a pickup, a craft) bumps its slot; the first fill doesn't.
		var id := str(s.get("item", ""))
		var n := int(s.get("count", 0))
		if _last_selected >= 0 and id != "" and (id != _slot_last[i][0] or n > int(_slot_last[i][1])):
			_slot_pop[i] = maxf(_slot_pop[i], SLOT_POP * 0.6)
		_slot_last[i] = [id, n]
	if inventory.selected != _last_selected:
		if _last_selected >= 0:
			_slot_pop[inventory.selected] = SLOT_POP
		_last_selected = inventory.selected


## v2.23.1: eases each hotbar slot towards its size (the picked one a little
## bigger) with the pop on top. Runs every frame over the 9 slots.
func step_hotbar(delta: float) -> void:
	if inventory == null:
		return
	var k := 1.0 - exp(-14.0 * delta)
	for i in _hotbar_panels.size():
		var want: float = SLOT_PICKED_SCALE if i == inventory.selected else 1.0
		_slot_scale[i] = lerpf(_slot_scale[i], want, k)
		_slot_pop[i] = maxf(0.0, _slot_pop[i] - delta * 0.5)
		# The pop swells and settles back over about a third of a second.
		var pop: float = _slot_pop[i] / SLOT_POP if SLOT_POP > 0.0 else 0.0
		var s: float = _slot_scale[i] + SLOT_POP * sin(pop * PI) * pop
		_hotbar_panels[i].scale = Vector2(s, s)
		_hotbar_panels[i].z_index = 1 if i == inventory.selected else 0


## v2.23.6: build mode's status on the build card ("" hides it); `why` is the
## reason you can't build here, drawn in red.
func set_build(text: String, why: String = "") -> void:
	build_card.set_status(text, why)
	if text == "":
		return
	for pair in [["rotate", "R"], ["turn_left", "Z"], ["turn_right", "X"], ["move_piece", "G"], ["build_menu", "T"]]:
		if Input.is_action_just_pressed(pair[0]):
			build_card.press(pair[1])


func set_prompt(text: String) -> void:
	prompt.set_text(text)
	if Input.is_action_just_pressed("interact"):
		prompt.press("E")
	if Input.is_action_just_pressed("rotate"):
		prompt.press("R")


## Shows "+3 Scrap metal" lines that fade out after a few seconds.
## Flashes an X on the crosshair: orange for a hit on a target, grey on a wall or rock.
func show_hitmarker(kind: String) -> void:
	var colors := {"target": Color(1.0, 0.55, 0.2), "head": Color(1.0, 0.15, 0.1)}
	hitmarker.add_theme_color_override("font_color", colors.get(kind, Color(0.75, 0.75, 0.75)))
	hitmarker.scale = Vector2.ONE * (1.5 if kind == "head" else 1.0)
	hitmarker.pivot_offset = hitmarker.size / 2.0
	hitmarker.modulate.a = 1.0
	var tw := hitmarker.create_tween()
	tw.tween_property(hitmarker, "modulate:a", 0.0, 0.3)


## Red edges and a red wedge pointing to where the hit came from.
func _build_damage(root: Control) -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(0.7, 0.0, 0.0, 0.0))
	grad.set_color(1, Color(0.7, 0.0, 0.0, 0.75))
	grad.add_point(0.55, Color(0.7, 0.0, 0.0, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 1.0)
	tex.width = 256
	tex.height = 256
	damage_vignette = TextureRect.new()
	damage_vignette.texture = tex
	damage_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_vignette.modulate.a = 0.0
	root.add_child(damage_vignette)
	damage_arrow = Control.new()
	damage_arrow.set_anchors_preset(Control.PRESET_CENTER)
	damage_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_arrow.modulate.a = 0.0
	root.add_child(damage_arrow)
	var wedge := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 9:
		var a := lerpf(-0.35, 0.35, i / 8.0) - PI / 2
		pts.append(Vector2(cos(a), sin(a)) * 150.0)
	for i in 9:
		var a := lerpf(0.3, -0.3, i / 8.0) - PI / 2
		pts.append(Vector2(cos(a), sin(a)) * 132.0)
	wedge.polygon = pts
	wedge.color = Color(1.0, 0.15, 0.1, 0.85)
	damage_arrow.add_child(wedge)


## "Pistol 9 / 24" while a gun is in your hands; the crosshair fades when aiming.
func _update_ammo() -> void:
	if guns == null or guns.item == "":
		ammo_label.text = ""
		_cross.modulate.a = 1.0
		_cross.visible = true
		ammo_pips.visible = false
		gun_cross.visible = false
		_last_loaded = -1
		return
	var g: Dictionary = guns.GUNS[guns.item]
	var text := "%s  %d / %d" % [Items.display_name(guns.item), guns.loaded(guns.item), inventory.count_of(g.ammo)]
	if guns.reload_t >= 0.0:
		text += "\nReloading..."
	elif guns.loaded(guns.item) == 0:
		text += "\n[R] Reload" if inventory.count_of(g.ammo) > 0 else "\nNo ammo"
	ammo_label.text = text
	var low: bool = guns.loaded(guns.item) * 4 <= int(g.mag) and guns.reload_t < 0.0
	ammo_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.35) if low else Color(1, 0.97, 0.9))
	# The plain "+" gives way to ticks that open up with the spread.
	_cross.visible = false
	gun_cross.visible = true
	gun_cross.modulate.a = 1.0 - guns.ads_amount
	gun_cross.queue_redraw()
	var n: int = guns.loaded(guns.item)
	if n < _last_loaded:
		_pip_flash = 1.0
	_last_loaded = n
	_pip_flash = maxf(_pip_flash - get_process_delta_time() * 6.0, 0.0)
	ammo_pips.visible = true
	ammo_pips.queue_redraw()
	var scoped: bool = g.get("scope", false) and guns.ads_amount > 0.9
	if scoped != scope.visible:
		scope.visible = scoped
		scope.queue_redraw()


## Pixels from the screen centre to where the gun's spread cone reaches.
func spread_pixels() -> float:
	if guns == null or guns.item == "" or player == null:
		return 0.0
	var fov: float = deg_to_rad(player.camera.fov)
	var h: float = gun_cross.size.y if gun_cross.size.y > 0.0 else 720.0
	return tan(deg_to_rad(guns.current_spread())) / tan(fov / 2.0) * h / 2.0


## Four ticks round the aim point, as far out as the shots can land, and a dot.
func _draw_gun_cross() -> void:
	var c := gun_cross.size / 2.0
	var gap := clampf(spread_pixels(), 4.0, 120.0) + 3.0
	var shade := Color(0.1, 0.05, 0.02, 0.9)
	var ink := Color(1, 1, 1)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		gun_cross.draw_line(c + d * (gap - 1.0), c + d * (gap + 11.0), shade, 4.0)
		gun_cross.draw_line(c + d * gap, c + d * (gap + 10.0), ink, 2.0)
	gun_cross.draw_rect(Rect2(c - Vector2(2, 2), Vector2(4, 4)), shade)
	gun_cross.draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), ink)


## One pip per round in the magazine (right to left, spent ones dim), SEMI or
## AUTO on the left, and while reloading a bar that fills up.
func _draw_pips() -> void:
	if guns == null or guns.item == "":
		return
	var g: Dictionary = guns.GUNS[guns.item]
	var cap: int = g.mag
	var n: int = guns.loaded(guns.item)
	var w := ammo_pips.size.x
	var shell: bool = g.ammo == "shells"
	var pw := 10.0 if shell else (7.0 if cap <= 12 else 4.0)
	var ph := 18.0 if shell else (16.0 if cap <= 12 else 14.0)
	var step := pw + (4.0 if cap <= 12 else 2.0)
	var full := Color(0.98, 0.78, 0.35) if not shell else Color(0.9, 0.25, 0.18)
	var spent := Color(0.2, 0.15, 0.1, 0.55)
	for i in cap:
		var x := w - (i + 1) * step
		var r := Rect2(x, 26.0 - ph, pw, ph)
		ammo_pips.draw_rect(r.grow(1.0), Color(0.12, 0.06, 0.02, 0.7))
		var col: Color = full if i < n else spent
		if i == n and _pip_flash > 0.0:
			col = spent.lerp(Color(1, 1, 0.85), _pip_flash)
		ammo_pips.draw_rect(r, col)
	var font := ThemeDB.fallback_font
	var mode := "AUTO" if g.get("auto", false) else "SEMI"
	var left_x := w - cap * step - 8.0
	ammo_pips.draw_string_outline(font, Vector2(left_x - 46.0, 22.0), mode, HORIZONTAL_ALIGNMENT_RIGHT, 46.0, 15, 4, Color(0.15, 0.08, 0.03))
	ammo_pips.draw_string(font, Vector2(left_x - 46.0, 22.0), mode, HORIZONTAL_ALIGNMENT_RIGHT, 46.0, 15, Color(0.85, 0.95, 0.75) if mode == "AUTO" else Color(0.9, 0.88, 0.8))
	if guns.reload_t >= 0.0:
		var t := clampf(guns.reload_t / float(g.reload), 0.0, 1.0)
		var bw := maxf(cap * step - 2.0, 120.0)
		var bar := Rect2(w - bw - 2.0, -8.0, bw, 4.0)
		ammo_pips.draw_rect(bar.grow(1.0), Color(0.12, 0.06, 0.02, 0.7))
		ammo_pips.draw_rect(Rect2(bar.position, Vector2(bar.size.x * t, bar.size.y)), Color(0.6, 0.9, 1.0))


## Looking through the rifle scope: black all round a circle, with thin cross hairs.
func _draw_scope() -> void:
	var sz := scope.size
	var c := sz / 2.0
	var r := sz.y * 0.44
	var w := sz.length()
	scope.draw_arc(c, r + w / 2.0, 0.0, TAU, 96, Color.BLACK, w)
	scope.draw_arc(c, r, 0.0, TAU, 96, Color(0.1, 0.1, 0.1), 6.0)
	var line := Color(0, 0, 0, 0.85)
	scope.draw_line(Vector2(c.x - r, c.y), Vector2(c.x - 14, c.y), line, 2.0)
	scope.draw_line(Vector2(c.x + 14, c.y), Vector2(c.x + r, c.y), line, 2.0)
	scope.draw_line(Vector2(c.x, c.y - r), Vector2(c.x, c.y - 14), line, 2.0)
	scope.draw_line(Vector2(c.x, c.y + 14), Vector2(c.x, c.y + r), line, 2.0)
	scope.draw_circle(c, 2.0, Color(0.9, 0.1, 0.05))


## A tip in a box under the title for 10 seconds (one at a time, the rest wait).
func show_hint(text: String) -> void:
	_hint_queue.append(text)
	if _hint_time <= 0.0:
		_show_next_hint()


func _show_next_hint() -> void:
	_hint_label.text = "TIP  " + _hint_queue.pop_front()
	hint_box.size = Vector2.ZERO
	hint_box.visible = true
	hint_box.modulate.a = 0.0
	_hint_time = 10.0


## End-of-wave summary card under the compass.
func _build_summary(root: Control) -> void:
	summary = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.05, 0.03, 0.78)
	st.border_color = Color(0.95, 0.7, 0.35, 0.8)
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(18)
	summary.add_theme_stylebox_override("panel", st)
	summary.set_anchors_preset(Control.PRESET_CENTER_TOP)
	summary.position = Vector2(-190, 210)
	summary.custom_minimum_size = Vector2(380, 0)
	summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	summary.visible = false
	root.add_child(summary)
	_summary_lines = VBoxContainer.new()
	_summary_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	summary.add_child(_summary_lines)


## Shows the summary for 10 seconds. The first line is the heading.
func show_summary(lines: Array) -> void:
	for c in _summary_lines.get_children():
		c.queue_free()
	for i in lines.size():
		var l := _label(lines[i], 28 if i == 0 else 20)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if i == 0:
			l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
		_summary_lines.add_child(l)
	summary.visible = true
	summary.modulate.a = 0.0
	_summary_time = 10.0


## Flash for a hit from a mutant. angle: 0 = straight ahead, positive = to the right.
func show_damage(angle: float) -> void:
	damage_vignette.modulate.a = 1.0
	damage_arrow.modulate.a = 1.0
	damage_arrow.rotation = angle
	var tw := damage_vignette.create_tween()
	tw.set_parallel(true)
	tw.tween_property(damage_vignette, "modulate:a", 0.0, 0.8)
	tw.tween_property(damage_arrow, "modulate:a", 0.0, 1.4)


## Lines on the right: "+3 Scrap metal", "Bought nails"... (pickup_feed.gd).
func show_pickup(lines: Array) -> void:
	pickups.push(lines)


func _on_stamina_changed(value: float, max_value: float) -> void:
	stamina_bar.max_value = max_value
	stamina_bar.value = value
	stamina_bar.modulate.a = 0.35 if value >= max_value else 1.0
