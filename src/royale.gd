## DEAD ROYALE on the phone: the line to the match (server/worker.js, Royale) and what this player sees of it. The server
## alone counts the match (server/royale.js); here are only the wishes of the thumbs, the own hero a moment ahead of the
## server's word, and the pictures. Numbers for both: assets/data/royale.json. Screens and the panel: src/royale_screen.gd.
extends Node

const MEDKIT := "res://assets/sprites/props/medkit.png"
const LEAN := 0.5             # how far back he leans in a slide, and what lifts his knee out of the ground then
const SLIP := 0.3
const GRIP := 0.85            # world units an infected one hauls himself up at a time
const GRAB := 0.38            # seconds a thing flies into the pocket
const Words := preload("res://src/words.gd")
const HeroCast := preload("res://src/hero_cast.gd")
const Look := preload("res://src/royale_look.gd")
enum { OFF, CALL, WAIT, PLAY, DONE }
const PULSE := 0.1              # s between two words of the server

var main: Node3D
var d: Dictionary = {}
var look := Look.new()
var state := OFF
var note := ""                 # why there is no match
var hand := false              # everybody in this match aims himself
var me := 0                    # my number in the match
var who := {}                  # number -> [name, hero, skin]
var here := 0                  # players in the hall before the start
var left := 0                  # s until the start
var place := ""
var lairs := {}                # places where the infected live, until somebody clears them
var zones := {}                # place -> 0 safe .. 3 lost
var clock := 0.0               # of the match, s
var alive := 12
var kills := 0
var armor := 0.0
var guns: Array = [null, null, null]
var slot := 0
var med := 0
var nade := 0
var heal := 0.0
var go := ""                   # on the way there
var go_cd := 0.0
var low := 0                   # 0 stands, 1 crouches, 2 lies
var hid := false
var safe := false              # nobody can hurt me yet: just come through a door or into the match
var things: Array = []         # on the ground here: [number, what, x, rarity]
var nests: Array = []
var covers: Array = []
var radio := false
var truck: Array = []
var crate: Array = []
var edge: Array = []
var people := {}               # number -> the puppet of another player
var feed: Array = []           # [text, colour, s left]
var pings := {}                # place -> [icon, s left]: all that is known of the others
var slope := 0.0               # of my own aim
var aiming := false
var table: Array = []
var pay := {}
var rank := 0
var veil := 0.0                # 0..1, the picture is dark while a passage is walked
var murk := 0.0                # how thick the infection is here
var dim := [0.0, 0.0]          # the fog of war on my left and right, 0..1
var dim_x := [0.0, 0.0]        # and the cover it begins at
var opening := 0.0             # how far I am with a chest, 0..1
var grabs: Array = []          # what flies from the ground to whoever has taken it: [what, from x, rarity, how long ago]
var _knock := 0.0
var _bow := 0.0                # a short bend for a gun on the ground
var jumps: Dictionary = {}     # what jumps out of a chest: its number -> [from where, how long ago]
var marks: Array = []          # fresh things to draw: [kind, x, s]
var lag := 0.12                # s from my thumb to the server and back, measured
var bodies: Array = []         # players who have just fallen: they lie here for a while

var _ws: WebSocketPeer
var _key := ""
var _match := ""
var _heard := 0.0
var _again := 0.0
var _asked := 0.0
var _sent: Array = []
var y := 0.0                   # my height: 0 the ground, more on a deck or a car, less in a cellar
var vy := 0.0
var climb: Array = []          # [where to, units a second] on a ladder, a lift, through a hatch
var under := 0.0               # 0..1, the cellar is shown and the street is not
var lifts := {}                # where the cage of a lift stands: its place on the lane -> height
var _jump_cd := 0.0
var _air := false
var _ypath: Array = []
var _path: Array = []          # where I was: [local s, x], to compare with what the server says about that moment
var _grip := 0.0
var _rides := {}               # the lifts somebody is in just now -> how high
var _tilt := 0.0               # of a shot the game aims for me
var _pull := 0.0               # how far the server's word is from it: made up for little by little
var _off := INF                # local s minus the clock of the match, on the quickest way
var _wob := 0.0                # how late his words come at times
var _late := 0.16              # the others are shown so many s ago: then their next place is always known already
var _ping_t := 0.0
var _pinged := 0.0
var _sent_t := 0.0
var _cd := 0.0
var _dash_t := 0.0
var _bent := false             # he lies only because there is no room to stand: he did not ask for it
var _dash_cd := 0.0
var _calm := 0.0               # s in which the server's word about my place is old news
var _mag := 0
var _shot_t := 9.0
var _flying: Array = []
var _over := false
var _pockets: Array = []       # what was chosen for the other modes: a match puts everything into the hands
var _left := {}                # who went away through a passage: he is not hiding here


func _ready() -> void:
	d = Words.tell(JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/royale.json")))


## Is the fight on the screen this match?
func on() -> bool:
	return main.game_mode == "royale" and state == PLAY


func wide() -> float:
	return float(d.wide)


## The enemies that can come, for the curtain.
func kinds() -> Array:
	return d.foes.keys()


## The parts of the game a match needs. Nobody waits for all twelve places: the one he stands in alone (`only`) has to be ready for the curtain,
## its neighbours and the rest arrive while he plays (src/packs.gd).
func parts(only := false) -> Array:
	var out: Array = main.Packs.of_foes(kinds())
	if main.Packs.data().art.has("royale"):
		out.append("royale")
	var list: Array = d.places.keys()
	if place != "":
		var near: Array = d.places[place].exits.map(func(e: Array) -> String: return e[0])
		list = [place] + near + list.filter(func(id: String) -> bool: return id != place and not id in near)
	for id in list.slice(0, 1) if only and place != "" else list:
		for k in main.Packs.of_fight(d.places[id].world):
			if not k in out:
				out.append(k)
	return out


# ---------------------------------------------------------------- the line
## Looks for a match; `own`: one in which everybody aims himself.
func seek(own: bool) -> void:
	leave()
	hand = own
	state = CALL
	note = ""
	here = 0
	left = int(d.wait)
	_match = ""
	_key = "%08x%08x" % [randi(), randi()]
	_dial()


func _dial() -> void:
	_heard = 0.0
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 18
	var nick := String(main.account.nick)
	var ask := "key=%s&hand=%d&hero=%s&skin=%s&nick=%s" % [_key, int(hand), main.meta.hero().id, main.costume(), nick.uri_encode()]
	if _match != "":
		ask += "&match=" + _match
	if _ws.connect_to_url("%s/royale?%s" % [main.coop.address(), ask]) != OK:
		_broken(Words.t("Не получилось связаться с сервером"))


## Out of the match, for good.
func leave() -> void:
	if _ws != null:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ws.send_text("bye")
		_ws.close()
	_ws = null
	state = OFF
	_clear()


func _broken(why: String) -> void:
	var fought := state == PLAY
	leave()
	note = why
	if fought and main.game_mode == "royale":
		main.mode = "royale"


func _clear() -> void:
	if not _pockets.is_empty():
		main.loadout = _pockets
		_pockets = []
	for p in people.values():
		p.node.queue_free()
	people.clear()
	things.clear()
	feed.clear()
	pings.clear()
	marks.clear()
	jumps.clear()
	grabs.clear()
	opening = 0.0
	_flying.clear()
	_left.clear()
	_no_bodies()
	truck = []
	crate = []
	edge = []


func _no_bodies() -> void:
	for p in bodies:
		p.node.queue_free()
	bodies.clear()


static func now() -> float:
	return Time.get_ticks_usec() / 1000000.0


## A word of the server with the clock `c` has come at `at`: how far behind him the others have to be shown to move evenly.
func hear(c: float, at: float) -> void:
	var o := at - c
	if _off == INF or absf(o - _off) > 2.0:
		_off = o
		_wob = 0.0
	_off = minf(o, _off + 0.0003)                   # the two clocks may drift apart a little
	_wob = maxf(o - _off, _wob * 0.985)


## The moment of the match that is shown for the others at local time `at`.
func shown(at: float) -> float:
	return at - _off - _late


## Where somebody was at `c`: between two words of the server, a little further than the last one at most.
static func along(path: Array, c: float) -> float:
	var n := path.size()
	for i in range(n - 1, 0, -1):
		if c >= path[i - 1][0] or i == 1:
			var a: Array = path[i - 1]
			var b: Array = path[i]
			return lerpf(a[1], b[1], clampf((c - a[0]) / maxf(0.001, b[0] - a[0]), 0.0, 1.0 + 0.1 / maxf(0.05, b[0] - a[0])))
	return path[0][1]


## Adds a place to a path and forgets the old ones.
static func tread(path: Array, c: float, x: float) -> void:
	path.append([c, x])
	while path.size() > 2 and path[1][0] < c - 1.0:
		path.pop_front()


func _process(dt: float) -> void:
	if state == OFF or state == DONE:
		return
	if _ws == null:                              # cut off: my hero waits, played by the server
		_asked += dt
		_again -= dt
		if _asked > 22.0:
			_broken(Words.t("Связь прервалась"))
		elif _again <= 0.0:
			_again = 2.0
			_dial()
		return
	_ws.poll()
	_heard += dt
	while _ws != null and _ws.get_available_packet_count() > 0:
		var text := _ws.get_packet().get_string_from_utf8()
		_heard = 0.0
		_asked = 0.0
		if text == "pong":
			lag = lerpf(lag, clampf(now() - _pinged, 0.02, 0.8), 0.5)
			continue
		var m = JSON.parse_string(text)
		if m is Dictionary:
			_got(m)
	if _ws == null:
		return
	_ping_t -= dt
	if _ping_t <= 0.0 and state == PLAY and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ping_t = 1.5
		_pinged = now()
		_ws.send_text("ping")
	if _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED or _heard > 7.0:
		if OS.get_environment("VESPERROT_SERVER") != "":
			print("[royale] cut: code %d, silent %.1f s" % [_ws.get_close_code(), _heard])
		_ws.close()
		_ws = null
		if state == CALL or state == WAIT:
			_broken(Words.t("Сервер не отвечает"))
		else:
			_again = 0.3


func _say(m: Dictionary) -> void:
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(m))


func _got(m: Dictionary) -> void:
	match str(m.get("t", "")):
		"hello":
			me = int(m.me)
			_match = str(m.id)
			hand = bool(m.hand)
			if state == CALL:
				state = WAIT
		"wait":
			here = int(m.n)
			left = int(m.left)
		"start":
			who.clear()
			for w in m.who:
				who[int(w[0])] = [Words.t(str(w[1])) if int(w[4]) == 1 else str(w[1]), str(w[2]), str(w[3])]
			if state == WAIT:
				_set_out()
		"s":
			if state == PLAY:
				_seen(m)
		"end":
			_results(m)
		"none", "late":
			_broken(Words.t("Матч уже закончился"))


## The match begins: the first place comes with the first word about me.
func _set_out() -> void:
	_clear()
	state = PLAY
	place = ""
	clock = 0.0
	low = 0
	hid = false
	go = ""
	_over = false
	rank = 0
	alive = int(d.players)
	kills = 0
	zones.clear()
	lairs.clear()
	for id in d.places:
		zones[id] = 0
	murk = 0.0
	_sent = []
	_off = INF
	_ping_t = 0.0


## Shows place `id`; `first`: with the curtain, the hero and the rest of a new fight.
func _enter(id: String, x: float, first: bool) -> void:
	y = 0.0
	vy = 0.0
	climb = []
	_air = false
	_ypath.clear()
	lifts.clear()
	place = id
	var world: String = d.places[id].world
	for p in people.values():
		p.node.queue_free()
	people.clear()
	marks.clear()
	jumps.clear()
	grabs.clear()
	opening = 0.0
	_flying.clear()
	_left.clear()
	_no_bodies()
	_path.clear()
	_pull = 0.0
	main.nades.clear()
	if first:
		if _pockets.is_empty():
			_pockets = main.loadout.duplicate()
		main.game_mode = "royale"
		main.Alive.broken.clear()                    # a new match: all glass is whole
		main.stage.take({})
		main.mod = ""
		main.dark = false
		main.cur_waves = []
		main.goal = "waves"
		main.goal_target = 0
		main.loadout = main.HELD.duplicate()
		main._apply_hero_skin()
		main._build_background(world)
		main._start_run()
		main.phase = "royale"
	else:
		for e in main.enemies + main.dying:
			e.node.queue_free()
		main.enemies.clear()
		main.dying.clear()
		main.bullets.clear()
		main.fxl.clear()
		main._build_background(world)
		main.sfx.play("page", 0.7)
	main.hero_x = x
	main.hero_px = x
	main.left_edge = -main.CAM_OVER
	main.cam.position.x = main.cam_goal()
	_calm = 0.0


# ---------------------------------------------------------------- the word of the server
func _seen(m: Dictionary) -> void:
	var a: Array = m.me
	var first := place == ""
	clock = float(m.c)
	alive = int(m.n)
	var x := float(a[0])
	go = str(a[15])
	if place != str(a[16]):
		_enter(str(a[16]), x, first)
	main.hp_max = float(d.hp)
	main.hp = float(a[2])
	armor = float(a[3])
	_hold(int(a[4]), a[5])
	med = int(a[6])
	nade = int(a[7])
	kills = int(a[8])
	main.kills = kills
	if float(a[9]) <= 0.0:
		main.reload_t = 0.0
	go_cd = float(a[11])
	heal = float(a[12])
	hid = int(a[13]) == 1
	safe = int(a[17]) == 1                         # a shield is drawn; he neither blinks nor flinches, nobody has hit him
	opening = float(a[19]) if a.size() > 19 else 0.0
	hear(clock, now())
	_pull = 0.0
	if _calm <= 0.0 and go == "" and not _path.is_empty():      # he speaks of the moment my thumb of `lag` s ago had reached him
		_pull = x - along(_path, now() - lag)
		if absf(_pull) > 2.5:
			main.hero_x = x
			_path.clear()
			_pull = 0.0
		elif absf(_pull) < (0.3 if _way() != 0.0 else 0.06):
			_pull = 0.0
	if a.size() > 20 and _calm <= 0.0 and go == "":
		_level(float(a[20]), a[21])
	for e in m.get("e", []):                       # first what has happened to those who are here, then who is here: the dead are not in the list any more
		if str(e[0]) != "born":
			_event(e)
	_crowd(m.get("z", []))
	_others(m.get("p", []))
	truck = m.get("k", [])
	crate = m.get("b", [])
	edge = m.get("w", [])
	if m.has("g"):
		var old := {}
		for t in things:
			old[t[0]] = true
		things = m.g
		for t in things:                           # what jumps out of a chest that has just been opened
			for q in marks:
				if q[0] == "open" and q[2] > 2.2 and not old.has(t[0]) and absf(float(t[2]) - q[1]) < 3.0 and absf(ty(t) - float(q[4])) < 0.8:
					jumps[t[0]] = [q[1], 0.0]
		nests = m.o
		radio = int(m.r) == 1
		covers = m.v
	for e in m.get("e", []):
		if str(e[0]) == "born":
			_event(e)


func _hold(s: int, list: Array) -> void:
	slot = s
	guns = list
	var g: Array = list[s]
	var id: String = g[0]
	if main.sel != id:
		main.sel = id
		_mag = int(g[2])
	if _shot_t > 0.45 or absi(_mag - int(g[2])) > 3:
		_mag = int(g[2])
	main.clip[id] = _mag
	main.ammo[id] = _mag + int(g[3]) if float(d.guns[id].ammo) > 0.0 else -1


func _crowd(list: Array) -> void:
	var there := {}
	for z in list:
		there[int(z[0])] = z
	for e in main.enemies.duplicate():
		if not there.has(e.rid):
			main.enemies.erase(e)
			e.node.queue_free()
	for e in main.enemies:
		var z: Array = there[e.rid]
		there.erase(e.rid)
		tread(e.path, clock, float(z[2]))
		tread(e.ypath, clock, float(z[6]) if z.size() > 6 else 0.0)
		e.climbs = z.size() > 7 and int(z[7]) == 1
		e.face = int(z[3])
		var hp: float = float(z[4]) / 100.0 * float(e.hpmax)
		if hp < e.hp - 0.5:
			e.flash = 0.08
			if _shot_t < 0.5 and main.meta.s.set.numbers:
				main._floater(e.x, e.y + 2.2 if not main.is_boss(e.kind) else e.y + 4.2, str(int(round(e.hp - hp))), Color(1.0, 0.9, 0.3))
			fxl_at(e.y, func() -> void: main._blood(e.x, 1.4, 4))
			main.sfx.play("hit")
		e.hp = maxf(1.0, hp)
		if int(z[5]) == 1 and not e.wind:
			e.cd = main.WINDUP
			if main.tuning[e.kind].has("slam_radius"):
				e.slam = float(main.tuning[e.kind].windup)
		elif int(z[5]) == 0 and e.wind:
			e.atk = 0.4
			e.slam = 0.0
			if main.is_boss(e.kind):
				fxl_at(e.y, func() -> void: main.fxl.slam(e.x + e.face * 1.4, 2.0))
				main.sfx.play("slam")
				main.shake = maxf(main.shake, 0.6)
		e.wind = int(z[5]) == 1
	for id in there:
		_stand(there[id])


func _stand(z: Array) -> Dictionary:
	var kind: String = z[1]
	var t: Dictionary = main.tuning[kind]
	var e: Dictionary = main._put_enemy(kind, float(z[2]), float(t.get("height", 2.4)), Color.WHITE, float(d.foes[kind].hp))
	e.merge({"rid": int(z[0]), "path": [[clock, e.x]], "y": float(z[6]) if z.size() > 6 else 0.0, "ypath": [[clock, float(z[6]) if z.size() > 6 else 0.0]], "walks": 0.0, "wind": false, "way": "", "age": 0.0, "climbs": z.size() > 7 and int(z[7]) == 1, "grip": 0, "hang": 0.0, "fell": 0.0}, true)
	e.face = int(z[3])
	e.cd = 9.0
	e.hp = maxf(1.0, float(z[4]) / 100.0 * e.hpmax)
	return e


func _others(list: Array) -> void:
	var there := {}
	for q in list:
		var id := int(q[0])
		there[id] = true
		if not people.has(id):
			marks = marks.filter(func(m: Array) -> bool: return m[0] != "lost" or m[3] != id)
			people[id] = _puppet(id, float(q[1]), float(q[10]) if q.size() > 10 else 0.0)
		var p: Dictionary = people[id]
		p.gone = 0.0
		tread(p.path, clock, float(q[1]))
		tread(p.ypath, clock, float(q[10]) if q.size() > 10 else 0.0)
		p.climb = q.size() > 11 and int(q[11]) == 1
		p.face = int(q[2])
		p.gun = str(q[3])
		if int(q[4]) < p.hp:
			p.hurt = 2.5
			if _shot_t < 0.5 and main.meta.s.set.numbers:
				main._floater(p.x, p.y + 2.9, str(int(p.hp) - int(q[4])), Color(1.0, 0.5, 0.35))
		p.hp = int(q[4])
		p.dash = int(q[5]) == 2
		p.moving = int(q[5]) == 1
		p.fire = int(q[6]) == 1
		p.low = int(q[7])
		p.open = q.size() > 9 and int(q[9]) == 1
		p.aid = q.size() > 9 and int(q[9]) == 2
		p.slope = float(q[8])
	for id in people.keys():
		if not there.has(id):
			people[id].gone += PULSE
			if people[id].gone > 0.25:
				if absf(people[id].x - main.hero_x) < float(d.sight) and go == "" and not _left.has(id):
					marks = marks.filter(func(q: Array) -> bool: return q[0] != "lost" or q[3] != id)
					marks.append(["lost", people[id].x, 3.0, id, people[id].y])       # last seen here
				people[id].node.queue_free()
				people.erase(id)


func _puppet(id: int, x: float, high := 0.0) -> Dictionary:
	var w: Array = who.get(id, ["", "vesper", ""])
	var h: Dictionary = main.coop._hero(w[1])
	var sd: Dictionary = main.tuning.skins.get(w[2], {})
	var root := HeroCast.new()
	root.setup(main.packs.look(String(sd.get("look", "")), String(h.look)), float(main.tuning.hero.height) * float(h.tall), Color(sd.dye) if sd.has("dye") else Color(0, 0, 0, 0))
	main._add_shadow(root, float(main.tuning.hero.height) * 0.5)
	main.add_child(root)
	return {"id": id, "node": root, "x": x, "px": x, "path": [[clock, x]], "y": high, "ypath": [[clock, high]], "climb": false, "face": 1, "gun": "pistol", "hp": 100, "dash": false, "moving": false, "fire": false, "open": false, "aid": false, "low": 0, "slope": 0.0, "gone": 0.0, "hurt": 0.0, "cut": 0.0, "aim_t": 0.0, "name": name_of(id)}


func name_of(id: int) -> String:
	var n: String = who.get(id, ["", "", ""])[0]
	return n if n != "" else Words.t("Ты") if id == me else Words.t("Охотник %d") % id


func _event(e: Array) -> void:
	var sfx: Node = main.sfx
	var fxl: Node2D = main.fxl
	match str(e[0]):
		"shot": _shot(e)
		"throw": _flying.append({"from": _place_of(int(e[1])), "to": float(e[2]), "t": 0.0, "y0": high_of(int(e[1])), "y1": float(e[3]) if e.size() > 3 else 0.0})
		"boom":
			fxl_at(float(e[2]) if e.size() > 2 else 0.0, func() -> void: fxl.boom(float(e[1]), 2.8))
			sfx.play("boom")
			main.shake = maxf(main.shake, 0.8)
			main.bg_pic.flare(float(e[1]), 1.0, Color(1.0, 0.6, 0.2), 14.0, 6.0, 3.0)
			if main.alive != null:
				main.alive.blast(float(e[1]))
		"crash":
			for i in range(5):
				fxl.splinters(float(e[1]) + randf_range(-0.4, 0.4), randf_range(0.4, 1.4))
			fxl.dust(float(e[1]), 0.0, 2.0)
			sfx.play("boom", 1.7, -8.0)
		"born": _born(e)
		"dead":
			for z in main.enemies.duplicate():
				if z.rid == int(e[1]):
					if _shot_t < 0.5 and main.meta.s.set.numbers and z.hp > 1.0:
						main._floater(z.x, z.y + 2.2 if not main.is_boss(z.kind) else z.y + 4.2, str(int(round(z.hp))), Color(1.0, 0.9, 0.3))
					_came(z)
					z.hp = 0.0
					fxl.base = z.y
					if z.kind != "boss":
						main._dismember(z, "shotgun" if _shot_t < 0.4 and main.sel == "shotgun" else "bullet")
					fxl.gore(z.x, 2)
					fxl.base = 0.0
					sfx.play("gore")
					sfx.play("zdie")
					main._bury()
		"left", "came":
			if int(e[1]) != me:
				if str(e[0]) == "left":
					_left[int(e[1])] = true
				else:
					_left.erase(int(e[1]))
				fxl.dust(_place_of(int(e[1])) if e.size() < 3 else float(e[2]), 0.0, 2.0)
		"hurt":
			sfx.play("hurt")
			main.gun.hurt = 1.0
			main.shake = maxf(main.shake, 0.35)
			main.buzz(40)
			if float(e[2]) >= 0.0:
				marks.append(["from", float(e[2]), 1.2])
		"burn":
			main.gun.hurt = maxf(main.gun.hurt, 0.5)
			sfx.play("steam", 1.3, -6.0)
		"healed":
			fxl.sparkle(main.hero_x, y + 1.2, Color(0.4, 1.0, 0.5))
			sfx.play("heal")
		"open":
			var x := float(e[1])
			var high := float(e[3]) if e.size() > 3 else 0.0
			marks.append(["open", x, 2.6, str(e[2]), high])
			fxl_at(high, func() -> void:
				fxl.sparkle(x, 0.8, rare(1 if str(e[2]) == "chest" else 3))
				fxl.dust(x, 0.0, 1.4))
			if absf(x - main.hero_x) < 11.0:
				sfx.play("chest")
		"took":
			var from: Array = []
			for t in things:
				if t[1] == str(e[1]) and absf(ty(t) - y) < 1.2 and (from.is_empty() or absf(float(t[2]) - main.hero_x) < absf(float(from[2]) - main.hero_x)):
					from = t
			grabs.append([str(e[1]), float(from[2]) if not from.is_empty() else main.hero_x, int(e[2]), 0.0])
			if d.guns.has(str(e[1])):
				_bow = 0.25
			sfx.play("ammo" if str(e[1]) in ["ammo", "grenade", "armor"] else "heal" if str(e[1]) == "medkit" else "rack")
			main._floater(main.hero_x, y + 3.4, thing(str(e[1])), rare(int(e[2])))
		"load":
			main.reload_d = float(e[1])
			main.reload_t = main.reload_d
		"radio":
			var text := Words.t("Радио: безопаснее всего здесь: %s") % d.places[e[4]].name
			if str(e[1]) != "":
				text = Words.t("Радио: %s, редкое оружие: %s") % [d.places[e[1]].name, thing(str(e[2]))]
				pings[str(e[1])] = ["star", 40.0]
			tell(text, Color(0.6, 1.0, 0.75), 8.0)
			sfx.play("radio")
		"noise":                                   # shots somewhere else; what is known to lie there matters more
			if str(e[1]) != place and (not pings.has(str(e[1])) or pings[str(e[1])][0] == "sound"):
				pings[str(e[1])] = ["sound", 8.0]
		"lairs":
			for id in e[1]:
				lairs[str(id)] = true
			tell(Words.t("Логова заражённых отмечены на карте"), Color(0.75, 1.0, 0.45), 7.0)
		"clear":
			lairs.erase(str(e[1]))
			tell(Words.t("Логово зачищено: %s") % d.places[e[1]].name, Color(0.6, 1.0, 0.75))
		"shut": tell(Words.t("Проход закрыт: там заражение"), Color(1.0, 0.45, 0.45))
		"zone":
			zones[str(e[1])] = int(e[2])
			var n := int(e[2])
			if n > 0:
				tell("%s: %s" % [d.places[e[1]].name, String(d.zone.names[n]).to_lower()], look.zone_color(n))
			if str(e[1]) == place and n > 0:
				sfx.play("horn", 0.8 + 0.1 * n)
				main.buzz(120)
		"event":
			var kind := str(e[1])
			pings[str(e[2])] = [{"drop": "gift", "convoy": "wings", "horde": "horde", "boss": "king", "hot": "crown"}[kind], {"drop": 60.0, "hot": 90.0}.get(kind, 40.0)]
			tell(Words.t({"drop": "Сброс припасов: %s", "convoy": "Заражённый конвой: %s", "horde": "Орда идёт сюда: %s", "boss": "Мутант вышел на охоту: %s", "hot": "Легендарный сундук: %s"}[kind]) % d.places[e[2]].name, Color(1.0, 0.82, 0.3), 6.0)
			sfx.play("horn" if kind != "boss" else "roar")
		"land":
			fxl.slam(float(e[1]), 1.6)
			sfx.play("slam")
		"bossdead": tell(Words.t("Мутант убит: %s") % name_of(int(e[2])), Color(1.0, 0.82, 0.3))
		"fell":
			var dead := int(e[1])
			var by := int(e[2])
			var line := Words.t("%s убит, убийца: %s") % [name_of(dead), name_of(by)] if by > 0 else Words.t("%s не выжил") % name_of(dead)
			tell(line, Color(0.55, 1.0, 0.6) if by == me else Color(1, 1, 1, 0.9))
			if by == me and dead != me:
				sfx.play("combo", 1.2)
				main._floater(main.hero_x, y + 3.9, Words.t("УСТРАНЁН"), Color(1.0, 0.8, 0.25))
			if people.has(dead):
				var p: Dictionary = people[dead]
				fxl_at(p.y, func() -> void: fxl.blood(p.x, 1.4, 14))
				p.node.rotation.z = 0.0
				sfx.play("fall")
				people.erase(dead)
				p.t = 0.0
				p.node.stance = 0
				p.node.fall(true)
				bodies.append(p)
			if dead == me:
				main.gun.fall(true)
				sfx.play("lose")


func tell(text: String, col: Color, time := 4.5) -> void:
	feed.push_front([text, col, time])
	if feed.size() > 2:
		feed.pop_back()


func thing(id: String) -> String:
	return Words.t({"ammo": "Патроны", "armor": "Броня", "medkit": "Аптечка", "grenade": "Граната", "chest": "Сундук", "vault": "Редкий сундук", "supply": "Сундук с парашюта", "legend": "Легендарный сундук"}.get(id, main.ITEM_NAMES.get(id, id)))


func rare(q: int) -> Color:
	return Color(String(d.rare[clampi(q, 0, 3)].col))


func _place_of(id: int) -> float:
	return main.hero_x if id == me else float(people[id].x) if people.has(id) else float(main.hero_x)


## Somebody comes out of the ground, a door, a nest, a passage or down from a roof.
func _born(e: Array) -> void:
	var x := float(e[3])
	var how := str(e[4])
	for z in main.enemies:
		if z.rid == int(e[1]):
			z.way = how
			z.age = 0.0
			_come(z, 0.0001)
	marks.append([how, x, 1.6])
	if main.alive != null:
		main.alive.risen(x)
	if absf(x - main.hero_x) < 12.0:
		main.sfx.play("growl" if main.sfx.has("growl") else "wave", 1.0, -6.0)
	if how == "nest":
		main.fxl.gore(x, 2)
		main.sfx.play("splash", 1.2, -9.0)
	if how == "door":
		main.sfx.play("hit", 0.6, -4.0)
		for i in range(4):
			main.fxl.splinters(x + randf_range(-0.4, 0.4), randf_range(0.6, 2.2))


# ---------------------------------------------------------------- shots
func _shot(e: Array) -> void:
	var id := int(e[1])
	var x := _place_of(id)
	for h in e[6]:                                 # where it went in
		for z in main.enemies:
			if z.rid == int(h[0]):
				main.fxl.strike(z.x - int(e[3]) * 0.3, z.y + 1.5, float(e[3]), str(e[2]))
				if int(h[1]) == 1 and id == me:
					main._floater(z.x, z.y + 3.3, Words.t("В ГОЛОВУ!"), Color(1.0, 0.45, 0.3))
		if people.has(int(h[0])):
			fxl_at(people[int(h[0])].y, func() -> void: main.fxl.blood(people[int(h[0])].x, 1.5, 6, float(e[3])))
			if int(h[1]) == 1 and id == me:
				main._floater(people[int(h[0])].x, people[int(h[0])].y + 3.3, Words.t("В ГОЛОВУ!"), Color(1.0, 0.45, 0.3))
		if int(h[0]) == me:
			fxl_at(y, func() -> void: main.fxl.blood(main.hero_x, 1.5, 6, float(e[3])))
	if id == me or not people.has(id):
		return
	var p: Dictionary = people[id]
	p.aim_t = 0.6
	if str(e[2]) == "katana":
		p.cut = main.SLASH_TIME
		p.node.blade_up = not p.node.blade_up
		main._arc_fx(p.x, int(e[3]), p.node.blade_up, "katana", p.low, p.y)
		main.shot_voice("katana", "katana", 0.95, -4.0)
		return
	p.node.hold(str(e[2]))
	p.node.aim_now()
	p.node.solve()
	p.node.fired()
	_round(x, int(e[3]), Vector2(x + int(e[3]) * p.node.muzzle.x, p.y + p.node.muzzle.y), float(e[5]), str(e[2]), str(e[2]), float(e[4]))
	main.shot_voice(str(e[2]), str(e[2]), 0.95, -4.0)


## The flight of a round that has already been decided.
func _round(x: float, face: int, mz: Vector2, s: float, id: String, art: String, far: float) -> void:
	main.fxl.flash(mz.x, mz.y, float(face), id, art)
	if main.alive != null:
		main.alive.shot(x, face, mz.y, s, far, float(d.guns[id].range), maxf(1.0, float(main.tuning[id].get("bullet_speed", 60.0))))
	if id == "tesla":
		main.fxl.bolt(mz, Vector2(x + face * maxf(far, 1.4), maxf(cellar_floor() + 0.1, mz.y + s * far)), art)
		return
	var t: Dictionary = main.tuning[id]
	var n := int(t.get("pellets", 1))
	for i in range(n):
		var v := float(t.bullet_speed) * (randf_range(0.88, 1.12) if n > 1 else 1.0)
		main.bullets.append({"x": x + face * 0.2, "x0": mz.x, "y": mz.y, "base": mz.y, "slope": s, "off": (randf() - 0.5) * 0.9 if n > 1 else 0.0, "v": face * v, "life": maxf(0.05, far / v), "age": 0.0, "gun": id, "dmg": 0.0,
			"pierce": 1, "hit": main.enemies.duplicate(), "fake": true, "look": art, "floor": cellar_floor()})


## What a round from here would meet: [way, slope]. The same sum as Match.shoot on the server.
func ray(face: int, own: bool) -> Array:
	var w: Dictionary = d.guns[main.sel]
	var from := float(d.body.muzzle[low])
	var line: Array = []
	for e in main.enemies:
		line.append([(e.x - main.hero_x) * face, float(d.foes[e.kind].tall), 0.8 if e.hpmax > 100.0 else 0.45, true, e.y - y])
	for p in people.values():
		line.append([(p.x - main.hero_x) * face, float(d.body.tall[p.low]), 0.45, true, p.y - y])
	for x in nests:
		line.append([(float(x) - main.hero_x) * face, 2.2, 0.8, true, -y])
	if not truck.is_empty():
		line.append([(float(truck[0]) - main.hero_x) * face, 3.4, 2.4, true, -y])
	for x in covers:
		line.append([(float(x) - main.hero_x) * face, float(d.cover.tall), float(d.cover.wide), false, -y])
	line.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var s := slope if own else 0.0
	if not own:
		for q in line:
			if q[3] and q[0] > 0.0 and q[0] < float(w.range):
				var up: float = (q[4] + q[1] * 0.62 - from) / maxf(0.8, q[0])
				if absf(up) > float(d.aim.steep) or blocked(face, from, up, q[0]) < q[0]:
					continue
				s = up
				break
	var far := blocked(face, from, s, float(w.range))
	for q in line:
		if q[0] < (0.1 if not q[3] else -q[2]) or q[0] - q[2] > far:
			continue
		var high: float = from + s * maxf(0.0, q[0]) - q[4]
		if high >= 0.0 and high <= q[1]:
			return [maxf(0.3, q[0] - (q[2] if not q[3] else 0.0)), s]
	return [minf(far, (from + y - cellar_floor()) / -s) if s < 0.0 else far, s]


# ---------------------------------------------------------------- a step of the fight
## The height a thing on the ground lies at.
static func ty(t: Array) -> float:
	return float(t[4]) if t.size() > 4 else 0.0


## Effects that stand on a floor of the height `at`.
func fxl_at(at: float, what: Callable) -> void:
	main.fxl.on_floor(at, what)


func high_of(id: int) -> float:
	return y if id == me else float(people[id].y) if people.has(id) else 0.0


## How far the picture goes with me: a little up to a roof, all the way down into a cellar.
## Where my own soles are drawn.
func high() -> float:
	return (y if climb.is_empty() else ride(main.hero_x, y)) + slip_of(_dash_t > 0.0, main.gun)


func view_up() -> float:
	return y * 0.5 if y >= 0.0 else y * 0.93


## What leads up or down at x: "ladder", "lift" or "hatch".
func stair_by(x: float) -> String:
	for f in _floors():
		if f.has("by") and absf(float(f.way) - x) < 1.2:
			return f.by
	return "ladder"


## How far it is from my soles to the upper end of the ladder at x.
func _crest(x: float, at: float) -> float:
	for f in _floors():
		if f.has("by") and absf(float(f.way) - x) < 1.2:
			return maxf(0.0, maxf(0.0, float(f.y)) - at)
	return 0.0


## Where a cage stands on its way: it sets off and stops softly, and whoever is in it with it.
func ride(x: float, at: float) -> float:
	var f := lift_at(x)
	if f.is_empty() or at <= 0.0 or at >= float(f.y):
		return at
	var k: float = at / float(f.y)
	return float(f.y) * (k - 0.6 * sin(TAU * k) / TAU)


## A slide is on one hip, leaning back.
func lean_of(face: int, slides: bool, cast: Node3D) -> float:
	return LEAN * face if slides and not cast.sheets.has("leap") else 0.0


## How much higher than his place he is drawn.
func slip_of(slides: bool, cast: Node3D) -> float:
	return SLIP if slides and not cast.sheets.has("leap") else 0.0


func _floors() -> Array:
	return d.places[place].get("floors", []) if place != "" else []


## The cellar at x, or nothing.
func cellar(x: float) -> Dictionary:
	for f in _floors():
		if float(f.y) < 0.0 and absf(x - float(f.x)) < float(f.w) * 0.5 + 1.0:
			return f
	return {}


## Where a round that goes down ends for me.
func cellar_floor() -> float:
	if y < -0.6:
		for f in _floors():
			if float(f.y) < 0.0:
				return float(f.y)
	return 0.0


## The same sums as in server/royale.js: support, stair, barred, crammed, blocked, rise.
func support(x: float, from: float) -> float:
	var best := -99.0 if from < -0.6 else 0.0
	for f in _floors():
		var high := float(f.y)
		if absf(x - float(f.x)) <= float(f.w) * 0.5 and high <= from + 0.06 and (from < -0.6) == (high < 0.0) and high > best:
			best = high
	return best if best > -50.0 else cellar_floor()


func stair() -> Array:
	for f in _floors():
		if f.has("by") and absf(float(f.way) - main.hero_x) < float(d.climb.reach) and (absf(y) < 0.3 or absf(float(f.y) - y) < 0.3):
			return [f, float(f.y) if absf(y) < 0.3 else 0.0]
	return []


func lift_at(x: float) -> Dictionary:
	for f in _floors():
		if f.get("by", "") == "lift" and absf(float(f.way) - x) < 1.2:
			return f
	return {}


func _cage(x: float, at: float) -> void:
	var f := lift_at(x)
	if not f.is_empty():
		_rides[f.way] = at


func _mount(s: Array) -> void:
	if s.is_empty():
		return
	climb = [s[1], float(d.climb[s[0].by])]
	main.hero_x = float(s[0].way)
	low = 0
	if s[0].by == "lift":
		main.sfx.play("steam", 0.7, -8.0)
	_calm = maxf(_calm, absf(climb[0] - y) / climb[1] + lag * 2.0)


func barred(to: float) -> float:
	if y > 2.0 or y < -0.6:
		return to
	var x: float = main.hero_x
	for b in d.places[place].get("bars", []):
		var w := float(d.bar.wide[b[1]])
		var s := signf(to - x)
		if (y >= float(d.bar.over)) if b[1] == "low" else (_dash_t > 0.0 or low == 2):
			continue
		if (float(b[0]) - x) * s >= w - 0.001 and (float(b[0]) - to) * s < w:
			return float(b[0]) - s * w
	return to


## The move that what stands close before me asks for: "jump", "slide" or "". Its button calls to be pressed.
func asks() -> String:
	if place == "" or absf(y) >= 0.3 or main.hp <= 0.0 or not climb.is_empty() or _dash_t > 0.0:
		return ""
	for b in d.places[place].get("bars", []):
		var gap: float = (float(b[0]) - main.hero_x) * float(main.hero_face)
		if gap > 0.0 and gap < float(d.bar.wide[b[1]]) + 1.6:
			return look.MOVES[b[1]]
	for f in _floors():                            # up onto a car or boxes, if there is no way up but a jump
		if not f.has("by") and float(f.y) > 0.3 and float(f.y) < 2.0:
			var gap: float = (float(f.x) - main.hero_x) * float(main.hero_face)
			if gap > 0.0 and gap < float(f.w) * 0.5 + 1.2:
				return "jump"
	return ""


func crammed() -> bool:
	if absf(y) >= 0.3 or place == "":
		return false
	for b in d.places[place].get("bars", []):
		if b[1] == "high" and absf(float(b[0]) - main.hero_x) < float(d.bar.wide.high) - 0.01:
			return true
	return false


## Under a pipe: whoever did not lie down himself slides on until he is through, and then he stands again.
func squeeze() -> void:
	if crammed():
		if low < 2:
			_bent = true
			low = 2
		if _bent and climb.is_empty():
			_dash_t = maxf(_dash_t, 0.05)
			_calm = maxf(_calm, 0.05 + lag * 2.0)
	elif _bent:
		_bent = false
		low = 0


func blocked(face: int, from: float, s: float, gap: float) -> float:
	var far := gap
	var pit := cellar(main.hero_x) if y < -0.6 else {}
	if not pit.is_empty():                         # the wall of a cellar
		far = minf(far, float(pit.x) + face * float(pit.w) * 0.5 - main.hero_x if face > 0 else main.hero_x - float(pit.x) + float(pit.w) * 0.5)
	for f in _floors():
		var h := float(f.y) - y
		if float(f.y) < float(d.climb.solid) or s == 0.0:
			continue
		var g := (h - from) / s
		if g > 0.0 and g < far and absf(main.hero_x + face * g - float(f.x)) < float(f.w) * 0.5:
			far = g
	return far


## Can q on another floor be shot at from here?
func clear(q: Dictionary) -> bool:
	var from := float(d.body.muzzle[low])
	var gap := absf(q.x - main.hero_x)
	var s: float = (q.y - y + 1.3 - from) / maxf(0.8, gap)
	return absf(s) <= float(d.aim.steep) and blocked(1 if q.x >= main.hero_x else -1, from, s, gap) >= gap


func _rise(dt: float) -> void:
	if not climb.is_empty():
		y = move_toward(y, climb[0], climb[1] * dt)
		_cage(main.hero_x, y)
		_grips(dt)
		if y == climb[0]:
			if not lift_at(main.hero_x).is_empty():
				_clank()
			climb = []
		return
	var s := support(main.hero_x, y)
	if vy > 0.0 or y > s + 0.01:
		var v := vy
		vy -= float(d.jump.g) * dt
		y += (v + vy) * 0.5 * dt
		_air = true
		if vy <= 0.0 and y <= s:
			y = s
			vy = 0.0
	else:
		y = s
		vy = 0.0
	if vy == 0.0 and _air:
		_air = false
		main.sfx.play("fall", 1.6, -9.0)
		fxl_at(y, func() -> void:
			for i in range(3):
				main.fxl.dust(main.hero_x + randf_range(-0.4, 0.4), randf_range(-1.0, 1.0), 1.0))


## Hands and boots on the rungs are heard.
func _grips(dt: float) -> void:
	if climb[1] > float(d.climb.hatch) + 0.1:
		return
	_grip += climb[1] * dt
	if _grip > main.gun.RUNGS * 0.5:
		_grip = 0.0
		main.sfx.play("rack", randf_range(0.75, 0.95), -13.0)


## The cage of a lift stops hard: sparks from its rails, a jolt in the knees.
func _clank() -> void:
	main.sfx.play("rack", 0.55, -4.0)
	main.shake = maxf(main.shake, 0.12)
	main.gun.settle()
	fxl_at(y, func() -> void:
		for s in [-1.0, 1.0]:
			main.fxl.dust(main.hero_x + s * 0.9, s, 1.0))


## The server's word about my height: small things are left to my own sum, a real difference is his.
func _level(high: float, to: Variant) -> void:
	if to != null:
		if climb.is_empty():
			y = high
			climb = [float(to), float(d.climb[(stair_by(main.hero_x))])]
		return
	if _ypath.is_empty():
		y = high
	elif absf(high - along(_ypath, now() - lag)) > 0.9 and vy == 0.0 and climb.is_empty():
		y = high
		_ypath.clear()


func _slow() -> float:
	return float(d.guns[main.sel].get("slow", 1.0)) * (0.45 if heal > 0.0 else 1.0)


func _way() -> float:
	return signf(main.axis()) if absf(main.axis()) > 0.1 and main.mode == "play" and main.hp > 0.0 and go == "" else 0.0


## I have this gun already, no worse than that one and with as many rounds as I can carry: nothing to take.
func stocked(kind: String, q: int) -> bool:
	var most := float(d.guns[kind].ammo) * 2.0
	return most > 0.0 and guns.any(func(g: Variant) -> bool: return g is Array and String(g[0]) == kind and int(g[1]) >= q and float(g[3]) >= most)


## What can be done where I stand: [[wish, words, picture], ...], the nearest use first.
func acts() -> Array:
	var out: Array = []
	if main.hp <= 0.0 or go != "" or place == "" or opening > 0.0 or not climb.is_empty():
		return out
	var near: Array = []
	for t in things:
		if (d.chests.has(t[1]) or d.guns.has(t[1]) and not stocked(String(t[1]), int(t[3]))) and absf(float(t[2]) - main.hero_x) < 1.4 and absf(ty(t) - y) < 0.8 and (near.is_empty() or absf(float(t[2]) - main.hero_x) < absf(float(near[2]) - main.hero_x)):
			near = t
	if not near.is_empty():
		if d.chests.has(near[1]):
			out.append(["take", Words.t("ОТКРЫТЬ СУНДУК"), "", rare(1 if near[1] == "chest" else 3)])
		else:
			out.append(["take", Words.t("ВЗЯТЬ: %s") % thing(near[1]), String(near[1]), rare(int(near[3]))])
	var p: Dictionary = d.places[place]
	var s := stair()
	if not s.is_empty() and vy == 0.0:
		var up: bool = s[1] > y
		out.append(["climb", Words.t("ЛИФТ") if s[0].by == "lift" else Words.t("НАВЕРХ") if up else Words.t("В ПОДВАЛ") if s[1] < -0.6 else Words.t("ВНИЗ"), "up" if up else "down", Color(0.75, 0.9, 1.0)])
	if absf(y) > 0.3:
		return out.slice(0, 2)
	for e in p.exits:
		if absf(float(e[1]) - main.hero_x) < float(d.pass.reach):
			var shut: bool = zones.get(e[0], 0) > 2
			out.append(["go", Words.t("ЗАКРЫТО") if shut else d.places[e[0]].name if go_cd <= 0.0 else "%d" % ceili(go_cd), "", look.zone_color(zones.get(e[0], 0))])
	if radio and absf(float(p.radio) - main.hero_x) < 1.6:
		out.append(["radio", Words.t("ВКЛЮЧИТЬ РАДИО"), "", Color(0.6, 1.0, 0.75)])
	for x in p.hide:
		if absf(float(x) - main.hero_x) < float(d.hide.reach):
			out.append(["hide", Words.t("ВЫЙТИ") if hid else Words.t("СПРЯТАТЬСЯ"), "", Color(0.7, 0.8, 1.0)])
	return out.slice(0, 2)


func _wishes() -> void:
	var ui: Control = main.ui
	for i in range(3):
		if ui.consume("rslot%d" % i) or Input.is_physical_key_pressed(KEY_1 + i) and i != slot:
			if i == slot:
				_say({"a": "load"})
			elif guns[i] != null:
				_say({"a": "slot", "v": i})
				main.sfx.play("rack", 1.2, -4.0)
	if ui.consume("rmed"):
		_say({"a": "med"})
	if ui.consume("rnade"):
		_say({"a": "nade"})
		main.sfx.play("nade_throw")
	for k in [1, 2]:
		if ui.consume("rlow%d" % k):
			low = 0 if low == k else k
			_bent = false
			main.sfx.play("fall" if low == 2 else "wear", 1.3, -6.0)
	var can := acts()
	for i in range(2):
		if ui.consume("ract%d" % i) and i < can.size():
			_say({"a": can[i][0]})
			if can[i][0] == "climb":
				_mount(stair())
			main.sfx.play({"go": "page", "hide": "wear", "climb": "wear"}.get(can[i][0], "click"), 0.9, -3.0)
	if (ui.consume("rjump") or Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)) and _jump_cd <= 0.0 and vy == 0.0 and _dash_t <= 0.0 and climb.is_empty() and not crammed():
		_say({"a": "jump"})
		vy = float(d.jump.v)
		_jump_cd = float(d.jump.every)
		_calm = maxf(_calm, 0.75 + lag * 2.0)
		low = 0
		main.sfx.play("wear", 1.5, -2.0)
		fxl_at(y, func() -> void: main.fxl.dust(main.hero_x, 0.0, 1.2))
	if (ui.consume("rdash") or Input.is_physical_key_pressed(KEY_K)) and _dash_cd <= 0.0 and vy == 0.0 and climb.is_empty():
		_say({"a": "dash"})
		_dash_cd = float(d.dash.every)
		_dash_t = float(d.dash.time)
		_calm = _dash_t + lag * 2.0
		low = 0
		if _way() != 0.0:
			main.hero_face = int(_way())
		main.sfx.play("dash", 0.75)


## Called by main.step for every step of this mode.
func step(dt: float) -> void:
	if place == "":
		return
	veil = move_toward(veil, 1.0 if go != "" else 0.0, dt * (1.6 if go != "" else 3.0))
	murk = move_toward(murk, [0.0, 0.18, 0.62, 1.0][zones.get(place, 0)], dt * 0.25)
	main.play_time += dt
	clock += dt
	for f in feed:
		f[2] -= dt
	feed = feed.filter(func(f: Array) -> bool: return f[2] > 0.0)
	for k in pings.keys():
		pings[k][1] -= dt
		if pings[k][1] <= 0.0:
			pings.erase(k)
	for q in marks:
		q[2] -= dt
	marks = marks.filter(func(q: Array) -> bool: return q[2] > 0.0)
	for id in jumps.keys():
		jumps[id][1] += dt
		if jumps[id][1] > 0.6:
			jumps.erase(id)
	_cd = maxf(0.0, _cd - dt)
	_dash_cd = maxf(0.0, _dash_cd - dt)
	_dash_t = maxf(0.0, _dash_t - dt)
	_calm = maxf(0.0, _calm - dt)
	_jump_cd = maxf(0.0, _jump_cd - dt)
	go_cd = maxf(0.0, go_cd - dt)
	_shot_t += dt
	main.idle_t += dt
	main.inv = maxf(0.0, main.inv - dt)
	main.reload_t = maxf(0.0, main.reload_t - dt)
	main.dash_t = _dash_t
	main.dash_cd = _dash_cd
	var live: bool = main.hp > 0.0 and main.mode == "play"
	if live:
		_wishes()
	var way := _way() if live else 0.0
	var fire := false
	aiming = false
	if live:
		if hand:
			var aim: Array = main.ui.screens.royal.thumb()        # [held, side, slope, fires]
			aiming = aim[0]
			fire = aim[3]
			if aiming:
				slope = aim[2]
				main.idle_t = 0.0
		else:
			fire = main.fire_held()
			aiming = fire
	main.moving = way != 0.0 and _dash_t <= 0.0
	if vy != 0.0:
		low = 0
	else:
		squeeze()
	if not climb.is_empty():
		main.moving = false
	elif _dash_t > 0.0:
		main.hero_x = barred(main.hero_x + main.hero_face * float(d.dash.speed) * dt)
		fxl_at(y, func() -> void:
			main.fxl.dust(main.hero_x - main.hero_face * 0.3, float(main.hero_face), 1.1))
	elif way != 0.0:
		main.hero_face = int(way)
		main.hero_x = barred(main.hero_x + way * float(d.speed) * float(d.body.speed[low]) * _slow() * dt)
	var some := _pull * (1.0 - exp(-dt * 7.0))      # evenly, not in jumps
	_pull -= some
	main.hero_x += some
	for q in _path:
		q[1] += some
	main.hero_x = clampf(main.hero_x, 0.6, wide() - 0.6)
	var pit := cellar(main.hero_x) if y < -0.6 else {}
	if not pit.is_empty():
		main.hero_x = clampf(main.hero_x, float(pit.x) - float(pit.w) * 0.5 + 0.6, float(pit.x) + float(pit.w) * 0.5 - 0.6)
	_rise(dt)
	tread(_ypath, now(), y)
	under = move_toward(under, 1.0 if y < -0.6 else 0.0, dt * 4.0)
	tread(_path, now(), main.hero_x)
	_late = move_toward(_late, clampf(0.12 + _wob, 0.13, 0.4), dt * 0.1)
	var side := 0
	if hand and aiming:
		side = main.ui.screens.royal.thumb()[1]
		if _dash_t <= 0.0:                         # a slide goes on the way it began
			main.hero_face = side
	elif fire and _dash_t <= 0.0:
		var near := _nearest()
		if near != 0:
			main.hero_face = near
	if fire and _dash_t <= 0.0 and climb.is_empty() and _cd <= 0.0 and main.reload_t <= 0.0:
		_fire()
	_talk(int(way), fire, side, dt)
	_bow = maxf(0.0, _bow - dt)
	for q in grabs:
		q[3] += dt
	grabs = grabs.filter(func(q: Array) -> bool: return q[3] < GRAB)
	if opening > 0.0:                              # between two words it goes on by itself
		opening = 0.0 if way != 0.0 or fire or _dash_t > 0.0 else minf(1.0, opening + dt / float(d.open))
		_knock += dt
		if _knock > 0.24 and opening > 0.0:
			_knock = 0.0
			main.sfx.play("rack", randf_range(0.7, 0.9), -8.0)
			fxl_at(y, func() -> void: main.fxl.dust(main.hero_x + main.hero_face * 0.7, 0.0, 0.6))
	main.gun.stance = 1 if _dash_t > 0.0 else low
	main.gun.air = 0.12 if vy > 0.0 else 0.62 if vy < 0.0 else 0.0
	main.gun.climb = not climb.is_empty() and lift_at(main.hero_x).is_empty()
	if main.gun.climb:
		main.gun.phase = fposmod(y * 0.6, 1.0)
		main.gun.crest = _crest(main.hero_x, y)
	main.gun.slide = _dash_t > 0.0
	main.gun.set_ground(0.0 if main.gun.climb and under < 0.5 and y < 0.0 else -100.0)
	main.gun.tilt = clampf(atan(slope if hand else _tilt), -0.7, 0.6) if aiming else 0.0
	var patch: bool = heal > 0.0 and way == 0.0 and not fire and _dash_t <= 0.0 and opening <= 0.0      # sees to his wounds on one knee
	main.gun.busy = opening > 0.0 or _bow > 0.0 or patch
	main.gun.aid = MEDKIT if patch else ""
	_crowd_step(dt)
	_people_step(dt)
	_lifts_step(dt)
	_flights(dt)
	main._bullets_update(dt)
	main._fx_update(dt)


func _nearest() -> int:
	var best := float(d.sight)
	var out := 0
	for q in main.enemies + people.values():
		if absf(q.x - main.hero_x) < best and (absf(q.y - y) < 1.0 or clear(q)):
			best = absf(q.x - main.hero_x)
			out = 1 if q.x >= main.hero_x else -1
	return out


## My own shot is seen at once; whether it hits, the server says.
func _fire() -> void:
	var id: String = main.sel
	var w: Dictionary = d.guns[id]
	if float(w.mag) > 0.0 and _mag <= 0:
		return
	_cd = 1.0 / float(w.rate)
	_shot_t = 0.0
	main.idle_t = 0.0
	var art: String = main.skin.get(id, id)
	main.shot_voice(id, art)
	if id == "katana":
		main.slash_fx = main.SLASH_TIME
		main.gun.blade_up = not main.gun.blade_up
		main._arc_fx(main.hero_x, main.hero_face, main.gun.blade_up, art, low, y)
		return
	_mag -= 1
	main.clip[id] = _mag
	var hit := ray(main.hero_face, hand)
	_tilt = hit[1]
	if not hand:
		main.gun.tilt = clampf(atan(_tilt), -0.7, 0.6)
	main._dress_gun()
	main.gun.aim_now()
	main.gun.solve()
	main.gun.fired()
	_round(main.hero_x, main.hero_face, Vector2(main.hero_x + main.hero_face * main.gun.muzzle.x, y + main.gun.muzzle.y), hit[1], id, art, hit[0])
	fxl_at(y, func() -> void: main.fxl.brass(main.hero_x + main.hero_face * main.gun.eject.x, main.gun.eject.y, float(main.hero_face), main.gun.g.case))
	main.shake = maxf(main.shake, 0.3 if id == "shotgun" else 0.1)


## Tells the server what the thumbs want: at once when it changes, else once a second.
func _talk(way: int, fire: bool, side: int, dt: float) -> void:
	_sent_t += dt
	var now := [way, int(fire), 0 if _bent else low, side, snappedf(slope, 0.04) if side != 0 else 0.0]
	var turned := _sent.is_empty() or now.slice(0, 4) != _sent.slice(0, 4)
	if turned and _sent_t > 0.04 or _sent_t > 1.0 or not _sent.is_empty() and now[4] != _sent[4] and _sent_t > 0.1:
		_sent = now
		_sent_t = 0.0
		_say({"i": now})


func _crowd_step(dt: float) -> void:
	var c := shown(now())
	for e in main.enemies:
		var x := along(e.path, c)
		var stood: float = e.y
		e.walks = 0.18 if absf(x - e.x) > dt * 0.2 else maxf(0.0, e.walks - dt)      # his gait does not break off between two words
		e.moving = e.walks > 0.0
		e.x = x
		e.y = along(e.ypath, c)
		e.node.visible = (e.y < -0.6) == (under > 0.5)        # through the ceiling nobody is seen
		if e.way == "":
			_scramble(e, (e.y - stood) / maxf(dt, 0.001), dt)
		e.flash = maxf(0.0, e.flash - dt)
		e.slam = maxf(0.0, e.slam - dt)
		e.cd = maxf(0.0, e.cd - dt) if e.wind else 9.0
		if e.way != "":
			_come(e, dt)


## An infected one on a ladder hauls himself up grip by grip and hangs from one arm, then from the other; whoever steps
## off a roof falls, and the ground knocks him flat for a moment.
func _scramble(e: Dictionary, speed: float, dt: float) -> void:
	var rig: Node3D = e.node
	var on: bool = e.climbs and lift_at(e.x).is_empty()
	e.hang = move_toward(e.hang, 1.0 if on else 0.0, dt * 6.0)
	if e.hang > 0.0:
		var k: float = e.y / GRIP
		var n := floori(k)
		if on and n != e.grip:
			e.grip = n
			rig.strike = 0.0
			if absf(e.x - main.hero_x) < 6.0:
				main.sfx.play("rack", 0.6, -18.0)
		e.lift = (n + smoothstep(0.3, 0.9, k - n) - k) * GRIP * e.hang
		rig.rotation.z = (0.11 if n % 2 == 0 else -0.11) * e.hang * (1.0 - 0.5 * smoothstep(0.3, 0.9, k - n))
		if e.hang == 0.0 or not on and e.hang < 0.05:
			e.lift = 0.0
			rig.rotation.z = 0.0
	if e.climbs and not on:
		_cage(e.x, e.y)
	if speed < -4.5 and not e.climbs:
		e.fell = -1.0
	elif e.fell < 0.0:
		e.fell = 0.3
		fxl_at(e.y, func() -> void:
			for i in range(3):
				main.fxl.dust(e.x + randf_range(-0.5, 0.5), randf_range(-1.0, 1.0), 1.1))
	elif e.fell > 0.0:
		e.fell = maxf(0.0, e.fell - dt)
		rig.scale.y = 1.0 - 0.28 * sin(e.fell / 0.3 * PI)


## The cages of the lifts: with whoever rides them, else to the floor of whoever stands near.
func _lifts_step(dt: float) -> void:
	for f in _floors():
		if f.get("by", "") != "lift":
			continue
		var from := float(lifts.get(f.way, 0.0))
		if _rides.has(f.way):
			lifts[f.way] = ride(float(f.way), _rides[f.way])
		elif absf(main.hero_x - float(f.way)) < 5.0 and y > -0.6:
			lifts[f.way] = move_toward(from, float(f.y) if y > float(f.y) - 0.4 else 0.0, dt * 6.0)
	_rides.clear()


## The first second of whoever climbs out of a hole, breaks through a door, drops from a roof, leaps from a nest or
## walks in through a passage. Nobody ever comes out of thin air.
func _come(e: Dictionary, dt: float) -> void:
	var was: float = e.age
	var rig: Node3D = e.node
	var tall := float(d.foes[e.kind].tall)
	e.age = was + dt
	var k: float = e.age / float(d.director.rise[e.way])
	if k >= 1.0:
		_came(e)
		return
	var lit := 1.0
	var size := 1.0
	var flat := 1.0
	match e.way:
		"hole":                                    # one heave to the chest, a rest on the elbows, the second heave
			e.lift = -tall * (1.0 - 0.5 * smoothstep(0.0, 0.35, k) - 0.5 * smoothstep(0.55, 0.95, k))
			rig.set_ground(-0.06)
			for at in [0.0, 0.55]:
				if was / float(d.director.rise.hole) <= at and k > at:
					rig.strike = 0.0
					for i in range(4):
						main.fxl.dust(e.x + randf_range(-0.6, 0.6), randf_range(-1.0, 1.0), 1.3)
		"roof":
			var u := minf(1.0, k / 0.5)
			e.lift = 6.4 * (1.0 - u * u)
			flat = 1.0 if u < 1.0 else 1.0 - 0.32 * sin((k - 0.5) / 0.5 * PI)
			if u < 1.0:
				rig.strike = 0.0
			elif was / float(d.director.rise.roof) < 0.5:
				var near := absf(e.x - main.hero_x) < 9.0
				fxl_at(e.y, func() -> void: main.fxl.slam(e.x, 2.2 if e.kind == "boss" else 1.1))
				if near:
					main.sfx.play("slam", 1.0 if e.kind == "boss" else 1.5, 0.0 if e.kind == "boss" else -9.0)
					main.shake = maxf(main.shake, 0.7 if e.kind == "boss" else 0.18)
		"nest":
			size = lerpf(0.35, 1.0, smoothstep(0.0, 0.7, k))
			e.lift = sin(minf(1.0, k / 0.8) * PI) * 0.9 + 0.5 * (1.0 - minf(1.0, k / 0.8))
			lit = lerpf(0.4, 1.0, k)
		_:                                         # out of the dark behind a door or a passage, towards us
			size = lerpf(0.72, 1.0, smoothstep(0.0, 1.0, k))
			e.lift = 0.3 * (1.0 - smoothstep(0.0, 1.0, k))
			lit = smoothstep(-0.05, 0.8, k)
			e.moving = true
			rig.phase = fposmod(rig.phase + dt * 1.1, 1.0)
	rig.scale.y = size * flat
	rig.squeeze = size
	rig.set_tint(Color(e.tone.r * lit, e.tone.g * lit, e.tone.b * lit, e.tone.a))
	var q: Node3D = rig.get_meta("shadow")
	q.visible = e.way != "hole"
	q.position.y = 0.02 - float(e.lift) / rig.scale.y


## He is here: an ordinary monster from now on.
func _came(e: Dictionary) -> void:
	e.way = ""
	e.lift = 0.0
	e.node.scale.y = 1.0
	e.node.squeeze = 1.0
	e.node.set_ground(-100.0)
	e.node.set_tint(e.tone)
	e.node.get_meta("shadow").visible = true
	e.node.get_meta("shadow").position.y = 0.02


## Down behind a cover I do not see past it (the server does not tell me either).
func behind(side: float) -> float:
	var best := INF
	if absf(y) > 0.8:
		return best
	for x in covers:
		var off := (float(x) - float(main.hero_x)) * side
		if low > 0 and off > 0.0 and off < float(d.cover.veil):
			best = minf(best, off)
	return best


## Nobody past my cover can see me, or I sit in a hiding place.
func unseen() -> bool:
	return hid or (_shot_t > float(d.body.loud) and (behind(-1.0) < INF or behind(1.0) < INF))


func _people_step(dt: float) -> void:
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var off := behind(side)
		if off < INF:
			dim_x[i] = float(main.hero_x) + off * side
		dim[i] = move_toward(dim[i], 1.0 if off < INF else 0.0, dt * 4.0)
	for p in bodies:
		p.t += dt
		p.node.tick(dt, false, 0.0)
		p.node.events.clear()
		if p.t > 5.0:
			main.fxl.dust(p.x, 0.0, 1.4)
			p.node.queue_free()
	bodies = bodies.filter(func(p: Dictionary) -> bool: return p.t <= 5.0)
	var c := shown(now())
	for p in people.values():
		p.x = along(p.path, c)
		p.hurt = maxf(0.0, p.hurt - dt)
		p.cut = maxf(0.0, p.cut - dt)
		p.aim_t = maxf(0.0, p.aim_t - dt)
		var g: Node3D = p.node
		var was: float = p.y
		p.y = along(p.ypath, c)
		g.position = Vector3(p.x, (ride(p.x, p.y) if p.climb else p.y) + slip_of(p.dash, g), -0.03)
		g.rotation.z = lean_of(p.face, p.dash, g)
		g.visible = (p.y < -0.6) == (under > 0.5)
		var flies: bool = not p.climb and absf(p.y - support(p.x, p.y + 0.1)) > 0.12
		g.air = (0.12 if p.y > was else 0.62) if flies else 0.0
		g.climb = p.climb and lift_at(p.x).is_empty()
		if p.climb:
			g.phase = fposmod(p.y * 0.6, 1.0)
			g.crest = _crest(p.x, p.y)
			_cage(p.x, p.y)
		g.slide = p.dash
		g.set_ground(0.0 if p.climb and under < 0.5 and p.y < 0.0 else -100.0)
		g.scale.x = float(p.face)
		g.hold("" if p.gun == "katana" else p.gun)
		g.hold_blade("katana" if p.gun == "katana" else "")
		g.stance = 1 if p.dash else p.low
		g.busy = p.open or p.aid
		g.aid = MEDKIT if p.aid else ""
		g.tilt = clampf(atan(p.slope), -0.6, 0.6)
		g.cut = 1.0 - p.cut / main.SLASH_TIME
		g.aim = move_toward(g.aim, 1.0 if p.fire or p.aim_t > 0.0 else 0.0, dt * 8.0)
		g.tick(dt, p.moving, (p.x - p.px) * p.face)
		g.events.clear()
		p.px = p.x


## Grenades in the air: an arc from the hand to where the server will let it go off.
func _flights(dt: float) -> void:
	main.nades.clear()
	for n in _flying:
		n.t += dt
		var u: float = minf(1.0, float(n.t) / 0.6)
		main.nades.append({"x": lerpf(n.from, n.to, u), "y": lerpf(n.y0, n.y1, u) + 1.4 * (1.0 - u) + sin(u * PI) * 2.0, "t": n.t})
	_flying = _flying.filter(func(n: Dictionary) -> bool: return n.t < float(d.grenade.fuse) + 0.1)


# ---------------------------------------------------------------- the end
func _results(m: Dictionary) -> void:
	rank = int(m.rank)
	table = m.table
	pay = m.pay
	main.meta.add("royale")
	if rank == 1:
		main.meta.add("royale_won")
	main.meta.best("royale_kills", kills)
	if not _over:
		_over = true
		main.grant({"coins": int(pay.coins), "gems": int(pay.gems)} if int(pay.gems) > 0 else {"coins": int(pay.coins)})
	if _ws != null:
		_ws.close()
	_ws = null
	state = DONE
	get_tree().create_timer(1.8).timeout.connect(func() -> void:
		if state == DONE and main.game_mode == "royale" and main.mode in ["play", "pause", "settings"]:
			_clear()
			main.mode = "royale"
			main.sfx.play("win" if rank <= 3 else "page"))
