class_name Missions
extends RefCounted
## Every mission. Each has the same id as the map in space where it is flown.

const IDS: Array[String] = ["carrier", "leviathan", "jupiter"]
const LATEST := "jupiter"
const ALL := { ## `goal` is for the menu, `foe` who waits there, `steps` how it goes, with a warning at the end
	"carrier": {"goal": "BRING DOWN THE ALIEN CARRIER", "foe": "THE CARRIER",
		"steps": ["ITS BUBBLE STOPS EVERY SHOT. FLY INSIDE.", "DESTROY THE 6 GLOWING GENERATORS.", "THEN TEAR THE HULL APART.", "ONE RAILGUN HIT KILLS. DODGE, OR HIDE BEHIND WRECKS."]},
	"leviathan": {"goal": "KILL A BEAST AS LONG AS A CITY", "foe": "THE LEVIATHAN",
		"steps": ["BURST THE 8 GLOWING SORES ALONG ITS BODY.", "WHEN ITS JAWS DROP, FLY INTO ITS MOUTH.", "SHOOT ITS HEART FROM INSIDE.", "IT SWALLOWS SHIPS WHOLE. GET OUT OF ITS WAY."]},
	"jupiter": {"goal": "FIND OUT WHAT HAPPENED TO THE PERSEPHONE", "foe": "JUPITER 2011",
		"steps": ["BREAK THE SWARMS THAT COME OUT OF THE WRECK.", "LET THE KEY RAM A ROCK, THEN SHOOT ITS FACE.", "SHOOT THE GIANT KEY'S TEETH BEFORE IT TURNS THE LOCK.", "IN THE END ONE OF YOU HAS TO GET OUT, AND WON'T COME BACK."]},
}


static func title(id: String) -> String:
	return ALL[id].foe if ALL.has(id) else "THE CARRIER"


## The numbers of each difficulty.
static func levels(id: String) -> Dictionary:
	return Hunt.LEVELS_OF if id == "leviathan" else Breach.LEVELS_OF if id == "jupiter" else Siege.LEVELS_OF


static func make(id: String, world: Arena, everyone: Array[Fighter], players: Array[int], level: String, seed_value: int) -> Mission:
	if id == "leviathan":
		return Hunt.new(world, everyone, players, level, seed_value)
	if id == "jupiter":
		return Breach.new(world, everyone, players, level, seed_value)
	return Siege.new(world, everyone, players, level, seed_value)
