class_name Sounds
extends Node
## Plays effects from a small pool of voices, plus the two engine loops and the music
## of the menus, which gains a layer as a match comes closer.

const VOICES := 16
const LEVEL := { ## decibels, on top of the master volume
	"pulse": -13.0, "repeater": -15.0, "cannon": -7.0, "scatter": -9.0, "shield_hit": -5.0, "hull_hit": -7.0,
	"hit_confirm": 0.0, "impact": -5.0, "explosion": 0.0, "crash": 0.0, "lock_warning": -18.0, "count": -12.0, "go": -9.0,
	"ui_move": -8.0, "ui_accept": -12.0, "ui_back": -13.0, "win": -5.0, "lose": -6.0,
	"whoosh": -4.0, "combo": -10.0, "alarm": -11.0, "locked": -8.0, "turret": -7.0,
	"rail_charge": -4.0, "rail_fire": 0.0, "shield_down": -2.0, "bubble": -13.0, "sting": -12.0,
	"spit": -12.0, "call": 0.0, "bite": 0.0, "heartbeat": -3.0,
	"roar": -2.0, "screech": -9.0, "rumble": 0.0, "siren": -8.0, "bells": -7.0,
	"step": -13.0, "canopy": -12.0, "latch": -7.0, "power": -10.0,
}

## Which layers of the music play where. They are one piece, so they always run together.
const MOODS := {"": [], "menu": ["hall", "calm"], "lobby": ["hall", "calm", "pulse"], "pick": ["hall", "calm", "pulse", "drums"]}
const MUSIC := {"hall": -13.0, "calm": -9.0, "pulse": -11.0, "drums": -8.0}

var music := 0.6
var _layers := {}
var _loud := {} ## 0 to 1 for each layer
var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _engine := AudioStreamPlayer.new()
var _boost := AudioStreamPlayer.new()


func _init() -> void:
	for id: String in LEVEL:
		_streams[id] = load("res://sounds/%s.wav" % id)
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	for pair: Array in [[_engine, "engine_loop"], [_boost, "boost_loop"]]:
		var stream: AudioStreamWAV = load("res://sounds/%s.wav" % pair[1])
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		pair[0].stream = stream
		pair[0].volume_db = -80.0
		add_child(pair[0])


## Called every frame with one of MOODS.
func set_mood(mood: String, dt: float) -> void:
	var wanted: Array = MOODS[mood]
	if wanted and _layers.is_empty():
		for id: String in MUSIC:
			var player := AudioStreamPlayer.new()
			var stream: AudioStreamOggVorbis = load("res://sounds/music_%s.ogg" % id)
			stream.loop = true
			player.stream = stream
			add_child(player)
			_layers[id] = player
			_loud[id] = 0.0
	for id: String in _layers:
		var goal := 1.0 if id in wanted else 0.0
		_loud[id] = move_toward(_loud[id], goal, dt / (1.6 if goal > 0.0 else 0.9))
		_layers[id].volume_db = linear_to_db(maxf(_loud[id] * music, 0.0001)) + MUSIC[id]
	if _layers:
		var on: bool = music > 0.0 and _loud.values().max() > 0.0
		for player: AudioStreamPlayer in _layers.values():
			if on != player.playing:
				player.playing = on


## `distance` in metres makes far things quieter.
func play(id: String, distance := 0.0, pitch := 1.0) -> void:
	var fall := -minf(distance / 40.0, 28.0)
	if fall < -26.0:
		return
	var voice := _voices[_next]
	_next = (_next + 1) % VOICES
	voice.stream = _streams[id]
	voice.volume_db = LEVEL[id] + fall
	voice.pitch_scale = pitch
	voice.play()


func set_engine(on: bool, thrust := 0.0, boosting := false, dt := 1.0) -> void:
	for p: AudioStreamPlayer in [_engine, _boost]:
		if on and not p.playing:
			p.play()
		elif not on and p.playing:
			p.stop()
	if on:
		var ease := 1.0 - exp(-6.0 * dt)
		_engine.volume_db = lerpf(_engine.volume_db, lerpf(-25.0, -15.0, thrust), ease)
		_engine.pitch_scale = lerpf(_engine.pitch_scale, lerpf(0.8, 1.15, thrust), ease)
		_boost.volume_db = lerpf(_boost.volume_db, -14.0 if boosting else -60.0, ease)


static func set_volume(level: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(level, 0.0001)))
	AudioServer.set_bus_mute(0, level <= 0.0)
