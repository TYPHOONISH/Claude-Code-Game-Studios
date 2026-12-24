## Films a staged fight in the real game (all enemy kinds), for looking at animation:
## With a second argument "katana" only the blade is used; NOUI=1 hides the buttons.
## With a second argument "guns" every gun is fired and reloaded in turn on several backgrounds.
## xvfb-run godot --path . --write-movie /tmp/f.avi --fixed-fps 30 --resolution 1280x720 -s tools/film_game.gd
extends SceneTree
const CAST := [["walker", 0.0], ["walker", 0.6], ["sieve", 3.5], ["runner", 6.5], ["runner", 7.0],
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
	var args := OS.get_cmdline_user_args()
	var secs := float(args[0]) if args.size() > 0 else 34.0
	if args.size() > 1 and args[1] == "monsters":      # each of the four, let near and then shot
		var kinds := ["hound", "coffin", "bride", "granny"]
		g.ui.visible = false
		g.sel = "rifle"
		if t > idx * 6.0 and idx < 8:
			g._spawn(kinds[idx % 4])
			idx += 1
		g.ui._down["fire"] = fmod(t, 6.0) > 4.3
		return t > secs
	if args.size() > 1 and args[1] == "fx":            # 2 s for every look of a shot, on a small crowd
		_fx(int(args[2]) if args.size() > 2 else 0)
		return t > secs
	if args.size() > 1 and args[1] == "katana":      # only the blade, no buttons in the way
		g.ui.visible = false
		g.sel = "katana"
		g.ui._down["fire"] = fmod(t, 3.0) > 1.0
		if t > idx * 1.5:
			g._spawn(["walker", "runner", "sieve", "hooded", "spitter"][idx % 5])
			idx += 1
		return t > secs
	if args.size() > 1:
		_guns(dt)
		return t > secs
	g.ui.visible = not OS.has_environment("NOUI")
	while idx < CAST.size() and CAST[idx][1] <= t:
		g._spawn(CAST[idx][0])
		idx += 1
	var beat := fmod(t, 7.0)
	g.sel = "katana" if beat > 4.6 else ("rifle" if fmod(t, 14.0) < 7.0 else "shotgun")
	g.ui._down["fire"] = (beat > 1.8 and beat < 4.2) or beat > 4.8
	g.ui._down["right"] = beat < 1.4 and g.hero_x < 14.0
	g.ui._down["left"] = beat > 4.2 and beat < 4.8
	if beat > 6.6 and beat < 6.6 + dt: g.ui._edges["dash"] = true
	if g.slash_fx > 0.36:
		print("slash at frame ", int(t * 30.0))
	return t > secs


const SHOW := [["rifle", "", 0], ["shotgun", "", 1], ["minigun", "", 4], ["plasma", "", 6], ["pistol", "", 8],
	["rifle", "rifle_kraken", 0], ["shotgun", "shotgun_kitty", 4], ["shotgun", "shotgun_bolt", 6], ["minigun", "minigun_octo", 8], ["plasma", "plasma_abyss", 1]]

## 5 s per gun: walk, shoot, reload.
func _guns(_dt: float) -> void:
	var from := int(OS.get_cmdline_user_args()[2]) if OS.get_cmdline_user_args().size() > 2 else 0
	var i := (from + int(t / 5.0)) % SHOW.size()
	var beat := fmod(t, 5.0)
	var w: Array = SHOW[i]
	if i != idx or g.loadout.size() != 1:
		idx = i
		g.skin = {w[0]: w[1]} if w[1] != "" else {}
		g._set_mission(w[2])
		g.loadout = [w[0]]
		g._start_run()
		g.hero_x = 9.0
		g.cam.position.x = 9.5
		g.clip[w[0]] = int(1.6 / g.tuning[w[0]].rate) + 1
		g.ammo[w[0]] = 500
	if g.enemies.is_empty() and beat < 2.4:
		g._spawn("sieve")
		g.enemies[0].x = 13.5
	g.ui._down["right"] = beat < 0.8
	g.ui._down["fire"] = beat > 0.8


const LOOKS := [["flamer", "", 12], ["tesla", "", 15], ["cryo", "", 17], ["pistol", "pistol_ice", 12], ["shotgun", "shotgun_moss", 4], ["shotgun", "shotgun_bolt", 17],
	["rifle", "rifle_kraken", 12], ["shotgun", "shotgun_kitty", 4], ["rifle", "rifle_gold", 15], ["minigun", "minigun_shark", 12], ["minigun", "minigun_octo", 17], ["plasma", "", 15], ["plasma", "plasma_abyss", 4], ["grenade", "", 15]]

func _fx(from: int) -> void:
	var i := (from + int(t / 3.0)) % LOOKS.size()
	var beat := fmod(t, 3.0)
	var w: Array = LOOKS[i]
	if i != idx or t < 0.05:
		idx = i
		g.skin = {w[0]: w[1]} if w[1] != "" else {}
		g._set_mission(w[2])
		var held: String = "rifle" if w[0] in g.THROWN else w[0]
		g.loadout = [held, w[0]] if held != w[0] else [held]
		g._start_run()
		g.sel = held
		g.hero_x = 9.0
		g.cam.position.x = 11.0
		g.ammo[held] = 500
		if w[0] in g.THROWN:
			g.grenades = 3
			g.cryos = 3
		for q in range(6):
			g._spawn(["walker", "sieve", "hound", "soldier", "walker", "diver"][q])
			g.enemies.back().x = 12.6 + q * 0.75
	if w[0] in g.THROWN:
		if beat > 0.4 and not g.has_meta("threw%d" % i):
			g.set_meta("threw%d" % i, true)
			g.use_slot(1)
		return
	g.ui._down["fire"] = beat > 0.3 and beat < 2.6
