class_name Impact
extends RefCounted
## The asteroid of the Cretaceous. It never ends a run. Every few minutes it grows in the
## sky, passes over the ship and strikes far behind it. The blast then chases the ship for a while:
## outrunning it pays, being caught costs the combo and a few seconds of sight. After that the land is burnt
## until it turns green again. No nodes. Places are in whole-world metres.

enum Phase { CALM, COMING, CHASE, ASH, REGROWTH }

const SECONDS: Array[float] = [52.0, 24.0, 16.0, 32.0, 14.0]
const FIRST := 20.0 ## seconds of calm before the first one, so that everybody gets to see it
const AWAY := 7000.0 ## metres from the ship to where it strikes
const HEAD_START := 750.0 ## metres between ship and blast when the chase begins
const RACE_THERE := 1.4 ## seconds in which the blast comes that close
const PACE := 1.24 ## speed of the blast as a share of the ship's top speed without boost: only boosting gets away from it
const SWING := 0.25 ## radians a second by which it can follow a canyon that bends back
const DANGER := 380.0 ## metres to the blast that count as close
const SHELTER := 3.5 ## seconds in the dust in which hitting something only bumps the ship
const POINTS := 5000
const PASSING := 0.85 ## share of its fall after which it goes over the ship

var phase := Phase.CALM
var time := SECONDS[Phase.CALM] - FIRST ## in this phase
var ahead := Vector3.FORWARD ## level: where the ship is heading by and large. The asteroid comes from there
var centre := Vector3.ZERO ## where it struck last
var radius := 0.0 ## how far the blast has got from there
var gap := INF ## metres from the ship back to the blast, less than 0 inside
var caught := false ## or crashed: nothing to win any more in this chase
var shelter := 0.0 ## seconds left of being swallowed by dust
var burnt := 0.0 ## how scorched the land behind the blast is, 0 to 1
var gloom := 0.0 ## how dark the sky is, 0 to 1
var wall := 0.0 ## how much of the wall of dust still stands, 0 to 1


## One step of the ship flown here. Returns what happened: "coming", "strike", "caught", "outrun" or "clear".
func step(place: Vector3, velocity: Vector3, cruise: float, alive: bool, dt: float) -> PackedStringArray:
	var out := PackedStringArray()
	time += dt
	shelter = maxf(shelter - dt, 0.0)
	var level := Vector3(velocity.x, 0, velocity.z)
	if alive and level.length() > 40.0:
		ahead = ahead.slerp(level.normalized(), 1.0 - exp(-dt * (1.5 if phase == Phase.CALM else 0.35))).normalized() if ahead.dot(level) > -0.99 * level.length() else level.normalized()
	if time >= SECONDS[phase]:
		if phase == Phase.CHASE and not caught and alive:
			out.append("outrun")
		time = 0.0
		phase = ((phase + 1) % 5) as Phase
		if phase == Phase.COMING:
			out.append("coming")
		elif phase == Phase.CHASE:
			out.append("strike")
			centre = place - ahead * AWAY
			radius = 0.0
			caught = not alive
			burnt = 1.0
			wall = 1.0
		elif phase == Phase.CALM:
			out.append("clear")
			radius = 0.0
			burnt = 0.0
	if phase == Phase.CHASE:
		if time < RACE_THERE:
			radius = (Vector2(place.x - centre.x, place.z - centre.z).length() - HEAD_START) * time / RACE_THERE
		else:
			_roll_on(place, velocity, cruise * PACE, dt)
	elif phase == Phase.ASH:
		radius += (cruise + time * 500.0) * dt # what is left of it rolls on
		wall = maxf(1.0 - time / 2.5, 0.0)
	else:
		wall = 0.0
	if phase == Phase.REGROWTH:
		burnt = 1.0 - time / SECONDS[phase]
	gap = Vector2(place.x - centre.x, place.z - centre.z).length() - radius if phase in [Phase.CHASE, Phase.ASH] else INF
	if not alive:
		caught = true
	elif phase == Phase.CHASE and gap < 0.0 and not caught:
		caught = true
		shelter = SHELTER
		out.append("caught")
	var dark := 0.0
	match phase:
		Phase.CHASE: dark = 0.55
		Phase.ASH: dark = 1.0
		Phase.REGROWTH: dark = 1.0 - time / SECONDS[phase]
	gloom = move_toward(gloom, dark, dt * 0.35)
	return out


## What counts is how fast the ship flies, not where its canyon happens to bend: where the
## way leads round, the blast is held back as much as the bend costs. Turning back into it doesn't help.
func _roll_on(place: Vector3, velocity: Vector3, pace: float, dt: float) -> void:
	var away := Vector3(place.x - centre.x, 0, place.z - centre.z)
	var out := away.length()
	away /= maxf(out, 1.0)
	var straight := velocity.dot(away)
	var speed := velocity.length()
	var before := out - straight * dt - radius
	var lead := before + ((speed if straight > -0.5 * speed else straight) - pace) * dt
	var reached := out - lead
	var level := Vector3(velocity.x, 0, velocity.z)
	if speed > 40.0 and absf(straight) < 0.98 * level.length(): # and it swings round behind the ship, slowly
		var turn := clampf(away.signed_angle_to(level, Vector3.UP), -SWING * dt, SWING * dt)
		away = away.rotated(Vector3.UP, turn)
		centre = Vector3(place.x, 0, place.z) - away * out
	if reached < radius: # it never draws back: it comes from farther off instead
		centre -= away * (radius - reached)
	else:
		radius = reached


## Seconds until it strikes, or -1.
func countdown() -> float:
	return SECONDS[phase] - time if phase == Phase.COMING else -1.0


## Where it stands in the sky while it is coming. Longest ahead, then over the ship in a few seconds.
func way() -> Vector3:
	var t := time / SECONDS[Phase.COMING]
	var over := deg_to_rad(lerpf(24.0, 29.0, minf(t / PASSING, 1.0)) + 150.0 * pow(maxf(t - PASSING, 0.0) / (1.0 - PASSING), 1.7))
	return ahead * cos(over) + Vector3.UP * sin(over)


## How large it looks: the angle from its middle to its edge, in radians.
func size() -> float:
	var t := time / SECONDS[Phase.COMING]
	var near := clampf((t - PASSING) / (1.0 - PASSING), 0.0, 1.0)
	return deg_to_rad(lerpf(0.8, 6.5, pow(minf(t / PASSING, 1.0), 2.2)) + 9.0 * sin(near * PI * 0.8))


## Hitting something now only bumps the ship: in the dust nobody can see, and a chase must never end a run.
func forgives() -> bool:
	return shelter > 0.0 or phase == Phase.CHASE and not caught


## The ship ran into something. In a chase that means the blast gets it.
func crashed(place: Vector3) -> void:
	if phase == Phase.CHASE and not caught:
		radius = maxf(radius, Vector2(place.x - centre.x, place.z - centre.z).length() + 30.0)
		time = maxf(time, RACE_THERE)


func chasing() -> bool:
	return phase == Phase.CHASE and time > RACE_THERE and not caught
