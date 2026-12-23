## Plays the first minutes of a new player in the copy, the whole first mission included, so that the build sees which files
## they need (tools/pack_crazygames.py reads them from the output of --verbose). Run with `--time-scale 6 ... -- --first`.
extends SceneTree

const ARMS := ["pistol", "rifle", "shotgun", "katana"]
var g: Node3D
var n := 0
var won := 0                      # the frame the mission ended at


func _initialize() -> void:
	g = load("res://src/main.gd").new()
	root.add_child(g)


func _process(_dt: float) -> bool:
	n += 1
	match n:
		20: g.play_scene("metro_platform", func() -> void: pass)
		30: g.mode = "settings"
		40: g.mode = "howto"
		50:
			g.tutorial_done = true
			g.loadout = ARMS.duplicate()
			g._start_run()
		80: g.mode = "pause"
		90: g.mode = "play"
		100: g._explode(g.hero_x + 3.0)
		130: g.go_down()
		140: g.portal.offers = true
		150: g.mode = "again"
		160: g.portal.rise()
	if n > 170 and won == 0:
		g.hp = g.hp_max
		if n % 40 == 0:
			g.use_slot((n / 40) % ARMS.size())
		if n % 400 == 0:
			g.go_wild()
		if n % 90 == 0:
			for e in g.enemies.duplicate():
				g._damage(e, 60.0, "bullet", "pistol")
		if g.mode == "win":
			won = n
			print("FIRST MISSION WON")
	if won > 0 and n == won + 40:
		g.mode = "play"
		g._finish(false)
	return won > 0 and n > won + 80
