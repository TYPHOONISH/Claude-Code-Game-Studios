## The bot of play_campaign.gd plays stages in the real window and takes pictures in the middle of the fights.
## xvfb-run godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --resolution 1560x720
##   -s tools/shoot_fights.gd -- <folder> <seconds,seconds...> <stage> <stage>...
extends "res://tools/play_campaign.gd"


func _initialize() -> void:
	g = load("res://src/main.gd").new()
	root.add_child(g)
	await process_frame
	g.set_process(false)
	var a := OS.get_cmdline_user_args()
	skill = 0.5
	for n in a.slice(2):
		var i := int(n)
		power(i)
		g.mode = "loadout"
		g._set_mission(i)
		g.seed_run = 1000 + i
		seed(g.seed_run)
		g._start_run()
		g.ui.touch_seen = true
		var t := 0.0
		for at in a[1].split(","):
			while g.mode in ["play", "perk"] and t < float(at):
				t += 1.0 / 30.0
				think -= 1.0 / 30.0
				if think <= 0.0:
					think = 0.2
					_decide()
				g.hp = maxf(g.hp, g.hp_max * 0.3)
				g._process(1.0 / 30.0)
			for k in range(3):                          # a few frames at the real pace, so that everything is drawn
				g._process(1.0 / 60.0)
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/f%03d_%s.jpg" % [a[0], i, at], 0.9)
	quit()
