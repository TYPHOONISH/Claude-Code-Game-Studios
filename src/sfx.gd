extends Node
## All sound: recorded effects with variants, voices of the undead, places and music.
## Files are assets/audio/*.ogg, cut by tools/make_sounds.py from CC0 recordings (assets/audio/CREDITS.md);
## the sounds of ice, fire and lightning are made by tools/make_fx_sounds.py.
## play("hit") picks one of hit1, hit2, hit3. Web audio unlocks on the first tap.

const DIR := "res://assets/audio/"
const VOICES := 18
const FILES := ["ammo", "bats", "big1", "big2", "boom1", "boom2", "brass1", "brass2", "brass3", "buy", "click", "coin1", "coin2",
	"crow1", "crow2", "dash", "deny", "dry", "fall", "gem", "gore1", "gore2", "gore3", "growl1", "growl2", "growl3", "growl4", "growl5",
	"heal", "hit1", "hit2", "hit3", "hull", "hurt1", "hurt2", "hurt3", "hurt4", "level", "lose", "mag_drop", "mag_in", "mag_out",
	"minigun1", "minigun2", "nade_throw", "pistol_in", "pistol_out", "plasma1", "plasma2", "pump", "rack", "rifle1", "rifle2", "rifle3",
	"roar", "shell1", "shell2", "shot1", "shot2", "shotgun1", "shotgun2", "slam", "slash1", "slash2", "slash3", "spin", "spit", "splash",
	"step1", "step2", "step3", "step4", "thunder", "train", "wave", "win", "zdie1", "zdie2", "zdie3", "zdie4",
	"bark1", "bark2", "fire1", "fire2", "flamer1", "flamer2", "ice1", "ice2", "ice3", "pop1", "pop2", "steam", "tesla1", "tesla2", "void1", "zap1", "zap2"]
## Loaded when they are first heard (tools/make_shot_sounds.py): the voices of the painted weapons, scenes, rewards.
const LATER := ["gun_ice", "gun_dragon", "gun_kraken", "gun_kitty", "gun_bolt", "gun_moss", "gun_octo", "gun_shark", "gun_abyss", "cut_crystal", "cut_wave", "cut_abyss",
	"talk", "radio", "star", "reward", "chest", "heart", "rage", "wear", "page", "horn", "tink", "combo", "engine", "far_siren", "far_blast"]
const LOOPS := ["amb_metro", "amb_night", "amb_street", "mus_menu", "mus_fight", "mus_boss"]
## Shortest pause between two sounds of one kind, s: a crowd must not turn into noise.
const GAP := {"gun_octo": 0.07, "gun_shark": 0.07, "gun_dragon": 0.06, "gun_kraken": 0.06, "tink": 0.08, "reward": 0.4, "page": 0.15, "hit": 0.05, "gore": 0.09, "zdie": 0.3, "brass": 0.07, "coin": 0.05, "gem": 0.08, "hurt": 0.3, "fall": 0.12, "boom": 0.08, "splash": 0.1, "ice": 0.07, "fire": 0.12, "pop": 0.06, "zap": 0.09, "void": 0.15, "flamer": 0.09, "steam": 0.2, "bark": 0.6}
const FADE_DB := 50.0          # how fast a loop fades in or out, dB per s
const SILENT := -45.0
const MASTER_DB := -6.0        # room for a crowd: many sounds at once must not clip

var muted := false: set = _set_muted
var music_on := true
var music_vol := 1.0           # 0..1, the settings screen
var sound_vol := 1.0
var _streams := {}             # kind -> its variants
var _last := {}                # kind -> [time, variant]
var _players: Array[AudioStreamPlayer] = []
var _born: Array[float] = []
var _loops := {}               # name -> player
var _want := {}                # loop name -> dB it should have
var _queue: Array = []         # delayed sounds: [s left, kind, pitch, dB]
var _to_register: Array = []
var _clock := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 7
	AudioServer.set_bus_volume_db(0, MASTER_DB)
	for f in FILES:
		var kind: String = f.rstrip("0123456789")
		if not _streams.has(kind):
			_streams[kind] = []
		_streams[kind].append(load(DIR + f + ".ogg"))
	for i in range(VOICES):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
		_born.append(-1.0)
	for l in LOOPS:
		_loop(l)
	if OS.has_feature("web"):                    # unpack everything while the title is up, not in the middle of a fight
		for k in _streams:
			_to_register.append_array(_streams[k])
		for l in LOOPS:
			_to_register.append(_loops[l].stream)


func _loop(l: String) -> void:
	var p := AudioStreamPlayer.new()
	var s: AudioStreamOggVorbis = load(DIR + l + ".ogg")
	s.loop = true
	p.stream = s
	p.volume_db = SILENT
	add_child(p)
	_loops[l] = p


## True when the kind of sound exists; one of LATER is loaded now.
func has(kind: String) -> bool:
	if _streams.has(kind):
		return true
	if not kind in LATER:
		return false
	var list: Array = []
	for n in ["", "1", "2", "3"]:
		if ResourceLoader.exists(DIR + kind + n + ".ogg"):
			list.append(load(DIR + kind + n + ".ogg"))
	if list.is_empty():                          # this part of the game is still on its way
		return false
	_streams[kind] = list
	if OS.has_feature("web"):
		for s in list:
			AudioServer.register_stream_as_sample(s)
	return true


## Loads the sounds of these kinds before they are needed.
func ready_for(kinds: Array) -> void:
	for k in kinds:
		has(k)


## Plays one variant of `kind`; never the same variant twice in a row.
func play(kind: String, pitch := 1.0, db := 0.0) -> void:
	if muted or sound_vol <= 0.01 or not has(kind):
		return
	var last: Array = _last.get(kind, [-9.0, -1])
	if _clock - last[0] < float(GAP.get(kind, 0.03)):
		return
	var list: Array = _streams[kind]
	var i := _rng.randi() % list.size()
	if i == last[1]:
		i = (i + 1) % list.size()
	_last[kind] = [_clock, i]
	var v := 0                                   # a free voice, else the oldest one
	for n in range(_players.size()):
		if not _players[n].playing:
			v = n
			break
		if _born[n] < _born[v]:
			v = n
	_born[v] = _clock
	var p := _players[v]
	p.stream = list[i]
	p.volume_db = db + linear_to_db(sound_vol) + _rng.randf_range(-1.0, 0.5)
	p.pitch_scale = pitch * _rng.randf_range(0.96, 1.04)
	p.play()


## Same as play(), `wait` seconds from now.
func later(wait: float, kind: String, pitch := 1.0, db := 0.0) -> void:
	_queue.append([wait, kind, pitch, db])


## Which loops sound now: name -> dB. Everything else fades out.
func scene(want: Dictionary) -> void:
	_want = want
	for l in want:
		if not _loops.has(l) and ResourceLoader.exists(DIR + l + ".ogg"):
			_loop(l)


func _set_muted(on: bool) -> void:
	muted = on
	if on:
		hush()


## Cuts every effect short; music and places go on.
func hush() -> void:
	_queue.clear()
	for p in _players:
		p.stop()


func _process(dt: float) -> void:
	_clock += dt
	if not _to_register.is_empty():
		AudioServer.register_stream_as_sample(_to_register.pop_front())
	for q in _queue.duplicate():
		q[0] -= dt
		if q[0] <= 0.0:
			_queue.erase(q)
			play(q[1], q[2], q[3])
	for l in _loops:
		var p: AudioStreamPlayer = _loops[l]
		var on: bool = _want.has(l) and not muted and (music_on or not l.begins_with("mus_"))
		var vol := music_vol if l.begins_with("mus_") else sound_vol
		on = on and vol > 0.01
		p.volume_db = move_toward(p.volume_db, float(_want[l]) + linear_to_db(vol) if on else SILENT, dt * FADE_DB)
		if on and not p.playing:
			p.play()
		elif not on and p.playing and p.volume_db <= SILENT:
			p.stop()
