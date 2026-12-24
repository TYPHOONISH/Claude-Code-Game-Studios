## Close-ups of the hero with every weapon, for checking hands, feet and grips:
## xvfb-run godot --path . -s tools/preview_hero.gd -- <out dir> [weapon[:skin] ...]
## hero=<id> first shows another hero.
## One sheet per weapon: idle, 4 walk frames, aim, shot | 7 frames of the reload (or of both cuts).
extends SceneTree
const ALL := ["pistol", "rifle", "shotgun", "minigun", "plasma", "katana", "rifle:rifle_kraken", "shotgun:shotgun_kitty",
	"shotgun:shotgun_bolt", "minigun:minigun_octo", "plasma:plasma_abyss"]
const CELL := Vector2i(430, 400)
var g: Node3D

func _initialize() -> void:
	_go.call_deferred()

func _step(n: int) -> void:
	for i in range(n):
		g.hp = g.hp_max
		g.phase = "staged"
		g.phase_t = 99.0
		await process_frame

func _shot(sheet: Image, col: int, row: int) -> void:
	g.cam.size = 3.7
	g.cam.position = Vector3(g.hero_x + 0.25 * g.hero_face, 1.62, 14.0)
	await RenderingServer.frame_post_draw
	var im := root.get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	var k := 400.0 / im.get_height()
	im.resize(int(im.get_width() * k), 400, Image.INTERPOLATE_LANCZOS)
	sheet.blit_rect(im, Rect2i((im.get_width() - CELL.x) / 2, 0, CELL.x, CELL.y), Vector2i(col * CELL.x, row * CELL.y))

func _go() -> void:
	var args := OS.get_cmdline_user_args()
	g = load("res://src/main.gd").new()
	root.add_child(g)
	await process_frame
	Engine.max_fps = 0
	for spec in args.slice(1) if args.size() > 1 else ALL as Array:
		if spec.begins_with("hero="):
			g.meta.s.hero = spec.get_slice("=", 1)
			g._apply_hero_skin()
			continue
		var w: String = spec.get_slice(":", 0)
		g.skin = {w: spec.get_slice(":", 1)} if ":" in spec else {}
		g.loadout = [w]
		g._start_run()
		g.ui.visible = false
		g.hero_x = 9.0
		g.sel = w
		if g.ammo.has(w): g.ammo[w] = 500
		var sheet := Image.create(CELL.x * 7, CELL.y * 2, false, Image.FORMAT_RGB8)
		g.bg_pic.visible = false
		RenderingServer.set_default_clear_color(Color(0.45, 0.62, 0.5))
		await _step(30)
		await _shot(sheet, 0, 0)
		g.ui._down["right"] = true
		await _step(20)
		for i in range(4):
			await _shot(sheet, 1 + i, 0)
			await _step(6)
		g.ui._down["right"] = false
		await _step(20)
		g.ui._down["fire"] = true
		if w == "katana":
			for i in range(2):
				await _shot(sheet, 5 + i, 0)
				await _step(3)
			for i in range(7):
				await _shot(sheet, i, 1)
				await _step(5)
		else:
			await _step(2)
			await _shot(sheet, 5, 0)
			await _step(3)
			await _shot(sheet, 6, 0)
			g.ui._down["fire"] = false
			await _step(20)
			g.clip[w] = 0
			for i in range(7):
				var guard := 0
				while guard < 500 and (g.reload_t <= 0.0 or 1.0 - g.reload_t / g.reload_d < 0.04 + i * 0.145):
					guard += 1
					await _step(1)
					if g.reload_t <= 0.0 and i > 0: break
				await _shot(sheet, i, 1)
		g.ui._down["fire"] = false
		sheet.save_png(args[0] + "/hero_" + spec.replace(":", "_") + ".png")
	quit()
