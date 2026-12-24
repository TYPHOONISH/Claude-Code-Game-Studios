## Two players in one fight over the network. The phone that made the room (the host) moves the enemies and counts their
## health; the other one shows them and reports its hits. Every phone moves its own hero, takes its own wounds and picks
## up its own loot. The server (server/worker.js) only passes messages on.
## A message is {"s": my hero, "e": events in order, "w": the crowd (host only)}.
extends Node

const Words := preload("res://src/words.gd")

enum {OFF, CALLING, WAITING, READY}
const HeroCast := preload("res://src/hero_cast.gd")

var main: Node3D
var state := OFF
var host := false
var code := ""
var note := ""                  # why the line broke, shown on the screen
var playing := false            # a shared fight is on
var level := 1
var place := ""
var ready_me := false
var ready_mate := false
var mate := {}                  # the other player: {hero, look, level, node, x, tx, ...}
var down := false               # my hero lies and waits for help
var help := 0.0                 # 0..1 how far the mate has got with helping me up
var landing := false            # a blow of the mate is being counted (host)

var _ws: WebSocketPeer
var _out: Array = []
var _tick := 0
var _ids := 0
var _quiet := 0.0               # s since the last message went out
var silence := 0.0              # s of a running fight without a word from the mate
var _paused := false
var _lost := 0.0              # s since both lie
var _tries := 0
var _make := false


# ---------------------------------------------------------------- the line
## True while both are in the fight.
func active() -> bool:
	return playing and state == READY


## True on the phone that only follows the enemies.
func guest() -> bool:
	return active() and not host


func _d() -> Dictionary:
	return main.meta.d.coop


## Address of the rooms: the site the game was opened from, or the one in the data.
func address() -> String:
	var test := OS.get_environment("VESPERROT_SERVER")
	if test != "":
		return test
	if OS.has_feature("web"):
		var at := str(JavaScriptBridge.eval("location.protocol + '//' + location.host", true))
		if at.contains(".workers.dev") or at.contains("//localhost") or at.contains("//127.0.0.1"):
			return at.replace("http", "ws")
	return "wss://" + String(_d().site)


## The room named in the link the game was opened with, or "".
func invited() -> String:
	if not OS.has_feature("web"):
		return ""
	var c := str(JavaScriptBridge.eval("(location.search.match(/[?&]room=(\\d{5})\\b/) || ['', ''])[1]", true))
	return c if c.length() == 5 else ""


## Makes a room (`c` empty) or enters the room with the code `c`.
func open(c := "") -> void:
	leave()
	_make = c == ""
	host = _make
	code = "%05d" % (randi() % 100000) if _make else c
	note = ""
	state = CALLING
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 18
	_ws.outbound_buffer_size = 1 << 18
	if _ws.connect_to_url("%s/ws?code=%s%s" % [address(), code, "&make=1" if _make else ""]) != OK:
		_broken(Words.t("Не получилось связаться с сервером"))


## Hangs up; a fight that is on goes on alone.
func leave() -> void:
	if _ws != null:
		flush()
		_ws.close()
	_ws = null
	state = OFF
	ready_me = false
	ready_mate = false
	_out.clear()
	_alone()


func _broken(why: String) -> void:
	note = why
	_ws = null
	state = OFF
	ready_me = false
	ready_mate = false
	_out.clear()
	_alone()


## Sends an event to the mate with the next message.
func tell(ev: Array) -> void:
	if state == READY:
		_out.append(ev)


func _process(dt: float) -> void:
	if _ws == null:
		return
	_ws.poll()
	_quiet += dt
	silence = silence + minf(dt, 0.5) if active() and not _paused and main.mode == "play" else 0.0
	while _ws != null and _ws.get_available_packet_count() > 0:
		var text := _ws.get_packet().get_string_from_utf8()
		if text == "pong":
			continue
		var msg = JSON.parse_string(text)
		if msg is Dictionary:
			silence = 0.0
			_got(msg)
	if _ws == null:
		return
	if _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_broken(Words.t("Связь прервалась") if state != CALLING else Words.t("Сервер не отвечает"))
	elif _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and _quiet > 15.0:
		_quiet = 0.0
		_ws.send_text("ping")
	if silence > float(_d().patience):             # the phone of the mate sleeps
		main._floater(main.hero_x, 3.8, Words.t("НАПАРНИК ПРОПАЛ"), Color(1.0, 0.7, 0.4))
		_ws.close()
		_broken(Words.t("Связь с напарником пропала"))


func _physics_process(_dt: float) -> void:
	if state != READY:
		return
	if active():
		var p: bool = main.mode == "pause" or main.mode == "settings"
		if p != _paused:
			_paused = p
			tell(["pause", p])
	_tick += 1
	if _tick % 3 == 0:
		flush()


## Sends what has gathered; during a fight also the hero and, from the host, the crowd.
func flush() -> void:
	if state != READY or _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var msg := {}
	if not _out.is_empty():
		msg.e = _out
		_out = []
	if active() and main.mode == "play":
		msg.s = _my_state()
		if host and _tick % 6 == 0:
			msg.w = _crowd()
	if not msg.is_empty():
		_quiet = 0.0
		_ws.send_text(JSON.stringify(msg))


func _got(m: Dictionary) -> void:
	if m.has("sys"):
		match str(m.sys):
			"in":
				state = WAITING
				_tries = 0
			"both":
				state = READY
				mate = {}
				var h: Dictionary = main.meta.hero()
				tell(["me", h.id, _my_look(), main.level(), main.account.nick])
			"gone":
				if active():
					main._floater(main.hero_x, 3.8, Words.t("НАПАРНИК УШЁЛ"), Color(1.0, 0.7, 0.4))
				ready_me = false
				ready_mate = false
				_out.clear()
				state = WAITING if host else OFF
				if not host and _ws != null:
					_ws.close()
					_ws = null
				note = Words.t("Напарник вышел")
				_alone()
			"taken":                                      # somebody has this number: another one
				_ws = null
				_tries += 1
				if _tries < 6:
					open()
				else:
					_broken(Words.t("Свободных комнат нет, попробуй позже"))
			"none":
				_broken(Words.t("Комнаты %s нет") % code)
			"full":
				_broken(Words.t("В комнате %s уже двое") % code)
		return
	if state != READY:
		return
	for ev in m.get("e", []):
		if ev is Array and not ev.is_empty():
			_event(ev)
	if m.get("s") is Array and m.s.size() >= 12 and mate.has("node"):
		_mate_state(m.s)
	if m.get("w") is Array and m.w.size() >= 6 and guest():
		_follow_crowd(m.w)


# ---------------------------------------------------------------- the room
func _my_look() -> String:
	return main.costume()


## I am dressed and armed. When both are, the host starts the fight.
func ready_up() -> void:
	ready_me = true
	tell(["ready", main.mode_level("coop")])
	_try_start()


func _try_start() -> void:
	if not host or not ready_me or not ready_mate or state != READY:
		return
	var places: Array = _d().places
	level = maxi(1, mini(main.mode_level("coop"), int(mate.get("reached", 1)) + 3))
	place = places[(level - 1) % places.size()]
	tell(["go", place, level])
	flush()
	start()


## Begins the shared fight on this phone.
func start() -> void:
	ready_me = false
	ready_mate = false
	main._set_mode("coop")
	playing = true
	_paused = false
	_ids = 0
	main._start_run()


## The waves of the shared fight; the last one brings the big one.
func waves() -> Array:
	var out: Array = []
	var n := int(_d().waves)
	for i in range(n):
		var w: Dictionary = main.made_wave(i + 1 + mini(level - 1, int(_d().harder)))
		w.erase("boss")
		if i == n - 1:
			w["boss"] = 1
		out.append(w)
	return out


## Called by main._start_run: puts the second hero on the lane, or takes him away.
func begin() -> void:
	down = false
	help = 0.0
	_lost = 0.0
	if mate.has("node"):
		mate.node.queue_free()
		mate.erase("node")
	if not active():
		return
	main.hero_x = 10.8 if host else 13.0
	var root: Node3D = HeroCast.new()
	var look := String(_hero(mate.get("hero", "vesper")).look)
	var sd: Dictionary = main.tuning.skins.get(mate.get("skin", ""), {})
	var dye := Color(sd.dye) if sd.has("dye") else Color(0, 0, 0, 0)
	look = main.packs.look(String(sd.get("look", "")), look)
	root.setup(look, float(main.tuning.hero.height) * float(_hero(mate.get("hero", "vesper")).tall), dye)
	main._add_shadow(root, float(main.tuning.hero.height) * 0.5)
	main.add_child(root)
	var x := 13.0 if host else 10.8
	mate.merge({"node": root, "x": x, "tx": x, "px": x, "face": 1, "moving": false, "aim": false, "art": "pistol", "accent": "", "reload": -1.0, "dash": false,
		"hp": 100.0, "hpmax": 100.0, "down": false, "help": 0.0, "inv": false, "slash": 0.0, "v": 0.0}, true)


## The fight is over or the mate is gone.
func finish() -> void:
	if active():
		if host:
			tell(["end", main.result.get("win", false)])
		flush()
	playing = false


## The other one has left in the middle: this phone counts the enemies from now on.
func _alone() -> void:
	if mate.has("node") and is_instance_valid(mate.node):
		mate.node.queue_free()
	mate = {}
	if not playing:
		return
	playing = false
	if main.game_mode != "coop" or not main.mode in ["play", "pause", "settings"]:
		return
	if not host:
		main.queue = main._wave_queue(maxi(1, main.wave)).slice(0, main.queue.size())
	host = true
	if down:
		down = false
		main.go_down()
	main.disperse()


func _hero(id: String) -> Dictionary:
	for h in main.meta.d.heroes:
		if h.id == id and main.meta.drawn(h):
			return h
	return main.meta.d.heroes[0]


## Portrait of the mate: a file of assets/ui/avatars.
func mate_face() -> String:
	var h := _hero(mate.get("hero", "vesper"))
	var id: String = mate.get("skin", "")
	if id == "":
		id = h.id
	return id if id != "" and ResourceLoader.exists("res://assets/ui/avatars/%s.png" % id) else "hero"


func mate_name() -> String:
	var own := String(mate.get("nick", ""))
	return own if own != "" else String(_hero(mate.get("hero", "vesper")).name)


# ---------------------------------------------------------------- what is sent
func _my_state() -> Array:
	var g: Node3D = main.gun
	var item: String = main.sel
	return [snappedf(main.hero_x, 0.01), main.hero_face, int(main.moving and main.dash_t <= 0.0 and not down), int(g.aim > 0.4), main.art_for(item), main.accent_for(item).to_html(),
		snappedf(g.reload, 0.02), int(main.dash_t > 0.0), roundi(maxf(0.0, main.hp)), roundi(main.hp_max), int(down), snappedf(help, 0.02), int(main.inv > 0.0)]


func _crowd() -> Array:
	var list: Array = []
	for e in main.enemies:
		list.append([e.id, snappedf(e.x, 0.01), snappedf(e.hp / e.hpmax, 0.001), e.face, int(e.moving), snappedf(e.cd, 0.05), ["", "arm", "legs"].find(e.node.torn), int(e.phase2), int(e.feed), main.elements.mask(e)])
	return [main.wave, main.STEP_NAMES.find(main.phase), snappedf(main.phase_t, 0.05), main.queue.size(), snappedf(main.play_time, 0.1), list]


## The host has put an enemy on the lane.
func spawned(e: Dictionary, h: float) -> void:
	_ids += 1
	e.id = _ids
	tell(["spawn", e.id, e.kind, snappedf(e.x, 0.01), snappedf(h, 0.01), e.tone.to_html(), snappedf(e.hpmax, 0.1)])


# ---------------------------------------------------------------- what comes in
func _enemy(id: Variant) -> Dictionary:
	for e in main.enemies:
		if e.get("id", -1) == int(id):
			return e
	return {}


func _event(ev: Array) -> void:
	var n := ev.size()
	match str(ev[0]):
		"me" when n >= 4:
			mate.hero = str(ev[1])
			mate.skin = str(ev[2]) if main.tuning.skins.has(str(ev[2])) else ""
			mate.level = int(ev[3])
			mate.nick = str(ev[4]).left(16) if n >= 5 else ""
			return
		"ready" when n >= 2:
			ready_mate = true
			mate.reached = int(ev[1])
			_try_start()
			return
		"go" when n >= 3 and not host:
			if not _d().places.has(ev[1]):
				return
			place = ev[1]
			level = clampi(int(ev[2]), 1, 999)
			start()
			return
	if not active():
		return
	match str(ev[0]):
		"pause" when n >= 2:
			_paused = bool(ev[1])
			if _paused and main.mode == "play":
				main.mode = "pause"
			elif not _paused and main.mode in ["pause", "settings"]:
				main.mode = "play"
		"shot" when n >= 2:
			_mate_shot(str(ev[1]))
		"slash":
			_mate_slash()
		"nade" when n >= 3 and mate.has("node"):
			main.nades.append({"x": float(ev[1]), "y": 1.4, "vx": float(ev[2]), "vy": 4.5, "t": float(main.tuning.grenade.fuse), "fake": true, "kind": "cryo" if n > 3 and str(ev[3]) == "cryo" else "grenade"})
		"hit" when n >= 5 and host:
			var e := _enemy(ev[1])
			if not e.is_empty() and e.hp > 0.0:
				landing = true
				main._damage(e, clampf(float(ev[2]), 0.0, float(_d().max_hit)), str(ev[3]), str(ev[4]))
				landing = false
		"hurt" when n >= 2 and not host:
			main._hurt(clampf(float(ev[1]), 0.0, 200.0))
		"spawn" when n >= 7 and not host:
			if main.tuning.get(str(ev[2])) is Dictionary and main.tuning[str(ev[2])].has("hp"):
				var e: Dictionary = main._put_enemy(str(ev[2]), float(ev[3]), clampf(float(ev[4]), 0.5, 9.0), Color.from_string(str(ev[5]), Color.WHITE), maxf(1.0, float(ev[6])))
				e.id = int(ev[1])
				e.nx = e.x
				if main.is_boss(e.kind):
					main.buzz(80)
		"at" when n >= 3 and not host:
			var e := _enemy(ev[1])
			if not e.is_empty():
				e.x = float(ev[2])
				e.nx = e.x
				e.px = e.x
		"attack" when n >= 2 and not host:
			var e := _enemy(ev[1])
			if not e.is_empty():
				e.atk = 0.4
				if main.tuning[e.kind].has("leap") and absf(prey(e.x)[0] - e.x) > float(main.tuning[e.kind].reach):
					e.hop = float(main.tuning[e.kind].leap_time)
					main.sfx.play("bark")
		"wind" when n >= 2 and not host:
			var e := _enemy(ev[1])
			var d: Dictionary = main.tuning.get(e.get("kind", ""), {})
			if d.has("windup"):
				e.slam = float(d.windup)
				e.tele = {"x": e.x, "r": float(d.slam_radius)}
		"spit" when n >= 5 and not host:
			main.spit_at(float(ev[1]), clampf(float(ev[2]), -30.0, 30.0), clampf(float(ev[3]), 0.0, 200.0), float(ev[4]), str(ev[5]) if n > 5 else "")
		"blink" when n >= 3 and not host:
			var e := _enemy(ev[1])
			if not e.is_empty():
				main.elements.blink(e, float(ev[2]))
				e.nx = e.x
		"rain" when n >= 3 and not host:
			if ev[1] is Array:
				main.elements.rain(ev[1], clampf(float(ev[2]), 0.0, 200.0))
		"scream" when n >= 2 and not host:
			var e := _enemy(ev[1])
			if not e.is_empty() and main.tuning[e.kind].has("near"):
				main._scream(e, main.tuning[e.kind])
		"die" when n >= 4 and not host:
			var e := _enemy(ev[1])
			if not e.is_empty() and e.hp > 0.0:
				e.hp = 0.0
				main._blood(e.x, 1.2, 14)
				main._killed(e, str(ev[2]), str(ev[3]))
		"up":
			main._floater(mate.get("x", main.hero_x), 3.6, Words.t("СПАСИБО!"), Color(0.5, 1.0, 0.6))
		"end" when n >= 2 and not host:
			main._finish(bool(ev[1]))


func _mate_state(s: Array) -> void:
	var was: float = mate.tx
	mate.tx = clampf(float(s[0]), -5.0, main.lane + 5.0)
	mate.v = clampf((mate.tx - was) / 0.05, -30.0, 30.0)
	mate.face = 1 if int(s[1]) >= 0 else -1
	mate.moving = bool(int(s[2]))
	mate.aim = bool(int(s[3]))
	var art := str(s[4])
	var base := art.get_slice("_", 0)
	if base in main.HELD and (art == base or main.tuning.skins.has(art)):
		mate.art = art
	mate.accent = str(s[5])
	mate.reload = clampf(float(s[6]), -1.0, 1.0)
	mate.dash = bool(int(s[7]))
	mate.hp = float(s[8])
	mate.hpmax = maxf(1.0, float(s[9]))
	mate.down = bool(int(s[10]))
	mate.help = float(s[11])
	mate.inv = s.size() > 12 and bool(int(s[12]))


func _follow_crowd(w: Array) -> void:
	if not w[5] is Array:
		return
	main.wave = int(w[0])
	var was: String = main.phase
	main.phase = main.STEP_NAMES[clampi(int(w[1]), 0, 2)]
	if main.phase == "banner" and was != "banner":
		main.sfx.play("wave")
	main.phase_t = float(w[2])
	main.queue.resize(clampi(int(w[3]), 0, 400))
	for r in w[5]:
		if not r is Array or r.size() < 8:
			continue
		var e := _enemy(r[0])
		if e.is_empty():
			continue
		e.nx = float(r[1])
		e.hp = maxf(0.5, float(r[2]) * e.hpmax)
		e.face = 1 if int(r[3]) >= 0 else -1
		e.moving = bool(int(r[4]))
		e.feed = r.size() > 8 and bool(int(r[8]))
		e.cd = float(r[5])
		main.elements.show(e, int(r[9]) if r.size() > 9 else 0)
		var torn: String = ["", "arm", "legs"][clampi(int(r[6]), 0, 2)]
		if torn != "" and e.node.torn != torn and main.adult():
			e.node.torn = torn
			for part in ["arm_f"] if torn == "arm" else ["leg_f", "leg_b"]:
				main._tear(e, part, 1.0 if randf() < 0.5 else -1.0, 0.8)
		if bool(int(r[7])) and not e.phase2:
			e.phase2 = true
			e.tone = Color(1.0, 0.3, 0.3)
			e.node.set_tint(e.tone)
			main.shake = 1.0
			main.sfx.play("roar", 1.1)
			main._floater(e.x, 5.0, Words.t("ЯРОСТЬ!"), Color(1.0, 0.3, 0.5))


# ---------------------------------------------------------------- in the fight
## Where the mate's eyes are: the middle of the picture on his phone, near enough.
func eye() -> float:
	return clampf(mate.get("x", main.hero_x), main.cam_half_w() + main.left_edge, main.lane - main.cam_half_w() + main.CAM_OVER)


## Whom an enemy at x goes for: the nearer of the two who still stands.
func prey(x: float) -> Array:
	var me := [main.hero_x, "hero"]
	var him := [mate.get("x", main.hero_x), "mate"]
	if down != bool(mate.get("down", false)):
		return him if down else me
	return him if absf(him[0] - x) < absf(me[0] - x) else me


## My hero falls: he can be helped up. The fight is lost when both lie.
func fall() -> void:
	if down:
		return
	down = true
	help = 0.0
	main.hp = 0.0
	main.idle_t = 9.0
	main.gun.fall()
	main.reload_t = 0.0
	main.shake = 1.0
	main.buzz(200)
	main.sfx.play("hurt", 0.8)
	main.sfx.later(0.45, "fall", 0.9)


## Instead of main._hero_update while my hero lies.
func down_update(dt: float) -> void:
	main.moving = false
	main.inv = 0.0
	main.dash_t = 0.0
	if mate.get("down", false):                             # nobody is left to help
		main.gun.slain = true
		_lost += dt
		if host and _lost > float(_d().lost_time):
			main._finish(false)
		return
	_shoot_seated(dt)
	help = clampf(help + (dt / float(_d().help_time) if reached(mate.x, main.hero_x) else -dt * 0.4), 0.0, 1.0)
	main.gun.raised = help
	if help >= 1.0:
		down = false
		help = 0.0
		main.gun.stand_up()
		main.hp = main.hp_max * float(_d().help_hp)
		main.inv = 2.0
		main.fxl.sparkle(main.hero_x, 1.2, Color(0.5, 1.0, 0.6))
		main._floater(main.hero_x, 3.6, Words.t("СНОВА В СТРОЮ!"), Color(0.5, 1.0, 0.6))
		main.sfx.play("level")
		tell(["up"])


## Can the one at `from` help the one who lies at `x`? Not while something gnaws at him.
func reached(from: float, x: float) -> bool:
	return absf(from - x) < float(_d().help_reach) and not main.gnawed(x)


## Whoever lies can still use the pistol, slower than standing.
func _shoot_seated(dt: float) -> void:
	main.fire_cd = maxf(0.0, main.fire_cd - dt)
	main.idle_t += dt
	var target: Dictionary = main._nearest_enemy()
	if not main.fire_held() or target.is_empty() or main.fire_cd > 0.0 or main.gun.fallen < 0.6:
		return
	main.hero_face = 1 if target.x >= main.hero_x else -1
	var had := [main.clip.get("pistol"), main.ammo.get("pistol")]
	main.clip.pistol = 1
	main.ammo.pistol = -1
	main._shoot("pistol")
	main.fire_cd *= float(_d().seated_slow)
	for i in range(2):                                      # the seated shot takes nothing from the loadout
		var d: Dictionary = [main.clip, main.ammo][i]
		if had[i] == null:
			d.erase("pistol")
		else:
			d.pistol = had[i]


## Host: some of the crowd go for whoever lies.
func lure(dt: float) -> void:
	if not active():
		return
	var him := bool(mate.get("down", false))
	if not down and not him:
		main.disperse()
		return
	if down and him:
		return
	main.swarm(main.hero_x if down else float(mate.x), _d().gnaw, dt)


## Enemies on the phone that only follows: they glide to where the host has them.
func follow(dt: float) -> void:
	for e in main.enemies:
		e.flash = maxf(0.0, e.flash - dt)
		e.cd = maxf(0.0, e.cd - dt)
		if e.moving:
			e.nx += float(e.face) * float(main.tuning[e.kind].speed) * 0.6 * dt
		e.x = lerpf(e.x, e.nx, 1.0 - exp(-dt * 10.0))
		if e.slam > 0.0:
			e.slam -= dt
			if e.slam <= 0.0:
				main._slam(e, main.tuning[e.kind])


## Moves and draws the second hero.
func sync(dt: float) -> void:
	if not mate.has("node"):
		return
	var g: Node3D = mate.node
	mate.tx += mate.v * dt if mate.moving or mate.dash else 0.0
	mate.v *= exp(-dt * 4.0)
	mate.x = lerpf(mate.x, mate.tx, 1.0 - exp(-dt * 14.0))
	g.position = Vector3(mate.x, 0.0, -0.03)
	g.scale.x = float(mate.face)
	g.set_accent(Color.from_string(mate.accent, Color(0, 0, 0, 0)))
	var blade: bool = String(mate.art).begins_with("katana")
	g.hold("" if blade else mate.art)
	g.hold_blade(mate.art if blade else "")
	mate.slash = maxf(0.0, mate.slash - dt)
	g.cut = 1.0 - mate.slash / main.SLASH_TIME
	g.aim = move_toward(g.aim, 1.0 if mate.aim and (not blade or mate.down) else 0.0, dt * 8.0)
	g.dash = move_toward(g.dash, 1.0 if mate.dash else 0.0, dt * 9.0)
	g.reload = mate.reload if not blade else -1.0
	if mate.down:
		g.fall(down)
		g.raised = mate.help
	elif g.fallen >= 0.0:
		g.stand_up()
	g.bitten = mate.down and main.gnawed(mate.x)
	g.helping = down and not mate.down and not mate.moving and not mate.aim and reached(mate.x, main.hero_x)
	if g.helping:
		g.scale.x = 1.0 if main.hero_x >= mate.x else -1.0
	main.gun.helping = mate.down and not down and not main.moving and main.dash_t <= 0.0 and main.gun.aim < 0.3 and reached(main.hero_x, mate.x)
	if main.gun.helping:
		main.hero_face = 1 if mate.x >= main.hero_x else -1
	g.tick(dt, mate.moving and not mate.down, (mate.x - mate.px) * mate.face)
	g.events.clear()
	mate.px = mate.x
	g.visible = not (mate.inv and int(main.play_time * 18.0) % 2 == 0)


func _mate_shot(id: String) -> void:
	if not mate.has("node") or not id in main.GUNS or String(mate.art).begins_with("katana") and not mate.down:
		return
	var g: Node3D = mate.node
	var p: Dictionary = main.tuning[id]
	g.aim_now()
	g.solve()
	g.fired()
	var mz := Vector2(mate.x + mate.face * g.muzzle.x, g.muzzle.y)
	var look: String = mate.art if String(mate.art).get_slice("_", 0) == id else id
	main.fxl.flash(mz.x, mz.y, float(mate.face), id, look)
	main.shot_voice(id, look, 0.94, -5.0)
	if p.has("chain"):
		main.elements.chain(mz.x, mz.y, float(mate.face), id, look, true)
		return
	var slope: float = main.aim_slope(mz.x, mz.y, mate.face)
	var n := int(p.get("pellets", 1))
	for i in range(n):
		main.bullets.append({"x": mate.x + mate.face * 0.2, "x0": mz.x, "y": mz.y, "base": mz.y, "slope": slope, "off": (randf() - 0.5) * 0.9 if n > 1 else 0.0, "v": mate.face * float(p.bullet_speed) * (randf_range(0.88, 1.12) if n > 1 else 1.0),
			"life": (float(p.range) + 0.7) / float(p.bullet_speed), "age": 0.0, "gun": id, "dmg": 0.0, "pierce": int(p.get("pierce", 1)), "hit": [], "fake": true, "look": look})


func _mate_slash() -> void:
	if not mate.has("node"):
		return
	mate.slash = main.SLASH_TIME
	mate.node.blade_up = not mate.node.blade_up
	main.shot_voice("katana", str(mate.art), 0.95, -5.0)
	main._arc_fx(mate.x, mate.face, mate.node.blade_up, str(mate.art))
