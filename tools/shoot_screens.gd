## Photographs every screen and every location of the real game, at 1280x720 or a wide phone size:
## xvfb-run godot --path . --resolution 1560x720 -s tools/shoot_screens.gd -- <output folder>
extends SceneTree
const SCREENS := ["title", "missions", "loadout", "armory0", "armory1", "bg0", "bg1", "bg4", "bg6", "bg8", "bg0r", "bg1r", "bg4r", "bg6r", "bg8r", "perk", "win", "over", "howto"]
var g: Node3D
var i := -1
var t := 9.0
var dir := ""

func _initialize() -> void:
	dir = OS.get_cmdline_user_args()[0]
	g = load("res://src/main.gd").new()
	root.add_child(g)

func _process(dt: float) -> bool:
	t += dt
	if t < 1.6:
		return false
	if i >= 0:
		root.get_texture().get_image().save_jpg("%s/%s.jpg" % [dir, SCREENS[i]], 0.9)
	i += 1
	t = 0.0
	if i >= SCREENS.size():
		return true
	var s: String = SCREENS[i]
	g.total_coins = 640
	g.total_gems = 25
	g.stars_best = {"metro_platform": 3, "metro_train": 2}
	g.rogue = false
	if s.begins_with("bg"):
		g._set_mission(int(s.substr(2, 1)))
		g._start_run()
		g.hero_x = 21.5 if s.ends_with("r") else 6.0
	elif s.begins_with("armory"):
		g.armory_tab = int(s.substr(6))
		g.mode = "armory"
	else:
		g.mode = s
		if s == "perk":
			g.perk_choices = ["dmg", "speed", "heal"]
		if s == "win" or s == "over":
			g.result = {"win": s == "win", "stars": 2, "gain": 84, "gems": 2, "xp": 120, "level_up": 1, "hp_ok": true, "combo_ok": false}
	return false
