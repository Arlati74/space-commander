class_name Lookout
extends RefCounted
## Plans the way for all AIs that fly low over one land, one after the other on a thread of
## its own. They share what it knows of the canyons, and it looks further ahead while
## nobody asks, so that a plan is quick when it is needed.

const AHEAD := 120 ## stops of the road worked out beyond the last plan: over two kilometres

static var _open: WeakRef ## the one in use

var _of: Surface ## the land that is flown over
var _road: CanyonRoad ## along the same land again, for the thread alone
var _users := 0
var _thread: Thread
var _lock := Mutex.new()
var _bell := Semaphore.new()
var _quit := false
var _asked := {} ## AI's id -> [its question, start]; the first is answered first
var _answers := {} ## AI's id -> plan, null while it is being made


## The one for a land. Everybody who calls this has to `leave` it again.
static func over(land: Surface) -> Lookout:
	var it: Lookout = _open.get_ref() if _open else null
	if it == null or it._of != land or it._quit:
		it = Lookout.new()
		it._of = land
		var own := Surface.make(land.dice, land.planet)
		own.set_detailed(land.detailed)
		it._road = CanyonRoad.new(own)
		_open = weakref(it)
	it._users += 1
	return it


## `question` holds what CanyonPilot.look_ahead wants to know after the road.
func ask(who: Object, question: Array, start: Vector3, at_once := false) -> void:
	if at_once:
		_answers[who.get_instance_id()] = _think(question, start)
		return
	_lock.lock()
	_asked[who.get_instance_id()] = [question, start]
	_lock.unlock()
	if _thread == null:
		_thread = Thread.new()
		_thread.start(_work)
	_bell.post()


## The plan asked for, once it is there, or null.
func answer(who: Object) -> CanyonPilot.Plan:
	var id := who.get_instance_id()
	_lock.lock()
	var plan: CanyonPilot.Plan = _answers.get(id)
	if plan:
		_answers.erase(id)
	_lock.unlock()
	return plan


func busy_for(who: Object) -> bool:
	var id := who.get_instance_id()
	_lock.lock()
	var busy := _asked.has(id) or _answers.has(id)
	_lock.unlock()
	return busy


## Never mind the last question.
func drop(who: Object) -> void:
	var id := who.get_instance_id()
	_lock.lock()
	_asked.erase(id)
	_answers.erase(id)
	_lock.unlock()


func leave() -> void:
	_users -= 1
	if _users <= 0 and not _quit:
		_quit = true
		if _thread:
			_bell.post()
			_thread.wait_to_finish()


func _think(question: Array, start: Vector3) -> CanyonPilot.Plan:
	if _road.land is Megacity:
		(_road.land as Megacity).start = start
	return CanyonPilot.look_ahead(_road, question[0], question[1], question[2], question[3], question[4])


func _work() -> void:
	var ends := {} ## AI's id -> [last stop known ahead of it, how many more to work out]
	while true:
		_bell.wait()
		while not _quit:
			_lock.lock()
			var id := 0
			var question: Array
			if not _asked.is_empty():
				id = _asked.keys()[0]
				question = _asked[id]
				_asked.erase(id)
				_answers[id] = null
			_lock.unlock()
			if id:
				var plan := _think(question[0], question[1])
				_lock.lock()
				if _answers.has(id): # else it was dropped meanwhile
					_answers[id] = plan
				_lock.unlock()
				ends[id] = [_road.find(plan.middles[-1], plan.middles[-1] - plan.middles[-2]), AHEAD]
				continue
			# Nobody asks: look further ahead
			var more := false
			for user: int in ends:
				var end: Array = ends[user]
				while end[1] > 0 and end[0].next:
					end[0] = end[0].next
					end[1] -= 1
				if end[1] > 0:
					end[0] = _road.after(end[0])
					end[1] -= 1
					more = true
					break
			if not more:
				break
		if _quit:
			return
