extends SceneTree
## Pictures of the planned menus. godot --path . -s tools/make_menu_drafts.gd -- FOLDER [real] [bare] PAGE ...

const TURN := -38.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	Style.use("real" in args)
	root.msaa_3d = Viewport.MSAA_4X
	var camera := Camera3D.new()
	camera.near = 0.2
	camera.far = 12000
	root.add_child(camera)
	var turned := Node3D.new()
	turned.rotation.y = deg_to_rad(TURN)
	root.add_child(turned)
	var sky := SpaceView.new(Arena.new("relay"))
	turned.add_child(sky)
	sky.show_arena(false)
	sky.show_gates(false)
	for c in sky.get_children():
		if c is WorldEnvironment: c.environment = null
		if c is DirectionalLight3D: c.light_cull_mask = 512; c.shadow_enabled = false; c.light_energy = 1.6
	for c in sky._far.get_children():
		c.layers = 512
		if c.material_override is StandardMaterial3D: c.material_override.disable_fog = true
	sky._far.get_child(-1).visible = false # the ring
	for page: String in args.slice(1):
		if page in ["real", "bare"]: continue
		var place := Hangar.new()
		root.add_child(place)
		var we := WorldEnvironment.new()
		we.environment = place.environment
		place.add_child(we)
		var ui := MockPages.new()
		if page.begins_with("hangar"):
			ui._thumbs = await _thumbs(page)
		ui.build(page, place, camera, "bare" in args)
		root.add_child(ui)
		sky.follow(camera.position.rotated(Vector3.UP, deg_to_rad(-TURN)), Vector3.ZERO)
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [args[0], page])
		print(page, " ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " tris ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " calls")
		ui.free()
		place.free()
	quit()


## Small pictures of ships, for the cards.
func _thumbs(page: String) -> Dictionary:
	var out := {}
	var wanted := []
	if page == "hangar_ship":
		for id in ShipStats.IDS:
			wanted.append(["ship " + id, id, Skins.BY_SHIP[id][0], Vector3(-0.8, 0.42, -1.0), 2.75])
	else:
		for skin: Dictionary in Skins.all("skua"):
			wanted.append(["decal " + skin.id, "skua", skin, Vector3(-0.62, 0.95, -0.75), 2.7])
	for w: Array in wanted:
		var view := SubViewport.new()
		view.size = Vector2i(672, 420)
		view.own_world_3d = true
		view.transparent_bg = true
		view.msaa_3d = Viewport.MSAA_4X
		var world := WorldEnvironment.new()
		world.environment = Environment.new()
		world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		world.environment.ambient_light_color = Color(0.7, 0.8, 1.0)
		world.environment.ambient_light_energy = 0.9
		view.add_child(world)
		root.add_child(view)
		var light := DirectionalLight3D.new()
		view.add_child(light)
		light.look_at_from_position(Vector3(-0.6, 1.2, -0.5), Vector3.ZERO)
		light.light_energy = 2.0
		var stats := ShipStats.by_id(w[1])
		view.add_child(ShipModel.new(stats, ["pulse"] as Array[String], w[2]))
		var eye := Camera3D.new()
		eye.fov = 34
		view.add_child(eye)
		eye.look_at_from_position(w[3].normalized() * stats.collision_radius * w[4], Vector3(0, 0, -0.8))
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await process_frame
		await RenderingServer.frame_post_draw
		var picture := view.get_texture().get_image()
		picture.generate_mipmaps()
		out[w[0]] = ImageTexture.create_from_image(picture)
		view.free()
	return out
