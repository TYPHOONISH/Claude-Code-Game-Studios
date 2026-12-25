## Every monster of the locations on its own ground, next to a walker for the size: they walk, wind up and strike.
## xvfb-run godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --resolution 1560x720
##   -s tools/shoot_foes.gd -- <folder> <location>:<kind>,<kind>...
extends SceneTree


func _initialize() -> void:
	var g: Node3D = load("res://src/main.gd").new()
	root.add_child(g)
	await process_frame
	g.set_process(false)
	g.admin = true
	var a := OS.get_cmdline_user_args()
	for word in a.slice(1):
		var home: String = word.get_slice(":", 0)
		var kinds := Array(word.get_slice(":", 1).split(","))
		var stage := 0
		for i in range(g.tuning.missions.size()):
			if String(g.tuning.missions[i].id).begins_with(home + "_"):
				stage = i
				break
		g.mode = "loadout"
		g._set_mission(stage)
		g._start_run()
		g.ui.visible = false
		for e in g.enemies:
			e.node.queue_free()
		g.enemies.clear()
		g.hero_x = 8.0
		var line: Array = ["walker"] + kinds
		for q in range(line.size()):
			var kind: String = String(line[q]).get_slice("/", 0)          # kind/body shows a boss at his full height
			var body: String = String(line[q]).get_slice("/", 1) if "/" in String(line[q]) else ""
			g._put_enemy(kind, 11.0 + q * (2.6 if body == "" else 4.4), 2.4 if body == "" else float(g.tuning[kind].height) * (1.0 if kind == "boss" else float(g.tuning.champions.marked_height)), Color.WHITE, 9000.0, body)["id"] = q + 1
		print(home, " ", kinds)
		var t := 0.0
		for at in [0.5, 1.9, 3.4]:
			while t < at:
				t += 1.0 / 30.0
				g.hp = g.hp_max
				g.hero_x = 8.0
				g._process(1.0 / 30.0)
			for k in range(3):
				g._process(1.0 / 60.0)
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [a[0], home, at], 0.9)
	quit()
