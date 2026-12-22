extends Node
## Procedural sound effects: every sound is synthesized into an AudioStreamWAV at startup,
## so the game ships no audio files. Call play("shot") etc. Web audio unlocks on the first tap.

const RATE := 22050
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var muted := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 7
	# name: [seconds, noise mix, start Hz, end Hz, volume, decay power]
	_streams["shot"] = _make(0.14, 0.7, 520.0, 90.0, 0.55, 3.0)
	_streams["rifle"] = _make(0.09, 0.6, 700.0, 140.0, 0.4, 3.0)
	_streams["shotgun"] = _make(0.28, 0.85, 300.0, 50.0, 0.8, 2.2)
	_streams["hit"] = _make(0.06, 0.8, 900.0, 300.0, 0.35, 2.0)
	_streams["kill"] = _make(0.22, 0.4, 180.0, 40.0, 0.7, 2.0)
	_streams["hurt"] = _make(0.25, 0.3, 240.0, 80.0, 0.8, 1.6)
	_streams["slash"] = _make(0.18, 0.9, 2400.0, 900.0, 0.4, 1.2)
	_streams["boom"] = _make(0.6, 0.9, 120.0, 30.0, 0.95, 1.6)
	_streams["click"] = _make(0.04, 0.2, 1200.0, 900.0, 0.3, 1.5)
	_streams["mag_out"] = _make(0.09, 0.55, 420.0, 160.0, 0.5, 2.4)
	_streams["mag_in"] = _make(0.08, 0.5, 260.0, 520.0, 0.6, 2.6)
	_streams["rack"] = _make(0.13, 0.75, 900.0, 380.0, 0.5, 1.6)
	_streams["shell"] = _make(0.06, 0.45, 520.0, 300.0, 0.45, 2.2)
	_streams["dry"] = _make(0.03, 0.3, 1600.0, 1300.0, 0.3, 2.0)
	_streams["plasma"] = _make(0.16, 0.12, 1500.0, 240.0, 0.4, 1.8)
	_streams["coin"] = _make(0.09, 0.0, 1300.0, 1900.0, 0.18, 1.4)
	_streams["win"] = _make(0.5, 0.0, 440.0, 880.0, 0.4, 1.0)
	_streams["lose"] = _make(0.7, 0.2, 300.0, 70.0, 0.6, 1.0)
	for i in range(10):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


## Synthesizes a mono 16-bit clip: a sweeping tone mixed with noise under a decaying envelope.
func _make(secs: float, noise: float, f0: float, f1: float, vol: float, decay: float) -> AudioStreamWAV:
	var n := int(secs * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / n
		phase += TAU * lerpf(f0, f1, t) / RATE
		var env := pow(1.0 - t, decay)
		var v := (sin(phase) * (1.0 - noise) + _rng.randf_range(-1.0, 1.0) * noise) * env * vol
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


func play(sound: String, pitch := 1.0) -> void:
	var s: AudioStreamWAV = _streams.get(sound)
	if s == null or muted:
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = s
	p.pitch_scale = pitch * _rng.randf_range(0.94, 1.06)
	p.play()
