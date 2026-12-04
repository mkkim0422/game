extends Node
## 레트로 효과음(자동 로드 이름: Sfx). 음원 파일 없이 AudioStreamGenerator로 합성한다.
## 시작할 때 파형을 한 번 만들어 두고, 재생할 때 재생기 버퍼에 밀어 넣는다.

const RATE := 22050.0
const VOICES := 10
const BUFFER_SEC := 0.5

var sounds: Dictionary = {}       # 이름 -> PackedVector2Array
var play_count: Dictionary = {}   # 개발용: 이름별 재생 횟수
var volume_db := -8.0

var _players: Array = []
var _busy_until: Array = []
var _last_played: Dictionary = {}


func _ready() -> void:
	for i in VOICES:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = RATE
		gen.buffer_length = BUFFER_SEC
		var p := AudioStreamPlayer.new()
		p.stream = gen
		p.volume_db = volume_db
		add_child(p)
		_players.append(p)
		_busy_until.append(0)
	_build()


## 주파수가 f0에서 f1로 미끄러지는 한 음. wave: square | tri | saw | noise
func _tone(dur: float, f0: float, f1: float, wave: String, vol: float, decay := 4.0, duty := 0.5, vibrato := 0.0) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var held := 0.0
	var hold_left := 0.0
	for i in n:
		var t := float(i) / n
		var f := f0 * pow(f1 / f0, t)
		if vibrato > 0.0:
			f *= 1.0 + 0.06 * sin(t * dur * TAU * vibrato)
		phase = fmod(phase + f / RATE, 1.0)
		var v := 0.0
		match wave:
			"square":
				v = 1.0 if phase < duty else -1.0
			"tri":
				v = 4.0 * absf(phase - 0.5) - 1.0
			"saw":
				v = 2.0 * phase - 1.0
			"noise":
				# 게임기식 잡음: 주파수에 맞춰 난수를 잠깐씩 붙들어 둔다
				hold_left -= f / RATE
				if hold_left <= 0.0:
					hold_left += 1.0
					held = randf_range(-1.0, 1.0)
				v = held
		var env := exp(-decay * t) * minf(1.0, i / 40.0) * minf(1.0, (n - i) / 60.0)
		out[i] = v * env * vol
	return out


func _mix(layers: Array) -> PackedVector2Array:
	var n := 0
	for l in layers:
		n = maxi(n, l.size())
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var v := 0.0
		for l in layers:
			if i < l.size():
				v += l[i]
		# 16단계로 깎아 거친 질감을 낸다
		v = clampf(round(v * 16.0) / 16.0, -1.0, 1.0)
		out[i] = Vector2(v, v)
	return out


func _seq(parts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p in parts:
		out.append_array(p)
	return out


func _build() -> void:
	sounds["hit"] = _mix([_tone(0.09, 5200, 900, "noise", 0.55, 6.0), _tone(0.11, 240, 70, "square", 0.5, 5.0, 0.4)])
	sounds["crit"] = _mix([_tone(0.1, 7000, 1200, "noise", 0.6, 5.0), _tone(0.13, 320, 80, "square", 0.5, 4.0, 0.35),
		_seq([_tone(0.05, 990, 990, "square", 0.32, 1.5, 0.25), _tone(0.11, 1480, 1480, "square", 0.34, 3.0, 0.25)])])
	sounds["swing"] = _mix([_tone(0.12, 3800, 700, "noise", 0.28, 3.5)])
	sounds["arrow"] = _mix([_tone(0.1, 1900, 520, "saw", 0.3, 4.5), _tone(0.06, 6500, 2600, "noise", 0.25, 5.0)])
	sounds["dash"] = _mix([_tone(0.16, 700, 4200, "noise", 0.34, 2.2), _tone(0.14, 180, 520, "tri", 0.3, 2.5)])
	sounds["magic"] = _mix([_tone(0.17, 520, 1320, "tri", 0.42, 3.0, 0.5, 26.0), _tone(0.17, 1040, 2640, "square", 0.12, 3.5, 0.2)])
	sounds["hammer"] = _mix([_tone(0.26, 130, 38, "square", 0.6, 3.2, 0.5), _tone(0.2, 1800, 260, "noise", 0.5, 4.0)])
	sounds["skill"] = _mix([_seq([_tone(0.05, 440, 440, "square", 0.3, 1.0, 0.25), _tone(0.05, 660, 660, "square", 0.3, 1.0, 0.25),
		_tone(0.12, 880, 880, "square", 0.32, 3.0, 0.25)])])
	sounds["blink"] = _mix([_tone(0.12, 1600, 260, "tri", 0.4, 3.0), _tone(0.08, 3000, 9000, "noise", 0.2, 3.0)])
	sounds["status"] = _mix([_tone(0.05, 1500, 900, "square", 0.16, 4.0, 0.2)])
	sounds["freeze"] = _mix([_seq([_tone(0.04, 2200, 2200, "tri", 0.3, 1.0), _tone(0.04, 2900, 2900, "tri", 0.3, 1.0), _tone(0.1, 3900, 3900, "tri", 0.3, 4.0)])])
	sounds["zap"] = _mix([_tone(0.09, 9000, 3000, "noise", 0.3, 3.0), _tone(0.09, 1400, 300, "saw", 0.3, 4.0)])
	sounds["boom"] = _mix([_tone(0.24, 900, 120, "noise", 0.6, 3.5), _tone(0.22, 160, 45, "tri", 0.6, 3.0)])
	sounds["ui"] = _mix([_tone(0.05, 760, 760, "square", 0.22, 3.0, 0.25)])
	sounds["hurt"] = _mix([_tone(0.16, 300, 90, "saw", 0.5, 3.0), _tone(0.08, 2400, 500, "noise", 0.4, 5.0)])
	sounds["bless"] = _mix([_seq([_tone(0.07, 660, 660, "tri", 0.34, 1.0), _tone(0.07, 880, 880, "tri", 0.34, 1.0),
		_tone(0.07, 1100, 1100, "tri", 0.34, 1.0), _tone(0.2, 1320, 1320, "tri", 0.36, 3.0)])])
	sounds["coin"] = _mix([_seq([_tone(0.04, 1320, 1320, "square", 0.24, 1.0, 0.25), _tone(0.12, 1980, 1980, "square", 0.24, 4.0, 0.25)])])
	sounds["door"] = _mix([_tone(0.2, 110, 60, "square", 0.45, 3.0), _tone(0.12, 900, 200, "noise", 0.35, 4.0)])
	# 연성: 차오르는 음 / 신화 잭팟: 올라가는 팡파르 + 반짝임 / 강화: 모루 두드림 / 분해: 불길
	sounds["craft"] = _mix([_tone(0.35, 220, 880, "tri", 0.34, 0.5), _tone(0.12, 1760, 1760, "square", 0.16, 5.0, 0.25)])
	sounds["jackpot"] = _mix([_seq([_tone(0.09, 523, 523, "square", 0.3, 1.0, 0.25), _tone(0.09, 659, 659, "square", 0.3, 1.0, 0.25),
		_tone(0.09, 784, 784, "square", 0.3, 1.0, 0.25), _tone(0.09, 1047, 1047, "square", 0.3, 1.0, 0.25),
		_tone(0.09, 1319, 1319, "square", 0.3, 1.0, 0.25), _tone(0.5, 1568, 1568, "square", 0.32, 2.0, 0.25, 6.0)]),
		_seq([_tone(0.45, 262, 262, "tri", 0.3, 0.5), _tone(0.5, 392, 523, "tri", 0.3, 1.5)]),
		_tone(0.95, 6000, 9000, "noise", 0.1, 1.5)])
	sounds["anvil"] = _mix([_tone(0.2, 1900, 1700, "tri", 0.4, 6.0), _tone(0.05, 3000, 800, "noise", 0.4, 6.0), _tone(0.1, 180, 90, "square", 0.3, 4.0)])
	sounds["melt"] = _mix([_tone(0.4, 900, 200, "noise", 0.38, 2.0), _tone(0.3, 140, 70, "saw", 0.3, 2.5)])
	# 타로카드: 석판이 가볍게 놓이는 소리 / 맑은 확인음
	sounds["card"] = _mix([_tone(0.06, 2600, 700, "noise", 0.2, 7.0), _tone(0.09, 210, 120, "tri", 0.3, 5.0)])
	sounds["confirm"] = _mix([_seq([_tone(0.05, 1175, 1175, "tri", 0.3, 1.0), _tone(0.24, 1760, 1760, "tri", 0.32, 3.5)]),
		_tone(0.28, 3520, 3520, "tri", 0.07, 4.0)])
	sounds["shatter"] = _mix([_tone(0.3, 2400, 300, "noise", 0.55, 3.0), _tone(0.22, 900, 120, "square", 0.3, 4.0)])
	sounds["bell"] = _mix([_tone(0.9, 392, 388, "tri", 0.5, 2.2), _tone(0.9, 784, 780, "tri", 0.22, 3.0), _tone(0.5, 1176, 1170, "tri", 0.1, 4.0)])
	sounds["clang"] = _mix([_tone(0.1, 2700, 2000, "square", 0.16, 3.0), _tone(0.05, 5200, 1600, "noise", 0.2, 4.0)])
	sounds["warning"] = _mix([_seq([_tone(0.18, 880, 880, "square", 0.26, 0.6, 0.4), _tone(0.18, 620, 620, "square", 0.26, 0.6, 0.4),
		_tone(0.18, 880, 880, "square", 0.26, 0.6, 0.4), _tone(0.22, 620, 620, "square", 0.26, 0.8, 0.4)])])
	sounds["deny"] = _mix([_tone(0.08, 200, 150, "square", 0.22, 2.5, 0.3)])


## 같은 소리가 한 프레임에 여러 번 겹치지 않도록 최소 간격(초)을 둔다.
func play(sound: String, pitch := 1.0, min_gap := 0.03) -> void:
	if not sounds.has(sound):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sound, -1000)) < int(min_gap * 1000.0):
		return
	_last_played[sound] = now
	var idx := -1
	for i in VOICES:
		if _busy_until[i] <= now:
			idx = i
			break
	if idx < 0:
		idx = 0
	var buf: PackedVector2Array = sounds[sound]
	var p: AudioStreamPlayer = _players[idx]
	p.pitch_scale = pitch * randf_range(0.96, 1.04)
	p.play()
	var playback := p.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback != null:
		playback.push_buffer(buf)
	_busy_until[idx] = now + int(buf.size() / RATE / p.pitch_scale * 1000.0) + 20
	play_count[sound] = int(play_count.get(sound, 0)) + 1
