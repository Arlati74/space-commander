class_name Blaster
extends RefCounted
## The guns a slot can hold. `drain` is the seconds of steady fire from a full
## weapon tank, whatever the number of slots.

const IDS: Array[String] = ["pulse", "repeater", "cannon", "scatter"]
const ALL := {
	"pulse": {
		"name": "PULSE", "blurb": "Reliable bolts. Good at any range.",
		"damage": 7.8, "rate": 5.0, "speed": 950.0, "range": 1500.0, "spread": 0.0, "pellets": 1, "drain": 7.0,
		"color": Color(0.30, 0.90, 1.0), "size": Vector3(0.28, 0.28, 9.0),
	},
	"repeater": {
		"name": "REPEATER", "blurb": "A fast stream. Forgiving, but light hits.",
		"damage": 2.9, "rate": 12.0, "speed": 1100.0, "range": 1200.0, "spread": 0.35, "pellets": 1, "drain": 6.0,
		"color": Color(1.0, 0.82, 0.25), "size": Vector3(0.18, 0.18, 7.0),
	},
	"cannon": {
		"name": "CANNON", "blurb": "Slow, heavy shells. Lead your target.",
		"damage": 38.0, "rate": 1.25, "speed": 720.0, "range": 1800.0, "spread": 0.0, "pellets": 1, "drain": 9.0,
		"color": Color(1.0, 0.36, 0.55), "size": Vector3(0.6, 0.6, 7.0),
	},
	"scatter": {
		"name": "SCATTER", "blurb": "A wide burst. Brutal up close, useless far away.",
		"damage": 3.9, "rate": 1.7, "speed": 850.0, "range": 420.0, "spread": 1.7, "pellets": 7, "drain": 8.0,
		"color": Color(0.50, 1.0, 0.45), "size": Vector3(0.24, 0.24, 4.0),
	},
}


static func damage_per_second(gun: String) -> float:
	return ALL[gun].damage * ALL[gun].rate * ALL[gun].pellets
