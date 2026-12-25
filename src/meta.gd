## Everything the player keeps between fights: statistics, skills, daily tasks, gifts, achievements, heroes,
## the season pass, the bestiary and settings. Pure state and rules: no nodes, no clock of its own
## (the caller passes the day), so every rule can be tested. Numbers: assets/data/meta.json.
extends RefCounted

const Words := preload("res://src/words.gd")

const PATH := "res://assets/data/meta.json"
const STORY := "res://assets/data/story.json"

var d: Dictionary = {}          # meta.json
var story: Dictionary = {}      # story.json
var s: Dictionary = {}          # the saved state, see fresh()
var arena: RefCounted            # counts for the contracts of the week (src/arena.gd), null in tests of this file alone


func _init() -> void:
	read_words()
	s = fresh()


## Reads the data in the language that is on; the state of the player does not change.
func read_words() -> void:
	d = Words.tell(JSON.parse_string(FileAccess.get_file_as_string(PATH)))
	story = Words.tell(JSON.parse_string(FileAccess.get_file_as_string(STORY)))


## The state of a new player.
func fresh() -> Dictionary:
	return {"stats": {}, "seen": {}, "study": {}, "skills": {}, "set": (d.settings as Dictionary).duplicate(),
		"gift_day": 0, "gift_n": 0, "task_day": 0, "tasks": [], "feats": {}, "scenes": {}, "heroes": {"vesper": true}, "hero": "vesper",
		"pass_xp": 0, "pass_free": {}, "pass_gold": {}, "gold": false, "vip": false, "vip_day": 0, "daily_day": 0, "chest_day": 0, "bought": {},
		"tower": 0, "week_no": 0, "event_pts": 0, "pacts": [], "pact_chest": false, "seen_day": 0, "away": 0,
		"econ": 0, "board": {}, "board_paid": 0, "season": 0, "plans": 0, "boost": 0, "ability": "", "told": {}, "trail": {}, "hunt": {}, "sale_week": 0, "won_day": {}, "avatar": ""}


## Takes a saved state; keys a newer version added keep their first values.
func restore(saved: Dictionary) -> void:
	s = fresh()
	for k in saved:
		if s.has(k) and typeof(saved[k]) == typeof(s[k]):
			if k == "set":
				(s.set as Dictionary).merge(saved.set, true)
			else:
				s[k] = saved[k]


## Seconds since 1970 by the player's own clock, moved so that a day of the game begins at the hour named in the data.
func _clock() -> int:
	return int(Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system())) - int(d.reset_hour) * 3600


## The day of the game: days since 1970.
func today() -> int:
	return _clock() / 86400


## Seconds until the next day begins: new skins, tasks and the chest.
func to_reset() -> int:
	return 86400 - _clock() % 86400


# ---------------------------------------------------------------- counting
func stat(what: String) -> int:
	return int(s.stats.get(what, 0))


## Counts `n` more of something, for the statistics and for today's tasks.
func add(what: String, n := 1) -> void:
	s.stats[what] = stat(what) + n
	if arena != null:
		arena.count(what, n, false)
	for t in s.tasks:
		var td: Dictionary = d.tasks[t.i]
		if td.what == what and not td.get("best", false):
			t.n = mini(int(t.n) + n, int(td.n))


## Notes a new best value.
func best(what: String, n: int) -> void:
	s.stats[what] = maxi(stat(what), n)
	if arena != null:
		arena.count(what, n, true)
	for t in s.tasks:
		var td: Dictionary = d.tasks[t.i]
		if td.what == what and td.get("best", false):
			t.n = mini(maxi(int(t.n), n), int(td.n))


## One enemy fell to `weapon`.
func killed(kind: String, weapon: String, headless: bool) -> void:
	s.seen[kind] = int(s.seen.get(kind, 0)) + 1
	add("kills")
	add("by_" + weapon)
	if headless:
		add("heads")
	if kind in ["boss", "third"]:
		add("bosses")
	best("met", s.seen.size())


# ---------------------------------------------------------------- bestiary
## 0 unknown, 1 seen, 2 studied, 3 conquered.
func study_rank(kind: String) -> int:
	var r := 0
	for n in d.study.steps:
		r += 1 if int(s.seen.get(kind, 0)) >= int(n) else 0
	return r


## How much harder `weapon` hits `kind`: what the hero has learned about it, and its weak spot.
func hunt_mult(kind: String, weapon: String) -> float:
	var r := study_rank(kind)
	var m := 1.0 + (float(d.study.bonus[r - 1]) if r > 0 else 0.0)
	for b in story.beasts:
		if b.id == kind and b.weak == weapon and r >= 2:
			m *= float(d.weak_mult)
	return m


# ---------------------------------------------------------------- the tables of the best
## Remembers a result of this week for table `id`.
func note(id: String, n: int, day: int) -> void:
	if int(s.board.get("week", 0)) != week(day):
		s.board = {"week": week(day)}
	s.board[id] = maxi(int(s.board.get(id, 0)), n)


## What the server is told: {week, wave, timed, tower}.
func results(day: int) -> Dictionary:
	var out := {"week": week(day), "tower": int(s.tower)}
	if int(s.board.get("week", 0)) >= week(day) - 1 and not s.board.is_empty():
		out.merge(s.board, true)
	return out


## Crystals for a place in a table of last week, 0 when it is not among those that are paid.
func prize(place: int) -> int:
	for p in d.ranks.prizes:
		if place > 0 and place <= int(p[0]):
			return int(p[1])
	return 0


# ---------------------------------------------------------------- skills
func rank(id: String) -> int:
	return int(s.skills.get(id, 0))


## What a skill adds now, in its own units.
func skill(id: String) -> float:
	return rank(id) * float(d.skills.nodes[id].step)


func points_left(level: int) -> int:
	var used := 0
	for id in s.skills:
		used += int(s.skills[id])
	return level - 1 - used


## A skill opens when the one above it in the branch has a rank.
func skill_open(id: String) -> bool:
	for b in d.skills.branches:
		var i: int = b.nodes.find(id)
		if i >= 0:
			return i == 0 or rank(b.nodes[i - 1]) > 0
	return false


func learn(id: String, level: int) -> bool:
	if points_left(level) <= 0 or not skill_open(id) or rank(id) >= int(d.skills.nodes[id].max):
		return false
	s.skills[id] = rank(id) + 1
	return true


# ---------------------------------------------------------------- days: gifts, tasks, chest, trial
## Starts a new day: three tasks picked by the date.
func new_day(day: int, has := Callable()) -> void:
	if int(s.task_day) == day:
		return
	s.task_day = day
	s.tasks = []
	var r := RandomNumberGenerator.new()
	r.seed = day * 7919
	var ids := range(d.tasks.size()).filter(func(i: int) -> bool: return not d.tasks[i].has("item") or has.is_valid() and has.call(d.tasks[i].item))   # nothing for a weapon the player has not got
	for k in range(int(d.tasks_a_day)):
		var i: int = ids.pop_at(r.randi() % ids.size())
		s.tasks.append({"i": i, "n": 0, "got": false})


func gift_ready(day: int) -> bool:
	return day > int(s.gift_day)


## The place of the next gift in the week, 0..6; a long absence starts the week again.
func gift_index(day: int) -> int:
	if int(s.gift_day) > 0 and day - int(s.gift_day) > 1 + int(d.gift_grace):
		return 0
	return int(s.gift_n) % d.gifts.size()


func take_gift(day: int) -> Dictionary:
	if not gift_ready(day):
		return {}
	var i := gift_index(day)
	s.gift_n = i + 1 if i == 0 else int(s.gift_n) + 1
	s.gift_day = day
	best("streak", int(s.gift_n))
	return d.gifts[i]


func task_done(i: int) -> bool:
	return i < s.tasks.size() and int(s.tasks[i].n) >= int(d.tasks[s.tasks[i].i].n)


func take_task(i: int) -> Dictionary:
	if not task_done(i) or s.tasks[i].got:
		return {}
	s.tasks[i].got = true
	return d.tasks[s.tasks[i].i]


func feat_done(f: Dictionary) -> bool:
	return stat(f.what) >= int(f.n)


func take_feat(i: int) -> Dictionary:
	var f: Dictionary = d.feats[i]
	if not feat_done(f) or s.feats.get(f.id, false):
		return {}
	s.feats[f.id] = true
	return f


## Today's trial: {place, mod, chapter}. The same for everyone on that date.
func trial(day: int, places: Dictionary) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = day * 104729
	var list: Array = d.daily.places
	var place: String = list[r.randi() % list.size()]
	var mods: Array = d.mods.keys()
	return {"place": place, "mod": mods[r.randi() % mods.size()], "chapter": places.get(place, "metro")}


# ---------------------------------------------------------------- money
## The privilege is on: bought for some days (or for good in the first versions of the game).
func vip(day: int) -> bool:
	return s.vip or int(s.vip_day) >= day


## Adds the days of a bought privilege; days left are kept.
func add_vip(day: int) -> void:
	s.vip_day = maxi(int(s.vip_day), day - 1) + int(d.vip.days)


## The week a day belongs to, Monday first.
static func week(day: int) -> int:
	return (day + 3) / 7


## Is a skin sold for crystals on this day? On the days of the week named in the data and on holidays.
func sale_on(day: int) -> bool:
	if d.shop.sale.days.has(float((day + 4) % 7)):
		return true
	for h in d.shop.sale.holidays:
		if day >= day_of(h[0]) and day <= day_of(h[1]):
			return true
	return false


## "2026-12-25" as days since 1970.
static func day_of(date: String) -> int:
	return int(Time.get_unix_time_from_datetime_string(date + "T00:00:00") / 86400)


## Crystals of a side mode are paid for its first victory of the day.
func first_win(what: String, day: int) -> bool:
	if int(s.won_day.get(what, 0)) >= day:
		return false
	s.won_day[what] = day
	return true


# ---------------------------------------------------------------- season pass
## The number of the season a day falls into, from 1.
func season_of(day: int) -> int:
	return maxi(0, day - int(d["pass"].start)) / int(d["pass"].days) + 1


## Days until the season ends, today included.
func season_left(day: int) -> int:
	return int(d["pass"].start) + season_of(day) * int(d["pass"].days) - day


## Begins a new season when its day has come; returns the rewards of the old one that were earned and not taken.
func new_season(day: int) -> Array:
	var n := season_of(day)
	if int(s.season) >= n:
		return []
	var left: Array = take_pass() if int(s.season) > 0 else []
	if int(s.season) > 0:                         # a pass from before the seasons stays valid for the first one
		s.gold = false
	s.season = n
	s.pass_xp = 0
	s.pass_free = {}
	s.pass_gold = {}
	return left


func tier() -> int:
	return mini(int(s.pass_xp) / int(d["pass"].tier_xp), d["pass"].tiers.size())


## Takes every reward of the pass that is open and not taken yet; returns the list.
func take_pass() -> Array:
	var out: Array = []
	for i in range(tier()):
		var t: Dictionary = d["pass"].tiers[i]
		if not s.pass_free.get(i, false):
			s.pass_free[i] = true
			out.append(t.free)
		if s.gold and not s.pass_gold.get(i, false):
			s.pass_gold[i] = true
			out.append(t.gold)
	return out


func pass_waiting() -> bool:
	for i in range(tier()):
		if not s.pass_free.get(i, false) or (s.gold and not s.pass_gold.get(i, false)):
			return true
	return false


# ---------------------------------------------------------------- heroes and dots
func hero(id := "") -> Dictionary:
	for h in d.heroes:
		if h.id == (id if id != "" else s.hero):
			return h
	return d.heroes[0]


## A hero can be played once his pictures are in the game.
static func drawn(h: Dictionary) -> bool:
	return FileAccess.file_exists("res://assets/data/cast_%s.json" % h.look)


## The multiplier the chosen hero brings: hp, speed, dash, katana, gun, ammo.
func hero_mul(key: String) -> float:
	return float(hero().mul.get(key, 1.0))


## Screens that want a red dot.
func dots(day: int, level: int) -> Dictionary:
	var out := {}
	if points_left(level) > 0:
		out.skills = true
	if gift_ready(day):
		out.goals = true
	for i in range(s.tasks.size()):
		if task_done(i) and not s.tasks[i].got:
			out.goals = true
	for f in d.feats:
		if feat_done(f) and not s.feats.get(f.id, false):
			out.goals = true
	for k in s.seen:
		if study_rank(k) - 1 > int(s.study.get(k, 0)):
			out.bestiary = true
	if pass_waiting():
		out["pass"] = true
	if int(s.chest_day) < day:
		out.shop = true
	return out


## Crystals for new study ranks of `kind`.
func take_study(kind: String) -> int:
	var sum := 0
	for r in range(int(s.study.get(kind, 0)) + 1, study_rank(kind)):
		sum += int(d.study.gems[r])
	s.study[kind] = maxi(int(s.study.get(kind, 0)), study_rank(kind) - 1)
	return sum


# ---------------------------------------------------------------- story
func scene_new(id: String) -> bool:
	return story.scenes.has(id) and not s.scenes.get(id, false)
