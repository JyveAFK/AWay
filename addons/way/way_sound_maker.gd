class_name WaySoundMaker
extends RefCounted
## Makes the built-in wind, hum and water loops, so there are no sound files. The wind is
## SolarPunkGlider's. Safe on any thread.

const RATE: int = 22050


## Rushing wind: brown-ish noise through a slowly wandering low-pass.
static func make_wind() -> AudioStreamWAV:
	var n: int = RATE * 6
	var fade: int = int(RATE * 0.75)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(n + fade)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 41
	var low: float = 0.0
	var lower: float = 0.0
	for i: int in n + fade:
		var t: float = float(i) / RATE
		var gust: float = 0.5 + 0.5 * sin(t * 0.7) * sin(t * 0.29 + 1.0)
		low += (rng.randf_range(-1.0, 1.0) - low) * (0.01 + 0.03 * gust)
		lower += (low - lower) * 0.2
		samples[i] = lower * (0.6 + 0.4 * gust) * 3.2
	return _to_loop(_join_ends(samples, fade))


## The centre line: a deep chord whose notes are slightly apart, so it swells and fades by itself.
## Every note goes round a whole number of times, so the loop has no join.
static func make_hum() -> AudioStreamWAV:
	var n: int = RATE * 8
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(n)
	# Pitch in Hz (eighths only, for the 8 seconds) and loudness. The higher ones are for small speakers.
	var notes: Array[Vector2] = [Vector2(55.0, 0.30), Vector2(55.25, 0.18), Vector2(110.0, 0.20), Vector2(110.375, 0.14),
		Vector2(165.0, 0.09), Vector2(165.25, 0.07), Vector2(220.125, 0.06), Vector2(330.0, 0.03), Vector2(330.5, 0.03)]
	for note: Vector2 in notes:
		var step: float = TAU * note.x / RATE
		for i: int in n:
			samples[i] += sin(step * i) * note.y
	return _to_loop(samples)


## Lapping water: small waves that wash in and drain away, with a few drips.
static func make_water() -> AudioStreamWAV:
	var n: int = RATE * 10
	var fade: int = RATE
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 17
	# How strong the wash is, worked out coarsely. Waves run on past the end into the start.
	var coarse: int = 64
	var steps: int = ceili(float(n) / coarse)
	var wash: PackedFloat32Array = PackedFloat32Array()
	wash.resize(steps)
	var at: float = 0.0
	while at < 9.4:
		var rise: float = rng.randf_range(0.25, 0.5)
		var fall: float = rng.randf_range(0.3, 0.6)
		var strength: float = rng.randf_range(0.35, 1.0)
		for k: int in int((rise + fall * 5.0) * RATE / coarse):
			var t: float = float(k * coarse) / RATE
			var level: float = smoothstep(0.0, rise, t) if t < rise else exp((rise - t) / fall)
			wash[(int(at * RATE / coarse) + k) % steps] += level * strength
		at += rng.randf_range(0.7, 1.5)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(n + fade)
	var low: float = 0.0
	var lower: float = 0.0
	var rumble: float = 0.0
	for i: int in n + fade:
		@warning_ignore("integer_division")
		var level: float = minf(wash[(i % n) / coarse], 1.3)
		# A stronger wash is brighter too. Taking away the lowest part leaves water, not wind.
		low += (rng.randf_range(-1.0, 1.0) - low) * (0.08 + 0.22 * level)
		lower += (low - lower) * 0.35
		rumble += (lower - rumble) * 0.05
		samples[i] = (lower - rumble) * (0.12 + 0.88 * level) * 1.6
	samples = _join_ends(samples, fade)
	for drip: int in 26:
		var start: int = rng.randi_range(0, n - 1)
		var pitch: float = rng.randf_range(420.0, 1100.0)
		var loud: float = rng.randf_range(0.03, 0.1)
		var turn: float = 0.0
		for k: int in int(RATE * 0.12):
			var t: float = float(k) / RATE
			turn += TAU * pitch * (1.0 + t * 5.0) / RATE # The pitch rises as the bubble closes.
			samples[(start + k) % n] += sin(turn) * loud * minf(t * 400.0, 1.0) * exp(-t * 38.0)
	return _to_loop(samples)


## Blends what runs on past the end into the start, so the loop has no join.
static func _join_ends(samples: PackedFloat32Array, fade: int) -> PackedFloat32Array:
	var n: int = samples.size() - fade
	for i: int in fade:
		var t: float = float(i) / float(fade)
		# Noise doesn't add up like a tone: these two keep it equally loud all through.
		samples[i] = samples[i] * sqrt(t) + samples[n + i] * sqrt(1.0 - t)
	samples.resize(n)
	return samples


static func _to_loop(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data: PackedByteArray = PackedByteArray()
	data.resize(samples.size() * 2)
	for i: int in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = samples.size()
	return wav
