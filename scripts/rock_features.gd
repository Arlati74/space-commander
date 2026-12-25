class_name RockFeatures
extends RefCounted
## Obstacles of the planet's own stone, made of Solids. Everything must leave a way
## through that is at least 90 m wide or high for a ship coming down the canyon.

const KINDS: Array[String] = ["arch", "keyhole", "leaning", "garden", "hoodoos", "gate", "shelf", "steps", "ribs", "shards", "divide", "ring", "monoliths"]
const FAR := 226.0 ## nothing reaches further from the foot

## One slice across the canyon. Long obstacles take several, and so follow its bends.
class Cut:
	var site: Features.Site
	var middle: Vector3 ## level, from the obstacle's foot
	var across: Vector3
	var along: Vector3

	func _init(at: Features.Site, forward := 0.0) -> void:
		site = at
		across = at.across
		along = at.along
		middle = along * forward
		if forward != 0.0 and at.room > 0.0:
			var foot := Vector2(at.at.x, at.at.z)
			var spot := at.land._middle(foot + Vector2(middle.x, middle.z))
			var slope := at.land._slope(spot).normalized()
			middle = Vector3(spot.x - foot.x, 0, spot.y - foot.y)
			across = Vector3(slope.x, 0, slope.y) * signf(slope.dot(Vector2(across.x, across.z)))
			along = across.cross(Vector3.UP)

	func flat(aside: float, up: float, forward := 0.0) -> Vector3:
		return middle + across * aside + along * forward + Vector3(0, up, 0)

	## The same, but `up` counts from the ground there.
	func foot(aside: float, up := 0.0, forward := 0.0) -> Vector3:
		var p := flat(aside, 0.0, forward)
		p.y = site.ground(p) + up
		return p

	## How far to one side (-1 or 1) the canyon's wall has risen to a height.
	func edge(side: float, up: float) -> float:
		var x := site.room * 0.7
		while x < 200.0 and site.ground(flat(side * x, 0.0)) < up:
			x += 10.0
		return x * side

	## The height, `up` or less, at which rock can rest on that wall without
	## reaching too far from the foot. Gentle slopes only allow low ones.
	func ledge(side: float, up: float) -> float:
		var most := 50.0
		var x := site.room * 0.7
		while most < up and x < 200.0:
			var here := site.ground(flat(side * x, 0.0))
			if Vector2(x, here).length() > 200.0:
				break
			most = maxf(most, here)
			x += 10.0
		return minf(most, up)


static func make(kind: String, site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	match kind:
		"arch": _arch(out, Cut.new(site), rng)
		"keyhole": _keyhole(out, Cut.new(site), rng)
		"leaning": _leaning(out, Cut.new(site), rng)
		"garden": _garden(out, site, rng)
		"hoodoos": _hoodoos(out, site, rng)
		"gate": _gate(out, Cut.new(site), rng)
		"shelf": _shelf(out, site, rng)
		"steps": _steps(out, site, rng)
		"ribs": _ribs(out, site, rng)
		"shards": _shards(out, site, rng)
		"divide": _divide(out, site, rng)
		"ring": _ring(out, Cut.new(site), rng)
		"monoliths": _monoliths(out, Cut.new(site), rng)
	for part in out:
		if site.land.planet == "ash" and part.tint.a == 0.0: # black on black would be hard to see in time
			part.painted(Color("827a84"), part.rough)
		if part.box == Vector3.ZERO:
			part.a = part.a.limit_length(FAR - part.ra)
			part.b = part.b.limit_length(FAR - part.rb)
	return out.filter(func(part: Solid) -> bool: return part.reach() < 230.0) # a slab far up a slope


static func _side(rng: RandomNumberGenerator) -> float:
	return 1.0 if rng.randf() < 0.5 else -1.0


# Shapes that several kinds are made of ------------------------------------------------------

## A run of bars through some points, as thick as asked at each.
static func _chain(out: Array[Solid], points: PackedVector3Array, thick: PackedFloat32Array) -> void:
	for i in points.size() - 1:
		out.append(Solid.bar(points[i], points[i + 1], thick[i], thick[i + 1]))


## A bow of rock from one place to another, thickest at its feet. `top` is where its
## middle line is highest, `peak` how far along that is, 0 to 1.
static func _bow(out: Array[Solid], from: Vector3, to: Vector3, top: float, thick: float, rng: RandomNumberGenerator, count := 7, peak := 0.5) -> void:
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	var bend := log(0.5) / log(peak)
	for i in count + 1:
		# Closer together near the feet, where it curves most
		var t := 0.5 - 0.5 * cos(PI * i / count)
		var p := from.lerp(to, t)
		var foot := absf(pow(t, bend) * 2.0 - 1.0)
		p.y = lerpf(p.y, top, 1.0 - pow(foot, 2.4))
		if i > 0 and i < count:
			p += Vector3(rng.randf_range(-4, 4), rng.randf_range(-2, 6), rng.randf_range(-4, 4))
		points.append(p)
		widths.append(thick * lerpf(0.78, 1.65, foot * foot) * rng.randf_range(0.85, 1.2))
	_chain(out, points, widths)


## A column of rock, in two pieces with a waist where the soft layer is.
static func _column(out: Array[Solid], foot: Vector3, top: float, thick: float, rng: RandomNumberGenerator, lean := Vector3.ZERO, pieces := 2) -> void:
	top = minf(top, sqrt(maxf(pow(FAR - thick, 2.0) - Vector2(foot.x, foot.z).length_squared(), 400.0)))
	var head := Vector3(foot.x, top - thick * 0.5, foot.z) + lean
	if pieces < 2 or top - foot.y < thick * 2.5:
		out.append(Solid.bar(foot, head, thick * 1.1, thick * 0.8))
		return
	var waist := foot.lerp(head, rng.randf_range(0.42, 0.62))
	out.append(Solid.bar(foot, waist, thick * 1.2, thick * 0.82))
	out.append(Solid.bar(waist, head, thick * 1.02, thick * rng.randf_range(0.42, 0.85)))


## A few boulders around a place.
static func _rubble(out: Array[Solid], cut: Cut, aside: float, count: int, size: float, rng: RandomNumberGenerator) -> void:
	for n in count:
		var r := size * rng.randf_range(0.5, 1.0)
		var p := cut.foot(aside + rng.randf_range(-3, 3) * size, r * 0.2, rng.randf_range(-3, 3) * size)
		out.append(Solid.bar(p, p + Vector3(rng.randf_range(-1, 1), rng.randf_range(0.1, 0.5), rng.randf_range(-1, 1)) * r, r, r * 0.75))


# In canyons --------------------------------------------------------------------------------

## A stone arch growing out of both walls. Sometimes it has a second bow on top, or
## stands on a third foot.
static func _arch(out: Array[Solid], cut: Cut, rng: RandomNumberGenerator) -> void:
	var top := rng.randf_range(122, 168)
	var thick := rng.randf_range(14, 21)
	var skew := rng.randf_range(-35, 35)
	var plain := cut.site.room == 0.0
	var up := 45.0 if cut.site.room < 80.0 else 0.0 # a narrow gorge has no room for its feet
	var left := -rng.randf_range(95, 145) if plain else cut.edge(-1.0, rng.randf_range(15, 60) + up)
	var right := rng.randf_range(95, 145) if plain else cut.edge(1.0, rng.randf_range(15, 60) + up)
	var peak := rng.randf_range(0.36, 0.64)
	var from := cut.foot(left, -8.0, -skew)
	var to := cut.foot(right, -8.0, skew)
	var form := rng.randf()
	if form < 0.3 and right - left > 235.0: # two openings, one wide and one narrow
		var share := 0.36 if rng.randf() < 0.5 else 0.64
		var between := cut.foot(lerpf(left, right, share), -8.0, lerpf(-skew, skew, share))
		_bow(out, from, between, top * (0.72 if share < 0.5 else 1.0), thick * (0.8 if share < 0.5 else 1.0), rng, 7)
		_bow(out, between, to, top * (1.0 if share < 0.5 else 0.72), thick * (1.0 if share < 0.5 else 0.8), rng, 7)
	else:
		_bow(out, from, to, top, thick, rng, 9, peak)
		if form > 0.7: # a thinner bow above, from the shoulder of the first
			var shoulder := out[2].b
			_bow(out, shoulder, cut.foot(right * 1.1, 10.0, skew), minf(top + rng.randf_range(38, 50), 200.0), thick * 0.55, rng, 7)
	_rubble(out, cut, left * 0.92, 2, thick * 0.7, rng)
	_rubble(out, cut, right * 0.92, 2, thick * 0.7, rng)


## A thin wall right across the canyon with one great hole, or a notch open to the sky.
static func _keyhole(out: Array[Solid], cut: Cut, rng: RandomNumberGenerator) -> void:
	var room := cut.site.room
	var wide := rng.randf_range(50, 57) * clampf(room / 115.0, 1.0, 1.25) # half the hole
	var high := rng.randf_range(46, 58)
	var notch := rng.randf() < 0.2
	var hole := rng.randf_range(-1, 1) * (room - wide * 0.8)
	var up := rng.randf_range(high * 0.9, high * 0.9 + 55.0)
	var top := up + high + rng.randf_range(38, 62)
	var slant := rng.randf_range(-0.25, 0.25)
	var left := cut.edge(-1.0, 85.0)
	var right := cut.edge(1.0, 85.0)
	var count := ceili((right - left) / 27.0)
	for i in count + 1:
		var x := lerpf(left, right, float(i) / count)
		var thick := rng.randf_range(17, 23)
		var foot := cut.foot(x, -10.0, x * slant + rng.randf_range(-6, 6))
		var off := absf(x - hole) / (wide + thick)
		if off > 1.0:
			_column(out, foot, top + rng.randf_range(-22, 12) - absf(x) * 0.08, thick, rng)
		else: # the sill, lowest in the middle
			var sill := up - high * sqrt(1.0 - off * off) - thick
			if sill > foot.y + thick:
				_column(out, foot, sill, thick, rng, Vector3.ZERO, 1)
	if not notch:
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		for i in 7:
			var t := i / 3.0 - 1.0
			var x := hole + t * (wide + 26.0)
			var thick := rng.randf_range(18, 23)
			points.append(cut.flat(x, up + high * sqrt(1.0 - pow(absf(t) * 0.86, 2.0)) + thick + 3.0, x * slant))
			widths.append(thick)
		_chain(out, points, widths)
		# More rock above it, up to the top of the wall
		var level := maxf(top - 12.0, up + high + 44.0)
		var last := Vector3.ZERO
		for i in 6:
			var x := hole + (i / 2.5 - 1.0) * (wide + 34.0)
			var p := cut.flat(x, level + rng.randf_range(-9, 9), x * slant + rng.randf_range(-4, 4))
			if i > 0:
				out.append(Solid.bar(last, p, rng.randf_range(17, 22), rng.randf_range(17, 22)))
			last = p


## A great pillar that fell against the wall: under it on one side, over it on the other.
static func _leaning(out: Array[Solid], cut: Cut, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var thick := rng.randf_range(16, 22)
	var slide := rng.randf_range(-55, 55)
	var from := cut.foot(-side * cut.site.room * rng.randf_range(0.72, 0.95), 0.0, -slide)
	var up := cut.ledge(side, rng.randf_range(140, 180))
	var to := cut.flat(cut.edge(side, up) + side * 8.0, up, slide)
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i in 6: # cracked, so the pieces are a little out of line
		points.append(from.lerp(to, i / 5.0) + Vector3(rng.randf_range(-5, 5), rng.randf_range(-3, 4), rng.randf_range(-5, 5)))
		widths.append(thick * lerpf(1.3, 0.85, i / 5.0) * rng.randf_range(0.88, 1.12))
	_chain(out, points, widths)
	# The stump it broke from, and what broke off
	_column(out, cut.foot(-side * cut.site.room * 1.05, -8.0, -slide - 34.0), rng.randf_range(50, 85), thick * 1.35, rng, cut.across * side * 8.0)
	_rubble(out, cut, -side * cut.site.room * 0.8, 5, thick * 0.8, rng)
	if rng.randf() < 0.45: # a smaller one leaning on it
		var rest := points[3] + Vector3(0, thick * 0.6, 0)
		out.append(Solid.bar(cut.foot(-side * cut.site.room * 0.95, -5.0, slide * 0.4 + 40.0), rest, thick * 0.7, thick * 0.45))


## Stacks to weave through, left and right in turn. Nobody has to: the middle stays open.
static func _garden(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var count := rng.randi_range(4, 5)
	var step := 330.0 / (count - 1)
	for n in count:
		var cut := Cut.new(site, (n - (count - 1) * 0.5) * step)
		var thick := rng.randf_range(17, 25)
		var aside := side * (site.room - rng.randf_range(47, 58))
		var top := rng.randf_range(75, 175)
		var foot := cut.foot(aside, -8.0)
		_column(out, foot, top, thick, rng, Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-10, 10)))
		# Lower ones huddle against it on the wall side
		_column(out, cut.foot(aside + side * thick * 1.3, -8.0, rng.randf_range(-14, 14)), top * rng.randf_range(0.45, 0.7), thick * 0.8, rng)
		_column(out, cut.foot(aside + side * thick * 0.5, -8.0, -side * thick * 1.2), top * rng.randf_range(0.25, 0.4), thick * 0.7, rng, Vector3.ZERO, 1)
		side = -side


## Rocks balanced on thin necks. A few stand together, the biggest nearest the middle.
static func _hoodoos(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var count := rng.randi_range(5, 6)
	for n in count:
		var cut := Cut.new(site, (n - (count - 1) * 0.5) * 58.0 + rng.randf_range(-12, 12))
		var size := rng.randf_range(0.65, 1.0) if n != count / 2 else 1.25
		var aside := side * (site.room - rng.randf_range(20, 52)) if site.room > 0.0 else side * rng.randf_range(62, 105)
		_hoodoo(out, cut.foot(aside, -6.0), size, rng)
		if rng.randf() < 0.65:
			side = -side


static func _hoodoo(out: Array[Solid], foot: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	var tall := rng.randf_range(72, 112) * size
	var neck := foot + Vector3(rng.randf_range(-7, 7), tall, rng.randf_range(-7, 7))
	var waist := foot.lerp(neck, rng.randf_range(0.4, 0.55)) + Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3))
	out.append(Solid.bar(foot, waist, 21.0 * size, 12.0 * size))
	out.append(Solid.bar(waist, neck, 14.0 * size, 7.0 * size))
	var turned := Basis.from_euler(Vector3(rng.randf_range(-0.13, 0.13), rng.randf() * TAU, rng.randf_range(-0.13, 0.13)))
	if rng.randf() < 0.35: # a round boulder
		var r := rng.randf_range(20, 25) * size
		var ball := neck + Vector3(0, r * 0.8, 0)
		out.append(Solid.bar(ball - turned.x * r * 0.35, ball + turned.x * r * 0.35, r, r * 0.85))
	else: # a wide cap in layers, the middle one harder and wider
		var half := Vector3(rng.randf_range(25, 32), rng.randf_range(6, 8.5), rng.randf_range(21, 27)) * size
		out.append(Solid.block(neck + Vector3(0, half.y * 0.1, 0), half * Vector3(0.6, 0.8, 0.6), turned.rotated(Vector3.UP, 0.7)))
		out.append(Solid.block(neck + Vector3(0, half.y * 1.5, 0), half, turned))
		out.append(Solid.block(neck + Vector3(0, half.y * 2.9, 0) + turned.x * 4.0 * size, half * Vector3(0.7, 0.75, 0.72), turned.rotated(Vector3.UP, 0.5)))


## Two huge fins with a tall, narrow gap: best taken on one wing.
static func _gate(out: Array[Solid], cut: Cut, rng: RandomNumberGenerator) -> void:
	var gap := rng.randf_range(31, 38) * clampf(cut.site.room / 115.0, 1.0, 1.4) # half of it
	var middle := rng.randf_range(-0.35, 0.35) * cut.site.room
	var tilt := rng.randf_range(-42, 42) # how far the gap leans over
	var stagger := rng.randf_range(-45, 45)
	for side: float in [-1.0, 1.0]:
		var end := cut.edge(side, 70.0)
		var from := middle + side * (gap + 21.0)
		var count := maxi(ceili(absf(end - from) / 26.0), 2)
		var top := rng.randf_range(165, 205)
		for i in count + 1:
			var t := float(i) / count
			var thick := lerpf(18.0, 23.0, t) * rng.randf_range(0.82, 1.15)
			var foot := cut.foot(lerpf(from, end, t), -10.0, side * stagger * (1.0 - t) + rng.randf_range(-5, 5))
			# Half the tilt goes into the foot, so that the gap leans about its middle.
			foot -= cut.across * tilt * 0.5 * (1.0 - t)
			_column(out, foot, top * (1.0 - 0.42 * pow(t, 1.4)) + rng.randf_range(-20, 10), thick, rng, cut.across * tilt * (1.0 - t))


## A roof of rock hanging from one wall, with a few pillars at its lip: a gallery to
## fly through, or keep out in the open beside it.
static func _shelf(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var up := rng.randf_range(96, 118)
	var reach := rng.randf_range(0.0, 14.0)
	var last := Vector3.ZERO
	for n in 7:
		var cut := Cut.new(site, (n - 3) * 38.0)
		var wall := absf(cut.edge(side, up)) + 14.0
		var lip := reach + pow(absf(n - 3) / 3.0, 2.0) * 34.0 + rng.randf_range(-6, 6) # shorter at both ends
		var turned := Basis(cut.across, Vector3.UP, cut.along)
		var middle := (wall + lip) * 0.5
		var half := (wall - lip) * 0.27
		for layer: float in [-1.0, 1.0]: # slabs: the outer one lower
			var tip := Basis.from_euler(Vector3(rng.randf_range(-0.07, 0.07), rng.randf_range(-0.12, 0.12), side * rng.randf_range(0.02, 0.12)))
			var y := up + layer * 5.0 + rng.randf_range(-3, 3)
			out.append(Solid.block(cut.flat(side * (middle + layer * (wall - lip) * 0.24), y), Vector3(half, rng.randf_range(9, 12), 23.0), turned * tip))
		out.append(Solid.bar(cut.flat(side * (wall + 8.0), up - 32.0), cut.flat(side * (middle + 8.0), up - 4.0), 24.0, 13.0))
		var to := cut.flat(side * (lip + 9.0), up + 1.0)
		if n > 0:
			out.append(Solid.bar(last, to, 12.0, 12.0))
		last = to
		if n == 1 or n == 5: # what holds it up
			var foot := Vector3(to.x, site.ground(to) - 6.0, to.z)
			_chain(out, [foot, foot.lerp(to, 0.5), to], [15.0, 8.0, 14.0])
		elif rng.randf() < 0.6: # and what still hangs from it
			out.append(Solid.bar(to, to + Vector3(0, -rng.randf_range(16, 30), 0), 9.0, 2.0))


## Natural bridges one behind another, each at its own height.
static func _steps(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var heights: Array = [[40.0, 110.0, 165.0], [165.0, 110.0, 40.0], [42.0, 0.0, 150.0], [150.0, 0.0, 42.0]][rng.randi() % 4]
	var order := _side(rng)
	for n in 3:
		if heights[n] == 0.0: # room to climb or dive between two that differ much
			continue
		var cut := Cut.new(site, (n - 1) * rng.randf_range(135, 155))
		var up: float = heights[n] + rng.randf_range(-6, 8)
		var slope := order * rng.randf_range(3, 14)
		up = minf(cut.ledge(-1.0, up - slope) + slope, cut.ledge(1.0, up + slope) - slope)
		var skew := rng.randf_range(-22, 22)
		order = -order
		var left := cut.edge(-1.0, up - slope) - 12.0
		var right := cut.edge(1.0, up + slope) + 12.0
		var from := cut.flat(left, up - slope, -skew)
		var to := cut.flat(right, up + slope, skew)
		_bow(out, from, to, up + 12.0, rng.randf_range(12, 16), rng, 7, rng.randf_range(0.4, 0.6))
		_rubble(out, cut, rng.randf_range(-0.8, 0.8) * site.room, 2, 9.0, rng)


## The ribs of a tunnel whose roof fell in long ago.
static func _ribs(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var top := rng.randf_range(118, 145)
	var tilt := rng.randf_range(-30, 30)
	var narrow := rng.randf_range(0.8, 0.95)
	var thick := rng.randf_range(10, 13)
	var broken := rng.randi_range(1, 7) # one rib may have lost its crown
	var crown := Vector3.ZERO
	for n in 5:
		var cut := Cut.new(site, (n - 2) * 74.0)
		var up := top + rng.randf_range(-6, 14)
		var first := out.size()
		_bow(out, cut.foot(-site.room * narrow, -8.0, -tilt), cut.foot(site.room * narrow, -8.0, tilt), up, thick, rng, 7, rng.randf_range(0.42, 0.58))
		if n == broken:
			out.remove_at(first + 3)
			crown = Vector3.ZERO
			continue
		var here := out[first + 3].b
		if crown != Vector3.ZERO and rng.randf() < 0.7: # a strip of the roof is left
			out.append(Solid.bar(crown, here, thick * 0.8, thick * 0.8))
		crown = here


## Long crystals or splinters thrust out of the walls, left and right in turn.
static func _shards(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var plain := site.room == 0.0
	var ice := site.land.planet == "frost"
	var ash := site.land.planet == "ash"
	for n in 5:
		var cut := Cut.new(site, (n - 2) * 68.0 + rng.randf_range(-10, 10))
		var aside := side * (rng.randf_range(65, 100) if plain else site.room * rng.randf_range(0.92, 1.08))
		var foot := cut.foot(aside, -12.0)
		var inward := -cut.across * side
		var long := rng.randf_range(125, 185)
		var lean := rng.randf_range(0.28, 0.62) # from upright, over the canyon
		for m in 3:
			var way := (Vector3.UP * cos(lean) + inward * sin(lean) + cut.along * rng.randf_range(-0.25, 0.25)).normalized()
			var thick := rng.randf_range(15, 20) * (1.0 if m == 0 else 0.62)
			var length := long * (1.0 if m == 0 else rng.randf_range(0.3, 0.6))
			var base := foot + cut.along * (rng.randf_range(-22, 22) if m else 0.0)
			# Thickest a little above the foot, then a long point
			var belly := base + way * length * 0.38
			var shard := [Solid.bar(base, belly, thick * 0.75, thick), Solid.bar(belly, base + way * length, thick, 1.5)]
			for s: Solid in shard:
				s.sides = 5
				s.rough = 0.35
				if ice:
					s.painted(Color("9fd0ea") if m else Color("bfe6f7"), 0.35, 0.12)
				out.append(s)
			if ash and m == 0: # still hot at the point
				var tip := Solid.bar(base + way * length * 0.74, base + way * length, thick * 0.47, 2.0).painted(Color("ff6a26"), 0.35, 0.8)
				tip.sides = 5
				out.append(tip)
			lean = rng.randf_range(-0.5, 0.95)
		side = -side


## A tall blade of rock down the middle of the canyon: left or right?
static func _divide(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var count := 13
	var top := rng.randf_range(120, 175)
	var peak := rng.randf_range(0.25, 0.75)
	var aside := rng.randf_range(-0.10, 0.10) * site.room
	var lean := site.across * rng.randf_range(-22, 22)
	for n in count:
		var t := float(n) / (count - 1)
		var cut := Cut.new(site, (t - 0.5) * 300.0)
		var rise := t / peak if t < peak else (1.0 - t) / (1.0 - peak)
		var up := lerpf(24.0, top, pow(rise, 0.75)) + rng.randf_range(-7, 7)
		var thick := lerpf(14.0, 20.0, rise) * rng.randf_range(0.92, 1.1)
		_column(out, cut.foot(aside + rng.randf_range(-3, 3), -8.0), up, thick, rng, lean * up / top + cut.along * rng.randf_range(2, 14))


# On the plains -----------------------------------------------------------------------------

## A ring of stone standing on edge, whole or broken.
static func _ring(out: Array[Solid], cut: Cut, rng: RandomNumberGenerator) -> void:
	var size := rng.randf_range(68, 90)
	var thick := rng.randf_range(11, 16)
	var count := 14
	var middle := cut.flat(0.0, size * rng.randf_range(0.72, 1.05))
	var tilt := cut.along * rng.randf_range(-0.3, 0.3)
	var lost := rng.randi_range(2, 5) if rng.randf() < 0.45 else -1
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i in count:
		var angle := TAU * i / count - PI / 2.0
		points.append(middle + (cut.across * cos(angle) + (Vector3.UP + tilt).normalized() * sin(angle)) * size * rng.randf_range(0.97, 1.05))
		widths.append(thick * rng.randf_range(0.8, 1.25) * (1.3 - 0.3 * sin(angle)))
	for i in count:
		if i != lost and i != lost + 1:
			var next := (i + 1) % count
			out.append(Solid.bar(points[i], points[next], widths[i], widths[next]))
	_rubble(out, cut, 0.0, 3, 9.0, rng)
	_rubble(out, cut, size * _side(rng), 4, 13.0, rng)


## Tall slabs in a loose circle, or in two rows like an avenue.
static func _monoliths(out: Array[Solid], cut: Cut, rng: RandomNumberGenerator) -> void:
	var avenue := rng.randf() < 0.5
	var count := 8
	var wide := rng.randf_range(78, 105)
	for n in count:
		var aside := (wide * 0.8) * (1.0 if n % 2 else -1.0) if avenue else cos(TAU * n / count + 0.39) * wide * 1.15
		var forward := (n / 2 - 1.5) * 85.0 if avenue else sin(TAU * n / count + 0.39) * wide * 1.15
		var tall := rng.randf_range(60, 130)
		var half := Vector3(rng.randf_range(9, 13), tall * 0.3, rng.randf_range(16, 25))
		var turned := Basis(cut.across, Vector3.UP, cut.along) * Basis.from_euler(Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.4, 0.4), rng.randf_range(-0.16, 0.16)))
		var foot := cut.foot(aside, -4.0, forward)
		out.append(Solid.block(foot + turned.y * half.y, half, turned))
		var worn := Vector3(rng.randf_range(0.8, 0.95), 0.75, rng.randf_range(0.78, 0.94))
		out.append(Solid.block(foot + turned.y * half.y * 2.6 + turned.z * rng.randf_range(-3, 3), half * worn, turned * Basis(Vector3.UP, 0.06)))
		if rng.randf() < 0.6: # a splinter beside it
			foot = cut.foot(aside + rng.randf_range(-16, 16), -4.0, forward + rng.randf_range(18, 26))
			out.append(Solid.bar(foot, foot + Vector3(rng.randf_range(-9, 9), tall * rng.randf_range(0.25, 0.5), rng.randf_range(-9, 9)), 12.0, 4.0))
