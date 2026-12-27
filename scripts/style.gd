class_name Style
extends RefCounted
## The two looks of the game: clean low poly, or realistic with textures. Materials
## made here change along when the player switches. The textures are only loaded
## once the realistic look is asked for.

static var realistic := false
static var _known: Array[Array] = [] ## weak reference to a material, kind


## Paint on ships, stations and the turntable. `tile` is metres per texture.
static func hull(rim: float, tint := Color.WHITE, tile := 6.0, glow := 1.6) -> ShaderMaterial:
	return _make("hull", {"rim": rim, "tint": tint, "tile": tile, "glow": glow})


## Brass of the living keys, for a MultiMesh of them: each wriggles in its own time.
static func key(rim: float, tile := 6.0) -> ShaderMaterial:
	return _make("key", {"rim": rim, "tile": tile, "glow": 1.6})


static func rock(rim: float, tint := Color.WHITE) -> ShaderMaterial:
	return _make("rock", {"rim": rim, "tint": tint, "glow": 1.6})


static func use(value: bool) -> void:
	realistic = value
	var left: Array[Array] = []
	for pair in _known:
		var material: ShaderMaterial = pair[0].get_ref()
		if material:
			_dress(material, pair[1])
			left.append(pair)
	_known = left


static func texture(id: String) -> Texture2D:
	return load("res://art/surfaces/%s.png" % id)


static func _make(kind: String, values: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	_dress(material, kind)
	for key: String in values:
		material.set_shader_parameter(key, values[key])
	if _known.size() > 400:
		_known = _known.filter(func(pair: Array) -> bool: return pair[0].get_ref() != null)
	_known.append([weakref(material), kind])
	return material


static func _dress(material: ShaderMaterial, kind: String) -> void:
	if realistic:
		material.shader = load("res://shaders/real_%s.gdshader" % kind)
		material.set_shader_parameter("surface", texture("hull" if kind == "key" else kind))
	else:
		material.set_shader_parameter("surface", null)
		material.shader = load("res://shaders/key.gdshader") if kind == "key" else preload("res://shaders/hull.gdshader")
