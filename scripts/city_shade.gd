class_name CityShade
extends RefCounted
## The shadows of the megacity's houses, in one picture for each chunk around the camera. Each
## dot says how high the shadow reaches there: whatever is lower gets no sun. So one small map
## does for streets, walls and roofs, moving things too, and no lamp has to draw the city again.

const ACROSS := 12 ## chunks along the side of what is known; must match the shader
const REACH := 5.5 ## chunks
const DOTS := 80 ## along the side of a chunk
const DOT := Surface.CHUNK * Surface.CELL / DOTS ## metres
const STEPS := 58 ## that a shadow is followed for

class Job:
	var chunk: Vector2i
	var made := PackedFloat32Array()
	var task := -1

var map := Texture2DArray.new() ## for the shader
var toward: Vector3 ## the sun. Two dots along Z for each one along X, so that a shadow never falls between dots
var _city: Megacity
var _known := {} ## place in the map -> the chunk that is there
var _jobs: Array[Job] = []


func _init(city: Megacity, side: float) -> void:
	_city = city
	toward = Vector3(side, 1.75, -2.0).normalized()
	var blank := Image.create(DOTS + 2, DOTS + 2, false, Image.FORMAT_RF)
	blank.fill(Color(-100.0, 0, 0))
	var all: Array[Image] = []
	for n in ACROSS * ACROSS:
		all.append(blank)
	map.create_from_images(all)


## Works out what is missing around a chunk, on other threads unless `at_once`.
func follow(middle: Vector2i, at_once := false) -> void:
	for job: Job in _jobs.duplicate():
		if WorkerThreadPool.is_task_completed(job.task):
			_take(job)
	var room := 200 if at_once else 4 - _jobs.size()
	if room > 0:
		var missing: Array[Vector2i] = []
		for x in range(-5, 6):
			for z in range(-5, 6):
				var chunk := middle + Vector2i(x, z)
				if Vector2(x, z).length() <= REACH and _known.get(_slot(chunk)) != chunk and not _jobs.any(func(j: Job) -> bool: return j.chunk == chunk):
					missing.append(chunk)
		missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - middle).length_squared() < (b - middle).length_squared())
		for chunk in missing.slice(0, room):
			var job := Job.new()
			job.chunk = chunk
			job.task = WorkerThreadPool.add_task(_work_out.bind(job))
			_jobs.append(job)
	if at_once:
		finish()


## Waits for everything that is being worked out.
func finish() -> void:
	for job: Job in _jobs.duplicate():
		_take(job)


static func _slot(chunk: Vector2i) -> int:
	return posmod(chunk.x, ACROSS) + posmod(chunk.y, ACROSS) * ACROSS


func _take(job: Job) -> void:
	WorkerThreadPool.wait_for_task_completion(job.task)
	_jobs.erase(job)
	map.update_layer(Image.create_from_data(DOTS + 2, DOTS + 2, false, Image.FORMAT_RF, job.made.to_byte_array()), _slot(job.chunk))
	_known[_slot(job.chunk)] = job.chunk


## On another thread. Goes row by row away from the sun: a shadow is as high as what stands two
## rows and one dot nearer to the sun, or as the shadow there, less what the light sinks in between.
func _work_out(job: Job) -> void:
	const C := Surface.CELL
	const PER := int(C / DOT)
	var side := int(signf(toward.x))
	var sink := DOT * 2.0 * toward.y / -toward.z
	var wide := DOTS + 2 + STEPS
	var first := -1 - (STEPS if side < 0 else 0) # dots from the chunk's corner
	var left := job.chunk.x * DOTS + first
	var rows: Array[PackedFloat32Array] = []
	var cells := PackedFloat32Array()
	cells.resize(wide / PER + 3)
	var cells_of := 1 << 30
	var cell_from := 0
	job.made.resize((DOTS + 2) * (DOTS + 2))
	for n in DOTS + 2 + STEPS * 2:
		var j := n - 1 - STEPS * 2
		var z := (job.chunk.y * DOTS + j + 0.5) * DOT
		var iz := floori(z / C)
		var off := _city.bend(z)
		var start := (left + 0.5) * DOT - off
		if iz != cells_of:
			cells_of = iz
			cell_from = floori(start / C) - 1
			for k in cells.size():
				cells[k] = _city.cell_height(cell_from + k, iz)
		# Shadows that arrive here
		var row := PackedFloat32Array()
		row.resize(wide)
		if n < 2:
			row.fill(-100.0)
		else:
			var before := rows[n - 2]
			var from := maxi(-side, 0)
			var to := wide - maxi(side, 0)
			for i in range(from, to):
				row[i] = before[i + side] - sink
			row[0 if side < 0 else wide - 1] = -100.0
		if j >= -1:
			var at := (j + 1) * (DOTS + 2)
			var skip := -1 - first
			for i in DOTS + 2:
				job.made[at + i] = maxf(row[i + skip], -100.0)
		# And what stands here itself
		var u := start / C - cell_from
		var i := 0
		while i < wide:
			var cell := int(u + i * DOT / C)
			var end := mini(ceili((cell + 1 - u) * PER - 0.001), wide)
			var high := cells[cell]
			if high > 0.0:
				for m in range(i, maxi(end, i + 1)):
					if row[m] < high:
						row[m] = high
			i = maxi(end, i + 1)
		rows.append(row)
