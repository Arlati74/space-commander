class_name Solid
extends RefCounted
## One solid piece of an obstacle in low flying: a tapered bar with round or flat ends,
## a ball, or a box. Its place is in metres from the obstacle's foot. What is drawn is made from the same numbers.

## How a moving part goes. Parts that move as one share it.
class Motion:
	const FALL_SECONDS := 0.55 ## quick, so that it is seen to be dead before the ship has gone by
	var drift := Vector3.ZERO ## it slides this far to both sides of its place
	var pace := 1.0 ## how fast: a full turn there and back takes TAU / pace seconds
	var phase := 0.0
	var hub := Vector3.ZERO ## or it turns about a line through here
	var axle := Vector3.UP
	var spin := 0.0 ## radians per second
	var swing := 0.0 ## or it swings about that line, so many radians to both sides
	var course := Vector3.ZERO ## or it goes from one side of its place to the other, over and over,
	var sink := 0.0 ## coming up from this far below and going down again at the end
	var path := PackedVector3Array() ## or its hub goes from place to place along this, then starts over
	var faces := Vector3.ZERO ## which way it looks at rest, if it is to look where the path goes
	var beat := 0.0 ## seconds from one flash of light to the next; it is hot for a `share` of them
	var share := 0.3
	var charge := false ## not the flash itself, but the light that swells before it
	var glide := Vector3.ZERO ## or it goes straight on, so many metres per second,
	var since := 0.0 ## from where it was at this time
	var rides: Motion ## what it is fixed to, if that moves too: a head on a neck
	var alarm: Alarm ## with this it waits, and slides by `drift` or turns by `swing` once woken
	var delay := 0.0 ## seconds after the alarm
	var attack := 0.4 ## seconds to get there
	var hold := 1.0 ## to stay
	var release := 1.0 ## and to go back
	var topple := Vector3.ZERO ## the line it falls over about, through `hub`, once shot dead
	var lift := 0.0 ## metres it comes to lie above its feet
	var dies: Alarm ## what it belongs to: once that is shot dead it hangs still and folds by `droop` more
	var droop := 0.0 ## radians
	var tremble := 0.0 ## radians it shakes by meanwhile
	var lively := false ## too small to be seen moving from far away
	var _time := NAN ## when `_pose` was
	var _pose: Transform3D
	var _back: Transform3D

	func pose(time: float) -> Transform3D:
		return rides.pose(time) * _own(time) if rides else _own(time)

	## The other way: from a place to where it would be on the part at rest. Asked many
	## times over for the same moment, by one thread for each land.
	func _undo(time: float) -> void:
		if time != _time or alarm or dies or glide != Vector3.ZERO:
			_pose = pose(time)
			_back = _pose.affine_inverse()
			_time = time

	## 0 at rest, 1 when fully out.
	func woken(time: float) -> float:
		var passed := time - alarm.at - delay
		if passed <= 0.0 or passed >= attack + hold + release:
			return 0.0
		return smoothstep(0.0, attack, passed) * (1.0 - smoothstep(attack + hold, attack + hold + release, passed))

	## Where it has got to, waiting a little at both ends of a slide.
	func _own(time: float) -> Transform3D:
		if alarm:
			var out := woken(minf(time, alarm.fell)) # the dead stay as they were
			if topple != Vector3.ZERO and time > alarm.fell:
				var down := pow(clampf((time - alarm.fell) / FALL_SECONDS, 0.0, 1.0), 2.0)
				var turned := Basis(topple, 1.5 * down)
				return Transform3D(turned, hub - turned * hub + drift * out + Vector3(0, lift * down, 0))
			if swing != 0.0:
				var turned := Basis(axle, swing * out + tremble * sin(time * 34.0 + phase) * minf(out * 8.0, 1.0))
				return Transform3D(turned, hub - turned * hub)
			return Transform3D(Basis.IDENTITY, drift * out)
		if glide != Vector3.ZERO:
			return Transform3D(Basis.IDENTITY, glide * (time - since))
		if spin != 0.0:
			var turned := Basis(axle, fposmod(time * spin + phase, TAU))
			return Transform3D(turned, hub - turned * hub)
		if swing != 0.0:
			var turn := swing * sin(time * pace + phase)
			if dies and time > dies.fell:
				turn = lerpf(swing * sin(dies.fell * pace + phase), droop, smoothstep(0.0, FALL_SECONDS, time - dies.fell))
			var turned := Basis(axle, turn)
			return Transform3D(turned, hub - turned * hub)
		if path:
			return _on_path(fposmod((time * pace + phase) / TAU, 1.0) * (path.size() - 1))
		if course != Vector3.ZERO:
			var t := fposmod((time * pace + phase) / TAU, 1.0)
			var up := smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.84, 1.0, t))
			return Transform3D(Basis.IDENTITY, course * (t * 2.0 - 1.0) + Vector3(0, -sink * (1.0 - up), 0))
		return Transform3D(Basis.IDENTITY, drift * clampf(sin(time * pace + phase) * 1.4, -1.0, 1.0))

	func _on_path(along: float) -> Transform3D:
		var n := mini(int(along), path.size() - 2)
		var turned := Basis.IDENTITY
		if faces != Vector3.ZERO: # bends are shared out between the places on both sides
			var before := path[n + 1] - path[maxi(n - 1, 0)]
			var after := path[mini(n + 2, path.size() - 1)] - path[n]
			turned = Basis(Quaternion(faces, before.lerp(after, along - n).normalized()))
		return Transform3D(turned, path[n].lerp(path[n + 1], along - n) - turned * hub)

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

	## The ball that holds something wherever this takes it: middle and radius of what holds it at rest.
	func widened(ball: Vector4) -> Vector4:
		var middle := Vector3(ball.x, ball.y, ball.z)
		if spin != 0.0 or swing != 0.0:
			ball = Vector4(hub.x, hub.y, hub.z, ball.w + middle.distance_to(hub))
		elif path:
			var box := AABB(path[0], Vector3.ZERO)
			for p in path:
				box = box.expand(p)
			var centre := box.get_center()
			ball = Vector4(centre.x, centre.y, centre.z, ball.w + middle.distance_to(hub) + box.size.length() * 0.5)
		else:
			ball.w += drift.length() + Vector2(course.length(), sink).length()
		return rides.widened(ball) if rides else ball


## What wakes a part. The copies of an obstacle for drawing, flying and planning share one.
class Alarm:
	var kind := ""
	var middle := Vector3.ZERO ## from the obstacle's foot
	var reach := 0.0 ## metres around it that count
	var at := INF ## when it went off, by `clock`
	var fell := INF ## when it was shot dead, by `clock`

static var _alarms := {} ## id -> a weak reference
static var _alarm_lock := Mutex.new()


## The alarm with this id, the same one for as long as anybody holds it. Safe from threads.
static func alarm(id: int, kind: String, middle: Vector3, reach: float) -> Alarm:
	_alarm_lock.lock()
	var known: WeakRef = _alarms.get(id)
	var found: Alarm = known.get_ref() if known else null
	if found == null:
		found = Alarm.new()
		found.kind = kind
		found.middle = middle
		found.reach = reach
		if _alarms.size() > 300:
			for old: int in _alarms.keys():
				if _alarms[old].get_ref() == null:
					_alarms.erase(old)
		_alarms[id] = weakref(found)
	_alarm_lock.unlock()
	return found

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
var buried := 0 ## ends that nobody can see and are not drawn: 1 for a, 2 for b, 3 for both; 4 if both are hard to see from afar
var glow := 0.0 ## how much light it gives off, 0 to 1; only with a tint
var rough := 1.0 ## how uneven: 1 for rock, 0 for things people built
var sides := 7 ## of a bar, in the low poly look
var shade := 1.0 ## how bright the planet's own rock is drawn: less where it is roofed over
var hard := true ## false to fly through it: leaves, light, banners
var burns := false ## a beam of light that hurts whoever flies through it
var motion: Motion ## null for what stands still
var falls := false ## a curtain of falling water: a flat box, drawn by its own shader
var lifts := false ## a jet that throws up whatever flies through it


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


## With ends inside something else. Returns itself.
func with_buried(ends: int) -> Solid:
	buried = ends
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


## Shot dead: nothing to run into any more.
func dead() -> bool:
	return motion != null and (motion.alarm != null and motion.alarm.fell <= clock or motion.dies != null and motion.dies.fell <= clock)


## The same at another time, for who has to plan ahead.
func gap_at(p: Vector3, time: float) -> Vector4:
	if motion == null:
		return _gap(p)
	motion._undo(time)
	var g := _gap(motion._back * p)
	var out := motion._pose.basis * Vector3(g.x, g.y, g.z)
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


## Half its length at rest.
func size() -> float:
	return box.length() if box != Vector3.ZERO else a.distance_to(b) * 0.5 + maxf(ra, rb)


## Radius around the foot that holds all of it.
func reach() -> float:
	if motion == null:
		return _reach(Vector3.ZERO)
	if motion.rides:
		var middle := (a + b) * 0.5
		var ball := motion.widened(Vector4(middle.x, middle.y, middle.z, _reach(middle)))
		return Vector3(ball.x, ball.y, ball.z).length() + ball.w
	if motion.spin != 0.0:
		return motion.hub.length() + _reach(motion.hub)
	if motion.swing != 0.0: # as far as it gets at any of these angles, and a little for those between
		var far := 0.0
		for n in 9:
			var turned := Basis(motion.axle, (absf(motion.swing) + motion.tremble) * (n / 4.0 - 1.0))
			far = maxf(far, _reach(motion.hub - turned.inverse() * motion.hub))
		return minf(far + _reach(motion.hub) * motion.swing / 8.0, motion.hub.length() + _reach(motion.hub))
	if motion.path:
		var far := 0.0
		for p in motion.path:
			far = maxf(far, p.length())
		return far + _reach(motion.hub)
	if motion.course != Vector3.ZERO:
		return minf(maxf(_reach(motion.course), _reach(-motion.course)) + motion.sink, _reach(Vector3.ZERO) + Vector2(motion.course.length(), motion.sink).length())
	return maxf(_reach(motion.drift), _reach(-motion.drift))


func _reach(from: Vector3) -> float:
	if box != Vector3.ZERO:
		return ((basis.inverse() * (a - from)).abs() + box).length()
	return maxf(a.distance_to(from) + ra, b.distance_to(from) + rb)
