class_name Part
extends Fighter
## Something on the giant of a mission that can be aimed at and shot like a ship, such as one
## of the generators of the alien carrier's shield. It flies nowhere by itself.

const GENERATOR := 13.0 ## metres from the middle to its corners
const CORE := 15.0

var weak := false ## what hits it hurts the whole giant
var index := 0 ## among those of its kind
var place := Vector3.ZERO ## in the space of what it sits on


func _init(called: String, radius: float, strength: float, at: Vector3, number: int, is_weak := false) -> void:
	super("skua", [] as Array[String], 1, called)
	kind = PART
	weak = is_weak
	index = number
	place = at
	var s := ShipStats.new()
	s.id = "part"
	s.display_name = title
	s.hull = strength
	s.shield = 0.0
	s.gun_slots = []
	s.collision_radius = radius
	s.shape = _ball(s.collision_radius)
	stats = s
	flight = FlightModel.new(s)
	guns.clear()
	cooldowns.clear()
	locked.clear()
	gimbals.clear()


## Goes along with what it sits on: where that is, and where it was `dt` ago.
func ride(now: Transform3D, before: Transform3D, dt: float) -> void:
	flight.position = now * place
	flight.velocity = (flight.position - before * place) / dt
	flight.rotation = now.basis.get_rotation_quaternion()


## As good as round, so that it is as easy to hit from every side.
static func _ball(radius: float) -> ShipShape:
	var shape := ShipShape.ball(radius)
	var top := Piece.drum(Vector3.ZERO, Vector3.UP * radius * 0.92, radius, radius * 0.35, 8)
	var low := Piece.drum(Vector3.DOWN * radius * 0.92, Vector3.ZERO, radius * 0.35, radius, 8)
	shape.parts = [top, low]
	shape.reach = radius * 1.1
	return shape
