class_name Minimap
extends Control
## 던전 지도. 오른쪽 위 104x104 미니맵은 늘 보이고, Tab을 누르면 화면 가운데에 반투명 전체 지도가 겹쳐진다.
## 지도 그림(16px = 1픽셀)과 안개는 DungeonRun이 들고 있고, 여기서는 그리기만 한다.

const BOX := Rect2(530, 6, 104, 104)
const ZOOM := 2.0             # 미니맵: 지도 1픽셀 = 화면 2픽셀

var dungeon: Node
var overlay := false
var _t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	if dungeon == null or dungeon._map_tex == null:
		return
	var tex: ImageTexture = dungeon._map_tex
	var size := Vector2(tex.get_size())
	var me: Vector2 = dungeon.map_px(dungeon.player.global_position)
	# ---- 구석 미니맵: 플레이어를 가운데 두고 주변만
	draw_rect(BOX.grow(2), Color(0.58, 0.38, 0.1, 0.9))      # 금테
	draw_rect(BOX, Color(0.3, 0.24, 0.2, 0.62))              # 따뜻한 양피지빛 바탕(밝은 칸이 또렷하게)
	var view := Rect2(me - BOX.size / ZOOM * 0.5, BOX.size / ZOOM)
	var src := view.intersection(Rect2(Vector2.ZERO, size))
	if src.size.x > 0.0 and src.size.y > 0.0:
		draw_texture_rect_region(tex, Rect2(BOX.position + (src.position - view.position) * ZOOM, src.size * ZOOM), src)
	_icons(func(world: Vector2) -> Vector2: return BOX.position + (dungeon.map_px(world) - view.position) * ZOOM, BOX.grow(-3))
	draw_rect(BOX.grow(1), Color(0.85, 0.72, 0.4), false, 1.0)
	draw_rect(BOX.grow(2), Color(0.25, 0.2, 0.12), false, 1.0)
	# ---- Tab: 전체 지도
	if overlay:
		var k := minf(580.0 / size.x, 300.0 / size.y)
		var dst := Rect2((Vector2(640, 360) - size * k) * 0.5 + Vector2(0, 6), size * k)
		draw_rect(dst.grow(6), Color(0.02, 0.02, 0.05, 0.28))
		draw_texture_rect(tex, dst, false, Color(1, 1, 1, 0.62))
		_icons(func(world: Vector2) -> Vector2: return dst.position + dungeon.map_px(world) * k, dst.grow(4))


## 지도 아이콘: 안 쓴 제단(금빛 별) · 귀환 포탈(파란 소용돌이) · 보스 방 입구(붉은 해골) · 플레이어(하늘색 점)
func _icons(at: Callable, clip: Rect2) -> void:
	for sh in dungeon._shrines:
		if not sh["used"] and dungeon.map_seen(sh["pos"]):
			var p: Vector2 = at.call(sh["pos"])
			if clip.has_point(p):
				_star(p, 5.0, Color(1.0, 0.85, 0.3))
	if not dungeon._boss_room.is_empty():
		var door: Vector2 = (Vector2(dungeon._boss_room["doors"][0]) + Vector2(0.5, 0.5)) * dungeon.CELL
		if dungeon.map_seen(door):
			var p2: Vector2 = at.call(door)
			if clip.has_point(p2):
				_skull(p2)
	for sp in dungeon._spots:
		if not is_instance_valid(sp) or (sp.used and sp.kind != "sign") or not dungeon.map_seen(sp.position):
			continue
		var q: Vector2 = at.call(sp.position)
		if not clip.has_point(q):
			continue
		match sp.kind:
			"fshrine":      # 필드 신단: 버프 색 마름모
				draw_colored_polygon(PackedVector2Array([q + Vector2(0, -5), q + Vector2(4, 0), q + Vector2(0, 5), q + Vector2(-4, 0)]), Color(0.05, 0.05, 0.08))
				draw_colored_polygon(PackedVector2Array([q + Vector2(0, -4), q + Vector2(3, 0), q + Vector2(0, 4), q + Vector2(-3, 0)]), sp.color)
			"fountain":
				draw_circle(q, 4.0, Color(0.05, 0.1, 0.2))
				draw_circle(q, 3.0, Color(0.35, 0.75, 1.0))
			"treasure":
				draw_rect(Rect2(q - Vector2(4, 3), Vector2(8, 6)), Color(0.2, 0.12, 0.0))
				draw_rect(Rect2(q - Vector2(3, 2), Vector2(6, 4)), Color(1.0, 0.82, 0.25))
			"blood":
				draw_rect(Rect2(q - Vector2(3, 5), Vector2(6, 10)), Color(0.2, 0.0, 0.0))
				draw_rect(Rect2(q - Vector2(2, 4), Vector2(4, 8)), Color(0.85, 0.12, 0.15))
			"stairs":       # 다음 층 계단: 흰 계단 모양
				draw_rect(Rect2(q - Vector2(5, 5), Vector2(10, 10)), Color(0.05, 0.05, 0.08))
				for i in 3:
					draw_rect(Rect2(q + Vector2(-4 + i * 3, 1 - i * 3), Vector2(8 - i * 3, 3)), Color(0.95, 0.95, 0.9))
			"exit":
				draw_circle(q, 5.0, Color(0.3, 0.2, 0.0))
				draw_arc(q, 4.0, -_t * 4.0, -_t * 4.0 + 4.6, 10, Color(1.0, 0.85, 0.3), 1.5)
			"sign":         # 비룡 둥지: 뿔 달린 머리
				draw_colored_polygon(PackedVector2Array([q + Vector2(-6, -6), q + Vector2(-2, -1), q + Vector2(2, -1), q + Vector2(6, -6), q + Vector2(4, 4), q + Vector2(-4, 4)]), Color(0.1, 0.02, 0.02))
				draw_colored_polygon(PackedVector2Array([q + Vector2(-4, -4), q + Vector2(-1, 0), q + Vector2(1, 0), q + Vector2(4, -4), q + Vector2(3, 3), q + Vector2(-3, 3)]), sp.color)
	for dr in get_tree().get_nodes_in_group("drops"):      # 전설 이상 전리품: 별
		if dr is FieldDrop and dr.shiny() and dr.landed():
			var q2: Vector2 = at.call(dr.global_position)
			if clip.has_point(q2):
				_star(q2, 6.0 + sin(_t * 6.0), dr._pillar_color())
	var portal: Vector2 = dungeon.portal_pos()
	if portal != Vector2.INF:
		var p3: Vector2 = at.call(portal)
		if clip.has_point(p3):
			draw_circle(p3, 4.5, Color(0.1, 0.25, 0.6))
			draw_arc(p3, 4.0, _t * 4.0, _t * 4.0 + 4.6, 10, Color(0.45, 0.8, 1.0), 1.5)
			draw_circle(p3, 1.2, Color(0.85, 0.95, 1.0))
	var me: Vector2 = at.call(dungeon.player.global_position)
	draw_circle(me, 3.2, Color(0.05, 0.1, 0.2))
	draw_circle(me, 2.2, Color(0.55, 0.9, 1.0))


func _star(p: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(p + Vector2.from_angle(-PI * 0.5 + i * TAU / 10.0) * (r if i % 2 == 0 else r * 0.42))
	draw_colored_polygon(pts, Color(0.2, 0.12, 0.0))
	var inner := PackedVector2Array()
	for i in 10:
		inner.append(p + Vector2.from_angle(-PI * 0.5 + i * TAU / 10.0) * ((r - 1.0) if i % 2 == 0 else (r - 1.0) * 0.42))
	draw_colored_polygon(inner, color)


func _skull(p: Vector2) -> void:
	draw_rect(Rect2(p + Vector2(-4, -5), Vector2(8, 7)), Color(0.25, 0.02, 0.02))
	draw_rect(Rect2(p + Vector2(-3, -4), Vector2(6, 5)), Color(1.0, 0.25, 0.2))
	draw_rect(Rect2(p + Vector2(-2, 1), Vector2(4, 2)), Color(1.0, 0.25, 0.2))
	draw_rect(Rect2(p + Vector2(-2, -3), Vector2(1, 2)), Color(0.15, 0.0, 0.0))
	draw_rect(Rect2(p + Vector2(1, -3), Vector2(1, 2)), Color(0.15, 0.0, 0.0))
