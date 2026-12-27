class_name BreachHud
extends RefCounted
## The instruments of Jupiter 2011, drawn on the Hud: how it stands, what to shoot, and the
## warning before a big key strikes.

const HALF := 280.0


static func _blink(rate: float) -> bool:
	return fmod(Time.get_ticks_msec() / 1000.0, rate) < rate * 0.62


static func state(hud: Hud, mid: Vector2, m: Breach) -> void:
	var title := ""
	var note := ""
	var color := Ui.ORANGE
	match m.act:
		Breach.Act.TAPE:
			title = "PERSEPHONE"
			note = "FLY TO THE SHIP"
			hud._text(Vector2(mid.x, 98), note, 26, Ui.DIM, 0.5)
			hud._text(Vector2(mid.x, 58), title, 34, Ui.WHITE, 0.5, Ui.TITLE)
			return
		Breach.Act.SWARM:
			title = "KEYS LEFT  %d" % m.keys_left()
			note = "BREAK THE SWARMS"
			hud._bar(mid.x - HALF, 74, HALF * 2.0, 17, m.keys_left() / float(m.keys_full), VaultView.GOLD)
		Breach.Act.KEY:
			title = "THE KEY"
			note = "IT IS STUCK - SHOOT ITS FACE" if m.mood == Breach.Mood.JAM else "PUT A ROCK BETWEEN YOU AND IT, OR JUST SHOOT ITS FACE"
			if not m.vault.key.here:
				note = "SOMETHING IS IN THERE"
			hud._bar(mid.x - HALF, 74, HALF * 2.0, 17, m.key_face().hull / m.key_face().stats.hull, VaultView.GOLD)
		Breach.Act.RISE:
			title = "RED SPOT"
			note = "SOMETHING IS COMING UP" if m.vault.giant.here else "STAND BY"
			color = Ui.RED
		Breach.Act.GIANT, Breach.Act.SACRIFICE:
			title = "THE GIANT KEY"
			var teeth := m.teeth_left()
			hud._bar(mid.x - HALF, 74, HALF * 2.0, 17, m.giant_face().hull / m.giant_face().stats.hull, VaultView.GOLD if m.bare() else Color(VaultView.GOLD, 0.4))
			hud._slab(mid.x - HALF + HALF * 2.0 * Breach.LAST, 70, 4, 25, Ui.WHITE)
			for n in KeyBody.TEETH.size():
				var f := m.tooth(n)
				if f.is_alive():
					hud._bar(mid.x + (n - 2) * 64.0 - 27.0, 97, 54, 9, f.hull / f.stats.hull, Ui.WHITE)
			for n in Breach.NOTCHES:
				hud._slab(mid.x + HALF + 22 + n * 24, 72, 16, 21, Ui.RED if n < m.clunks else Color(1, 1, 1, 0.16))
			if m.act == Breach.Act.GIANT:
				if m.mood == Breach.Mood.TURN:
					note = "IT TURNS THE LOCK - SHOOT ITS FACE  %d" % ceili(maxf(m.mood_left, 0.0))
					color = Ui.RED
				elif teeth == 0:
					note = "SHOOT ITS FACE"
				else:
					note = "SHOOT ITS TEETH" if teeth > 1 else "SHOOT THE LAST TOOTH"
			elif m.held_at == INF:
				note = "ONE OF YOU HAS TO LEAVE THE SHIP. FLY INTO THE AIRLOCK" if m.humans.size() > 1 else "SOMEONE HAS TO HOLD THE LOCK. FLY INTO THE AIRLOCK, OR WAIT"
				color = VaultView.AIR
			elif m.is_held():
				note = "THE LOCK IS HELD - SHOOT ITS FACE NOW"
			hud._text(Vector2(mid.x, 134), note, 26, color, 0.5)
			hud._text(Vector2(mid.x, 58), title, 34, Ui.WHITE, 0.5, Ui.TITLE)
			return
		Breach.Act.DONE:
			return
	hud._text(Vector2(mid.x, 58), title, 34, Ui.WHITE, 0.5, Ui.TITLE)
	hud._text(Vector2(mid.x, 122), note, 26, color, 0.5)


## Diamonds on what can be shot, the airlock, and the way to what is out of view.
static func mark(hud: Hud, mid: Vector2, m: Breach) -> void:
	if m.phase != Duel.Phase.FIGHT:
		return
	var session := hud.session
	var here := session.places[session.eye()].origin
	var box := Rect2(Vector2.ZERO, hud.size).grow(-20)
	var seen := false
	for i in range(m.first_part(), m.fighters.size()):
		if not m.is_foe(session.eye(), i):
			continue
		var place := session.places[i].origin
		var spot: Variant = hud._on_screen(place)
		if spot == null or not box.has_point(spot):
			continue
		seen = true
		if i == session.mine().target:
			continue
		var p: Vector2 = spot
		var r := 9.0 if i < m.first_part() + Vault.SHOALS else 14.0
		hud.draw_polyline(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0), p + Vector2(0, -r)]), VaultView.GOLD, 3.0, true)
		hud._text(p + Vector2(0, r + 24), "%d M" % roundi(place.distance_to(here)), 22, VaultView.GOLD, 0.5)
	if m.act == Breach.Act.SACRIFICE and m.held_at == INF:
		_ring(hud, mid, box, Vault.AIRLOCK, "AIRLOCK", VaultView.AIR, here)
	elif m.act == Breach.Act.SACRIFICE and not m.gone:
		_ring(hud, mid, box, Vault.LATCH, session.duel.fighters[m.volunteer].title.to_upper() if m.volunteer >= 0 else "ENGINEER", Ui.ORANGE, here)
	elif not seen and m.act != Breach.Act.DONE:
		var target := session.mine().target
		if target < 0 or not m.is_foe(session.eye(), target):
			hud._pointer(mid, m.giant_place(), VaultView.GOLD, "PERSEPHONE" if m.act <= Breach.Act.SWARM else "KEY")
	if hud._blocked_left > 0.0:
		var why := "SHOOT ITS FACE" if m.act == Breach.Act.KEY or m.bare() else "IT WILL NOT BREAK" if m.act == Breach.Act.SACRIFICE else "SHOOT ITS TEETH"
		hud._text(Vector2(mid.x, mid.y + 250), "SOLID BRASS  -  %s" % why, 32, Color(VaultView.GOLD, minf(hud._blocked_left * 2.0, 1.0)), 0.5, Ui.STRONG)


static func _ring(hud: Hud, mid: Vector2, box: Rect2, at: Vector3, word: String, color: Color, here: Vector3) -> void:
	var spot: Variant = hud._on_screen(at)
	if spot == null or not box.has_point(spot):
		hud._pointer(mid, at, color, word)
		return
	var p: Vector2 = spot
	hud.draw_arc(p, 34.0, 0.0, TAU, 40, color, 4.0, true)
	hud._text(p + Vector2(0, 62), "%s  %d M" % [word, roundi(at.distance_to(here))], 24, color, 0.5)


## It points at someone, and then it strikes.
static func warn(hud: Hud, mid: Vector2, m: Breach) -> void:
	var b := m.body()
	if b == null or not b.here or m.phase != Duel.Phase.FIGHT or not m.mood in [Breach.Mood.AIM, Breach.Mood.STILL, Breach.Mood.CHARGE, Breach.Mood.SWEEP]:
		return
	var session := hud.session
	var small := b == m.vault.key
	var at := b.pose(m.arena.time)
	var local := at.affine_inverse() * session.mine().flight.position
	var ahead := local.z < 0.0 and local.z > -(KeyBody.TIP * b.size + 950.0)
	var near := ahead and Vector2(local.x, local.y).length() < (Breach.RAMMED + 30.0 if small else Breach.STABBED + 70.0)
	var sweep := m.mood == Breach.Mood.SWEEP
	if sweep:
		near = local.length() < KeyBody.TIP + 150.0 and local.z < 200.0
	var at_me := m.prey == session.me and session.me >= 0
	if not near and not (at_me and m.mood == Breach.Mood.AIM):
		return
	var now := m.mood != Breach.Mood.AIM
	var color := Ui.RED if now else Ui.ORANGE
	var place := Vector2(mid.x, mid.y - 200)
	if _blink(0.14 if now else 0.4):
		hud._text(place, "IT SWINGS - GET AWAY" if sweep else "GET OFF THE LINE" if now else "IT POINTS AT YOU" if at_me else "YOU ARE IN ITS WAY", 50 if now else 40, color, 0.5, Ui.STRONG)
	hud._bar(mid.x - 190, place.y + 14, 380, 13, 1.0 if now else clampf(1.0 - m.mood_left / float(m.level.aim), 0.0, 1.0), color)
	var tip := at * b.tip()
	var spot: Variant = hud._on_screen(tip)
	if spot == null or not Rect2(Vector2.ZERO, hud.size).has_point(spot):
		hud._pointer(mid, tip, color, "TIP")
