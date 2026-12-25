class_name Part
extends Fighter
## Something on the alien carrier that can be aimed at and shot like a ship: one of the
## six generators of its shield, or a weak spot in the hull. It flies nowhere by itself.

const GENERATOR := 13.0 ## metres from the middle to its corners
const CORE := 15.0

var generator := false
var index := 0 ## in Carrier.GENERATORS or Carrier.CORES


func _init(is_generator: bool, number: int, strength: float) -> void:
	super("skua", [] as Array[String], 1, "SHIELD GENERATOR" if is_generator else "WEAK SPOT")
	kind = PART
	generator = is_generator
	index = number
	var s := ShipStats.new()
	s.id = "generator" if generator else "core"
	s.display_name = title
	s.hull = strength
	s.shield = 0.0
	s.gun_slots = []
	s.collision_radius = GENERATOR if generator else CORE
	s.shape = _ball(s.collision_radius)
	stats = s
	flight = FlightModel.new(s)
	guns.clear()
	cooldowns.clear()
	locked.clear()
	gimbals.clear()


func place() -> Vector3:
	return Carrier.GENERATORS[index] if generator else Carrier.CORES[index]


## Rides on the carrier.
func ride(carrier: Carrier, time: float, dt: float) -> void:
	var now := carrier.pose(time)
	flight.position = now * place()
	flight.velocity = (flight.position - carrier.pose(time - dt) * place()) / dt
	flight.rotation = now.basis.get_rotation_quaternion()


## As good as round, so that it is as easy to hit from every side.
static func _ball(radius: float) -> ShipShape:
	var shape := ShipShape.ball(radius)
	var top := Piece.drum(Vector3.ZERO, Vector3.UP * radius * 0.92, radius, radius * 0.35, 8)
	var low := Piece.drum(Vector3.DOWN * radius * 0.92, Vector3.ZERO, radius * 0.35, radius, 8)
	shape.parts = [top, low]
	shape.reach = radius * 1.1
	return shape
