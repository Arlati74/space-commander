class_name Features
extends RefCounted
## Which obstacle stands where in low flying. Each planet lists its kinds with a weight
## in Planets (`canyon` for the canyons, `open` for the plains between them); the
## makers are in RockFeatures, Landmarks, CretaceousWorks, MineWorks and NorthPoleWorks. Runs on other threads: no nodes here.

## A place for something to stand.
class Site:
	var land: Surface
	var at: Vector3 ## on the ground, whole-world metres; in a canyon on its middle line
	var along: Vector3 ## level, the way the canyon runs
	var across: Vector3 ## level, from wall to wall
	var room: float ## half the width of the flat canyon floor; 0 on the plains
	var wall: float ## width of the slope beside it

	## Height of the ground beside the site, relative to its foot.
	func ground(offset: Vector3) -> float:
		return land.height(at.x + offset.x, at.z + offset.z) - at.y

	## The offset of a place on the ground: metres across, then along the canyon.
	func spot(aside: float, forward := 0.0, up := 0.0) -> Vector3:
		var flat := across * aside + along * forward
		return Vector3(flat.x, ground(flat) + up, flat.z)


## What belongs to a chunk of canyon or plain, or nothing.
static func build(site: Site, kinds: Dictionary, rng: RandomNumberGenerator) -> Surface.Obstacle:
	var total := 0.0
	for weight: float in kinds.values():
		total += weight
	var pick := rng.randf() * total
	for kind: String in kinds:
		pick -= kinds[kind]
		if pick <= 0.0:
			var parts: Array[Solid] = Landmarks.make(kind, site, rng) if kind in Landmarks.KINDS else CretaceousWorks.make(kind, site, rng) if kind in CretaceousWorks.KINDS else MineWorks.make(kind, site, rng) if kind in MineWorks.KINDS else NorthPoleWorks.make(kind, site, rng) if kind in NorthPoleWorks.KINDS else RockFeatures.make(kind, site, rng)
			return finish(kind, site.at, parts) if parts else null
	return null


static func finish(kind: String, at: Vector3, parts: Array[Solid]) -> Surface.Obstacle:
	var o := Surface.Obstacle.new()
	o.kind = kind
	o.at = at
	o.parts = parts
	for part in parts:
		o.reach = maxf(o.reach, part.reach())
		if part.motion and part.motion.alarm:
			o.alarm = part.motion.alarm
	return o
