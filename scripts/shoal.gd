class_name Shoal
extends RefCounted
## A swarm of living keys. One Course leads it, and every key follows on it with a delay and a
## place of its own in the stream, so that only the course and who is still whole have to be
## sent. No nodes.

const MOST := 64 ## as many as an int has bits
const LAG := 0.048 ## seconds from one key to the next
const REACH := 8.5 ## metres round a key's middle that a shot may hit

var course := Course.new()
var whole := 0 ## one bit for each key that is not broken
var count := 0 ## how many it had when it was let loose
var lead := 0 ## the key everyone's guns can lock on to
var born := 0.0 ## when the first came out
var wide := 1.0 ## how far they keep from each other
var wounds := PackedFloat32Array()
var turn_for := 0.0 ## the host's plans: seconds until it comes round again
var prey := -1

# Where they all are at one time
var places := PackedVector3Array()
var before := PackedVector3Array() ## and a step earlier
var hub := Vector3.ZERO
var reach := 0.0
var _at := INF
var _lags := PackedFloat32Array()
var _rings := PackedFloat32Array()
var _turns := PackedFloat32Array()
var _rates := PackedFloat32Array()


func _init(number: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2011 + number
	for n in MOST:
		_lags.append(n * LAG + rng.randf() * LAG * 3.0)
		_rings.append(lerpf(5.0, 46.0, sqrt(rng.randf())) * (0.55 + 0.45 * sin(PI * n / MOST)))
		_turns.append(rng.randf() * TAU)
		_rates.append(rng.randf_range(0.5, 1.7) * (1.0 if n % 4 else -1.0))
	places.resize(MOST)
	before.resize(MOST)
	wounds.resize(MOST)


func reset() -> void:
	course.clear()
	whole = 0
	count = 0
	prey = -1
	forget()


func forget() -> void:
	_at = INF


## Lets this many keys loose, one after another. Its first leg says from where.
func pour(many: int, leg: Course.Leg) -> void:
	course.clear()
	course.add(leg)
	count = clampi(many, 1, MOST)
	whole = -1 if count == MOST else (1 << count) - 1
	born = leg.t0
	lead = 0
	wounds.fill(0.0)
	forget()


func is_whole(n: int) -> bool:
	return whole >> n & 1 == 1


func left() -> int:
	var sum := 0
	for n in count:
		sum += whole >> n & 1
	return sum


func is_out(n: int, time: float) -> bool:
	return time - _lags[n] >= born


func pose(n: int, time: float) -> Transform3D:
	var t := maxf(time - _lags[n], born)
	var leg := course.on(t)
	var frame := Basis(leg.turn(t))
	var a := _turns[n] + time * _rates[n]
	var open := wide * smoothstep(0.0, 1.4, t - born + 0.15)
	var at := leg.place(t) + (frame.x * cos(a) + frame.y * sin(a)) * _rings[n] * open
	var way := leg.velocity(t) + (frame.y * cos(a) - frame.x * sin(a)) * _rings[n] * _rates[n] * open
	var speed := way.length()
	return Transform3D(Basis.looking_at(way / speed, frame.y if absf(way.dot(frame.y)) < speed * 0.98 else frame.x) if speed > 1.0 else frame, at)


func place(n: int, time: float) -> Vector3:
	var t := maxf(time - _lags[n], born)
	var leg := course.on(t)
	var frame := Basis(leg.turn(t))
	var a := _turns[n] + time * _rates[n]
	return leg.place(t) + (frame.x * cos(a) + frame.y * sin(a)) * (_rings[n] * wide * smoothstep(0.0, 1.4, t - born + 0.15))


## Works out where every whole key is, and the ball that holds them all.
func settle(time: float, dt: float) -> void:
	if _at == time or course.legs.is_empty():
		return
	var fresh := absf(time - dt - _at) > 0.0001 # no look at it a step ago
	_at = time
	var low := Vector3.INF
	var high := -Vector3.INF
	for n in count:
		if not is_whole(n):
			continue
		before[n] = place(n, time - dt) if fresh else places[n]
		places[n] = place(n, time)
		low = low.min(places[n])
		high = high.max(places[n])
	hub = (low + high) * 0.5 if whole else course.on(time).place(time)
	reach = low.distance_to(high) * 0.5 if whole else 0.0


## The keys this shot meets within the step, the first one first, and those close around it.
func struck(from: Vector3, way: Vector3, many: int, wide_shot: float) -> Array[int]:
	var out: Array[int] = []
	var first := -1
	var soonest := INF
	for n in count:
		if not is_whole(n) or not is_out(n, _at):
			continue
		var a := from - before[n]
		var b := from + way - places[n]
		var along := b - a
		var t := clampf(-a.dot(along) / maxf(along.length_squared(), 0.0001), 0.0, 1.0)
		if (a + along * t).length_squared() < (REACH + wide_shot) * (REACH + wide_shot) and t < soonest:
			soonest = t
			first = n
	if first < 0:
		return out
	out.append(first)
	if many > 1:
		var others := range(count).filter(func(n: int) -> bool: return n != first and is_whole(n) and places[n].distance_to(places[first]) < 26.0)
		others.sort_custom(func(a: int, b: int) -> bool: return places[a].distance_squared_to(places[first]) < places[b].distance_squared_to(places[first]))
		out.append_array(others.slice(0, many - 1))
	return out
