## One of the two or three players of tests/integration/vesperrot/coop.sh: enters the room, plays by himself and reports.
## usage: PLAN=horde,story TEAM=3 godot --headless -s this -- <host|guest|third> <file with the room code> [leave|cut|find]   (cut: his line breaks twice; find: strangers, brought together by the server)
extends SceneTree

var g: Node3D
var who := ""
var paper := ""
var quits := false
var cuts := 0
var finds := false
var froze := 0.0
var t := 0.0
var said := 0.0
var step := 0
var was_down := false
var saved := 0
var most_apart := 0.0
var seen_mate := false
var fell := false
var plan := Array((OS.get_environment("PLAN") if OS.get_environment("PLAN") != "" else "horde").split(","))      # the fights one after another, back in the lobby in between
var team := maxi(2, int(OS.get_environment("TEAM")))
var began := 0.0
var shown := {}                 # moves of the great ones seen on this phone


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	who = a[0]
	paper = a[1]
	quits = a.size() > 2 and a[2] == "leave"
	cuts = 2 if a.size() > 2 and a[2] == "cut" else 0
	finds = a.size() > 2 and a[2] == "find"
	Engine.max_fps = 60
	g = load("res://src/main.gd").new()
	root.add_child(g)


func log_(s: String) -> void:
	print("[%s %5.1f] %s" % [who, t, s])


func _process(dt: float) -> bool:
	t += dt
	var c: Node = g.coop
	match step:
		0:
			if t < 0.5:
				return false
			if finds:
				c.seek()
			elif who != "host":
				g.meta.s.hero = "lisa" if g.meta.s.has("hero") else ""
				if not FileAccess.file_exists(paper):
					return false
				c.open(FileAccess.get_file_as_string(paper))
			else:
				c.open()
			step = 1
		1:
			if who == "host" and c.state == c.WAITING and not FileAccess.file_exists(paper):
				var f := FileAccess.open(paper, FileAccess.WRITE)
				f.store_string(c.code)
				f.close()
			if c.state == c.READY and c.mates.size() == team - 1 and c.mates.values().all(func(m: Dictionary) -> bool: return m.has("hero") and not m.busy):
				log_("seat %d of %d, together with %s" % [c.seat, team, ", ".join(c.mates.values().map(func(m: Dictionary) -> String: return "%s (level %d)" % [c.name_of(m), m.level]))])
				g._set_mode("coop")
				g.loadout = ["rifle", "katana", "grenade"]
				g.mode = "coop"
				began = t
				step = 2
		2:
			if c.host and c.what != plan[0]:                    # the leader of this test chooses, the others must see it
				c.pick(plan[0])
			if c.what == plan[0] and not c.ready_me and not c.playing and t > began + 2.0 and not c.fetching():
				c.set_ready(true)
			if g.mode == "play" and c.active():
				log_("the fight is on: %s %d in %s, waves %d" % [c.what, c.nth, g.stage.m.place, g.cur_waves.size()])
				began = t
				for w in ["rifle", "katana"]:
					if not g.has_meta("strong"):
						g.tuning[w].dmg = float(g.tuning[w].dmg) * 4.0
				g.set_meta("strong", true)
				step = 3
		3:
			_play(dt)
	if t > float(OS.get_environment("LIMIT") if OS.get_environment("LIMIT") != "" else "230") or (c.state == c.OFF and step > 0 and step < 3):
		log_("ends in step %d, mode %s, note %s" % [step, g.mode, c.note])
		return true
	return false


func _play(_dt: float) -> bool:
	var c: Node = g.coop
	if g.mode in ["win", "over"]:
		var sum: Array = g.result.get("table", []).map(func(r: Array) -> String: return "%d %s" % [r[0], r[2]])
		log_("RESULT %s" % " / ".join(sum))
		log_("RESULT %s wave %d kills %d saved %d apart %.2f froze %.1f tally %s mate %s moves %s head %s" % [g.mode, g.wave, g.kills, saved, most_apart, froze, JSON.stringify(c.tally), seen_mate, " ".join(shown.keys()), g.result.get("head", "")])
		c.flush()
		plan.pop_front()
		if plan.is_empty():
			step = 4
			t = 9999.0
			return true
		g.leave_results(false)
		log_("back in the %s, state %d, mates %d" % ["lobby" if g.mode == "coop" else g.mode, c.state, c.mates.size()])
		began = t
		fell = false
		step = 1
		return true
	if g.mode != "play":
		return false
	if c.frozen():
		froze += _dt
	if cuts > 0 and t > (22.0 if cuts == 2 else 45.0):
		cuts -= 1
		log_("the line breaks, %d enemies" % g.enemies.size())
		c._ws.close()
	if quits and t > 25.0:
		log_("leaves on purpose")
		step = 5
		quit()
		return true
	var m: Dictionary = c.mate
	for q in c.crew():
		if q.get("down", false):
			m = q
	for e in g.enemies:
		if e.has("move"):
			shown[e.move.k] = true
	if m.has("node"):
		seen_mate = seen_mate or absf(m.x - 13.0) > 1.0
	if t - said > 10.0:
		said = t
		var ids := []
		for e in g.enemies:
			ids.append("%s:%s@%.1f" % [e.get("id"), e.kind, e.x])
		log_("pt %.1f fall %.2f down %s real %.0f wave %d %s left %d hp %d x %.1f mate %s | %s" % [g.play_time, g.fall_t, c.down, g.hp, g.wave, g.phase, g.queue.size(), g.hp, g.hero_x, "%.1f hp %d" % [m.x, m.hp] if m.has("node") else "-", " ".join(ids)])
	if c.guest():
		for e in g.enemies:
			most_apart = maxf(most_apart, absf(e.x - e.nx))
	if c.down != was_down:
		was_down = c.down
		saved += 0 if c.down else 1
		log_("DOWN" if c.down else "UP with hp %d" % g.hp)
	if c.down:
		return false
	if who == "guest" and not fell and t > began + 12.0 and not quits:
		fell = true
		g.hp = 0.0
		return false
	if m.get("down", false):                      # goes to the friend
		g.hero_x = move_toward(g.hero_x, float(m.x), 0.1)
	g.hp = maxf(g.hp, 30.0)
	var e: Dictionary = g._nearest_enemy()
	if not e.is_empty():
		g.hero_face = 1 if e.x > g.hero_x else -1
		if absf(e.x - g.hero_x) < 1.8 and g.slash_cd <= 0.0:
			g._slash()
		elif g.fire_cd <= 0.0 and g.reload_t <= 0.0 and int(g.clip.get("rifle", 0)) > 0:
			g._shoot("rifle")
		elif int(g.clip.get("rifle", 0)) == 0 and int(g.ammo.get("rifle", 0)) == 0:
			g.hero_x = move_toward(g.hero_x, e.x, 0.07)
	return false
