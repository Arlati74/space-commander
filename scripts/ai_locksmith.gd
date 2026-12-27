class_name AiLocksmith
extends AiHunter
## A wingman over Jupiter. It shoots at the swarms, gets off the line that a big key points
## along, goes for teeth and faces from the side, and if no player will, it holds the lock.

const WARY := 60.0 ## metres more than what is deadly

var _side := 1.0


func think(duel: Duel, who: int, dt: float) -> ShipInput:
	var m := duel as Breach
	var me := m.fighters[who]
	var ship := me.flight
	_tick += 1
	if _tick % THINK_EVERY == 0:
		_avoid = _find_danger(m.arena, ship)
	var away := _off_line(m, ship)
	if away != Vector3.ZERO:
		return _go(ship, ship.position + away * 400.0 + ship.velocity * 0.3, away * 280.0, true)
	if _goes(m, who):
		return _leave_ship(m, ship)
	var b := m.body()
	var goal := _goal_on(m, who)
	var foe := duel.foe_of(who)
	var bothered := me.since_hit < 1.5 or me.shield < me.stats.shield * 0.3
	var busy := foe != null and foe.kind == Fighter.ALIEN and foe.flight.position.distance_to(ship.position) < (520.0 if bothered else 200.0)
	if goal < 0 or busy or b == null:
		if ship.position.length() > 2000.0 and foe == null: # nobody there yet: up to the wreck
			return _clear_of(m, ship, _go(ship, Vector3(who * 60 - 90, 60, 1250), (Vector3(who * 60 - 90, 60, 1250) - ship.position) * 0.5, false))
		return fight(duel, who, dt)
	var at := b.pose(m.arena.time)
	var part := m.part(goal)
	var local := at.affine_inverse() * ship.position
	if absf(local.x) > 40.0:
		_side = signf(local.x)
	var off := 210.0 if b.size < 1.0 else 380.0 if part.weak else 270.0
	var spot := part.flight.position + at.basis.x * _side * off
	var pace := (spot - ship.position) * 0.9
	var drift := part.flight.velocity.limit_length(200.0)
	var facing := absf(local.x) > b.round_bow * (0.5 if part.weak else 0.12) # not from the edge
	return _clear_of(m, ship, _fly_and_shoot(m, who, part, spot, drift + pace.limit_length(230.0), facing, dt))


## Rocks, and what moves, come before everything else.
func _clear_of(_m: Breach, ship: FlightModel, input: ShipInput) -> ShipInput:
	if _avoid != Vector3.ZERO:
		var out := ship.rotation.inverse() * _avoid
		input.thrust = Vector3(out.x, out.y, -out.z)
		input.boost = false
	return input


func _goal_on(m: Breach, who: int) -> int:
	var first := m.first_part() + Vault.SHOALS
	if m.act == Breach.Act.KEY and m.key_face().is_alive():
		return first
	if m.act == Breach.Act.GIANT or m.act == Breach.Act.SACRIFICE:
		if m.bare():
			return m.fighters.size() - 1
		var best := -1
		var least := INF
		for n in KeyBody.TEETH.size():
			if m.is_foe(who, first + 1 + n):
				var far := m.tooth(n).flight.position.distance_to(m.fighters[who].flight.position) + (0.0 if first + 1 + n == _part else 120.0)
				if far < least:
					least = far
					best = first + 1 + n
		_part = best
		return best
	return -1


## Out of the way of the blade, once there has been time to see where it points.
func _off_line(m: Breach, ship: FlightModel) -> Vector3:
	var b := m.body()
	if b == null or not b.here or not m.mood in [Breach.Mood.AIM, Breach.Mood.STILL, Breach.Mood.CHARGE]:
		return Vector3.ZERO
	if m.mood == Breach.Mood.AIM and m.mood_left > 0.9 - float(skill.react):
		return Vector3.ZERO
	var at := b.pose(m.arena.time)
	var local := at.affine_inverse() * ship.position
	var wide := (Breach.RAMMED if b.size < 1.0 else Breach.STABBED) + WARY
	if local.z > 0.0 or local.z < -(KeyBody.TIP * b.size + 1000.0) or Vector2(local.x, local.y).length() > wide:
		return Vector3.ZERO
	var out := Vector2(local.x, local.y).normalized() + Vector2(signf(local.x) * 0.5, 0.0)
	return (at.basis * Vector3(out.x, out.y, 0.0)).normalized()


## Is it this wingman's turn to stay behind?
func _goes(m: Breach, who: int) -> bool:
	if m.act != Breach.Act.SACRIFICE or m.held_at < INF or m._act_time < Breach.CALL_AI - 8.0:
		return false
	for i in who:
		if not i in m.humans and m.fighters[i].is_alive():
			return false
	return true


func _leave_ship(_m: Breach, ship: FlightModel) -> ShipInput:
	var to := Vault.AIRLOCK - ship.position
	var front := Vault.AIRLOCK + Vector3(0, 0, 260)
	if to.z < 0.0 and Vector2(to.x, to.y).length() < 40.0 + absf(to.z) * 0.2 or to.length() < Vault.AIRLOCK_WIDE:
		return _go(ship, Vault.AIRLOCK, to.limit_length(90.0) + Vector3(to.x, to.y, 0), false)
	return _clear_of(_m, ship, _go(ship, front, (front - ship.position) * 0.6, to.length() > 700.0))
