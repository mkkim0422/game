class_name AdvanceFx
extends RefCounted
## 전직 각성기(하보크 쇼크·피어싱 스톰·아케인 메테오)와 전직 의식의 다층 이펙트 부품.
## 전부 Polygon2D·Line2D·CPUParticles2D 노드를 잠깐 만들었다가 트윈으로 지운다(셰이더 없음).


static func _add() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m


static func _fade(n: CanvasItem, hold: float, out: float) -> void:
	var tw := n.create_tween()
	tw.tween_interval(hold)
	tw.tween_property(n, "modulate:a", 0.0, out)
	tw.tween_callback(n.queue_free)


## 시전 섬광: 짧게 번쩍이는 마름모 빛 + 얇은 고리
static func cast_flash(parent: Node, pos: Vector2, color: Color, size := 14.0) -> void:
	var d := Polygon2D.new()
	d.polygon = PackedVector2Array([Vector2(0, -size), Vector2(size * 0.45, 0), Vector2(0, size), Vector2(-size * 0.45, 0)])
	d.color = Color(color.lerp(Color.WHITE, 0.6), 0.9)
	d.material = _add()
	d.position = pos
	d.z_index = 14
	parent.add_child(d)
	var tw := d.create_tween()
	tw.set_parallel(true)
	tw.tween_property(d, "scale", Vector2(2.2, 0.15), 0.14).from(Vector2(0.4, 1.0)).set_ease(Tween.EASE_OUT)
	tw.tween_property(d, "modulate:a", 0.0, 0.14)
	tw.chain().tween_callback(d.queue_free)
	CombatFx.spawn(parent, "ring", {"pos": pos, "r0": 3, "r1": size * 1.6, "color": color, "dur": 0.16, "width": 2.0})


## 바닥 균열: 가운데에서 사방으로 뻗는 들쭉날쭉한 금. 1초쯤 남았다가 옅어진다
static func cracks(parent: Node, pos: Vector2, radius: float, color: Color, count := 9) -> void:
	for i in count:
		var l := Line2D.new()
		var ang := TAU * i / count + randf_range(-0.25, 0.25)
		var dir := Vector2(cos(ang), sin(ang) * 0.6)      # 바닥에 누운 타원
		var len := radius * randf_range(0.45, 0.95)
		var pts := PackedVector2Array([Vector2.ZERO])
		for s in range(1, 6):
			pts.append(dir * len * s / 5.0 + dir.orthogonal() * randf_range(-5.0, 5.0))
		l.points = pts
		l.width = 2.5
		l.width_curve = _taper()
		l.default_color = Color(0.05, 0.03, 0.03, 0.85)
		l.position = pos
		l.z_index = -1
		parent.add_child(l)
		_fade(l, 0.9, 0.7)
		var glow := Line2D.new()      # 금 안쪽에서 새어 나오는 빛
		glow.points = pts
		glow.width = 1.2
		glow.default_color = Color(color, 0.9)
		glow.material = _add()
		glow.position = pos
		glow.z_index = -1
		parent.add_child(glow)
		_fade(glow, 0.25, 0.45)


static func _taper() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0.15))
	return c


## 솟구치는 에너지 기둥: 아래가 넓고 위가 좁은 빛기둥이 솟았다가 가늘어지며 사라진다
static func pillar(parent: Node, pos: Vector2, color: Color, height := 70.0, width := 12.0, delay := 0.0) -> void:
	for layer in 2:
		var p := Polygon2D.new()
		var w := width * (1.0 if layer == 0 else 0.4)
		p.polygon = PackedVector2Array([Vector2(-w, 0), Vector2(w, 0), Vector2(w * 0.35, -height), Vector2(-w * 0.35, -height)])
		p.color = Color(color, 0.55) if layer == 0 else Color(1, 1, 1, 0.85)
		p.material = _add()
		p.position = pos
		p.z_index = 11
		p.scale = Vector2(1.0, 0.0)
		parent.add_child(p)
		var tw := p.create_tween()
		tw.tween_interval(delay)
		tw.tween_property(p, "scale:y", 1.0, 0.09).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "scale:x", 0.0, 0.28).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(p, "modulate:a", 0.0, 0.28)
		tw.tween_callback(p.queue_free)


## 불꽃·빛 파편 파티클(한 번 터지고 사라진다)
static func sparks(parent: Node, pos: Vector2, color: Color, amount := 16, speed := 120.0, up := true) -> void:
	var cp := CPUParticles2D.new()
	cp.one_shot = true
	cp.explosiveness = 0.95
	cp.amount = amount
	cp.lifetime = 0.45
	cp.direction = Vector2(0, -1) if up else Vector2.RIGHT
	cp.spread = 70.0 if up else 180.0
	cp.gravity = Vector2(0, 260) if up else Vector2.ZERO
	cp.initial_velocity_min = speed * 0.5
	cp.initial_velocity_max = speed
	cp.scale_amount_min = 1.5
	cp.scale_amount_max = 3.0
	cp.color = color
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(color, 0.0))
	cp.color_ramp = g
	cp.material = _add()
	cp.position = pos
	cp.z_index = 13
	parent.add_child(cp)
	cp.emitting = true
	parent.get_tree().create_timer(0.9).timeout.connect(cp.queue_free)


## 초고속 잔상 궤적: 굵은 색 띠 + 흰 심지. 끝으로 갈수록 가늘다
static func trail(parent: Node, from: Vector2, to: Vector2, color: Color, width := 14.0) -> void:
	for layer in 2:
		var l := Line2D.new()
		l.points = PackedVector2Array([from, to])
		l.width = width if layer == 0 else width * 0.3
		l.default_color = Color(color, 0.7) if layer == 0 else Color(1, 1, 1, 0.95)
		l.begin_cap_mode = Line2D.LINE_CAP_ROUND
		l.end_cap_mode = Line2D.LINE_CAP_ROUND
		l.material = _add()
		l.z_index = 12
		parent.add_child(l)
		var tw := l.create_tween()
		tw.set_parallel(true)
		tw.tween_property(l, "width", 0.0, 0.3 if layer == 0 else 0.4).set_ease(Tween.EASE_IN)
		tw.tween_property(l, "modulate:a", 0.0, 0.4)
		tw.chain().tween_callback(l.queue_free)


## 지그재그 번개 아크(적과 적 사이)
static func zigzag(parent: Node, from: Vector2, to: Vector2, color: Color) -> void:
	var d := to - from
	var n := d.orthogonal().normalized()
	var segs := maxi(4, int(d.length() / 16.0))
	for layer in 2:
		var pts := PackedVector2Array([from])
		for i in range(1, segs):
			pts.append(from + d * (float(i) / segs) + n * randf_range(-9.0, 9.0))
		pts.append(to)
		var l := Line2D.new()
		l.points = pts
		l.width = 3.5 if layer == 0 else 1.4
		l.default_color = Color(color, 0.85) if layer == 0 else Color(1, 1, 1, 1)
		l.joint_mode = Line2D.LINE_JOINT_SHARP
		l.material = _add()
		l.z_index = 13
		parent.add_child(l)
		_fade(l, 0.08, 0.2)


## 마법진 룬 예고 링: 원 두 겹 + 안쪽 별(삼각형 둘)이 돌면서 조여든다
static func rune_ring(parent: Node, pos: Vector2, radius: float, color: Color, dur: float) -> void:
	var root := Node2D.new()
	root.position = pos
	root.scale = Vector2(1.0, 0.55)      # 바닥에 누운 원
	root.z_index = -1
	root.material = _add()
	parent.add_child(root)
	for k in [1.0, 0.72]:
		var ring := Line2D.new()
		var pts := PackedVector2Array()
		for i in 41:
			pts.append(Vector2.from_angle(TAU * i / 40.0) * radius * k)
		ring.points = pts
		ring.width = 2.0
		ring.default_color = Color(color, 0.9)
		ring.use_parent_material = true
		root.add_child(ring)
	var star := Node2D.new()
	star.use_parent_material = true
	root.add_child(star)
	for flip in 2:
		var tri := Line2D.new()
		var tp := PackedVector2Array()
		for i in 4:
			tp.append(Vector2.from_angle(TAU * i / 3.0 + PI * flip) * radius * 0.72)
		tri.points = tp
		tri.width = 1.5
		tri.default_color = Color(color.lerp(Color.WHITE, 0.4), 0.85)
		tri.use_parent_material = true
		star.add_child(tri)
	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(star, "rotation", PI * 0.8, dur)
	tw.tween_property(root, "modulate:a", 1.0, dur * 0.4).from(0.0)
	tw.chain().tween_property(root, "modulate:a", 0.0, 0.18)
	tw.chain().tween_callback(root.queue_free)


## 떨어지는 운석: 비스듬히 내려오는 불덩이 + 꼬리. dur초 뒤 pos에 닿고 사라진다
static func meteor(parent: Node, pos: Vector2, color: Color, dur: float) -> void:
	var from := pos + Vector2(-90, -260)
	var rock := Polygon2D.new()
	rock.polygon = PackedVector2Array([Vector2(0, -9), Vector2(7, -4), Vector2(9, 4), Vector2(2, 9), Vector2(-7, 6), Vector2(-9, -3)])
	rock.color = Color(1.0, 0.95, 0.85)
	rock.position = from
	rock.z_index = 14
	parent.add_child(rock)
	var tail := Line2D.new()
	tail.points = PackedVector2Array([Vector2.ZERO, (from - pos).normalized() * 46.0])
	tail.width = 12.0
	tail.width_curve = _taper()
	tail.default_color = Color(color, 0.8)
	tail.material = _add()
	rock.add_child(tail)
	var tw := rock.create_tween()
	tw.set_parallel(true)
	tw.tween_property(rock, "position", pos, dur).set_ease(Tween.EASE_IN)
	tw.tween_property(rock, "rotation", 5.0, dur)
	tw.chain().tween_callback(rock.queue_free)


## 바닥 그을림 잔흔: 검은 타원이 2초쯤 남는다
static func scorch(parent: Node, pos: Vector2, radius: float) -> void:
	var p := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 20:
		pts.append(Vector2.from_angle(TAU * i / 20.0) * radius * randf_range(0.82, 1.0) * Vector2(1.0, 0.55))
	p.polygon = pts
	p.color = Color(0.03, 0.02, 0.04, 0.55)
	p.position = pos
	p.z_index = -2
	parent.add_child(p)
	_fade(p, 1.6, 0.9)


## 백열 코어 폭발: 흰 원이 번쩍 커졌다 사라진다
static func core_flash(parent: Node, pos: Vector2, radius: float, color: Color) -> void:
	for layer in 2:
		var p := Polygon2D.new()
		var pts := PackedVector2Array()
		for i in 24:
			pts.append(Vector2.from_angle(TAU * i / 24.0) * radius * (1.0 if layer == 0 else 0.5))
		p.polygon = pts
		p.color = Color(color, 0.6) if layer == 0 else Color(1, 1, 1, 0.95)
		p.material = _add()
		p.position = pos
		p.z_index = 12
		parent.add_child(p)
		var tw := p.create_tween()
		tw.set_parallel(true)
		tw.tween_property(p, "scale", Vector2(1.0, 1.0), 0.12).from(Vector2(0.2, 0.2)).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "modulate:a", 0.0, 0.22 + 0.08 * layer).set_delay(0.06)
		tw.chain().tween_callback(p.queue_free)
