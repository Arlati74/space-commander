extends SceneTree
## Plays every sound once and goes through the moods of the music. Leaves with 1 if something is wrong:
## a missing or empty sound, a layer that is loaded too early, or layers of one piece that drift apart.

const FRAMES := 130 ## for each mood
const MOODS := ["", "dread", "vault", "dread", "", "menu", "pick", "vault", ""]

var sounds := Sounds.new()
var frame := 0
var wrong := 0


func _initialize() -> void:
	root.add_child(sounds)


func _process(_dt: float) -> bool:
	var ids := Sounds.LEVEL.keys()
	if frame < ids.size():
		sounds.play(ids[frame])
		var stream := sounds._voices[posmod(sounds._next - 1, Sounds.VOICES)].stream
		_check(stream != null and stream.get_length() > 0.0, "sound " + ids[frame])
	var turn := frame / FRAMES
	if turn == MOODS.size():
		print("%d sounds, %d wrong" % [ids.size(), wrong])
		quit(1 if wrong else 0)
		return true
	sounds.set_mood(MOODS[turn], 0.02)
	if frame % FRAMES == FRAMES - 1:
		_check_music(turn)
	frame += 1
	return false


func _check_music(turn: int) -> void:
	var wanted: Array = Sounds.MOODS[MOODS[turn]]
	for piece: Array in Sounds.PIECES:
		var asked := MOODS.slice(0, turn + 1).any(func(mood: String) -> bool: return Sounds.MOODS[mood].any(piece.has))
		_check(sounds._layers.has(piece[0]) == asked, "%s loaded at mood %d" % [piece, turn])
		if not asked:
			continue
		var at: float = sounds._layers[piece[0]].get_playback_position()
		for id: String in piece:
			_check(sounds._loud[id] == (1.0 if id in wanted else 0.0), "loudness of %s at mood %d" % [id, turn])
			_check(sounds._layers[id].playing == wanted.any(piece.has), "%s playing at mood %d" % [id, turn])
			_check(is_equal_approx(sounds._layers[id].get_playback_position(), at), "%s in step at mood %d" % [id, turn])


func _check(good: bool, what: String) -> void:
	if not good:
		wrong += 1
		printerr("WRONG: ", what)
