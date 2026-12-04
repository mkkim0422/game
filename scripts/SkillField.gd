class_name SkillField
extends Node2D
## 우클릭 각성기가 바닥에 남기는 잔류 장판.
##   lava  — 하보크 쇼크의 용암 균열(붉게 일렁이는 바닥 균열)
##   shock — 아케인 메테오의 감전 분화구(그을린 바닥 + 파지직 번개 아크)
## tick초마다 반경 안의 적에게 시전자 공격력 × mult 피해. 지속 피해는 타격 시 벼락·유성, 스킬 처치 연쇄 폭발을 일으키지 않는다.
## 지금 층의 Fx 밑에 붙으므로 층을 옮기면(장면이 바뀌면) 같이 사라진다. 시전자가 사라졌으면 스스로 사라진다.

var caster: Node2D
var kind := "lava"
var radius := 150.0
var duration := 2.5
var tick := 0.5
var mult := 0.25
var stagger := 0.0
var ticks := 0                 # 지금까지 터진 횟수(자가 검사용)
var _t := 0.0
var _tick_t := 0.0
var _cracks: Array = []        # [[점들], 굵기]
var _arcs: Array = []          # 번개 아크 [점들, 남은 시간]
var _arc_t := 0.0


const MAX_PER_KIND := 2      # 같은 시전자·같은 종류 장판은 동시에 2개까지(연사해도 프레임이 버티게). 넘치면 가장 오래된 것부터 지운다


static func make(parent: Node, who: Node2D, at: Vector2, field_kind: String, r: float, dur: float, every: float, dmg: float, stun := 0.0) -> SkillField:
	var mine: Array = parent.get_tree().get_nodes_in_group("skill_fields").filter(func(o) -> bool:
		return is_instance_valid(o) and o.caster == who and o.kind == field_kind)
	while mine.size() >= MAX_PER_KIND:
		var old: Node = mine.pop_front()
		old.remove_from_group("skill_fields")
		old.queue_free()
	var f := SkillField.new()
	f.caster = who
	f.kind = field_kind
	f.radius = r
	f.duration = dur
	f.tick = every
	f.mult = dmg
	f.stagger = stun
	f.position = at
	parent.add_child(f)
	return f


func _ready() -> void:
	add_to_group("skill_fields")
	z_index = -1
	_tick_t = tick
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	# 균열: 가운데에서 바깥으로 뻗는 꺾인 선(한 번만 만든다)
	var n := 9 if kind == "lava" else 7
	for i in n:
		var a := TAU * i / n + randf_range(-0.25, 0.25)
		var pts := PackedVector2Array([Vector2.ZERO])
		var p := Vector2.ZERO
		var segs := randi_range(3, 5)
		for k in segs:
			a += randf_range(-0.45, 0.45)
			p += Vector2(cos(a), sin(a) * 0.55) * radius * randf_range(0.7, 1.0) / segs
			pts.append(p)
		_cracks.append([pts, randf_range(2.0, 3.5)])


func alive_time() -> float:
	return _t


func _process(delta: float) -> void:
	_t += delta
	if _t >= duration + 0.35:
		queue_free()
		return
	if _t <= duration + 0.05 and ticks < int(round(duration / tick)):
		_tick_t -= delta
		if _tick_t <= 0.0:
			_tick_t += tick
			_pulse()
	if kind == "shock":
		_arc_t -= delta
		if _arc_t <= 0.0 and _t < duration:
			_arc_t = randf_range(0.06, 0.14)
			var a := randf() * TAU
			var from := Vector2(cos(a), sin(a) * 0.55) * radius * randf_range(0.1, 0.5)
			var to := Vector2(cos(a + randf_range(-1, 1)), sin(a + randf_range(-1, 1)) * 0.55) * radius * randf_range(0.5, 0.95)
			var pts := PackedVector2Array([from])
			for k in 4:
				pts.append(from.lerp(to, (k + 1) / 5.0) + Vector2(randf_range(-6, 6), randf_range(-8, 2)))
			pts.append(to)
			_arcs.append([pts, 0.12])
		for a2 in _arcs.duplicate():
			a2[1] -= delta
			if a2[1] <= 0.0:
				_arcs.erase(a2)
	queue_redraw()


## 반경 안의 적에게 지속 피해 한 번
func _pulse() -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_inside_tree() or caster.get("dead") == true:
		queue_free()
		return
	ticks += 1
	var hit := 0
	for e in caster._in_circle(global_position + Vector2(0, -13), radius):
		if not is_instance_valid(e):
			continue
		caster._deal(e, mult, "skill", {"shake": 0.0, "no_proc": true, "field": true})
		hit += 1
		if stagger > 0.0 and is_instance_valid(e) and not e.is_boss and e.has_method("stagger"):
			e.stagger(stagger, Vector2.ZERO)
	if kind == "shock":
		for i in mini(hit, 3):
			_arcs.append([PackedVector2Array([Vector2.ZERO, Vector2(randf_range(-30, 30), randf_range(-18, 6)), Vector2(randf_range(-radius, radius) * 0.7, randf_range(-radius, radius) * 0.4)]), 0.1])
	Game.test("skill_field_tick", "%s %d번째 · %d명" % [kind, ticks, hit])


func _draw() -> void:
	var fade := clampf(1.0 - (_t - duration) / 0.35, 0.0, 1.0) if _t > duration else minf(1.0, _t / 0.12)
	var flick := 0.8 + 0.2 * sin(_t * 17.0) * sin(_t * 7.3)
	if kind == "lava":
		var hot := Color(1.0, 0.35, 0.12)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.55))
		draw_circle(Vector2.ZERO, radius, Color(0.5, 0.08, 0.02, 0.10 * fade * flick))
		draw_arc(Vector2.ZERO, radius, 0, TAU, 48, Color(1.0, 0.3, 0.1, 0.35 * fade), 2.0)
		draw_set_transform(Vector2.ZERO)
		for c in _cracks:
			draw_polyline(c[0], Color(hot, 0.55 * fade * flick), float(c[1]) + 2.0)
			draw_polyline(c[0], Color(1.0, 0.85, 0.4, 0.8 * fade * flick), float(c[1]) * 0.5)
		for i in 6:      # 떠오르는 불티
			var k := fmod(_t * 0.9 + i * 0.17, 1.0)
			var px := sin(i * 2.7 + _t * 0.5) * radius * 0.6
			draw_rect(Rect2(px, -k * 26.0 + cos(i * 1.3) * radius * 0.25, 2, 2), Color(1.0, 0.7, 0.3, (1.0 - k) * fade))
	else:
		var zap := Color(0.6, 0.85, 1.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.55))
		draw_circle(Vector2.ZERO, radius, Color(0.15, 0.2, 0.45, 0.12 * fade))
		draw_arc(Vector2.ZERO, radius, 0, TAU, 48, Color(zap, 0.4 * fade * flick), 2.0)
		draw_arc(Vector2.ZERO, radius * 0.55, _t * 2.0, _t * 2.0 + PI * 1.3, 24, Color(zap, 0.3 * fade), 1.5)
		draw_set_transform(Vector2.ZERO)
		for c in _cracks:
			draw_polyline(c[0], Color(0.35, 0.5, 1.0, 0.35 * fade), float(c[1]))
		for a in _arcs:
			draw_polyline(a[0], Color(zap, 0.9 * fade), 2.0)
			draw_polyline(a[0], Color(1, 1, 1, 0.9 * fade), 1.0)
