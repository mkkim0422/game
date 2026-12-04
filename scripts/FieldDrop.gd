class_name FieldDrop
extends Node2D
## 던전 바닥에 떨어지는 전리품 한 개. 포물선으로 튕겨 나와 바닥에 떨어지고,
## 0.35초 뒤부터 플레이어가 72px 안에 들어오면 가속하며 빨려 들어간다. pull_all()이면 거리와 상관없이 날아간다.
##   kind: heal(생명 구슬) | shield(에테르 조각) | gold | material | rune | key | chest(장비 상자) | potion(물약: 주우면 바로 마신다)
##   사냥터: gem(경험치 보석 — 자동 자석 없이 줍는 거리 안에서만) | magnet(초강력 자석) | bomb(대폭발 폭탄) | meat(통구이 고기) | supply(황금 보급 상자)
##   grade: rare | legendary | mythic 이면 바닥에서 등급 색 픽셀 빛기둥이 오른다

const SCENE := "res://scenes/FieldDrop.tscn"
const MAGNET_DELAY := 0.35
const MAGNET_RANGE := 72.0
const GRAVITY := 900.0
const CHEST := preload("res://assets/tiles/biome_prop_r1_c2.png")
## 아레나 자석: 0 이상이면 떨어지고 이 시간(초)이 지난 모든 전리품(장비 포함)이 거리와 상관없이 쾌속으로 날아온다. ArenaRun이 켜고 끈다
static var auto_magnet := -1.0
## 사냥터 경험치 보석을 줍는 거리(자석 코어 패시브로 늘어난다). 0 이하면 MAGNET_RANGE
static var gem_range := 0.0

var kind := "gold"
var id := ""
var amount := 1
var grade := ""
var label := ""               # 주웠을 때 머리 위에 띄울 글
var item: Dictionary = {}     # kind == "gear" 이면 장비 한 점
var target: Node2D = null
var bounds := Rect2()         # 이 방 밖으로는 튕겨 나가지 않는다
var on_collect: Callable

var _vel := Vector2.ZERO
var _z := 0.0                 # 바닥에서 뜬 높이
var _vz := 0.0
var _landed := -1.0           # 바닥에 닿은 뒤 흐른 시간(-1이면 아직 공중)
var _pull := false
var _all := false
var _speed := 60.0
var _t := 0.0
var _tex: Texture2D
var _done := false
var _bounced := false
var _age := 0.0               # 떨어진 뒤 흐른 시간(아레나 자석)
var _fast := false


static func spawn(parent: Node, pos: Vector2, p: Dictionary) -> FieldDrop:
	var d: FieldDrop = load(SCENE).instantiate()
	d.kind = p.get("kind", "gold")
	d.id = p.get("id", "")
	d.amount = int(p.get("amount", 1))
	d.grade = p.get("grade", "")
	d.label = p.get("label", "")
	d.item = p.get("item", {})
	d.target = p.get("target", null)
	d.bounds = p.get("bounds", Rect2())
	d.on_collect = p.get("on_collect", Callable())
	d.position = pos
	# 사방으로 튀어 오른다
	var a := randf() * TAU
	d._vel = Vector2(cos(a), sin(a) * 0.7) * randf_range(40.0, 120.0) * float(p.get("burst", 1.0))
	d._vz = randf_range(150.0, 230.0)
	d._t = randf() * 3.0
	parent.add_child(d)
	return d


func _ready() -> void:
	add_to_group("drops")
	match kind:
		"material":
			_tex = Game.material_icon(id)
		"rune":
			_tex = Game.material_icon("rune")
		"chest":
			_tex = CHEST
		"gear":
			_tex = Game.item_icon(item)
		"cosmetic":
			_tex = Wardrobe.hat_texture(id)


## 장비는 직접 밟아야 줍는다(멀리서 빨려 오지 않는다)
func heavy() -> bool:
	return kind == "gear"


## 전설 이상(고유 포함): 빛기둥이 더 높고 미니맵에 별로 찍힌다
func shiny() -> bool:
	return (kind == "gear" or kind == "cosmetic") and (grade == "legendary" or grade == "mythic")


func landed() -> bool:
	return _landed >= 0.0 and not _pull and not _done


## 펫이 물어다 준다: 장비도 주인에게 날아온다
func pet_pull() -> void:
	if landed():
		_pull = true


func pull_all() -> void:
	if not heavy():
		_all = true


func _process(delta: float) -> void:
	_t += delta
	_age += delta
	queue_redraw()
	if _done:
		return
	if _landed < 0.0:
		position += _vel * delta
		if bounds.has_area():
			var inner := bounds.grow(-12.0)
			if position.x < inner.position.x or position.x > inner.end.x:
				_vel.x = -_vel.x
			if position.y < inner.position.y or position.y > inner.end.y:
				_vel.y = -_vel.y
			position = position.clamp(inner.position, inner.end)
		_z += _vz * delta
		_vz -= GRAVITY * delta
		if _z <= 0.0:
			_z = 0.0
			if not _bounced:      # 한 번 통 튄다
				_bounced = true
				_vz = -_vz * 0.4
				_vel *= 0.5
			else:
				_landed = 0.0
		return
	_landed += delta
	if target == null or not is_instance_valid(target) or target.get("dead") == true:
		return
	var to := target.global_position - global_position
	var reach := 22.0 if heavy() else MAGNET_RANGE * (1.0 + Game.pet_bonus("magnet"))
	if kind == "gem" and gem_range > 0.0:
		reach = gem_range * (2.5 if _age > 1.5 else 1.0)      # 1.5초 지난 보석은 조금 더 멀리서도 끌려온다(맵 전체는 초강력 자석)
	if _landed >= MAGNET_DELAY and (_all or to.length() <= reach):
		_pull = true
	if auto_magnet >= 0.0 and _age >= auto_magnet and kind != "gem":
		_pull = true
		_fast = true
	if _pull:
		_speed = minf(_speed + (2600.0 if _fast else 1100.0) * delta, 1200.0 if _fast else 640.0)
		global_position += to.normalized() * minf(_speed * delta, to.length())
		_z = lerpf(_z, 10.0, minf(1.0, delta * 8.0))       # 빨려 갈 때는 살짝 떠서 손으로 들어온다
		if to.length() < 9.0:
			_done = true
			if on_collect.is_valid():
				on_collect.call(self)
			queue_free()


func _pillar_color() -> Color:
	if String(item.get("unique", "")) != "":
		return Color(Game.combat["gear"]["unique_color"])
	return Game.GRADE_COLOR.get(grade, Color.WHITE)


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, 5.0 * clampf(1.0 - _z / 60.0, 0.4, 1.0), Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO)
	if _landed >= 0.0 and not _pull and (grade == "rare" or grade == "legendary" or grade == "mythic"):
		# 등급 색 픽셀 빛기둥: 위로 갈수록 가늘고 옅은 네모 띠를 쌓는다
		var c := _pillar_color()
		var rise := minf(1.0, _landed / 0.25)
		var rows := 16 if shiny() else 9
		for i in rows:
			var k := float(i) / rows
			var w := lerpf(9.0, 3.0, k) + (1.0 if int(_t * 10.0 + i) % 3 == 0 else 0.0)
			var a := (0.6 - 0.5 * k) * rise * (0.8 + 0.2 * sin(_t * 6.0 + i))
			draw_rect(Rect2(-w * 0.5, -14.0 - i * 7.0 * rise, w, 7.0), Color(c, a))
			draw_rect(Rect2(-1.0, -14.0 - i * 7.0 * rise, 2.0, 7.0), Color(1, 1, 1, a * 0.8))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
		draw_arc(Vector2.ZERO, 8.0 + sin(_t * 5.0), 0, TAU, 16, Color(c, 0.9), 1.5)
		draw_set_transform(Vector2.ZERO)
	var bob := sin(_t * 5.0) * 1.2 if _landed >= 0.0 and not _pull else 0.0
	var at := Vector2(0, -_z - 6.0 + bob)
	match kind:
		"gem":      # 경험치 보석: 초록(작은 것)·파랑(큰 것) 마름모
			var gc := Color(0.35, 0.9, 0.5) if amount < 5 else Color(0.35, 0.65, 1.0)
			var gs := 3.5 if amount < 5 else 5.0
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -gs - 1), at + Vector2(gs, 0), at + Vector2(0, gs + 1), at + Vector2(-gs, 0)]), gc.darkened(0.5))
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -gs), at + Vector2(gs - 1, 0), at + Vector2(0, gs), at + Vector2(-gs + 1, 0)]), gc)
			draw_rect(Rect2(at + Vector2(-1, -gs + 1), Vector2(2, 2)), Color(1, 1, 1, 0.9))
		"magnet":      # 말굽 자석: 빨강 몸 + 은색 끝
			draw_arc(at + Vector2(0, -1), 5.0, PI, TAU, 10, Color(0.15, 0.1, 0.12), 5.0)
			draw_arc(at + Vector2(0, -1), 5.0, PI, TAU, 10, Color(0.9, 0.2, 0.2), 3.0)
			draw_rect(Rect2(at + Vector2(-7, -1), Vector2(4, 5)), Color(0.85, 0.85, 0.9))
			draw_rect(Rect2(at + Vector2(3, -1), Vector2(4, 5)), Color(0.85, 0.85, 0.9))
			draw_arc(at, 10.0 + sin(_t * 6.0), 0, TAU, 16, Color(1.0, 0.4, 0.4, 0.5), 1.0)
		"bomb":      # 검은 폭탄 + 타는 심지
			draw_circle(at, 6.0, Color(0.08, 0.08, 0.1))
			draw_circle(at, 5.0, Color(0.22, 0.22, 0.28))
			draw_rect(Rect2(at + Vector2(-2, -3), Vector2(2, 2)), Color(0.7, 0.7, 0.8))
			draw_line(at + Vector2(3, -5), at + Vector2(6, -9), Color(0.6, 0.45, 0.3), 1.5)
			draw_circle(at + Vector2(6, -9), 1.8 + absf(sin(_t * 12.0)), Color(1.0, 0.65, 0.15))
		"meat":      # 통구이 고기: 갈색 살 + 흰 뼈
			draw_line(at + Vector2(-8, 3), at + Vector2(-3, 0), Color(0.95, 0.92, 0.85), 3.0)
			draw_circle(at + Vector2(-8, 3), 2.0, Color(0.95, 0.92, 0.85))
			draw_circle(at + Vector2(2, -2), 6.0, Color(0.35, 0.15, 0.08))
			draw_circle(at + Vector2(2, -2), 5.0, Color(0.78, 0.38, 0.18))
			draw_circle(at + Vector2(0, -4), 1.8, Color(1.0, 0.7, 0.45))
		"supply":      # 황금 보급 상자: 금빛 궤짝 + 빛
			draw_circle(at, 13.0 + sin(_t * 5.0) * 2.0, Color(1.0, 0.85, 0.3, 0.25))
			draw_rect(Rect2(at + Vector2(-9, -6), Vector2(18, 13)), Color(0.35, 0.2, 0.05))
			draw_rect(Rect2(at + Vector2(-8, -5), Vector2(16, 11)), Color(1.0, 0.8, 0.25))
			draw_rect(Rect2(at + Vector2(-8, -2), Vector2(16, 2)), Color(0.7, 0.45, 0.1))
			draw_rect(Rect2(at + Vector2(-2, -3), Vector2(4, 5)), Color(1.0, 0.95, 0.7))
		"heal":
			draw_circle(at, 5.0, Color(0.55, 0.05, 0.08))
			draw_circle(at, 4.0, Color(0.95, 0.2, 0.22))
			draw_rect(Rect2(at + Vector2(-2, -3), Vector2(2, 2)), Color(1, 0.8, 0.8))
			draw_arc(at, 6.5 + sin(_t * 6.0), 0, TAU, 14, Color(1.0, 0.35, 0.35, 0.45), 1.0)
		"shield":
			var pts := PackedVector2Array([at + Vector2(0, -6), at + Vector2(4, 0), at + Vector2(0, 6), at + Vector2(-4, 0)])
			draw_colored_polygon(pts, Color(0.2, 0.55, 1.0))
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -4), at + Vector2(2, 0), at + Vector2(0, 2), at + Vector2(-2, 0)]), Color(0.7, 0.92, 1.0))
			draw_arc(at, 7.0 + sin(_t * 6.0), 0, TAU, 14, Color(0.4, 0.75, 1.0, 0.45), 1.0)
		"gold":
			var squash := absf(cos(_t * 7.0)) * 0.7 + 0.3      # 빙글 도는 동전
			draw_rect(Rect2(at + Vector2(-4.0 * squash, -4), Vector2(8.0 * squash, 8)), Color(0.6, 0.38, 0.05))
			draw_rect(Rect2(at + Vector2(-3.0 * squash, -3), Vector2(6.0 * squash, 6)), Color(1.0, 0.82, 0.25))
			draw_rect(Rect2(at + Vector2(-1.0 * squash, -2), Vector2(2.0 * squash, 2)), Color(1, 1, 0.8))
		"scroll":
			var sc := Color(0.6, 0.85, 1.0) if id == "scroll_blessed" else (Color(0.75, 0.3, 0.9) if id == "scroll_cursed" else Color(0.95, 0.9, 0.75))
			draw_rect(Rect2(at + Vector2(-5, -6), Vector2(10, 12)), Color(0.2, 0.14, 0.08))
			draw_rect(Rect2(at + Vector2(-4, -5), Vector2(8, 10)), Color(0.93, 0.87, 0.7))
			draw_rect(Rect2(at + Vector2(-2, -3), Vector2(4, 2)), sc)
			draw_rect(Rect2(at + Vector2(-2, 1), Vector2(4, 2)), sc)
		"potion":
			# 초록 물약 병: 둥근 몸통 + 목 + 코르크
			var pc := Color(String(Game.combat["gear"]["potions"].get(id, {}).get("color", "#55e07a")))
			draw_rect(Rect2(at + Vector2(-5, -2), Vector2(10, 9)), Color(0.05, 0.12, 0.07))
			draw_rect(Rect2(at + Vector2(-4, -1), Vector2(8, 7)), pc)
			draw_rect(Rect2(at + Vector2(-4, -1), Vector2(8, 2)), pc.lightened(0.55))
			draw_rect(Rect2(at + Vector2(-2, -6), Vector2(4, 5)), Color(0.8, 0.9, 0.85))
			draw_rect(Rect2(at + Vector2(-2, -8), Vector2(4, 2)), Color(0.55, 0.36, 0.18))
			draw_rect(Rect2(at + Vector2(-3, 1), Vector2(1, 3)), Color(1, 1, 1, 0.75))
			draw_arc(at + Vector2(0, 1), 8.0 + sin(_t * 6.0), 0, TAU, 14, Color(pc, 0.45), 1.0)
		"cosmetic":
			if _tex != null:
				draw_texture_rect(_tex, Rect2(at - Vector2(10, 10), Vector2(20, 16)), false)
			else:      # 염색약 병
				var dc := Wardrobe.dye_color(id)
				draw_rect(Rect2(at + Vector2(-4, -3), Vector2(8, 9)), Color(0.07, 0.06, 0.08))
				draw_rect(Rect2(at + Vector2(-3, -2), Vector2(6, 7)), dc)
				draw_rect(Rect2(at + Vector2(-2, -7), Vector2(4, 4)), Color(0.8, 0.8, 0.85))
				draw_rect(Rect2(at + Vector2(-2, -1), Vector2(1, 3)), Color(1, 1, 1, 0.7))
		"key":
			draw_circle(at + Vector2(-3, 0), 3.5, Color(0.2, 0.75, 0.9))
			draw_circle(at + Vector2(-3, 0), 1.5, Color(0.05, 0.1, 0.15))
			draw_rect(Rect2(at + Vector2(0, -1), Vector2(7, 2)), Color(0.2, 0.75, 0.9))
			draw_rect(Rect2(at + Vector2(4, 1), Vector2(2, 3)), Color(0.2, 0.75, 0.9))
		_:
			if _tex != null:
				var s := 16.0 if kind != "chest" else 20.0
				draw_texture_rect(_tex, Rect2(at - Vector2(s, s) * 0.5 - Vector2(0, 2), Vector2(s, s)), false)
