extends SceneTree
## Takes the pictures shown in the map menu. Needs a display.
## godot --path . --resolution 1100x590 -s tools/make_map_pictures.gd [-- real] [MAP ...]
## Naming maps leaves the pictures of the others as they are.

const VIEWS := { ## camera place and what it looks at
	"relay": [Vector3(330, 190, 260), Vector3(-30, 20, -330)],
	"wreck": [Vector3(-620, 260, 330), Vector3(70, -30, -120)],
	"yard": [Vector3(-560, 330, 760), Vector3(20, -20, -150)],
	"moon": [Vector3(-260, 420, 900), Vector3(0, 0, -330)],
	"dome": [Vector3(130, 330, 1060), Vector3(-10, 110, 0)],
	"titan": [Vector3(-520, 215, 560), Vector3(20, 50, 90)],
	"clockwork": [Vector3(980, 800, 1880), Vector3(-30, 10, 0)],
	"horizon": [Vector3(60, 150, 760), Vector3(0, 0, 0)],
	"drift": [Vector3(300, 330, 1500), Vector3(-60, -60, 0)],
	"carrier": [Vector3(-420, 250, -1730), Vector3(-10, 0, -940)],
	"jupiter": [Vector3(-480, 210, 640), Vector3(40, -10, -260)],
	"leviathan": [Vector3(590, 130, -1500), Vector3(245, 55, -1235)],
}


var style := ""


func _initialize() -> void:
	if "real" in OS.get_cmdline_user_args():
		Style.use(true)
		style = "real_"
	_run.call_deferred()


func _run() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	var world := World.new()
	root.add_child(world)
	var camera := Camera3D.new()
	camera.far = 12000.0
	camera.fov = 58.0
	root.add_child(camera)
	var strips: Array[Image] = []
	var wanted := (Maps.IDS + Missions.IDS).filter(func(id: String) -> bool: return id in OS.get_cmdline_user_args())
	for id: String in Maps.IDS + Missions.IDS:
		if wanted and not id in wanted:
			if not id in Missions.IDS:
				strips.append(Image.load_from_file("res://art/maps/%s%s.png" % [style, id]))
			continue
		world.use(id)
		world.view.show_gates(false)
		camera.look_at_from_position(VIEWS[id][0], VIEWS[id][1])
		world.view.follow(camera.position, Vector3.ZERO)
		if world.arena.leviathan:
			world.arena.leviathan.jaws.set_to(0.45)
			world.arena.leviathan.forget()
		if world.arena.vault: # the giant key in front of its lock
			var leg := Course.Leg.new()
			leg.p0 = Vector3(330, 0, -420)
			leg.p1 = leg.p0
			leg.t1 = 999.0
			leg.q0 = Basis.looking_at(Vector3(0.95, 0.05, -0.25)).get_rotation_quaternion()
			leg.q1 = leg.q0
			world.arena.vault.giant.fly(leg)
		world.view.show_time(0.5 if id == "leviathan" else 40.0)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var picture := root.get_texture().get_image()
		picture.resize(550, 295, Image.INTERPOLATE_LANCZOS)
		picture.convert(Image.FORMAT_RGB8)
		picture.save_png("res://art/maps/%s%s.png" % [style, id])
		if not id in Missions.IDS:
			strips.append(picture)
	# Random: a slice of each
	var mixed := Image.create_empty(550, 295, false, Image.FORMAT_RGB8)
	var wide := 550.0 / strips.size()
	for y in 295:
		for x in 550:
			var n := clampi(int((x + (y - 147) * 0.3) / wide), 0, strips.size() - 1)
			mixed.set_pixel(x, y, strips[n].get_pixel(clampi(int(x - (n + 0.5) * wide) + 275, 0, 549), y))
	mixed.save_png("res://art/maps/%srandom.png" % style)
	quit()
