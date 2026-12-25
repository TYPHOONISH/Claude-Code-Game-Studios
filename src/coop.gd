## Up to three players in one lobby and one fight over the network. One of them leads (`host`): his phone moves the enemies
## and counts their health; the others show them and report their hits. Every phone moves its own hero, takes its own wounds
## and picks up its own loot. The server (server/worker.js) only passes messages on.
## A message is {"f": my seat, "s": my hero, "e": events in order, "w": the crowd (leader only)}.
## A line that breaks is picked up again: the fight stands still on all phones, the server keeps the seat, and whoever is
## back asks for the whole crowd. When the leader leaves for good, the next seat leads on.
extends Node

const Words := preload("res://src/words.gd")

enum {OFF, CALLING, WAITING, READY, SEEK, AGAIN}   # WAITING: alone in the lobby; READY: others are here; AGAIN: my line broke
const HeroCast := preload("res://src/hero_cast.gd")
const Stage := preload("res://src/stage.gd")

const LONE := 8               # so many pictures of the crowd in a row without an enemy, and it is gone
## Words only the leader may say, and words meant for the leader only.
const LEADS := ["go", "all", "tally", "end", "cross", "brace", "hurt", "spawn", "at", "attack", "wind", "spit", "move", "falls", "guard", "blink", "rain", "scream", "die"]
const TALK := ["me", "pick", "ready", "go", "here", "tally", "end", "sync?"]      # what is said outside a fight, too
const TO_LEADER := ["hit", "sync?"]

var main: Node3D
var state := OFF
var seat := 0
var lead := 0                   # the seat that leads
var host := false               # do I lead?
var code := ""
var note := ""                  # why the line broke, shown on the screen
var mates := {}                 # seat -> {seat, hero, skin, level, nick, ready, busy, away, hush, fights, node, x, tx, ...}
var what := "horde"             # the mode chosen in the lobby (assets/data/meta.json, coop.modes)
var nth := -1                   # and the mission, when it is the story
var playing := false            # a shared fight is on
var level := 1
var power := [1.0, 1.0]         # how strong the enemies of this fight are: [health, blows], as the leader counts them
var date := 0                   # the day of the leader: the event of the week is the same for all
var place := ""
var ready_me := false
var down := false               # my hero lies and waits for help
var help := 0.0                 # 0..1 how far a mate has got with helping me up
var landing := false            # a blow of a mate is being counted (leader)
var lander := {}                # whose
var tally := {}                 # what each has done: seat -> {kills, dmg, saves}
var said := {}                  # phrases over the heads: seat -> [text, s left]
var saying := false             # the list of phrases is open
var since := 0.0                # s one of us has been cut off
var sought := 0.0               # s of looking for somebody to play with

## The first of the others, {} when alone.
var mate: Dictionary:
	get: return mates.values()[0] if not mates.is_empty() else {}
	set(v): mates = {} if v.is_empty() else {1: v.merged({"seat": 1, "ready": false, "busy": false, "away": false, "hush": 0.0, "fights": false})}

var _ws: WebSocketPeer
var _out: Array = []
var _tick := 0
var _ids := 0
var _paused := false
var _lost := 0.0              # s since all lie
var _tries := 0
var _make := false
var _pair := false              # the server brought us together
var _key := ""                  # my seat in the room
var _lead := 0                  # who leads the lobby, as the server says
var _retry := 0.0
var _heard := 0.0               # s since anything came from the server
var _knock := 0.0
var _waited := 0.0
var _won := false
var _wish := false              # ready, as soon as the pictures of the fight are here


# ---------------------------------------------------------------- the line
## True while others are in the fight with me.
func active() -> bool:
	return playing and state in [READY, AGAIN]


## Those who are in the fight with me.
func crew() -> Array:
	return mates.values().filter(func(m: Dictionary) -> bool: return m.fights) if playing else []


## Is there a lobby, with me in it?
func on() -> bool:
	return state in [WAITING, READY, AGAIN]


## The longest silence of somebody in the fight.
func silence() -> float:
	var worst := 0.0
	for m in crew():
		worst = maxf(worst, m.hush)
	return worst


func _missing() -> bool:
	return crew().any(func(m: Dictionary) -> bool: return m.away)


## Is the line of this mate broken, or his phone asleep?
func off(m: Dictionary) -> bool:
	return m.away or m.hush > float(_d().hush)


## Those in the fight who can be heard.
func present() -> Array:
	return crew().filter(func(m: Dictionary) -> bool: return not off(m))


## Does the fight stand still because somebody is cut off? Only when I am, when nobody else is left, or when it is the
## leader, who moves the enemies: otherwise the others fight on, and he catches up when he is back.
func frozen() -> bool:
	if not active():
		return false
	return state == AGAIN or present().is_empty() or crew().any(func(m: Dictionary) -> bool: return m.seat == lead and off(m))


## Whole seconds until we stop waiting for the line.
func left_to_wait() -> int:
	return maxi(0, ceili(float(_d().patience) - maxf(since, silence())))


## True on a phone that only follows the enemies.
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


## Makes a lobby (`c` empty) or enters the one with the number `c`.
func open(c := "") -> void:
	leave()
	_make = c == ""
	code = "%05d" % (randi() % 100000) if _make else c
	_pair = false
	_enter()


func _enter() -> void:
	note = ""
	state = CALLING
	_key = "%08x%08x" % [randi(), randi()]
	_dial("code=%s&key=%s%s%s" % [code, _key, "&make=1" if _make else "", "&pair=1" if _pair else ""])


func _dial(query: String) -> void:
	_heard = 0.0
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 18
	_ws.outbound_buffer_size = 1 << 18
	if _ws.connect_to_url("%s/ws?%s" % [address(), query]) != OK:
		_broken(Words.t("Не получилось связаться с сервером"))


## Looks for anybody who also wants to play; the server gives both the number of a lobby.
func seek() -> void:
	leave()
	note = ""
	sought = 0.0
	state = SEEK
	_key = "%08x%08x" % [randi(), randi()]
	_dial("find=1&key=" + _key)


## My line broke: the seat is still mine for a while.
func _again() -> void:
	if state != AGAIN:
		since = 0.0
	state = AGAIN
	_ws = null
	_retry = 0.4 if since == 0.0 else float(_d().retry)
	_out.clear()


## Leaves the lobby; a fight that is on goes on alone.
func leave() -> void:
	if _ws != null:
		flush()
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ws.send_text("bye")
		_ws.close()
	_broken("")


func _broken(why: String) -> void:
	note = why
	_ws = null
	state = OFF
	_wish = false
	ready_me = false
	_out.clear()
	for s in mates.keys():
		_farewell(s)
	_alone()


## Sends an event with the next message; `to`: a seat, when only one is meant.
func tell(ev: Array, to := -1) -> void:
	if state != READY or not playing and not ev[0] in TALK or not host and playing and ev[0] in LEADS:
		return
	if ev[0] in TO_LEADER:
		to = lead
	_out.append(ev if to < 0 else ["@", to] + ev)


func _process(dt: float) -> void:
	for who in said.keys():
		said[who][1] -= dt
		if said[who][1] <= 0.0:
			said.erase(who)
	if state == OFF:
		return
	if dt > 1.5 and guest():                       # it slept while the others fought on
		tell(["sync?"])
	dt = minf(dt, 0.5)                             # a phone that slept has not waited
	since = since + dt if state == AGAIN or _missing() else 0.0
	if state == SEEK:
		sought += dt
	if state == AGAIN and since > float(_d().patience):
		_broken(Words.t("Связь прервалась"))
		return
	if _ws == null:
		_retry -= dt
		if state == AGAIN and _retry <= 0.0:
			_dial("code=%s&key=%s" % [code, _key])
		return
	_ws.poll()
	_heard += dt
	_knock += dt
	var waits: bool = active() and state == READY and not _paused and main.mode == "play" and not main.loading()
	for m in crew():
		m.hush = m.hush + dt if waits and not m.away else 0.0
	while _ws != null and _ws.get_available_packet_count() > 0:
		var text := _ws.get_packet().get_string_from_utf8()
		_heard = 0.0
		if text == "pong":
			continue
		var msg = JSON.parse_string(text)
		if msg is Dictionary:
			_got(msg)
	if _ws == null:
		return
	match _ws.get_ready_state():
		WebSocketPeer.STATE_CLOSED:
			match state:
				CALLING: _broken(Words.t("Сервер не отвечает"))
				SEEK: _broken(Words.t("Связь прервалась"))
				_: _again()
			return
		WebSocketPeer.STATE_OPEN:
			if _knock > (1.5 if silence() > 1.5 or _missing() else 4.0):
				_knock = 0.0
				_ws.send_text("ping")
		_:
			if state == AGAIN and _heard > 6.0:      # this try leads nowhere
				_ws.close()
				_again()
				return
	if state in [READY, WAITING, SEEK] and _heard > float(_d().deaf):      # the line looks whole and carries nothing
		_ws.close()
		if state == SEEK:
			seek()
		else:
			_again()
		return
	if state == WAITING and _pair:                 # the one we were brought together with never came
		_waited += dt
		if _waited > 12.0:
			seek()
			return
	for m in crew():
		if m.hush > float(_d().patience):          # his phone sleeps: the fight goes on without him
			tell(["out"], m.seat)
			_miss(m, Words.t("НАПАРНИК ПРОПАЛ"))
	if ready_me and main.mode != "coop" and not playing:      # he went to look at something else
		set_ready(false)
	if _wish and main.packs.missing(needs()).is_empty():
		_wish = false
		ready_me = true
		_say_ready()
		_try_start()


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


## Sends what has gathered; during a fight also the hero and, from the leader, the crowd.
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
		msg.f = seat
		_ws.send_text(JSON.stringify(msg))


## A word about the lobby for whoever walks about in the shop or on the map meanwhile.
func _word(s: String) -> void:
	if main.mode in main.MENUS and not main.mode in ["coop", "title", "scene"]:
		main.ui.screens.say(s, true, "level")


func _led(who: int) -> void:
	lead = who
	host = seat == who


func _sit(s: int, gone_away := false) -> void:
	if s != seat and not mates.has(s):
		mates[s] = {"seat": s, "hero": "vesper", "skin": "", "level": 1, "nick": "", "ready": false, "busy": false, "away": gone_away, "hush": 0.0, "fights": false}


func _got(m: Dictionary) -> void:
	if m.has("sys"):
		_from_server(m)
		return
	var who: Dictionary = mates.get(int(m.get("f", -1)), {})
	if state != READY or who.is_empty():
		return
	who.hush = 0.0
	for ev in m.get("e", []):
		if ev is Array and not ev.is_empty():
			if str(ev[0]) == "@":
				if ev.size() < 3 or int(ev[1]) != seat:
					continue
				ev = ev.slice(2)
			_event(ev, who)
	if not who.fights or not active():
		return
	if m.get("s") is Array and m.s.size() >= 12 and who.has("node"):
		_mate_state(who, m.s)
	if m.get("w") is Array and m.w.size() >= 6 and guest() and who.seat == lead:
		_follow_crowd(m.w)


func _from_server(m: Dictionary) -> void:
	match str(m.sys):
		"meet":
			_ws.close()
			_ws = null
			_make = bool(m.get("make", false))
			_pair = true
			code = str(m.get("code", ""))
			_tries = 0
			_enter()
		"in":
			_tries = 0
			_waited = 0.0
			seat = int(m.get("seat", 0))
			_lead = int(m.get("lead", 0))
			_led(_lead)
			var there: Array = m.get("here", []).map(func(v: Variant) -> int: return int(v))
			var cut: Array = m.get("away", []).map(func(v: Variant) -> int: return int(v))
			for s in mates.keys():
				if not s in there and not s in cut:
					_gone(s)
			for s in there:
				_sit(s)
			for s in cut:
				_sit(s, true)
			state = READY if not mates.is_empty() else WAITING
			if bool(m.get("back", false)):
				_resume()
			_introduce()
		"come":
			_pair = false
			_sit(int(m.get("seat", 1)))
			state = READY
			note = ""
			_introduce()
			if host:
				tell(["pick", what, nth])
			main.buzz(60)
			main.sfx.play("level")
		"lost":
			if mates.has(int(m.get("seat", -1))):
				mates[int(m.seat)].away = true
				since = 0.0
		"back":
			var s := int(m.get("seat", -1))
			_sit(s)
			if mates.has(s):
				mates[s].away = false
				mates[s].hush = 0.0
			_resume()
			_introduce()
		"gone":
			_lead = int(m.get("lead", _lead))
			_gone(int(m.get("seat", -1)))
		"taken":                                      # somebody has this number: another one
			_ws = null
			_tries += 1
			if _tries < 6:
				open()
			else:
				_broken(Words.t("Свободных комнат нет, попробуй позже"))
		"none":
			_broken(Words.t("Лобби %s нет") % code if state != AGAIN else Words.t("Связь прервалась"))
		"full":
			if _pair:
				seek()
			else:
				_broken(Words.t("В лобби %s нет мест") % code)


## After a break: who is where?
func _resume() -> void:
	if ready_me:
		_say_ready()
	tell(["here", playing])


## Somebody has left the lobby for good.
func _gone(s: int) -> void:
	if not mates.has(s):
		_led(_lead)
		return
	var m: Dictionary = mates[s]
	var fought: bool = playing and m.fights
	if fought:
		_miss(m, Words.t("НАПАРНИК УШЁЛ"))
	_farewell(s)
	mates.erase(s)
	if not playing:
		_led(_lead)
		note = Words.t("Напарник вышел")
		ready_me = false
	if mates.is_empty() and state == READY:
		state = WAITING


## The fight goes on without this one; when he led, the lowest seat of those who still fight takes the enemies over.
func _miss(m: Dictionary, why: String) -> void:
	main._floater(main.hero_x, 3.8, why, Color(1.0, 0.7, 0.4))
	_farewell(m.seat)
	m.fights = false
	var rest := crew()
	if rest.is_empty():
		_alone()
	elif m.seat == lead:
		_led(mini(seat, rest.map(func(q: Dictionary) -> int: return q.seat).min()))
		if host:
			_take_over()


## From now on this phone moves the enemies.
func _take_over() -> void:
	for e in main.enemies:
		_ids = maxi(_ids, int(e.get("id", 0)))
	if not main.flows():
		main.queue = main._wave_queue(maxi(1, main.wave)).slice(0, main.queue.size())
	main.disperse()


## Takes a mate off the lane.
func _farewell(s: int) -> void:
	if not mates.has(s):
		return
	_drop_mech(mates[s], false)
	if mates[s].has("node") and is_instance_valid(mates[s].node):
		mates[s].node.queue_free()
	mates[s].erase("node")


# ---------------------------------------------------------------- the lobby
func _my_look() -> String:
	return main.costume()


func _introduce() -> void:
	var h: Dictionary = main.meta.hero()
	tell(["me", h.id, _my_look(), main.level(), main.account.nick, playing])


## How far I have come: what the lobby may choose from, and how strong the enemies have to be.
func _ranks() -> Dictionary:
	main.mission_unlocked(0)
	return {"horde": main.meta.stat("coop") + 1, "front": main._front, "tower": main.arena.next_floor(), "power": _might()[0]}


func _say_ready() -> void:
	tell(["ready", ready_me, what, nth, _ranks(), main.Packs.data().acts.keys().filter(main.Packs.has) + main.Packs.data().foes.keys().filter(main.Packs.has)])


## Chooses the mode for everybody; who was ready has to say so again.
func pick(w: String, n := -1) -> void:
	if not _d().modes.has(w):
		return
	what = w
	nth = _near(n) if w == "story" else -1
	_unready()
	tell(["pick", what, nth])


func _unready() -> void:
	ready_me = false
	_wish = false
	for m in mates.values():
		m.ready = false


## The furthest mission all of us may play.
func front() -> int:
	main.mission_unlocked(0)
	var far: int = main._front
	for m in mates.values():
		far = mini(far, int(m.get("front", far)))
	return clampi(far, 0, main.tuning.missions.size() - 1)


## Can this mission be played together? Roads, trains and barricades are for one.
func shared(i: int) -> bool:
	return i >= 0 and i < main.tuning.missions.size() and not main.tuning.missions[i].has("rule")


## The mission nearest to `n` that can be played together; -1: the furthest.
func _near(n: int) -> int:
	var far := front()
	n = far if n < 0 else mini(n, far)
	while n > 0 and not shared(n):
		n -= 1
	return n


## The next mission or the one before.
func step(way: int) -> void:
	var n := nth + way
	while n > 0 and n < front() and not shared(n):
		n += way
	if n >= 0 and n <= front() and shared(n):
		pick("story", n)


## What the chosen mode is called, what is to be done in it and where: {name, sub, place, icon}.
func about() -> Dictionary:
	var m: Dictionary = _d().modes[what]
	var out := {"name": Words.t(m.name), "sub": Words.t(m.sub), "icon": m.icon, "place": m.place}
	match what:
		"story":
			var s: Dictionary = main.tuning.missions[maxi(0, nth)]
			out.merge({"name": s.name, "sub": Stage.task(s), "place": s.place, "icon": Stage.icon(s)}, true)
		"tower":
			var n := floor_now()
			out.merge({"name": Words.t("Башня: этаж %d") % n, "sub": Stage.task(main.arena.tower_floor(n)), "place": main.arena.tower_floor(n).place}, true)
		"event":
			var e: Dictionary = main.arena.event(main.day)
			out.merge({"name": e.name, "place": e.place, "icon": e.icon}, true)
	return out


## The floor for all: that of the one who has climbed least.
func floor_now() -> int:
	var n: int = main.arena.next_floor()
	for m in mates.values():
		n = mini(n, int(m.get("tower", n)))
	return n


## The parts of the game the chosen fight wants on this phone, where the place is known beforehand.
func needs() -> Array:
	var s := {}
	match what:
		"story": s = main.tuning.missions[maxi(0, nth)]
		"bosses": return main.Packs.of_foes(["krasnukh", "boss", "hooded", "granny"])
		"tower": s = main.arena.tower_floor(floor_now())
		"event": s = main.arena.event_stage(main.day)
		_: return []
	var kinds := {}
	for w in s.waves:
		kinds.merge(w)
	if s.has("foe"):
		kinds[s.foe] = true
	if s.has("body"):
		kinds[s.body] = true
	return main.Packs.of_fight(s.place) + main.Packs.of_foes(kinds.keys())


## The parts worth fetching while in the lobby: those of the acts this player has reached.
func wants() -> Array:
	var act := 1
	for c in main.meta.d.chapters:
		if main.mission_unlocked(main.mission_index(c.missions[0])):
			act = maxi(act, int(c.act))
	var out: Array = needs()
	for a in range(1, act + 1):
		for key in ["act%d" % a, "more%d" % a, "foes%d" % a, "boss%d" % a]:
			if main.Packs.data().acts.has(key) or main.Packs.data().foes.has(key):
				out.append(key)
	return out


## Every place of the story whose pictures and monsters all phones have.
func places() -> Array:
	var out := {}
	for m in main.tuning.missions:
		if out.has(m.place):
			continue
		var need: Array = main.Packs.of_fight(m.place) + main.Packs.of_foes(main.tuning.rogue.locals.get(m.place, []))
		if need.all(func(k: String) -> bool: return main.Packs.has(k) and mates.values().all(func(q: Dictionary) -> bool: return q.get("packs", []).has(k))):
			out[m.place] = true
	return out.keys()


## I am ready, or not yet. When all are, the leader starts the fight.
func set_ready(yes: bool) -> void:
	_wish = yes
	if yes:
		main.packs.missing(needs())                    # asks for what is not here yet; _process says the word
	elif ready_me:
		ready_me = false
		_say_ready()


## Ready and only waiting for pictures?
func fetching() -> bool:
	return _wish


func _try_start() -> void:
	if not host or not ready_me or state != READY or playing:
		return
	if not mates.values().all(func(m: Dictionary) -> bool: return m.ready and not m.busy and not m.away):
		return
	var all := places().filter(func(p: String) -> bool: return p != place)     # another one every time
	place = all[main.rng_fx.randi() % all.size()] if not all.is_empty() else String(_d().places[0])
	level = main.meta.stat("coop") + 1
	power = _might()
	date = main.day
	for m in mates.values():                            # as strong as the middle of us; the weaker is not left behind (even())
		level = mini(level, int(m.get("horde", 1)) + 3)
	level = maxi(1, level) if what != "tower" else floor_now()
	tell(["go", {"what": what, "nth": nth, "place": place, "level": level, "power": power[0], "date": date, "crew": [seat] + mates.keys()}])
	flush()
	start()


## Begins the shared fight on this phone.
func start(seats := []) -> void:
	_unready()
	for m in mates.values():
		m.fights = seats.is_empty() or m.seat in seats
		m.hush = 0.0
	playing = true
	main._set_mode("coop")
	_paused = false
	_ids = 0
	_won = false
	saying = false
	tally = {seat: {"kills": 0, "dmg": 0.0, "saves": 0}}
	for m in crew():
		tally[m.seat] = {"kills": 0, "dmg": 0.0, "saves": 0}
	main._start_run()
	_introduce()


## The rules of the chosen fight, made harder for as many as we are.
func stage() -> Dictionary:
	if not playing:                                   # only the weapons are being chosen: what the fight may look like
		place = place if place != "" else String(_d().places[0])
		date = main.day
		level = floor_now() if what == "tower" else maxi(1, level)
	var own := _might()
	var s := {}
	match what:
		"story":
			var i := maxi(0, nth)
			s = main.tuning.missions[i].duplicate()
			s.hp = float(s.hp) * Stage.bend(main.tuning.curve, i, 2)
			s.dmg = float(s.dmg) * Stage.bend(main.tuning.curve, i, 1)
			s.pace = float(s.get("pace", 1.0)) * Stage.bend(main.tuning.curve, i, 3)
		"tower": s = main.arena.tower_floor(level)
		"event":
			s = main.arena.event_stage(date)
			s.hp = power[0]
		"bosses": s = {"hp": power[0], "dmg": own[1], "boss_hp": main.meta.d.bosses.boss_hp, "waves": main.meta.d.bosses.waves, "place": place}
		"timed": s = {"goal": "survive", "target": int(main.meta.d.timed.target), "hp": power[0], "dmg": own[1], "pace": float(main.meta.d.timed.spawn_mult), "place": place, "waves": []}
		_:
			main.bg = place                            # the monsters of the place join the waves
			s = {"hp": power[0] * (1.0 + 0.08 * mini(level - 1, 15)), "dmg": own[1], "waves": waves(), "place": place}
	var n := clampi(crew().size(), 0, _d().hp.size() - 1)
	s.hp = float(s.get("hp", 1.0)) * float(_d().hp[n])
	s.pace = float(s.get("pace", 1.0)) * float(_d().pace[n])
	s.boss_hp = float(s.get("boss_hp", 1.0)) * float(_d().boss_hp[n])
	if s.get("goal", "") == "kills":
		s.target = int(ceil(int(s.target) * float(_d().target[n])))
	return s


## The strength of the story for me, never below that of its first stage.
func _might() -> Array:
	return main.strength().map(func(v: float) -> float: return maxf(1.0, v))


## The story mission of the last pick, "" in the other modes.
func mission() -> String:
	return String(main.tuning.missions[maxi(0, nth)].id) if what == "story" else ""


## More enemies for more hunters.
func count() -> float:
	return float(_d().count[clampi(crew().size(), 0, _d().count.size() - 1)])


## In the modes that are as strong as the player's place in the story, a blow of each of us weighs the same, however far
## he has come: the leader's enemies have the health of his story, so mine is turned into his.
func even() -> float:
	return power[0] / _might()[0] if guest() and not what in ["story", "tower"] else 1.0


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


func _spot(s: int) -> float:
	return 10.8 + 2.2 * ([seat] + crew().map(func(m: Dictionary) -> int: return m.seat)).filter(func(q: int) -> bool: return q < s).size()


## Called by main._start_run: puts the other heroes on the lane, or takes them away.
func begin() -> void:
	down = false
	help = 0.0
	_lost = 0.0
	for s in mates:
		_farewell(s)
	if not active():
		return
	main.hero_x = _spot(seat)
	for m in crew():
		var root: Node3D = HeroCast.new()
		var h := _hero(m.hero)
		var sd: Dictionary = main.tuning.skins.get(m.skin, {})
		root.setup(main.packs.look(String(sd.get("look", "")), String(h.look)), float(main.tuning.hero.height) * float(h.tall), Color(sd.dye) if sd.has("dye") else Color(0, 0, 0, 0))
		main._add_shadow(root, float(main.tuning.hero.height) * 0.5)
		main.add_child(root)
		var x := _spot(m.seat)
		m.merge({"node": root, "x": x, "tx": x, "px": x, "face": 1, "moving": false, "aim": false, "art": "pistol", "accent": "", "reload": -1.0, "dash": false,
			"hp": 100.0, "hpmax": 100.0, "down": false, "help": 0.0, "inv": false, "slash": 0.0, "path": [], "clock": 0.0, "lag": float(_d().lag[0])}, true)


## The fight is over.
func finish() -> void:
	var was := playing
	if active():
		_won = main.result.get("win", false)
		if host:
			tell(["tally", tally])
			tell(["end", _won])
		flush()
	playing = false
	for m in mates.values():
		m.fights = false
	_led(_lead)
	if was and state == READY:
		_introduce()


## The others have left in the middle: this phone counts the enemies from now on.
func _alone() -> void:
	if not playing:
		return
	playing = false
	if main.game_mode != "coop" or not main.mode in ["play", "pause", "settings"]:
		return
	if not host:
		_take_over()
	if down:
		down = false
		main.go_down()
	main.disperse()


func _hero(id: String) -> Dictionary:
	for h in main.meta.d.heroes:
		if h.id == id and main.meta.drawn(h):
			return h
	return main.meta.d.heroes[0]


## Portrait of a mate: a file of assets/ui/avatars.
func face_of(m: Dictionary) -> String:
	for f in main.account.pals.get("list", []):      # a friend shows the picture he has picked
		if String(f.nick) == String(m.get("nick", "")) and main.ui.has_face(String(f.face)):
			return String(f.face)
	var h := _hero(m.get("hero", "vesper"))
	var id: String = m.get("skin", "")
	if id == "":
		id = h.id
	return id if id != "" and ResourceLoader.exists("res://assets/ui/avatars/%s.png" % id) else "hero"


func name_of(m: Dictionary) -> String:
	var own := String(m.get("nick", ""))
	return own if own != "" else String(_hero(m.get("hero", "vesper")).name)


## Faces and names for the results, me first: [[seat, face, name], ...].
func table() -> Array:
	return [[seat, main.ui.my_face(), Words.t("Ты")]] + crew().map(func(m: Dictionary) -> Array: return [m.seat, face_of(m), name_of(m)])


# ---------------------------------------------------------------- what is sent
func _my_state() -> Array:
	var g: Node3D = main.gun
	var item: String = main.sel
	return [snappedf(main.hero_x, 0.01), main.hero_face, int(main.moving and main.dash_t <= 0.0 and not down), int(g.aim > 0.4), main.art_for(item), main.accent_for(item).to_html(),
		snappedf(g.reload, 0.02), int(main.dash_t > 0.0), roundi(maxf(0.0, main.hp)), roundi(main.hp_max), int(down), snappedf(help, 0.02), int(main.inv > 0.0), snappedf(main.gear.mech.hp / main.gear.mech.hpmax, 0.01) if main.gear.riding() else -1,
		Time.get_ticks_msec() / 1000.0]


func _crowd() -> Array:
	var list: Array = []
	for e in main.enemies:
		list.append([e.id, snappedf(e.x, 0.01), snappedf(e.hp / e.hpmax, 0.001), e.face, int(e.moving), snappedf(e.cd, 0.05), ["", "arm", "legs"].find(e.node.torn), int(e.phase2), int(e.feed), main.elements.mask(e)])
	var lies: Array = main.stage.relics.map(func(q: Dictionary) -> Array: return [snappedf(q.x, 0.01), snappedf(q.t, 0.05)])
	return [main.wave, main.STEP_NAMES.find(main.phase), snappedf(main.phase_t, 0.05), main.queue.size(), snappedf(main.play_time, 0.1), list, main.kills, main.stage.got, lies]


## The host has put an enemy on the lane.
func spawned(e: Dictionary, h: float) -> void:
	_ids += 1
	e.id = _ids
	e.h = h
	tell(["spawn"] + _card(e))


func _card(e: Dictionary) -> Array:
	return [e.id, e.kind, snappedf(e.x, 0.01), snappedf(e.get("h", 2.4), 0.01), e.tone.to_html(), snappedf(e.hpmax, 0.1), e.get("trait", ""), int(e.get("marked", false)), e.get("body", "")]


# ---------------------------------------------------------------- what comes in
func _enemy(id: Variant) -> Dictionary:
	for e in main.enemies:
		if e.get("id", -1) == int(id):
			return e
	return {}


func _event(ev: Array, mate: Dictionary) -> void:
	var n := ev.size()
	var word := str(ev[0])
	if word in LEADS and (mate.seat != lead or host) or word in TO_LEADER and not host:
		return
	match word:
		"me" when n >= 4:
			mate.hero = str(ev[1])
			mate.skin = str(ev[2]) if main.tuning.skins.has(str(ev[2])) else ""
			mate.level = int(ev[3])
			mate.nick = str(ev[4]).left(16) if n >= 5 else ""
			if not mate.get("met", false):
				mate.met = true
				_word(Words.t("%s теперь в твоём лобби") % name_of(mate))
			mate.busy = n >= 6 and bool(ev[5])
			_try_start()
			return
		"pick" when n >= 3:
			if _d().modes.has(str(ev[1])) and (what != str(ev[1]) or nth != int(ev[2])):
				what = str(ev[1])
				nth = clampi(int(ev[2]), -1, main.tuning.missions.size() - 1)
				_unready()
				main.sfx.play("click", 1.2)
				if host:                                    # when two choose at once, all end with what the leader heard last
					tell(["pick", what, nth])
			return
		"ready" when n >= 6:
			mate.ready = bool(ev[1]) and str(ev[2]) == what and int(ev[3]) == nth
			if ev[4] is Dictionary:
				for k in ["horde", "front", "tower"]:
					mate[k] = int(ev[4].get(k, 1))
			mate.packs = ev[5] if ev[5] is Array else []
			if mate.ready:
				main.sfx.play("click", 1.4)
				_word(Words.t("%s: готов! Тебя ждут в лобби") % name_of(mate))
			_try_start()
			return
		"go" when n >= 2:
			var g: Dictionary = ev[1] if ev[1] is Dictionary else {}
			if playing or not _d().modes.has(str(g.get("what", ""))) or not main.tuning.missions.any(func(m: Dictionary) -> bool: return m.place == g.get("place", "")):
				return
			what = str(g.what)
			nth = clampi(int(g.get("nth", -1)), -1, main.tuning.missions.size() - 1)
			place = g.place
			level = clampi(int(g.get("level", 1)), 1, 9999)
			power = [clampf(float(g.get("power", 1.0)), 0.1, 100000.0), 1.0]
			date = int(g.get("date", main.day))
			if main.mode in main.MENUS + ["loadout"]:
				start(g.get("crew", []).map(func(v: Variant) -> int: return int(v)))
			return
		"here" when n >= 2:                              # one of us was away: who is where?
			if host and playing and mate.fights and not bool(ev[1]):
				tell(["go", {"what": what, "nth": nth, "place": place, "level": level, "power": power[0], "date": date, "crew": [seat] + crew().map(func(m: Dictionary) -> int: return m.seat)}], mate.seat)
			elif host and not playing and bool(ev[1]):
				tell(["tally", tally], mate.seat)
				tell(["end", _won], mate.seat)
			elif not host and playing and bool(ev[1]) and mate.seat == lead:
				tell(["sync?"])
			return
		"say" when n >= 2:
			var all: Array = _d().phrases
			said[mate.seat] = [Words.t(all[clampi(int(ev[1]), 0, all.size() - 1)]), 3.0]
			main.sfx.play("click", 1.3)
			return
	if not mate.fights:
		return
	if not active():
		return
	match word:
		"out":                                           # they thought I had fallen asleep and went on without me
			main._finish(false)
		"sync?":
			tell(["all", main.enemies.filter(func(e: Dictionary) -> bool: return e.hp > 0.0).map(_card)])
			flush()
		"all" when n >= 2:
			if ev[1] is Array:
				_whole_crowd(ev[1])
		"tally" when n >= 2:
			for k in ev[1] if ev[1] is Dictionary else {}:
				if ev[1][k] is Dictionary:
					tally[int(k)] = {"kills": int(ev[1][k].get("kills", 0)), "dmg": float(ev[1][k].get("dmg", 0.0)), "saves": int(ev[1][k].get("saves", 0))}
		"cross" when n >= 2:
			var e := _enemy(ev[1])
			if not e.is_empty():
				_cross_mark(e)
		"brace" when n >= 2:
			main.sfx.play("growl", 1.3)
		"care" when n >= 2:
			if not down and main.hp > 0.0:
				var more := clampf(float(ev[1]), 0.0, 100.0)
				main.hp = minf(main.hp_max, main.hp + more)
				main._floater(main.hero_x, 3.4, Words.t("+%d HP от напарника") % int(more), Color(0.4, 1.0, 0.5))
				main.sfx.play("heal")
		"mech" when n >= 2:
			if str(ev[1]) == "in":
				_seat_mech(mate, true)
			else:
				_drop_mech(mate, true)
		"blue":
			main.gear.blue(mate.get("x", 0.0), int(mate.get("face", 1)), true, mate)
		"rocket" when n >= 2:
			main.gear.launch(mate.get("x", 0.0), int(mate.get("face", 1)), float(ev[1]), true)
		"thing" when n >= 4:
			if str(ev[1]) in ["turret", "drone"]:
				main.gear._put(str(ev[1]), float(ev[2]), true, clampf(float(ev[3]), 1.0, 90.0))
				main.gear.things.back().who = mate
		"bombs" when n >= 2:
			main.gear._bomb(float(ev[1]), true)
		"dome" when n >= 3:
			main.gear._shut(float(ev[1]), clampf(float(ev[2]), 1.0, 60.0), true)
		"stasis" when n >= 2:
			main.gear.stop_time(clampf(float(ev[1]), 0.5, 30.0), true)
		"pause" when n >= 2:
			_paused = bool(ev[1])
			if _paused and main.mode == "play":
				main.mode = "pause"
			elif not _paused and main.mode in ["pause", "settings"]:
				main.mode = "play"
		"shot" when n >= 2:
			_mate_shot(mate, str(ev[1]))
		"slash":
			_mate_slash(mate)
		"nade" when n >= 3 and mate.has("node"):
			main.nades.append({"x": float(ev[1]), "y": 1.4, "vx": float(ev[2]), "vy": 4.5, "t": float(main.tuning.grenade.fuse), "fake": true, "kind": "cryo" if n > 3 and str(ev[3]) == "cryo" else "grenade"})
		"hit" when n >= 5:
			var e := _enemy(ev[1])
			if not e.is_empty() and e.hp > 0.0:
				landing = true
				lander = mate
				main._damage(e, clampf(float(ev[2]), 0.0, float(_d().max_hit) * maxf(1.0, main.stage.hp(1))), str(ev[3]), str(ev[4]))
				landing = false
		"hurt" when n >= 2:
			main._hurt(clampf(float(ev[1]), 0.0, 200.0))
			if n >= 4 and main.tuning.get(str(ev[2])) is Dictionary:
				main.elements.sting(main.tuning[str(ev[2])], float(ev[3]))
		"spawn" when n >= 7:
			if _enemy(ev[1]).is_empty():
				_place_enemy(ev.slice(1))
		"at" when n >= 3:
			var e := _enemy(ev[1])
			if not e.is_empty():
				e.x = float(ev[2])
				e.nx = e.x
				e.px = e.x
		"attack" when n >= 2:
			var e := _enemy(ev[1])
			if not e.is_empty():
				e.atk = 0.4
				if main.tuning[e.kind].has("leap") and absf(prey(e.x)[0] - e.x) > float(main.tuning[e.kind].reach):
					e.hop = float(main.tuning[e.kind].leap_time)
					main.sfx.play("bark")
		"wind" when n >= 2:
			var e := _enemy(ev[1])
			var d: Dictionary = main.tuning.get(e.get("kind", ""), {})
			if d.has("windup"):
				e.slam = float(d.windup)
				e.tele = {"x": e.x, "r": float(d.slam_radius)}
		"spit" when n >= 5:
			main.spit_at(float(ev[1]), clampf(float(ev[2]), -30.0, 30.0), clampf(float(ev[3]), 0.0, 200.0), float(ev[4]), str(ev[5]) if n > 5 else "", str(ev[6]) if n > 6 else "")
		"move" when n >= 5:
			var e := _enemy(ev[1])
			if not e.is_empty() and main.moves.TIPS.has(str(ev[2])):
				e.x = clampf(float(ev[4]), main.left_edge - 3.0, main.lane + 5.0)
				e.nx = e.x
				main.moves.start(e, str(ev[2]), 1.0 if float(ev[3]) >= 0.0 else -1.0)
		"falls" when n >= 2:
			if ev[1] is Array and ev[1].size() <= 12 and ev[1].all(func(v: Variant) -> bool: return v is float or v is int):
				main.moves.drop(ev[1])
		"guard" when n >= 3:
			var e := _enemy(ev[1])
			if not e.is_empty() and ev[2] is Array:
				e.guard = float(main.tuning.boss_moves.call.time)
				e.kin = ev[2].map(_enemy).filter(func(k: Dictionary) -> bool: return not k.is_empty())
		"blink" when n >= 3:
			var e := _enemy(ev[1])
			if not e.is_empty():
				main.elements.blink(e, float(ev[2]))
				e.nx = e.x
		"rain" when n >= 3:
			if ev[1] is Array:
				main.elements.rain(ev[1], clampf(float(ev[2]), 0.0, 200.0))
		"scream" when n >= 2:
			var e := _enemy(ev[1])
			if not e.is_empty() and main.tuning[e.kind].has("near"):
				main._scream(e, main.tuning[e.kind])
		"die" when n >= 4:
			var e := _enemy(ev[1])
			if not e.is_empty() and e.hp > 0.0:
				e.hp = 0.0
				main._blood(e.x, 1.2, 14)
				main._killed(e, str(ev[2]), str(ev[3]))
		"up":
			if tally.has(seat):
				tally[seat].saves += 1
			main._floater(mate.get("x", main.hero_x), 3.6, Words.t("СПАСИБО!"), Color(0.5, 1.0, 0.6))
		"end" when n >= 2:
			main._finish(bool(ev[1]))


func _place_enemy(c: Array) -> void:
	var kind := str(c[1])
	if not main.tuning.get(kind) is Dictionary or not main.tuning[kind].has("hp"):
		return
	var e: Dictionary = main._put_enemy(kind, float(c[2]), clampf(float(c[3]), 0.5, 9.0), Color.from_string(str(c[4]), Color.WHITE), maxf(1.0, float(c[5])), str(c[8]) if c.size() > 8 else "")
	e.id = int(c[0])
	e.nx = e.x
	if c.size() > 7:
		var t := str(c[6])
		if main.tuning.champions.traits.has(t):
			e.trait = t
			e.node.scale.y = float(main.tuning.champions.height)
		if bool(int(c[7])):
			e.marked = true
	if main.is_boss(e.kind):
		main.buzz(80)


## Guest: the crowd as the host has it, after a break. Who is not in it fell meanwhile.
func _whole_crowd(list: Array) -> void:
	var ids := {}
	for c in list:
		if c is Array and c.size() >= 6:
			ids[int(c[0])] = c
	for e in main.enemies.duplicate():
		if not ids.has(int(e.get("id", -1))):
			e.node.queue_free()
			main.enemies.erase(e)
	for id in ids:
		if _enemy(id).is_empty():
			_place_enemy(ids[id])


# ---------------------------------------------------------------- what two can do better than one
## Two hit the same one within a moment: such a blow is stronger (leader). Returns what the blow is multiplied by.
func cross(e: Dictionary, theirs: bool, how: String) -> float:
	if not active() or not host or how in ["burn", "fire", "steam"]:
		return 1.0
	var me: int = lander.seat if theirs else seat
	var now: float = main.play_time
	if not e.has("hits"):
		e.hits = {}
	e.hits[me] = now
	if not e.hits.keys().any(func(s: int) -> bool: return s != me and now - float(e.hits[s]) <= float(_d().cross_time)):
		return 1.0
	if now - float(e.get("crossed", -9.0)) > 1.6:
		e.crossed = now
		_cross_mark(e)
		tell(["cross", e.get("id", 0)])
	return float(_d().cross)


func _cross_mark(e: Dictionary) -> void:
	main._floater(e.x, main.elements.tall(e) + 0.9, Words.t("ВМЕСТЕ!"), Color(0.45, 0.9, 1.0))
	main.fxl.sparkle(e.x, 1.3, Color(0.45, 0.9, 1.0))


## Counts who did what for the results; the leader sees all, the others are told at the end.
func score(theirs: bool, dmg: float, fell: bool) -> void:
	var who: int = lander.seat if theirs else seat
	if not tally.has(who):
		return
	var t: Dictionary = tally[who]
	t.dmg += dmg
	t.kills += int(fell)


## A medkit helps everybody, those who did not take it by half.
func share(heal: float) -> void:
	if active():
		tell(["care", snappedf(heal * float(_d().care), 1.0)])


## One of the ready phrases appears over my head on all phones.
func say(i: int) -> void:
	var all: Array = _d().phrases
	if i < 0 or i >= all.size() or not active():
		return
	saying = false
	said[seat] = [Words.t(all[i]), 3.0]
	tell(["say", i])


# ---------------------------------------------------------------- the robot of a mate
func _seat_mech(mate: Dictionary, falls: bool) -> void:
	if not mate.has("node") or mate.has("mech_body"):
		return
	var g: Node = main.gear
	mate.mech_body = {"node": g._body(), "phase": "fall" if falls else "run", "pt": g.DROP if falls else 0.0, "hp": 1.0, "hpmax": 1.0, "px": mate.x, "flash": 0.0, "salvo": 0}
	if falls:
		main.sfx.play("fire", 0.6)


func _drop_mech(mate: Dictionary, blast: bool) -> void:
	if not mate.has("mech_body"):
		return
	if is_instance_valid(mate.mech_body.node):
		mate.mech_body.node.queue_free()
	mate.erase("mech_body")
	if blast:
		main.fxl.boom(mate.x, float(main.gear.d.list.mech.blast_radius))
		main.sfx.play("boom", 0.8)
		main.shake = maxf(main.shake, 0.7)


func _mech_sync(mate: Dictionary, dt: float) -> void:
	var m: Dictionary = mate.mech_body
	m.pt = maxf(0.0, m.pt - dt)
	m.flash = maxf(0.0, m.flash - dt)
	if m.phase == "fall" and m.pt <= 0.0:
		m.phase = "climb"
		m.pt = main.gear.CLIMB
		main.fxl.slam(mate.x, float(main.gear.d.list.mech.land_radius))
		main.sfx.play("slam")
		main.shake = maxf(main.shake, 0.7)
	elif m.phase == "climb" and m.pt <= 0.0:
		m.phase = "run"
	main.gear.show_body(m, mate.x, mate.face, mate.moving, dt)


func _mate_state(mate: Dictionary, s: Array) -> void:
	mate.tx = clampf(float(s[0]), -5.0, main.lane + 5.0)
	mate.face = 1 if int(s[1]) >= 0 else -1
	mate.aim = bool(int(s[3]))
	var art := str(s[4])
	var base := art.get_slice("_", 0)
	if base in main.HELD and (art == base or main.tuning.skins.has(art)):
		mate.art = art
	mate.accent = str(s[5])
	mate.reload = clampf(float(s[6]), -1.0, 1.0)
	var when: float = s[14] if s.size() > 14 and s[14] is float else Time.get_ticks_msec() / 1000.0
	if not mate.path.is_empty() and (when < mate.path[-1][0] - 1.0 or when > mate.path[-1][0] + 1.0):
		mate.path.clear()                          # he was away: a new trace
	if mate.path.is_empty() or when > mate.path[-1][0]:
		mate.path.append([when, mate.tx, bool(int(s[2])), bool(int(s[7]))])
	if mate.path.size() > 40:
		mate.path.pop_front()
	mate.hp = float(s[8])
	mate.hpmax = maxf(1.0, float(s[9]))
	mate.down = bool(int(s[10]))
	mate.help = float(s[11])
	mate.inv = s.size() > 12 and bool(int(s[12]))
	var tin := float(s[13]) if s.size() > 13 else -1.0
	if tin < 0.0:
		_drop_mech(mate, false)
	else:
		_seat_mech(mate, false)
		if mate.has("mech_body"):
			if tin < mate.mech_body.hp - 0.004:
				mate.mech_body.flash = 0.12
			mate.mech_body.hp = maxf(0.01, tin)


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
	if absf(float(w[4]) - main.play_time) > 0.4:       # one clock for all: it ends the fight
		main.play_time = float(w[4])
	if w.size() > 8:
		main.kills = int(w[6])
		main.stage.told(int(w[7]), w[8] if w[8] is Array else [])
	for e in main.enemies:
		e.lone = int(e.get("lone", 0)) + 1
	for r in w[5]:
		if not r is Array or r.size() < 8:
			continue
		var e := _enemy(r[0])
		if e.is_empty():
			continue
		e.lone = 0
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
	for e in main.enemies.duplicate():               # the host no longer knows of it: it must not walk about here
		if e.lone > LONE and e.hp > 0.0:
			e.node.queue_free()
			main.enemies.erase(e)


# ---------------------------------------------------------------- in the fight
## Where the eyes of the others are: the middle of the picture on each phone, near enough.
func eyes() -> Array:
	return crew().map(func(m: Dictionary) -> float: return clampf(m.get("x", main.hero_x), main.cam_half_w() + main.left_edge, main.lane - main.cam_half_w() + main.CAM_OVER))


## Those of the others who are here and on their feet.
func standing() -> Array:
	return present().filter(func(m: Dictionary) -> bool: return not m.get("down", false) and m.has("x"))


## Whom an enemy at x goes for: the nearest who still stands. [x, "hero"] or [x, "mate", seat].
func prey(x: float) -> Array:
	var best := [main.hero_x, "hero"]
	var up := standing()
	if down and not up.is_empty():
		best = [INF, "mate"]
	for m in up:
		if absf(m.x - x) < absf(best[0] - x):
			best = [m.x, "mate", m.seat]
	return best


## The enemy `e` strikes the mate he goes for: his phone counts the wound.
func wound(who: Array, dmg: float, e: Dictionary) -> void:
	tell(["hurt", dmg, e.kind, snappedf(e.x, 0.1)], who[2])


## My hero falls: he can be helped up. The fight is lost when all lie.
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
	var up := standing()
	if up.is_empty():                                       # nobody is left to help
		main.gun.slain = true
		_lost += dt
		if host and _lost > float(_d().lost_time):
			main._finish(false)
		return
	_shoot_seated(dt)
	main.gun.slain = false
	_lost = 0.0
	var near := up.filter(func(m: Dictionary) -> bool: return reached(m.x, main.hero_x))
	help = clampf(help + (dt / float(_d().help_time) * near.size() if not near.is_empty() else -dt * 0.4), 0.0, 1.0)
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
		for m in near:
			tell(["up"], m.seat)
			if tally.has(m.seat):
				tally[m.seat].saves += 1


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


## Leader: some of the crowd go for whoever lies.
func lure(dt: float) -> void:
	if not active():
		return
	var up := standing().size() + int(not down)
	var all := present().size() + 1
	if up == all:
		main.disperse()
	if up == 0 or up == all:
		return
	var lies: Array = [main.hero_x] if down else present().filter(func(m: Dictionary) -> bool: return m.get("down", false)).map(func(m: Dictionary) -> float: return m.x)
	main.swarm(lies[0], _d().gnaw, dt)


## Enemies on the phone that only follows: they glide to where the host has them.
func follow(dt: float) -> void:
	for e in main.enemies:
		e.flash = maxf(0.0, e.flash - dt)
		e.cd = maxf(0.0, e.cd - dt)
		if main.moves.follow(e, dt):
			continue
		if e.moving:
			e.nx += float(e.face) * float(main.tuning[e.kind].speed) * 0.6 * dt
		e.x = lerpf(e.x, e.nx, 1.0 - exp(-dt * 10.0))
		if e.slam > 0.0:
			e.slam -= dt
			if e.slam <= 0.0:
				main._slam(e, main.tuning[e.kind])


## Leads the mate along the trace his phone has sent, a moment late and at the pace he really had: words that come in
## bunches must not throw him about. `lag` grows when the line is uneven.
func _trace(mate: Dictionary, dt: float) -> void:
	var path: Array = mate.path
	if path.is_empty():
		mate.x = lerpf(mate.x, mate.tx, 1.0 - exp(-dt * 14.0))
		return
	var last: Array = path[-1]
	var gap: float = last[0] - mate.lag - mate.clock
	if absf(gap) > 1.0:
		mate.clock = last[0] - mate.lag
	else:
		mate.clock += dt * clampf(1.0 + gap * 2.0, 0.8, 1.2)
	mate.lag = move_toward(mate.lag, float(_d().lag[0]), dt * 0.01)
	if mate.clock > last[0]:                       # nothing to show yet: he waits, and next time we stay further behind
		mate.lag = minf(float(_d().lag[1]), mate.lag + dt)
		mate.clock = last[0]
	while path.size() > 2 and path[1][0] <= mate.clock:
		path.pop_front()
	var a: Array = path[0]
	var b: Array = path[1] if path.size() > 1 else a
	var k := clampf((mate.clock - a[0]) / maxf(0.001, b[0] - a[0]), 0.0, 1.0)
	mate.x = lerpf(a[1], b[1], k)
	var now: Array = b if k >= 1.0 else a
	mate.moving = now[2]
	mate.dash = now[3]


## Moves and draws the other heroes.
func sync(dt: float) -> void:
	if not active():
		return
	main.gun.helping = false
	for m in crew():
		if m.has("node"):
			_sync_mate(m, dt)
			if off(m) and not frozen():               # we fight on without him: he is not on the lane
				_drop_mech(m, false)
				m.node.visible = false


func _sync_mate(mate: Dictionary, dt: float) -> void:
	var g: Node3D = mate.node
	_trace(mate, dt)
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
	main.gun.helping = main.gun.helping or mate.down and not down and not main.moving and main.dash_t <= 0.0 and main.gun.aim < 0.3 and reached(main.hero_x, mate.x)
	if main.gun.helping and mate.down:
		main.hero_face = 1 if mate.x >= main.hero_x else -1
	g.tick(dt, mate.moving and not mate.down, (mate.x - mate.px) * mate.face)
	g.events.clear()
	mate.px = mate.x
	g.visible = not (mate.inv and int(main.play_time * 18.0) % 2 == 0) and not mate.has("mech_body")
	if mate.has("mech_body"):
		_mech_sync(mate, dt)


func _mate_shot(mate: Dictionary, id: String) -> void:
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


func _mate_slash(mate: Dictionary) -> void:
	if not mate.has("node"):
		return
	mate.slash = main.SLASH_TIME
	mate.node.blade_up = not mate.node.blade_up
	main.shot_voice("katana", str(mate.art), 0.95, -5.0)
	main._arc_fx(mate.x, mate.face, mate.node.blade_up, str(mate.art))
