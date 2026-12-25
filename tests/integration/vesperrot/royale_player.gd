## The real game joins a match of DEAD ROYALE on a local server and plays it by its own buttons.
## VESPERROT_SERVER=ws://127.0.0.1:8790 godot [--headless] --path . -s tests/integration/vesperrot/royale_player.gd -- <s> [hand] [folder for pictures]
extends SceneTree

var g: Node3D
var t := 0.0
var limit := 60.0
var hand := false
var dir := ""
var shots := 0
var seen := {}
var worst := 0.0
var turn := 0.0
var want := {}
var rng := RandomNumberGenerator.new()
var frames := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	limit = float(a[0]) if a.size() > 0 else 60.0
	hand = a.has("hand")
	if a.size() > 1 and a[-1] != "hand":
		dir = a[-1]
	rng.randomize()
	g = load("res://main.tscn").instantiate() if ResourceLoader.exists("res://main.tscn") else load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)


func _press(n: String, on: bool) -> void:
	g.ui._down[n] = on
	if on and not want.get(n, false):
		g.ui._edges[n] = true
	want[n] = on


func _process(dt: float) -> bool:
	t += dt
	frames += 1
	var r: Node = g.royale
	if t > 1.0 and not seen.has("ask"):
		seen["ask"] = t
		g.tutorial_done = true
		g.ui.screens.royal.open()
		r.seek(hand)
	if not seen.has(r.state) and seen.has("ask"):
		seen[r.state] = t
		print("[royale] state %d at %.1f %s" % [r.state, t, r.note])
	if r.on() and r.place != "" and g.mode == "play":
		_play(dt, r)
	if r.state == r.DONE and g.mode == "royale":
		_picture("end")
		return _over(r)
	if t > limit:
		return _over(r)
	if dir != "" and shots < 40 and t > 3.0 + shots * 5.0:
		_picture("%02d" % shots)
		shots += 1
	return false


func _play(dt: float, r: Node) -> void:
	if not seen.has(r.place):
		seen[r.place] = t
		print("[royale] %s at %.1f x %.1f, %d alive" % [r.place, t, g.hero_x, r.alive])
	worst = maxf(worst, absf(g.hero_x - g.hero_px))
	turn -= dt
	var near := 99.0
	for e in g.enemies + r.people.values():
		if absf(e.x - g.hero_x) < absf(near):
			near = e.x - g.hero_x
	var shoot := absf(near) < 9.0
	if hand:
		g.ui.thumb = Vector2(signf(near) * 0.95, 0.05)
	_press("fire", shoot)
	if turn <= 0.0:
		turn = rng.randf_range(0.8, 2.6)
		var goal := rng.randi() % 5
		_press("left", goal == 0 or goal == 3)
		_press("right", goal == 1 or goal == 4)
		for n in ["rlow1", "rlow2", "rdash", "rnade", "rmed", "rslot0", "rslot1", "rslot2", "ract0", "ract1"]:
			want[n] = false
			if rng.randf() < 0.3:
				g.ui._edges[n] = true
				seen[n] = seen.get(n, 0) + 1


func _picture(n: String) -> void:
	if dir != "":
		root.get_texture().get_image().save_jpg("%s/play_%s.jpg" % [dir, n], 0.8)


func _over(r: Node) -> bool:
	print("[royale] end: state %d rank %d alive %d kills %d hp %d place %s clock %.0f frames %d mode %s rows %d" % [r.state, r.rank, r.alive, r.kills, g.hp, r.place, r.clock, frames, g.mode, r.table.size()])
	r.leave()
	quit()
	return true
