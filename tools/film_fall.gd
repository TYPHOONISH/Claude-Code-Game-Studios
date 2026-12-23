## Photographs a fall step by step: alone (the dead feed), or for two (knocked down, gnawed at, helped up).
## xvfb-run godot --path . --fixed-fps 30 --resolution 1280x720 -s tools/film_fall.gd -- <folder> <alone|two> [hero or costume of the one who falls]
extends SceneTree
var g: Node3D
var t := -1.0
var n := 0
var dir := ""
var two := false
var who := "hunter"


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	dir = a[0]
	two = a[1] == "two"
	who = a[2] if a.size() > 2 else who
	g = load("res://src/main.gd").new()
	root.add_child(g)
	await process_frame
	g.loadout = ["pistol", "rifle", "katana"]
	if two:
		var c: Node = g.coop
		c.host = true
		c.state = c.READY
		c.mate = {"hero": who, "skin": "", "level": 9, "reached": 1}
		c.start()
		g.hero_x = 8.0
		c.mate.x = 12.0
		c.mate.tx = 12.0
	else:
		g._start_run()
		g.hero_x = 10.0
		if who != "hunter":
			g.gun.setup(who, float(g.tuning.hero.height))
	g.queue.clear()
	var kinds := ["walker", "runner", "gasman", "granny", "hooded", "screamer"]
	for i in range(kinds.size()):
		g._spawn(kinds[i])
		g.enemies.back().x = 14.6 + i * 0.9 if i % 2 == 0 else 5.4 - i * 0.8
	t = 0.0


func _process(dt: float) -> bool:
	if t < 0.0:
		return false
	t += dt
	var c: Node = g.coop
	g.phase = "staged"
	g.phase_t = 99.0
	if two:
		c.silence = 0.0
		g.hp = g.hp_max
		g.inv = 0.0
		c.mate.down = t > 0.6 and t < 6.9
		c.mate.hp = 0.0 if c.mate.down else 60.0
		c.mate.aim = t > 2.6 and t < 3.6
		if t > 3.6 and t < 4.4:                      # the friend clears the place and comes near
			for e in g.enemies:
				if e.hp > 0.0 and (e.feed or t > 4.2):
					g._damage(e, 999.0, "bullet", "rifle")
		g.ui._down["right"] = t > 4.0 and g.hero_x < 10.9
		c.mate.help = clampf((t - 5.0) / 1.9, 0.0, 1.0) if c.mate.down else 0.0
	elif t > 0.6 and g.fall_t <= 0.0 and g.mode == "play":
		g.hp = 0.0
	if t > n * (0.42 if two else 0.24) + 0.5:
		root.get_texture().get_image().save_jpg("%s/f%02d.jpg" % [dir, n], 0.9)
		n += 1
	return n >= 18 if two else n >= 14
