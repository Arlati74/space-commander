class_name Titan
extends RefCounted


static func build(a: Arena) -> void:
	Maps.face_off(a, Vector3(-900, 0, 0), Vector3(900, 0, 0))
	a.add_gates([Vector3(0, 0, 1050), Vector3(900, 0, 0), Vector3(0, 0, -900)])
	a.pieces.append(Piece.box(Vector3.ZERO, Basis.IDENTITY, Vector3(100, 100, 100)))
	a.scatter_rocks(5, 30)
