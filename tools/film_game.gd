## Films a staged fight in the real game (all enemy kinds), for looking at animation:
## xvfb-run godot --path . --write-movie /tmp/f.avi --fixed-fps 30 --resolution 1280x720 -s tools/film_game.gd
extends SceneTree
const CAST := [["walker", 0.0], ["walker", 0.6], ["sieve", 3.5], ["runner", 6.5], ["runner", 7.0], ["selfie", 9.0],
	["hooded", 11.5], ["spitter", 15.0], ["krasnukh", 18.5], ["boss", 25.0]]
var g: Node3D
var t := 0.0
var idx := 0

func _initialize() -> void:
	g = load("res://src/main.gd").new()
	root.add_child(g)
	await process_frame
	g.loadout = ["rifle", "shotgun", "katana"]
	g._start_run()
	g.phase = "staged"

func _process(dt: float) -> bool:
	if g == null or g.mode != "play":
		return false
	t += dt
	g.hp = g.hp_max
	g.phase_t = 99.0
	g.phase = "staged"
	for k in g.ammo: g.ammo[k] = 99
	while idx < CAST.size() and CAST[idx][1] <= t:
		g._spawn(CAST[idx][0])
		idx += 1
	var beat := fmod(t, 7.0)
	g.sel = "katana" if beat > 4.6 else "rifle"
	g.ui._down["fire"] = (beat > 1.8 and beat < 4.2) or beat > 4.8
	g.ui._down["right"] = beat < 1.4 and g.hero_x < 14.0
	g.ui._down["left"] = beat > 4.2 and beat < 4.8
	if beat > 6.6 and beat < 6.6 + dt: g.ui._edges["dash"] = true
	if g.slash_fx > 0.36:
		print("slash at frame ", int(t * 30.0))
	return t > (float(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 34.0)
