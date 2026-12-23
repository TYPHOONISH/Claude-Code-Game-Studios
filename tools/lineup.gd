## Every hero and costume side by side on a height grid, one row per look, for finding a pose of the wrong size:
## xvfb-run godot --path . -s tools/lineup.gd -- <out dir> [look ...]
## Columns: 8 running steps (rifle) | rest, aim, reload | pistol, shotgun, minigun, plasma aimed | sword rest and three moments of a cut.
extends SceneTree
const HeroCast := preload("res://src/hero_cast.gd")
const LOOKS := ["hunter", "lisa", "mefody", "grom", "yuki", "frost", "fire", "kraken", "moss", "shogun", "volt"]
const H := 2.88
const W := 2.35


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var looks: Array = args.slice(1) if args.size() > 1 else LOOKS as Array
	for look in looks:
		var vp := SubViewport.new()
		vp.size = Vector2i(2720, 420)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.own_world_3d = true
		root.add_child(vp)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0.42, 0.55, 0.5)
		vp.add_child(env)
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 4.0 * 20 * W / 47.0 * 1.45
		cam.position = Vector3(10 * W - W * 0.5, 1.75, 10)
		vp.add_child(cam)
		for y in [0.0, H]:                              # the ground and the height of the one who stands
			var line := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(200, 0.02)
			line.mesh = q
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1, 0.2, 0.2)
			line.material_override = m
			line.position = Vector3(0, y, -1)
			vp.add_child(line)
		for i in range(19):
			var c := HeroCast.new()
			c.setup(look, H)
			c.position.x = i * W
			vp.add_child(c)
			var gun := "rifle"
			if i in [11, 12, 13, 14]:
				gun = ["pistol", "shotgun", "minigun", "plasma"][i - 11]
			if i < 15:
				c.hold(gun)
			else:
				c.hold_blade("katana")
			if i < 8:
				c.walk_w = 1.0
				c.phase = (i + 0.5) / 8.0
			elif i == 10:
				c.reload = 0.4
			elif i > 8 and i < 15:
				c.aim = 1.0
			elif i > 15:
				c.cut = [0.06, 0.3, 0.6][i - 16]
			c._snap = 0.0
			c.solve()
			c._snap = 0.0
			c.solve()
		for i in range(3):
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("%s/line_%s.png" % [args[0], look])
		vp.queue_free()
	quit()
