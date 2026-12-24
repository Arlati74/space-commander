class_name Livery
extends RefCounted
## A paint job as sharp shapes. Each shape is drawn flat, seen from above or from the
## side, and the faces of the ship are cut along its edges, so the paint stays crisp
## from any distance and looks the same in both graphics styles.

enum { TOP, SIDE } ## the shape's own axes: TOP is (x, z), SIDE is (z, y); -z is ahead
enum { ALL, FLAT, PLUS, MINUS } ## which faces: all, those turned to the view, only its near or far side

class Mark:
	var view := TOP
	var faces := ALL
	var zones: Array = []
	var color := Color.WHITE
	var lit := false
	var everywhere := false ## also over details that are not painted like the hull
	var edges := PackedVector3Array() ## inside where x * u + y * v + z <= 0 for all
	var box := Rect2()

var marks: Array[Mark] = [] ## later ones lie on top
var covered: Array = [] ## bands and trims that are painted like the hull
# What the next shapes get
var view := TOP
var faces := ALL
var zones: Array = []
var lit := false
var everywhere := false
var single := false ## not repeated on the other side of the ship


## The next shapes go here.
func on(where: Array, from := TOP, which := ALL) -> void:
	zones = where
	view = from
	faces = which


## What kind of surface a part of a ship is: "hull", or the name of a detail.
static func kind(color: Color, zone: String) -> String:
	if color == ShipModel.HULL:
		return "hull"
	if color == ShipModel.ORANGE:
		return "band" if zone in ["body", "pod"] else "strip" if zone == "strip" else "tip"
	if color == ShipModel.SHADE:
		return zone if zone in ["spine", "trim", "strip"] else "shade"
	return ""


## The marks that may touch a face, the topmost first.
func over(color: Color, zone: String, n: Vector3) -> Array[Mark]:
	var out: Array[Mark] = []
	if zone == "":
		return out
	var surface := kind(color, zone)
	if surface == "":
		return out
	var plain := surface == "hull" or surface in covered
	for i in range(marks.size() - 1, -1, -1):
		var m := marks[i]
		if not plain and not m.everywhere or m.zones and zone not in m.zones:
			continue
		var across := n.y if m.view == TOP else n.x
		if m.faces == PLUS and across < 0.3 or m.faces == MINUS and across > -0.3:
			continue
		if m.faces == FLAT and (absf(n.y) >= 0.5) != (m.view == TOP):
			continue
		out.append(m)
	return out


static func _flat(p: Vector3, from: int) -> Vector2:
	return Vector2(p.x, p.z) if from == TOP else Vector2(p.z, p.y)


## Cuts a flat shape along the marks: Array of [shape, colour, lit].
static func cut(shape: PackedVector3Array, over_it: Array[Mark], base: Color) -> Array:
	var out := []
	var left: Array[PackedVector3Array] = [shape]
	var bounds: Array[Rect2] = []
	for from in 2:
		var r := Rect2(_flat(shape[0], from), Vector2.ZERO)
		for p in shape:
			r = r.expand(_flat(p, from))
		bounds.append(r)
	for m in over_it:
		var b := bounds[m.view]
		if b.position.x >= m.box.end.x or b.position.y >= m.box.end.y or b.end.x <= m.box.position.x or b.end.y <= m.box.position.y:
			continue
		var next: Array[PackedVector3Array] = []
		for piece in left:
			if _apart(piece, m):
				next.append(piece)
				continue
			var inside := piece
			var rest: Array[PackedVector3Array] = []
			for e in m.edges:
				var front := PackedVector3Array()
				var behind := PackedVector3Array()
				var outside := false
				var q := inside[inside.size() - 1]
				var dq := e.x * (q.x if m.view == TOP else q.z) + e.y * (q.z if m.view == TOP else q.y) + e.z
				for p in inside:
					var dp := e.x * (p.x if m.view == TOP else p.z) + e.y * (p.z if m.view == TOP else p.y) + e.z
					if dp * dq < 0.0 and absf(dp) > 1e-5 and absf(dq) > 1e-5:
						var middle := q.lerp(p, dq / (dq - dp))
						front.append(middle)
						behind.append(middle)
					if dp > 1e-5:
						outside = true
						front.append(p)
					elif dp < -1e-5:
						behind.append(p)
					else:
						front.append(p)
						behind.append(p)
					q = p
					dq = dp
				if outside and front.size() > 2: # a face right along the edge is not cut
					rest.append(front)
				inside = behind
				if inside.size() < 3:
					break
			if inside.size() < 3:
				next.append(piece) # untouched after all
				continue
			next.append_array(rest)
			out.append([inside, m.color, m.lit])
		left = next
		if left.is_empty():
			break
	for piece in left:
		out.append([piece, base, false])
	return out


## Whether a piece lies wholly outside one of the mark's edges. Most do.
static func _apart(piece: PackedVector3Array, m: Mark) -> bool:
	var from_top := m.view == TOP
	for e in m.edges:
		var away := true
		for p in piece:
			if (e.x * p.x + e.y * p.z if from_top else e.x * p.z + e.y * p.y) + e.z < 1e-5:
				away = false
				break
		if away:
			return true
	return false


# Shapes -------------------------------------------------------------------------------

## A shape without dents. From above it is painted on both sides of the ship.
func shape(points: PackedVector2Array, color: Color) -> void:
	var m := Mark.new()
	m.view = view
	m.faces = faces
	m.zones = zones
	m.color = color
	m.lit = lit
	m.everywhere = everywhere
	var middle := Vector2.ZERO
	m.box = Rect2(points[0], Vector2.ZERO)
	for p in points:
		middle += p / points.size()
		m.box = m.box.expand(p)
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		if a.distance_squared_to(b) < 1e-8:
			continue
		var out := (b - a).orthogonal().normalized()
		if out.dot(middle - a) > 0.0:
			out = -out
		m.edges.append(Vector3(out.x, out.y, -out.dot(a)))
	marks.append(m)
	if view == TOP and not single:
		var other := PackedVector2Array()
		for p in points:
			other.append(Vector2(-p.x, p.y))
		single = true
		shape(other, color)
		single = false


func rect(from: Vector2, to: Vector2, color: Color) -> void:
	shape(PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)]), color)


## Everything between two places along the ship, both leaning back by `sweep` per metre out.
func hoop(from: float, to: float, color: Color, sweep := 0.0) -> void:
	if view == SIDE:
		shape(PackedVector2Array([Vector2(from - 20 * sweep, -20), Vector2(to - 20 * sweep, -20), Vector2(to + 20 * sweep, 20), Vector2(from + 20 * sweep, 20)]), color)
	else:
		shape(PackedVector2Array([Vector2(0, from), Vector2(20, from + 20 * sweep), Vector2(20, to + 20 * sweep), Vector2(0, to)]), color)


func disc(at: Vector2, radius: float, color: Color, corners := 20) -> void:
	var out := PackedVector2Array()
	for i in corners:
		out.append(at + Vector2.from_angle(TAU * i / corners) * radius)
	shape(out, color)


func star(at: Vector2, radius: float, color: Color, points := 5, waist := 0.42, turn := -PI / 2) -> void:
	for i in points:
		var a := turn + TAU * i / points
		var half := PI / points
		shape(PackedVector2Array([at, at + Vector2.from_angle(a - half) * radius * waist, at + Vector2.from_angle(a) * radius, at + Vector2.from_angle(a + half) * radius * waist]), color)


## A line through points with a width at each, like a brush stroke.
func stroke(points: Array, widths: Array, color: Color, closed := false) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var count := points.size()
	for i in count:
		var p: Vector2 = points[i]
		var before: Vector2 = points[i - 1] if i > 0 or closed else p
		var after: Vector2 = points[(i + 1) % count] if i < count - 1 or closed else p
		var a := (p - before).normalized()
		var b := (after - p).normalized()
		var along := (a + b).normalized()
		var side := along.orthogonal()
		var stretch := 1.0 / maxf(side.dot((a if a else b).orthogonal()), 0.45)
		var w: float = widths[mini(i, widths.size() - 1)] * 0.5 * stretch
		left.append(p + side * w)
		right.append(p - side * w)
	for i in count if closed else count - 1:
		var j := (i + 1) % count
		shape(PackedVector2Array([left[i], left[j], right[j], right[i]]), color)


## A smooth stroke that starts at `width` and runs out to a point; or thin at both ends.
func lick(from: Vector2, bend: Vector2, to: Vector2, width: float, color: Color, both_ends := false, steps := 6) -> void:
	var points := []
	var widths := []
	for i in steps + 1:
		var t := float(i) / steps
		points.append(from.lerp(bend, t).lerp(bend.lerp(to, t), t))
		var share := pow(maxf(sin(PI * pow(t, 0.8)), 0.0), 0.8) if both_ends else pow(1.0 - t, 0.75)
		widths.append(maxf(width * share, 0.012))
	stroke(points, widths, color)


## Fills an area with angular patches. `pick` turns (middle, number) into a colour, or
## null for none; `gap` leaves lines between them.
func patches(area: Rect2, size: Vector2, noise_seed: int, pick: Callable, gap := 0.0, wobble := 0.8, hex := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = noise_seed
	var across := ceili(area.size.x / size.x) + 2
	var down := ceili(area.size.y / size.y) + 2
	var spots := {}
	for i in range(-1, across + 1):
		for j in range(-1, down + 1):
			var at := Vector2(i + (0.5 if hex and posmod(j, 2) == 1 else 0.0), j) + Vector2(rng.randf() - 0.5, rng.randf() - 0.5) * wobble
			spots[Vector2i(i, j)] = area.position + at * size
	var number := 0
	for i in across:
		for j in down:
			var at: Vector2 = spots[Vector2i(i, j)]
			var cell := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])
			for di in range(-2, 3):
				for dj in range(-2, 3):
					var other: Vector2 = spots.get(Vector2i(i + di, j + dj), at)
					if other != at:
						# Measured in patches, so that long ones come out long
						var way := (other - at) / (size * size)
						var line := way.dot((at + other) * 0.5) - gap * 0.5 * way.length()
						cell = _clip(cell, way, line)
			number += 1
			if cell.size() > 2:
				var color: Variant = pick.call(at, number)
				if color is Color:
					shape(cell, color)


static func _clip(cell: PackedVector2Array, way: Vector2, line: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in cell.size():
		var p := cell[i]
		var q := cell[(i + 1) % cell.size()]
		var dp := way.dot(p) - line
		var dq := way.dot(q) - line
		if dp <= 0.0:
			out.append(p)
		if dp * dq < 0.0:
			out.append(p.lerp(q, dp / (dp - dq)))
	return out


# Numbers --------------------------------------------------------------------------------

const DIGIT_WIDTH := 0.46
const THICK := 0.2 ## of a digit one unit high

## The middle lines of each digit, one unit high. A line with `true` closes on itself.
static func _digit(d: int) -> Array:
	var w := DIGIT_WIDTH
	var c := 0.13
	var six := [Vector2(w, 1 - c), Vector2(w - c, 1), Vector2(c, 1), Vector2(0, 1 - c), Vector2(0, c), Vector2(c, 0), Vector2(w - c, 0), Vector2(w, c), Vector2(w, 0.55 - c), Vector2(w - c, 0.55), Vector2(0, 0.55)]
	match d:
		0: return [[Vector2(c, 0), Vector2(w - c, 0), Vector2(w, c), Vector2(w, 1 - c), Vector2(w - c, 1), Vector2(c, 1), Vector2(0, 1 - c), Vector2(0, c)], true]
		1: return [[Vector2(0.04, 0.80), Vector2(0.27, 1.0), Vector2(0.27, 0)], false]
		2: return [[Vector2(0, 1 - c), Vector2(c, 1), Vector2(w - c, 1), Vector2(w, 1 - c), Vector2(w, 0.62), Vector2(0.02, 0.10)], false, [Vector2(-THICK * 0.42, 0), Vector2(w + THICK * 0.45, 0)], false]
		3: return [[Vector2(0, 1 - c), Vector2(c, 1), Vector2(w - c, 1), Vector2(w, 1 - c), Vector2(w, 0.52 + c), Vector2(w - c, 0.52), Vector2(0.12, 0.52)], false,
			[Vector2(0.12, 0.52), Vector2(w - c, 0.52), Vector2(w, 0.52 - c), Vector2(w, c), Vector2(w - c, 0), Vector2(c, 0), Vector2(0, c)], false]
		4: return [[Vector2(w * 0.78, -THICK / 2), Vector2(w * 0.78, 1 + THICK / 2)], false, [Vector2(w * 0.5, 1 + THICK / 2), Vector2(-0.02, 0.27), Vector2(w + 0.12, 0.27)], false]
		5: return [[Vector2(w + 0.05, 1), Vector2(0, 1), Vector2(0, 0.57), Vector2(w - c, 0.57), Vector2(w, 0.57 - c), Vector2(w, c), Vector2(w - c, 0), Vector2(c, 0), Vector2(0, c)], false]
		6: return [six, false]
		7: return [[Vector2(-0.12, 1), Vector2(w, 1), Vector2(w * 0.3, -THICK / 2)], false]
		8: return [[Vector2(c, 0), Vector2(w - c, 0), Vector2(w, c), Vector2(w, 0.52 - c), Vector2(w - c, 0.52), Vector2(c, 0.52), Vector2(0, 0.52 - c), Vector2(0, c)], true,
			[Vector2(c, 0.52), Vector2(w - c, 0.52), Vector2(w, 0.52 + c), Vector2(w, 1 - c), Vector2(w - c, 1), Vector2(c, 1), Vector2(0, 1 - c), Vector2(0, 0.52 + c)], true]
	return [six.map(func(p: Vector2) -> Vector2: return Vector2(w, 1) - p), false]


## Writes a number around `at`. `right` and `up` are where its letters point, one unit long.
func number(value: int, at: Vector2, height: float, right: Vector2, up: Vector2, ink: Color, edge: Color) -> void:
	var text := str(value)
	single = true
	everywhere = true
	var tall := height / (1.0 + THICK) * (1.15 if text.length() == 1 else 1.0)
	var pitch := DIGIT_WIDTH + THICK + 0.10
	var wide := pitch * text.length() - THICK - 0.10
	for layer in 2:
		var thick := THICK + (0.15 if layer == 0 else 0.0)
		for i in text.length():
			var lines := _digit(int(text[i]))
			for l in range(0, lines.size(), 2):
				var points := []
				for p: Vector2 in lines[l]:
					var x := p.x + i * pitch - wide * 0.5
					var y := p.y - 0.5
					points.append(at + (right * (x + y * 0.14) + up * y) * tall)
				if not lines[l + 1] and layer == 0: # the edge goes round the ends too
					var first: Vector2 = points[0]
					var last: Vector2 = points[-1]
					points[0] += (first - points[1]).normalized() * 0.075 * tall
					points[-1] += (last - points[-2]).normalized() * 0.075 * tall
				stroke(points, [thick * tall], edge if layer == 0 else ink, lines[l + 1])
	everywhere = false
	single = false
