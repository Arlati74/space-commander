class_name Fighter
extends RefCounted
## One combatant: a flying ship plus its guns, weapon energy, shield and hull.

const SHIELD_DELAY := 5.0 ## seconds without a hit before the shield refills
const SHIELD_RATE := 14.0
const ENERGY_DELAY := 0.7
const ENERGY_REFILL := 3.5 ## seconds from empty to full

enum { PILOT, ALIEN, PART } ## the last two only in a Mission

var kind := PILOT
var slim := false ## flown by an AI in a Mission, so less of it has to be sent
var team := 0
var title := "" ## the name others see
var skin := "arctic"
var colors: Array = Paint.NONE ## of its decal
var number := 0 ## on its hull; 0 is none
var gone := false ## its player left the match
var life := 0 ## in a free for all: how often it came back, modulo 256
var born := Transform3D.IDENTITY ## and where it did last
var guard := 0.0 ## seconds it still cannot be hurt after that
var fallen := false ## in a copy of a match: the host said it is lost
var target := -1 ## index of the fighter its guns follow
var stats: ShipStats
var flight: FlightModel
var guns: Array[String] = []
var cooldowns: Array[float] = []
var energy := 1.0
var hull := 0.0
var shield := 0.0
var input := ShipInput.new()
var locked: Array[bool] = [] ## per slot: the gimbal is tracking the target
var gimbals: Array[Vector3] = [] ## per slot: where the gun points, in ship space

# Totals for the results screen
var shots := 0
var hits := 0
var damage_dealt := 0.0
var kills := 0
var deaths := 0

var since_hit := 99.0
var since_shot := 99.0


func _init(ship_id: String, loadout: Array[String], side := 0, called := "") -> void:
	team = side
	title = called
	refit(ship_id, loadout)


## Puts the pilot in another ship, or the same one with other guns. Totals stay.
func refit(ship_id: String, loadout: Array[String]) -> void:
	var before := flight
	stats = ShipStats.by_id(ship_id)
	flight = FlightModel.new(stats)
	if before: # until `reset`, it is where the old one was
		flight.position = before.position
		flight.rotation = before.rotation
	guns.clear()
	cooldowns.clear()
	locked.clear()
	gimbals.clear()
	for slot in stats.gun_slots.size():
		guns.append(loadout[slot % loadout.size()] if loadout else "pulse")
		cooldowns.append(0.0)
		locked.append(false)
		gimbals.append(Vector3.FORWARD)


## Swaps in changed numbers for the same ship.
func retune(changed: ShipStats) -> void:
	stats = changed
	flight.stats = changed


func reset(at: Transform3D) -> void:
	flight.position = at.origin
	flight.rotation = at.basis.get_rotation_quaternion()
	flight.velocity = Vector3.ZERO
	flight.turn_velocity = Vector3.ZERO
	flight.acceleration = Vector3.ZERO
	flight.boost_level = 1.0
	flight.boost_locked = false
	flight.boosting = false
	guard = 0.0
	fallen = false
	target = -1
	hull = stats.hull
	shield = stats.shield
	energy = 1.0
	since_hit = 99.0
	since_shot = 99.0
	cooldowns.fill(0.0)
	locked.fill(false)
	gimbals.fill(Vector3.FORWARD)
	input = ShipInput.new()


func is_alive() -> bool:
	return hull > 0.0


func has_lock() -> bool:
	return true in locked


func recover(dt: float) -> void:
	since_hit += dt
	since_shot += dt
	if since_hit > SHIELD_DELAY:
		shield = minf(shield + SHIELD_RATE * dt, stats.shield)
	if since_shot > ENERGY_DELAY:
		energy = minf(energy + dt / ENERGY_REFILL, 1.0)
	for i in cooldowns.size():
		cooldowns[i] -= dt


func take_damage(amount: float) -> void:
	since_hit = 0.0
	var absorbed := minf(shield, amount)
	shield -= absorbed
	hull = maxf(hull - (amount - absorbed), 0.0)
