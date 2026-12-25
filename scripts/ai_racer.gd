class_name AiRacer
extends RefCounted
## An AI for races in low flying. It picks its way with CanyonPilot on another thread, on
## a land of its own, so that its thinking never holds up the picture.

const SKILLS := { ## speed as a share of cruise, and when it uses boost
	"cadet": {"pace": 0.5, "boost": false},
	"rookie": {"pace": 0.62, "boost": false},
	"pilot": {"pace": 0.85, "boost": false},
	"ace": {"pace": 1.0, "boost": true},
}
const EVERY := 6 ## ticks between plans

var skill: Dictionary
var at_once := false ## for tests that run faster than real time: think right here
var _land: Surface ## the same land again, for the other thread alone
var _plan: CanyonPilot.Plan
var _next: CanyonPilot.Plan
var _task := -1
var _wait := 0
var _round := -1


func _init(skill_id: String, on: Surface) -> void:
	skill = SKILLS[skill_id]
	_land = Surface.make(on.dice, on.planet)
	_land.set_detailed(on.detailed)


func think(race: Race, who: int) -> ShipInput:
	var ship := race.fighters[who].flight
	var idle := ShipInput.new()
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_finish()
		_plan = _next
	if race.round_index != _round: # somewhere else entirely
		_finish()
		_round = race.round_index
		_plan = null
	if not race.fighters[who].is_alive():
		return idle
	_wait -= 1
	if _task < 0 and _wait <= 0:
		_wait = EVERY
		_land.origin = race.land.origin
		if _land is Megacity:
			_land.start = race.land.start
		_task = WorkerThreadPool.add_task(_look.bind(ship.position, ship.velocity, ship.forward(), _plan, Solid.clock))
		if at_once:
			_finish()
			_plan = _next
	if _plan == null:
		return idle
	var input := CanyonPilot.steer(race.land, ship, _plan, skill.boost and _dares(race, who))
	input.limiter = skill.pace
	return input


## Boost pays, but it is how this pilot dies: in short bursts, and more often to catch up.
func _dares(race: Race, who: int) -> bool:
	var behind := race.behind(who) / race.gap
	if behind < -0.4:
		return false
	return fmod(race.clock + who * 2.3, 10.0) > (5.0 if behind > 0.3 else 7.8)


func _look(position: Vector3, velocity: Vector3, forward: Vector3, before: CanyonPilot.Plan, clock: float) -> void:
	_next = CanyonPilot.look_ahead(_land, position, velocity, forward, before, clock)


func _finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1


## Call this before letting go of it, as the other thread may still be at work.
func stop() -> void:
	_finish()
