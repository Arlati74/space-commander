class_name AiRacer
extends RefCounted
## An AI for races in low flying. A Lookout, shared with the other AIs, picks its way on
## another thread, so that its thinking never holds up the picture.

const SKILLS := { ## speed as a share of cruise, and when it uses boost
	"cadet": {"pace": 0.5, "boost": false},
	"rookie": {"pace": 0.62, "boost": false},
	"pilot": {"pace": 0.85, "boost": false},
	"ace": {"pace": 1.0, "boost": true},
}
const EVERY := 9 ## ticks between plans
const STALE := 0.7 ## seconds after which a plan is not to be trusted at full speed

var skill: Dictionary
var at_once := false ## for tests that run faster than real time: think right here
var _lookout: Lookout
var _plan: CanyonPilot.Plan
var _wait := 0
var _age := 0 ## ticks since the plan was asked for
var _asked := 0 ## ticks since the next one was
var _round := -1
var _ship: ShipStats ## that has been made ready


func _init(skill_id: String, on: Surface) -> void:
	skill = SKILLS[skill_id]
	_lookout = Lookout.over(on)
	_wait = randi() % EVERY # not all in the same moment


func think(race: Race, who: int) -> ShipInput:
	var ship := race.fighters[who].flight
	var idle := ShipInput.new()
	_get_ready(race, who)
	if not race.fighters[who].is_alive():
		return idle
	_plan_ahead(race, ship)
	if _plan == null:
		return idle
	var input := CanyonPilot.steer(race.land, ship, _plan, skill.boost and _dares(race, who), true)
	input.limiter = minf(input.limiter, skill.pace)
	if _blind():
		input.limiter = minf(input.limiter, 0.45)
		input.boost = false
	return input


func _get_ready(race: Race, who: int) -> void:
	if _ship != race.fighters[who].stats:
		_ship = race.fighters[who].stats
		race.steady(who)
	if race.round_index != _round: # somewhere else entirely
		_round = race.round_index
		_forget()


## Is the last plan too old to trust at full speed?
func _blind() -> bool:
	return _age > STALE * 60.0


func _plan_ahead(race: Race, ship: FlightModel) -> void:
	_age += 1
	_asked += 1
	var news := _lookout.answer(self)
	if news:
		_plan = news
		_age = _asked
	_wait -= 1
	if _wait <= 0 and not _lookout.busy_for(self):
		_wait = EVERY
		_asked = 0
		var start: Vector3 = race.land.start if race.land is Megacity else Vector3.INF
		_lookout.ask(self, [ship.position + race.land.shift(), ship.velocity, ship.forward(), _plan, Solid.clock], start, at_once)
		if at_once:
			_plan = _lookout.answer(self)
			_age = 0


func _forget() -> void:
	_plan = null
	_wait = 0
	_lookout.drop(self)


## Boost pays, but it is how this pilot dies: in short bursts, and more often to catch up.
func _dares(race: Race, who: int) -> bool:
	var behind := race.behind(who) / race.gap
	if behind < -0.4:
		return false
	return fmod(race.clock + who * 2.3, 10.0) > (5.0 if behind > 0.3 else 7.8)


## Call this before letting go of it, as the other thread may still be at work.
func stop() -> void:
	_lookout.leave()
