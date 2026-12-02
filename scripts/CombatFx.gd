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
		"ghost":      # 대시 잔상
			var tex: Texture2D = p.get("texture", null)
			if tex != null:
				var size := tex.get_size()
				var off: Vector2 = p.get("tex_offset", Vector2.ZERO)
				var flip := -1.0 if p.get("flip", false) else 1.0
				draw_set_transform(Vector2.ZERO, 0.0, Vector2(flip, 1.0))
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
