extends SceneTree
## Lets the AI fight itself and prints win rates.
## godot --headless --path . -s tests/balance.gd -- MODE SHARD   (modes: ships, guns, skill)

const DT := 1.0 / 60.0


func _initialize() -> void:
	var mode := OS.get_cmdline_user_args()[0]
	var shard := int(OS.get_cmdline_user_args()[1])
	var ids := {"ships": ShipStats.IDS, "guns": Blaster.IDS, "skill": AiPilot.SKILLS.keys()}[mode] as Array
	var arena := Arena.new()
	var stop := Time.get_ticks_msec() + 45000
	var n := 0
	while Time.get_ticks_msec() < stop:
		for a: String in ids:
			for b: String in ids:
				if a >= b:
					continue
				var guns_a: Array[String] = [a if mode == "guns" else "pulse"]
				var guns_b: Array[String] = [b if mode == "guns" else "pulse"]
				var duel := Duel.new(arena, [Fighter.new(a if mode == "ships" else "kestrel", guns_a),
					Fighter.new(b if mode == "ships" else "kestrel", guns_b, 1)] as Array[Fighter], shard * 1000 + n)
				var ais := [AiPilot.new(a if mode == "skill" else "pilot", shard * 5000 + n * 2),
					AiPilot.new(b if mode == "skill" else "pilot", shard * 5000 + n * 2 + 1)]
				var t := 0.0
				var crashes := 0
				while duel.phase <= Duel.Phase.FIGHT and t < 180.0:
					for i in 2:
						duel.fighters[i].input = ais[i].think(duel, i, DT)
					duel.step(DT)
					for e in duel.events:
						crashes += int(e.type == "impact" and e.speed > 25.0)
					t += DT
				print("R %s %s %d %d %.1f %.3f %d" % [a, b, duel.score[0], duel.score[1], duel.clock,
					duel.fighters[0].hits / maxf(duel.fighters[0].shots, 1), crashes])
				n += 1
	quit()
