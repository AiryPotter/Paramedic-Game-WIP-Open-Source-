extends Node

## AudioManager autoload (Milestone 18): every sound in the game, generated in code when
## the game starts, so there are no audio files to download or license.
##
##   AudioManager.play("latch", "[door latch]")    one-shot sound, with an optional caption
##   AudioManager.set_engine(true, 0.4)            engine hum while driving (0..1 of top speed)
##   AudioManager.set_siren(true)                  the ambulance siren (Milestone 20)
##
## Sounds: click, latch, crack, thud (one-shots); engine, siren (loops). 22.05 kHz, 16-bit
## mono. Volume follows the Master volume setting. Captions are shown by the touch UI
## (caption_requested) when "Sound captions" is on, for students who play muted.

signal caption_requested(text: String)

const MIX_RATE: int = 22050
const ONE_SHOT_PLAYERS: int = 4

var streams: Dictionary = {}                 ## name → AudioStreamWAV
var _one_shots: Array[AudioStreamPlayer] = []
var _next_one_shot: int = 0
var _engine_player: AudioStreamPlayer
var _siren_player: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # menu clicks work while paused
	streams["click"] = _make_stream(_tone(0.04, 1250.0, 0.0, 0.5, 60.0))
	streams["latch"] = _make_stream(_mix(_noise(0.05, 0.6, 50.0), _tone(0.09, 320.0, 0.0, 0.5, 30.0)))
	streams["crack"] = _make_stream(_mix(_noise(0.14, 0.7, 25.0), _tone(0.06, 2400.0, 0.0, 0.3, 60.0)))
	streams["thud"] = _make_stream(_mix(_tone(0.3, 85.0, -40.0, 0.9, 10.0), _noise(0.08, 0.3, 40.0)))
	streams["engine"] = _make_stream(_engine_loop(), true)
	streams["siren"] = _make_stream(_siren_loop(), true)
	for _index in range(ONE_SHOT_PLAYERS):
		var player := AudioStreamPlayer.new()
		add_child(player)
		_one_shots.append(player)
	_engine_player = AudioStreamPlayer.new()
	_engine_player.stream = streams["engine"]
	_engine_player.volume_db = -14.0
	add_child(_engine_player)
	_siren_player = AudioStreamPlayer.new()
	_siren_player.stream = streams["siren"]
	_siren_player.volume_db = -8.0
	add_child(_siren_player)


func play(sound_name: String, caption: String = "") -> void:
	if not streams.has(sound_name):
		return
	var player := _one_shots[_next_one_shot]
	_next_one_shot = (_next_one_shot + 1) % _one_shots.size()
	player.stream = streams[sound_name]
	player.play()
	_caption(caption)


## Engine hum: on while a vehicle is driven; pitch rises with speed.
func set_engine(running: bool, speed_share: float = 0.0) -> void:
	if not running:
		if _engine_player.playing:
			_engine_player.stop()
		return
	_engine_player.pitch_scale = 0.8 + clampf(absf(speed_share), 0.0, 1.0) * 1.1
	if not _engine_player.playing:
		_engine_player.play()


func set_siren(on: bool) -> void:
	if on and not _siren_player.playing:
		_siren_player.play()
		_caption("[siren on]")
	elif not on and _siren_player.playing:
		_siren_player.stop()
		_caption("[siren off]")


func is_siren_playing() -> bool:
	return _siren_player.playing


func _caption(text: String) -> void:
	if not text.is_empty() and GameState.captions_enabled:
		caption_requested.emit(text)


# ======================================================================================
# Sound generation (samples are floats from -1 to 1)
# ======================================================================================

## A tone that decays: frequency, frequency slide per second, loudness, decay rate.
func _tone(seconds: float, frequency: float, slide: float, loudness: float, decay: float) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(int(seconds * MIX_RATE))
	var phase := 0.0
	for index in range(samples.size()):
		var t := float(index) / MIX_RATE
		phase += TAU * (frequency + slide * t) / MIX_RATE
		samples[index] = sin(phase) * loudness * exp(-decay * t)
	return samples


## A burst of noise that decays (deterministic, so every run sounds the same).
func _noise(seconds: float, loudness: float, decay: float) -> PackedFloat32Array:
	var generator := RandomNumberGenerator.new()
	generator.seed = 7
	var samples := PackedFloat32Array()
	samples.resize(int(seconds * MIX_RATE))
	for index in range(samples.size()):
		var t := float(index) / MIX_RATE
		samples[index] = generator.randf_range(-1.0, 1.0) * loudness * exp(-decay * t)
	return samples


func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(maxi(a.size(), b.size()))
	for index in range(samples.size()):
		var value := 0.0
		if index < a.size():
			value += a[index]
		if index < b.size():
			value += b[index]
		samples[index] = clampf(value, -1.0, 1.0)
	return samples


## One second of a low diesel-like hum; whole cycles, so it loops without a click.
func _engine_loop() -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(MIX_RATE)
	for index in range(samples.size()):
		var t := float(index) / MIX_RATE
		var value := sin(TAU * 55.0 * t) * 0.45 + sin(TAU * 110.0 * t) * 0.25 + sin(TAU * 165.0 * t) * 0.12
		value *= 0.75 + 0.25 * sin(TAU * 11.0 * t)  # gentle chug
		samples[index] = value * 0.8
	return samples


## Two seconds of a wail siren rising and falling (generic, not a real service's pattern).
func _siren_loop() -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(MIX_RATE * 2)
	var phase := 0.0
	for index in range(samples.size()):
		var t := float(index) / MIX_RATE
		var frequency := 900.0 + 400.0 * sin(TAU * 0.5 * t - PI * 0.5)
		phase += TAU * frequency / MIX_RATE
		samples[index] = sin(phase) * 0.5
	return samples


func _make_stream(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for index in range(samples.size()):
		data.encode_s16(index * 2, int(clampf(samples[index], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream
