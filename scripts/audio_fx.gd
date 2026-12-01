extends Node

var _streams := {}


func _ready() -> void:
	_streams["ui"] = _tones([{"f": 740.0, "g": 0.3, "a": 0.0, "d": 0.05}], 0.06)
	_streams["unscrew"] = _tones([
		{"f": 210.0, "g": 0.35, "a": 0.0, "d": 0.07},
		{"f": 120.0, "g": 0.22, "a": 0.04, "d": 0.08},
	], 0.12)
	_streams["snap"] = _tones([
		{"f": 540.0, "g": 0.32, "a": 0.0, "d": 0.04},
		{"f": 820.0, "g": 0.26, "a": 0.045, "d": 0.07},
	], 0.12)
	_streams["wipe"] = _noise(0.1, 0.16)
	_streams["tick"] = _tones([{"f": 1400.0, "g": 0.12, "a": 0.0, "d": 0.015}], 0.02)
	_streams["pop"] = _tones([
		{"f": 300.0, "g": 0.3, "a": 0.0, "d": 0.05},
		{"f": 620.0, "g": 0.22, "a": 0.03, "d": 0.06},
	], 0.1)
	_streams["beep"] = _tones([
		{"f": 1046.0, "g": 0.22, "a": 0.0, "d": 0.06},
		{"f": 1318.0, "g": 0.22, "a": 0.08, "d": 0.08},
	], 0.18)
	_streams["buzz"] = _tones([
		{"f": 110.0, "g": 0.35, "a": 0.0, "d": 0.22},
		{"f": 116.0, "g": 0.3, "a": 0.0, "d": 0.22},
	], 0.24)
	_streams["power"] = _tones([
		{"f": 523.0, "g": 0.28, "a": 0.0, "d": 0.16},
		{"f": 659.0, "g": 0.28, "a": 0.12, "d": 0.16},
		{"f": 784.0, "g": 0.26, "a": 0.24, "d": 0.22},
	], 0.48)


func play(kind: String) -> void:
	if not _streams.has(kind):
		return
	var progress := get_node_or_null("/root/Progress")
	if progress != null and progress.muted:
		return
	var player := AudioStreamPlayer.new()
	player.stream = _streams[kind]
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func _tones(notes: Array, seconds: float) -> AudioStreamWAV:
	var rate := 22050
	var frames := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(rate)
		var sample := 0.0
		for note in notes:
			var start := float(note["a"])
			var dur := float(note["d"])
			if t < start or t > start + dur:
				continue
			var local := (t - start) / dur
			var env := (1.0 - local) * (1.0 - local)
			sample += sin(TAU * float(note["f"]) * t) * float(note["g"]) * env
		var value := int(clampf(sample, -1.0, 1.0) * 32767.0)
		data[i * 2] = value & 255
		data[i * 2 + 1] = (value >> 8) & 255
	return _wav(rate, data)


func _noise(seconds: float, gain: float) -> AudioStreamWAV:
	var rate := 22050
	var frames := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var env := 1.0 - float(i) / float(frames)
		var value := int(clampf(randf_range(-1.0, 1.0) * gain * env * env, -1.0, 1.0) * 32767.0)
		data[i * 2] = value & 255
		data[i * 2 + 1] = (value >> 8) & 255
	return _wav(rate, data)


func _wav(rate: int, data: PackedByteArray) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream
