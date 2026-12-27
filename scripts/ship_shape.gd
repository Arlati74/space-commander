class_name ShipShape
extends RefCounted
## The solid form of a ship, in ship space. Shots meet the very parts the hull is drawn
## from. Against the world and other ships it is a set of balls that fill the hull and
## wings, and against wide surfaces the outermost corners of the hull.

## Balls that fill each ship: x, y, z, radius. Those off the middle are there on both sides.
const FILL := {
	"skua": [
		[0, -0.15, -8.8, 0.12], [0, -0.1, -7.3, 0.32], [0, 0, -5.6, 0.5], [0, 0, -4.0, 0.65], [0, 0.05, -2.2, 0.75], [0, 0.05, -0.2, 0.8],
		[0, 0.1, 1.8, 0.78], [0, 0.1, 3.6, 0.7], [0, 0.15, 5.3, 0.48], # body
		[0, 0.85, -2.4, 0.55], [0, 0.8, -0.8, 0.48], [0, 0.7, 1.4, 0.3], [0, 0.7, 3.6, 0.22], [0, -0.8, -3.2, 0.2], [0, -0.85, -1.3, 0.3], # canopy, spine, keel
		[2.5, 0, -0.3, 0.68], [2.5, 0, 1.5, 0.8], [2.5, 0, 3.5, 0.75], [2.5, 0, 5.5, 0.64], [1.4, 0, 0.4, 0.34], [1.4, 0, 2.4, 0.34], [1.4, 0, 4.0, 0.34], # engines
		[4.2, -0.12, 0.2, 0.13], [4.2, -0.12, 1.7, 0.13], [4.2, -0.12, 2.75, 0.13], [5.3, -0.23, -0.9, 0.13], [5.3, -0.23, 0.7, 0.13],
		[6.3, -0.34, -2.0, 0.13], [6.3, -0.34, -0.8, 0.13], [6.85, -0.4, -2.7, 0.13], [6.85, -0.4, -1.2, 0.13], # wing
		[3.7, 2.68, 5.6, 0.1], [3.7, 2.68, 6.5, 0.1], [3.2, 1.7, 4.4, 0.1], [3.2, 1.7, 5.8, 0.1], [3.17, -1.62, 5.3, 0.1], [2.95, -1.25, 4.8, 0.1]], # fins
	"kestrel": [
		[0, -0.35, -10.2, 0.17], [0, -0.28, -8.6, 0.42], [0, -0.15, -6.9, 0.63], [0, -0.1, -5.0, 0.85], [0.4, 0, -3.0, 0.95], [0.45, 0.1, -0.9, 1.08],
		[0.4, 0.2, 1.4, 1.12], [0.35, 0.3, 3.6, 1.15], [0, 0.3, 5.6, 1.08], [0, 0.3, 7.0, 1.0], # body
		[0, 1.35, -2.9, 0.66], [0, 1.05, -4.4, 0.52], [0, 1.35, -1.2, 0.45], [0, 1.35, 1.0, 0.4], [0, 1.38, 3.2, 0.3], # canopy and spine
		[0, -1.2, -8.3, 0.24], [0.2, -1.25, -6.4, 0.32], [0.3, -1.3, -4.4, 0.42], # chin
		[0, 3.65, 7.7, 0.12], [0, 3.65, 6.4, 0.12], [0, 2.6, 7.1, 0.12], [0, 2.5, 5.0, 0.12], # fin
		[2.15, -0.2, -3.0, 0.58], [2.3, -0.15, -0.8, 0.72], [2.5, -0.1, 1.6, 0.74], [3.1, -0.15, 4.0, 0.6], [3.6, -0.2, 6.3, 0.52], # engines
		[4.0, 0.23, -1.0, 0.18], [4.0, 0.25, 0.8, 0.2], [4.0, 0.25, 2.6, 0.2], [5.3, 0.34, 0.4, 0.18], [5.3, 0.34, 2.2, 0.18], [5.3, 0.34, 4.0, 0.18], [5.3, 0.34, 5.3, 0.18],
		[6.6, -0.55, -1.6, 0.34], [6.6, -0.35, 0.4, 0.32], [6.6, -0.15, 2.7, 0.3], [6.6, 0.43, 5.1, 0.15],
		[7.9, -0.28, 3.0, 0.13], [7.9, -0.28, 4.5, 0.13], [7.9, -0.28, 5.7, 0.13], [9.2, -1.0, 4.5, 0.13], [9.2, -1.0, 5.4, 0.13], [9.2, -1.0, 6.3, 0.13]], # wing
	"condor": [
		[0.4, -0.5, -12.0, 0.38], [0.7, -0.3, -10.5, 0.88], [0.9, -0.15, -8.4, 1.15], [0.9, 0, -5.8, 1.4], [1.0, 0.05, -3.0, 1.65], [1.0, 0.1, 0, 1.75],
		[1.0, 0.1, 3.0, 1.75], [0.9, 0.1, 6.0, 1.6], [0.4, 0.1, 8.1, 1.15], # body
		[0, 2.0, -5.4, 0.85], [0, 1.55, -7.6, 0.65], [0, 0.85, -9.0, 0.25], [0.4, 2.15, -2.6, 0.65], [0.4, 2.2, 0, 0.65], [0.35, 2.2, 2.6, 0.65], [0, 2.0, 5.4, 0.52], [0, 1.8, 7.6, 0.38], # canopy and spine
		[0.3, -1.6, -8.6, 0.35], [0.4, -1.75, -5.0, 0.42], [0.6, -1.85, -1.5, 0.44], [0.7, -1.95, 1.8, 0.46], [0.8, -2.0, 3.5, 0.48], # keel
		[4.6, 1.3, 2.0, 0.95], [4.6, 1.3, 3.7, 1.1], [4.6, 1.3, 5.6, 1.1], [4.6, 1.3, 7.4, 1.0], [4.6, 1.3, 8.8, 0.85],
		[4.6, -1.3, 2.0, 0.95], [4.6, -1.3, 3.7, 1.1], [4.6, -1.3, 5.6, 1.1], [4.6, -1.3, 7.4, 1.0], [4.6, -1.3, 8.8, 0.85], # engines
		[3.5, 0, -3.5, 0.35], [3.5, 0, -1.6, 0.35], [5.2, 0, -2.9, 0.34], [5.2, 0, -1.0, 0.34], [7.6, 0, -2.0, 0.36], [7.6, 0, 0, 0.36], [7.6, 0, 2.2, 0.36], [7.6, 0, 4.5, 0.36],
		[6.2, -1.1, -1.9, 0.5], [6.2, -0.95, 0, 0.45], [6.2, -0.7, 2.6, 0.44], [6.4, 0, 5.1, 0.34], [9.4, -0.6, -1.4, 0.42], [9.4, -0.5, 0.6, 0.4], [9.4, -0.4, 2.7, 0.4], [9.5, -0.1, 4.2, 0.3],
		[11.1, -0.43, 0.4, 0.27], [11.1, -0.43, 2.2, 0.27], [11.1, -0.43, 4.1, 0.27], # wing
		[5.55, 4.2, 7.6, 0.14], [5.55, 4.2, 8.9, 0.14], [5.1, 3.3, 6.2, 0.14], [5.1, 3.3, 8.2, 0.14]], # fins
	"stinger": [
		[0, 0, -4.2, 0.4], [0, 0.05, -2.9, 0.8], [0, 0.15, -1.2, 1.1], [0, 0.2, 0.8, 1.05], [0, 0.2, 2.6, 0.8], [0, 0.1, 4.3, 0.55],
		[2.4, 0.5, 0.2, 0.3], [3.9, 0.9, 0.4, 0.3], [5.3, 0.6, -0.9, 0.25], [6.0, 0.2, -2.6, 0.22], [5.4, -0.1, -4.4, 0.2]],
	"mite": [
		[0, -0.1, -3.6, 0.5], [0, 0.1, -2.2, 0.85], [0, 0.25, -0.4, 1.1], [0, 0.3, 1.2, 1.0], [0, 0.2, 2.7, 0.65], [0, 0.05, 4.0, 0.35],
		[1.1, 0.2, -0.5, 0.8], [1.1, 0.25, 1.0, 0.8], [2.9, 0.55, -1.8, 0.2], [2.9, 0.55, 0.15, 0.2], [2.9, 0.55, 2.0, 0.2], [4.6, 0.2, -2.1, 0.15], [4.6, 0.2, 0.25, 0.15], [4.6, 0.2, 2.6, 0.15]],
	"keyling": [
		[0, 0.5, -5.3, 0.4], [0, 0.5, -4.2, 0.42], [0, 0.5, -3.1, 0.42], [0, 0.5, -2, 0.42], [0, 0.3, -0.8, 0.72], [0, 1.1, -0.6, 0.6], [0, -0.6, -0.6, 0.55], [0, -0.6, -5, 0.28], [0, -0.45, -4, 0.25], [0, -0.7, -3, 0.28], [0, -0.5, -2, 0.28], # shaft and teeth
		[0, 0.2, 1, 0.85], [0, 0.2, 2.65, 0.9], [0, 0.2, 4, 0.7], [0, 1.1, 4.82, 0.65], [0, 2.37, 3.55, 0.65], [0, 2.37, 1.75, 0.65], [0, 1.1, 0.48, 0.65], [0, -0.7, 0.48, 0.65], [0, -1.97, 1.75, 0.65], [0, -1.97, 3.55, 0.65], [0, -0.7, 4.82, 0.65], # bow
		[1.25, 0.95, 1.1, 0.45], [1.15, 0.95, 3.1, 0.4], [0, -1.7, -0.3, 0.3], # eyes and chin
		[2.5, -1.5, -1, 0.12], [2.85, -2.9, -1.45, 0.1], [3.14, -4.08, -1.83, 0.09], [2.5, -1.95, 0.6, 0.12], [2.67, -2.88, 0.4, 0.1], [2.82, -3.65, 0.23, 0.09], [2.5, -1.5, 2.2, 0.12], [2.85, -2.9, 2.25, 0.1], [3.14, -4.08, 2.29, 0.09], [2.5, -1.95, 3.8, 0.12], [2.67, -2.88, 4.1, 0.1], [2.82, -3.65, 4.35, 0.09], [2.5, -1.5, 5.4, 0.12], [2.85, -2.9, 5.95, 0.1], [3.14, -4.08, 6.41, 0.09]], # legs
}

static var _known := {} ## ship id -> its shape
static var _guns := {} ## gun id -> its parts, with the muzzle at zero

var parts: Array[Piece] = [] ## what a shot can strike
var fill: Array[Vector4] = [] ## balls: middle and radius
var corners := PackedVector3Array() ## outermost points of the hull
var reach := 0.0 ## radius around the ship's middle that holds all of it
var _ball := 0.0 ## radius of a plain ball


static func of(stats: ShipStats) -> ShipShape:
	if not _known.has(stats.id):
		_known[stats.id] = _make(stats)
	return _known[stats.id]


## For loose things, such as pieces of wreck.
static func ball(radius: float) -> ShipShape:
	var s := ShipShape.new()
	s._ball = radius
	s.reach = radius
	s.fill.append(Vector4(0, 0, 0, radius))
	for way: Vector3 in [Vector3.DOWN, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK, Vector3.UP]:
		s.corners.append(way * radius)
	return s


static func _make(stats: ShipStats) -> ShipShape:
	var s := ShipShape.new()
	s.parts = _without_hidden(ShipModel.solid_parts(stats.id))
	for b: Array in FILL[stats.id]:
		s.fill.append(Vector4(b[0], b[1], b[2], b[3]))
		if b[0] > 0.0:
			s.fill.append(Vector4(-b[0], b[1], b[2], b[3]))
	for slot in stats.gun_slots: # every blaster has a barrel here
		s.fill.append(Vector4(slot.x, slot.y, slot.z + 0.4, 0.2))
		s.fill.append(Vector4(slot.x, slot.y, slot.z + 2.6, 0.3))
	var points := PackedVector3Array(stats.gun_slots)
	for part in s.parts:
		for face in part.faces:
			points.append_array(face)
	for x: float in [-1.0, -0.4, 0.0, 0.4, 1.0]:
		for y: float in [-1.0, 0.0, 1.0]:
			for z: float in [-1.0, 0.0, 1.0]:
				if x == 0.0 and y == 0.0 and z == 0.0:
					continue
				var best := points[0]
				for p in points:
					if p.dot(Vector3(x, y, z)) > best.dot(Vector3(x, y, z)) + 0.0001:
						best = p
				if s._is_new_corner(best):
					s.corners.append(best)
	s.corners.append(Vector3.ZERO) # for ridges and peaks that slip between the others
	for p in points:
		s.reach = maxf(s.reach, p.length())
	return s


func _is_new_corner(at: Vector3) -> bool:
	for c in corners:
		if c.distance_to(at) < 0.8:
			return false
	return true


static func gun_parts(id: String) -> Array[Piece]:
	if not _guns.has(id):
		_guns[id] = _without_hidden(ShipModel.solid_gun(id))
	return _guns[id]


## Leaves out what lies inside another part, such as bands of colour and lamps.
static func _without_hidden(all: Array[Piece]) -> Array[Piece]:
	var out := all.duplicate()
	for part in all:
		for other in out:
			if other == part:
				continue
			var hidden := true
			for face in part.faces:
				for p in face:
					hidden = hidden and other.gap(p).w < 0.08
			if hidden:
				out.erase(part)
				break
	return out


## Metres along a ray to the hull or its guns, or -1 for a miss. All in ship space.
func strike(from: Vector3, way: Vector3, length: float, padding: float, guns: Array[String], slots: Array[Vector3]) -> float:
	var best := _first(parts, from, way, length, padding)
	for slot in guns.size():
		var hit := _first(gun_parts(guns[slot]), from - slots[slot], way, length, padding)
		if hit >= 0.0 and (best < 0.0 or hit < best):
			best = hit
	return best


static func _first(some: Array[Piece], from: Vector3, way: Vector3, length: float, padding: float) -> float:
	var best := -1.0
	for part in some:
		var to := part.middle - from
		var along := clampf(to.dot(way), 0.0, length)
		var near := part.reach + padding * 2.0
		if (to - way * along).length_squared() > near * near:
			continue
		var hit := part.ray(from, way, padding)
		if hit >= 0.0 and hit <= length and (best < 0.0 or hit < best):
			best = hit
	return best


## How far the hull goes from the ship's middle in a direction, in ship space.
func extent(way: Vector3) -> float:
	if _ball > 0.0:
		return _ball
	var most := 0.0
	for c in corners:
		most = maxf(most, c.dot(way))
	return most


## Metres between the hull and a solid part, for a ship at this place and turn.
func clearance(part: Solid, at: Transform3D) -> float:
	var least := INF
	for b in fill:
		least = minf(least, part.gap(at * Vector3(b.x, b.y, b.z)).w - b.w)
	return least
