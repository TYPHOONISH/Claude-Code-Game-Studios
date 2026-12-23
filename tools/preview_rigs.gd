## Contact sheets of every rig: xvfb-run godot --path . -s tools/preview_rigs.gd -- <out dir>
## Row 1: idle, eight walk frames. Row 2: wind-up, blow (4), flinch, death (5).
extends SceneTree
const SoftRig := preload("res://src/soft_rig.gd")
const DT := 1.0 / 60.0
var out := ""

func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	_go.call_deferred()

func _make(key: String, x: float, y: float, root: Node) -> Node3D:
	var r := SoftRig.new()
	r.setup(key, 2.6)
	r.position = Vector3(x, y, 0)
	root.add_child(r)
	return r

func _go() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(2000, 760)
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
	cam.size = 7.6
	cam.position = Vector3(10, 3.6, 10)
	vp.add_child(cam)
	var keys := OS.get_cmdline_user_args().slice(1)
	for key in keys if not keys.is_empty() else ["walker", "runner", "sieve", "boss", "krasnukh", "hooded", "spitter", "suitcase", "coffin", "bride", "granny", "hero"] as Array:
		var box := Node3D.new()
		vp.add_child(box)
		for i in range(9):
			var r := _make(key, 1.1 + i * 2.2, 4.0, box)
			if i == 0:
				for f in range(40): r.animate(DT, false, 0.0, 0.0)
			else:
				var cyc: float = (float(r.cfg.step) if r.cfg.has("hop") else 2.0 * float(r.cfg.step) / float(r.cfg.duty)) * r.ps
				for f in range(120 + i * 6): r.animate(DT, true, cyc / 48.0, 0.0)
		for i in range(11):
			var r := _make(key, 0.9 + i * 1.82, 0.4, box)
			for f in range(30): r.animate(DT, false, 0.0, 0.0)
			if i == 0:
				for f in range(20): r.animate(DT, false, 0.0, minf(1.0, f / 14.0))
			elif i < 5:
				r.strike = 0.0
				for f in range([3, 8, 18, 26][i - 1]): r.animate(DT, false, 0.0, 0.0)
			elif i == 5:
				r.hurt = 1.0
				for f in range(3): r.animate(DT, false, 0.0, 0.0)
			else:
				var k := [0.12, 0.3, 0.44, 0.6, 0.85][i - 6] as float
				for f in range(int(k * 57)): r.animate_death(DT, f / 57.0)
		for f in range(4): await process_frame
		vp.get_texture().get_image().save_png(out + "/rig_" + key + ".png")
		box.queue_free()
		await process_frame
	quit()
