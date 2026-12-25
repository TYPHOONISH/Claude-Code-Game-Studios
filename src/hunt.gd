## The boss hunt: one huge infected, an arena that breaks around him, and a hero who walks and dashes.
## Distance is the defence: every blow lands on a band of the floor (near, middle or far from him) that is shown before it
## comes. His body has parts that break: a broken part takes his blows away, and the player chooses the order (a tap, or the
## distance he keeps). After a blow he stands open and the chest shows. At two marks of his health he changes and so does the
## arena. Any stage becomes a hunt with "hunt": <id>, see stage(). Numbers and words: assets/data/hunt.json.
extends RefCounted

const Words := preload("res://src/words.gd")
const PATH := "res://assets/data/hunt.json"
const PARTS := ["head", "arm_l", "arm_r", "back", "chest"]
const LOOSE := {"head": "head", "arm_l": "arm_b", "arm_r": "arm_f"}     # what flies off when it breaks

var main: Node3D
var d: Dictionary = {}
var b: Dictionary = {}          # the boss hunted now, empty when this is no hunt
var kind := ""                 # whose pictures he wears
var e: Dictionary = {}          # his body among main.enemies, empty until he has come
var parts := {}                 # id -> {hp, max, broken}
var want := ""                 # the part the player has tapped, his until it breaks
var chosen := false             # he has pointed at a part himself in this fight
var phase := 0                  # 0, 1, 2
var move := {}                  # the blow being drawn up {d, t, full, x, dir, i, way, hit}
var open := 0.0                 # s he still stands open
var stun := 0.0                 # s he staggers after losing a part
var change := 0.0               # s of the change into the next phase
var fin := 0.0                  # s left of his end
var after := 0.0                # s the empty arena is looked at
var zones: Array = []           # what lies on the floor {k, x, w, t, warn}
var marks: Array = []           # blows that are being shown {x, t, look, h}
var rubble := {"l": 0.0, "r": 0.0}     # 0..1: how much of the pile at either end has fallen
var falling := {}               # the pile that is coming {side, t, to}
var smoke := 0.0
var fall_t := -1.0              # s until something falls from the ceiling, below 0 nothing does
var rank := 0                   # how many times this one has been beaten before (up to ranks)
var _next := 0.0
var _then := ""
var _last := ""
var _turn := 0.0
var _fire := {"n": 0, "t": 0.0}
var _bite := 0.0
var _pop := 0.0
var _told := {}
var _torn := -1                # parts torn off by the player, counted before the end bursts the rest
var supply := 0.0              # s to the next crate
var _in := false                 # he has come into the arena


func _init(game: Node3D) -> void:
	main = game
	read_words()


## Reads the data in the language that is on.
func read_words() -> void:
	d = Words.tell(JSON.parse_string(FileAccess.get_file_as_string(PATH)))


# ---------------------------------------------------------------- the board
## The line of boss `id`, empty when there is none.
func boss(id: String) -> Dictionary:
	for q in d.bosses:
		if q.id == id:
			return q
	return {}


## How many times he has been beaten, up to the highest rank.
func beaten(id: String) -> int:
	return int(main.meta.s.hunt.get(id, 0))


## He may be hunted once the one before him has fallen.
func unlocked(i: int) -> bool:
	return i == 0 or beaten(d.bosses[i - 1].id) > 0


## The stage of a hunt; `level` is [health, blows] of a crowd as strong as the player.
func stage(id: String, level: Array, r := beaten(id)) -> Dictionary:
	var q := boss(id)
	return {"hunt": id, "place": q.place, "air": q.air, "boss_name": String(q.name).to_upper(), "waves": [{q.body: 1}],
		"hp": float(level[0]) * (1.0 + float(d.rank_hp) * r), "dmg": float(level[1]) * (1.0 + float(d.rank_dmg) * r)}


## What his head is worth now {coins, gems, plans}; `broken`: parts torn off in this fight, each pays more.
func bounty(id: String, broken := 0) -> Dictionary:
	var q := boss(id)
	var r := beaten(id)
	var k := (1.0 + float(d.rank_pay) * r) if r < int(d.ranks) else float(d.again)
	return {"coins": int(round(float(q.coins) * k * (1.0 + float(d.break_pay) * broken) / 10.0)) * 10, "gems": int(round(float(q.gems) * k)) if r < int(d.ranks) else 0, "plans": int(q.plans) if r < int(d.ranks) else 0}


## Trophies make every later hunt easier: per cent of damage.
func trophies() -> int:
	return d.bosses.filter(func(q: Dictionary) -> bool: return beaten(q.id) > 0).size() * int(d.trophy)


# ---------------------------------------------------------------- the fight
## A new fight: a hunt when the stage says so.
func begin() -> void:
	b = boss(String(main.stage.m.get("hunt", "")))
	kind = String(b.get("body", ""))
	e = {}
	parts = {}
	want = ""
	chosen = false
	phase = 0
	move = {}
	open = 0.0
	stun = 0.0
	change = 0.0
	fin = 0.0
	after = 0.0
	zones.clear()
	marks.clear()
	rubble = {"l": 0.0, "r": 0.0}
	falling = {}
	smoke = 0.0
	fall_t = -1.0
	_next = float(d.first)
	_then = ""
	_last = ""
	_turn = 0.0
	_fire = {"n": 0, "t": 0.0}
	_bite = 0.0
	_in = false
	_torn = -1
	supply = float(d.supply)
	_told.clear()
	if on():
		main.lane = main.WORLD_W
		rank = beaten(b.id)


## Is this fight a hunt?
func on() -> bool:
	return not b.is_empty()


## Is he one of the titans, who stand behind the whole arena (src/titan.gd)?
func vast() -> bool:
	return false


## The parts of the one fought now, in the order of their plates.
func ids() -> Array:
	return PARTS


## The parts boss `q` is hunted by, and what the file says about one of them.
func ids_of(_q: Dictionary) -> Array:
	return PARTS


func hint(_q: Dictionary, id: String) -> String:
	return d.hints[id]


## What his habits are, for the file.
func habit(q: Dictionary) -> String:
	return q.habit


## The name on the plate of a part.
func short(id: String) -> String:
	return d.parts[id].short


## What a hit on this part is worth now.
func worth(id: String) -> float:
	return float(d.parts[id].open) if id == "chest" and bared() else float(d.parts[id].mult)


## Is this enemy the hunted one?
func owns(q: Dictionary) -> bool:
	return not e.is_empty() and is_same(q, e)


## The kinds his helpers are of.
func kinds() -> Array:
	return ["walker"] if on() and b.moves.any(func(m: Dictionary) -> bool: return m.kind == "brood") else []


## He walks in from the right.
func enter() -> void:
	var life: float = float(d.hp) * float(b.hp) * main.stage.hp(1)
	e = main._put_enemy(kind, main.off_screen(false, float(b.height)), float(b.height), Color.WHITE, life)
	e.z = -0.3
	e.hit = 1.15
	e.cd = 99.0
	e.face = -1
	main.coop.spawned(e, float(b.height))
	for id in PARTS:
		var m := life * float(d.parts[id].hp)
		parts[id] = {"hp": m, "max": m, "broken": false}
	main.buzz(80)
	main.sfx.play("horn")
	main.sfx.later(0.5, "roar", 0.62)


## Distance of the hero from the middle of him.
func gap() -> float:
	return absf(main.hero_x - float(e.x)) if not e.is_empty() else 99.0


## "near", "mid" or "far".
func zone(far := gap()) -> String:
	return "near" if far < float(d.near) else "mid" if far < float(d.mid) else "far"


## Is the hero behind his back?
func behind() -> bool:
	return not e.is_empty() and signf(main.hero_x - float(e.x)) != signf(float(e.face)) and gap() > 0.2


## Does the chest show?
func bared() -> bool:
	return open > 0.0 or stun > 0.0 or change > 0.0


func broken(id: String) -> bool:
	return parts.has(id) and parts[id].broken


## How many parts are gone, the chest aside.
func torn() -> int:
	if _torn >= 0:
		return _torn
	return parts.values().filter(func(p: Dictionary) -> bool: return p.broken).size()


## The part the next round goes to: the open back or the bared chest first, then the one tapped, then what the distance offers.
func aimed() -> String:
	if e.is_empty():
		return "chest"
	if behind() and not broken("back"):
		return "back"
	if want != "" and not broken(want) and want != "back":
		return want
	if bared():
		return "chest"
	for id in {"near": ["arm_r", "arm_l", "head"], "mid": ["arm_l", "arm_r", "head"], "far": ["head", "arm_l", "arm_r"]}[zone()]:
		if not broken(id):
			return id
	return "chest"


## Where a part is now, world units; it goes with the picture he shows.
func spot(id: String) -> Vector2:
	var pose := 0
	var shown: String = e.node.shown
	if shown == "act1":
		pose = 1
	elif shown == "act2":
		pose = 2
	var at: Array = b.at[id][pose]
	var as_drawn: Vector3 = e.node.stood
	var p := Vector2(float(at[0]), float(at[1]) * as_drawn.z).rotated(as_drawn.y) * float(b.height)
	return Vector2(float(e.x) + (p.x + as_drawn.x) * float(e.face), p.y)


## A hit on him: what the part takes, what he takes. Returns the damage that is left for his health; the last blow
## begins his end instead of killing him on the spot.
func strike(n: float, _how: String) -> float:
	if fin > 0.0 or change > 0.0:
		return 0.0
	var id := aimed()
	var pd: Dictionary = d.parts[id]
	n *= float(d.zone[zone()]) * (1.0 + trophies() / 100.0)
	var p: Dictionary = parts[id]
	var hurt := n * float(pd.mult)
	if id == "chest" and bared():
		hurt = n * float(pd.open)
	if p.broken:                                   # nothing left to tear: every round goes into the wound
		hurt = n * 1.2
	if not p.broken:
		p.hp -= n if id != "chest" or bared() else n * float(pd.mult)
		if p.hp <= 0.0:
			hurt += float(e.hpmax) * float(d.break_dmg)
			_break(id)
	var at := spot(id)
	if _pop <= 0.0:
		_pop = 0.07
		main.fxl.blood(at.x, at.y, 3 if id != "chest" or bared() else 1, signf(at.x - main.hero_x))
		if id == "chest" and not bared():
			main.fxl.clang(at.x, at.y, -signf(at.x - main.hero_x))
	if hurt >= float(e.hp):
		_end()
		return 0.0
	return hurt


func _break(id: String) -> void:
	parts[id].broken = true
	parts[id].hp = 0.0
	if want == id:
		want = ""
	var at := spot(id)
	if not move.is_empty() and move.d.part == id:   # the blow dies with the limb
		move = {}
	stun = float(d.stagger)
	open = 0.0
	main.moves.falls.clear()
	main.shake = 1.0
	main.buzz(70)
	main.sfx.play("gore", 0.7)
	main.sfx.play("roar", 0.9)
	if LOOSE.has(id):
		main._tear(e, LOOSE[id], signf(at.x - main.hero_x), 1.5)
	_spill(at, 16)
	main.fxl.gore(at.x, 3)
	main._floater(at.x, minf(at.y + 0.5, 4.9), Words.t(d.parts[id].name) + "!", Color(1.0, 0.8, 0.3))
	main.loot.append({"x": clampf(float(e.x) - 1.2 * signf(float(e.x) - main.hero_x), main.left_edge + 1.0, main.lane), "kind": "medkit" if torn() % 2 == 1 else "ammo", "t": 0.0})


## The glowing tissue bursts: blood, sparks of its colour, a flash.
func _spill(at: Vector2, n: int) -> void:
	main.fxl.blood(at.x, at.y, n)
	main.fxl._bit("pop", at.x, at.y, Vector2.ZERO, 0.18, {"g": 0.0, "s": 1.3, "c": Color(String(b.tone)).lightened(0.5)})
	for i in range(n):
		main.fxl._bit("spark", at.x, at.y, Vector2(main.fxl.rnd(-6.0, 6.0), main.fxl.rnd(0.0, 7.0)), main.fxl.rnd(0.3, 0.7), {"c": Color(String(b.tone))})


## The turn of the boss: called instead of the habits of the crowd.
func act(dt: float) -> void:
	var dx: float = main.hero_x - float(e.x)
	e.moving = false
	if fin > 0.0:
		return
	if change > 0.0:
		change -= dt
		return
	if stun > 0.0:
		stun -= dt
		e.node.strike = 0.0                           # bent over
		if stun <= 0.0:
			_next = 0.7
		return
	if not move.is_empty():
		_run(dt)
		return
	if open > 0.0:
		open -= dt
		e.node.strike = 0.0
		if open <= 0.0:
			_next = main.rng.randf_range(d.gap[0], d.gap[1]) * float(d.gap_phase[phase])
		return
	if float(e.hp) < float(e.hpmax) * (float(d.phases[phase]) if phase < 2 else -1.0):
		_change()
		return
	if signf(dx) != signf(float(e.face)):              # he is slow to turn: that is when the back shows
		_turn += dt
		if _turn > float(d.turn):
			_turn = 0.0
			e.face = int(signf(dx))
	else:
		_turn = 0.0
		if absf(dx) > float(b.want):
			e.moving = true
			e.x += signf(dx) * float(b.speed) * main.elements.pace(e) * (1.0 + 0.15 * phase) * dt
	if not main.in_view(float(e.x) - 1.0):
		return
	_next -= dt * (float(d.near_rush) if zone() == "near" and not behind() else 1.0)      # who stands under his feet is not left alone
	if _next <= 0.0 and (not behind() or _turn == 0.0):
		_start(_pick())


## Can this blow still be made?
func able(m: Dictionary) -> bool:
	return int(m.get("from", 0)) <= phase and not (m.part != "" and broken(m.part)) and not (m.kind == "brood" and main.enemies.size() > 3)


## The next blow: rather one that reaches the hero where he stands, and not the last one again.
func _pick() -> Dictionary:
	var list: Array = b.moves.filter(able)
	if _then != "":
		var fixed := list.filter(func(m: Dictionary) -> bool: return m.id == _then)
		_then = ""
		if not fixed.is_empty():
			return fixed[0]
	if list.size() > 1:
		list = list.filter(func(m: Dictionary) -> bool: return m.id != _last)
	if list.is_empty():                            # both arms and the head gone: he throws himself about
		return {"id": "flail", "part": "", "kind": "hit", "band": [0, 3.6], "both": true, "warn": 1.3, "dmg": 16, "rest": 2.2, "look": "slam"}
	var bag: Array = []
	for m in list:
		var far := gap()
		for k in range(4 if far >= float(m.band[0]) and far <= float(m.band[1]) else 1):
			bag.append(m)
	return bag[main.rng.randi() % bag.size()]


func _start(m: Dictionary) -> void:
	_last = m.id
	var warn := float(m.warn) * (float(d.blind) if broken("head") else 1.0)
	move = {"d": m, "t": warn, "full": warn, "x": float(e.x), "dir": float(e.face), "i": 0, "way": 0.0, "hit": false}
	if m.kind == "rain":
		move.t = 0.35
	main.sfx.play("roar" if m.get("strong", false) else "rage", 0.8 if m.get("strong", false) else 1.05, -3.0)
	if m.kind == "chain":
		main.sfx.play("horn", 0.7)
	var way := advice()
	var toward := signf(float(e.x) - main.hero_x)
	if m.kind == "brood":
		return
	var word := "СТОЙ НА МЕСТЕ" if way == 0.0 else "ПОДОЙДИ!" if way == toward else "ОТОЙДИ!"
	if m.kind == "rain":
		word = "УЙДИ ИЗ КРУГА!"
	if int(_told.get(m.id, 0)) < 2 or way != 0.0 and int(_told.get(m.id, 0)) < 5:      # it teaches, then it is silent
		_told[m.id] = int(_told.get(m.id, 0)) + 1
		main._floater(main.hero_x, 3.3, Words.t(word), Color(0.6, 1.0, 0.7) if way == 0.0 else Color(1.0, 0.8, 0.3))


## The band that is about to be hit, [from, to, both sides]; empty when no blow is coming.
func band() -> Array:
	if move.is_empty() or move.d.kind in ["rain", "brood"]:
		return []
	var m: Dictionary = move.d
	var q: Array = m.bands[mini(int(move.i), m.bands.size() - 1)] if m.kind == "chain" else m.band
	return [float(q[0]), float(q[1]), bool(m.get("both", false))]


## Would the hero be hurt at x by the blow that is coming or by what lies there?
func danger(x: float) -> bool:
	for z in zones:
		if z.k == "fire" and absf(x - float(z.x)) < float(z.w) + 0.3:
			return true
	for f in main.moves.falls:
		if absf(x - float(f.x)) < float(f.r) + 0.25:
			return true
	if not falling.is_empty() and (x < main.left_edge + float(d.close.by) + 0.4 if falling.side == "l" else x > main.lane + main.CAM_OVER - float(d.close.by) - 0.4):
		return true
	var q := band()
	if q.is_empty() or move.d.kind == "charge" and move.t <= 0.0 and move.hit:
		return false
	var rel: float = (x - float(move.x)) * float(move.dir)
	return absf(rel) >= q[0] - 0.15 and absf(rel) <= q[1] + 0.15 and (q[2] or rel > 0.0)


## Which way the nearest safe place is: -1, 1, or 0 when he stands in one.
func advice() -> float:
	if not danger(main.hero_x):
		return 0.0
	for i in range(1, 60):
		for s in [1.0, -1.0]:
			var x: float = main.hero_x + s * i * 0.2
			if x > main.left_edge + 0.6 and x < main.lane + main.CAM_OVER - 0.6 and not danger(x):
				return s
	return 0.0


func _run(dt: float) -> void:
	var m: Dictionary = move.d
	move.t -= dt
	if move.t > 0.0:
		return
	var part_weak: float = float(d.weak_arm) if m.part == "" and broken("arm_r") and zone() == "near" else 1.0
	match m.kind:
		"charge":
			_charge(m, dt)
			return
		"rain":
			var xs: Array = []
			for i in range(int(m.n) + phase):
				xs.append(snappedf(clampf(main.hero_x + float((i + 1) / 2) * (2.1 if i % 2 == 0 else -2.1), main.left_edge + 0.5, main.lane + main.CAM_OVER - 0.5), 0.01))
			main.moves.drop(xs)
			e.atk = 0.4
		"brood":
			for i in range(int(m.n)):
				main._spawn("walker")
			e.atk = 0.4
		_:
			var q := band()
			e.atk = 0.4
			_show(m, q)
			if danger_band(q):
				main._hurt(float(m.dmg) * part_weak)
				if m.kind == "pull":
					main.pull_v = signf(float(e.x) - main.hero_x) * 13.0
					main._floater(main.hero_x, 3.3, Words.t("ЗАЦЕПИЛ!"), Color(1.0, 0.5, 0.4))
			if m.kind == "chain" and int(move.i) + 1 < m.bands.size():
				move.i = int(move.i) + 1
				move.t = float(m.warn) * 0.92 * (float(d.blind) if broken("head") else 1.0)
				move.full = move.t
				return
	open = float(m.rest)
	_then = String(m.get("then", ""))
	move = {}
	if m.has("then"):                              # the second half follows at once
		open = 0.0
		_next = float(m.rest)
	elif open >= 1.5 and int(_told.get("open", 0)) < 3:
		_told["open"] = int(_told.get("open", 0)) + 1
		main._floater(lerpf(main.hero_x, float(e.x), 0.45), 3.9, Words.t("БЕЙ В ГРУДЬ!"), Color(1.0, 0.9, 0.4))


## Is the hero in the band of the blow that lands now?
func danger_band(q: Array) -> bool:
	var rel: float = (main.hero_x - float(move.x)) * float(move.dir)
	return absf(rel) >= q[0] and absf(rel) <= q[1] and (q[2] or rel > 0.0)


## The blow runs over its band: something happens every step of the way.
func _show(m: Dictionary, q: Array) -> void:
	var strong: bool = m.get("strong", false)
	main.shake = maxf(main.shake, 1.0 if strong else 0.55)
	main.buzz(60 if strong else 30)
	main.bg_pic.startle()
	main.sfx.play({"fire": "fire", "bell": "horn", "steam": "boom", "root": "slam", "claw": "katana", "hook": "dash"}.get(m.look, "slam"), 0.8)
	if m.look == "bell":
		main.sfx.play("boom", 0.6, -4.0)
	var far := minf(q[1], 11.0)
	for s in ([1.0, -1.0] if q[2] else [1.0]):
		var way: float = q[0] + 0.4
		while way < far:
			marks.append({"x": float(move.x) + s * float(move.dir) * way, "t": -0.028 * (way - q[0]), "look": m.look, "dir": s * float(move.dir), "h": main.rng_fx.randf_range(0.8, 1.25), "fresh": true})
			way += 0.75


func _charge(m: Dictionary, dt: float) -> void:
	var step := float(m.speed) * dt
	var to := clampf(float(e.x) + float(move.dir) * step, main.left_edge + 1.4, main.lane + main.CAM_OVER - 1.4)
	move.way += step
	e.moving = true
	if int(move.way * 1.4) != int((move.way - step) * 1.4):
		main.fxl.dust(e.x, -move.dir, 2.4)
	main.shake = maxf(main.shake, 0.3)
	var start: float = (main.hero_x - float(move.x)) * float(move.dir)
	if not move.hit and start > float(m.band[0]) and signf(main.hero_x - float(e.x)) != signf(main.hero_x - to):
		move.hit = true                              # one who stood right in front of him is stepped over
		main._hurt(float(m.dmg))
	var wall := absf(to - float(e.x)) < step * 0.5
	e.x = to
	if wall or move.way >= float(m.band[1]):
		if wall:                                     # he runs into the end of the arena: longer open, dust from the ceiling
			main.shake = 1.0
			main.sfx.play("boom", 0.8)
			main.fxl.slam(e.x, 2.0)
		open = float(m.rest) * (1.25 if wall else 1.0)
		e.atk = 0.4
		move = {}
		_turn = 0.0


# ---------------------------------------------------------------- phases and the arena
func _change() -> void:
	phase += 1
	change = float(d.change)
	open = 0.0
	e.phase2 = true
	main.sfx.play("roar", 0.6)
	main.sfx.later(0.6, "boom", 0.7)
	main.buzz(90)
	main._floater(float(e.x), 4.9, Words.t("ОН МЕНЯЕТСЯ") if phase == 1 else Words.t("ПОСЛЕДНЯЯ ЯРОСТЬ"), Color(1.0, 0.35, 0.35))
	for a in b.arena[phase - 1]:
		match a.k:
			"fire":
				_fire.n = int(a.n)
				_fire.t = 1.0
			"growth":
				for i in range(int(a.n)):
					_lay("growth", float(d.growth.w), 0.0)
			"smoke": smoke = maxf(smoke, 0.01)
			"fall": fall_t = 3.0
			"close":
				var side := "l" if main.hero_x - main.left_edge > main.lane + main.CAM_OVER - main.hero_x else "r"      # the end that is further from the hero
				if rubble[side] == 0.0:
					falling = {"side": side, "t": float(d.close.warn)}


## Puts something on the floor where nothing lies yet.
func _lay(k: String, w: float, warn: float) -> void:
	for tries in range(12):
		var x: float = main.rng.randf_range(main.left_edge + w + 0.5, main.lane + main.CAM_OVER - w - 0.5)
		if zones.all(func(z: Dictionary) -> bool: return absf(float(z.x) - x) > float(z.w) + w + 1.6):
			zones.append({"k": k, "x": x, "w": w, "t": 0.0, "warn": warn})
			return


## How much slower the hero goes where he stands.
func drag() -> float:
	return float(d.growth.slow) if on() and zones.any(func(z: Dictionary) -> bool: return z.k == "growth" and absf(main.hero_x - float(z.x)) < float(z.w)) else 1.0


func tick(dt: float) -> void:
	if not on():
		return
	_pop -= dt
	after = maxf(0.0, after - dt)
	for m in marks.duplicate():
		m.t += dt
		if m.fresh and m.t >= 0.0:
			m.fresh = false
			_burst(m)
		if m.t > 0.7:
			marks.erase(m)
	if smoke > 0.0:
		smoke = minf(1.0, smoke + dt * 0.4)
	if fin > 0.0:
		_dying(dt)
		return
	if e.is_empty() or float(e.hp) <= 0.0:
		return
	if fall_t > 0.0 and change <= 0.0:
		fall_t -= dt
		if fall_t <= 0.0:
			fall_t = main.rng.randf_range(d.fall.every[0], d.fall.every[1])
			main.moves.drop([main.hero_x, main.hero_x + (2.4 if main.rng.randf() < 0.5 else -2.4)])
	supply -= dt
	if supply <= 0.0 and change <= 0.0:              # a crate comes down between the hunter and the beast, or behind it
		supply = float(d.supply)
		main.loot.append({"x": clampf(main.hero_x + (3.0 if main.rng.randf() < 0.5 else -3.0), main.left_edge + 1.0, main.lane + main.CAM_OVER - 1.0), "kind": _crate(), "t": 0.0})
	_burn(dt)
	if not falling.is_empty():
		falling.t -= dt
		if falling.t <= 0.0:
			_close()
	for s in rubble:
		if rubble[s] > 0.0:
			rubble[s] = minf(1.0, rubble[s] + dt * 3.0)
	_in = _in or float(e.x) < main.lane + main.CAM_OVER - 1.4
	if _in:
		e.x = clampf(float(e.x), main.left_edge + 1.4, main.lane + main.CAM_OVER - 1.4)


## What the next crate holds.
func _crate() -> String:
	return "ammo"


func _burn(dt: float) -> void:
	var f: Dictionary = d.fire
	for z in zones.duplicate():
		z.t += dt
		if z.k != "fire":
			continue
		if z.t > float(z.warn) + float(f.burn):
			zones.erase(z)
		elif z.t > float(z.warn) and main.rng_fx.randf() < dt * 16.0:
			main.fxl.lick(float(z.x) + main.rng_fx.randf_range(-1.0, 1.0) * float(z.w), 0.15)
	if int(_fire.n) > 0:
		_fire.t -= dt
		if _fire.t <= 0.0:
			_fire.t = float(f.warn) + float(f.burn) + float(f.calm)
			for i in range(int(_fire.n)):
				_lay("fire", float(f.w), float(f.warn))
	_bite -= dt
	if _bite <= 0.0 and zones.any(func(z: Dictionary) -> bool: return z.k == "fire" and z.t > float(z.warn) and absf(main.hero_x - float(z.x)) < float(z.w)):
		_bite = float(f.every)
		main._hurt(float(f.dmg))


## The end of the arena comes down and stays down.
func _close() -> void:
	var by := float(d.close.by)
	rubble[falling.side] = 0.05
	var left: bool = falling.side == "l"
	falling = {}
	main.shake = 1.0
	main.sfx.play("boom", 0.6)
	main.sfx.later(0.2, "slam", 0.7)
	main.bg_pic.startle()
	if left:
		if main.hero_x < main.left_edge + by:
			main._hurt(float(d.close.dmg))
		main.left_edge += by
	else:
		if main.hero_x > main.lane + main.CAM_OVER - by:
			main._hurt(float(d.close.dmg))
		main.lane -= by
	var x: float = main.left_edge if left else main.lane + main.CAM_OVER
	for i in range(4):
		main.fxl.slam(x, 1.6)
	zones = zones.filter(func(z: Dictionary) -> bool: return z.x > main.left_edge and z.x < main.lane + main.CAM_OVER)


# ---------------------------------------------------------------- his end
func _end() -> void:
	fin = 3.0
	_torn = torn()
	move = {}
	open = 0.0
	stun = 0.0
	zones = zones.filter(func(z: Dictionary) -> bool: return z.k != "fire")
	falling = {}
	main.moves.falls.clear()
	main.spits.clear()
	main.sfx.play("roar", 0.5)
	main.buzz(120)
	for k in main.enemies.duplicate():
		if not owns(k) and k.hp > 0.0:
			main._damage(k, 99999.0, "grenade", "grenade")


## Time runs slower while he falls apart.
func slow() -> float:
	return 0.45 if fin > 1.2 else 1.0


func _dying(dt: float) -> void:
	main.inv = maxf(main.inv, 0.2)
	var was := fin
	fin -= dt
	if int(was * 3.4) != int(fin * 3.4) and fin > 0.35:      # part after part bursts
		var id: String = PARTS[main.rng_fx.randi() % PARTS.size()]
		var at := spot(id)
		_spill(at, 14)
		main.sfx.play("gore", main.rng_fx.randf_range(0.6, 0.9))
		main.shake = maxf(main.shake, 0.6)
		if not broken(id) and LOOSE.has(id):
			parts[id].broken = true
			main._tear(e, LOOSE[id], signf(at.x - main.hero_x), 1.4)
	if fin <= 0.0:
		fin = 0.0
		after = 2.2
		main.fxl.boom(float(e.x), 3.2)
		main.sfx.play("boom", 0.6)
		main.shake = 1.0
		main.buzz(150)
		e.hp = 0.0
		main._killed(e, "grenade", "grenade")


## The last blow is being shown, or the arena is still looked at: the results wait.
func busy() -> bool:
	return on() and (fin > 0.0 or after > 0.0)


# ---------------------------------------------------------------- the camera
## How close the picture is: it leans in before a strong blow, a phase and the end, and is calm the rest of the time.
func lean() -> float:
	if not on() or e.is_empty() or main.mode != "play":
		return 1.0
	if fin > 0.0:
		return 1.26
	if change > 0.0:
		return 1.16
	if not move.is_empty() and move.d.get("strong", false) and move.t > 0.0:
		return 1.0 + 0.1 * smoothstep(0.0, 0.7, 1.0 - move.t / move.full)
	return 1.0


## How far the picture is moved from the hero towards the boss.
func look() -> float:
	if e.is_empty() or float(e.hp) <= 0.0:
		return 1.5
	var dx: float = float(e.x) - main.hero_x
	return clampf(dx * (0.5 if fin <= 0.0 else 0.8), -4.2, 4.2) if absf(dx) < 14.0 else 2.0


## 0..1: how far he has drawn himself up before the blow, for the picture.
func rise() -> float:
	if change > 0.0 or fin > 0.0:
		return 1.0
	return smoothstep(0.0, 0.5, 1.0 - move.t / move.full) if not move.is_empty() and move.t > 0.0 else 0.0


# ---------------------------------------------------------------- drawing
func _burst(m: Dictionary) -> void:
	match m.look:
		"slam":
			main.fxl.dust(m.x, 0.0, 3.0)
			main.fxl._bit("rock", m.x, 0.1, Vector2(main.fxl.rnd(-2.0, 2.0), main.fxl.rnd(3.0, 7.0)), 1.3, {"vr": main.fxl.rnd(-12, 12), "bounce": true, "s": main.fxl.rnd(0.8, 1.7)})
		"fire":
			for i in range(3):
				main.fxl._bit("fire", m.x, main.fxl.rnd(0.3, 2.2), Vector2(float(m.dir) * main.fxl.rnd(1.0, 4.0), main.fxl.rnd(0.2, 1.6)), main.fxl.rnd(0.35, 0.7), {"g": -1.0, "s": main.fxl.rnd(0.7, 1.2)})
		"steam":
			for i in range(3):
				main.fxl._bit("smoke", m.x, main.fxl.rnd(0.3, 2.0), Vector2(float(m.dir) * main.fxl.rnd(0.5, 3.0), main.fxl.rnd(0.4, 1.8)), main.fxl.rnd(0.6, 1.1), {"g": 0.0, "s": main.fxl.rnd(0.5, 0.9), "c": Color(0.95, 0.97, 1.0, 0.5)})
		"dust", "root": main.fxl.dust(m.x, 0.0, 2.4)


func _strip(l: Node2D, x0: float, x1: float, U: float, half := 0.2) -> PackedVector2Array:
	var up := Vector2(0.0, half * U)
	return PackedVector2Array([l.at(x0, 0.02) - up, l.at(x1, 0.02) - up, l.at(x1, 0.02) + up, l.at(x0, 0.02) + up])


## The floor under the fighters: growth, fire that is coming, the band of the blow.
func draw_on(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	if not on():
		return
	_floor(c, l, U, clock)
	_reach(c, l, U, clock)


## What lies on the floor of the arena.
func _floor(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	for z in zones:
		if z.k == "growth":
			var a := clampf(float(z.t) * 0.8, 0.0, 1.0)
			c.draw_set_transform(l.at(z.x, 0.0), 0.0, Vector2(1.0, 0.2))
			l.Living.spot(c, Vector2.ZERO, float(z.w) * U * a, Color(0.35, 0.03, 0.12, 0.85))
			for i in range(9):
				var way := Vector2.from_angle(i * TAU / 9.0 + 0.3 * sin(i * 5.0))
				var far: float = float(z.w) * U * a * (0.75 + 0.3 * absf(sin(i * 2.3)))
				c.draw_polyline(PackedVector2Array([way * far * 0.2, way.rotated(0.25) * far * 0.6, way * far]), Color(0.75, 0.1, 0.22, 0.9), 9.0)
			c.draw_set_transform(Vector2.ZERO)
			for i in range(4):
				var p: Vector2 = l.at(float(z.x) + (i - 1.5) * float(z.w) * 0.45, 0.06 + 0.05 * (i % 2))
				var r: float = (0.13 + 0.05 * (i % 3)) * U * a * (1.0 + 0.1 * sin(clock * 3.0 + i * 2.0))
				c.draw_circle(p, r + 4.0, Color(0.12, 0.01, 0.05))
				c.draw_circle(p, r, Color(0.78, 0.14, 0.24))
				c.draw_circle(p + Vector2(-r * 0.3, -r * 0.35), r * 0.35, Color(1.0, 0.6, 0.5))
		elif z.k == "fire":
			var lit: bool = z.t > float(z.warn)
			var beat := 0.5 + 0.5 * sin(clock * 9.0)
			c.draw_colored_polygon(_strip(l, float(z.x) - float(z.w), float(z.x) + float(z.w), U, 0.14), Color(1.0, 0.45, 0.05, 0.34 if lit else 0.14 + 0.16 * beat))
	if not falling.is_empty():
		var by := float(d.close.by)
		var x0: float = main.left_edge if falling.side == "l" else main.lane + main.CAM_OVER - by
		c.draw_colored_polygon(_strip(l, x0, x0 + by, U), Color(1.0, 0.7, 0.2, 0.2 + 0.2 * sin(clock * 16.0)))


## The band the coming blow will hit.
func _reach(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	var q := band()
	if q.is_empty() or move.t <= 0.0:
		return
	var u: float = 1.0 - move.t / move.full
	for s in ([1.0, -1.0] if q[2] else [1.0]):
		var way: float = s * float(move.dir)
		var x0: float = float(move.x) + way * q[0]
		var x1: float = float(move.x) + way * minf(q[1], 13.0)
		c.draw_colored_polygon(_strip(l, x0, x1, U), Color(1.0, 0.14, 0.08, 0.24 + 0.08 * sin(clock * 14.0)))
		c.draw_colored_polygon(_strip(l, x0, lerpf(x0, x1, u), U), Color(1.0, 0.22, 0.08, 0.36))
		for x in [x0, x1]:
			c.draw_line(l.at(x, 0.02) + Vector2(0, -0.2 * U), l.at(x, 0.02) + Vector2(0, 0.2 * U), Color(1.0, 0.75, 0.35, 0.95), 7.0)


## Before the figures: the living tissue on his body, roots, the piles of rubble, smoke.
func draw_over(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	if not on():
		return
	if not e.is_empty() and float(e.hp) > 0.0:
		var now := aimed()
		for id in PARTS:
			if id == "back" and not behind() and not broken("back"):
				continue
			_tissue(c, l, U, clock, id, id == now and fin <= 0.0)
		if not move.is_empty() and move.d.look == "hook" and move.t > 0.0:
			var hand := spot("arm_l")
			var turn: float = clock * 11.0
			_chain(c, l.at(hand.x, hand.y), l.at(hand.x + cos(turn) * 1.1, hand.y + sin(turn) * 1.1), U)
	_blows(c, l, U, clock)


## The traces of the blows, the rubble and the smoke.
func _blows(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	for m in marks:
		if m.t < 0.0:
			continue
		var u: float = m.t / 0.7
		var p: Vector2 = l.at(m.x, 0.0)
		match m.look:
			"root":
				var h: float = 2.3 * U * float(m.h) * sin(minf(1.0, u * 1.6) * PI * 0.5) * (1.0 - smoothstep(0.6, 1.0, u))
				var w := 0.2 * U
				var tip := p + Vector2(0.25 * U * sin(float(m.x) * 7.0), -h)
				var out := PackedVector2Array([p + Vector2(-w, 6), p + Vector2(-w * 0.5, -h * 0.5), tip, p + Vector2(w * 0.7, -h * 0.4), p + Vector2(w, 6)])
				c.draw_polygon(out, PackedColorArray([Color(0.2, 0.04, 0.09), Color(0.4, 0.08, 0.14), Color(1.0, 0.45, 0.35), Color(0.55, 0.1, 0.16), Color(0.2, 0.04, 0.09)]))
				out.append(out[0])
				c.draw_polyline(out, Color(0.05, 0.01, 0.04), 6.0)
			"claw":
				for i in range(3):
					var from := p + Vector2(-0.3 * U + i * 0.22 * U, -2.4 * U)
					c.draw_line(from, from.lerp(from + Vector2(0.5 * U * float(m.dir), 2.0 * U), minf(1.0, u * 3.0)), Color(1.0, 0.35, 0.4, (1.0 - u) * 0.9), 7.0 * (1.0 - u) + 1.0)
			"bell":
				c.draw_line(p, p + Vector2(0, -3.4 * U * float(m.h) * (1.0 - u)), Color(0.55, 1.0, 0.45, (1.0 - u) * 0.75), 16.0 * (1.0 - u) + 2.0)
			"hook":
				if u < 0.5 and not e.is_empty():
					var hand := spot("arm_l")
					_chain(c, l.at(hand.x, hand.y), l.at(lerpf(hand.x, m.x, minf(1.0, u * 5.0)), 1.4), U)
	for s in rubble:
		if rubble[s] > 0.0:
			_pile(c, l, U, main.left_edge if s == "l" else main.lane + main.CAM_OVER, -1.0 if s == "l" else 1.0, rubble[s])
	if smoke > 0.0:
		for i in range(9):
			var x: float = main.cam.position.x - 9.0 + fposmod(i * 2.37 + clock * (0.25 + 0.05 * (i % 3)), 18.0)
			l._fog_at(l.at(x, 0.5 + 0.35 * (i % 3)), U * 1.7, Color(0.2, 0.15, 0.22, 0.26 * smoke), 2, clock * 0.1 + i)


func _chain(c: CanvasItem, from: Vector2, to: Vector2, U: float) -> void:
	c.draw_line(from, to, Color(0.06, 0.04, 0.08), 11.0)
	var n := maxi(2, int(from.distance_to(to) / 18.0))
	for i in range(n):
		c.draw_circle(from.lerp(to, float(i) / n), 5.0, Color(0.62, 0.62, 0.7))
	var way := (to - from).normalized()
	c.draw_arc(to, 0.17 * U, way.angle() - 1.9, way.angle() + 1.5, 14, Color(0.06, 0.04, 0.08), 15.0)
	c.draw_arc(to, 0.17 * U, way.angle() - 1.9, way.angle() + 1.5, 14, Color(0.8, 0.8, 0.88), 8.0)


## Infected tissue on a part of his body: it beats and glows, closed over on the chest until he stands open; a hole
## where the part has been torn off. The one aimed at wears a ring with what it still bears.
func _tissue(c: CanvasItem, l: Node2D, U: float, clock: float, id: String, now: bool) -> void:
	var at := spot(id)
	var p: Vector2 = l.at(at.x, at.y)
	var tone := Color(String(b.tone))
	var r: float = float(d.parts[id].r) * U
	var gone: bool = broken(id)
	var shut: bool = id == "chest" and not bared() and not gone
	var beat := 1.0 + 0.09 * sin(clock * (4.0 + phase * 2.0) + PARTS.find(id)) * (0.3 if shut else 1.0)
	var blob := func(size: float, seed_n: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in range(14):
			pts.append(p + Vector2.from_angle(i * TAU / 14.0) * size * (0.86 + 0.17 * sin(i * 2.6 + seed_n) + 0.05 * sin(clock * 3.0 + i)))
		return pts
	if gone:
		c.draw_colored_polygon(blob.call(r * 0.85, 2.0), Color(0.05, 0.0, 0.03, 0.95))
		c.draw_colored_polygon(blob.call(r * 0.6, 4.0), Color(0.42, 0.03, 0.08))
		c.draw_colored_polygon(blob.call(r * 0.32, 1.0), Color(0.12, 0.0, 0.03))
		return
	for i in range(6):                               # veins
		var a := i * TAU / 6.0 + 0.4 * sin(i * 3.1)
		var far := r * (1.5 + 0.4 * absf(sin(i * 1.7)))
		c.draw_polyline(PackedVector2Array([p + Vector2.from_angle(a) * r * 0.7, p + Vector2.from_angle(a + 0.22) * far * 0.8, p + Vector2.from_angle(a - 0.1) * far]), Color(tone.darkened(0.45), 0.85), 5.0)
	c.draw_colored_polygon(blob.call(r * 1.08 * beat, 0.0), Color(0.08, 0.01, 0.05))
	c.draw_colored_polygon(blob.call(r * 0.9 * beat, 0.0), tone.darkened(0.62 if shut else 0.35))
	if shut:                                         # ribs grown over it
		for i in range(3):
			var y := (i - 1) * r * 0.5
			c.draw_line(p + Vector2(-r * 0.7, y - 3), p + Vector2(r * 0.7, y + 3), Color(0.08, 0.03, 0.06), 9.0)
			c.draw_line(p + Vector2(-r * 0.66, y - 4), p + Vector2(r * 0.66, y + 2), Color(0.62, 0.55, 0.5), 4.5)
	else:
		c.draw_colored_polygon(blob.call(r * 0.58 * beat, 1.5), tone)
		c.draw_circle(p + Vector2(-r * 0.16, -r * 0.18), r * 0.24 * beat, tone.lightened(0.65))
	if now:
		var left := clampf(float(parts[id].hp) / float(parts[id].max), 0.0, 1.0)
		var big := r * 1.45 + 3.0 * sin(clock * 6.0)
		c.draw_arc(p, big, 0.0, TAU, 40, Color(0.05, 0.02, 0.06, 0.8), 10.0)
		c.draw_arc(p, big, -PI * 0.5, -PI * 0.5 + TAU * left, 40, Color(1.0, 0.9, 0.45), 5.5)


## The glow of the tissue, added to the light of the picture.
func draw_light(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	if not on():
		return
	if not e.is_empty() and float(e.hp) > 0.0:
		for id in PARTS:
			if broken(id) or id == "back" and not behind():
				continue
			var at := spot(id)
			var shut: bool = id == "chest" and not bared()
			l._dot(c, l.at(at.x, at.y), float(d.parts[id].r) * U * (2.6 if id == "chest" else 2.0), Color(Color(String(b.tone)), (0.1 if shut else 0.42) + 0.08 * sin(clock * 4.0)))
	for z in zones:
		if z.k == "fire" and z.t > float(z.warn):
			l._dot(c, l.at(z.x, 0.5), float(z.w) * U * 1.5, Color(1.0, 0.45, 0.1, 0.35 + 0.06 * sin(clock * 13.0)))


## A pile of what has come down, against the end of the arena.
func _pile(c: CanvasItem, l: Node2D, U: float, x: float, side: float, u: float) -> void:
	var tone := Color(0.33, 0.29, 0.37)
	for i in range(13):
		var row := 0 if i < 5 else 1 if i < 9 else 2 if i < 12 else 3
		var col: int = i - [0, 5, 9, 12][row]
		var h: float = (0.35 + row * 0.62) + (1.0 - u) * 6.0
		var q: Vector2 = l.at(x + side * (2.1 - row * 0.25 - col * 0.62) , h)
		var r: float = (0.46 + 0.1 * sin(i * 3.7)) * U
		var pts := PackedVector2Array()
		for k in range(7):
			pts.append(q + Vector2.from_angle(k * TAU / 7.0 + i) * r * (0.85 + 0.2 * sin(k * 2.1 + i * 1.3)))
		c.draw_colored_polygon(pts, tone.darkened(0.25 * ((i * 5) % 3) * 0.5))
		var top := PackedVector2Array([pts[4].lerp(q, 0.1), pts[5].lerp(q, 0.1), pts[6].lerp(q, 0.1), q])
		c.draw_colored_polygon(top, tone.lightened(0.16))
		pts.append(pts[0])
		c.draw_polyline(pts, Color(0.05, 0.03, 0.08), 7.0)


## How he looks: [tint, coat, how much of it]: each phase shows on him.
func dress() -> Array:
	if fin > 0.0:
		return [Color(1.0, 0.55, 0.5), "lava", 0.35 + 0.25 * sin(fin * 30.0)]
	return [[Color.WHITE, "", 0.0], [Color(1.0, 0.84, 0.82), "lava", 0.12], [Color(1.0, 0.68, 0.66), "lava", 0.26]][phase]
