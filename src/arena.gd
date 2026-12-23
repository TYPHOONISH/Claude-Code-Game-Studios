## Reasons to come back after the story: the endless Tower, an event that changes every week, contracts of the week and a
## welcome after a long absence. Makes the stages (dictionaries for src/stage.gd) and keeps the player's marks in meta.s.
## The same week or floor is the same for everybody. Numbers: assets/data/arena.json.
extends RefCounted

const Words := preload("res://src/words.gd")
const PATH := "res://assets/data/arena.json"

var main: Node3D
var d: Dictionary = {}


func _init(game: Node3D) -> void:
	main = game
	read_words()


## Reads the data in the language that is on.
func read_words() -> void:
	d = Words.tell(JSON.parse_string(FileAccess.get_file_as_string(PATH)))


## One wave of `budget` out of `kinds`; walkers fill what is left.
func crowd(rng: RandomNumberGenerator, kinds: Array, budget: float) -> Dictionary:
	var out := {}
	var pool := kinds.duplicate()
	var many := mini(pool.size(), rng.randi_range(2, 3))
	var left := budget
	for i in range(many):
		var k: String = pool.pop_at(rng.randi() % pool.size())
		var n := clampi(int(budget / many / float(d.cost[k])), 1, 3 if float(d.cost[k]) >= 7.0 else 12)
		out[k] = n
		left -= n * float(d.cost[k])
	if left >= 1.0:
		out["walker"] = int(out.get("walker", 0)) + int(left)
	return out


# ---------------------------------------------------------------- the Tower
## The rules of a floor, from 1 and up for ever.
func tower_floor(n: int) -> Dictionary:
	var t: Dictionary = d.tower
	var rng := RandomNumberGenerator.new()
	rng.seed = n * 6151 + 17
	var kind: String = t.kinds[(n - 1) % t.kinds.size()]
	var known := mini(t.crowd.size(), 3 + n / 2)
	var kinds: Array = t.crowd.slice(0, known)
	var budget := minf(float(t.budget_max), float(t.budget) + float(t.budget_step) * n)
	var s := {"id": "tower_%d" % n, "place": t.places[((n - 1) / 5) % t.places.size()], "air": t.airs[rng.randi() % t.airs.size()],
		"hp": 1.0 + float(t.hp) * (n - 1), "dmg": 1.0 + float(t.dmg) * (n - 1), "elite": minf(0.22, 0.04 + 0.004 * n), "pace": maxf(0.4, 0.75 - 0.006 * n), "crowd": mini(13, 9 + n / 15)}
	if n > 10 and n % 3 == 0:
		var mods: Array = main.meta.d.mods.keys()
		s.mod = mods[rng.randi() % mods.size()]
	var waves: Array = []
	for i in range({"waves": 5, "foe": 3, "boss": 3}.get(kind, 6)):
		waves.append(crowd(rng, kinds, budget * (0.85 + 0.08 * i)))
	match kind:
		"kills": s.merge({"goal": "kills", "target": mini(120, 45 + n)})
		"clock": s.merge({"goal": "kills", "target": mini(60, 28 + n / 3), "limit": 90, "pace": 0.4})
		"survive": s.merge({"goal": "survive", "target": mini(150, 75 + n)})
		"collect": s.merge({"goal": "collect", "target": mini(16, 8 + n / 8)})
		"foe":
			var big: Array = kinds.filter(func(k: String) -> bool: return not k in ["krasnukh", "diver"])
			s.merge({"foe": big[rng.randi() % big.size()], "boss_name": t.bosses[rng.randi() % t.bosses.size()]})
			waves.append({"foe": 1, "walker": 4})
		"boss":
			s.merge({"boss_name": t.bosses[(n / 10 - 1) % t.bosses.size()], "boss_hp": 1.3})
			waves.append({"boss": 1, "walker": 4})
	s.waves = waves
	return s


## What the first victory on a floor pays.
func tower_pay(n: int) -> Dictionary:
	var t: Dictionary = d.tower
	var out := {"coins": mini(int(t.coins_max), int(t.coins) + int(t.coins_step) * n)}
	if n % int(t.milestone) == 0:
		out.gems = mini(int(t.gems_max), int(t.gems) + int(t.gems_step) * (n / int(t.milestone) - 1))
		out.plans = int(t.plans)
	return out


# ---------------------------------------------------------------- the event of the week
## The event of the week this day belongs to.
func event(day: int) -> Dictionary:
	return d.event.list[posmod(main.meta.week(day), d.event.list.size())]


## Days until the next one, today included.
func event_left(day: int) -> int:
	return 7 - posmod(day + 3, 7)


## The event as a stage: as strong as the furthest stage of the story this player has reached.
func event_stage(day: int) -> Dictionary:
	var e := event(day)
	var level: Array = main.strength()
	var rng := RandomNumberGenerator.new()
	rng.seed = main.meta.week(day) * 389
	var s := {"id": "event", "goal": "survive", "target": int(d.event.time), "place": e.place, "air": e.air, "hp": level[0], "dmg": level[1], "grow": 0.06,
		"elite": float(e.elite), "pace": float(e.get("pace", d.event.sleep)), "crowd": int(e.alive), "purse": int(e.get("purse", 1)), "waves": []}
	if e.has("mod"):
		s.mod = e.mod
	for i in range(8):
		var w := {}
		var budget := 14.0 + i * 2.0
		for k in e.crowd:
			w[k] = clampi(int(budget / e.crowd.size() / float(d.cost[k])), 1, 14)
		s.waves.append(w)
	return s


## Points of a run of the event.
func event_points(kills: int, combo: int, champions: int) -> int:
	var e: Dictionary = d.event
	return kills * int(e.per_kill) + combo * int(e.per_combo) + champions * int(e.per_champion)


## Adds the points; returns the steps of the ladder that opened.
func event_add(points: int) -> Array:
	var s: Dictionary = main.meta.s
	var out: Array = []
	for r in d.event.ladder:
		if s.event_pts < int(r.at) and s.event_pts + points >= int(r.at):
			out.append(r)
	s.event_pts += points
	return out


## The next step of the ladder, empty at the top.
func event_next() -> Dictionary:
	for r in d.event.ladder:
		if int(main.meta.s.event_pts) < int(r.at):
			return r
	return {}


# ---------------------------------------------------------------- weeks and absences
## Starts a new week when its Monday has come, and notes how long the player was away.
func new_day(day: int) -> void:
	var s: Dictionary = main.meta.s
	if int(s.seen_day) > 0 and day - int(s.seen_day) >= int(d.comeback.from):
		s.away = mini(day - int(s.seen_day), int(d.comeback.days))
	s.seen_day = maxi(day, int(s.seen_day))
	var w: int = main.meta.week(day)
	if int(s.week_no) == w:
		return
	s.week_no = w
	s.event_pts = 0
	s.pact_chest = false
	s.pacts = []
	var rng := RandomNumberGenerator.new()
	rng.seed = w * 7331
	var ids := range(d.pacts.size())
	for k in range(int(d.pacts_a_week)):
		s.pacts.append({"i": ids.pop_at(rng.randi() % ids.size()), "n": 0, "got": false})


## Counts something for the contracts of the week, as meta.add() and meta.best() do for the tasks of the day.
func count(what: String, n: int, best: bool) -> void:
	for p in main.meta.s.pacts:
		var pd: Dictionary = d.pacts[p.i]
		if pd.what == what and pd.get("best", false) == best:
			p.n = mini(maxi(int(p.n), n) if best else int(p.n) + n, int(pd.n))


func pact_done(i: int) -> bool:
	var p: Array = main.meta.s.pacts
	return i < p.size() and int(p[i].n) >= int(d.pacts[p[i].i].n)


func take_pact(i: int) -> Dictionary:
	if not pact_done(i) or main.meta.s.pacts[i].got:
		return {}
	main.meta.s.pacts[i].got = true
	return d.pacts[main.meta.s.pacts[i].i]


## The chest of the week waits for all the contracts.
func chest_ready() -> bool:
	return not main.meta.s.pact_chest and not main.meta.s.pacts.is_empty() and main.meta.s.pacts.all(func(p: Dictionary) -> bool: return p.got)


func take_chest() -> Dictionary:
	if not chest_ready():
		return {}
	main.meta.s.pact_chest = true
	return d.chest


## The present for coming back, empty when nobody was away.
func comeback() -> Dictionary:
	var n := int(main.meta.s.away)
	return {} if n <= 0 else {"coins": n * int(d.comeback.coins), "gems": n * int(d.comeback.gems), "boost": int(d.comeback.boost)}


## Something of the week waits to be taken.
func waiting() -> bool:
	return chest_ready() or range(main.meta.s.pacts.size()).any(func(i: int) -> bool: return pact_done(i) and not main.meta.s.pacts[i].got)
