class_name Telegraph
extends Node2D
## 적 공격 예고 장판. 바닥에 범위를 먼저 보여 주고, dur초 뒤에 on_fire(self)를 부른 뒤 번쩍이고 사라진다.
## shape: circle(radius) | ring(inner, radius) | line(dir, length, width) | cone(dir, arc, radius)

var shape := "circle"
var radius := 40.0
var inner := 0.0
var dir := Vector2.RIGHT
var length := 100.0
var width := 20.0
var arc := 90.0
var dur := 0.7
var color := Color(1.0, 0.25, 0.2)
var on_fire: Callable
var follow: Node2D = null
var caster: Node = null      # 예고를 건 적. 발동 전에 쓰러지면 on_fire를 부르지 않는다

var _t := 0.0
var _fired := false
var _has_caster := false


static func spawn(parent: Node, params: Dictionary) -> Telegraph:
	var t := Telegraph.new()
	for key in params:
		if key != "pos":
			t.set(key, params[key])
	t.position = params.get("pos", Vector2.ZERO)
	t._has_caster = t.caster != null
	t.z_index = -1
	parent.add_child(t)
	return t


## 그 지점이 범위 안인가 (pad만큼 넉넉하게)
func contains(point: Vector2, pad := 5.0) -> bool:
	var to := point - global_position
	match shape:
		"circle":
			return to.length() <= radius + pad
		"ring":
			return to.length() <= radius + pad and to.length() >= inner - pad
		"line":
			var along := to.dot(dir)
			return along >= -pad and along <= length + pad and absf(to.dot(dir.orthogonal())) <= width * 0.5 + pad
		"cone":
			return to.length() <= radius + pad and (to.length() < 8.0 or absf(dir.angle_to(to)) <= deg_to_rad(arc) * 0.5)
	return false


func _process(delta: float) -> void:
	_t += delta
	if follow != null and not _fired:
		if not is_instance_valid(follow):      # 예고하던 적이 먼저 쓰러졌다 — 발동 없이 사라진다
			queue_free()
			return
		global_position = follow.global_position
	if not _fired and _t >= dur:
		_fired = true
		if _has_caster and not is_instance_valid(caster):
			queue_free()
			return
		if on_fire.is_valid():
			on_fire.call(self)
	if _t >= dur + 0.18:
		queue_free()
	queue_redraw()


func _cone_points(r: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2.ZERO])
	var half := deg_to_rad(arc) * 0.5
	for i in 17:
		pts.append(Vector2.from_angle(dir.angle() + lerpf(-half, half, i / 16.0)) * r)
	return pts


func _draw() -> void:
	var k := clampf(_t / dur, 0.0, 1.0)
	if _fired:
		# 발동 순간: 하얗게 번쩍
		var f := 1.0 - (_t - dur) / 0.18
		_fill(1.0, Color(1, 0.95, 0.85, 0.75 * f))
		return
	var blink := 0.75 + 0.25 * sin(_t * 26.0) if k > 0.7 else 1.0
	_fill(1.0, Color(color, 0.16))
	_fill(k, Color(color, 0.42 * blink))
	_outline(Color(color.lightened(0.3), 0.95 * blink))


func _fill(k: float, c: Color) -> void:
	match shape:
		"circle":
			draw_circle(Vector2.ZERO, radius * k, c)
		"ring":
			var r := lerpf(inner, radius, k)
			draw_arc(Vector2.ZERO, (inner + r) * 0.5, 0, TAU, 48, c, maxf(1.0, r - inner))
		"line":
			var n := dir.orthogonal() * width * 0.5
			draw_colored_polygon(PackedVector2Array([-n, dir * length * k - n, dir * length * k + n, n]), c)
		"cone":
			draw_colored_polygon(_cone_points(radius * k), c)


func _outline(c: Color) -> void:
	match shape:
		"circle":
			draw_arc(Vector2.ZERO, radius, 0, TAU, 48, c, 1.5)
		"ring":
			draw_arc(Vector2.ZERO, radius, 0, TAU, 48, c, 1.5)
			draw_arc(Vector2.ZERO, inner, 0, TAU, 48, c, 1.0)
		"line":
			var n := dir.orthogonal() * width * 0.5
			draw_polyline(PackedVector2Array([-n, dir * length - n, dir * length + n, n, -n]), c, 1.5)
		"cone":
			var pts := _cone_points(radius)
			pts.append(Vector2.ZERO)
			draw_polyline(pts, c, 1.5)
