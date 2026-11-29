extends Node
## v2.9.13: short sounds for the compass guide (the dusk guide after the siren
## and K on the J page). A soft beep when the piece it pointed to is fixed and
## it moves on to the next one, and a two-note rising chime when nothing is
## left. Made in code (sine tones with a quick fade, no audio files). The HUD
## owns it; Settings.guide_beep turns both off.

const MIX_RATE := 22050
const BEEP_HZ := 880.0
const CHIME_HZ := [660.0, 990.0]

var beeps := 0       # how many "next piece" beeps played (for tests)
var chimes := 0      # how many "all done" chimes played (for tests)
var _player: AudioStreamPlayer
var _beep: AudioStreamWAV
var _chime: AudioStreamWAV


func _ready() -> void:
	_beep = make_tones([BEEP_HZ], 0.12)
	_chime = make_tones(CHIME_HZ, 0.14)
	_player = AudioStreamPlayer.new()
	_player.volume_db = -12.0
	add_child(_player)


## One beep: the guide moved on to the next piece.
func beep() -> void:
	if not Settings.guide_beep:
		return
	beeps += 1
	_play(_beep)


## The rising chime: everything the guide listed is fixed.
func chime() -> void:
	if not Settings.guide_beep:
		return
	chimes += 1
	_play(_chime)


func _play(s: AudioStreamWAV) -> void:
	if _player == null or s == null:
		return
	_player.stream = s
	_player.play()


## Sine tones one after another, each `length` seconds with a short fade in and
## out so they don't click. 16-bit mono.
static func make_tones(freqs: Array, length: float) -> AudioStreamWAV:
	var per := int(MIX_RATE * length)
	var data := PackedByteArray()
	data.resize(per * freqs.size() * 2)
	var i := 0
	for f in freqs:
		for n in per:
			var t := float(n) / MIX_RATE
			var env := minf(t / 0.006, 1.0) * minf((length - t) / 0.04, 1.0)
			var s := sin(TAU * float(f) * t) * 0.5 * env
			data.encode_s16(i * 2, int(s * 32000.0))
			i += 1
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav
