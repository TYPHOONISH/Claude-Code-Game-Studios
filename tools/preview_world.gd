## Pictures of the 3D places without figures: <out>/<place>_<x>.png, and the mission card thumbs with "thumbs".
## Run: xvfb-run -a godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/preview_world.gd -- <out dir> [thumbs] [places…]
extends SceneTree

const Place := preload("res://src/world_3d.gd")


func _initialize() -> void:
	var arg := OS.get_cmdline_user_args()
	for key in Place.places():
		if key.begins_with("_") or (arg.size() > 2 and not arg.has(key)):
			continue
		var w: Node2D = Place.new()
		get_root().add_child(w)
		w.setup(key)
		if w.car != null:                                # the inside of a train has a front layer of its own
			w.car.walker = -99.0
			get_root().add_child(w.car)
		for x in [4.5, 15.0]:
			if x > 5.0:                                  # the second picture shows the train of the place, too
				for t in w.trains:
					w.train_at(t, x + 5.0, 1.0)
			for f in range(5):
				w.look(x, 2.3)
				await process_frame
			await RenderingServer.frame_post_draw
			var im := get_root().get_texture().get_image()
			im.save_png("%s/%s_%d.png" % [arg[0], key, int(x)])
			if arg.has("thumbs") and x < 5.0:
				im.resize(640, 360, Image.INTERPOLATE_LANCZOS)
				im.save_webp("res://assets/world/thumb_%s.webp" % key, true, 0.86)
		if w.car != null:
			w.car.queue_free()
		w.queue_free()
		await process_frame
	quit()
