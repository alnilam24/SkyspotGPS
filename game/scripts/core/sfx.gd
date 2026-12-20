extends Node
## All sounds are synthesised in code at startup (no audio files).

const RATE := 22050

var _streams := {}
var _engine: AudioStreamPlayer
var _jet: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _creak: AudioStreamPlayer
var _pool: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Engine", "FX"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	_streams["engine"] = _loop(_engine_wave())
	_streams["jet"] = _loop(_jet_wave())
	_streams["wind"] = _loop(_noise_wave(2.0, 0.985))
	_streams["creak"] = _loop(_creak_wave())
	_streams["click"] = _wav(_tone(1250.0, 0.03, 0.5, 40.0))
	_streams["snap"] = _wav(_concat(_tone(700.0, 0.03, 0.5, 60.0), _tone(1050.0, 0.05, 0.5, 50.0)))
	_streams["error"] = _wav(_concat(_tone(220.0, 0.08, 0.45, 15.0), _tone(180.0, 0.1, 0.45, 15.0)))
	_streams["jingle"] = _wav(_jingle())
	_streams["warn"] = _wav(_concat(_tone(880.0, 0.09, 0.35, 5.0), _silence(0.05), _tone(880.0, 0.09, 0.35, 5.0)))
	_streams["crash"] = _wav(_noise_burst(0.9))
	_streams["pop"] = _wav(_tone(520.0, 0.12, 0.6, 25.0, 900.0))
	_streams["gear"] = _wav(_noise_burst(0.25, 0.3))
	_streams["coin"] = _wav(_concat(_tone(988.0, 0.06, 0.4, 20.0), _tone(1318.0, 0.16, 0.4, 12.0)))
	_engine = _player("engine", "Engine")
	_jet = _player("jet", "Engine")
	_wind = _player("wind", "FX")
	_creak = _player("creak", "FX")
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.bus = "FX"
		add_child(p)
		_pool.append(p)
	apply_volumes()
	EventBus.settings_changed.connect(apply_volumes)


func apply_volumes() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(Settings.vol_master, 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Engine"), linear_to_db(maxf(Settings.vol_engine, 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("FX"), linear_to_db(maxf(Settings.vol_fx, 0.0001)))


func play(name: String, pitch := 1.0, vol_db := 0.0) -> void:
	if not _streams.has(name):
		return
	for p in _pool:
		if not p.playing:
			p.stream = _streams[name]
			p.pitch_scale = pitch
			p.volume_db = vol_db
			p.play()
			return


## kind: "prop" / "jet" / "electric" / "" (off)
func engine(kind: String, throttle: float, airspeed: float) -> void:
	var on := kind != ""
	_set_loop(_engine, on and kind != "jet", -14.0 + throttle * 10.0 - (10.0 if kind == "electric" else 0.0),
		(0.55 + throttle * 0.9 + airspeed * 0.002) * (1.8 if kind == "electric" else 1.0))
	_set_loop(_jet, on and kind == "jet", -16.0 + throttle * 12.0, 0.7 + throttle * 0.6)


func wind(airspeed: float) -> void:
	_set_loop(_wind, airspeed > 3.0, -30.0 + clampf(airspeed / 60.0, 0.0, 1.0) * 24.0, 0.6 + airspeed * 0.006)


func creak(stress: float) -> void:
	_set_loop(_creak, stress > 0.85, -18.0 + (stress - 0.85) * 60.0, 0.8 + stress * 0.3)


func stop_loops() -> void:
	for p in [_engine, _jet, _wind, _creak]:
		p.stop()


func _set_loop(p: AudioStreamPlayer, on: bool, vol: float, pitch: float) -> void:
	if not on:
		if p.playing:
			p.stop()
		return
	p.volume_db = vol
	p.pitch_scale = clampf(pitch, 0.2, 4.0)
	if not p.playing:
		p.play()


func _player(stream: String, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _streams[stream]
	p.bus = bus
	add_child(p)
	return p


# ---------------------------------------------------------------- synthesis
func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	w.data = bytes
	return w


func _loop(samples: PackedFloat32Array) -> AudioStreamWAV:
	var w := _wav(samples)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = samples.size()
	return w


func _tone(freq: float, dur: float, amp: float, decay: float, end_freq := -1.0) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := freq if end_freq < 0.0 else lerpf(freq, end_freq, t / dur)
		ph += TAU * f / RATE
		var env := exp(-t * decay) * minf(1.0, t * 400.0)
		out[i] = sin(ph) * amp * env
	return out


func _silence(dur: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(dur * RATE))
	return out


func _concat(a: PackedFloat32Array, b: PackedFloat32Array, c := PackedFloat32Array()) -> PackedFloat32Array:
	var out := a.duplicate()
	out.append_array(b)
	out.append_array(c)
	return out


func _engine_wave() -> PackedFloat32Array:
	# 1 second loop: 60 Hz firing pulses with harmonics -> loops seamlessly.
	var n := RATE
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for h in [1, 2, 3, 5]:
			s += sin(TAU * 60.0 * h * t) / float(h)
		var pulse := pow(maxf(0.0, sin(TAU * 30.0 * t)), 6.0)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.15)
		out[i] = (s * 0.25 + pulse * 0.35 + lp * 0.25) * 0.8
	return out


func _jet_wave() -> PackedFloat32Array:
	var n := RATE * 2
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
		out[i] = lp * 0.6 + sin(TAU * 1500.0 * t) * 0.05 + sin(TAU * 750.0 * t) * 0.04
	return _crossfade(out)


func _noise_wave(dur: float, smooth: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var v := 0.0
	for i in n:
		v = v * smooth + rng.randf_range(-1.0, 1.0) * (1.0 - smooth) * 6.0
		out[i] = clampf(v, -1.0, 1.0) * 0.7
	return _crossfade(out)


func _creak_wave() -> PackedFloat32Array:
	var n := RATE
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = sin(TAU * (90.0 + 30.0 * sin(TAU * 3.0 * t)) * t) * 0.4 * (0.5 + 0.5 * sin(TAU * 2.0 * t))
	return out


func _crossfade(s: PackedFloat32Array) -> PackedFloat32Array:
	var f := mini(2000, s.size() / 4)
	for i in f:
		var a := float(i) / f
		s[i] = s[i] * a + s[s.size() - f + i] * (1.0 - a)
	s.resize(s.size() - f)
	return s


func _noise_burst(dur: float, amp := 0.8) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.3)
		out[i] = lp * amp * exp(-t * 5.0 / dur)
	return out


func _jingle() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for f in [523.25, 659.25, 783.99, 1046.5]:
		out.append_array(_tone(f, 0.16, 0.35, 8.0))
	out.append_array(_tone(1318.5, 0.5, 0.3, 4.0))
	return out
