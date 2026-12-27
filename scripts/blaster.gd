class_name Blaster
extends RefCounted
## The guns a slot can hold. `drain` is the seconds of steady fire from a full
## weapon tank, whatever the number of slots.

const IDS: Array[String] = ["pulse", "repeater", "cannon", "scatter"]
const ALL := {
	"pulse": {
		"name": "PULSE", "blurb": "Reliable bolts. Good at any range.",
		"damage": 6.0, "rate": 5.0, "speed": 750.0, "range": 1500.0, "spread": 0.0, "pellets": 1, "drain": 7.0,
		"color": Color(0.30, 0.90, 1.0), "size": Vector3(0.28, 0.28, 9.0),
	},
	"repeater": {
		"name": "REPEATER", "blurb": "A fast stream. Forgiving, but light hits.",
		"damage": 1.42, "rate": 12.0, "speed": 760.0, "range": 1200.0, "spread": 0.2, "pellets": 1, "drain": 6.0,
		"color": Color(1.0, 0.82, 0.25), "size": Vector3(0.18, 0.18, 7.0),
	},
	"cannon": {
		"name": "CANNON", "blurb": "Slow, heavy shells. Lead your target.",
		"damage": 30.0, "rate": 1.25, "speed": 520.0, "range": 1800.0, "spread": 0.0, "pellets": 1, "drain": 9.0,
		"color": Color(1.0, 0.36, 0.55), "size": Vector3(0.6, 0.6, 7.0),
	},
	"scatter": {
		"name": "SCATTER", "blurb": "A wide burst. Brutal up close, useless far away.",
		"damage": 6.6, "rate": 1.7, "speed": 700.0, "range": 450.0, "spread": 1.65, "pellets": 7, "drain": 8.0,
		"color": Color(0.50, 1.0, 0.45), "size": Vector3(0.24, 0.24, 4.0),
	},
	# Not for ships: what the battle station shoots with. Its damage only sets how hard a hit
	# shakes the view: see Turrets.bolt_damage.
	"turret": {
		"name": "TURRET", "blurb": "",
		"damage": 30.0, "rate": 3.0, "speed": 1500.0, "range": 2400.0, "spread": 0.0, "pellets": 1, "drain": 1.0,
		"color": Color(0.35, 1.0, 0.30), "size": Vector3(1.3, 1.3, 26.0),
	},
	# What the alien fighters shoot with: slow enough to dodge.
	"sting": {
		"name": "STING", "blurb": "",
		"damage": 4.0, "rate": 3.4, "speed": 430.0, "range": 1000.0, "spread": 0.3, "pellets": 1, "drain": 6.0,
		"color": Color(0.35, 1.0, 0.62), "size": Vector3(0.6, 0.6, 5.0),
	},
	# And what the Leviathan's parasites spit.
	"spit": {
		"name": "SPIT", "blurb": "",
		"damage": 7.0, "rate": 2.4, "speed": 380.0, "range": 850.0, "spread": 0.5, "pellets": 1, "drain": 6.0,
		"color": Color(0.80, 1.0, 0.25), "size": Vector3(1.0, 1.0, 3.0),
	},
	# The living keys throw golden splinters.
	"shard": {
		"name": "SHARD", "blurb": "",
		"damage": 6.0, "rate": 2.6, "speed": 400.0, "range": 850.0, "spread": 0.4, "pellets": 1, "drain": 6.0,
		"color": Color(1.0, 0.72, 0.16), "size": Vector3(0.45, 1.1, 4.2),
	},
}


static func damage_per_second(gun: String) -> float:
	return ALL[gun].damage * ALL[gun].rate * ALL[gun].pellets
