## Contact sheets of the enemies: xvfb-run godot --path . -s tools/preview_enemies.gd -- <out dir> [kind ...]
## Row 1: rest and the eight steps. Row 2: wind-up, blow, flinch, fall, headless fall, the four parts.
extends SceneTree
const EnemyCast := preload("res://src/enemy_cast.gd")
const DT := 1.0 / 60.0


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))
	var vp := SubViewport.new()
	vp.size = Vector2i(2400, 840)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	get_root().add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.42, 0.52, 0.46)
	vp.add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 8.4
	cam.position = Vector3(12, 4.0, 10)
	vp.add_child(cam)
	var keys: Array = args.slice(1)
	for kind in keys if not keys.is_empty() else EnemyCast.data().keys():
		var box := Node3D.new()
		vp.add_child(box)
		var h: float = tuning[kind].height
		var fit := minf(1.0, 3.3 / h)
		var make := func(x: float, y: float) -> Node3D:
			var r := EnemyCast.new()
			r.setup(kind, h)
			r.position = Vector3(x, y, 0)
			r.scale = Vector3.ONE * fit
			box.add_child(r)
			return r
		for i in range(9):
			var r: Node3D = make.call(1.4 + i * 2.65, 4.5)
			if i > 0:
				r.phase = (i - 0.99) / 8.0
				r.clock = (i - 0.9) / 8.0 / 0.9 - 30.0 * DT
				for f in range(30): r.animate(DT, true, 0.0, 0.0)
		for i in range(8):
			var r: Node3D = make.call(1.4 + i * 2.9, 0.4)
			if i == 0:
				r.animate(DT, false, 0.0, 0.8)
			elif i == 1:
				r.strike = 0.1
				r.animate(DT, false, 0.0, 0.0)
			elif i == 2:
				r.set_wounds(0.7)
				r.hurt = 1.0
				r.animate(DT, false, 0.0, 0.0)
			else:
				r.headless = i > 5
				r.animate_death(DT, [0.05, 0.2, 0.6, 0.15, 0.6][i - 3])
		for part in ["head", "arm_f", "leg_f", "torso"]:
			var l: Node3D = box.get_child(0).piece(part)
			l.position = Vector3(19.0 + 1.4 * int(EnemyCast.PARTS[part]), 3.2, 0.1)
			box.add_child(l)
		for f in range(3): await process_frame
		vp.get_texture().get_image().save_png(args[0] + "/enemy_" + kind + ".png")
		box.queue_free()
		await process_frame
	quit()
