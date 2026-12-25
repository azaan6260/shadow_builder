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


func _build_crane_motor_loop() -> AudioStreamWAV:
	# Seamless 1.0s industrial electric hoist/slew motor WHINE tuned for mobile speakers (420–1680 Hz).
	# All frequencies are exact integer cycles per second so the loop wraps with zero clicks!
	var n := SAMPLE_RATE
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var smooth_noise := 0.0
	var prev_noise := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		# Classic brushless/inverter crane motor rotary flutter + load ripple
		var flutter := 0.86 + 0.14 * sin(TAU * 18.0 * t)
		var load_wave := 0.90 + 0.10 * sin(TAU * 3.0 * t)
		var whine := (
			sin(TAU * 420.0 * t) * 0.36
			+ sin(TAU * 630.0 * t + 0.4) * 0.24   # gearbox tooth fifth harmonic
			+ sin(TAU * 840.0 * t + 0.9) * 0.22   # octave motor whine
			+ sin(TAU * 1260.0 * t + 1.3) * 0.13  # crisp inverter whistle
			+ sin(TAU * 1680.0 * t + 0.2) * 0.07  # upper electric sheen
			+ sin(TAU * 210.0 * t) * 0.16         # warm mid-body anchor
		)
		# Band-pass gearbox whir / cable hiss (no muddy DC/sub rumble)
		var white := rng.randf() * 2.0 - 1.0
		smooth_noise = lerpf(smooth_noise, white, 0.32)
		var bp_noise := smooth_noise - prev_noise
		prev_noise = smooth_noise
		s[i] = clampf((whine * flutter * load_wave + bp_noise * 0.18) * 0.68, -0.95, 0.95)
	var wav := _make_wav(s)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


func start_crane_motor(pitch: float = 1.0) -> void:
	if is_muted or not _sfx_on() or _motor_player == null:
		return
	_motor_player.pitch_scale = pitch
	_motor_player.volume_db = -4.5
	if not _motor_player.playing:
		_motor_player.play()


func set_crane_motor_pitch(pitch: float) -> void:
	if _motor_player and _motor_player.playing:
		_motor_player.pitch_scale = clampf(pitch, 0.72, 1.6)


func stop_crane_motor() -> void:
	if _motor_player and _motor_player.playing:
		_motor_player.stop()


func toggle_mute() -> bool:
	is_muted = not is_muted
	if is_muted:
		stop_crane_motor()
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
