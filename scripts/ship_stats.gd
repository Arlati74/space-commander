class_name ShipStats
extends Resource
## Every number that sets one ship apart. Speeds in m/s, accelerations in m/s^2,
## turn values in degrees per second (squared). Positions are in ship space: -Z is ahead.

const IDS: Array[String] = ["skua", "kestrel", "condor"]

var id := "skua"
var display_name := "SKUA"
var role := "LIGHT DUELIST"
var blurb := "Tiny, quick and hard to hit. Two guns, so make every shot count."
var collision_radius := 5.5 ## its rough size, for cameras, effects and pilots who keep clear
var shape: ShipShape: ## what can be hit, by shots and by everything else
	get:
		if shape == null:
			shape = ShipShape.of(self)
		return shape

var cruise_speed := 160.0
var boost_speed := 320.0

var accel_forward := 62.0
var accel_retro := 44.0
var accel_strafe := 42.0
var accel_up := 48.0
var accel_down := 38.0
var boost_accel_scale := 1.8

var gravity := 0.0 ## pull toward the ground where the ship flies; none in space

var turn_rate := Vector3(72.0, 50.0, 150.0) ## pitch, yaw, roll
var turn_accel := Vector3(230.0, 190.0, 480.0)
var boost_turn_scale := 1.25 ## how much faster it turns while boosting

var boost_seconds := 7.0
var boost_refill_seconds := 11.0
var boost_restart_level := 0.2 ## an emptied tank must refill to this level first

var hull := 103.0
var shield := 65.0
var gun_slots: Array[Vector3] = [Vector3(-5.0, -0.5, -4.4), Vector3(5.0, -0.5, -4.4)] ## muzzles
var bulk: Array[AABB] = [ ## roughly the body and the wings, to place jets and to break up a wreck
	AABB(Vector3(-1.1, -1.1, -8.5), Vector3(2.2, 2.6, 14.5)),
	AABB(Vector3(-6.8, -0.8, -2.0), Vector3(13.6, 1.6, 7.5)),
]
var eye := Vector3(0, 1.25, -2.6) ## pilot's head
var chase := Vector3(0, 5.2, 21.0) ## chase camera, behind and above


static func by_id(ship_id: String) -> ShipStats:
	var s := ShipStats.new()
	match ship_id:
		"kestrel":
			s.id = "kestrel"
			s.display_name = "KESTREL"
			s.role = "MULTIROLE FIGHTER"
			s.blurb = "The all-rounder. Three guns, and still nimble enough to hold a turn."
			s.collision_radius = 7.0
			s.cruise_speed = 150.0
			s.boost_speed = 300.0
			s.accel_forward = 56.0
			s.accel_retro = 40.0
			s.accel_strafe = 36.0
			s.accel_up = 42.0
			s.accel_down = 33.0
			s.turn_rate = Vector3(60.0, 42.0, 125.0)
			s.turn_accel = Vector3(180.0, 150.0, 380.0)
			s.hull = 130.0
			s.shield = 85.0
			s.gun_slots = [Vector3(-6.6, -0.9, -5.2), Vector3(0, -1.55, -9.4), Vector3(6.6, -0.9, -5.2)]
			s.bulk = [
				AABB(Vector3(-1.7, -1.6, -10.0), Vector3(3.4, 3.6, 18.0)),
				AABB(Vector3(-9.0, -1.4, -3.5), Vector3(18.0, 2.4, 11.0)),
			]
			s.eye = Vector3(0, 1.48, -3.6)
			s.chase = Vector3(0, 6.6, 27.0)
		"condor":
			s.id = "condor"
			s.display_name = "CONDOR"
			s.role = "HEAVY GUNSHIP"
			s.blurb = "Four guns and thick armour. Slow to turn, and nobody will miss you."
			s.collision_radius = 9.0
			s.cruise_speed = 138.0
			s.boost_speed = 280.0
			s.accel_forward = 48.0
			s.accel_retro = 35.0
			s.accel_strafe = 30.0
			s.accel_up = 34.0
			s.accel_down = 28.0
			s.turn_rate = Vector3(48.0, 34.0, 95.0)
			s.turn_accel = Vector3(130.0, 110.0, 260.0)
			s.hull = 200.0
			s.shield = 100.0
			s.gun_slots = [Vector3(-9.4, -0.7, -6.0), Vector3(-6.2, -1.3, -6.6), Vector3(6.2, -1.3, -6.6), Vector3(9.4, -0.7, -6.0)]
			s.bulk = [
				AABB(Vector3(-2.8, -2.2, -12.0), Vector3(5.6, 5.0, 22.0)),
				AABB(Vector3(-11.5, -2.2, -4.0), Vector3(23.0, 4.4, 13.0)),
			]
			s.eye = Vector3(0, 2.02, -6.6)
			s.chase = Vector3(0, 8.6, 35.0)
		"stinger": # what the alien carrier launches. Nobody can choose it
			s.id = "stinger"
			s.display_name = "ALIEN"
			s.role = ""
			s.blurb = ""
			s.collision_radius = 6.0
			s.cruise_speed = 142.0
			s.boost_speed = 250.0
			s.accel_forward = 52.0
			s.turn_rate = Vector3(62.0, 46.0, 130.0)
			s.turn_accel = Vector3(200.0, 160.0, 400.0)
			s.hull = 46.0
			s.shield = 0.0
			s.gun_slots = [Vector3(-4.6, -0.2, -5.4), Vector3(4.6, -0.2, -5.4)]
			s.bulk = [
				AABB(Vector3(-1.4, -1.1, -4.5), Vector3(2.8, 2.4, 9.5)),
				AABB(Vector3(-6.4, -0.8, -5.0), Vector3(12.8, 2.2, 8.0)),
			]
		"mite": # a parasite of the Leviathan. Nobody can choose it either
			s.id = "mite"
			s.display_name = "PARASITE"
			s.role = ""
			s.blurb = ""
			s.collision_radius = 5.5
			s.cruise_speed = 150.0
			s.boost_speed = 260.0
			s.accel_forward = 56.0
			s.turn_rate = Vector3(70.0, 54.0, 140.0)
			s.turn_accel = Vector3(230.0, 190.0, 420.0)
			s.hull = 34.0
			s.shield = 0.0
			s.gun_slots = [Vector3(0, -0.3, -5.6)]
			s.bulk = [
				AABB(Vector3(-2.2, -1.2, -4.5), Vector3(4.4, 2.6, 9.0)),
				AABB(Vector3(-5.6, -1.0, -2.5), Vector3(11.2, 2.0, 5.0)),
			]
		"keyling": # a living house key, from over Jupiter. Nobody can choose it either
			s.id = "keyling"
			s.display_name = "KEY"
			s.role = ""
			s.blurb = ""
			s.collision_radius = 6.0
			s.cruise_speed = 158.0
			s.boost_speed = 275.0
			s.accel_forward = 60.0
			s.turn_rate = Vector3(72.0, 56.0, 150.0)
			s.turn_accel = Vector3(240.0, 200.0, 440.0)
			s.hull = 34.0
			s.shield = 0.0
			s.gun_slots = [Vector3(0, 0.45, -6.2)]
			s.bulk = [
				AABB(Vector3(-1.0, -2.9, -6.0), Vector3(2.0, 6.2, 11.8)),
				AABB(Vector3(-3.2, -1.0, -0.4), Vector3(6.4, 2.0, 5.0)),
			]
	return s
