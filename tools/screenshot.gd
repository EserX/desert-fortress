extends SceneTree
## Renders screenshots from several viewpoints and times of day into screenshots/.
## Needs a display (use xvfb-run on servers):
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . -s tools/screenshot.gd \
##       --rendering-method gl_compatibility --resolution 1280x720
## Optional: add "-- only=05_wreck" to render a single shot (or "only=a,b" for several), or "-- from=45_well"
## to render that shot and all after it.
## A watchdog thread (v2.10.2) notices when the main loop stops moving for
## stall_seconds (an endless loop): it prints which shot it was on and makes
## Godot print its script backtrace, then the run ends with an error.

var stall_seconds := 150.0  # "-- stall=5" for a shorter wait
var _hang_test := false      # "-- hang_test": loop for ever at frame 25 (checks the watchdog)

var main: Node
var frame := 0
var idx := 0
var _beat := 0                 # main loop heartbeat, read by the watchdog
var _beat_mutex := Mutex.new()
var _watchdog: Thread
var _watch_on := true
var _attack_wall := ""  # the wall 23c_attacks puts up, taken down at the next shot
var _pre_bag := {}  # pockets before a "backpack" shot, put back after it
var _status_glow: Array = []  # v2.23.8: keys of the base status lines the last top-up changed
const ObjectAnim = preload("res://scripts/object_anim.gd")
var _frozen: Array = []  # moves held part-way for one shot (_freeze), ended at the next
var _base_preset := 2   # v2.22.1: the preset shots go back to when they don't name one
var _wait_left := -1.0  # v2.19.1: seconds a "wait" shot still lets the world run before its picture
var shots := [
	{"name": "01_spawn", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": -0.05, "hour": 10.0},
	{"name": "02_dunes", "pos": Vector3(40, 0, 60), "yaw": 2.4, "pitch": -0.02, "hour": 13.0},
	{"name": "03_overview", "pos": Vector3(0, 30, 0), "yaw": 0.8, "pitch": -0.35, "hour": 15.0},
	{"name": "04_sunset", "pos": Vector3(0, 0, 9), "yaw": -1.57, "pitch": 0.05, "hour": 19.6},
	{"name": "05_night", "pos": Vector3(0, 0, 9), "yaw": 0.5, "pitch": 0.15, "hour": 23.0},
	{"name": "05b_dawn_haze", "pos": Vector3(40, 0, 60), "yaw": 2.4, "pitch": -0.02, "hour": 6.0},  # v2.11: light and sky
	{"name": "05c_golden_hour", "pos": Vector3(0, 0, 9), "yaw": 0.6, "pitch": -0.05, "hour": 18.1},
	{"name": "05d_moonlight", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": 0.0, "hour": 22.6, "look_moon": true},
	{"name": "06_wreck", "target": "wreck", "hour": 11.0},
	{"name": "07_ruin", "target": "ruin", "hour": 16.0},
	{"name": "09_crate", "target": "crate", "hour": 10.5},
	{"name": "09b_prompt_press", "target": "crate", "hour": 10.5, "prompt_press": true},  # v2.23.3: the E cap pushed down
	{"name": "10_inventory", "pos": Vector3(0, 0, 9), "yaw": 0.6, "pitch": -0.05, "hour": 10.0, "inventory": true},
	{"name": "10c_inv_gear", "pos": Vector3(0, 0, 9), "yaw": 0.6, "pitch": -0.05, "hour": 10.0, "inventory": "gear", "devkit": true},  # v2.23 pages
	{"name": "10d_inv_resources", "pos": Vector3(0, 0, 9), "yaw": 0.6, "pitch": -0.05, "hour": 10.0, "inventory": "resources", "devkit": true},
	{"name": "10e_hotbar_icons", "pos": Vector3(0, 0, 9), "yaw": 0.6, "pitch": -0.05, "hour": 10.0, "devkit": true},
	{"name": "10f_hud_motion", "pos": Vector3(0, 0, 9), "yaw": 0.6, "pitch": -0.05, "hour": 10.0, "devkit": true, "hud_motion": true},  # v2.23.1: trail, shine, slot pop
	{"name": "10g_pickups", "pos": Vector3(0, 0, 9), "yaw": 0.6, "pitch": -0.05, "hour": 10.0, "pickups": true},  # v2.23.2: the message feed and banner pop
	{"name": "10b_backpack", "pos": Vector3(0, 0, 9), "yaw": 0.6, "pitch": -0.05, "hour": 10.0, "inventory": true, "backpack": 2},
	{"name": "11_death", "pos": Vector3(0, 0, 9), "yaw": 0.6, "pitch": -0.05, "hour": 13.0, "death": true},
	{"name": "12_map", "pos": Vector3(20, 0, 40), "yaw": 0.9, "pitch": 0.0, "hour": 9.0, "map": true},
	{"name": "12b_map_glide", "pos": Vector3(20, 0, 40), "yaw": 0.9, "pitch": 0.0, "hour": 9.0, "map": true, "map_glide": true},  # v2.23.7: part way from x1 to x4, the ring round you
	{"name": "13_build", "pos": Vector3(13, 0, 20), "yaw": 0.55, "pitch": -0.2, "hour": 15.5, "build": true},
	{"name": "13b_build_card", "pos": Vector3(13, 0, 20), "yaw": 0.55, "pitch": -0.2, "hour": 15.5, "build": true, "build_press": true},  # v2.23.6: Z/X cap down, nails short
	{"name": "14_tiers", "pos": Vector3(7, 0, 16.5), "yaw": 0.0, "pitch": -0.1, "hour": 10.0, "tiers": true},
	{"name": "14b_materials", "pos": Vector3(8.5, 0, 17.0), "yaw": 0.3, "pitch": -0.22, "hour": 16.3, "materials": 0},  # v2.16
	{"name": "14d_impacts", "pos": Vector3(8.5, 0, 17.0), "yaw": 0.3, "pitch": -0.22, "hour": 16.3, "materials": 0, "impacts": true},  # v2.20.1
	{"name": "14e_impacts_dusk", "pos": Vector3(8.5, 0, 17.0), "yaw": 0.3, "pitch": -0.22, "hour": 19.5, "materials": 0, "impacts": true},
	{"name": "14f_collapse", "pos": Vector3(8.5, 0, 17.0), "yaw": 0.3, "pitch": -0.18, "hour": 16.3, "materials": 0, "collapse": true, "wait": 0.35},  # v2.19.1: mid-fall
	{"name": "14g_collapse_settled", "pos": Vector3(8.5, 0, 17.0), "yaw": 0.3, "pitch": -0.25, "hour": 16.3, "materials": 0, "collapse": true, "wait": 3.0},
	{"name": "23f_corpses_slope", "pos": Vector3(0, 0, 0), "yaw": 0.0, "pitch": 0.0, "hour": 16.4, "corpses": true, "wait": 3.0},  # v2.19.3: bodies lie along a dune
	{"name": "23g_corpses_falling", "pos": Vector3(0, 0, 0), "yaw": 0.0, "pitch": 0.0, "hour": 16.4, "corpses": true, "wait": 0.25},
	{"name": "14i_rubble_hits", "pos": Vector3(0, 0, 0), "yaw": 0.0, "pitch": 0.0, "hour": 16.3, "rubble": true, "wait": 0.45},  # v2.19.2: an upper floor comes down on walkers
	{"name": "14j_rubble_after", "pos": Vector3(0, 0, 0), "yaw": 0.0, "pitch": 0.0, "hour": 16.3, "rubble": true, "wait": 2.5},
	{"name": "14h_collapse_dusk", "pos": Vector3(8.5, 0, 17.0), "yaw": 0.3, "pitch": -0.18, "hour": 19.5, "materials": 0, "collapse": true, "wait": 0.3},
	{"name": "14c_damage", "pos": Vector3(6.0, 0, 21.0), "yaw": 0.0, "pitch": -0.1, "hour": 11.0, "materials": 1},
	{"name": "15_base", "pos": Vector3(1, 0, 10), "yaw": PI + 0.15, "pitch": -0.12, "hour": 16.0, "base": true, "zone": true},
	{"name": "16_bench", "pos": Vector3(-1, 0, 19.6), "yaw": 0.0, "pitch": -0.3, "hour": 16.0, "base": true, "bench": true},
	{"name": "17_melee", "pos": Vector3(-2.6, 0, 6.0), "yaw": 0.2, "pitch": -0.08, "hour": 9.5, "melee": true},
	{"name": "18_walker", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.05, "hour": 17.5, "walker": true},
	{"name": "19_walker_night", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.02, "hour": 22.5, "walker": true},
	{"name": "20_wave", "pos": Vector3(2, 0, 14), "yaw": 0.3, "pitch": -0.04, "hour": 21.2, "wave": true},
	{"name": "21_summary", "pos": Vector3(2, 0, 14), "yaw": 0.3, "pitch": -0.04, "hour": 6.4, "summary": true},
	{"name": "22_breakin", "pos": Vector3(-5.0, 0, -0.5), "yaw": 0.25, "pitch": -0.1, "hour": 19.4, "breakin": true},
	{"name": "23b_pack", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.5, "hour": 16.5, "pack": true},  # v2.13: mutant groups
	{"name": "23c_attacks", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.09, "hour": 16.5, "attacks": true},  # v2.15: wind-ups, charge, acid
	{"name": "23d_motion", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.06, "hour": 16.8, "motion": true},  # v2.18: gaits, flinch, death fall
	{"name": "23e_bodies", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.08, "hour": 10.5, "bodies": true},
	{"name": "23_types", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.03, "hour": 16.5, "types": true},
	{"name": "24_pistol", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.03, "hour": 10.5, "gun": "pistol", "aim": false},
	{"name": "25_pistol_ads", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.03, "hour": 18.8, "gun": "pistol", "aim": true},
	{"name": "26_shotgun", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.03, "hour": 9.0, "gun": "shotgun", "aim": false},
	{"name": "26b_smg_burst", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.03, "hour": 16.5, "gun": "smg", "aim": false, "burst": true},
	{"name": "26c_assault_rifle_ads", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.03, "hour": 10.0, "gun": "assault_rifle", "aim": true},
	{"name": "26d_double_barrel_reload", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.03, "hour": 17.7, "gun": "double_barrel", "aim": false, "reload_at": 0.45},
	{"name": "27_rifle_scope", "pos": Vector3(60, 0, 60), "yaw": 0.4, "pitch": -0.0, "hour": 9.0, "gun": "rifle", "aim": true},
	{"name": "28_traps", "pos": Vector3(5, 0, -0.5), "yaw": 0.55, "pitch": -0.3, "hour": 16.5, "traps": true},
	{"name": "29_power", "pos": Vector3(6, 0, 10), "yaw": 0.35, "pitch": -0.12, "hour": 22.0, "power": true},
	{"name": "30_turret", "pos": Vector3(8, 0, 5), "yaw": -0.1, "pitch": 0.02, "hour": 17.0, "turret": true},
	{"name": "31_terminal", "pos": Vector3(-0.6, 0, 4.2), "yaw": 0.5, "pitch": -0.2, "hour": 10.0, "terminal": true},
	{"name": "32_shop", "pos": Vector3(-0.6, 0, 4.2), "yaw": 0.5, "pitch": -0.2, "hour": 10.0, "shop": true},
	{"name": "33_drone", "pos": Vector3(4.5, 0, 12.5), "yaw": 0.17, "pitch": 0.28, "hour": 15.0, "drone": true},
	{"name": "34_drone_shop", "pos": Vector3(4, 0, 9), "yaw": 0.6, "pitch": 0.0, "hour": 15.0, "drone_shop": true},
	{"name": "34b_drone_weapons", "pos": Vector3(4, 0, 9), "yaw": 0.6, "pitch": 0.0, "hour": 15.0, "drone_shop": true, "drone_cat": "Weapons"},
	{"name": "35_upgrades", "pos": Vector3(-0.6, 0, 4.2), "yaw": 0.5, "pitch": -0.2, "hour": 10.0, "upgrades": true},
	{"name": "36_chest", "pos": Vector3(-0.6, 0, 4.2), "yaw": 0.5, "pitch": -0.2, "hour": 10.0, "bigchest": true},
	{"name": "36b_chest_backpack", "pos": Vector3(-0.6, 0, 4.2), "yaw": 0.5, "pitch": -0.2, "hour": 10.0, "bigchest": true, "backpack": 2},
	{"name": "37_hint", "pos": Vector3(0, 0, 9), "yaw": 0.3, "pitch": -0.05, "hour": 9.0, "hint": true},
	{"name": "38_controls", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": 0.0, "hour": 12.0, "menu": true, "page": "controls"},
	{"name": "39_settings", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": 0.0, "hour": 12.0, "menu": true, "page": "settings"},
	{"name": "39b_settings_ultra", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": 0.0, "hour": 12.0, "menu": true, "page": "settings", "preset": 3, "fps": true},  # v2.22.1
	{"name": "39c_preset_low", "pos": Vector3(13, 0, 20), "yaw": 0.55, "pitch": -0.12, "hour": 17.5, "preset": 0, "fps": true},
	{"name": "39d_preset_ultra", "pos": Vector3(13, 0, 20), "yaw": 0.55, "pitch": -0.12, "hour": 17.5, "preset": 3, "fps": true},
	{"name": "39e_preset_low_scale50", "pos": Vector3(13, 0, 20), "yaw": 0.55, "pitch": -0.12, "hour": 17.5, "preset": 0, "scale": 0.5},
	{"name": "40_wave_map", "pos": Vector3(20, 0, 40), "yaw": 0.9, "pitch": 0.0, "hour": 21.5, "wave_map": true},
	{"name": "41_digging", "pos": Vector3(12, 0, 13.4), "yaw": 0.0, "pitch": -0.9, "hour": 15.5, "digging": true},
	{"name": "42_trench", "pos": Vector3(12, 12, 22), "yaw": 0.0, "pitch": -0.7, "hour": 15.5, "digging": true},
	{"name": "43_layers", "pos": Vector3(-10, 0, -1.5), "yaw": 0.0, "pitch": -0.75, "hour": 14.0, "layers": true},
	{"name": "44_detector", "pos": Vector3(0, 0, 9), "yaw": 0.4, "pitch": -0.3, "hour": 10.0, "detector": true},
	{"name": "45c_starter_crates", "pos": Vector3(2.9, 0, 3.6), "yaw": 0.0, "pitch": -0.2, "hour": 10.0},
	{"name": "45d_starter_searched", "pos": Vector3(2.9, 0, 3.6), "yaw": 0.0, "pitch": -0.2, "hour": 10.0, "starter_open": true},
	{"name": "45e_objects_moving", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": -0.2, "hour": 20.4, "objects_moving": true},
	{"name": "45f_well_bucket", "pos": Vector3(6.0, 0, -5.8), "yaw": 2.36, "pitch": -0.22, "hour": 10.0, "bucket": true},
	{"name": "45h_main_well_water", "pos": Vector3(3.2, 0, -0.7), "yaw": 0.0, "pitch": -0.85, "hour": 11.0},
	{"name": "45_well", "pos": Vector3(-11, 0, -1.6), "yaw": 0.0, "pitch": -0.3, "hour": 10.0, "well": true},
	{"name": "45i_dug_well_water", "pos": Vector3(-11, 0, -3.3), "yaw": 0.0, "pitch": -1.05, "hour": 12.0, "well": true},
	{"name": "46_support", "pos": Vector3(15, 0, -1.5), "yaw": 0.0, "pitch": 0.12, "hour": 16.0, "support": true},
	{"name": "47_pieces", "pos": Vector3(-7, 0, 25), "yaw": 0.0, "pitch": -0.08, "hour": 15.0, "pieces2": true},
	{"name": "48_prefabs", "pos": Vector3(6, 0, 16), "yaw": 0.25, "pitch": -0.1, "hour": 16.5, "prefabs": true},
	{"name": "48b_platform", "pos": Vector3(17, 0, 15), "yaw": 0.6, "pitch": -0.18, "hour": 15.5},  # the buildings 48_prefabs put up (no new sample: freed pieces still block for a frame)
	{"name": "49_blueprint", "pos": Vector3(10, 0, 15), "yaw": 0.0, "pitch": -0.2, "hour": 11.0, "prefab_ghost": true},
	{"name": "50_horde", "pos": Vector3(-1.4, 0, 8.9), "yaw": 1.5, "pitch": -0.35, "hour": 12.0, "horde": true},
	{"name": "51_nav", "pos": Vector3(13, 22, 30), "yaw": 0.0, "pitch": -0.95, "hour": 15.0, "nav": true},
	{"name": "52_trees", "pos": Vector3(0, 0, 0), "yaw": 0.0, "pitch": 0.05, "hour": 9.5, "trees": true},
	{"name": "52b_grove_close", "pos": Vector3(0, 0, 0), "yaw": 0.0, "pitch": 0.12, "hour": 17.4, "trees": true, "trees_dist": 9.0},  # v2.16.2
	{"name": "52c_rocks", "pos": Vector3(0, 0, 0), "yaw": 0.0, "pitch": -0.32, "hour": 16.0, "rocks": true},
	{"name": "53b_oil_seep", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": 0.0, "hour": 9.0, "oil": "seep"},  # v2.10.7 (camera set by the sample)
	{"name": "53c_pumpjack", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": 0.0, "hour": 15.5, "oil": "pump"},
	{"name": "53d_pumpjack_dusk", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": 0.0, "hour": 18.6, "oil": "pump_far"},
	{"name": "53_machines", "pos": Vector3(-8, 0, 12.5), "yaw": 0.1, "pitch": -0.3, "hour": 14.0, "machines": true},
	{"name": "54_blast", "pos": Vector3(0, 0, 0), "yaw": 0.0, "pitch": -0.05, "hour": 16.0, "blast": true},
	{"name": "55_greening", "pos": Vector3(15, 0, 13), "yaw": 0.62, "pitch": -0.3, "hour": 10.0, "greening": true},
	{"name": "56_watering_can", "pos": Vector3(16, 0, 6), "yaw": 0.59, "pitch": -0.6, "hour": 15.0, "greening": true, "can": true},
	{"name": "57_farm", "pos": Vector3(24, 0, 29.5), "yaw": 0.0, "pitch": -0.42, "hour": 10.0, "farm": true},
	{"name": "58_seeds", "pos": Vector3(19, 0, 25.2), "yaw": 0.0, "pitch": -0.6, "hour": 16.0, "farm": true, "seeds": true},
	{"name": "59_market", "pos": Vector3(-0.6, 0, 4.2), "yaw": 0.5, "pitch": -0.2, "hour": 10.0, "market": true},
	{"name": "60_animals", "pos": Vector3(24, 0, 40), "yaw": 0.0, "pitch": -0.5, "hour": 9.5, "animals": true},
	{"name": "61_raid", "pos": Vector3(24, 0, 31), "yaw": 0.0, "pitch": -0.3, "hour": 17.2, "raid": true},
	{"name": "62_livable_map", "pos": Vector3(20, 0, 40), "yaw": 0.9, "pitch": 0.0, "hour": 10.0, "map": true, "farm": true, "livable": true},
	{"name": "63_livable", "pos": Vector3(24, 0, 29.5), "yaw": 0.0, "pitch": -0.42, "hour": 12.5, "farm": true, "livable": true},
	{"name": "64_oasis", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": -0.25, "hour": 9.5, "oasis": "wild"},
	{"name": "64b_pond_close", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": -0.5, "hour": 16.5, "oasis": "close"},
	{"name": "65_nest", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": -0.25, "hour": 10.5, "oasis": "nest"},
	{"name": "66_nest_burning", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": -0.25, "hour": 16.5, "oasis": "burning"},
	{"name": "67_outpost", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": -0.3, "hour": 15.0, "oasis": "outpost"},
	{"name": "68_oasis_map", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": 0.0, "hour": 10.0, "map": true, "oasis": "map"},
	{"name": "69_weather_station", "pos": Vector3(19, 0, 9), "yaw": PI, "pitch": 0.12, "hour": 11.5, "goals": "station"},
	{"name": "70_rain", "pos": Vector3(20, 0, 38), "yaw": 0.1, "pitch": -0.15, "hour": 8.0, "goals": "rain"},
	{"name": "71_goals_map", "pos": Vector3(20, 0, 40), "yaw": 0.9, "pitch": 0.0, "hour": 10.0, "map": true, "goals": "map"},
	{"name": "72_goals_drone", "pos": Vector3(4, 0, 9), "yaw": 0.6, "pitch": 0.0, "hour": 15.0, "drone_shop": true, "goals": "drone", "drone_cat": "Machines"},
	{"name": "73_ending", "pos": Vector3(20, 0, 38), "yaw": 0.1, "pitch": -0.15, "hour": 8.0, "goals": "ending"},
	{"name": "74_molotov", "pos": Vector3(-30, 0, -40), "yaw": PI, "pitch": -0.12, "hour": 19.4, "throw": "molotov"},
	{"name": "75_pipe_bomb", "pos": Vector3(-30, 0, -40), "yaw": PI, "pitch": 0.05, "hour": 16.0, "throw": "pipe_bomb"},
	{"name": "76_throw_stone", "pos": Vector3(-30, 0, -40), "yaw": PI, "pitch": 0.12, "hour": 10.0, "throw": "stone"},
	{"name": "77_cold_night", "pos": Vector3(-26, 0, -40), "yaw": PI * 0.5, "pitch": -0.55, "hour": 23.5, "camp": true},
	{"name": "77b_fire_smoke", "pos": Vector3(-26, 0, -40), "yaw": PI * 0.5, "pitch": 0.05, "hour": 18.2, "camp": true, "camp_back": 4.5},  # v2.20.2
	{"name": "77c_fire_night", "pos": Vector3(-26, 0, -40), "yaw": PI * 0.5, "pitch": 0.0, "hour": 21.5, "camp": true, "camp_back": 4.0},  # v2.20.2
	{"name": "78_furnace", "pos": Vector3(-26, 0, -40), "yaw": PI * 0.5, "pitch": -0.2, "hour": 19.6, "forge": "furnace"},
	{"name": "79_sledgehammer", "pos": Vector3(-26, 0, -40), "yaw": PI * 0.5, "pitch": -0.05, "hour": 15.0, "forge": "sledge"},
	{"name": "80_sandstorm", "pos": Vector3(0, 0, 9), "yaw": -PI * 0.5, "pitch": -0.02, "hour": 12.0, "event": "storm"},
	{"name": "80b_sandstorm_across", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": -0.12, "hour": 12.0, "event": "storm"},  # v2.20.2
	{"name": "81_behemoth", "pos": Vector3(0, 0, 9), "yaw": -PI * 0.5, "pitch": 0.1, "hour": 17.6, "event": "boss"},
	{"name": "82_blueprint_tiers", "pos": Vector3(6, 0, 16), "yaw": 0.25, "pitch": -0.1, "hour": 16.5, "prefab_tiers": true},
	{"name": "83_compound_bunker", "pos": Vector3(2, 0, -1), "yaw": 0.0, "pitch": -0.6, "hour": 15.5, "compound": true},
	{"name": "84b_build_manual", "pos": Vector3(6, 0, 16), "yaw": 0.25, "pitch": -0.1, "hour": 16.5, "manual": "traps"},
	{"name": "84c_build_manual_ready", "pos": Vector3(6, 0, 16), "yaw": 0.25, "pitch": -0.1, "hour": 16.5, "manual": "ready"},
	{"name": "84_blueprint_menu", "pos": Vector3(6, 0, 16), "yaw": 0.25, "pitch": -0.1, "hour": 16.5, "bpmenu": true},
	{"name": "85_chest_feed", "pos": Vector3(-8, 0, 12.5), "yaw": 0.1, "pitch": -0.3, "hour": 14.0, "machines": true, "feed": true},
	{"name": "86_purifier", "pos": Vector3(5, 0, 2), "yaw": 0.0, "pitch": -0.3, "hour": 14.0, "purifier": true},
	{"name": "87_purifier_spring", "pos": Vector3(5, 0, 2), "yaw": 0.0, "pitch": -0.3, "hour": 14.0, "purifier": true, "spring": true},
	{"name": "88_sprinkler_spring", "pos": Vector3(5, 0, 2), "yaw": 0.0, "pitch": -0.3, "hour": 11.0, "sprinkler_spring": true},
	{"name": "88b_outpost_map", "pos": Vector3(5, 0, 2), "yaw": 0.0, "pitch": 0.0, "hour": 11.0, "sprinkler_spring": true, "map": true, "zoom": 8.0, "map_focus": 0},
	{"name": "89_purifier_pipe", "pos": Vector3(5, 0, 2), "yaw": 0.0, "pitch": -0.3, "hour": 14.0, "purifier_pipe": true},
	{"name": "90_water_map", "pos": Vector3(20, 0, 40), "yaw": 0.9, "pitch": 0.0, "hour": 10.0, "map": true, "water_map": true, "zoom": 4.0},
	{"name": "91_reach_ring", "pos": Vector3(8, 0, 5), "yaw": -0.1, "pitch": -0.32, "hour": 15.0, "ring": "dew_collector"},
	{"name": "93_kin_rings", "pos": Vector3(13, 0, 12), "yaw": 0.35, "pitch": -0.5, "hour": 15.0, "ring": "sprinkler", "kin": true},
	{"name": "92_hammer_reach", "pos": Vector3(8, 0, 5), "yaw": 0.0, "pitch": 0.0, "hour": 15.0, "hammer_ring": true},
	{"name": "94_base_status", "pos": Vector3(-6, 0, 10), "yaw": 2.4, "pitch": -0.1, "hour": 11.0, "base_status": true},
	{"name": "94c_status_ignored", "pos": Vector3(-6, 0, 10), "yaw": 2.4, "pitch": -0.1, "hour": 11.0, "base_status": true, "status_ignored": true},
	{"name": "94b_status_outposts", "pos": Vector3(-6, 0, 10), "yaw": 2.4, "pitch": -0.1, "hour": 11.0, "base_status": true, "status_outposts": true},
	{"name": "95_problem_map", "pos": Vector3(-6, 0, 10), "yaw": 2.4, "pitch": 0.0, "hour": 11.0, "base_status": true, "status_map": true, "zoom": 4.0, "low_gen": true},
	{"name": "95b_ignored_map", "pos": Vector3(-6, 0, 10), "yaw": 2.4, "pitch": 0.0, "hour": 11.0, "base_status": true, "status_ignored": true, "status_map": true, "zoom": 4.0},
	{"name": "96_dusk_warning", "pos": Vector3(-6, 0, 10), "yaw": 2.4, "pitch": 0.0, "hour": 18.6, "base_status": true, "dusk_warning": true},
	{"name": "98_guide_me", "pos": Vector3(-6, 0, 10), "yaw": 2.4, "pitch": 0.0, "hour": 11.0, "base_status": true, "guide_me": true},
	{"name": "99_guide_marker", "pos": Vector3(-6, 0, 10), "yaw": 0.75, "pitch": 0.1, "hour": 11.0, "base_status": true, "guide_me": true},
	{"name": "99b_guide_done", "pos": Vector3(-6, 0, 10), "yaw": 2.4, "pitch": 0.0, "hour": 11.0, "guide_done": true},
	{"name": "99c_spare_guide", "pos": Vector3(-7, 0, -1), "yaw": 0.6, "pitch": -0.2, "hour": 11.0, "water_map": true, "spare_guide": true},
	{"name": "97_top_up", "pos": Vector3(-6, 0, 10), "yaw": 2.4, "pitch": -0.1, "hour": 11.0, "base_status": true, "top_up": true},
	{"name": "97c_status_motion", "pos": Vector3(-6, 0, 10), "yaw": 2.4, "pitch": -0.1, "hour": 11.0, "base_status": true, "top_up": true, "status_motion": true},  # v2.23.8: lines coming in, glows, the L cap down
	{"name": "97b_top_up_outpost", "pos": Vector3(-6, 0, 10), "yaw": 2.4, "pitch": -0.1, "hour": 11.0, "base_status": true, "status_outposts": true, "top_up": true, "top_up_post": true},
	{"name": "08_menu", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": 0.0, "hour": 12.0, "menu": true},
	{"name": "08b_menu_hover", "pos": Vector3(0, 0, 9), "yaw": 0.0, "pitch": 0.0, "hour": 12.0, "menu": true, "hover": 4},  # v2.23.4: Settings lit as if the mouse were on it
]


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("only="):
			var want := arg.substr(5).split(",")  # one name, or several with commas
			shots = shots.filter(func(s): return s.name in want)
		elif arg.begins_with("stall="):
			stall_seconds = maxf(2.0, float(arg.substr(6)))
		elif arg == "hang_test":
			_hang_test = true
		elif arg.begins_with("from="):  # this shot and every one after it
			var first := shots.map(func(s): return s.name).find(arg.substr(5))
			if first >= 0:
				shots = shots.slice(first)
	root.get_node("Settings").hints = false  # no tips in the pictures (not saved)
	_base_preset = int(root.get_node("Settings").quality)
	_watchdog = Thread.new()
	_watchdog.start(_watch)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	frame += 1
	_beat_mutex.lock()
	_beat = frame
	_beat_mutex.unlock()
	if _hang_test and frame == 25:
		var spin := 0
		while spin >= 0:  # on purpose: never ends
			spin = (spin + 1) % 1000
	if frame == 1:
		main.add_dev_tools()  # v2.23: the test crates and horde button (developer mode's)
	if frame < 20:
		return false
	if idx >= shots.size():
		if idx == shots.size():  # once: stop the sounds first, like the game does (no leaks at exit)
			idx += 1
			_stop_watchdog()
			root.get_node("Game").quiet_then_quit(self, 0)
		return false
	var s: Dictionary = shots[idx]
	var p: Node3D = main.player
	if _wait_left >= 0.0:
		# A "wait" shot: let the world run on (game time, as frames may be slow), then the picture.
		_wait_left -= _d
		if _wait_left < 0.0:
			frame = frame - frame % 20 + 14  # the next frame takes it
		return false
	if frame % 20 == 1 and s.get("collapse", false):
		_collapse_sample()
		_wait_left = float(s.get("wait", 0.0))
	if frame % 20 == 1 and s.get("rubble", false):
		_rubble_sample(p, float(s.get("wait", 0.0)) > 1.0)
		_wait_left = float(s.get("wait", 0.0))
	if frame % 20 == 1 and s.get("corpses", false):
		_corpses_sample(p)
		_wait_left = float(s.get("wait", 0.0))
	if frame % 20 == 0:
		if not main.hud.build_card.is_processing():  # 13b_build_card held the card still
			main.hud.build_card.set_process(true)
		if not main.hud.prompt.is_processing():  # 09b_prompt_press held the prompt still
			main.hud.prompt.set_process(true)
		if not main.map_ui.is_processing():  # 12b_map_glide held the map still
			main.map_ui.set_process(true)
		if not main.base_status_ui.is_processing():  # 94d_status_motion held the page still
			main.base_status_ui.set_process(true)
		if not main.hud.pickups.is_processing():  # 10g_pickups held the feed still
			main.hud.pickups.set_process(true)
		if not main.hud.is_processing():  # 10f_hud_motion held the HUD still for its picture
			main.hud.set_process(true)
			for bar in main.hud._need_bars:
				bar.set_process(true)
			main.survival.health = 100.0  # don't carry the hit into later shots
			main.survival.food = 100.0
		for tw in _frozen:
			if tw.is_valid():
				tw.custom_step(1000.0)
		_frozen.clear()
		main.day_night.time_scale = 0.0
		main.day_night.hour = s.hour
		main.day_night._apply()
		p.set_physics_process(false)
		if s.has("target"):
			_look_at_target(p, s.target)
		else:
			var pos: Vector3 = s.pos
			if pos.y == 0:
				pos.y = main.terrain.surface_height(pos.x, pos.z)
			p.position = pos
			p.rotation.y = s.yaw
			p.head.rotation.x = s.pitch
			if s.get("look_moon", false):  # v2.11: face the moon's disc, a little below it
				var md: Vector3 = main.day_night.moon.global_transform.basis.z
				p.rotation.y = atan2(-md.x, -md.z)
				p.head.rotation.x = atan2(md.y, Vector2(md.x, md.z).length()) * 0.45
		# v2.10.4: wear a backpack for this shot only (pockets put back after).
		if s.get("devkit", false):
			if _pre_bag.is_empty():
				_pre_bag = main.inventory.save_data()
			main.inventory.load_data({})
			load("res://scripts/dev_mode.gd").start_kit(main.inventory)
		elif s.has("backpack"):
			if _pre_bag.is_empty():
				_pre_bag = main.inventory.save_data()
			main.inventory.set_bag(int(s.backpack))
			main.inventory.add_all({"water": 20, "canned_food": 10, "stone": 8, "sand": 6, "log": 3, "rope": 4, "ammo_9mm": 90, "cloth": 12, "dates": 20})
		elif not _pre_bag.is_empty():
			main.inventory.load_data(_pre_bag)
			main.inventory.extra_weight = 0.0
			_pre_bag = {}
		if s.get("inventory", false):
			if main.inventory.weight() == 0.0:
				main.inventory.add_all({"scrap": 12, "wood": 25, "nails": 37, "cloth": 3, "water": 2, "canned_food": 4})
			main.inventory_ui.open(s.inventory if s.inventory is String else "all")
		elif main.inventory_ui.is_open():
			main.inventory_ui.close()
		if s.get("death", false):
			main.survival.water = 0.0
			main.survival.damage(999.0)
		elif main.death_screen.is_open():
			main.respawn()
		if s.get("map", false):
			for place in main.places.slice(0, 15):
				main.discovered[place.key] = true
			main.interact(main.places[0].key + "_trunk")
			main.interact(main.places[0].key + "_glovebox")
			main._on_morning(2)
			main.map_ui.zoom = s.get("zoom", 1.0)
			main.map_ui.focus = s.get("map_focus", -1)  # v2.9.16: centred on an outpost
			if not main.map_ui.is_open():
				main.map_ui.toggle()
				main.map_ui.settle()  # v2.23.7: no fade or glide in the picture
		elif main.map_ui.is_open():
			main.map_ui.toggle()
		if s.get("tiers", false):
			var b = main.building
			b.load_data([])
			for i in 4:
				var slot := {"kind": "edge", "cx": 1 + i, "cz": 6, "dir": 0, "level": 0}
				var k: String = b.place("wall", slot, b.evaluate("wall", slot).y, false, i)
				b.damage(k, [60.0, 400.0, 300.0, 1200.0][i])
			main.inventory.load_data({})
			main.inventory.add_all({"hammer": 1, "scrap": 9})
			main.inventory.selected = 0
		if s.has("materials"):
			_materials_sample(int(s.materials))
		if s.get("base", false):
			_base_sample()
		if s.get("bench", false):
			main.inventory.add_all({"cloth": 5, "wood": 8, "nails": 6, "scrap": 3})
			main.inventory_ui.open_bench(main.building.slot_key({"kind": "obj", "cx": -1, "cz": 8, "dir": 0, "level": 0}))
		elif main.inventory_ui.bench_key != "":
			main.inventory_ui.close()
		if s.get("objects_moving", false):
			_objects_moving_sample(p)
		if s.get("bucket", false):
			ObjectAnim.finish_all()
			main.inventory.selected = 8  # empty hands
			main.water._dip_bucket()
			for n in [[main.water.bucket, "position:y"], [main.water._rope, "scale:y"], [main.water._rope, "position:y"], [main.water._crank, "rotation:x"]]:
				_freeze(n[0], n[1], 0.38)
		if s.get("starter_open", false) and not main.loot.is_opened(main.props.STARTER_ID):
			main.interact(main.props.STARTER_ID)  # v2.10.1: lid off, the kit in your pockets
		if s.get("melee", false):
			main.inventory.load_data({})
			main.inventory.add("machete", 1)
			main.inventory.selected = 0
			main.melee.set_item("machete")
			main.melee.play_swing(30.0)
			main.melee.swing_time = 0.12
			main.dummy.take_hit(40.0, main.dummy.global_position + Vector3(0, 1.5, 0.2), Vector3(0, 0, -1))
			main.hud.show_hitmarker("target")
		if s.get("digging", false):
			_digging_sample()
		if s.get("layers", false):
			_layers_sample()
		if s.get("pieces2", false):
			_pieces2_sample()
		if s.get("prefabs", false):
			_prefabs_sample()
		if s.get("trees", false):
			# Stand back from the biggest grove and look at it.
			var props = main.props
			var best := 0
			var best_n := 0
			for i in props.trees.size():
				var n := 0
				for t in props.trees:
					if t.node.position.distance_to(props.trees[i].node.position) < 14.0:
						n += 1
				if n > best_n:
					best_n = n
					best = i
			var c: Vector3 = props.trees[best].node.position
			var from := c + (Vector3.ZERO - c).normalized() * float(s.get("trees_dist", 22.0))
			from.y = main.terrain.surface_height(from.x, from.z)
			p.position = from
			var d := c - from
			p.rotation.y = atan2(-d.x, -d.z)
			main.inventory.load_data({})
			main.inventory.add("axe", 1)
			main.inventory.selected = 0
		if s.get("rocks", false):
			_rocks_sample(p)
		if s.get("machines", false):
			_machines_sample(p if s.get("feed", false) else null)
		if s.has("oil"):
			_oil_sample(p, str(s.oil))
		if s.get("purifier", false):
			_purifier_sample(p, s.get("spring", false))
		if s.get("sprinkler_spring", false):
			_sprinkler_spring_sample(p)
		if s.get("purifier_pipe", false):
			_purifier_pipe_sample(p)
		if s.get("water_map", false):
			_water_map_sample()
		if s.get("blast", false):
			_blast_sample(p)
		if s.get("greening", false):
			_greening_sample(s.get("can", false))
		if s.get("farm", false):
			_farm_sample(s.get("seeds", false))
		if s.get("livable", false):
			_livable_sample()
		if s.get("animals", false):
			_animals_sample()
		elif main.animals.all().size() > 0:
			main.animals.clear()
		if s.get("raid", false):
			_raid_sample()
		if s.has("oasis"):
			_oasis_sample(p, s.oasis)
		if s.has("throw"):
			_throw_sample(p, s.throw)
		elif not main.throwables.flying.is_empty() or not main.throwables.fires.is_empty():
			main.throwables.clear()
		if s.get("camp", false):
			_camp_sample(p)
			if s.has("camp_back"):  # v2.20.2: stand back to see the smoke rise
				p.position -= -p.global_transform.basis.z * float(s.camp_back)
				p.position.y = main.terrain.surface_height(p.position.x, p.position.z)
		if s.has("forge"):
			_forge_sample(p, s.forge)
		if s.has("event"):
			_event_sample(p, s.event)
		elif main.events.plan.has("storm"):
			main.events.plan = {}
			main.events.tick(0.25)
		if s.has("goals"):
			_goals_sample(s.goals)
		elif main.ending_ui.is_open():
			main.ending_ui.close()
		if s.get("horde", false):
			main.building.load_data([])
			main.building.sites_load_data([])
			main.mutants.clear()
		if s.get("support", false):
			var b = main.building
			main.terrain.load_data({})
			b.load_data([])
			for e in b.cell_edges(6, -6, 0):
				b.place("wall", e, b.evaluate("wall", e).y)
			for i in 5:
				var fs := {"kind": "cell", "cx": 6 + i, "cz": -6, "dir": 0, "level": 1}
				b.place("floor", fs, b.evaluate("floor", fs).y)
			b.collapse_unsupported()  # the fifth, at 15%, comes down
		if s.get("well", false):
			main.building.load_data([])
			main.terrain.load_data({})
			main.inventory.load_data({})
			for i in 14:
				main.dig_at(Vector3(-10.5, 0, -4.5), false, "pickaxe")
			var b = main.building
			var ws := {"kind": "obj", "cx": -6, "cz": -3, "dir": 0}
			var wk: String = b.place("well", ws, b.evaluate("well", ws).y)
			b.level_under(wk)
			b.pieces[wk].water = 4.0
			p.head.rotation.x = float(s.get("pitch", -0.3))
		if s.get("detector", false):
			main.terrain.load_data({})
			main.building.load_data([])
			main.inventory.load_data({})
			main.inventory.add("metal_detector", 1)
			main.inventory.selected = 0
			var c: Dictionary = main.caches.caches[0]
			p.position = Vector3(c.x + 4.0, main.terrain.surface_height(c.x + 4.0, c.z), c.z)
		if s.get("walker", false):
			_walker_sample(p)
		if s.has("gun"):
			_gun_sample(p, s.gun, s.aim, s.get("burst", false), s.get("reload_at", -1.0))
		elif main.guns.item != "":
			main.guns.set_item("")
			_hide_cases()
		if s.get("terminal", false) or s.get("shop", false):
			main.building.load_data([])
			main.mutants.clear()
			main.shop.cash = 340
			main.inventory.load_data({})
			main.inventory.add_all({"hammer": 1, "pistol": 1})
		if s.get("drone", false) or s.get("drone_shop", false):
			_drone_sample()
		if s.get("hint", false):
			main.building.load_data([])
			main.mutants.clear()
			main.hud.show_hint(main.hints.HINTS.welcome)
			main.hud._hint_time = 5.0
		elif main.hud.hint_box.visible:
			main.hud.hint_box.visible = false
			main.hud._hint_time = 0.0
		if s.get("upgrades", false):
			main.shop.cash = 520
			main.shop.upgrades = {"zone": 1, "storage": 0, "bench": 2, "radio": 0, "well": 1, "pump": 0}
			main.shop_ui.open()
			main.shop_ui.show_page(2)
		elif s.get("bigchest", false):
			if main.shop_ui.is_open():
				main.shop_ui.close()
			var b = main.building
			main.shop.upgrades.storage = 2
			main.apply_upgrades()
			var cs := {"kind": "obj", "cx": -1, "cz": 1, "dir": 0, "level": 0}
			var ck: String = b.slot_key(cs)
			if not b.pieces.has(ck):
				ck = b.place("chest", cs, b.evaluate("chest", cs).y)
				b.storage_of(ck).add_all({"wood": 55, "scrap": 30, "nails": 120, "cement": 4, "ammo_9mm": 90, "shells": 20})
				main.inventory.add_all({"wood": 8, "medkit": 2})
			main.inventory_ui.open_chest(ck, b.storage_of(ck))
		elif s.get("shop", false):
			main.shop_ui.open()
		elif s.get("market", false):
			main.inventory.add_all({"millet": 12, "dates": 8, "rope": 3, "saffron": 2})
			main.shop_ui.open()
			main.shop_ui.show_page(3)
		elif s.get("drone_shop", false):
			main.shop_ui.open()
			main.shop_ui.show_drone_cat(s.get("drone_cat", "Supplies"))
			main.shop_ui.show_page(true)
		elif main.shop_ui.is_open():
			main.shop_ui.close()
		if s.get("turret", false):
			_turret_sample()
		elif s.has("ring"):
			_ring_sample(s.ring, s.get("kin", false))
		elif main.build_mode.range_ring.visible and not s.get("build", false):
			main.build_mode.range_ring.visible = false
		if s.get("hammer_ring", false):
			_hammer_ring_sample(p)
		if not s.get("dusk_warning", false) and not s.get("guide_me", false):
			main.hud.stop_guide()  # v2.9.9: the siren's compass guide only in its own view (v2.9.11: and its floating !)
		if s.get("guide_done", false):  # v2.9.14: the green line with its count (as after fixing three)
			main.hud.stop_guide()
			main.hud.guide.text = load("res://scripts/base_status.gd").done_line(true, 3)
			main.hud.guide.add_theme_color_override("font_color", main.hud.GUIDE_DONE_COLOR)
			main.hud.guide.modulate.a = 1.0
			main.hud.guide.visible = true
			main.hud._guide_done_time = 30.0
		if s.get("spare_guide", false):  # v2.9.17: K on the map: the compass guide to the spare sprinkler
			load("res://scripts/spare_water.gd").toggle_guide(main.hud, main.building)
			main.hud._update_guide(0.6)
		if s.get("base_status", false):
			_base_status_sample()
			if s.get("status_outposts", false):  # v2.9.18: pieces at a claimed outpost, under its own heading
				_status_outpost_sample()
			if s.get("status_ignored", false):  # v2.9.19: the first problem skipped with N: grey [-] line after the stuck ones
				var BSi = load("res://scripts/base_status.gd")
				var ti: Array = BSi.problem_targets(BSi.entries(main.building, main.water, main.oases))
				if not ti.is_empty():
					BSi.ignore(main.building, ti[0])
				main.base_status_ui.refresh()
			if s.get("status_map", false):  # v2.9.3: the same base on the map, stuck ones marked
				main.map_ui.zoom = s.get("zoom", 1.0)
				main.map_ui.focus = -1
				if s.get("low_gen", false):  # v2.9.8: one generator a defence hangs on runs low (amber mark)
					var BSm = load("res://scripts/base_status.gd")
					for gk in main.building.keys_of(["generator"]):
						if float(main.building.pieces[gk].fuel) > 0.0 and BSm.generator_defences(main.building, gk) > 0:
							main.building.pieces[gk].fuel = 2.0
							break
				if not main.map_ui.is_open():
					main.map_ui.toggle()
					main.map_ui.settle()  # v2.23.7: no fade or glide in the picture
				main.base_status_ui.settle()  # v2.23.8: the map closed the page; no fade behind it
			if s.get("top_up", false):  # v2.9.5: L on the page loads the turrets (30 rounds: not enough), v2.9.6: and fuels the generators (2 cans)
				main.inventory.remove("ammo_9mm", main.inventory.count_of("ammo_9mm"))
				main.inventory.remove("fuel", main.inventory.count_of("fuel"))
				main.inventory.add("ammo_9mm", 30)
				main.inventory.add("fuel", 2)
				if s.get("top_up_post", false):  # v2.9.21: L pressed by outpost 1's post: the line names the outpost
					var keep: Vector3 = p.global_position
					var post: Vector3 = main.oases.list[0].post_pos
					p.global_position = Vector3(post.x, keep.y, post.z)
					main.base_status_ui.top_up()
					p.global_position = keep
				else:
					main.base_status_ui.top_up()
				_status_glow = main.base_status_ui.flash.keys()  # v2.23.8: the lines L changed (97c holds their glow)
			if s.get("guide_me", false):  # v2.9.10: K on the page: the guide line by day, page closed
				main.hud.stop_guide()
				main.base_status_ui.guide_me()
				main.base_status_ui.settle()  # v2.23.8: K closed the page; no fade in the picture
				main.hud._update_guide(0.6)
			if s.get("dusk_warning", false):  # v2.9.4: the siren's red line about defences
				if main.base_status_ui.is_open():
					main.base_status_ui.toggle()
					main.base_status_ui.settle()  # v2.23.8: gone at once, no fade in the picture
				var BSt = load("res://scripts/base_status.gd")
				for gk in main.building.keys_of(["generator"]):  # v2.9.7: one fuelled generator run low
					if float(main.building.pieces[gk].fuel) > 0.0:
						main.building.pieces[gk].fuel = 2.0
						if BSt.generator_defences(main.building, gk) > 0:
							break
				main.waves.siren.emit()
				main.hud._banner_time = 2.5
				main.hud._warning_time = 6.0  # v2.9.9: the siren also starts the "Fix next" line under the compass
		elif main.base_status_ui.is_shown():
			if main.base_status_ui.is_open():
				main.base_status_ui.toggle()
			main.base_status_ui.settle()
		if s.get("power", false):
			_power_sample()
		if s.get("traps", false):
			_traps_sample()
		if s.get("types", false):
			_types_sample(p)
		if s.get("pack", false):
			_pack_sample(p)
		if s.get("motion", false):
			_motion_sample(p)
		if s.get("bodies", false):
			_bodies_sample(p)
		if s.get("attacks", false):
			_attacks_sample(p)
		else:
			for a in main.get_tree().get_nodes_in_group("acid_splats"):
				a.queue_free()
			if _attack_wall != "":
				main.building.remove(_attack_wall)
				_attack_wall = ""
		if s.get("breakin", false):
			_breakin_sample(p)
		if s.get("nav", false):
			_nav_sample()
		if s.get("wave", false):
			_wave_sample(p)
		if s.get("summary", false):
			main.mutants.clear()
			main.hud.show_summary(main.Waves.summary_lines({"wave": 3, "cleared": false, "kills": 7, "damage": 46.0, "lost": 2, "deaths": 0}))
			main.hud._summary_time = 5.0
		if s.get("build", false):
			_build_sample()
		elif s.get("prefab_ghost", false):
			_prefabs_sample(true)
			var bm = main.build_mode
			if not bm.active:
				bm.toggle()
			if not bm.prefab_mode:
				bm.toggle_prefabs()
			bm.select(1)  # cabin
			bm.dir = 1
		elif s.get("prefab_tiers", false):
			_prefabs_sample(false, true)
			var bm = main.build_mode
			if not bm.active:
				bm.toggle()
			if not bm.prefab_mode:
				bm.toggle_prefabs()
			bm.select(0)  # shelter
			bm.prefab_tier = 2
		elif s.get("compound", false):
			_compound_sample(p)
		elif s.get("bpmenu", false):
			_prefabs_sample(false, true)
			var bm = main.build_mode
			if not bm.active:
				bm.toggle()
			if not bm.prefab_mode:
				bm.toggle_prefabs()
			bm.select(bm.Prefabs.ORDER.find("bunker"))
			bm.prefab_tier = 2
			main.blueprint_menu.open()
		elif s.has("manual"):
			var bm = main.build_mode
			if not bm.active:
				bm.toggle()
			if bm.prefab_mode:
				bm.toggle_prefabs()
			main.inventory.add_all({"wood": 20, "nails": 12, "scrap": 6})
			bm.select(bm.Building.ORDER.find("barbed_wire"))
			main.build_manual.open()
			main.build_manual.show_category(main.build_manual.category_index(s.manual))
		elif s.get("zone", false):
			main.build_mode.active = true
			main.build_mode.select(10)
		elif main.build_mode.active and not s.get("turret", false) and not s.has("ring"):
			main.build_mode.toggle()
		if not s.get("bpmenu", false) and main.blueprint_menu.is_open():
			main.blueprint_menu.close()
		if not s.has("manual") and main.build_manual.is_open():
			main.build_manual.close()
		if s.get("wave_map", false):
			main.building.load_data([])
			main.mutants.clear()
			main.waves.wave = 3
			main.waves.start_wave()
			for i in 30:
				main.waves._process(1.0)
			for m in main.mutants.alive():
				m.global_position = m.global_position * randf_range(0.3, 0.8)
				m.set_physics_process(false)
			if not main.map_ui.is_open():
				main.map_ui.toggle()
				main.map_ui.settle()  # v2.23.7: no fade or glide in the picture
		_apply_preset(s)
		if s.get("menu", false):
			main.pause_menu.open()
			if s.has("page"):
				main.pause_menu.show_page(s.page)
			if s.has("hover"):
				main.pause_menu._col.get_child(s.hover).test_hover = 1
		else:
			main.pause_menu.resume()
	elif frame % 20 == 8:
		# v2.10.5: moves started by a shot's setup end before the picture
		# (shots that show a pose part-way have frozen theirs, see _freeze).
		ObjectAnim.finish_all()
		if shots[idx].get("impacts", false):
			_impacts_sample(main.player, true)
	elif frame % 20 == 14 and shots[idx].get("impacts", false):
		_impacts_sample(main.player, false)
	elif frame % 20 == 14 and shots[idx].get("hud_motion", false):
		_hud_motion_sample()
	elif frame % 20 == 14 and shots[idx].get("pickups", false):
		_pickups_sample()
	elif frame % 20 == 14 and shots[idx].get("build_press", false):
		main.inventory.remove("nails", main.inventory.count_of("nails") - 1)  # v2.23.6: one nail, so the cost shows red
		main.hud.set_build(main.build_mode.status_text(), main.build_mode.reason if not main.build_mode.can_build else "")
		main.hud.build_card.press("Z")  # held still so the cap is down in the picture
		main.hud.build_card.step(0.04)
		main.hud.build_card.set_process(false)
	elif frame % 20 == 14 and shots[idx].get("map_glide", false):
		var mu = main.map_ui  # v2.23.7: held still part way through a zoom glide
		mu.zoom = 4.0
		mu.shown_zoom = 2.2
		mu.pulse = mu.PULSE_TIME * 0.45
		mu.step(0.0)
		mu.set_process(false)
		mu._canvas.queue_redraw()
	elif frame % 20 == 14 and shots[idx].get("status_motion", false):
		var su = main.base_status_ui  # v2.23.8: held still while the last lines come in, L down, the lines L changed glowing
		su.open_age = 0.3
		su.press("L")
		for k in _status_glow:
			su.flash[k] = su.FLASH_TIME * 0.7
		su.step(0.0)
		su.set_process(false)
	elif frame % 20 == 14 and shots[idx].get("prompt_press", false):
		main.hud.prompt.press("E")  # v2.23.3: held still so the cap is down in the picture
		main.hud.prompt.step(0.04)
		main.hud.prompt.set_process(false)
	elif frame % 20 == 15:
		DirAccess.make_dir_recursive_absolute("res://screenshots")
		if not FileAccess.file_exists("res://screenshots/.gdignore"):
			FileAccess.open("res://screenshots/.gdignore", FileAccess.WRITE).store_string("")  # keep Godot from importing the PNGs
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("res://screenshots/%s.png" % s.name)
		print("saved ", s.name)
		idx += 1
	return false


## Runs on its own thread: once a second, checks that the main loop's
## heartbeat moved. After stall_seconds without a frame it names the shot and
## sends Godot SIGSEGV, whose crash handler prints the main thread's GDScript
## backtrace (the line that loops), and the process ends.
func _watch() -> void:
	var last := -1
	var since := Time.get_ticks_msec()
	while true:
		OS.delay_msec(1000)
		_beat_mutex.lock()
		var on := _watch_on
		var b := _beat
		_beat_mutex.unlock()
		if not on:
			return
		if b != last:
			last = b
			since = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - since > stall_seconds * 1000.0:
			printerr("STALL: no frame for %d s after frame %d, at shot %d (%s)" % [int(stall_seconds), b, idx, shots[idx].name if idx < shots.size() else "-"])
			OS.execute("kill", ["-SEGV", str(OS.get_process_id())])
			return


func _stop_watchdog() -> void:
	_beat_mutex.lock()
	_watch_on = false
	_beat_mutex.unlock()
	if _watchdog and _watchdog.is_started():
		_watchdog.wait_to_finish()


## Stand 9 m from the first wreck/ruin and look at it.
func _look_at_target(p: Node3D, kind: String) -> void:
	if kind == "crate":
		var c: Dictionary = main.props.containers.filter(func(x): return x.kind == "crate")[0]
		var cp: Vector3 = c.lid.global_position
		p.position = cp + Vector3(1.4, -p.EYE_HEIGHT + 0.5, 0.6)
		var dc := cp - p.position - Vector3(0, p.EYE_HEIGHT, 0)
		p.rotation.y = atan2(-dc.x, -dc.z)
		p.head.rotation.x = atan2(dc.y, Vector2(dc.x, dc.z).length())
		return
	var list: Array = main.props.wreck_positions if kind == "wreck" else main.props.ruin_positions
	var t: Vector3 = list[0]
	var from := t + Vector3(7, 0, 6)
	from.y = main.terrain.surface_height(from.x, from.z)
	p.position = from
	var d := t - from
	p.rotation.y = atan2(-d.x, -d.z)
	p.head.rotation.x = -0.15


## v2.10.5: a gate caught mid-swing, a chest with its lid up, a lever being
## thrown and a running generator rattling and smoking, at night.
func _objects_moving_sample(p: Node3D) -> void:
	var b = main.building
	b.load_data([])
	main.mutants.clear()
	var d := {"kind": "edge", "cx": 1, "cz": 5, "dir": 0, "level": 0}
	var gate: String = b.place("doorway", d, b.evaluate("doorway", d).y)
	for e in [{"kind": "edge", "cx": 0, "cz": 5, "dir": 0, "level": 0}, {"kind": "edge", "cx": 2, "cz": 5, "dir": 0, "level": 0}]:
		b.place("wall", e, b.evaluate("wall", e).y)
	var objs := {}
	for o in [["chest", 0, 3, 0], ["switch", 1, 3, 0], ["generator", 2, 3, 0], ["fire_pit", 1, 2, 0]]:
		var slot := {"kind": "obj", "cx": o[1], "cz": o[2], "dir": o[3], "level": 0}
		objs[o[0]] = b.place(o[0], slot, b.evaluate(o[0], slot).y)
	b.pieces[objs.generator].fuel = 6.0
	b.connect_cable(objs.generator, objs.switch)
	b.pieces[objs.fire_pit].burn = 200.0
	main.day_night.restore(1, 20.4)
	main.power.tick(0.25)
	main.inventory.selected = 8  # empty hands, so the hammer hides nothing
	b.set_chest_lid(objs.chest, true)
	b.toggle_gate(gate)
	_freeze(b.pieces[gate].hinge, "rotation:y", 0.08)
	b.toggle_switch(objs.switch)
	_freeze(b.pieces[objs.switch].lever, "rotation:x", 0.07)
	# Stand south of it all and look north at the gate and the objects behind.
	var mid: Vector3 = (b.pieces[gate].node.global_position + b.pieces[objs.generator].node.global_position + b.pieces[objs.chest].node.global_position) / 3.0
	var from := mid + Vector3(-3.0, 0, -6.0)
	from.y = main.terrain.surface_height(from.x, from.z)
	p.position = from
	var dv := mid - from
	p.rotation.y = atan2(-dv.x, -dv.z)
	p.head.rotation.x = -0.12


## Holds a just-started move at `t` seconds in, so the picture shows it part-way.
func _freeze(node: Node3D, prop: String, t: float) -> void:
	var m := "anim_" + prop.replace(":", "_")
	if node == null or not node.has_meta(m):
		return
	var tw: Tween = node.get_meta(m)
	tw.pause()
	tw.custom_step(t)
	ObjectAnim._live.erase(tw)  # finish_all leaves it where it is
	_frozen.append(tw)


## A small hut using every piece near the base, and build mode on.
func _build_sample() -> void:
	var b = main.building
	if not b.pieces.is_empty():
		return
	for cx in [2, 3]:
		for cz in [5, 6]:
			var slot := {"kind": "cell", "cx": cx, "cz": cz, "dir": 0, "level": 0}
			b.place("foundation", slot, b.evaluate("foundation", slot).y)
	var walls := [["wall", 2, 5, 0], ["window", 3, 5, 0], ["wall", 2, 5, 1], ["window", 2, 6, 1],
		["window", 4, 5, 1], ["wall", 4, 6, 1], ["doorway", 2, 7, 0], ["wall", 3, 7, 0]]
	for w in walls:
		var slot := {"kind": "edge", "cx": w[1], "cz": w[2], "dir": w[3], "level": 0}
		b.place(w[0], slot, b.evaluate(w[0], slot).y)
	b.set_gate(b.slot_key({"kind": "edge", "cx": 2, "cz": 7, "dir": 0, "level": 0}), true)
	for cx in [2, 3]:
		for cz in [5, 6]:
			var slot := {"kind": "cell", "cx": cx, "cz": cz, "dir": 0, "level": 1}
			b.place("roof", slot, b.evaluate("roof", slot).y)
	var st := {"kind": "cell", "cx": 4, "cz": 6, "dir": 0, "level": 0}
	b.place("stairs", st, b.evaluate("stairs", st).y)
	main.inventory.add_all({"wood": 20, "nails": 20})
	main.build_mode.active = true
	main.build_mode.select(1)
	main.build_mode.dir = 0


## A chest, a workbench and spike barricades near the zone edge (v0.11).
## v2.16: what each material looks like. 0: walls and foundations in the four
## tiers plus a brick wall, undamaged; 1: wood and stone walls whole, cracked
## and badly cracked, side by side.
## v2.23.1: a hit just taken (health's pale trail), food filling up with its
## shine and slot 3 swelling as it is picked; the HUD is held still for the
## picture (frames here can be half a second) and let go at the next shot.
func _hud_motion_sample() -> void:
	var hud = main.hud
	var sv = main.survival
	sv.health = 100.0
	sv.food = 35.0
	hud._update_needs()
	for bar in hud._need_bars:
		bar.snap(bar.value)
	sv.damage(42.0)
	sv.food = 85.0
	hud._update_needs()
	for bar in hud._need_bars:
		bar.step(0.12)
		bar.set_process(false)
	main.select_hotbar(2)
	hud.step_hotbar(0.07)
	hud.set_process(false)


## v2.23.2: the feed part-way: settled cards (an alert, a counted repeat, item
## gains with icons), one just added to (bumping) and one sliding in; the
## banner as it pops in. Held still for the picture like 10f_hud_motion.
func _pickups_sample() -> void:
	var hud = main.hud
	var f = hud.pickups
	for c in f.get_children():
		f.remove_child(c)
		c.queue_free()
	hud.show_pickup(["Stone wall was destroyed!", "+3 Scrap metal", "+2 Nails", "Repaired wooden wall", "Repaired wooden wall", "+1 Canned food"])
	for i in 20:
		f.step(0.05)
	hud.show_pickup(["+4 Scrap metal"])
	for i in 8:
		f.step(0.05)
	hud.show_pickup(["+2 Water bottle"])
	for i in 3:
		f.step(0.03)
	f.set_process(false)
	hud.show_banner("Night 3")
	hud.banner.modulate.a = 1.0
	hud.banner.scale = Vector2.ONE * hud.banner_scale(0.12)
	hud.set_process(false)


func _materials_sample(which: int) -> void:
	var b = main.building
	b.load_data([])
	main.inventory.load_data({})
	main.inventory.add_all({"hammer": 1})
	main.inventory.selected = 0
	if which == 0:
		for i in 4:
			var f := {"kind": "cell", "cx": 1 + i, "cz": 6, "dir": 0, "level": 0}
			b.place("foundation", f, b.evaluate("foundation", f).y, false, i)
		for i in 4:
			var w := {"kind": "edge", "cx": 1 + i, "cz": 6, "dir": 0, "level": 0}
			b.place("wall", w, b.evaluate("wall", w).y, false, i)
		var bw := {"kind": "edge", "cx": 5, "cz": 6, "dir": 0, "level": 0}
		b.place("brick_wall", bw, b.evaluate("brick_wall", bw).y)
		return
	for i in 6:
		var w := {"kind": "edge", "cx": i, "cz": 7, "dir": 0, "level": 0}
		var tier := 0 if i < 3 else 2
		var k: String = b.place("wall", w, b.evaluate("wall", w).y, false, tier)
		b.damage(k, b.max_hp(b.pieces[k]) * [0.0, 0.5, 0.8][i % 3])


## v2.19.1: the row of walls (each material) and its foundations broken at
## once, so their rubble falls; a "wait" shot lets it land and settle first.
## v2.19.3: walkers killed on a dune slope (falling down, up and across it),
## one by a sledgehammer-hard blow; the camera looks across the slope.
func _corpses_sample(p: Node3D) -> void:
	var ms = main.mutants
	ms.clear()
	var t = main.terrain
	var best := {}
	for ix in 30:
		for iz in 30:
			var x := -150.0 + ix * 5.0
			var z := -150.0 + iz * 5.0
			var g := Vector2(t.surface_height(x + 0.5, z) - t.surface_height(x - 0.5, z), t.surface_height(x, z + 0.5) - t.surface_height(x, z - 0.5))
			if g.length() > 0.35 and g.length() < 0.7 and (best.is_empty() or g.length() > best.s):
				best = {"p": Vector3(x, t.surface_height(x, z), z), "down": Vector3(-g.x, 0, -g.y).normalized(), "s": g.length()}
	if best.is_empty():
		return
	var c: Vector3 = best.p
	var down: Vector3 = best.down
	var across := Vector3(-down.z, 0, down.x)
	var kills := [[-3.2, -across, 8.0], [-1.6, down, 0.5], [0.0, -down, 0.5], [1.6, across, 0.5]]
	for k in kills:
		var m = ms.spawn("walker", c + across * float(k[0]))
		m.take_hit(9999.0, m.global_position + Vector3(0, 1.2, 0), k[1], k[2])
	# Look up the slope at them from downhill and to one side.
	var from: Vector3 = c - across * 0.6 + down * 4.6 + across * 2.2
	from.y = t.surface_height(from.x, from.z)
	p.position = from
	var aim: Vector3 = c - across * 0.2 + Vector3(0, 0.3, 0) - (from + Vector3(0, p.EYE_HEIGHT, 0))
	p.rotation.y = atan2(-aim.x, -aim.z)
	p.head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())


## v2.19.2: a two-room shed with a concrete floor and walls upstairs and three
## walkers inside; its ground walls are knocked out, so the upstairs comes down
## on them. The camera stands off to the south-east. For the later picture
## the walkers are held where they stood (or they would come for you).
func _rubble_sample(p: Node3D, still: bool) -> void:
	var b = main.building
	var ms = main.mutants
	ms.clear()
	var cx := 40
	var cz := 40
	for k in b.pieces.keys():
		if b.pieces.has(k) and b.pieces[k].slot.cx >= cx - 1 and b.pieces[k].slot.cx <= cx + 3 and b.pieces[k].slot.cz >= cz - 1 and b.pieces[k].slot.cz <= cz + 2:
			b.remove(k)
	for c in [[cx, cz], [cx + 1, cz]]:
		var fs := {"kind": "cell", "cx": c[0], "cz": c[1], "dir": 0, "level": 0}
		b.place("foundation", fs, b.evaluate("foundation", fs).y, false, 2)
	var walls: Array = []
	for e in [[cx, cz, 0], [cx, cz, 1], [cx + 1, cz, 0], [cx + 2, cz, 1], [cx + 1, cz, 1]]:
		var es := {"kind": "edge", "cx": e[0], "cz": e[1], "dir": e[2], "level": 0}
		walls.append(b.place("wall", es, b.evaluate("wall", es).y, false, 0))
	var top: float = b.foundation_top(cx, cz)
	for c in [[cx, cz], [cx + 1, cz]]:
		var gs := {"kind": "cell", "cx": c[0], "cz": c[1], "dir": 0, "level": 1}
		b.place("floor", gs, top + b.WALL_H, false, 3)
	for e in [[cx, cz, 0], [cx + 1, cz, 0], [cx, cz, 1], [cx + 2, cz, 1]]:
		var es := {"kind": "edge", "cx": e[0], "cz": e[1], "dir": e[2], "level": 1}
		b.place("wall", es, top + b.WALL_H, false, 2)
	for at in [Vector3(cx * 2.0 + 0.9, top, cz * 2.0 + 1.2), Vector3(cx * 2.0 + 2.9, top, cz * 2.0 + 0.9), Vector3(cx * 2.0 + 2.2, top, cz * 2.0 + 2.6)]:
		var m = ms.spawn("walker", at)
		m.global_position.y = top  # spawn puts it on the sand
		m.rotation.y = PI * 0.8
		m.set_physics_process(not still)
	for k in walls:
		if k != "":
			b.damage(k, 999999.0)
	var from := Vector3(cx * 2.0 + 6.5, 0, cz * 2.0 + 8.0)
	from.y = main.terrain.surface_height(from.x, from.z)
	p.position = from
	var aim: Vector3 = Vector3(cx * 2.0 + 2.0, top + 1.2, cz * 2.0 + 1.0) - (from + Vector3(0, p.EYE_HEIGHT, 0))
	p.rotation.y = atan2(-aim.x, -aim.z)
	p.head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())


func _collapse_sample() -> void:
	var b = main.building
	for k in b.pieces.keys():
		if b.pieces.has(k) and b.pieces[k].type in ["wall", "brick_wall"]:
			b.damage(k, 999999.0)


## v2.20.1: bullets into each wall material and the sand: a few earlier holes,
## then fresh hits caught in the air a moment later.
func _impacts_sample(p: Node3D, marks: bool) -> void:
	var fx = main.effects
	var cam: Camera3D = p.camera
	var space := cam.get_world_3d().direct_space_state
	var targets: Array = []
	for k in main.building.pieces:
		var rec: Dictionary = main.building.pieces[k]
		if rec.type in ["wall", "brick_wall"]:
			targets.append((rec.node as Node3D).global_position + Vector3(0, 1.3, 0))
	targets.append(cam.global_position + (-cam.global_transform.basis.z * Vector3(1, 0, 1)).normalized() * 4.0 + Vector3(0, -1.6, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for t in targets:
		for i in (5 if marks else 1):
			var aim: Vector3 = t + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5), 0)
			var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + (aim - cam.global_position) * 2.0, 1, [p.get_rid()])
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				fx.hit_collider(hit.position, hit.normal, hit.collider)


func _base_sample() -> void:
	var b = main.building
	if b.pieces.has(b.slot_key({"kind": "obj", "cx": -1, "cz": 8, "dir": 0, "level": 0})):
		return
	var f := {"kind": "cell", "cx": -3, "cz": 8, "dir": 0, "level": 0}
	b.place("foundation", f, b.evaluate("foundation", f).y)
	for o in [["chest", -3, 8, 0], ["workbench", -1, 8, 0], ["spikes", 0, 10, 0], ["spikes", 1, 10, 0], ["spikes", -1, 10, 0]]:
		var slot := {"kind": "obj", "cx": o[1], "cz": o[2], "dir": o[3], "level": 0}
		b.place(o[0], slot, b.evaluate(o[0], slot).y)


## Two walkers coming at you and one lying dead (v0.13).
func _walker_sample(p: Node3D) -> void:
	var ms = main.mutants
	ms.clear()
	var fwd := -p.global_transform.basis.z
	var right := p.global_transform.basis.x
	var spots := [fwd * 3.2 + right * 0.6, fwd * 7.5 - right * 2.5, fwd * 5.0 + right * 3.5]
	for i in spots.size():
		var w = ms.spawn("walker", p.position + spots[i])
		w.rotation.y = p.rotation.y + PI - 0.3 * (i - 1)
		w.set_physics_process(false)
		w._anim_t = 1.0 + i * 1.7
		w._animate(0.0, 2.5)
		if i == 0:
			w._attack_t = 0.4
			w._animate(0.0, 0.5)
		if i == 2:
			w.take_hit(200.0, w.global_position, -fwd)
	main.inventory.load_data({})
	main.inventory.add("machete", 1)
	main.inventory.selected = 0
	main.melee.set_item("machete")


## A night wave walking in on the base, with the wave counter on the HUD (v0.14).
func _wave_sample(p: Node3D) -> void:
	var ms = main.mutants
	ms.clear()
	# (v2.23.1) 14c_damage's wall row stands on the line the camera uses here
	# (z = 14), so in a full run it hung over the view as a dark slab: clear the
	# pieces so the shot looks the same as when it is taken alone.
	main.building.load_data([])
	main.waves.wave = 3
	main.waves.active = true
	main.waves.to_spawn = 3
	var fwd := -p.global_transform.basis.z
	var right := p.global_transform.basis.x
	for i in 6:
		var w = ms.spawn("walker", p.position + fwd * (9.0 + i * 3.5) + right * ((i % 3) - 1) * 3.0)
		w.make_hunter(Vector3.ZERO)
		w.rotation.y = p.rotation.y + PI
		w.set_physics_process(false)
		w._anim_t = i * 1.3
		w._animate(0.0, 2.2)
	main.inventory.load_data({})
	main.inventory.add("pipe", 1)
	main.inventory.selected = 0
	main.melee.set_item("pipe")


## Walkers tearing at a wall line north-west of the flag; one wall just gave way (v0.15).
## Kept 8 m west of the main well (v2.13.1) so its frame doesn't fill the view.
func _breakin_sample(p: Node3D) -> void:
	var b = main.building
	var ms = main.mutants
	main.waves.active = false  # (v2.14) the wave from 20_wave would "clear" and cover the view with its summary
	main.hud._summary_time = 0.0
	main.hud.summary.visible = false  # (v2.15) zeroing the timer alone left it on screen
	b.load_data([])
	ms.clear()
	var keys := []
	for cx in [-6, -5, -4, -3, -2]:
		var slot := {"kind": "edge", "cx": cx, "cz": -5, "dir": 0, "level": 0}
		keys.append(b.place("wall", slot, b.evaluate("wall", slot).y, false, 1 if cx == -2 else 0))
	b.damage(keys[1], 190.0)
	b.damage(keys[3], 120.0)
	for i in 3:
		var w = ms.spawn("walker", [Vector3(-6.8, 0, -10.8 + 4.0), Vector3(-10.5, 0, -10.5), Vector3(-3.5, 0, -10.8)][i])
		w.rotation.y = PI
		w.set_physics_process(false)
		w._anim_t = i * 2.0
		w._attack_t = [0.35, 0.2, 0.42][i]
		w._animate(0.0, 0.3)
	b.damage(keys[2], 9999.0)
	main.mutants.night = true


## v1.10: a walled yard with its gate open on the south side, the paths the
## nav field gives from three spots outside (yellow dots), and walkers on them.
func _nav_sample() -> void:
	var b = main.building
	var ms = main.mutants
	b.load_data([])
	ms.clear()
	for c in main.get_children():
		if c.name.begins_with("NavDots"):
			c.queue_free()
	var cx0 := 5
	var cz0 := 5
	for dz in 3:
		for dx in 3:
			var f := {"kind": "cell", "cx": cx0 + dx, "cz": cz0 + dz, "dir": 0, "level": 0}
			b.place("foundation", f, b.evaluate("foundation", f).y)
	for k in 3:
		for e in [
			{"kind": "edge", "cx": cx0 + k, "cz": cz0, "dir": 0, "level": 0},
			{"kind": "edge", "cx": cx0 + k, "cz": cz0 + 3, "dir": 0, "level": 0},
			{"kind": "edge", "cx": cx0, "cz": cz0 + k, "dir": 1, "level": 0},
			{"kind": "edge", "cx": cx0 + 3, "cz": cz0 + k, "dir": 1, "level": 0},
		]:
			var door: bool = e.cz == cz0 + 3 and e.dir == 0 and k == 1
			b.place("doorway" if door else "wall", e, b.evaluate("wall", e).y, door)
	var nav = main.nav
	var f = nav.compute_now("player", Vector3(13, 0, 12))
	var dots := MultiMeshInstance3D.new()
	dots.name = "NavDots"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sphere := SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.32
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.7, 0.1)
	sphere.material = mat
	mm.mesh = sphere
	var pts: Array = []
	var starts := [Vector3(13, 0, 1), Vector3(1, 0, 13), Vector3(26, 0, 6)]
	for st in starts:
		for c in nav.trace(f, st):
			pts.append(nav.cell_point(c) + Vector3(0, 0.25, 0))
	mm.instance_count = pts.size()
	for i in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis(), pts[i]))
	dots.multimesh = mm
	main.add_child(dots)
	for i in starts.size():
		var path: Array = nav.trace(f, starts[i])
		var at: Vector3 = nav.cell_point(path[mini(6, path.size() - 1)])
		var nx: Vector3 = nav.cell_point(path[mini(7, path.size() - 1)])
		var w = ms.spawn(["walker", "runner", "walker"][i], at)
		w.look_at_from_position(at, Vector3(nx.x, at.y, nx.z) if nx.distance_to(at) > 0.1 else at + Vector3.FORWARD)
		w.set_physics_process(false)
		w._anim_t = i * 1.7
		w._animate(0.0, 2.0)


## Walker, runner, brute and spitter in a row, and a glob of acid in the air (v0.16).
## v2.13: a pack spread round a spot 6 m ahead (as it rings you), a Runner
## swinging round the side, a hurt Runner backing off with its arms up and a
## Spitter sidestepping to get a clear shot.
func _pack_sample(p: Node3D) -> void:
	var ms = main.mutants
	main.hud._summary_time = 0.0
	main.hud.summary.visible = false  # (v2.15) the summary from 20_wave covered this shot
	ms.clear()
	var Crowd = load("res://scripts/crowd.gd")
	var fwd := -p.global_transform.basis.z
	var right := p.global_transform.basis.x
	var c: Vector3 = p.position + fwd * 4.2
	var angles: Array[float] = []
	var dists: Array[float] = []
	for i in 9:  # they came from the far side, bunched up
		var a := atan2(fwd.z, fwd.x) + (i - 4) * 0.08
		angles.append(a)
		dists.append(3.0 + i * 0.2)
	var slots: Array[Vector2] = Crowd.assign(angles, dists)
	for i in slots.size():
		var at: Vector3 = c + Vector3(cos(slots[i].x), 0, sin(slots[i].x)) * slots[i].y
		var w = ms.spawn("brute" if i == 3 else "walker", at)
		var to: Vector3 = c - w.position
		w.rotation.y = atan2(-to.x, -to.z)
		w.set_physics_process(false)
		w._anim_t = i * 1.1
		w._animate(0.0, 0.6)
		if i % 3 == 0:
			w._attack_t = 0.35
			w._animate(0.0, 0.3)
	var r = ms.spawn("runner", c + right * 3.6 + fwd * 1.2)
	var rf: Vector3 = Crowd.flank_point(c, -fwd, 1.0) - r.position
	r.rotation.y = atan2(-rf.x, -rf.z)
	r.set_physics_process(false)
	r._anim_t = 0.8
	r._animate(0.0, 6.0)
	var h = ms.spawn("runner", c - right * 3.4 + fwd * 1.0)
	var hf: Vector3 = c - h.position
	h.rotation.y = atan2(-hf.x, -hf.z)
	h.retreat_t = 1.0
	h._lean = 0.12
	h.set_physics_process(false)
	h._anim_t = 2.0
	h._animate(0.0, 3.0)
	h._model.rotation.x = 0.16
	var sp = ms.spawn("spitter", c + fwd * 4.5 + right * 3.0)
	var sf: Vector3 = c - sp.position
	sp.rotation.y = atan2(-sf.x, -sf.z)
	sp._lean = -0.14
	sp.set_physics_process(false)
	sp._animate(0.0, 1.4)


## v2.15: a walker at the top of its wind-up (arms up, leaning back, eyes
## flaring), a Runner's blow landing, a Brute pawing the sand before a charge,
## a Spitter swelling its throat, and acid eating into a wall and the sand.
func _attacks_sample(p: Node3D) -> void:
	var ms = main.mutants
	var b = main.building
	main.hud._summary_time = 0.0
	main.hud.summary.visible = false
	ms.clear()
	b.load_data([])
	main.mutants.night = false
	var fwd := -p.global_transform.basis.z
	var right := p.global_transform.basis.x
	var face := p.rotation.y + PI  # mutants face back at you
	var poses := [["walker", fwd * 3.4 - right * 2.4], ["runner", fwd * 4.0 + right * 0.9], ["brute", fwd * 8.5 - right * 1.4], ["spitter", fwd * 10.5 - right * 6.0]]
	for i in poses.size():
		var m = ms.spawn(poses[i][0], p.position + poses[i][1])
		m.rotation.y = face
		m.set_physics_process(false)
		m._anim_t = i * 1.3
		match poses[i][0]:
			"walker":
				m.state = m.State.ATTACK
				m._attack_t = 0.5
			"runner":
				m.state = m.State.ATTACK
				m._attack_t = m.stats.windup + 0.06
				m._lunge = 0.9
			"brute":
				m.state = m.State.CHARGE
				m.charge_phase = 1
				m._charge_t = 0.62
			"spitter":
				m.state = m.State.SPIT
				m._attack_t = 0.62
		m._animate(0.0, 0.0)
		m._model.rotation.x = m._attack_lean
	# A concrete wall to the right with acid eating into it, and acid on the sand.
	var at: Vector3 = p.position + fwd * 6.0 + right * 5.0
	var slot := {"kind": "edge", "cx": floori(at.x / 2.0), "cz": floori(at.z / 2.0), "dir": 0, "level": 0}
	var key: String = b.place("wall", slot, b.evaluate("wall", slot).y, false, 2)
	_attack_wall = key
	var wn: Node3D = b.pieces[key].node
	var n: Vector3 = wn.global_transform.basis.z
	n = Vector3(n.x, 0, n.z).normalized()
	if n.dot(p.position - wn.global_position) < 0.0:
		n = -n  # the face toward you
	var AcidSplat = load("res://scripts/acid_splat.gd")
	var spots := [AcidSplat.spawn(ms, wn.global_position + n * 0.12 + Vector3(0.3, 1.4, 0), n),
		AcidSplat.spawn(ms, wn.global_position + n * 0.12 + Vector3(-0.5, 0.7, 0.2), n)]
	var g: Vector3 = p.position + fwd * 2.8 - right * 0.6
	g.y = main.terrain.surface_height(g.x, g.z)
	spots.append(AcidSplat.spawn(ms, g, Vector3.UP))
	for sp in spots:
		sp._physics_process(0.5)
		sp.set_physics_process(false)


## v2.18: a walker mid-stride, a Runner sprinting, a Brute plodding, a walker
## flinching (and flashing) from a hit on its left, one falling over
## backwards from a blow, and a Spitter waddling.
func _motion_sample(p: Node3D) -> void:
	var ms = main.mutants
	main.hud._summary_time = 0.0
	main.hud.summary.visible = false
	ms.clear()
	main.mutants.night = false
	var fwd := -p.global_transform.basis.z
	var right := p.global_transform.basis.x
	var side := p.rotation.y + PI * 0.5  # walking across your view, to the right
	var poses := [["walker", fwd * 6.5 - right * 4.6, side, 1.1, 0.9],
		["runner", fwd * 10.0 + right * 0.3, side, 6.4, 2.0],
		["brute", fwd * 13.0 - right * 5.5, side, 1.7, 0.6],
		["walker", fwd * 4.4 - right * 0.9, p.rotation.y + PI, 0.0, 0.0],
		["walker", fwd * 6.0 + right * 1.6, p.rotation.y + PI - 0.9, 0.0, 0.0],
		["spitter", fwd * 15.0 - right * 2.5, side, 1.0, 2.6]]
	for i in poses.size():
		var m = ms.spawn(poses[i][0], p.position + poses[i][1])
		m.rotation.y = poses[i][2]
		m.set_physics_process(false)
		m._anim_t = poses[i][4]
		m._animate(0.0, poses[i][3])
		if i == 3:  # hit from its left: flinches right, flashes
			m.take_hit(9.0, m.global_position + Vector3(0, 1.2, 0), m.global_transform.basis.x)
			m.body.flinch = 0.85
			m.body.flash = 0.16
			m._animate(0.0, 0.0)
			m._model.rotation.x = 0.1
		elif i == 4:  # killed by a blow from the front: falling over backwards
			m.take_hit(999.0, m.global_position + Vector3(0, 1.2, 0), -m.global_transform.basis.z)
			m.body.flash = 0.0
			m._pose_dead(0.6)
	main.hud.hint_box.visible = false
	main.inventory.load_data({})
	main.inventory.add("machete", 1)
	main.inventory.selected = 0
	main.melee.set_item("machete")


## v2.18: the bodies up close in daylight: a Walker, a Runner, a Brute and a
## Spitter standing in a row, breathing.
func _bodies_sample(p: Node3D) -> void:
	var ms = main.mutants
	ms.clear()
	var fwd := -p.global_transform.basis.z
	var right := p.global_transform.basis.x
	var kinds := ["walker", "runner", "brute", "spitter", "walker"]
	for i in kinds.size():
		var w = ms.spawn(kinds[i], p.position + fwd * (4.6 + (0.8 if kinds[i] == "brute" else 0.0)) + right * ((i - 2.8) * 1.45))
		w.rotation.y = p.rotation.y + PI + (i - 2.0) * 0.25
		w.set_physics_process(false)
		w._anim_t = i * 0.7
		w._animate(0.0, 0.0)
	main.inventory.load_data({})
	main.inventory.add("machete", 1)
	main.inventory.selected = 0
	main.melee.set_item("machete")


func _types_sample(p: Node3D) -> void:
	var ms = main.mutants
	ms.clear()
	var fwd := -p.global_transform.basis.z
	var right := p.global_transform.basis.x
	var kinds := ["runner", "walker", "brute", "spitter"]
	for i in kinds.size():
		var w = ms.spawn(kinds[i], p.position + fwd * (6.5 + (i % 2) * 1.5) + right * (i - 1.5) * 2.2)
		w.rotation.y = p.rotation.y + PI
		w.set_physics_process(false)
		w._anim_t = i * 1.1
		w._animate(0.0, 1.5)
	var sp = ms.alive()[3]
	ms._on_spat(sp.global_position + Vector3(0, 1.4, 0) + fwd * -1.2, Vector3.ZERO, sp)
	for g in ms.spits():
		g.set_physics_process(false)
	main.inventory.load_data({})
	main.inventory.add("machete", 1)
	main.inventory.selected = 0
	main.melee.set_item("machete")


## The pistol at the hip, or aimed with the muzzle flashing at a walker (v0.17).
## Spent cases held in the air for 26b go away.
func _hide_cases() -> void:
	main.guns.set_process(true)  # 26d holds the gun still mid-reload
	for c in main.guns._cases:
		c[0].visible = false


func _gun_sample(p: Node3D, gun: String, aimed: bool, burst := false, reload_at := -1.0) -> void:
	_hide_cases()
	var ms = main.mutants
	ms.clear()
	var w = ms.spawn("walker", p.position - p.global_transform.basis.z * (25.0 if gun == "rifle" else 9.0))
	w.rotation.y = p.rotation.y + PI
	w.set_physics_process(false)
	w._animate(0.0, 2.0)
	main.inventory.load_data({})
	main.inventory.add_all({gun: 1, main.guns.GUNS[gun].ammo: 24})
	main.inventory.selected = 0
	main.melee.set_item("")
	main.guns.set_item(gun)
	main.guns.raise_t = 0.0
	main.guns.mag = {gun: 3}
	main.guns.set_ads(aimed)
	main.guns.ads_amount = 1.0 if aimed else 0.0
	if aimed and gun == "pistol":
		main.guns._flash.visible = true
		main.guns._flash_t = 30.0
		main.guns._kick = 0.4
	if burst:  # mid-burst: a few rounds gone, cases in the air, the crosshair opened up
		var g = main.guns
		g.mag = {gun: 30}
		for i in 5:
			g._cooldown = 0.0
			g.raise_t = 0.0
			g.try_fire()
			g._fly_cases(0.025)
		g.player.head.rotation.x = -0.03
		g.player.rotation.y = p.rotation.y
		g._flash.visible = true
		g._flash_t = 30.0
		g._kick = 0.6
		g._action_t = 0.02
		for c in g._cases:
			c[1] = Vector3.ZERO  # hold them in the air for the picture
			c[2] = Vector3.ZERO
			c[3] = -30.0
		g._process(0.0)
		g.set_process(false)  # gravity would pull the cases down before the picture
	if reload_at >= 0.0:
		main.guns.mag = {gun: 0}
		main.guns.start_reload()
		main.guns.reload_t = reload_at * float(main.guns.GUNS[gun].reload)
		main.guns._process(0.0)
		main.guns.set_process(false)  # held there for the picture
		for c in main.guns._cases:
			c[0].visible = false  # the dropped shells sit right in front of the eye in a still


## A line of traps north of the flag, a walker caught in the wire and a mine going off (v0.19).
func _traps_sample() -> void:
	var b = main.building
	var ms = main.mutants
	b.load_data([])
	ms.clear()
	for o in [["spike_strip", -1, -2], ["spike_strip", 0, -2], ["spike_strip", 1, -2], ["barbed_wire", -1, -4], ["barbed_wire", 0, -4], ["barbed_wire", 1, -4], ["landmine", -1, -6], ["landmine", 1, -6]]:
		var slot := {"kind": "obj", "cx": o[1], "cz": o[2], "dir": 0, "level": 0}
		b.place(o[0], slot, b.evaluate(o[0], slot).y)
	var w = ms.spawn("walker", Vector3(1.5, 0, -6.8))
	w.rotation.y = PI
	w.set_physics_process(false)
	w._animate(0.0, 0.5)
	main.traps._explosion(Vector3(-3.5, main.terrain.surface_height(-3.5, -11), -11))


## A generator powering floodlights and an electric fence at night, and a fire pit (v0.20).
func _power_sample() -> void:
	var b = main.building
	var ms = main.mutants
	b.load_data([])
	ms.clear()
	var g: String = ""
	for o in [["generator", "obj", 0, 2, 0], ["floodlight", "obj", -2, 0, 0], ["floodlight", "obj", 3, 0, 0], ["fire_pit", "obj", 2, 3, 0],
			["electric_fence", "edge", -2, -1, 0], ["electric_fence", "edge", -1, -1, 0], ["electric_fence", "edge", 0, -1, 0], ["electric_fence", "edge", 1, -1, 0], ["electric_fence", "edge", 2, -1, 0]]:
		var slot := {"kind": o[1], "cx": o[2], "cz": o[3], "dir": o[4], "level": 0}
		var k: String = b.place(o[0], slot, b.evaluate(o[0], slot).y)
		if o[0] == "generator":
			g = k
		if o[0] == "fire_pit":
			b.pieces[k].burn = 200.0
	b.pieces[g].fuel = 6.0
	# Cables from the generator through a switch (v1.8).
	var sw: String = b.place("switch", {"kind": "obj", "cx": 1, "cz": 1, "dir": 0, "level": 0}, b.evaluate("switch", {"kind": "obj", "cx": 1, "cz": 1, "dir": 0, "level": 0}).y, true)
	b.connect_cable(g, sw)
	for k in b.keys_of(["floodlight", "electric_fence"]):
		b.connect_cable(sw, k)
	main.day_night.restore(1, 22.0)
	main.power.tick(0.25)
	for i in 2:
		var w = ms.spawn("walker", Vector3(-1.0 + i * 3.0, 0, -5.5))
		w.rotation.y = PI
		w.set_physics_process(false)
		w._animate(0.0, 1.0)


## A turret firing at a walker, and build mode placing a second with its range circle (v0.21).
func _turret_sample() -> void:
	var b = main.building
	var ms = main.mutants
	b.load_data([])
	ms.clear()
	var slot := {"kind": "obj", "cx": 4, "cz": -3, "dir": 0, "level": 0}
	var k: String = b.place("turret", slot, b.evaluate("turret", slot).y)
	var rec: Dictionary = b.pieces[k]
	rec.ammo = 120
	rec.head.rotation.y = -0.35
	rec.gun.rotation.x = 0.02
	rec.flash.visible = true
	var w = ms.spawn("walker", rec.node.global_position + Vector3(4.5, 0, -12))
	w.rotation.y = PI - 0.4
	w.set_physics_process(false)
	w._animate(0.0, 2.0)
	main.turrets.set_physics_process(false)
	main.inventory.load_data({})
	main.inventory.add_all({"scrap": 40, "nails": 20, "wood": 4})
	main.shop.unlocked["turret"] = true
	main.build_mode.active = true
	main.build_mode.select(b.ORDER.find("turret"))


## Placing a piece with a reach circle (v2.8.5), next to a sprinkler already built.
func _ring_sample(type: String, kin := false) -> void:
	var b = main.building
	b.load_data([])
	main.mutants.clear()
	var slot := {"kind": "obj", "cx": 5, "cz": -1, "dir": 0, "level": 0}
	b.place("sprinkler", slot, b.evaluate("sprinkler", slot).y)
	if kin:  # v2.8.7: more built sprinklers and a dew collector, whose circles show too
		for c in [Vector2i(2, -2), Vector2i(8, -2), Vector2i(1, 2)]:
			var ks := {"kind": "obj", "cx": c.x, "cz": c.y, "dir": 0, "level": 0}
			var kt := "sprinkler" if c.y != 2 else "dew_collector"
			b.place(kt, ks, b.evaluate(kt, ks).y)
	main.inventory.load_data({})
	main.inventory.add_all({"scrap": 40, "nails": 20, "wood": 10, "kit_dew": 1})
	main.shop.unlocked[type] = true
	main.build_mode.active = true
	if main.build_mode.prefab_mode:  # an earlier view left ready-made buildings on
		main.build_mode.toggle_prefabs()
	main.build_mode.select(b.ORDER.find(type))


## v2.8.6: the hammer pointed at a built sprinkler shows its 5 m reach circle
## (outside build mode); a dew collector stands further off without one, and
## a second sprinkler behind shares some of its squares (the prompt counts them).
func _hammer_ring_sample(p: Node3D) -> void:
	var b = main.building
	b.load_data([])
	main.mutants.clear()
	if main.build_mode.active:
		main.build_mode.toggle()
	var slot := {"kind": "obj", "cx": 5, "cz": -1, "dir": 0, "level": 0}
	var key: String = b.place("sprinkler", slot, b.evaluate("sprinkler", slot).y)
	var dslot := {"kind": "obj", "cx": 9, "cz": -4, "dir": 0, "level": 0}
	b.place("dew_collector", dslot, b.evaluate("dew_collector", dslot).y)
	# v2.8.9: a second sprinkler behind it, so the prompt splits the squares.
	var s2 := {"kind": "obj", "cx": 6, "cz": -3, "dir": 0, "level": 0}
	b.place("sprinkler", s2, b.evaluate("sprinkler", s2).y)
	main.inventory.load_data({})
	main.inventory.add_all({"hammer": 1})
	main.inventory.selected = 0
	var t: Vector3 = b.pieces[key].node.global_position + Vector3(0, 0.4, 0)
	var from := t + Vector3(-1.2, 0, 2.6)
	from.y = main.terrain.surface_height(from.x, from.z)
	p.position = from
	var d := t - from - Vector3(0, p.EYE_HEIGHT, 0)
	p.rotation.y = atan2(-d.x, -d.z)
	p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


## v2.9: the base status page with a few machines in different states.
func _base_status_sample() -> void:
	var b = main.building
	b.load_data([])
	main.mutants.clear()
	if main.build_mode.active:
		main.build_mode.toggle()
	if main.map_ui.is_open():
		main.map_ui.toggle()
	var put := func(type: String, cx: int, cz: int) -> String:
		var slot := {"kind": "obj", "cx": cx, "cz": cz, "dir": 0, "level": 0}
		return b.place(type, slot, b.evaluate(type, slot).y)
	var g: String = put.call("generator", -6, 6)
	b.pieces[g].fuel = 4.0
	var saw: String = put.call("sawmill", -4, 6)
	b.pieces[saw].input = 6
	b.connect_cable(g, saw)
	var cr: String = put.call("crusher", -8, 4)
	b.pieces[cr].input = 9
	var np: String = put.call("nail_press", -6, 3)
	b.connect_cable(g, np)
	var g2: String = put.call("generator", 8, -8)
	b.pieces[g2].fuel = 0.0
	var f: String = put.call("furnace", -3, 9)
	b.pieces[f].smelt = "clay"
	b.pieces[f].load = 6
	b.pieces[f].heat = 0.0
	put.call("furnace", 4, 9)
	put.call("purifier", 2, -3)
	# v2.9.2: defences.
	var t1: String = put.call("turret", -9, 8)
	b.pieces[t1].ammo = 180
	b.connect_cable(g, t1)
	var t2: String = put.call("turret", 9, 9)
	b.pieces[t2].ammo = 15
	var fl: String = put.call("floodlight", -9, 6)
	b.connect_cable(g, fl)
	put.call("floodlight", 6, -9)
	for i in 4:
		var slot := {"kind": "edge", "cx": -10 + i, "cz": 11, "dir": 0, "level": 0}
		var fk: String = b.place("electric_fence", slot, b.evaluate("electric_fence", slot).y)
		if i < 3:
			b.connect_cable(g, fk)
	for i in 3:
		main.power.tick(0.25)
	if not main.base_status_ui.is_open():
		main.base_status_ui.toggle()
	main.base_status_ui.settle()  # v2.23.8: no fade or pop in the picture


## v2.9.18: outpost 1 claimed, with a dry generator, a sawmill on it and an empty turret by its post.
func _status_outpost_sample() -> void:
	var b = main.building
	var oa = main.oases
	var o: Dictionary = oa.list[0]
	o.claimed = true
	o.found = true
	o.nest = "gone" if o.has_nest else "none"
	oa._apply_zones()
	oa._refresh(0)
	var aw: Vector3 = (o.post_pos - o.pos).normalized()
	var put := func(type: String, dist: float) -> String:
		for turn in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8]:
			var c: Vector3 = o.post_pos + aw.rotated(Vector3.UP, turn) * dist
			var sl := {"kind": "obj", "cx": int(floor(c.x / b.CELL)), "cz": int(floor(c.z / b.CELL)), "dir": 0, "level": 0}
			var ev: Dictionary = b.evaluate(type, sl)
			if ev.ok:
				return b.place(type, sl, ev.y)
		return ""
	var g: String = put.call("generator", 4.0)
	var saw: String = put.call("sawmill", 7.0)
	put.call("turret", 10.0)
	if g == "" or saw == "":
		push_warning("screenshot: no room at the outpost")
		return
	b.pieces[g].fuel = 0.0
	b.pieces[saw].input = 4
	b.connect_cable(g, saw)
	for i in 3:
		main.power.tick(0.25)
	main.base_status_ui.refresh()


## A landing pad with the drone coming down over it, and sandbag walls (v0.23).
func _drone_sample() -> void:
	var b = main.building
	b.load_data([])
	main.mutants.clear()
	main.shop.cash = 420
	main.shop.unlocked = {"sandbags": true}
	var pad := {"kind": "obj", "cx": 1, "cz": 1, "dir": 0, "level": 0}
	b.place("landing_pad", pad, b.evaluate("landing_pad", pad).y)
	for cx in [0, 1, 2]:
		var sb := {"kind": "edge", "cx": cx, "cz": 0, "dir": 0, "level": 0}
		b.place("sandbags", sb, b.evaluate("sandbags", sb).y)
	var dr = main.drone
	dr.load_data({})
	dr.order({"wood": 40, "bp_turret": 1})
	dr._process(0.0)
	dr.phase = "down"
	dr._t = 2.4
	dr._process(0.0)
	dr.set_process(false)


## A trench across the view, a deep pit, a sand pile, and a wall standing by the trench.
func _digging_sample() -> void:
	main.waves.active = false
	main.hud._summary_time = 0.0
	main.building.load_data([])
	main.mutants.clear()
	main.terrain.load_data({})
	main.inventory.load_data({})
	main.inventory.add("shovel", 1)
	main.inventory.selected = 0
	for i in 3:
		for x in range(6, 18):
			main.dig_at(Vector3(x + 0.5, 0, 11.5))
	for i in 8:
		for o in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
			main.dig_at(Vector3(13.0 + o.x, 0, 7.0 + o.y))
	for i in 6:
		main.dig_at(Vector3(9.5, 0, 7.5), true)
	var b = main.building
	var slot := {"kind": "edge", "cx": 5, "cz": 5, "dir": 0}
	b.place("wall", slot, b.evaluate("wall", slot).y)


## A stepped pit 3 m deep: sand, a band of clay, then grey stone; pickaxe in hand.
func _layers_sample() -> void:
	main.building.load_data([])
	main.mutants.clear()
	main.terrain.load_data({})
	main.inventory.load_data({})
	main.inventory.add("pickaxe", 1)
	main.inventory.selected = 0
	for x in range(-13, -7):
		for z in range(-7, -3):
			var depth := 12 if z < -5 else (8 if z < -4 else 4)
			for i in depth:
				main.dig_at(Vector3(x + 0.5, 0, z + 0.5), false, "pickaxe")
	main.inventory.load_data({})
	main.inventory.add("pickaxe", 1)


## The v1.6 pieces: triangle foundations, a metal door, a gun slit wall, half
## and low walls, pillars holding a floor, and an open trapdoor.
func _pieces2_sample() -> void:
	var b = main.building
	main.terrain.load_data({})
	main.mutants.clear()
	b.load_data([])
	var put := func(t: String, slot: Dictionary) -> String:
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	put.call("foundation", {"kind": "cell", "cx": -5, "cz": 8, "dir": 0})
	put.call("foundation", {"kind": "cell", "cx": -4, "cz": 8, "dir": 0})
	put.call("tri_foundation", {"kind": "cell", "cx": -6, "cz": 8, "dir": 1})
	put.call("tri_foundation", {"kind": "cell", "cx": -3, "cz": 8, "dir": 0})
	put.call("metal_door", {"kind": "edge", "cx": -5, "cz": 9, "dir": 0})
	put.call("slit_wall", {"kind": "edge", "cx": -4, "cz": 9, "dir": 0})
	put.call("wall", {"kind": "edge", "cx": -5, "cz": 8, "dir": 0})
	put.call("wall", {"kind": "edge", "cx": -4, "cz": 8, "dir": 0})
	put.call("wall", {"kind": "edge", "cx": -5, "cz": 8, "dir": 1})
	put.call("wall", {"kind": "edge", "cx": -3, "cz": 8, "dir": 1})
	var tk: String = put.call("trapdoor", {"kind": "cell", "cx": -5, "cz": 8, "dir": 0, "level": 1})
	put.call("floor", {"kind": "cell", "cx": -4, "cz": 8, "dir": 0, "level": 1})
	if tk != "":
		b.set_gate(tk, true)
	for i in 2:
		put.call("half_wall", {"kind": "edge", "cx": -5 + i, "cz": 9, "dir": 0, "level": 1})
	put.call("low_wall", {"kind": "edge", "cx": -2, "cz": 11, "dir": 0})
	put.call("low_wall", {"kind": "edge", "cx": -1, "cz": 11, "dir": 0})
	for o in [Vector2i(-8, 9), Vector2i(-7, 9), Vector2i(-8, 10), Vector2i(-7, 10)]:
		put.call("pillar", {"kind": "post", "cx": o.x, "cz": o.y, "dir": 0})
	put.call("floor", {"kind": "cell", "cx": -8, "cz": 9, "dir": 0, "level": 1})
	put.call("tri_roof", {"kind": "cell", "cx": -9, "cz": 9, "dir": 1, "level": 1})


## v1.9: a cabin, a big cabin and a watchtower built from blueprints, and a
## shelter blueprint half built. With half_only, just a half-built blueprint.
## tiers: each building laid in another material (v2.4).
func _prefabs_sample(half_only := false, tiers := false) -> void:
	var b = main.building
	var bm = main.build_mode
	main.terrain.load_data({})
	main.mutants.clear()
	b.load_data([])
	b.sites_load_data([])
	var spots: Array = [["cabin", Vector2i(5, -3), 0, 9]] if half_only else [["cabin", Vector2i(-2, -3), 0, 99], ["long_cabin", Vector2i(3, -6), 1, 99], ["watchtower", Vector2i(-5, 0), 0, 99], ["shelter", Vector2i(2, 0), 0, 7], ["gatehouse", Vector2i(-4, -8), 0, 99], ["platform", Vector2i(4, 2), 0, 99]]
	for sp in spots:
		var ev: Dictionary = bm.evaluate_prefab(sp[0], sp[1].x, sp[1].y, sp[2])
		if not ev.ok:
			print("prefab ", sp[0], " does not fit: ", ev.reason)
			continue
		var tier: int = {"cabin": 2, "long_cabin": 1, "watchtower": 0, "shelter": 3, "gatehouse": 3, "platform": 1}[sp[0]] if tiers else 0
		var id: int = b.add_site(sp[0], ev.plan, ev.y, tier)
		for i in sp[3]:
			if not b.sites.has(id):
				break
			var nxt: Dictionary = b.site_next(id)
			if not nxt.has("i"):
				print("prefab ", sp[0], " stuck: ", nxt.reason)
				break
			var key: String = b.build_site_piece(id, nxt)
			while key != "" and b.pieces[key].tier < b.tier_for(nxt.type, tier) and b.upgrade_problem(key) == "":
				b.upgrade(key)


## v2.5: a walled compound and a bunker round its well (the roof square over
## the well left off so it shows), seen from above.
func _compound_sample(p: Node3D) -> void:
	var b = main.building
	var bm = main.build_mode
	main.terrain.load_data({})
	main.mutants.clear()
	b.load_data([])
	b.sites_load_data([])
	if bm.active:
		bm.toggle()
	for sp in [["compound", Vector2i(-5, -11)], ["bunker", Vector2i(1, -9)]]:
		var ev: Dictionary = bm.evaluate_prefab(sp[0], sp[1].x, sp[1].y, 0)
		if not ev.ok:
			print("prefab ", sp[0], " does not fit: ", ev.reason)
			continue
		if sp[0] == "bunker":
			var mid := Vector2((sp[1].x + 1) * b.CELL + b.CELL * 0.5, (sp[1].y + 1) * b.CELL + b.CELL * 0.5)
			for i in 20:
				main.terrain.dig(mid.x + 0.5, mid.y + 0.5)
		var id: int = b.add_site(sp[0], ev.plan, ev.y, 2 if sp[0] == "bunker" else 0)
		for i in 60:
			if not b.sites.has(id):
				break
			var nxt: Dictionary = b.site_next(id)
			if not nxt.has("i"):
				print("prefab ", sp[0], " stuck: ", nxt.reason)
				break
			var key: String = b.build_site_piece(id, nxt)
			while key != "" and b.pieces[key].tier < b.tier_for(nxt.type, b.site_tier(id)) and b.upgrade_problem(key) == "":
				b.upgrade(key)
			if nxt.type == "roof" and nxt.slot.cx == sp[1].x + 1 and nxt.slot.cz == sp[1].y + 1:
				b.remove(key, false)
	main.inventory.selected = 8  # empty hands
	p.position.y += 9.0


## v1.11: a generator powering a sawmill, a rock crusher and a nail press by
## cable, with log stakes in front.
## v2.0: a landmine goes off under a group of walkers, a quarter of a second
## before the picture: bodies thrown up and away, a Brute standing firm.
func _blast_sample(p: Node3D) -> void:
	var b = main.building
	main.terrain.load_data({})
	main.mutants.clear()
	b.load_data([])
	b.sites_load_data([])
	var sl := {"kind": "obj", "cx": 0, "cz": -6, "dir": 0, "level": 0}
	var k: String = b.place("landmine", sl, b.evaluate("landmine", sl).y)
	var mine: Vector3 = b.pieces[k].node.global_position
	var eye := mine + Vector3(0, 0, 11)
	p.position = Vector3(eye.x, main.terrain.surface_height(eye.x, eye.z), eye.z)
	p.rotation.y = 0.0
	for o in [Vector3(0.4, 0, 0.3), Vector3(-1.6, 0, 0.8), Vector3(1.9, 0, -0.6), Vector3(-0.5, 0, -2.4)]:
		var w = main.mutants.spawn("walker", mine + o)
		w.rotation.y = PI
	var br = main.mutants.spawn("brute", mine + Vector3(3.2, 0, 1.2))
	br.rotation.y = PI
	main.traps.detonate(k)


## v1.13: green squares round the main well, two piped sprinklers, the hand pump.
func _greening_sample(can: bool) -> void:
	var b = main.building
	var w = main.water
	main.terrain.load_data({})
	main.mutants.clear()
	b.load_data([])
	b.sites_load_data([])
	w.load_data({})
	main.shop.upgrades.pump = 1
	main.apply_upgrades()
	var put := func(cx: int, cz: int) -> String:
		var sl := {"kind": "obj", "cx": cx, "cz": cz, "dir": 0, "level": 0}
		var ev: Dictionary = b.evaluate("sprinkler", sl)
		return b.place("sprinkler", sl, ev.y) if ev.ok else ""
	var s1: String = put.call(5, -1)
	var s2: String = put.call(8, 3)
	if s1 != "":
		w.connect_pipe("main", s1)
		if s2 != "":
			w.connect_pipe(s1, s2)
	# Squares at every stage: damp sand, bare soil, young grass, full green with plants.
	for x in range(0, 6):
		for z in range(-3, 3):
			var c := Vector2i(x, z)
			var d := Vector2(x - 3, z).length()
			w.water_cell(c, 3.0 if d > 3.2 else 8.0)
			if d <= 3.2:
				w.cells[c].total = 20.0
				w.cells[c].green = clampf(1.1 - d * 0.3, 0.0, 1.0)
				w.cells[c].wet = 2.0 if (x + z) % 3 == 0 else 6.0
	w.tick(1.1, true)
	w.redraw()
	if can:
		main.inventory.load_data({})
		main.inventory.add("watering_can", 1)
		main.inventory.selected = 0
		w.can = 7.0


## A field with every crop, from new seed beds (back) to ripe (front), and a dead one.
func _farm_sample(seeds: bool) -> void:
	var w = main.water
	var f = main.farming
	main.terrain.load_data({})
	main.mutants.clear()
	main.building.load_data([])
	main.building.sites_load_data([])
	w.load_data({})
	f.load_data({})
	for x in range(3, 9):
		for z in range(2, 7):
			var c := Vector2i(x, z)
			w.water_cell(c, 8.0)
			w.cells[c].total = 20.0
			w.cells[c].green = 0.3 if (x == 3 or x == 8 or z == 2) else 0.05
			w.cells[c].wet = 5.0
	var crops: Array = f.CROPS.keys()
	for i in crops.size():
		var crop: String = crops[i]
		for row in 4:  # z spot 6 (back, new) .. 11 (front, ripe)
			var sp := Vector2i(7 + i, 6 + row * 2)
			var e := {"crop": crop, "grow": float(f.CROPS[crop].days) * row / 3.0, "hp": 1.0, "dead": false, "fruited": false}
			f.plants[sp] = e
	f.plants[Vector2i(16, 13)] = {"crop": "millet", "grow": 1.0, "hp": 0.0, "dead": true, "fruited": false}
	w.redraw()
	f.redraw()
	if seeds:
		main.inventory.load_data({})
		main.inventory.add("seed_millet", 6)
		main.inventory.selected = 0


## v1.17: the farm sample made greener, with a fire pit and a grown palm, so
## the HUD and the map show a green % and a livable score.
func _livable_sample() -> void:
	var w = main.water
	var b = main.building
	for c in w.cells:
		w.cells[c].green = 1.0 if c.y >= 4 else 0.6
	var fs := {"kind": "obj", "cx": 2, "cz": 9, "dir": 0, "level": 0}
	b.place("fire_pit", fs, b.evaluate("fire_pit", fs).y)
	main.livable.spread_green()
	w.redraw()
	main.livable.refresh(false)


## v1.19: a weather station and a dew collector by a farm with the new crops, rain,
## the goals on the map, locked drone orders and the ending.
func _goals_sample(kind: String) -> void:
	var we = main.weather
	var g = main.goals
	we.rain_day = -1
	we._cloud = 0.0
	if kind == "drone":
		g.reached = 1
		g.apply()
		return
	_farm_sample(false)
	var w = main.water
	var f = main.farming
	var b = main.building
	for c in w.cells:
		w.cells[c].green = 1.0
	f.load_data({})
	for i in 3:
		f.plants[Vector2i(7 + i * 2, 10)] = {"crop": "olive", "grow": 7.0, "hp": 1.0, "dead": false, "fruited": true}
		f.plants[Vector2i(8 + i * 2, 13)] = {"crop": "prickly_pear", "grow": 4.0, "hp": 1.0, "dead": false, "fruited": false}
	f.redraw()
	main.inventory.load_data({})
	var ws := {"kind": "obj", "cx": 7, "cz": 8, "dir": 0}
	b.place("weather_station", ws, b.evaluate("weather_station", ws).y)
	var ds := {"kind": "obj", "cx": 12, "cz": 8, "dir": 0}
	b.place("dew_collector", ds, b.evaluate("dew_collector", ds).y)
	w.redraw()
	main.livable.refresh(false)
	if kind == "map":
		g.reached = 2
		g.apply()
		return
	if kind == "rain" or kind == "ending":
		we.rain_day = main.day_night.day
		we._cloud = 1.0
		we._process(0.0)
		we._rain.restart()
		main.day_night._apply()
	if kind == "ending":
		main.ending_ui.open(main.ending_lines())


## v1.16: gazelles, a jackal and birds on green land, and a gazelle to butcher.
func _animals_sample() -> void:
	_farm_sample(false)
	var w = main.water
	var an = main.animals
	main.farming.load_data({})
	for c in w.cells:
		w.cells[c].green = 1.0
	w.redraw()
	an.clear()
	var list := [["gazelle", Vector3(20, 0, 18)], ["gazelle", Vector3(27, 0, 14)], ["gazelle", Vector3(31, 0, 21)],
		["jackal", Vector3(16, 0, 25)], ["bird", Vector3(23, 0, 27)], ["bird", Vector3(24.5, 0, 27.5)],
		["bird", Vector3(28, 5.0, 24)], ["gazelle", Vector3(24, 0, 37.6)]]
	for i in list.size():
		var pos: Vector3 = list[i][1]
		var a = an.spawn(list[i][0], pos, pos)
		a.position.y += pos.y
		a.rotation.y = 0.7 * i
		a.set_physics_process(false)
		if i == list.size() - 1:
			a.take_hit(500.0, a.global_position, Vector3.RIGHT)


## v1.16: a night wave trampling a field.
func _raid_sample() -> void:
	_farm_sample(false)
	main.animals.clear()
	main.mutants.clear()
	var spots := [Vector3(17, 0, 21), Vector3(20.5, 0, 23.5), Vector3(25, 0, 20), Vector3(29, 0, 22.5)]
	for i in spots.size():
		var m = main.mutants.spawn(["walker", "runner", "walker", "brute"][i], spots[i])
		m.make_hunter(spots[i], Vector3(3.2, 0, -2.8))
		m.rotation.y = PI + 0.4 * i
		m.set_physics_process(false)
	for sp in [Vector2i(9, 10), Vector2i(10, 12), Vector2i(12, 10), Vector2i(14, 12)]:
		if main.farming.plants.has(sp):
			main.farming.plants[sp].dead = true
	main.farming.redraw()
	main.hud.show_banner("Mutants are trampling your fields!")


## With `feeder` (v2.7), a chest stands next to the sawmill and fills with its
## wood, and the player looks at the sawmill so its prompt shows.
## v2.10.7: the base's oil seep, bare or with a pumpjack (cabled to a running
## generator, a chest beside it) and the camera looking at it.
func _oil_sample(p: Node3D, kind: String) -> void:
	var b = main.building
	b.load_data([])
	main.mutants.clear()
	var c: Vector3 = main.oil.seeps[0]
	var off := Vector3(3.2, 0, 2.6)
	if kind != "seep":
		var cx := int(floor(c.x / b.CELL))
		var cz := int(floor(c.z / b.CELL))
		var put := func(t: String, x: int, z: int, d := 0) -> String:
			var sl := {"kind": "obj", "cx": x, "cz": z, "dir": d, "level": 0}
			var ev: Dictionary = b.evaluate(t, sl)
			if not ev.ok:
				print("oil sample: %s not placed: %s" % [t, ev.reason])
			return b.place(t, sl, ev.y) if ev.ok else ""
		var pk: String = put.call("pumpjack", cx, cz, 1)
		var gk: String = put.call("generator", cx, cz - 2)
		put.call("chest", cx + 1, cz - 1)
		if gk != "" and pk != "":
			b.pieces[gk].fuel = 5.0
			b.connect_cable(gk, pk)
			main.power.tick(0.25)
			b.pieces[pk].output = 3
		off = Vector3(4.2, 0, 3.4) if kind == "pump" else Vector3(-4.6, 0, -3.8)
	var from := c + off
	from.y = main.terrain.surface_height(from.x, from.z)
	p.position = from
	var aim := c + Vector3(0, 0.2 if kind == "seep" else 1.0, 0)
	var d := aim - (from + Vector3(0, p.EYE_HEIGHT, 0))
	p.rotation.y = atan2(-d.x, -d.z)
	p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _machines_sample(feeder: Node3D = null) -> void:
	var b = main.building
	main.terrain.load_data({})
	main.mutants.clear()
	b.load_data([])
	b.sites_load_data([])
	main.day_night.restore(main.day_night.day, 14.0)
	var put := func(t: String, cx: int, cz: int, d := 0, turn := 0) -> String:
		var sl := {"kind": "obj", "cx": cx, "cz": cz, "dir": d, "level": 0}
		if turn != 0:
			sl.turn = turn
		var ev: Dictionary = b.evaluate(t, sl)
		return b.place(t, sl, ev.y) if ev.ok else ""
	var g: String = put.call("generator", -5, 4)
	var keys: Array = [put.call("sawmill", -6, 3, 2), put.call("crusher", -4, 3, 2), put.call("nail_press", -3, 4, 3)]
	if g != "":
		b.pieces[g].fuel = 5.0
		for k in keys:
			if k != "":
				b.connect_cable(g, k)
				b.pieces[k].input = 10
	put.call("log_stakes", -6, 6, 0, 1)
	put.call("log_stakes", -4, 6, 0, 5)
	if feeder != null and keys[0] != "":
		var ck: String = put.call("chest", -7, 3)
		if ck != "":
			b.storage_of(ck).add("wood", 25)
		var saw: Node3D = b.pieces[keys[0]].node
		main.inventory.load_data({})  # empty hands, so the machine's own prompt shows
		var at: Vector3 = saw.global_position + Vector3(-0.7, 0, 1.7)
		at.y = main.terrain.surface_height(at.x, at.z)
		feeder.position = at
		var d: Vector3 = saw.global_position - at
		feeder.rotation.y = atan2(-d.x, -d.z)
		feeder.head.rotation.x = -0.6
	main.power.tick(0.25)


## v2.8: a water purifier by the main well, cabled to a generator, a chest beside it.
## With spring=true (v2.8.1) it stands by a claimed outpost's spring instead.
func _purifier_sample(p: Node3D, spring := false) -> void:
	var b = main.building
	main.terrain.load_data({})
	main.mutants.clear()
	b.load_data([])
	b.sites_load_data([])
	main.water.store = main.water.capacity
	var ox := 0
	var oz := 0
	if spring:
		# The first oasis as an outpost; the purifier on the post's side of the pond.
		var oa = main.oases
		var o: Dictionary = oa.list[0]
		o.claimed = true
		o.found = true  # no "you found an oasis" banner over the picture
		o.nest = "gone" if o.has_nest else "none"
		oa._apply_zones()
		oa._refresh(0)
		var aw: Vector3 = (o.post_pos - o.pos).normalized().rotated(Vector3.UP, 0.6)
		var c: Vector3 = o.pos + aw * 7.0
		ox = int(floor(c.x / b.CELL)) - 3
		oz = int(floor(c.z / b.CELL)) + 2
	var put := func(t: String, cx: int, cz: int, d := 0) -> String:
		var sl := {"kind": "obj", "cx": cx + ox, "cz": cz + oz, "dir": d, "level": 0}
		var ev: Dictionary = b.evaluate(t, sl)
		return b.place(t, sl, ev.y) if ev.ok else ""
	var pk: String = put.call("purifier", 3, -2, 2)
	var g: String = put.call("generator", 2 if spring else 4, -1)  # (by the spring, 4 would be in the pond)
	var ck: String = put.call("chest", 4, -2)
	if pk == "":
		push_warning("screenshot: no room for the purifier")
		return
	if g != "":
		b.pieces[g].fuel = 5.0
		b.connect_cable(g, pk)
	if ck != "":
		b.storage_of(ck).add("water", 6)
	b.pieces[pk].output = 2
	main.inventory.load_data({})
	var at: Vector3 = b.pieces[pk].node.global_position + Vector3(-1.6, 0, 3.6)
	at.y = main.terrain.surface_height(at.x, at.z)
	p.position = at
	var d: Vector3 = b.pieces[pk].node.global_position - at
	p.rotation.y = atan2(-d.x, -d.z)
	p.head.rotation.x = -0.4
	main.power.tick(0.25)


## v2.8.2: two sprinklers at an outpost, one by the spring and one piped on from it, watering by day.
func _sprinkler_spring_sample(p: Node3D) -> void:
	var b = main.building
	var w = main.water
	main.terrain.load_data({})
	main.mutants.clear()
	b.load_data([])
	b.sites_load_data([])
	w.pipes = []
	w.set_pump(false)
	var oa = main.oases
	var o: Dictionary = oa.list[0]
	o.claimed = true
	o.found = true
	o.nest = "gone" if o.has_nest else "none"
	oa._apply_zones()
	oa._refresh(0)
	var aw: Vector3 = (o.post_pos - o.pos).normalized()
	var put := func(dist: float) -> String:
		for turn in [0.5, 0.8, 0.2, 1.1]:
			var c: Vector3 = o.pos + aw.rotated(Vector3.UP, turn) * dist
			var sl := {"kind": "obj", "cx": int(floor(c.x / b.CELL)), "cz": int(floor(c.z / b.CELL)), "dir": 0, "level": 0}
			var ev: Dictionary = b.evaluate("sprinkler", sl)
			if ev.ok:
				return b.place("sprinkler", sl, ev.y)
		return ""
	var a: String = put.call(7.0)
	var c2: String = put.call(14.0)
	if a == "":
		push_warning("screenshot: no room for the spring sprinkler")
		return
	if c2 != "":
		w.connect_pipe(a, c2)
	w._spray_t = 1.0
	w.tick(0.0, true)
	var at: Vector3 = b.pieces[a].node.global_position + aw.rotated(Vector3.UP, 0.5 + PI * 0.5) * 2.5
	at.y = main.terrain.surface_height(at.x, at.z)
	p.position = at
	var d: Vector3 = b.pieces[a].node.global_position - at
	p.rotation.y = atan2(-d.x, -d.z)
	p.head.rotation.x = -0.4


## v2.8.3: a purifier away from the main well, piped from it, a water pipe in hand.
func _purifier_pipe_sample(p: Node3D) -> void:
	var b = main.building
	var w = main.water
	main.terrain.load_data({})
	main.mutants.clear()
	b.load_data([])
	b.sites_load_data([])
	w.pipes = []
	w.set_pump(true)
	w.store = w.capacity
	var put := func(t: String, cx: int, cz: int, d := 0) -> String:
		var sl := {"kind": "obj", "cx": cx, "cz": cz, "dir": d, "level": 0}
		var ev: Dictionary = b.evaluate(t, sl)
		return b.place(t, sl, ev.y) if ev.ok else ""
	var pk: String = put.call("purifier", 7, 3, 2)
	if pk == "":
		push_warning("screenshot: no room for the piped purifier")
		return
	var g: String = put.call("generator", 8, 4)
	var ck: String = put.call("chest", 8, 3)
	if g != "":
		b.pieces[g].fuel = 5.0
		b.connect_cable(g, pk)
	if ck != "":
		b.storage_of(ck).add("water", 4)
	w.connect_pipe("main", pk)
	main.inventory.load_data({})
	main.inventory.add("water_pipe", 12)
	main.inventory.selected = 0
	var at: Vector3 = b.pieces[pk].node.global_position + Vector3(-3.4, 0, 0.6)
	at.y = main.terrain.surface_height(at.x, at.z)
	p.position = at
	var d: Vector3 = b.pieces[pk].node.global_position - at
	p.rotation.y = atan2(-d.x, -d.z)
	p.head.rotation.x = -0.4
	main.power.tick(0.25)


## v2.8.4: a water network for the map: a sprinkler chain to a purifier, one
## turned off, one with no pipe, and a dew collector with a spare sprinkler.
func _water_map_sample() -> void:
	var b = main.building
	var w = main.water
	b.load_data([])
	w.pipes = []
	w.set_pump(true)
	w.store = w.capacity
	var put := func(t: String, cx: int, cz: int) -> String:
		var sl := {"kind": "obj", "cx": cx, "cz": cz, "dir": 0, "level": 0}
		var ev: Dictionary = b.evaluate(t, sl)
		return b.place(t, sl, ev.y) if ev.ok else ""
	var s1: String = put.call("sprinkler", 5, 1)
	var s2: String = put.call("sprinkler", 9, 5)
	var pk: String = put.call("purifier", 4, 9)
	var s3: String = put.call("sprinkler", -7, 6)
	put.call("sprinkler", 1, -11)
	put.call("dew_collector", -9, -8)
	put.call("sprinkler", -8, -7)  # v2.9.15: inside the dew collector's reach: spare (yellow ring)
	for pair in [["main", s1], [s1, s2], [s2, pk], ["main", s3]]:
		if pair[0] != "" and pair[1] != "":
			w.connect_pipe(pair[0], pair[1])
	if s3 != "":
		w.toggle_sprinkler(s3)


## The oases (v1.18): stand back from a wild one, a nest (burning), or a claimed outpost.
func _oasis_sample(p: Node3D, kind: String) -> void:
	var oa = main.oases
	main.mutants.clear()
	var want_nest := kind == "nest" or kind == "burning"
	var i := 0
	for k in oa.count():
		if oa.list[k].has_nest == want_nest:
			i = k
			break
	var o: Dictionary = oa.list[i]
	if kind == "map":
		for k in oa.count():
			oa.list[k].found = true
		oa.list[0].claimed = true
		oa._apply_zones()
		oa._refresh(0)
		return
	if kind == "burning":
		main.inventory.add("fuel", 1)
		oa.burn_nest(i)
		oa.list[i].burn = 2.0
		oa._process(0.0)
		oa.set_process(false)
	if kind == "outpost":
		oa.set_process(true)
		o.claimed = true
		o.nest = "gone" if o.has_nest else "none"
		oa._apply_zones()
		oa._refresh(i)
		var b = main.building
		var B = load("res://scripts/building.gd")
		var post: Vector3 = o.post_pos
		var away: Vector3 = (post - o.pos).normalized()
		for d in [Vector3(0, 0, 0), Vector3(2, 0, 0)]:
			var fs: Dictionary = B.slot_for("foundation", post + away * 6.0 + d, 0)
			var ev: Dictionary = b.evaluate("foundation", fs)
			if ev.ok:
				b.place("foundation", fs, ev.y)
			else:
				print("outpost foundation: ", ev.reason)
		var ws: Dictionary = B.slot_for("wall", post + away * 6.0 + Vector3(0, 0, 1), 0)
		var wv: Dictionary = b.evaluate("wall", ws)
		if wv.ok:
			b.place("wall", ws, wv.y)
	if kind == "close":  # v2.16.3: a quiet pond (no guards walking into the picture)
		o.claimed = true
		o.found = true
		o.nest = "gone" if o.has_nest else "none"
		oa._apply_zones()
		oa._refresh(i)
	var target: Vector3 = o.nest_pos.lerp(o.pos, 0.4) if want_nest else o.pos
	var dir := Vector3(target.x, 0, target.z).normalized()
	var from := target - dir * (8.0 if kind == "close" else 17.0)  # v2.16.3: "close" looks at the water
	from.y = main.terrain.surface_height(from.x, from.z)
	p.position = from
	var d := target - from
	p.rotation.y = atan2(-d.x, -d.z)


## v2.0 throwables: a molotov's fire among walkers at dusk, a pipe bomb going
## off, or stones in flight with a stone pile and a tossed bag.
func _throw_sample(p: Node3D, kind: String) -> void:
	var th = main.throwables
	th.clear()
	main.mutants.clear()
	main.building.load_data([])
	main.building.sites_load_data([])
	main.terrain.load_data({})
	for id in main.loot.drops.keys():
		main.loot.set_drop_items(id, {})
	main.inventory.load_data({})
	main.inventory.add(kind, 3)
	main.inventory.selected = 0
	var t = main.terrain
	var fwd := -p.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP)
	var at: Vector3 = p.position + fwd * 8.0
	at.y = t.surface_height(at.x, at.z)
	match kind:
		"molotov":
			th.ignite(at)
			for o in [Vector2(0.6, 0.2), Vector2(-1.4, 1.0), Vector2(2.5, -1.5), Vector2(-3.0, -2.0)]:
				var w = main.mutants.spawn("walker", at + side * o.x + fwd * o.y)
				w.rotation.y = p.rotation.y
				w.set_physics_process(false)
			th.charge = 0.5  # the next one drawn back
		"pipe_bomb":
			for o in [Vector2(0.8, 0.5), Vector2(-1.5, 1.2), Vector2(2.0, -0.8)]:
				var w = main.mutants.spawn("walker", at + side * o.x + fwd * o.y)
				w.rotation.y = p.rotation.y
				w.set_physics_process(false)
			th.throw("pipe_bomb", p.camera.global_position + fwd * 2.5, fwd * 5.0 + Vector3(0, 2.5, 0))
			th.charge = 0.3
			main.loot.spawn_drop({"wood": 3}, at + side * 1.2)
			main.loot.spawn_drop({"stone": 2}, at - side * 1.0)
		"stone":
			var from: Vector3 = p.camera.global_position - p.camera.global_transform.basis.z * 0.5
			for i in 3:
				var v := (fwd * 7.0 + Vector3(0, 3.0 - i * 0.8, 0) + side * (i - 1) * 1.0)
				var b = th.throw("stone", from + v * (0.25 + 0.15 * i), v)
			main.loot.spawn_drop({"stone": 4}, at - side * 1.5)
			main.loot.toss_drop({"cloth": 2, "wood": 3}, p.position + fwd * 3.0 + side * 1.5 + Vector3(0, 1.2, 0), fwd * 2.0 + Vector3(0, 1.0, 0))
			var w = main.mutants.spawn("walker", at + fwd * 6.0)
			w.rotation.y = p.rotation.y + PI
			w.set_physics_process(false)
			th.charge = 0.6


## v2.1: a cold night by a burning fire pit, bleeding, with food to cook.
func _camp_sample(p: Node3D) -> void:
	main.mutants.clear()
	main.building.load_data([])
	main.building.sites_load_data([])
	main.terrain.load_data({})
	main.inventory.load_data({})
	main.inventory.add_all({"raw_meat": 3, "millet": 4, "water": 2, "bandage": 2})
	main.inventory.selected = 3
	var fwd := -p.global_transform.basis.z
	fwd.y = 0.0
	var at: Vector3 = p.position + fwd.normalized() * 1.7
	var b = main.building
	var slot: Dictionary = b.slot_for("fire_pit", at, 0)
	var k: String = b.place("fire_pit", slot, b.evaluate("fire_pit", slot).y)
	b.pieces[k].burn = 200.0
	b.pieces[k].flame.visible = true
	var d: Vector3 = b.pieces[k].node.global_position - p.position
	p.rotation.y = atan2(-d.x, -d.z)  # face the fire, so the cooking prompt shows
	var sv = main.survival
	sv.warmth = 22.0
	sv.stop_bleeding()
	sv.wound(25.0)
	sv.health = 64.0


## v2.2: a working furnace in front of a brick wall with a glass window, the
## furnace prompt with clay in hand ("furnace"), or the sledgehammer at the wall.
## The views face -X (yaw PI / 2).
func _forge_sample(p: Node3D, kind: String) -> void:
	main.mutants.clear()
	main.building.load_data([])
	main.building.sites_load_data([])
	main.inventory.load_data({})
	var b = main.building
	var fwd := Vector3(-1, 0, 0)
	var side := Vector3(0, 0, 1)
	var wall_at: Vector3 = p.position + fwd * (6.0 if kind == "furnace" else 2.6)
	var edges: Array = []
	for i in [-1, 0, 1]:
		var type := "glass_window" if i == 0 else "brick_wall"
		var slot: Dictionary = b.slot_for(type, wall_at + side * (2.0 * i), 1)
		edges.append(b.place(type, slot, b.evaluate(type, slot).y))
	var fat: Vector3 = p.position + (fwd * 2.4 if kind == "furnace" else fwd * 1.0 + side * 3.0)
	var fslot: Dictionary = b.slot_for("furnace", fat, 3)
	var fk: String = b.place("furnace", fslot, b.evaluate("furnace", fslot).y)
	var f: Dictionary = b.pieces[fk]
	f.heat = 300.0
	f.smelt = "clay"
	f.load = 18
	f.made = {"brick": 6}
	main.furnace.tick(0.25)
	main.inventory.selected = 0
	if kind == "furnace":
		main.inventory.add_all({"clay": 12, "wood": 6, "sledgehammer": 1})
		var fp: Vector3 = f.node.global_position - fwd * 2.0
		p.position = Vector3(fp.x, main.terrain.surface_height(fp.x, fp.z), fp.z)
		var d: Vector3 = f.node.global_position + Vector3(0, 0.6, 0) - (p.position + Vector3(0, 1.6, 0))
		p.rotation.y = atan2(-d.x, -d.z)  # face the furnace, so its prompt shows
		p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	else:
		main.inventory.add_all({"sledgehammer": 1, "steel_shovel": 1, "brick": 14})
		p.head.rotation.x = -0.1


## v2.3: a sandstorm at noon with its mutants looming out of the dust, or a
## Behemoth walking up to the walls at dusk.
func _event_sample(p: Node3D, kind: String) -> void:
	var ev = main.events
	var ms = main.mutants
	ms.clear()
	main.building.load_data([])
	main.building.sites_load_data([])
	var b = main.building
	var fwd := -p.global_transform.basis.z
	var side := p.global_transform.basis.x
	ev.plan_day(main.day_night.day)
	if kind == "storm":
		ev.plan = {"storm": {"start": 10.0, "end": 14.0, "dir": 0.0}}
		ev.warned = true
		ev.tick(0.25)
		var band: Array = ev.band("storm")
		for i in band.size():
			var m = band[i]
			var at: Vector3 = p.position + fwd * (8.0 + i * 5.0) + side * ([0.0, -1.6, 1.8, -0.4][i % 4] * (1.0 + i * 0.3))
			m.global_position = Vector3(at.x, main.terrain.surface_height(at.x, at.z), at.z)
			m.rotation.y = p.rotation.y + PI
			m.set_physics_process(false)
			m._anim_t = i * 0.7
			m._animate(0.0, 1.5)
		for i in [-3, -2, 2, 3]:
			var slot: Dictionary = b.slot_for("wall", p.position + fwd * 5.0 + side * (2.0 * i), 1)
			b.place("wall", slot, b.evaluate("wall", slot).y)
	else:
		ev.tick(0.25)
		for i in [-3, -2, 2, 3]:
			var type := "brick_wall" if absi(i) == 3 else "wall"
			var slot: Dictionary = b.slot_for(type, p.position + fwd * 6.0 + side * (2.0 * i), 1)
			b.place(type, slot, b.evaluate(type, slot).y)
		var at: Vector3 = p.position + fwd * 10.0 + side * 0.5
		var boss = ms.spawn("behemoth", at)
		boss.rotation.y = p.rotation.y + PI
		boss.set_physics_process(false)
		boss._animate(0.0, 1.2)
		var w = ms.spawn("walker", at + side * -3.5 + fwd * -1.0)
		w.rotation.y = p.rotation.y + PI
		w.set_physics_process(false)
		w._animate(0.0, 1.2)
		main.hud.show_banner("The ground shakes. A Behemoth walks with tonight's wave!")


## v2.16.2: stand a few metres from the nearest big rock that has others round it,
## to show the rock and cactus patterns and their per-instance shades.
func _rocks_sample(p: Node3D) -> void:
	var props = main.props
	var best := -1
	var best_score := -1.0e9
	for i in props.rocks.size():  # 260 rocks, once for this shot
		var r: Node3D = props.rocks[i].node
		if (r.get_child(0) as Node3D).scale.y < 1.6:
			continue
		var near := 0
		for o in props.rocks:
			if o.node.position.distance_to(r.position) < 18.0:
				near += 1
		var score := near * 10.0 - r.position.length() * 0.1
		if score > best_score:
			best_score = score
			best = i
	if best < 0:
		return
	var c: Vector3 = props.rocks[best].node.position
	var size: float = (props.rocks[best].node.get_child(0) as Node3D).scale.x
	var from := c + (Vector3.ZERO - c).normalized() * (size * 0.5 + 1.6)
	from.y = main.terrain.surface_height(from.x, from.z)
	p.position = from
	var d := c - from
	p.rotation.y = atan2(-d.x, -d.z)
	main.inventory.load_data({})


## v2.22.1: a shot's graphics preset ("preset"), render scale ("scale") and FPS
## counter ("fps"); shots without them use the settings the tool started with.
## Not saved, so running the tool never changes the player's settings file.
func _apply_preset(shot: Dictionary) -> void:
	var st = root.get_node("Settings")
	var q := int(shot.get("preset", _base_preset))
	var rs := float(shot.get("scale", st.QUALITY[q].scale))
	var fps := bool(shot.get("fps", false))
	if st.quality != q or not is_equal_approx(st.render_scale, rs):
		st.quality = q
		st.render_scale = rs
		st.apply()
	st.show_fps = fps
	st.fps_counter.visible = fps
