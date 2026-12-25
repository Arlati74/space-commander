class_name Solid
extends RefCounted
## One solid piece of an obstacle in low flying: a tapered bar with round or flat ends,
## a ball, or a box. Its place is in metres from the obstacle's foot. What is drawn is made from the same numbers.

## How a moving part goes. Parts that move as one share it.
class Motion:
	var drift := Vector3.ZERO ## it slides this far to both sides of its place
	var pace := 1.0 ## how fast: a full turn there and back takes TAU / pace seconds
	var phase := 0.0
	var hub := Vector3.ZERO ## or it turns about a line through here
	var axle := Vector3.UP
	var spin := 0.0 ## radians per second
	var swing := 0.0 ## or it swings about that line, so many radians to both sides
	var course := Vector3.ZERO ## or it goes from one side of its place to the other, over and over,
	var sink := 0.0 ## coming up from this far below and going down again at the end
	var beat := 0.0 ## seconds from one flash of light to the next; it is hot for a `share` of them
	var share := 0.3
	var charge := false ## not the flash itself, but the light that swells before it
	var glide := Vector3.ZERO ## or it goes straight on, so many metres per second,
	var since := 0.0 ## from where it was at this time

	## Where it has got to, waiting a little at both ends of a slide.
	func pose(time: float) -> Transform3D:
		if glide != Vector3.ZERO:
			return Transform3D(Basis.IDENTITY, glide * (time - since))
		if spin != 0.0:
			var turned := Basis(axle, fposmod(time * spin + phase, TAU))
			return Transform3D(turned, hub - turned * hub)
		if swing != 0.0:
			var turned := Basis(axle, swing * sin(time * pace + phase))
			return Transform3D(turned, hub - turned * hub)
		if course != Vector3.ZERO:
			var t := fposmod((time * pace + phase) / TAU, 1.0)
			var up := smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.84, 1.0, t))
			return Transform3D(Basis.IDENTITY, course * (t * 2.0 - 1.0) + Vector3(0, -sink * (1.0 - up), 0))
		return Transform3D(Basis.IDENTITY, drift * clampf(sin(time * pace + phase) * 1.4, -1.0, 1.0))

	## Does a flash burn right now?
	func hot(time: float) -> bool:
		return beat == 0.0 or fposmod(time / beat + phase, 1.0) < share

	## How it is drawn: as `pose`, but light swells and fades. A thin line shows where the next flash goes.
	func seen(time: float) -> Transform3D:
		if beat == 0.0:
			return pose(time)
		var t := fposmod(time / beat + phase, 1.0)
		var soon := smoothstep(share + 0.1, 1.0, t)
		var size := 1.0 - smoothstep(share * 0.8, share, t)
		var scaled: Basis
		if charge:
			size = maxf(lerpf(0.35, 0.9, soon), size * 1.25)
			scaled = Basis.from_scale(Vector3.ONE * size)
		else:
			size = maxf(size, 0.12 if t > 1.0 - share * 1.5 else 0.001)
			var line := axle.abs()
			scaled = Basis.from_scale(Vector3.ONE * size + line * (1.0 - size)) # only used along X, Y or Z of `turned`
			scaled = turned * scaled * turned.inverse()
		return Transform3D(scaled, hub - scaled * hub)

	var turned := Basis.IDENTITY ## which way a flash lies

static var clock := 0.0 ## seconds; moving parts go by this

var a: Vector3 ## one end of a bar, or the middle of a box
var b: Vector3 ## the other end
var ra := 0.0 ## radius of a bar at a and at b
var rb := 0.0
var flat := false ## a bar with flat ends: tanks, discs, columns
var box := Vector3.ZERO ## half the size of a box; zero for a bar
var basis := Basis.IDENTITY ## which way a box is turned

# Looks
var tint := Color(0, 0, 0, 0) ## clear means the planet's own rock
var glow := 0.0 ## how much light it gives off, 0 to 1; only with a tint
var rough := 1.0 ## how uneven: 1 for rock, 0 for things people built
var sides := 7 ## of a bar, in the low poly look
var hard := true ## false to fly through it: leaves, light, banners
var burns := false ## a beam of light that hurts whoever flies through it
var motion: Motion ## null for what stands still


static func bar(from: Vector3, to: Vector3, from_radius: float, to_radius: float) -> Solid:
	var s := Solid.new()
	s.a = from
	s.b = to
	s.ra = from_radius
	s.rb = to_radius
	return s


static func ball(middle: Vector3, radius: float) -> Solid:
	return bar(middle, middle, radius, radius)


## A bar that ends flat, so it can also be a disc.
static func drum(from: Vector3, to: Vector3, from_radius: float, to_radius: float) -> Solid:
	var s := bar(from, to, from_radius, to_radius)
	s.flat = true
	return s


static func block(middle: Vector3, half: Vector3, turned := Basis.IDENTITY) -> Solid:
	var s := Solid.new()
	s.a = middle
	s.b = middle
	s.box = half
	s.basis = turned
	return s


## Paints it as something other than the planet's rock. Returns itself.
func painted(color: Color, unevenness := 0.0, light := 0.0) -> Solid:
	tint = Color(color, 1.0)
	rough = unevenness
	glow = light
	return self


func moving(how: Motion) -> Solid:
	motion = how
	return self


func soft() -> Solid:
	hard = false
	return self


## How far a place is from the surface (negative inside), and the way out: (x, y, z, distance).
func gap(p: Vector3) -> Vector4:
	return gap_at(p, clock)


## The same at another time, for who has to plan ahead.
func gap_at(p: Vector3, time: float) -> Vector4:
	if motion == null:
		return _gap(p)
	var pose := motion.pose(time)
	var g := _gap(pose.affine_inverse() * p)
	var out := pose.basis * Vector3(g.x, g.y, g.z)
	return Vector4(out.x, out.y, out.z, g.w)


func _gap(p: Vector3) -> Vector4:
	if flat:
		return _drum_gap(p)
	if box == Vector3.ZERO:
		var along := b - a
		var t := clampf((p - a).dot(along) / maxf(along.length_squared(), 0.0001), 0.0, 1.0)
		var off := p - a - along * t
		var far := off.length()
		var way := off / far if far > 0.001 else Vector3.UP
		return Vector4(way.x, way.y, way.z, far - lerpf(ra, rb, t))
	var local := basis.inverse() * (p - a)
	var over := local.abs() - box
	var out: Vector3
	var d: float
	if over.x <= 0.0 and over.y <= 0.0 and over.z <= 0.0:
		var axis := over.max_axis_index()
		out = Vector3.ZERO
		out[axis] = 1.0 if local[axis] >= 0.0 else -1.0
		d = over[axis]
	else:
		out = local - local.clamp(-box, box)
		d = out.length()
		out /= d
	out = basis * out
	return Vector4(out.x, out.y, out.z, d)


func _drum_gap(p: Vector3) -> Vector4:
	var way := (b - a).normalized()
	var half := a.distance_to(b) * 0.5
	var along := (p - (a + b) * 0.5).dot(way)
	var aside := (p - a).slide(way)
	var far := aside.length()
	var outward := aside / far if far > 0.001 else way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var over_side := far - lerpf(ra, rb, clampf(along / (2.0 * half) + 0.5, 0.0, 1.0))
	var over_end := absf(along) - half
	var end := way * signf(along)
	var out: Vector3
	var d: float
	if over_side > 0.0 and over_end > 0.0:
		out = outward * over_side + end * over_end
		d = out.length()
		out /= d
	elif over_side > over_end:
		out = outward
		d = over_side
	else:
		out = end
		d = over_end
	return Vector4(out.x, out.y, out.z, d)


## Radius around the foot that holds all of it.
func reach() -> float:
	if motion == null:
		return _reach(Vector3.ZERO)
	if motion.spin != 0.0:
		return motion.hub.length() + _reach(motion.hub)
	if motion.swing != 0.0: # as far as it gets at any of these angles, and a little for those between
		var far := 0.0
		for n in 9:
			var turned := Basis(motion.axle, motion.swing * (n / 4.0 - 1.0))
			far = maxf(far, _reach(motion.hub - turned.inverse() * motion.hub))
		return minf(far + _reach(motion.hub) * motion.swing / 8.0, motion.hub.length() + _reach(motion.hub))
	if motion.course != Vector3.ZERO:
		return minf(maxf(_reach(motion.course), _reach(-motion.course)) + motion.sink, _reach(Vector3.ZERO) + Vector2(motion.course.length(), motion.sink).length())
	return maxf(_reach(motion.drift), _reach(-motion.drift))


func _reach(from: Vector3) -> float:
	if box != Vector3.ZERO:
		return ((basis.inverse() * (a - from)).abs() + box).length()
	return maxf(a.distance_to(from) + ra, b.distance_to(from) + rb)
