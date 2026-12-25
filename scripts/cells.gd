class_name Cells
extends RefCounted
## Solid things, listed by the cubes of space they stand in, so that only those close
## by need checking. An Arena has one for what stands still, and each MapMover its own.

class Cell:
	var rocks: Array[Arena.Rock] = []
	var blocks: Array[Arena.Block] = []
	var pieces: Array[Piece] = []

const GRID := 160.0
const MARGIN := 24.0 ## things are also listed in the cells they are this close to

var rocks: Array[Arena.Rock] = []
var blocks: Array[Arena.Block] = []
var pieces: Array[Piece] = []
var _cells := {} ## Vector3i -> Cell
var _sorted := -1 ## how many things the cells were made from


## What is near a place, or null.
func near_to(place: Vector3) -> Cell:
	_sort()
	return _cells.get(Vector3i((place / GRID).floor()))


## Metres along the ray until something solid, or `reach` if the way is clear.
func ray(from: Vector3, direction: Vector3, reach: float, padding := 0.0) -> float:
	_sort()
	if padding > MARGIN: # wider than the cells allow for
		return _ray_in(_everything(), from, direction, reach, padding)
	# Walk through the cells along the way, and stop at the first with a hit in it.
	var at := Vector3i((from / GRID).floor())
	var way := Vector3i.ZERO
	var next := Vector3.INF ## metres to the next wall on each axis
	var apart := Vector3.INF ## metres between walls
	for axis in 3:
		if absf(direction[axis]) > 0.0000001:
			way[axis] = 1 if direction[axis] > 0.0 else -1
			apart[axis] = GRID / absf(direction[axis])
			next[axis] = ((at[axis] + (1 if way[axis] > 0 else 0)) * GRID - from[axis]) / direction[axis]
	var nearest := reach
	var gone := 0.0
	while gone < nearest:
		var axis := next.min_axis_index()
		var cell: Cell = _cells.get(at)
		if cell:
			nearest = _ray_in(cell, from, direction, nearest, padding)
		gone = next[axis]
		next[axis] += apart[axis]
		at[axis] += way[axis]
	return nearest


func _ray_in(cell: Cell, from: Vector3, direction: Vector3, reach: float, padding: float) -> float:
	var nearest := reach
	for rock in cell.rocks:
		var to := rock.position - from
		var along := to.dot(direction)
		var radius := rock.radius + padding
		if along < -radius or along - radius > nearest:
			continue
		var miss := to.length_squared() - along * along
		if miss < radius * radius:
			var hit := along - sqrt(radius * radius - miss)
			if hit > 0.0:
				nearest = minf(nearest, hit)
			elif along > 0.0:
				return 0.0
	for block in cell.blocks:
		var half := block.half + Vector3.ONE * padding
		var hit := Arena.ray_box(block.inverse * from, block.inverse.basis * direction, -half, half)
		if hit >= 0.0:
			nearest = minf(nearest, hit)
	for piece in cell.pieces:
		var to := piece.middle - from
		var along := to.dot(direction)
		var radius := piece.reach + padding * 2.0
		if along < -radius or along - radius > nearest or to.length_squared() - along * along > radius * radius:
			continue
		var hit := piece.ray(from, direction, padding)
		if hit >= 0.0:
			nearest = minf(nearest, hit)
	return nearest


func _everything() -> Cell:
	var all := Cell.new()
	all.rocks = rocks
	all.blocks = blocks
	all.pieces = pieces
	return all


## Lists everything by cell, again if something was added or removed.
func _sort() -> void:
	var count := rocks.size() + blocks.size() + pieces.size()
	if count == _sorted:
		return
	_sorted = count
	_cells.clear()
	for rock in rocks:
		for cell in _cells_near(rock.position, Vector3.ONE * rock.radius):
			cell.rocks.append(rock)
	for block in blocks:
		var b := block.transform.basis
		for cell in _cells_near(block.transform.origin, b.x.abs() * block.half.x + b.y.abs() * block.half.y + b.z.abs() * block.half.z):
			cell.blocks.append(block)
	for piece in pieces:
		var box := AABB(piece.faces[0][0], Vector3.ZERO)
		for face in piece.faces:
			for p in face:
				box = box.expand(p)
		for cell in _cells_near(box.get_center(), box.size * 0.5):
			cell.pieces.append(piece)


func _cells_near(at: Vector3, half: Vector3) -> Array[Cell]:
	var low := Vector3i(((at - half - Vector3.ONE * MARGIN) / GRID).floor())
	var high := Vector3i(((at + half + Vector3.ONE * MARGIN) / GRID).floor())
	var out: Array[Cell] = []
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				var key := Vector3i(x, y, z)
				if not _cells.has(key):
					_cells[key] = Cell.new()
				out.append(_cells[key])
	return out
