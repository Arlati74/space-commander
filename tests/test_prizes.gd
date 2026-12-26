extends SceneTree
## Winning skins from the best AIs, and how locked ones are shown.
## godot --path . -s tests/test_prizes.gd -- PICTURE_FOLDER   (needs a display)

var main: Node
var out := ""
var failures := 0


func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


func save(id: String) -> void:
	await frames(20)
	root.get_texture().get_image().save_png(out.path_join(id + ".png"))


## Plays an offline duel that ends at once.
func duel(ship: String, skill: String, won: bool) -> void:
	main.settings.ship = ship
	main.settings.skill = skill
	main._play("skua", "relay", false)
	await frames(3)
	main.session.duel.score[0 if won else 1] = 3
	main.session.finished.emit(won)
	await frames(3)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	var settings: GameSettings = main.settings
	settings.path = "user://test_prizes.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.path))
	settings.fullscreen = false
	settings.launch_scene = false
	settings.username = "Tester"
	root.add_child(main)
	await frames(6)

	# Locked: to be looked at on the paint page only
	main.menu.open_hangar("title")
	settings.ship = "skua"
	settings.skins.skua = "plain"
	settings.step_skin("skua", 1)
	check(settings.skins.skua == "arctic", "other pages pass over locked skins: %s" % settings.skins.skua)
	settings.step_skin("skua", -1)
	check(settings.skins.skua == "plain", "backwards too: %s" % settings.skins.skua)
	main.menu._area = 0
	main.menu.show_paint()
	await frames(3)
	main.menu._find_key("decal gridrunner").grab_focus()
	await save("prize_locked_a")
	check(settings.trying == "gridrunner" and settings.skins.skua == "plain", "a locked skin is shown, not worn")
	check(main.stage._model._skin.id.begins_with("gridrunner"), "the ship on show wears it")
	check("Pilot" in main.menu._prize.text and "Skua" in main.menu._prize.text, "it says how to win it: %s" % main.menu._prize.text)
	check(settings.player().skin == "plain", "others would see the old one")
	root.gui_get_focus_owner().pressed.emit()
	check(settings.skins.skua == "plain", "pressing it does not put it on")
	main.menu._find_key("decal phoenix").grab_focus()
	await save("prize_locked_b")
	check(settings.trying == "phoenix" and "Ace" in main.menu._prize.text, "the ace has the next: %s" % main.menu._prize.text)
	main.menu._leave_hangar()
	await frames(10)
	check(settings.trying == "" and settings.skins.skua == "plain" and main.stage._model._skin.id.begins_with("plain"), "it stays behind on the page")
	main.menu.show_setup("duel")
	await save("prize_opponents")

	# Won by beating the right AI with the right ship
	await duel("skua", "ace", false)
	check(settings.won_skins.is_empty(), "nothing for losing")
	await duel("skua", "rookie", true)
	check(settings.won_skins.is_empty(), "nothing for beating a rookie")
	await duel("skua", "ace", true)
	check(settings.won_skins == ["phoenix"], "the ace gives up the phoenix: %s" % [settings.won_skins])
	await save("prize_won")
	await duel("skua", "ace", true)
	check(settings.won_skins == ["phoenix"], "only once")
	await duel("condor", "pilot", true)
	check(settings.won_skins == ["phoenix", "leviathan"], "each ship has its own: %s" % [settings.won_skins])
	var put_on: Array = main.menu.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Paint it on")
	check(put_on.size() == 1, "it can be put on at once")
	put_on[0].pressed.emit()
	await save("prize_worn")
	check(main.menu.page == "paint" and settings.skins.condor == "leviathan" and settings.trying == "", "which opens the paint page")
	check(Net.check_player(settings.player()).skin == "leviathan", "others see it")

	# Kept, and not to be had by changing the choice alone
	settings.skins.kestrel = "galaxy"
	settings.save_file()
	var again := GameSettings.new()
	again.path = settings.path
	again.load_file()
	check(again.won_skins == settings.won_skins and again.skins.condor == "leviathan", "won skins are saved: %s" % [again.won_skins])
	check(again.skins.kestrel == "arctic", "a locked one is not worn after loading")
	print("%d failed" % failures)
	quit(1 if failures else 0)
