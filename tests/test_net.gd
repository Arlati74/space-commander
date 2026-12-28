extends SceneTree
## Lobbies over a real connection on this machine, without a display.
## godot --headless --path . -s tests/test_net.gd

var failures := 0
var refusals: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func wait(seconds: float, until := Callable()) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end and not (until.is_valid() and until.call()):
		await process_frame


func player(called: String) -> Dictionary:
	return {"name": called, "ship": "skua", "guns": ["pulse", "pulse"], "skin": "wasp"}


func net() -> Net:
	var n := Net.new()
	root.add_child(n)
	n.refused.connect(func(why: String) -> void: refusals.append(why))
	return n


func _run() -> void:
	_wire()
	var host := net()
	check(host.host(player("Ana")), "a lobby opens")
	check(host.lobby.size == 1 and host.lobby.map == "random" and not host.lobby.locked, "open, 1v1 and random by default")
	var guest := net()
	guest.search(true)
	await wait(3.0, func() -> bool: return guest.found.size() > 0)
	var mine := guest.found.filter(func(f: Dictionary) -> bool: return f.name == "Ana's lobby")
	check(mine.size() == 1 and mine[0].players == 1, "the lobby is found once: %s" % [guest.found])
	# What finds players over the internet; tools/home_routers.sh plays it for real
	check(Internet.read_code(" tw8-mj8 ") == "TW8MJ8" and Internet.read_code("TW8MJ") == "" and Internet.read_code("HELLO1") == "", "codes are read as people type them")
	var stamp := PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])
	var told := PackedByteArray([1, 1, 0, 12, 0x21, 0x12, 0xA4, 0x42]) + stamp + PackedByteArray([0, 0x20, 0, 8, 0, 1, 0x9B, 0xDE, 0xEA, 0x12, 0xD5, 0x48])
	check(Stun.answer(told, stamp) == ["203.0.113.10", 47820], "a server's answer is read: %s" % [Stun.answer(told, stamp)])
	check(Stun.answer(told.slice(0, 26), stamp) == [] and Stun.answer(told, stamp.slice(1)) == [], "and a broken or foreign one is not")
	check(Stun.check([["192.168.1.5", 5000.0], ["127.0.0.1", 5000.0], ["255.255.255.255", 5000.0], ["evil.example", 5000.0], ["1.2.3.4", 53.0], 7]) == [["192.168.1.5", 5000]], "only real addresses are tried")

	# The meeting point adds `from` to all that guests say, so they can't speak in its name
	var line := Internet.new()
	line.role = Internet.Role.HOST
	line._line = WebSocketPeer.new()
	line._hear({"t": "room", "code": "TW8MJ8", "key": "ours"})
	line._hear({"t": "room", "code": "BBBBBB", "key": "theirs", "from": 3.0})
	line._hear({"t": "no", "from": 3.0})
	check(line.code == "TW8MJ8" and line._key == "ours" and line._line != null, "a guest can't change the code or close the lobby")
	line._hear({"t": "relay", "from": 3.0})
	check(line._guests.has(3), "but can still ask to be passed on")
	line._hear({"t": "gone", "from": 3.0})
	check(line._guests.is_empty(), "and leave")
	line._hear({"t": "no"})
	check(line._line == null, "the meeting point itself can end it")
	line.close()

	var listed := {"code": "TW8MJ8", "uid": 5.0, "v": 9.0, "name": "Zoe's lobby", "mode": "race", "map": "random planet", "size": 2.0, "players": 1.0, "locked": false, "playing": false}
	var broken := listed.duplicate()
	broken.code = "../etc"
	var read := OpenLobbies.read({"lobbies": [listed, broken, 7, {}]})
	check(read.size() == 1 and read[0].uid == 5 and read[0].map == Planets.RANDOM, "open lobbies are read, without what is not one: %s" % [read])
	check(OpenLobbies.read(null).is_empty() and OpenLobbies.read({"error": "x"}).is_empty(), "and nonsense is none")
	guest.online.lobbies = read
	guest.online.lobbies.append(read[0].merged({"uid": mine[0].uid}, true))
	check(guest.all_found().size() == 2 and guest.all_found()[0].has("ip"), "a lobby that is near and open shows once, joined the short way")
	guest.online.lobbies.clear()

	guest.join("127.0.0.1", host.lobby.port, player("Ben"))
	await wait(3.0, func() -> bool: return guest.in_lobby())
	check(guest.in_lobby() and guest.lobby.members.size() == 2 and guest.me().name == "Ben", "a guest gets in")
	check(guest.me().team == 1, "on the other team")
	check(guest.lobby.hash() == host.lobby.hash(), "both see the same lobby")

	var watchers: Array[Net] = []
	for n in Net.MAX_WATCHERS:
		var watcher := net()
		watcher.join("127.0.0.1", host.lobby.port, player("Watcher %d" % n))
		await wait(3.0, func() -> bool: return watcher.in_lobby())
		watchers.append(watcher)
	check(watchers.all(func(n: Net) -> bool: return n.watching()) and host.players().size() == 2, "four more may watch a 1v1")
	var third := net()
	third.join("127.0.0.1", host.lobby.port, player("Cy"))
	await wait(3.0, func() -> bool: return refusals.size() > 0)
	check(refusals == (["THAT LOBBY IS FULL"] as Array[String]), "and then it is full: %s" % [refusals])
	for watcher in watchers:
		watcher.leave()
		watcher.queue_free()
	await wait(3.0, func() -> bool: return host.lobby.members.size() == 2)
	refusals.clear()
	host.configure("size", 4)
	host.set_password("ice cream")
	third.join("127.0.0.1", host.lobby.port, player("Cy"))
	await wait(3.0, func() -> bool: return refusals.size() > 0)
	check(refusals == (["password"] as Array[String]), "a locked lobby asks for the password")
	third.join("127.0.0.1", host.lobby.port, player("Cy"), "ice")
	await wait(3.0, func() -> bool: return refusals.size() > 1)
	check(refusals.size() == 2 and not third.in_lobby(), "a wrong one does not get in")
	third.join("127.0.0.1", host.lobby.port, player("Cy"), "ice cream")
	await wait(3.0, func() -> bool: return third.in_lobby())
	check(third.in_lobby(), "the right one does")
	check(not "ice cream" in str(third.lobby) and not "ice cream" in str(guest.lobby), "and it is not shown to anyone")

	# Only the host decides
	guest.configure("wins", 1)
	guest._say(1, {"say": "configure", "key": "wins", "value": 1})
	await wait(0.3)
	check(host.lobby.wins == 3, "guests cannot change the settings")
	host.configure("wins", 5)
	host.configure("map", "moon")
	await wait(2.0, func() -> bool: return third.lobby.wins == 5 and third.lobby.map == "moon")
	check(third.lobby.wins == 5 and third.lobby.map == "moon", "the host's choices reach everyone")
	host.configure("size", 1)
	check(host.lobby.size == 2, "a lobby of three cannot shrink to 1v1")
	var side: int = third.me().team
	third.switch_team()
	await wait(2.0, func() -> bool: return third.me().team != side)
	check(third.me().team != side, "switching teams works")
	var changed := player("Cy")
	changed.ship = "condor"
	changed.skin = "orca"
	changed.number = 27
	changed.colors = ["d9202e", "", "nonsense"]
	third.update_me(changed)
	await wait(2.0, func() -> bool: return host.lobby.members[2].ship == "condor")
	check(host.lobby.members[2].ship == "condor" and host.lobby.members[2].skin == "orca", "so does changing ship")
	check(host.lobby.members[2].number == 27 and host.lobby.members[1].number == 0, "and the number, if there is one")
	check(host.lobby.members[2].colors == ["d9202e", "", ""] and host.lobby.members[1].colors == Paint.NONE, "and the colors, but only real ones")
	check(Paint.check(null) == Paint.NONE and Paint.check([1, 2, 3]) == Paint.NONE and Paint.check(["d9202e"]) == Paint.NONE, "odd colors are refused")
	check(Net.check_number(100) == 0 and Net.check_number("7") == 0 and Net.check_number(null) == 0 and Net.check_number(99) == 99, "odd numbers are refused")

	# Rubbish must do no harm
	for junk: Variant in [{"say": "player", "player": {"name": 5}}, {"say": "player", "player": {"name": "X", "ship": "deathstar", "guns": ["pulse"], "skin": ""}},
			{"say": "player", "player": null}, {"say": 4}, {"hm": 1}, {"say": "switch", "x": [1, [2, [3]]]}, {"say": "player", "player": {"name": "Y", "ship": "skua", "guns": [], "skin": "x"}}]:
		third._say(1, junk)
	for kind in 6:
		for length: int in [0, 1, 3, 9, 40]:
			var bytes := PackedByteArray([kind])
			for n in length:
				bytes.append(randi() % 256)
			third._send(1, bytes, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 1)
			host._send(third.my_id, bytes, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 1)
	await wait(0.5)
	check(host.in_lobby() and third.in_lobby() and host.lobby.members.size() == 3 and host.lobby.members[2].ship == "condor", "nonsense is ignored")

	# Starting and leaving
	host.configure("fill", "rookie")
	var specs := []
	for n: Net in [host, guest, third]:
		n.match_started.connect(func(spec: Dictionary) -> void: specs.append(spec))
	host.start_match()
	check(host.lobby.picking and host.not_ready() != "", "first everyone may choose")
	await wait(2.0, func() -> bool: return guest.picking() and third.picking())
	check(guest.picking() and absf(guest.pick_left - host.pick_left) < 0.5 and host.pick_left > 15.0, "for the same time: %.1f and %.1f" % [host.pick_left, guest.pick_left])
	guest.update_me(player("Ben").merged({"ship": "kestrel"}, true), false)
	host.update_me(player("Ana"), false)
	await wait(0.6)
	check(specs.is_empty() and not host.lobby.members.filter(func(m: Dictionary) -> bool: return m.name == "Ben")[0].choosing, "one who is ready waits for the rest")
	host.configure("map", "relay")
	check(host.lobby.map == "moon", "settings are fixed meanwhile")
	host.stop_picking()
	await wait(2.0, func() -> bool: return not guest.picking())
	check(not guest.picking() and specs.is_empty(), "the host can call it off")
	host.start_match()
	await wait(2.0, func() -> bool: return guest.picking() and third.picking())
	host.pick_left = 0.3
	guest.update_me(player("Ben").merged({"ship": "kestrel"}, true), true)
	await wait(3.0, func() -> bool: return specs.size() == 3)
	check(specs.size() == 3 and specs[0].fighters.any(func(f: Dictionary) -> bool: return f.name == "Ben" and f.ship == "kestrel"), "when the time is over it begins with what is chosen")
	specs.clear()
	host.match_over()
	host.start_match()
	await wait(2.0, func() -> bool: return guest.picking() and third.picking())
	for n: Net in [host, guest, third]:
		n.update_me(player("Cy"), false)
	await wait(2.0, func() -> bool: return specs.size() == 3)
	check(specs.size() == 3 and specs[0].hash() == specs[2].hash() and specs[0].fighters.size() == 4, "everyone gets the same match, with the AI in the empty seat")
	check(specs[0].map == "moon" and specs[0].wins == 5, "on the chosen map")
	host.configure("map", "relay")
	check(host.lobby.map == "moon", "settings are fixed during a match")
	var gone: Array[int] = []
	host.player_left.connect(func(id: int) -> void: gone.append(id))
	var id := guest.my_id
	guest.leave()
	await wait(3.0, func() -> bool: return gone.size() > 0)
	check(gone == ([id] as Array[int]) and host.lobby.members.size() == 2, "the host notices when someone leaves")
	var ends := []
	third.closed.connect(func(why: String) -> void: ends.append(why))
	host.leave()
	await wait(3.0, func() -> bool: return ends.size() > 0)
	check(ends.size() == 1 and not third.in_lobby(), "guests are told when the lobby closes")
	refusals.clear()
	third.join("127.0.0.1", 47820, player("Cy"))
	await wait(8.0, func() -> bool: return refusals.size() > 0)
	check(refusals.size() == 1, "joining a lobby that is gone gives up: %s" % [refusals])
	host.host(player("Ana"))
	guest.join("127.0.0.1", host.lobby.port, player("Ben"))
	await wait(3.0, func() -> bool: return guest.in_lobby())
	host.start_match()
	await wait(2.0, func() -> bool: return guest.picking())
	guest.leave()
	await wait(3.0, func() -> bool: return not host.picking())
	check(host.in_lobby() and not host.picking() and not host.lobby.playing, "if the other side leaves while choosing, it is back to the lobby")
	host.leave()
	print("%d failed" % failures)
	quit(1 if failures else 0)


## State and commands must survive the trip.
func _wire() -> void:
	var everyone: Array[Fighter] = []
	for i in 8:
		everyone.append(Fighter.new("condor", ["pulse"] as Array[String], i % 2))
	var a := Duel.new(Arena.new(), everyone, 7)
	var others: Array[Fighter] = []
	for i in 8:
		others.append(Fighter.new("condor", ["pulse"] as Array[String], i % 2))
	var b := Duel.new(Arena.new(), others, 7)
	b.predicting = 0
	var ais := []
	for i in 8:
		ais.append(AiPilot.new("ace", i))
	for t in 60 * 6:
		for i in 8:
			a.fighters[i].input = Wire.rounded(ais[i].think(a, i, 1.0 / 60.0))
		a.step(1.0 / 60.0)
	var buffer := StreamPeerBuffer.new()
	var heard: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8]
	Wire.put_state(buffer, a, heard)
	print("      state of 4v4: %d bytes" % buffer.get_size())
	check(buffer.get_size() < 1380, "a 4v4 state fits in one packet")
	buffer.seek(0)
	check(Wire.get_state(buffer, b) == heard, "the state is read back")
	var off := 0.0
	for t in 30: # half a second of the same commands
		for i in 8:
			b.fighters[i].input = a.fighters[i].input
		a.step(1.0 / 60.0)
		b.predict(1.0 / 60.0, true)
	for i in 8:
		if a.fighters[i].is_alive():
			off = maxf(off, a.fighters[i].flight.position.distance_to(b.fighters[i].flight.position))
	check(off < 0.05, "and both fly on alike: %.4f m apart after half a second" % off)
	var start := Time.get_ticks_usec()
	for t in 60:
		a.step(1.0 / 60.0)
	print("      one 4v4 step: %.2f ms with %d shots" % [(Time.get_ticks_usec() - start) / 60000.0, a.shots.size()])
