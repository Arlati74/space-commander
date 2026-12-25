class_name Wire
extends RefCounted
## The packets sent many times a second, packed small: pilot commands going to
## the host, and the state of every ship coming back.

const INPUT_BYTES := 15


static func put_input(b: StreamPeerBuffer, input: ShipInput) -> void:
	for v: Vector3 in [input.thrust, input.turn]:
		for axis in 3:
			b.put_16(roundi(clampf(v[axis], -1.0, 1.0) * 32767.0))
	b.put_u8(roundi(clampf(input.limiter, 0.0, 1.0) * 255.0))
	b.put_u8(int(input.boost) | int(input.brake) << 1 | int(input.coupled) << 2 | int(input.fire) << 3 | int(input.gimbal < 1.0) << 4)
	b.put_8(input.target)


static func get_input(b: StreamPeerBuffer) -> ShipInput:
	var input := ShipInput.new()
	input.thrust = Vector3(b.get_16(), b.get_16(), b.get_16()) / 32767.0
	input.turn = Vector3(b.get_16(), b.get_16(), b.get_16()) / 32767.0
	input.limiter = b.get_u8() / 255.0
	var flags := b.get_u8()
	input.boost = flags & 1
	input.brake = flags & 2
	input.coupled = flags & 4
	input.fire = flags & 8
	input.gimbal = Pilot.MOUSE_GIMBAL if flags & 16 else 1.0
	input.target = b.get_8()
	return input


## What the host will read. A pilot flies by this too, so that both agree.
static func rounded(input: ShipInput) -> ShipInput:
	var b := StreamPeerBuffer.new()
	put_input(b, input)
	b.seek(0)
	return get_input(b)


## `heard` is the number of the last command used from each fighter's player.
static func put_state(b: StreamPeerBuffer, duel: Duel, heard: Array[int]) -> void:
	b.put_u8(duel.phase)
	b.put_float(duel.phase_left)
	b.put_u8(duel.round_index % 256)
	b.put_u8(duel.score.size())
	for wins in duel.score:
		b.put_u8(wins)
	b.put_float(duel.clock)
	b.put_float(duel.arena.time)
	b.put_u8(duel.fighters.size())
	for i in duel.fighters.size():
		var f := duel.fighters[i]
		if f.kind == Fighter.PART:
			b.put_half(f.hull)
			continue
		if f.slim:
			_put_slim(b, f)
			continue
		var s := f.flight
		b.put_u32(heard[i])
		b.put_u8(f.life)
		b.put_u8(roundi(clampf(f.guard, 0.0, 5.0) * 50.0))
		for v: Vector3 in [s.position, s.velocity, s.turn_velocity]:
			for axis in 3:
				b.put_float(v[axis])
		for part: float in [s.rotation.x, s.rotation.y, s.rotation.z, s.rotation.w, s.boost_level, f.energy, f.hull, f.shield,
				minf(f.since_hit, 99.0), minf(f.since_shot, 99.0)]:
			b.put_float(part)
		b.put_u8(int(s.boost_locked) | int(s.boosting) << 1 | int(f.gone) << 2)
		b.put_8(f.target)
		b.put_u32(f.shots)
		put_input(b, f.input)
		b.put_u8(f.guns.size())
		for slot in f.guns.size():
			b.put_float(f.cooldowns[slot])
			b.put_float(f.gimbals[slot].x)
			b.put_float(f.gimbals[slot].y)
			b.put_u8(int(f.locked[slot]))
	duel.put_extra(b)


## Overwrites the match with the host's version. Returns the `heard` list, or an
## empty one if the packet does not fit this match, or this round of it.
static func get_state(b: StreamPeerBuffer, duel: Duel) -> Array[int]:
	var heard: Array[int] = []
	var phase := b.get_u8()
	var phase_left := b.get_float()
	var round_number := b.get_u8()
	if duel.breaks and round_number != duel.round_index % 256:
		return heard # ships may change between rounds, and the news of that comes another way
	duel.phase = clampi(phase, 0, Duel.Phase.size() - 1) as Duel.Phase
	duel.phase_left = phase_left
	duel.round_index = round_number
	if b.get_u8() != duel.score.size():
		return heard
	for side in duel.score.size():
		duel.score[side] = b.get_u8()
	duel.clock = b.get_float()
	duel.arena.time = b.get_float()
	if b.get_u8() != duel.fighters.size():
		return heard
	for f in duel.fighters:
		if f.kind == Fighter.PART:
			f.hull = b.get_half()
			heard.append(0)
			continue
		if f.slim:
			_get_slim(b, f)
			heard.append(0)
			continue
		var s := f.flight
		heard.append(b.get_u32())
		var life := b.get_u8()
		var guard := b.get_u8() / 50.0
		s.position = _vector(b)
		s.velocity = _vector(b)
		s.turn_velocity = _vector(b)
		s.rotation = Quaternion(b.get_float(), b.get_float(), b.get_float(), b.get_float()).normalized()
		s.boost_level = b.get_float()
		f.energy = b.get_float()
		f.hull = b.get_float()
		f.shield = b.get_float()
		f.since_hit = b.get_float()
		f.since_shot = b.get_float()
		var flags := b.get_u8()
		s.boost_locked = flags & 1
		s.boosting = flags & 2
		f.gone = flags & 4
		f.target = b.get_8()
		f.shots = b.get_u32()
		f.input = get_input(b)
		if b.get_u8() != f.guns.size():
			return [] as Array[int]
		for slot in f.guns.size():
			f.cooldowns[slot] = b.get_float()
			var x := b.get_float()
			var y := b.get_float()
			f.gimbals[slot] = Vector3(x, y, -sqrt(maxf(1.0 - x * x - y * y, 0.0)))
			f.locked[slot] = b.get_u8() != 0
		_settle(f, life, guard)
	duel.get_extra(b)
	return heard


## News of who is lost and who is back comes another way, and may overtake the state.
static func _settle(f: Fighter, life: int, guard: float) -> void:
	if life != f.life:
		if posmod(f.life - life, 256) < 128 and not f.fallen: # from before it came back
			f.reset(f.born)
			f.guard = Brawl.GUARD
		else: # it is back, but where and when is still to be told
			f.hull = 0.0
	elif f.fallen:
		f.hull = 0.0
	else:
		f.guard = guard


## What others need to know of a ship no player flies. There can be many, and those
## that are lost take next to nothing.
static func _put_slim(b: StreamPeerBuffer, f: Fighter) -> void:
	var s := f.flight
	b.put_u8(f.life)
	b.put_u8(int(f.is_alive()) | int(s.boosting) << 1 | int(f.gone) << 2 | int(f.input.boost) << 3 | int(f.input.brake) << 4 | int(f.input.coupled) << 5)
	if not f.is_alive():
		return
	for axis in 3:
		b.put_float(s.position[axis])
	for v: Vector3 in [s.velocity, s.turn_velocity]:
		for axis in 3:
			b.put_half(v[axis])
	for part: float in [s.rotation.x, s.rotation.y, s.rotation.z, s.rotation.w]:
		b.put_16(roundi(part * 32767.0))
	for part: float in [f.hull, f.shield]:
		b.put_half(part)
	for v: Vector3 in [f.input.thrust, f.input.turn]:
		for axis in 3:
			b.put_8(roundi(clampf(v[axis], -1.0, 1.0) * 127.0))
	b.put_u8(roundi(clampf(f.input.limiter, 0.0, 1.0) * 255.0))
	b.put_u8(roundi(clampf(s.boost_level, 0.0, 1.0) * 255.0))
	b.put_u8(roundi(clampf(f.guard, 0.0, 5.0) * 50.0))
	b.put_8(f.target)


static func _get_slim(b: StreamPeerBuffer, f: Fighter) -> void:
	var s := f.flight
	var life := b.get_u8()
	var flags := b.get_u8()
	f.gone = flags & 4
	if not flags & 1:
		f.hull = 0.0
		if life != f.life:
			_settle(f, life, 0.0)
		return
	s.position = _vector(b)
	s.velocity = Vector3(b.get_half(), b.get_half(), b.get_half())
	s.turn_velocity = Vector3(b.get_half(), b.get_half(), b.get_half())
	var turn := Quaternion(b.get_16(), b.get_16(), b.get_16(), b.get_16())
	s.rotation = turn.normalized() if turn.length_squared() > 1.0 else Quaternion.IDENTITY
	f.hull = b.get_half()
	f.shield = b.get_half()
	var input := ShipInput.new()
	input.thrust = Vector3(b.get_8(), b.get_8(), b.get_8()) / 127.0
	input.turn = Vector3(b.get_8(), b.get_8(), b.get_8()) / 127.0
	input.limiter = b.get_u8() / 255.0
	input.boost = flags & 8
	input.brake = flags & 16
	input.coupled = flags & 32
	s.boosting = flags & 2
	s.boost_level = b.get_u8() / 255.0
	var guard := b.get_u8() / 50.0
	f.target = b.get_8()
	input.target = f.target
	f.input = input
	_settle(f, life, guard)


static func put_shot(b: StreamPeerBuffer, e: Dictionary) -> void:
	b.put_u8(e.who)
	b.put_u8(e.slot)
	b.put_u32(e.count)
	for v: Vector3 in [e.from, e.aim, e.drift]:
		for axis in 3:
			b.put_float(v[axis])


static func get_shot(b: StreamPeerBuffer) -> Dictionary:
	return {"type": "shot", "who": b.get_u8(), "slot": b.get_u8(), "count": b.get_u32(), "from": _vector(b), "aim": _vector(b), "drift": _vector(b)}


static func _vector(b: StreamPeerBuffer) -> Vector3:
	return Vector3(b.get_float(), b.get_float(), b.get_float())
