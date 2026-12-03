class_name SwordWave
extends Node2D
## 대검 우클릭의 초승달 검기. 조준 방향으로 날아가며 닿는 적을 모두 벤다(관통). 사거리를 다 가거나 엄폐물에 닿으면 사라진다.

var dir := Vector2.RIGHT
var speed := 330.0
var max_range := 230.0
var half_width := 30.0        # 진행 방향에 수직인 반폭(px)
var color := Color.WHITE
var on_hit: Callable
var seen: Dictionary = {}     # 이미 벤 적(내려찍기에 맞은 적은 미리 넣어 두 번 맞지 않게 한다)

var _travelled := 0.0
var _t := 0.0


func _ready() -> void:
	z_index = 12
	rotation = dir.angle()
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m


func _physics_process(delta: float) -> void:
	_t += delta
	var step := speed * delta
	global_position += dir * step
	_travelled += step
	queue_redraw()
	var side := dir.orthogonal()
	for e in get_tree().get_nodes_in_group("enemies"):
		if seen.has(e.get_instance_id()):
			continue
		var to: Vector2 = e.center() - global_position
		if absf(to.dot(dir)) <= 10.0 + e.hit_radius and absf(to.dot(side)) <= half_width + e.hit_radius:
			seen[e.get_instance_id()] = true
			if on_hit.is_valid():
				on_hit.call(e)
	for b in get_tree().get_nodes_in_group("breakables"):
		var tb: Vector2 = b.center() - global_position
		if absf(tb.dot(dir)) <= 10.0 + b.radius and absf(tb.dot(side)) <= half_width + b.radius:
			b.smash()
	var dg := get_tree().get_first_node_in_group("dungeon")
	if _travelled >= max_range or (dg != null and dg.shot_blocked(global_position)):
		queue_free()


func _draw() -> void:
	# 진행 방향(+x)으로 볼록한 초승달. 끝으로 갈수록 가늘어지고, 사거리 끝에서 옅어진다
	var fade := clampf((max_range - _travelled) / 60.0, 0.0, 1.0) * minf(1.0, _t * 12.0)
	var half := deg_to_rad(62.0)
	var r_out := half_width / sin(half)
	var n := 16
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in n + 1:
		var k := float(i) / n
		var a := lerpf(-half, half, k)
		var thick := sin(k * PI)                       # 가운데가 두껍다
		var p := Vector2(cos(a), sin(a)) * r_out - Vector2(r_out, 0)
		outer.append(p)
		inner.append(p - Vector2(3.0 + 13.0 * thick, 0))
	var pts := PackedVector2Array(outer)
	for i in n + 1:
		pts.append(inner[n - i])
	draw_colored_polygon(pts, Color(color, 0.7 * fade))
	draw_polyline(outer, Color(1, 1, 1, fade), 2.0)
	# 뒤로 끌리는 잔광
	for j in 3:
		var back := Vector2(-(8.0 + j * 9.0), 0)
		var trail := PackedVector2Array()
		for q in outer:
			trail.append(Vector2(q.x, q.y * (1.0 - 0.12 * (j + 1))) + back)
		draw_polyline(trail, Color(color, (0.32 - j * 0.09) * fade), 2.0)
