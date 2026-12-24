class_name Landmarks
extends RefCounted
## Things that belong to one planet or were left there by people, made of Solids.
## The same rule as for RockFeatures: always leave a way through at least 90 m wide.

const KINDS: Array[String] = []


static func make(_kind: String, _site: Features.Site, _rng: RandomNumberGenerator) -> Array[Solid]:
	return []
