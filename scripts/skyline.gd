class_name Skyline
extends RefCounted
## Works out which parts of the land are hidden behind nearer ground, so that they need not be drawn:
## in a canyon that is most of them. It never guesses. A chunk only counts as hidden if ground that is really
## drawn covers all of it, seen from everywhere near the eye, so that nobody can see what is left out.
##
## How: rays go out from the eye all round. On each, the steepest look at the ground so far is the horizon.
## A box whose top lies below the horizon, in all the ways it takes up, can't be seen.
## All of that runs on another thread, for where the eye is about to be.

const CELL := Surface.CELL
const SIDE := Surface.CHUNK ## cells along the side of a chunk
const WIDE := 1024 ## cells of the table of the ground, which goes round and round
const BLOCKS := 4 ## along the side of a chunk: its ground is judged in so many pieces, each with its own height
const FIRST := 1 + BLOCKS * BLOCKS ## in the list of boxes, the first thing after the ground
const NOTHING := -1.0e6
const RAYS := 360
const REACH := 1700.0 ## metres: ground beyond that hides nothing, so that rays stay close enough together
const LEEWAY := 20.0 ## metres to each side and
const LEEWAY_UP := 14.0 ## up and down that the eye may be from the place this was worked out for
const SPREAD := 2 ## cells: the lowest ground so far around counts. Enough for the leeway and half the way between two rays

## What a chunk is like, told once when it is drawn.
class Tile:
	var chunk: Vector2i
	var lows: PackedFloat32Array ## the lowest that is drawn in each cell, row by row. Empty if it can't hide anything
	var boxes: Array[AABB] ## as in `_boxes`. Empty if it is gone


var hidden := {} ## chunk -> bits of what is hidden, from the last time it was worked out: 1 for the ground, then its things
var changes := {} ## chunk -> new bits, where they differ from the time before, and for all chunks that were asked for
var eye := Vector3(INF, INF, INF) ## where that holds, in whole-world metres
var _task := -1
var _news: Array[Tile] = []
# Only for the thread at work
var _asked: Vector3
var _boxes := {} ## chunk -> Array[AABB] from its corner: one of all its ground, one for each of its blocks, then one for each thing on it
var _anew := {} ## chunk -> true for those to be told again
var _result := {}
var _differing := {}
var _raw := PackedFloat32Array()
var _low := PackedFloat32Array() ## the same with SPREAD
var _known := {} ## chunks in there
var _ways := PackedVector2Array()
var _steps := PackedFloat32Array() ## how far the places on each ray are
var _horizon := PackedFloat32Array() ## how steep it is, up to each step, for each ray
var _highest := 0.0


func _init() -> void:
	_raw.resize(WIDE * WIDE)
	_raw.fill(NOTHING)
	_low = _raw.duplicate()
	for n in RAYS:
		_ways.append(Vector2.from_angle(TAU * n / RAYS))
	var away := CELL * 2.0
	while away < REACH:
		_steps.append(away)
		away += maxf(CELL, away * 0.09)


## The ground of a chunk has been drawn anew, or is gone.
func tell(chunk: Vector2i, lows := PackedFloat32Array(), boxes: Array[AABB] = []) -> void:
	var tile := Tile.new()
	tile.chunk = chunk
	tile.lows = lows
	tile.boxes = boxes
	_news.append(tile)


## Whether what was worked out still holds for an eye here.
func holds(at: Vector3) -> bool:
	return absf(at.x - eye.x) <= LEEWAY and absf(at.z - eye.z) <= LEEWAY and absf(at.y - eye.y) <= LEEWAY_UP


## Whether to work it out again for an eye that will be here.
func out_of_date(at: Vector3) -> bool:
	return not _news.is_empty() or absf(at.x - eye.x) + absf(at.z - eye.z) > LEEWAY * 0.3 or absf(at.y - eye.y) > LEEWAY_UP * 0.3


func busy() -> bool:
	return _task >= 0


## Takes what has been worked out. True if there is something new.
func take() -> bool:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return false
	finish()
	return true


func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		hidden = _result
		changes = _differing
		eye = _asked


## `anew`: chunk -> true for those to have in `changes` in any case.
func ask(at: Vector3, anew: Dictionary) -> void:
	_asked = at
	_anew = anew
	var news := _news
	_news = []
	_task = WorkerThreadPool.add_task(_work.bind(news), true)


# On another thread ------------------------------------------------------------------------------

func _work(news: Array[Tile]) -> void:
	_learn(news)
	var before := _result
	_result = {}
	_differing = {}
	var ex := _asked.x
	var ey := _asked.y
	var ez := _asked.z
	var horizon := PackedFloat32Array()
	horizon.resize(_steps.size() * RAYS)
	var lowest := ey + LEEWAY_UP
	var cx := ex / CELL
	var cz := ez / CELL
	for ray in RAYS:
		var way := _ways[ray] / CELL
		var most := -INF
		var at := ray
		for away in _steps:
			var up := _low[((floori(cz + way.y * away) & 1023) << 10) + (floori(cx + way.x * away) & 1023)] - lowest
			var steep := up / away
			if steep > most:
				most = steep
			horizon[at] = most
			at += RAYS
	_horizon = horizon
	_highest = -INF
	for n in range(horizon.size() - RAYS, horizon.size()):
		_highest = maxf(_highest, horizon[n])
	for chunk: Vector2i in _boxes:
		var boxes: Array[AABB] = _boxes[chunk]
		var corner := Vector3(chunk.x * SIDE * CELL, 0, chunk.y * SIDE * CELL) - _asked
		var bits := 1
		if not _covered(boxes[0], corner):
			for n in range(1, FIRST):
				if not _covered(boxes[n], corner):
					bits = 0
					break
		for n in range(FIRST, boxes.size()):
			if _covered(boxes[n], corner):
				bits |= 2 << n - FIRST
		if bits:
			_result[chunk] = bits
		if bits != before.get(chunk, 0) or _anew.has(chunk):
			_differing[chunk] = bits


## Whether a box lies below the horizon, `corner` being where it counts from, as seen from the eye.
func _covered(box: AABB, corner: Vector3) -> bool:
	const TURN := RAYS / TAU
	var x0 := corner.x + box.position.x - LEEWAY
	var z0 := corner.z + box.position.z - LEEWAY
	var x1 := x0 + box.size.x + LEEWAY * 2.0
	var z1 := z0 + box.size.z + LEEWAY * 2.0
	var near := Vector2(maxf(maxf(x0, -x1), 0.0), maxf(maxf(z0, -z1), 0.0)).length()
	if near <= _steps[0]:
		return false
	var up := corner.y + box.end.y + LEEWAY_UP
	var steep := up / (near if up > 0.0 else Vector2(maxf(-x0, x1), maxf(-z0, z1)).length()) # at most
	if steep >= _highest:
		return false
	var row := (_steps.bsearch(near, false) - 1) * RAYS # the ground on this side of it
	# The ways it takes up, from the one to its middle
	var middle := Vector2(x0 + x1, z0 + z1)
	var a := middle.angle_to(Vector2(x0, z0))
	var b := middle.angle_to(Vector2(x1, z0))
	var c := middle.angle_to(Vector2(x0, z1))
	var d := middle.angle_to(Vector2(x1, z1))
	var way := middle.angle() + TAU
	var ray := floori((way + minf(minf(a, b), minf(c, d))) * TURN)
	var last := ceili((way + maxf(maxf(a, b), maxf(c, d))) * TURN)
	while ray <= last:
		if _horizon[row + ray % RAYS] <= steep:
			return false
		ray += 1
	return true


## Puts news about the ground into the tables.
func _learn(news: Array[Tile]) -> void:
	var around := {} ## chunks where the lowest ground near by may have changed
	for tile in news:
		if tile.boxes:
			_boxes[tile.chunk] = tile.boxes
		else:
			_boxes.erase(tile.chunk)
		if tile.lows.is_empty() and not _known.has(tile.chunk):
			continue
		if tile.lows:
			_known[tile.chunk] = true
		else:
			_known.erase(tile.chunk)
		for z in SIDE:
			var row := ((tile.chunk.y * SIDE + z) & 1023) << 10
			for x in SIDE:
				_raw[row + ((tile.chunk.x * SIDE + x) & 1023)] = tile.lows[z * SIDE + x] if tile.lows else NOTHING
		around[tile.chunk] = true
	for chunk: Vector2i in around:
		const N := SIDE + SPREAD * 2
		const M := N + SPREAD * 2
		var from := chunk * SIDE - Vector2i.ONE * SPREAD * 2
		# First along the rows, then along the columns
		var rows := PackedFloat32Array()
		rows.resize(M * N)
		for z in M:
			var row := ((from.y + z) & 1023) << 10
			for x in N:
				var least := INF
				for k in SPREAD * 2 + 1:
					least = minf(least, _raw[row + ((from.x + x + k) & 1023)])
				rows[z * N + x] = least
		for z in N:
			var row := ((from.y + z + SPREAD) & 1023) << 10
			for x in N:
				var least := INF
				for k in SPREAD * 2 + 1:
					least = minf(least, rows[(z + k) * N + x])
				_low[row + ((from.x + x + SPREAD) & 1023)] = least
