class_name CockpitScreens
extends Node
## The five screens in the cockpit that carry the instruments: two hanging from the
## canopy and three on the dashboard. They share one picture, drawn by ScreenPages.
## Like the canopy's side bars they are laid out for the player's field of view and
## screen shape, so that they stay readable and never cover the middle.

## Each page's place in the shared picture.
const PAGES := {
	"ship": Rect2(0, 0, 420, 256), "goal": Rect2(424, 0, 420, 256),
	"speed": Rect2(0, 260, 300, 224), "radar": Rect2(304, 260, 400, 224), "power": Rect2(708, 260, 300, 224),
}
const SHEET := Vector2(1008, 484)
const HANG_TALL := 0.162 ## of the height of the view
const DASH_TALL := 0.168
const HANG_AHEAD := 0.62 ## metres from the eye
const BEZEL := 0.09 ## of a screen's height

var hanging := Node3D.new() ## swings with the canopy
var dashboard := Node3D.new()
var _view := SubViewport.new()
var _pages := {}
var _screens := {}
var _arms: Array[MeshInstance3D] = []
var _posts: Array[MeshInstance3D] = []
var _stats: ShipStats
var _fit := Vector2.ZERO


func _init(session: Session, stats: ShipStats, material: Material, accent: Color) -> void:
	_stats = stats
	_view.size_2d_override = Vector2i(SHEET)
	_view.size_2d_override_stretch = true
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	for kind: String in PAGES:
		var place: Rect2 = PAGES[kind]
		var page := ScreenPage.new(session, kind, place)
		_view.add_child(page)
		_pages[kind] = page
		var screen := Node3D.new()
		var glass := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(place.size.x / place.size.y, 1.0)
		glass.mesh = quad
		var look := ShaderMaterial.new()
		look.shader = preload("res://shaders/screen.gdshader")
		look.set_shader_parameter("picture", _view.get_texture())
		look.set_shader_parameter("region", Vector4(place.position.x / SHEET.x, place.position.y / SHEET.y, place.size.x / SHEET.x, place.size.y / SHEET.y))
		glass.material_override = look
		screen.add_child(glass)
		var housing := MeshInstance3D.new()
		housing.mesh = _build_housing(place.size.x / place.size.y, accent, kind in ["ship", "goal"])
		housing.material_override = material
		screen.add_child(housing)
		(hanging if kind in ["ship", "goal"] else dashboard).add_child(screen)
		_screens[kind] = screen
	for n in 4:
		var arm := MeshInstance3D.new()
		arm.mesh = _build_arm()
		arm.material_override = material
		hanging.add_child(arm)
		_arms.append(arm)
	for n in 3:
		var post := MeshInstance3D.new()
		post.mesh = _build_arm()
		post.material_override = material
		dashboard.add_child(post)
		_posts.append(post)


## `power` goes from 0 to 1 as the cockpit wakes up.
func show_pages(seen: bool, power := 1.0) -> void:
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if seen else SubViewport.UPDATE_DISABLED
	if not seen:
		return
	var late := 0.0
	for kind: String in PAGES:
		_pages[kind].power = clampf(remap(power, late, late + 0.35, 0.0, 1.0), 0.0, 1.0)
		_pages[kind].queue_redraw()
		late += 0.15


## Lays everything out from the pilot's eye for a view this many degrees high, this
## wide for its height, and this many pixels high.
func fit(lens: float, shape: float, pixels: float) -> void:
	var sharp := maxf(pixels * HANG_TALL / PAGES.ship.size.y, 0.5)
	var wanted := Vector2i((SHEET * minf(sharp, 2.0)).round())
	if absi(_view.size.x - wanted.x) > 8:
		_view.size = wanted
	if _fit.is_equal_approx(Vector2(lens, shape)):
		return
	_fit = Vector2(lens, shape)
	var up := tan(deg_to_rad(lens * 0.5)) # slopes: metres across for each metre ahead
	var across := up * shape
	# Hanging: under the top edge, inside the canopy's side bars
	var tall := HANG_TALL * 2.0 * up
	var wide: float = tall * PAGES.ship.size.x / PAGES.ship.size.y
	var y := up * (1.0 - 2.0 * 0.062) - tall * 0.5
	var foot := ShipModel.frame_foot(_stats)
	foot /= -foot.z
	var bar := lerpf(foot.x, across, clampf(inverse_lerp(foot.y, up, y - tall * 0.5), 0.0, 1.0))
	var x := minf(bar - 0.06 * up, across * 0.80) - wide * (0.5 + BEZEL)
	for side: float in [-1.0, 1.0]:
		var screen: Node3D = _screens["ship" if side < 0.0 else "goal"]
		_put(screen, Vector3(side * x, y, -1.0) * HANG_AHEAD, tall * HANG_AHEAD, Vector3(0.07, -side * 0.11, 0))
		for n in 2:
			var arm := _arms[(0 if side < 0.0 else 2) + n]
			var from := screen.transform * Vector3((n - 0.5) * 0.9, 0.5 + BEZEL * 0.5, -0.09)
			_lay(arm, from, from + Vector3(0, 0.35 * up, 0.05 * up), 0.055 * tall * HANG_AHEAD)
	# Dashboard: under its hood, the outer two turned to the pilot
	const HOOD := 0.957 # metres from the eye to the front of the hood
	var rim := (_stats.eye.y - (ShipModel.decking(_stats.id, _stats.eye.z - 1.22) + 0.15)) / HOOD
	tall = minf(DASH_TALL * 2.0 * up, up - rim * 0.93)
	var top := minf(rim, up - tall * 1.24)
	wide = tall * PAGES.radar.size.x / PAGES.radar.size.y
	var outer: float = tall * PAGES.speed.size.x / PAGES.speed.size.y
	const AHEAD := 0.75
	_put(_screens.radar, Vector3(0, -top - tall * 0.5, -1.0) * AHEAD, tall * AHEAD, Vector3(-0.12, 0, 0))
	# The outer two come closer until they clear the cockpit's sides and consoles
	var sides := _stats.eye.y - ShipModel.decking(_stats.id, _stats.eye.z - 0.5) - 0.07
	var consoles := _stats.eye.y - ShipModel.seat_head(_stats).y + PilotFigure.HEAD - 0.19
	var near := minf(minf(sides, consoles) / (top + tall * (1.05 + BEZEL)), AHEAD * 0.94)
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * (wide * 0.5 + outer * 0.5 + tall * BEZEL * 2.6), -top - tall * 0.53, -1.0) * near
		_put(_screens["speed" if side < 0.0 else "power"], at, tall * near, Vector3(-0.10, -side * 0.16, 0))
	for n in 3:
		var from: Vector3 = _screens[["speed", "radar", "power"][n]].transform * Vector3(0, -0.3, -0.34)
		_lay(_posts[n], from, from + (Vector3(0, -0.14, -0.30) if n == 1 else Vector3(0, -0.35, 0)), 0.035)


## The mounts give a little, so that the screens stay with the pilot's head as it
## is thrown about.
func sway(by: Vector3) -> void:
	hanging.position = by * 0.9 - Vector3(0, 0, ShipModel.FRAME_HINGE)
	dashboard.position = _stats.eye + by * 0.9


## `size` is the height of the glass. Turned by `lean` from facing straight back.
static func _put(screen: Node3D, at: Vector3, tall: float, lean: Vector3) -> void:
	screen.transform = Transform3D(Basis.from_euler(lean).scaled(Vector3.ONE * tall), at)


static func _lay(arm: Node3D, from: Vector3, to: Vector3, thick: float) -> void:
	var along := to - from
	var flat := Vector3.BACK.slide(along.normalized()).normalized()
	arm.transform = Transform3D(Basis(along.cross(flat).normalized() * thick, along, flat * thick), from)


## A frame round glass that is 1 high, tapering to a smaller back.
static func _build_housing(wide: float, accent: Color, hung: bool) -> ArrayMesh:
	var k := MeshKit.new()
	var out := BEZEL
	var ring := func(z: float, grow: float) -> PackedVector3Array: return MeshKit.ring(z, 0, 0, wide + grow * 2.0, 1.0 + grow * 2.0, 0.05)
	k.loft([ring.call(-0.02, out), ring.call(-0.13, out)], ShipModel.DARK.lerp(ShipModel.SHADE, 0.25), false, false)
	k.loft([ring.call(-0.13, out), ring.call(-0.30, -0.12)], ShipModel.DARK, false, true)
	# The front face, as four strips round the glass
	var face := ShipModel.SHADE.lerp(ShipModel.DARK, 0.45)
	var w := wide * 0.5
	for side: float in [-1.0, 1.0]:
		k.box(Transform3D(Basis.IDENTITY, Vector3(side * (w + out * 0.5), 0, 0)), Vector3(out, 1.0 + out * 1.4, 0.045), face)
		k.box(Transform3D(Basis.IDENTITY, Vector3(0, side * (0.5 + out * 0.5), 0)), Vector3(wide + out * 1.4, out, 0.045), face)
	var line := -1.0 if hung else 1.0
	k.box(Transform3D(Basis.IDENTITY, Vector3(0, line * (0.5 + out * 0.55), 0.026)), Vector3(wide * 0.5, out * 0.28, 0.01), accent, true)
	return k.commit()


## Straight up from the origin, 1 long and 1 thick.
static func _build_arm() -> ArrayMesh:
	var k := MeshKit.new()
	k.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)), Vector3.ONE, ShipModel.SHADE)
	return k.commit()
