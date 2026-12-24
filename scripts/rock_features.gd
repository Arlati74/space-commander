class_name RockFeatures
extends RefCounted
## Obstacles of the planet's own stone, made of Solids. Everything must leave a way
## through that is at least 90 m wide or high for a ship coming down the canyon.

const KINDS: Array[String] = ["arch"]


static func make(kind: String, site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	match kind:
		"arch":
			return _arch(site, rng)
	return []


## A stone arch from one side of the canyon floor to the other. Fly under or over it.
static func _arch(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var half := site.room * rng.randf_range(0.75, 1.0)
	var tall := rng.randf_range(115, 165)
	var skew := rng.randf_range(-40, 40)
	var thick := rng.randf_range(13, 20)
	var last := Vector3.ZERO
	for i in 11:
		var t := i / 5.0 - 1.0
		var p := site.across * t * half + site.along * skew * t
		p.y = lerpf(site.ground(p) - 12.0, tall, 1.0 - pow(absf(t), 2.6))
		if i > 0:
			out.append(Solid.bar(last, p, thick * lerpf(0.8, 1.5, absf(t - 0.2)), thick * lerpf(0.8, 1.5, absf(t))))
		last = p
	return out
