extends Node

## Autoload: Zero-asset procedural PCM audio synthesizer for Godot 4.
## Generates crisp AudioStreamWAV clips at runtime for:
## - Crane latch clunk, slew motor, winch hum, weighted landing thud
## - UI hover / toggle / warning chimes
## - Victory fanfare arpeggio
## - Expressive multi-formant yelling balcony residents (regular yell, VIP shout, heat groan, relief cheer)

const SAMPLE_RATE := 22050

var is_muted: bool = false
var _last_yell_ms: int = 0
var _pool: Array[AudioStreamPlayer] = []
var _motor_player: AudioStreamPlayer
var _motor_wav: AudioStreamWAV
var _ambient_player: AudioStreamPlayer
var _ambient_wav: AudioStreamWAV
var _ambient_allowed: bool = false


func _ready() -> void:
	for i in range(6):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_motor_wav = _build_crane_motor_loop()
	_motor_player = AudioStreamPlayer.new()
	_motor_player.stream = _motor_wav
	_motor_player.volume_db = -14.0
	add_child(_motor_player)


func enable_ambient_after_gesture() -> void:
	_ambient_allowed = true
	sync_ambient()


func _ensure_ambient_player() -> void:
	if _ambient_player != null:
		return
	_ambient_wav = _build_ambient_loop()
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.stream = _ambient_wav
	_ambient_player.volume_db = -21.0
	add_child(_ambient_player)


func _build_ambient_loop() -> AudioStreamWAV:
	# Gentle 4.0s sunlit city breeze + warm architectural lo-fi chord bed (seamless integer cycles)
	var dur := 4.0
	var n := int(SAMPLE_RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var breeze_lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		# Soft Fmaj9 drone (F3, A3, C4, E4, G4) — gentle & relaxing behind puzzles
		var swell := 0.65 + 0.35 * sin(TAU * 0.25 * t)
		var pad := (
			sin(TAU * 174.5 * t) * 0.28
			+ sin(TAU * 220.0 * t) * 0.20
			+ sin(TAU * 261.5 * t) * 0.16
			+ sin(TAU * 329.5 * t) * 0.11
			+ sin(TAU * 392.0 * t) * 0.08
		) * swell
		# Airy rooftop breeze texture
		breeze_lp = lerpf(breeze_lp, rng.randf() * 2.0 - 1.0, 0.025)
		var breeze := breeze_lp * (0.55 + 0.45 * sin(TAU * 0.5 * t + 1.2)) * 0.32
		# Fade 0.08s loop seam cleanly
		var seam := 1.0
		if i < 1600:
			seam = float(i) / 1600.0
		elif i > n - 1600:
			seam = float(n - i) / 1600.0
		s[i] = clampf((pad * 0.36 + breeze) * seam, -0.9, 0.9)
	var wav := _make_wav(s)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n - 1
	return wav


func sync_ambient() -> void:
	var want := _ambient_allowed and (not is_muted) and bool(ProgressStore.audio_mix.get("ambient_enabled", false))
	if want:
		_ensure_ambient_player()
		if _ambient_player and not _ambient_player.playing:
			_ambient_player.play()
	elif _ambient_player and _ambient_player.playing:
		_ambient_player.stop()


var _motor_tween: Tween


func _build_crane_motor_loop() -> AudioStreamWAV:
	# Seamless 1.0s gritty industrial electric hoist/winch motor whine (NO musical chord intervals!).
	# Combines soft-clipped brushed-motor buzz + inharmonic commutator whine + gear-tooth rattle + cable hiss.
	var n := SAMPLE_RATE
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 313
	var lp1 := 0.0
	var lp2 := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		# Soft-clipped sawtooth-like armature buzz at gritty 137 Hz (non-musical)
		var saw := fmod(137.0 * t, 1.0) * 2.0 - 1.0
		var buzz := tanh(saw * 2.4) * 0.24
		# Inharmonic high-speed electric rotor whine + bearing flutter
		var tooth_mod := 0.72 + 0.28 * sin(TAU * 29.0 * t)
		var rotor := (
			sin(TAU * 787.0 * t) * 0.14
			+ sin(TAU * 1123.0 * t + 0.7) * 0.08
			+ sin(TAU * 319.0 * t + 1.4) * 0.11
		) * tooth_mod
		# Heavy gearbox mesh rattle & wire-rope friction noise (band-pass filtered white noise)
		var white := rng.randf() * 2.0 - 1.0
		lp1 = lerpf(lp1, white, 0.42)
		lp2 = lerpf(lp2, lp1, 0.12)
		var mech_rasp := (lp1 - lp2) * (0.65 + 0.35 * sin(TAU * 43.0 * t)) * 0.78
		# Subtle cyclic drum-winding thump
		var drum := 0.88 + 0.12 * sin(TAU * 5.0 * t)
		s[i] = clampf((buzz + rotor + mech_rasp) * drum * 0.82, -0.95, 0.95)
	var wav := _make_wav(s)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n - 1
	return wav


func start_crane_motor(pitch: float = 1.0) -> void:
	if is_muted or not _sfx_on() or _motor_player == null:
		return
	if _motor_tween and _motor_tween.is_valid():
		_motor_tween.kill()
	_motor_player.volume_db = -5.5
	if not _motor_player.playing:
		# Authentic motor spin-up ramp from low stall
		_motor_player.pitch_scale = 0.58
		_motor_player.play()
	_motor_tween = create_tween()
	_motor_tween.tween_property(_motor_player, "pitch_scale", clampf(pitch, 0.65, 1.55), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func set_crane_motor_pitch(pitch: float) -> void:
	if _motor_player and _motor_player.playing:
		if _motor_tween and _motor_tween.is_valid():
			_motor_tween.kill()
		_motor_tween = create_tween()
		_motor_tween.tween_property(_motor_player, "pitch_scale", clampf(pitch, 0.65, 1.55), 0.14).set_trans(Tween.TRANS_SINE)


func stop_crane_motor() -> void:
	if _motor_player and _motor_player.playing:
		if _motor_tween and _motor_tween.is_valid():
			_motor_tween.kill()
		_motor_tween = create_tween()
		_motor_tween.set_parallel(true)
		_motor_tween.tween_property(_motor_player, "pitch_scale", 0.48, 0.18)
		_motor_tween.tween_property(_motor_player, "volume_db", -24.0, 0.18)
		_motor_tween.chain().tween_callback(func():
			if _motor_player:
				_motor_player.stop()
				_motor_player.volume_db = -5.5
		)


func toggle_mute() -> bool:
	is_muted = not is_muted
	if is_muted:
		stop_crane_motor()
	sync_ambient()
	return is_muted


func _play_stream(stream: AudioStream, volume_db: float = -4.0) -> void:
	if is_muted or stream == null:
		return
	for p in _pool:
		if not p.playing:
			p.stream = stream
			p.volume_db = volume_db
			p.play()
			return
	_pool[0].stream = stream
	_pool[0].volume_db = volume_db
	_pool[0].play()


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := clampi(int(clampf(samples[i], -1.0, 1.0) * 32767.0), -32768, 32767)
		pcm.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	return wav


func _sfx_on() -> bool:
	return bool(ProgressStore.audio_mix.get("crane_sfx_enabled", true))


func play_hover() -> void:
	ProgressStore.trigger_haptic(10)
	if not _sfx_on():
		return
	var n := int(SAMPLE_RATE * 0.045)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var env := (1.0 - float(i) / n) * minf(1.0, t / 0.005)
		var f := lerpf(920.0, 640.0, float(i) / n)
		s[i] = sin(TAU * f * t) * env * 0.16
	_play_stream(_make_wav(s), -8.0)


func play_warning() -> void:
	ProgressStore.trigger_haptic(35)
	if not _sfx_on():
		return
	var n := int(SAMPLE_RATE * 0.16)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var env := (1.0 - float(i) / n)
		var f := 320.0 if t < 0.08 else 230.0
		s[i] = (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t)) * env * 0.22
	_play_stream(_make_wav(s), -6.0)


func play_toggle(in_central: bool) -> void:
	ProgressStore.trigger_haptic(14)
	if not _sfx_on():
		return
	var n := int(SAMPLE_RATE * 0.12)
	var s := PackedFloat32Array()
	s.resize(n)
	var base := 540.0 if in_central else 420.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := float(i) / n
		var env := (1.0 - u) * minf(1.0, t / 0.01)
		var f := base * (1.22 if in_central else 0.84) * (1.0 - 0.15 * u)
		s[i] = sin(TAU * f * t) * env * 0.2
	_play_stream(_make_wav(s), -7.0)


func play_crane_latch() -> void:
	ProgressStore.trigger_haptic(22)
	if not _sfx_on():
		return
	var n := int(SAMPLE_RATE * 0.1)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var env := exp(-t * 36.0)
		var metallic := sin(TAU * 410.0 * t) * 0.6 + sin(TAU * 965.0 * t) * 0.4
		s[i] = metallic * env * 0.4
	_play_stream(_make_wav(s), -5.0)


func play_crane_drop_thud() -> void:
	ProgressStore.trigger_haptic(45)
	if not _sfx_on():
		return
	var n := int(SAMPLE_RATE * 0.26)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := float(i) / n
		var f := lerpf(108.0, 34.0, u)
		phase += TAU * f / SAMPLE_RATE
		var sub := sin(phase) * exp(-t * 11.0) * 0.72
		var grit := (rng.randf() * 2.0 - 1.0) * exp(-t * 24.0) * 0.24
		s[i] = sub + grit
	_play_stream(_make_wav(s), -2.0)


func play_puzzle_solved() -> void:
	ProgressStore.trigger_haptic(70)
	var notes := [523.25, 659.25, 783.99, 1046.5, 1318.5]
	var total := int(SAMPLE_RATE * 0.9)
	var s := PackedFloat32Array()
	s.resize(total)
	for idx in range(notes.size()):
		var freq: float = notes[idx]
		var start := int(float(idx) * 0.08 * SAMPLE_RATE)
		var dur := int(0.45 * SAMPLE_RATE)
		for j in range(dur):
			if start + j >= total:
				break
			var t := float(j) / SAMPLE_RATE
			var env := exp(-t * 5.0) * minf(1.0, t / 0.01)
			s[start + j] += (sin(TAU * freq * t) + 0.25 * sin(TAU * freq * 2.0 * t)) * env * 0.22
	_play_stream(_make_wav(s), -3.0)


## Playful multi-formant character yells when balcony residents are shaded, overheating, or relieved.
func play_balcony_yell(kind: String, count: int = 1) -> void:
	if is_muted or (not _sfx_on() and not bool(ProgressStore.audio_mix.get("voice_enabled", true))):
		return
	var now_ms := Time.get_ticks_msec()
	var cooldown := 420 if kind == "relieved" else 650
	if now_ms - _last_yell_ms < cooldown:
		return
	_last_yell_ms = now_ms

	var voices := mini(2 if kind == "vip" else 3, maxi(1, count))
	var dur_sec := 0.24 if kind == "relieved" else 0.30 if kind == "heat" else 0.26
	var total := int(SAMPLE_RATE * (dur_sec + 0.14 * voices))
	var s := PackedFloat32Array()
	s.resize(total)

	for v in range(voices):
		var start := int(float(v) * (0.12 if kind == "vip" else 0.08) * SAMPLE_RATE)
		var n := int(dur_sec * SAMPLE_RATE)
		var base := 340.0 + v * 65.0 if kind == "vip" else 235.0 - v * 25.0 if kind == "heat" else 310.0 + v * 55.0 if kind == "relieved" else 220.0 + v * 58.0
		var phase := 0.0
		var f1 := 520.0 if kind == "relieved" else 680.0 if kind == "heat" else 780.0
		var f2 := 1120.0 if kind == "relieved" else 1240.0 if kind == "heat" else 1850.0
		for j in range(n):
			if start + j >= total:
				break
			var u := float(j) / n
			var t := float(j) / SAMPLE_RATE
			var pitch := base
			if kind == "relieved":
				pitch = base * lerpf(1.0, 1.44, minf(1.0, u / 0.6))
			elif kind == "heat":
				pitch = base * lerpf(1.0, 0.72, u)
			elif kind == "vip":
				pitch = base * (lerpf(1.0, 1.38, u / 0.28) if u < 0.28 else lerpf(1.38, 0.92, (u - 0.28) / 0.72))
			else:
				pitch = base * (lerpf(1.0, 1.28, u / 0.22) if u < 0.22 else lerpf(1.28, 0.84, (u - 0.22) / 0.78))
			pitch += sin(TAU * 20.0 * t) * (8.0 if kind == "relieved" else 14.0)
			phase += TAU * pitch / SAMPLE_RATE
			# Vowel formant approximation using harmonic modulation
			var env := minf(1.0, t / 0.022) * (1.0 - pow(u, 1.8))
			var vocal := sin(phase) * 0.45 + sin(TAU * f1 * t) * 0.28 * absf(sin(phase)) + sin(TAU * f2 * t) * 0.16 * absf(sin(phase))
			s[start + j] += vocal * env * 0.36
	_play_stream(_make_wav(s), -3.5)
