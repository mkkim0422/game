class_name Hazard
extends Node2D
## 바이옴 함정. 플레이어 발이 범위 안에 있으면 최대 체력 비율로 피해를 준다(방어력 무시, 대시 무적은 통함).
## poison: 독 웅덩이(원) — 서 있으면 0.5초마다 피해 + 감속.
##   그림: 돌 테두리를 두른 패인 구덩이에 짙은 에메랄드 독액이 고여 일렁이고, 가끔 기포가 터지며 독기가 피어오른다.
##   독액 무늬는 처음 한 번 8프레임을 구워 두고(_liquid_frames) 모든 웅덩이가 같이 쓴다. 피해 범위(radius)는 독액 면과 같다.
## lava: 용암 해자(사각형) — 0.35초마다 큰 피해
## void: 공허 균열(원) — 3초마다 예고 후 폭발
## spike: 가시 바닥(사각형) — 주기적으로 솟아오름

const LAVA := preload("res://assets/tiles/biome_prop_r0_c4.png")
const RIFT := preload("res://assets/tiles/biome_prop_r1_c11.png")

var kind := "poison"
var radius := 30.0
var rect := Rect2()           # lava·spike: 이 노드 기준 사각형
var target: Node2D = null
var ratio := 0.0              # 0보다 크면 틱 피해 비율을 이 값으로 바꾼다(보스가 만든 용암은 해자보다 약하다)
var warm := 0.0               # 0보다 크면 그 시간(초) 동안은 피해 없이 깜빡이며 예고만 한다(보스가 발밑에 만든 용암을 피할 틈)
var life := -1.0              # 0보다 크면 그 시간(초) 뒤에 사라진다(보스가 만든 용암). 마지막 1초 동안 옅어진다
var _t := 0.0
var _tick := 0.0
var _armed := false
var _rim: PackedVector2Array          # poison: 독액 가장자리(= 피해 범위)
var _rim_out: PackedVector2Array      # poison: 돌 테두리 바깥선
var _stone: PackedFloat32Array        # poison: 테두리 돌 하나하나의 밝기
var _seed := 0.0

const POISON_SEG := 28
const POISON_LIP := 5.0               # 돌 테두리 너비(px)
const POISON_DEPTH := 4.0             # 구덩이 깊이: 위쪽 가장자리에서 독액 면이 이만큼 내려앉아 벽이 보인다
const LIQUID_SIZE := 64
const LIQUID_FRAMES := 8
const LIQUID_FPS := 5.0
static var _liquid: Array = []        # ImageTexture 8장(이어 붙는 64px 타일, 끝과 처음이 이어지는 반복 애니메이션)


func _ready() -> void:
	z_index = -2
	_t = randf() * 2.0
	if kind == "poison":
		_build_poison()
	if kind == "void":
		pass      # 밝은 테마: 검은 균열 그림 대신 _draw가 바닥에 연보랏빛 마법진을 그린다


## 독액 무늬 8프레임. 노이즈를 4단계 색으로 끊어 픽셀 그림처럼 만들고, 두 표본을 섞어 마지막 프레임이 첫 프레임으로 이어지게 한다
static func _liquid_frames() -> Array:
	if not _liquid.is_empty():
		return _liquid
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.seed = 4107
	noise.frequency = 1.0
	var shades := [Color("#3f9a4c"), Color("#58b45a"), Color("#74c95f"), Color("#9ade72"), Color("#cdf09c")]      # 밝은 테마: 거품 이는 연두 독액
	var n := LIQUID_SIZE
	var span := 2.2      # 한 바퀴 동안 노이즈 공간에서 흘러가는 깊이
	for f in LIQUID_FRAMES:
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		var k := float(f) / LIQUID_FRAMES
		for y in n:
			for x in n:
				# 타일이 이어 붙도록 원통 좌표로 표본을 뜬다(x, y 모두 한 바퀴 돌면 제자리)
				var ax := TAU * x / n
				var ay := TAU * y / n
				var px := cos(ax) * 0.55 + cos(ay) * 0.31
				var py := sin(ax) * 0.55 + sin(ay + 1.3) * 0.31
				var pz := sin(ay) * 0.5 + cos(ax + 0.7) * 0.22
				var a := noise.get_noise_3d(px * 2.6, py * 2.6, pz * 2.6 + k * span)
				var b := noise.get_noise_3d(px * 2.6, py * 2.6, pz * 2.6 + (k - 1.0) * span)
				var v := lerpf(a, b, k) * 0.5 + 0.5
				var c: Color = shades[0]
				if v > 0.72:
					c = shades[4]      # 드문 밝은 물결 마루
				elif v > 0.6:
					c = shades[3]
				elif v > 0.48:
					c = shades[2]
				elif v > 0.36:
					c = shades[1]
				img.set_pixel(x, y, c)
		_liquid.append(ImageTexture.create_from_image(img))
	return _liquid


func _build_poison() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_seed = randf() * 100.0
	_liquid_frames()
	_rim = PackedVector2Array()
	_rim_out = PackedVector2Array()
	_stone = PackedFloat32Array()
	for i in POISON_SEG:
		var a := TAU * i / POISON_SEG
		# 가장자리를 살짝 울퉁불퉁하게: 손으로 쌓은 돌 테두리처럼 보이게 한다(피해 범위에서 ±1.5px 안쪽)
		var wob := sin(a * 3.0 + _seed) * 1.1 + sin(a * 5.0 + _seed * 1.7) * 0.6
		var dir := Vector2(cos(a), sin(a))
		_rim.append(dir * (radius + wob))
		_rim_out.append(dir * (radius + POISON_LIP + wob * 0.4 + sin(a * 7.0 + _seed * 0.6) * 0.7))
		_stone.append(0.5 + 0.5 * sin(i * 12.9898 + _seed * 3.1))
	# 은은한 독기: 독액 위에서 천천히 피어올라 흩어진다
	var mist := CPUParticles2D.new()
	mist.amount = 9
	mist.lifetime = 2.6
	mist.preprocess = 2.6
	mist.randomness = 0.6
	mist.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	mist.emission_sphere_radius = radius * 0.7
	mist.direction = Vector2(0, -1)
	mist.spread = 25.0
	mist.gravity = Vector2(0, -5)
	mist.initial_velocity_min = 3.0
	mist.initial_velocity_max = 8.0
	mist.scale_amount_min = 2.0
	mist.scale_amount_max = 4.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	ramp.colors = PackedColorArray([Color(0.35, 0.95, 0.5, 0.0), Color(0.4, 0.95, 0.5, 0.3), Color(0.3, 0.8, 0.45, 0.0)])
	mist.color_ramp = ramp
	add_child(mist)


func _draw_poison() -> void:
	var n := POISON_SEG
	# 1) 돌 테두리: 돌 하나씩 밝기가 다른 사다리꼴. 빛이 왼쪽 위에서 오므로 오른쪽 아래 돌은 어둡다
	draw_colored_polygon(_rim_out, Color(0.36, 0.3, 0.26))
	for i in n:
		var j := (i + 1) % n
		var mid := (_rim[i] + _rim[j]).normalized()
		var lit := clampf(0.5 - 0.5 * (mid.x * 0.6 + mid.y * 0.8), 0.0, 1.0)      # 왼쪽 위를 보는 면이 밝다
		var v := 0.6 + 0.22 * lit + 0.08 * _stone[i]      # 아이보리 돌 테두리
		var gap := 0.06      # 돌 사이 틈
		var a0 := _rim[i].lerp(_rim[j], gap)
		var a1 := _rim[i].lerp(_rim[j], 1.0 - gap)
		var b0 := _rim_out[i].lerp(_rim_out[j], gap)
		var b1 := _rim_out[i].lerp(_rim_out[j], 1.0 - gap)
		draw_colored_polygon(PackedVector2Array([a0, a1, b1.lerp(a1, 0.12), b0.lerp(a0, 0.12)]), Color(minf(v, 0.92), minf(v * 0.96, 0.92), minf(v * 0.84, 0.92)))
	# 2) 구덩이 안쪽 벽: 위쪽 가장자리 아래로 어두운 벽이 보인다(독액 면이 바닥보다 낮다)
	draw_colored_polygon(_rim, Color(0.3, 0.42, 0.26))
	var surf := PackedVector2Array()
	var uvs := PackedVector2Array()
	var drift := Vector2(_t * 1.6, _t * 0.9 + _seed)
	for i in n:
		var p := _rim[i]
		var far := clampf(-p.y / radius, 0.0, 1.0)      # 화면 위쪽(먼 쪽) 가장자리일수록 많이 내려앉는다
		p.y += POISON_DEPTH * far
		p *= 0.985
		surf.append(p)
		uvs.append((p + global_position + drift) / LIQUID_SIZE)
	# 3) 독액: 구워 둔 무늬를 느리게 넘기며 조금씩 흘려보낸다
	var frames := _liquid_frames()
	var f := int(_t * LIQUID_FPS) % LIQUID_FRAMES
	draw_colored_polygon(surf, Color.WHITE, uvs, frames[f])
	# 4) 깊이감: 위쪽 벽이 드리우는 그림자와, 가운데로 갈수록 깊어지는 어둠
	for i in range(n / 2, n):      # 위쪽 반원(sin < 0). 통짜 초승달은 양 끝이 뾰족해 삼각 분할이 실패하므로 조각조각 사각형으로 그린다
		var p0 := surf[i]
		var p1 := surf[(i + 1) % n]
		var d0 := 5.0 * clampf(-p0.y / radius, 0.0, 1.0)
		var d1 := 5.0 * clampf(-p1.y / radius, 0.0, 1.0)
		if d0 + d1 < 0.6:
			continue
		draw_colored_polygon(PackedVector2Array([p0, p1, p1 + Vector2(0, maxf(d1, 0.3)), p0 + Vector2(0, maxf(d0, 0.3))]), Color(0.1, 0.25, 0.12, 0.3))
	draw_circle(Vector2(0, POISON_DEPTH * 0.5), radius * 0.45, Color(0.1, 0.3, 0.12, 0.12))
	# 5) 가장자리 물띠: 아래쪽(가까운 쪽) 가장자리에 독액이 돌에 닿아 밝게 번들거린다
	for i in n:
		var j := (i + 1) % n
		var near := clampf((surf[i].y + surf[j].y) * 0.5 / radius, 0.0, 1.0)
		if near > 0.1:
			draw_line(surf[i] * 0.97, surf[j] * 0.97, Color(0.35, 0.95, 0.5, 0.5 * near * (0.75 + 0.25 * sin(_t * 2.0 + i))), 1.0)
	# 6) 기포: 자리마다 제 박자로 천천히 부풀다가 톡 터지고, 한동안 쉰다
	for i in 4:
		var cycle := 2.6 + i * 0.55
		var ph := fmod(_t + _seed + i * 1.37, cycle) / cycle
		var turn := floorf((_t + _seed + i * 1.37) / cycle)
		var ang := (turn * 2.399 + i * 1.7 + _seed)
		var at := Vector2(cos(ang), sin(ang) * 0.8) * radius * (0.2 + 0.45 * fmod(turn * 0.618 + i * 0.31, 1.0)) + Vector2(0, POISON_DEPTH * 0.5)
		if ph < 0.42:
			var g := ph / 0.42
			var r := 1.0 + 2.2 * g
			draw_rect(Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), Color(0.07, 0.3, 0.18, 0.9))
			draw_rect(Rect2(at - Vector2(r - 1.0, r - 1.0), Vector2(r - 1.0, r - 1.0) * 2.0), Color(0.2, 0.62, 0.34, 0.9))
			draw_rect(Rect2(at + Vector2(-r + 1.0, -r + 1.0), Vector2(1, 1)), Color(0.85, 1.0, 0.8, 0.95))
		elif ph < 0.5:
			var k := (ph - 0.42) / 0.08      # 터지는 순간: 네 방향으로 튀는 방울과 번지는 고리
			for d in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1.4, 0.2), Vector2(1.4, 0.2)]:
				draw_rect(Rect2(at + d * (2.0 + 4.0 * k) + Vector2(0, -3.0 * sin(k * PI)), Vector2(1, 1)), Color(0.7, 1.0, 0.65, 1.0 - k))
			draw_arc(at, 2.5 + 3.5 * k, 0, TAU, 10, Color(0.45, 0.95, 0.55, 0.7 * (1.0 - k)), 1.0)


func _inside(p: Vector2) -> bool:
	var to := p - global_position
	if kind == "lava" or kind == "spike":
		return rect.has_point(to)
	return to.length() <= radius


## p가 독·용암·가시 함정 안에 있으면 가장 빨리 벗어나는 방향, 밖이면 ZERO. 자동 테스트 봇이 장판에서 걸어 나올 때 쓴다(사람은 보고 피한다)
func escape_dir(p: Vector2) -> Vector2:
	if (kind != "poison" and kind != "lava" and kind != "spike") or not _inside(p):      # 달아오르는 중인 용암도 미리 피한다
		return Vector2.ZERO
	var to := p - global_position
	if kind == "poison":
		return to.normalized() if to.length() > 0.5 else Vector2.RIGHT
	var gaps := [to.x - rect.position.x, rect.end.x - to.x, to.y - rect.position.y, rect.end.y - to.y]      # 왼·오른·위·아래 가장자리까지
	return [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN][gaps.find(gaps.min())]


func _hurt(ratio: float, text: String, color: Color) -> void:
	target.take_damage(Game.max_hp() * ratio, {"true_damage": true, "iframe": 0.0, "text": text, "color": color, "quiet": kind == "poison"})


func _process(delta: float) -> void:
	_t += delta
	_tick -= delta
	if warm > 0.0:
		warm -= delta
		modulate.a = 0.25 + 0.2 * sin(_t * 18.0)      # 달아오르는 중: 옅게 깜빡인다
		queue_redraw()
		return
	if life > 0.0:
		life -= delta
		if life <= 0.0:
			queue_free()
			return
	modulate.a = clampf(life, 0.0, 1.0) if life > 0.0 else 1.0
	queue_redraw()
	if target == null or not is_instance_valid(target):
		return
	var on := _inside(target.global_position)
	match kind:
		"poison":
			if on and float(target.get("poison_guard")) <= 0.0:      # 치유 요정이 독을 풀어 주면 잠깐 무시한다
				target.hazard_slow = 0.25
				if _tick <= 0.0:
					_tick = 0.5
					_hurt(0.03, "독", Color(0.5, 1.0, 0.35))
		"lava":
			if on and _tick <= 0.0:
				_tick = 0.35
				_hurt(ratio if ratio > 0.0 else 0.06, "용암", Color(1.0, 0.5, 0.2))
		"void":
			# 3초 주기: 마지막 0.9초 동안 예고, 끝에 폭발
			var phase := fmod(_t, 3.0)
			if phase > 2.1 and not _armed:
				_armed = true
				Telegraph.spawn(get_parent(), {"pos": global_position, "shape": "circle", "radius": radius, "dur": 0.9,
					"color": Color(0.7, 0.35, 1.0), "on_fire": _burst})
			elif phase < 1.0:
				_armed = false
		"spike":
			var phase2 := fmod(_t, 1.8)
			if phase2 > 1.2 and not _armed:
				_armed = true
				Sfx.play("swing", 1.8, 0.2)
				if on:
					_hurt(0.12, "가시", Color(0.9, 0.9, 1.0))
			elif phase2 < 1.0:
				_armed = false


func _burst(t: Telegraph) -> void:
	Sfx.play("boom", 1.3, 0.1)
	if is_instance_valid(target) and t.contains(target.global_position, 0.0):
		_hurt(0.14, "공허", Color(0.75, 0.45, 1.0))


func _draw() -> void:
	match kind:
		"poison":
			_draw_poison()
		"lava":
			draw_rect(rect.grow(3.0), Color(0.5, 0.3, 0.18))
			var x := rect.position.x
			while x < rect.end.x:
				var y := rect.position.y
				while y < rect.end.y:
					var w := minf(32.0, rect.end.x - x)
					var h := minf(32.0, rect.end.y - y)
					draw_texture_rect_region(LAVA, Rect2(x, y, w, h), Rect2(0, 8, w, minf(h, 16.0)))
					y += 32.0
				x += 32.0
			draw_rect(rect, Color(1.0, 0.75, 0.2, 0.12 + 0.1 * sin(_t * 3.0)))
			draw_rect(rect.grow(1.0), Color(1.0, 0.6, 0.2, 0.9), false, 1.0)
		"void":      # 연보랏빛 마법진: 옅게 채운 원 + 도는 룬 고리 두 겹 + 가운데 별
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.6))
			draw_circle(Vector2.ZERO, radius, Color(0.78, 0.6, 0.95, 0.22 + 0.08 * sin(_t * 4.0)))
			draw_arc(Vector2.ZERO, radius, 0, TAU, 48, Color(0.62, 0.36, 0.9, 0.85), 2.0)
			draw_arc(Vector2.ZERO, radius * 0.7, _t, _t + TAU * 0.8, 36, Color(0.86, 0.66, 0.95, 0.8), 1.5)
			for i in 6:
				var a := _t * 0.8 + i * TAU / 6.0
				draw_circle(Vector2.from_angle(a) * radius * 0.85, 2.0, Color(0.95, 0.8, 0.95))
			draw_set_transform(Vector2.ZERO)
		"spike":
			var up := fmod(_t, 1.8) > 1.2
			draw_rect(rect, Color(0.62, 0.58, 0.52, 0.75))
			draw_rect(rect, Color(0.42, 0.36, 0.32, 0.9), false, 1.0)
			var x2 := rect.position.x + 6.0
			while x2 < rect.end.x - 2.0:
				var y2 := rect.position.y + 8.0
				while y2 < rect.end.y:
					if up:
						draw_colored_polygon(PackedVector2Array([Vector2(x2 - 3, y2), Vector2(x2, y2 - 9), Vector2(x2 + 3, y2)]), Color(0.9, 0.9, 0.92))
					else:
						draw_circle(Vector2(x2, y2 - 2), 1.2, Color(0.36, 0.32, 0.3))
					y2 += 12.0
				x2 += 12.0
