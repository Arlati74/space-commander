class_name ShipStats
extends Resource
## Every number that decides how a ship flies. Speeds in m/s, accelerations in
## m/s^2, turn values in degrees per second (squared).

@export var display_name := "SKUA"
@export var collision_radius := 5.5

@export_group("Speed")
@export var cruise_speed := 160.0
@export var boost_speed := 320.0

@export_group("Thrusters")
@export var accel_forward := 62.0
@export var accel_retro := 44.0
@export var accel_strafe := 42.0
@export var accel_up := 48.0
@export var accel_down := 38.0
@export var boost_accel_scale := 1.8

@export_group("Turning")
@export var turn_rate := Vector3(72.0, 58.0, 150.0) ## pitch, yaw, roll
@export var turn_accel := Vector3(230.0, 190.0, 480.0)

@export_group("Boost tank")
@export var boost_seconds := 7.0
@export var boost_refill_seconds := 11.0
@export var boost_restart_level := 0.2 ## an emptied tank must refill to this level first
