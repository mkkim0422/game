class_name CombatFx
extends Node2D
## 잠깐 그려졌다 사라지는 전투 이펙트(베기 궤적, 충격파 고리, 광선, 장판, 번개).
## 사용: CombatFx.spawn(부모, "ring", {"pos": p, "r0": 8, "r1": 60, "color": c, "dur": 0.3})

var kind := "ring"
var p: Dictionary = {}
var dur := 0.3
var _t := 0.0
var follow: Node2D = null     # 지정하면 그 노드를 따라다닌다


static func spawn(parent: Node, fx_kind: String, params: Dictionary) -> CombatFx:
	var fx := CombatFx.new()
	fx.kind = fx_kind
	fx.p = params
	fx.dur = float(params.get("dur", 0.3))
	fx.position = params.get("pos", Vector2.ZERO)
	fx.z_index = int(params.get("z", 10))
	fx.follow = params.get("follow", null)
	if params.get("add", true):
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		fx.material = m
	parent.add_child(fx)
	return fx


## 다층 가산 타격: 순백 코어 + 원소색 외곽 글로우 + 충격 고리 + ✦ 별빛 n개 + 불티 파티클(embers > 0일 때)
static func impact(parent: Node, pos: Vector2, color: Color, radius: float, stars := 2, embers := 0, ring := 0.0) -> void:
	spawn(parent, "core", {"pos": pos, "radius": radius, "color": color, "dur": 0.2, "z": 12})
	if ring > 0.0:
		spawn(parent, "ring", {"pos": pos, "r0": radius * 0.4, "r1": ring, "color": color, "dur": 0.32, "width": 3.0, "z": 11})
		spawn(parent, "ring", {"pos": pos, "r0": radius * 0.2, "r1": ring * 0.7, "color": Color(1.4, 1.4, 1.3), "dur": 0.22, "width": 1.5, "z": 11})
	for i in stars:
		var off := Vector2.from_angle(randf() * TAU) * randf_range(radius * 0.3, radius * 1.1)
		spawn(parent, "star", {"pos": pos + off, "size": randf_range(6.0, 11.0) * (1.0 + radius / 60.0), "color": color.lerp(Color.WHITE, 0.4),
			"dur": randf_range(0.22, 0.34), "spin": randf() * 0.5, "z": 13})
	if embers > 0:
		AdvanceFx.sparks(parent, pos, color.lerp(Color(1.0, 0.7, 0.3), 0.5), embers, 90.0 + radius * 2.0)


## 기본 근접 적중: 각도가 다른 초승달 베기 2~3겹 + 파편 불꽃
static func crescents(parent: Node, pos: Vector2, angle: float, color: Color, big := false) -> void:
	var n := 3 if big else 2
	for i in n:
		var a := angle + deg_to_rad([-28.0, 24.0, 2.0][i]) + randf_range(-0.15, 0.15)
		spawn(parent, "arc", {"pos": pos - Vector2.from_angle(a) * 14.0, "radius": 18.0 + 5.0 * i, "angle": a, "arc": 70.0 - i * 10.0,
			"dir": 1.0 if i % 2 == 0 else -1.0, "color": color.lerp(Color.WHITE, 0.25), "dur": 0.14 + 0.03 * i, "z": 12})
	spawn(parent, "burst", {"pos": pos, "radius": 16.0 if big else 11.0, "count": 8 if big else 5, "color": Color(1.3, 1.15, 0.8), "dur": 0.16, "spin": randf() * TAU, "z": 12})


## 굵은 외곽선 콜아웃 글씨(예: "연쇄 폭발!")가 튀어나왔다 사라진다
static func callout(parent: Node, pos: Vector2, value: String, color: Color) -> Label:
	var l := Game.label(value, 16, color)
	l.add_theme_font_override("font", Game.BOLD)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	l.size = Vector2(160, 20)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.pivot_offset = Vector2(80, 10)
	l.position = pos - Vector2(80, 10)
	l.z_index = 45
	l.scale = Vector2(1.9, 1.9)
	parent.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "position:y", l.position.y - 18.0, 0.8)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.3).set_delay(0.5)
	tw.tween_callback(l.queue_free)
	return l


func _process(delta: float) -> void:
	_t += delta
	if follow != null and is_instance_valid(follow):
		global_position = follow.global_position + p.get("offset", Vector2.ZERO)
	if _t >= dur:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := clampf(_t / dur, 0.0, 1.0)
	var color: Color = p.get("color", Color.WHITE)
	var fade := 1.0 - k
	match kind:
		"ring":       # 퍼져 나가는 고리
			var r := lerpf(float(p.get("r0", 4.0)), float(p.get("r1", 40.0)), 1.0 - pow(1.0 - k, 2.0))
			draw_arc(Vector2.ZERO, r, 0, TAU, 40, Color(color, fade), float(p.get("width", 3.0)) * (1.0 - 0.6 * k))
			draw_circle(Vector2.ZERO, r, Color(color, 0.16 * fade))
		"arc":        # 부채꼴 베기 궤적
			var radius := float(p.get("radius", 40.0))
			var a := float(p.get("angle", 0.0))
			var half := deg_to_rad(float(p.get("arc", 120.0))) * 0.5
			var sweep := lerpf(-half, half, minf(1.0, k * 2.2)) * float(p.get("dir", 1.0))
			var from := a - half * float(p.get("dir", 1.0))
			var pts := PackedVector2Array()
			var steps := 14
			for i in steps + 1:
				var ang := lerpf(from, a + sweep, float(i) / steps)
				pts.append(Vector2.from_angle(ang) * radius)
			for i in steps + 1:
				var ang2 := lerpf(a + sweep, from, float(i) / steps)
				pts.append(Vector2.from_angle(ang2) * radius * 0.62)
			if pts.size() >= 3:
				draw_colored_polygon(pts, Color(color, 0.75 * fade))
			draw_arc(Vector2.ZERO, radius, minf(from, a + sweep), maxf(from, a + sweep), 16, Color(1, 1, 1, fade), 2.0)
		"line":       # 직선 광선·균열
			var d: Vector2 = p.get("dir", Vector2.RIGHT)
			var length := float(p.get("length", 100.0))
			var width := float(p.get("width", 10.0)) * (1.0 - 0.5 * k)
			draw_line(Vector2.ZERO, d * length, Color(color, 0.55 * fade), width)
			draw_line(Vector2.ZERO, d * length, Color(1, 1, 1, fade), maxf(1.0, width * 0.3))
		"zone":       # 바닥 장판
			var r2 := float(p.get("radius", 40.0))
			var appear := minf(1.0, _t / 0.15)
			var out := minf(1.0, (dur - _t) / 0.2)
			draw_circle(Vector2.ZERO, r2 * appear, Color(color, 0.2 * out))
			draw_arc(Vector2.ZERO, r2 * appear, 0, TAU, 40, Color(color, 0.85 * out), 1.5)
			draw_arc(Vector2.ZERO, r2 * appear * (0.55 + 0.1 * sin(_t * 9.0)), 0, TAU, 28, Color(color, 0.35 * out), 1.0)
		"bolt":       # 번개
			var to: Vector2 = p.get("to", Vector2.ZERO) - position
			var pts2 := PackedVector2Array([Vector2.ZERO])
			var segs := 6
			var normal := to.orthogonal().normalized()
			for i in range(1, segs):
				pts2.append(to * (float(i) / segs) + normal * randf_range(-7.0, 7.0))
			pts2.append(to)
			draw_polyline(pts2, Color(color, fade), 2.0)
			draw_polyline(pts2, Color(1, 1, 1, fade), 1.0)
		"burst":      # 타격 불꽃
			var n := int(p.get("count", 6))
			var r3 := float(p.get("radius", 14.0))
			for i in n:
				var ang3 := TAU * i / n + float(p.get("spin", 0.0))
				var d2 := Vector2.from_angle(ang3)
				draw_line(d2 * r3 * (0.3 + 0.7 * k), d2 * r3 * (0.7 + 0.7 * k), Color(color, fade), 2.0)
			draw_circle(Vector2.ZERO, r3 * 0.45 * fade, Color(1, 1, 1, fade))
		"star":       # 십자 별빛 ✦: 가늘고 긴 마름모 두 개 + 하얀 심
			var grow := sin(minf(1.0, k * 1.6) * PI)
			var s := float(p.get("size", 8.0)) * (0.35 + 0.65 * grow)
			var w := s * 0.16
			draw_set_transform(Vector2.ZERO, float(p.get("spin", 0.0)) + k * 0.6)
			draw_colored_polygon(PackedVector2Array([Vector2(0, -s), Vector2(w, 0), Vector2(0, s), Vector2(-w, 0)]), Color(color, fade))
			draw_colored_polygon(PackedVector2Array([Vector2(-s, 0), Vector2(0, -w), Vector2(s, 0), Vector2(0, w)]), Color(color, fade))
			draw_circle(Vector2.ZERO, maxf(1.0, s * 0.2), Color(1.6, 1.6, 1.6, fade))
			draw_set_transform(Vector2.ZERO)
		"core":       # 순백 발광 코어(HDR 1 이상이라 2D 글로우가 번진다) + 원소색 외곽 글로우
			var r4 := float(p.get("radius", 12.0))
			var g := 1.0 - pow(k, 0.6)
			draw_circle(Vector2.ZERO, r4 * (1.0 + 0.8 * k), Color(color, 0.28 * g))
			draw_circle(Vector2.ZERO, r4 * (0.75 + 0.4 * k), Color(color * 1.25, 0.45 * g))
			draw_circle(Vector2.ZERO, r4 * 0.45 * (1.0 - 0.5 * k), Color(1.7, 1.7, 1.6, g))
		"ghost":      # 대시 잔상
			var tex: Texture2D = p.get("texture", null)
			if tex != null:
				var size := tex.get_size()
				var off: Vector2 = p.get("tex_offset", Vector2.ZERO)
				var flip := -1.0 if p.get("flip", false) else 1.0
				draw_set_transform(Vector2.ZERO, 0.0, Vector2(flip, 1.0) * float(p.get("scale", 1.0)))
				draw_texture(tex, off - size * 0.5, Color(color, 0.55 * fade))


## 픽셀 파편: 사방으로 튀어 올랐다가 바닥에 떨어져 사라진다(얼음 조각·부서진 상자·모루 불꽃)
static func shards(parent: Node, pos: Vector2, colors: Array, count: int, power := 1.0) -> void:
	for i in count:
		var d := Polygon2D.new()
		var r := randf_range(1.4, 3.0)
		d.polygon = PackedVector2Array([Vector2(-r, -r * 0.6), Vector2(r, -r), Vector2(r * 0.7, r), Vector2(-r * 0.8, r * 0.7)])
		d.color = colors[i % colors.size()]
		d.position = pos
		d.rotation = randf() * TAU
		d.z_index = 8
		parent.add_child(d)
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a) * 0.6) * randf_range(16.0, 44.0) * power
		var up := randf_range(10.0, 24.0) * power
		var land := pos + v + Vector2(0, randf_range(4.0, 10.0))
		var tw := d.create_tween()
		tw.set_parallel(true)
		tw.tween_property(d, "position:x", land.x, 0.42).set_ease(Tween.EASE_OUT)
		tw.tween_property(d, "position:y", pos.y + v.y * 0.4 - up, 0.18).set_ease(Tween.EASE_OUT)
		tw.tween_property(d, "position:y", land.y, 0.24).set_delay(0.18).set_ease(Tween.EASE_IN)
		tw.tween_property(d, "rotation", d.rotation + randf_range(-6.0, 6.0), 0.42)
		tw.tween_property(d, "modulate:a", 0.0, 0.25).set_delay(0.5)
		tw.chain().tween_callback(d.queue_free)
