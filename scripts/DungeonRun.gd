extends Node2D
## 던전 한 판. Game.run(월드맵에서 고른 스테이지·위험도 계약)을 읽어
## 방을 만들고, 방에 들어가면 문을 잠그고 적을 내보내고, 다 잡으면 축복 석상을 세운다.
## 보스를 잡거나 보상 방의 상자를 열면 정산 후 마을로 돌아간다. 죽어도 마을로 돌아간다.

const CELL := DungeonGenerator.CELL
const BG := [Color(0.035, 0.05, 0.05), Color(0.06, 0.035, 0.03), Color(0.04, 0.025, 0.07)]
const STEP := DungeonGenerator.STEP
const STAIRS := preload("res://assets/tiles/biome_prop_r0_c0.png")
const CHEST := preload("res://assets/tiles/biome_prop_r1_c2.png")
const STATUE := preload("res://assets/tiles/biome_prop_r1_c10.png")
const BRIDGE := preload("res://assets/tiles/biome_prop_r0_c3.png")
const LAVA := preload("res://assets/tiles/biome_prop_r0_c4.png")
const NAV := 16               # 길찾기 격자 한 칸(px)
# 벽가 장식 소품. 보상 상자(r1_c2)·축복 석상(r1_c10)·계단(r0_c0)과 같은 그림은 헷갈리지 않게 쓰지 않는다
const PROPS_TALL := {1: ["r1_c1", "rubble", "rubble", "r1_c1", "rubble"], 2: ["r1_c6", "rubble", "r1_c1", "rubble", "r1_c6"], 3: ["r1_c7", "r1_c8", "r1_c9", "r1_c1", "r1_c8"]}
const PROPS_FLAT := {1: ["r1_c1", "rubble"], 2: ["r1_c6", "rubble"], 3: ["r1_c7", "rubble"]}
const RARITY_COLOR := {"common": Color(0.8, 0.82, 0.86), "rare": Color(0.4, 0.75, 1.0), "epic": Color(0.85, 0.5, 1.0)}
const RARITY_NAME := {"common": "일반", "rare": "희귀", "epic": "영웅"}

@onready var player: CharacterBody2D = $Player
@onready var enemies: Node2D = $Enemies
@onready var hazards: Node2D = $Hazards
@onready var tiles: Node2D = $Tiles
@onready var hud: CanvasLayer = $Hud

var st: Dictionary = {}
var act: Dictionary = {}
var layout: Dictionary = {}
var rooms: Array = []
var loot: Dictionary = {}
var state := "play"           # play | bless | result | dead
var _cur := 0                 # 지금 있는 방
var _fight: Dictionary = {}   # 전투 중인 방
var _bosses: Array = []
var _wall_cells: Dictionary = {}
var _cover: Array = []        # 투사체를 막는 엄폐물(기둥) 사각형
var _props: Dictionary = {}
var _lights: Array = []       # {"node": PointLight2D, "e": 기본 밝기, "speed", "phase"}
var _light_tex: GradientTexture2D
var _light_t := 0.0
var _tex: Dictionary = {}
var _used: Dictionary = {}
var _chest: Sprite2D
var _chest_open := false
var _gold_found := 0          # 주운 동전
var _end_lines: Array = []    # 주운 열쇠·룬·장비 상자 — 정산 화면에 적는다
var _last_kill := Vector2.INF
var _t := 0.0

# HUD
var _hp_fill: ColorRect
var _shield_fill: ColorRect
var _hp_l: Label
var _info_l: Label
var _bless_l: Label
var _slot_l: Array = []
var _boss_box: Control
var _boss_fill: ColorRect
var _boss_l: Label
var _banner: Label
var _overlay: Control
var _bless_ui: BlessingSelectUI
var _cards: Array = []
var _offer: Array = []
var _card_ready := 0.0

# 자동 테스트
var _auto_path: Array = []
var _auto_wait := 0.0


func _ready() -> void:
	if Game.run.is_empty():
		Game.run = {"stage": Game.stage("a1_s01"), "contracts": [], "blessings": {}, "stat": {}, "kills": 0, "picks_left": 2, "revive_used": false, "seed": randi()}
	st = Game.run["stage"]
	act = Game.stages["acts"][int(st["act"]) - 1]
	layout = DungeonGenerator.generate(st, int(Game.dev.get("seed", str(Game.run["seed"]))))
	RenderingServer.set_default_clear_color(BG[int(st["act"]) - 1])
	_tex = {"floor": load(act["tiles"]["floor"]), "wall": load(act["tiles"]["wall"])}
	if act["tiles"].has("wall_broken"):
		_tex["broken"] = load(act["tiles"]["wall_broken"])
	for key in _tex:
		_used[key] = Rect2(_tex[key].get_image().get_used_rect())      # 타일 그림은 96칸 안에 여백이 있어 그 안쪽만 쓴다
	# 발밑 기준 Y-정렬: 위쪽(뒤)에 선 것이 먼저 그려져 앞에 선 적·석상에 가려진다
	y_sort_enabled = true
	enemies.y_sort_enabled = true
	add_to_group("dungeon")
	_build_walls()
	for i in layout["rooms"].size():
		var r: Dictionary = layout["rooms"][i]
		var room := {"index": i, "kind": r["kind"], "cells": r["rect"], "doors": r["doors"], "state": "idle", "door_nodes": [], "statue": null,
			"rect": Rect2(Vector2(r["rect"].position) * CELL, Vector2(r["rect"].size) * CELL)}
		room["spot"] = room["rect"].get_center()      # 석상이 서는 자리(입체 방은 구조에 맞게 옮긴다)
		rooms.append(room)
		if r.has("geo"):
			_build_geo(room, r["geo"])
		if r["kind"] == "combat":
			_place_breakables(room)
		for h in r["hazards"]:
			add_hazard(h, room["rect"])
	rooms[0]["state"] = "cleared"
	player.global_position = rooms[0]["rect"].get_center()
	player.hp = Game.max_hp()
	player.died.connect(_on_player_died)
	tiles.draw.connect(_draw_tiles)
	tiles.queue_redraw()
	var last: Dictionary = rooms[-1]
	if last["kind"] == "reward":
		_chest = Sprite2D.new()
		_chest.texture = CHEST
		_chest.scale = Vector2(1.5, 1.5)
		_chest.position = last["rect"].get_center()
		_chest.z_index = -1
		add_child(_chest)
		_solid(_chest, 7.0)
	_build_hud()
	_build_atmosphere()
	if Game.dev.has("droptest"):
		_drop_test.call_deferred()
	if Game.dev.has("leaktest"):
		_leak_test()
	_say_banner("%s  %s" % [_stage_code(), st["name"]], Game.GOLD, 2.2)
	Game.test("dungeon_start", "%s 방 %d개 (계약 %s)" % [st["id"], rooms.size(), ",".join(Game.run["contracts"])])
	if Game.dev.has("bless"):       # --bless=b_split,b_dash_flame : 축복을 미리 들고 시작(테스트용)
		for id in Game.dev["bless"].split(","):
			Game.add_blessing(id)
	if Game.dev.has("room"):        # --room=3 : 그 방 앞에서 시작(테스트용)
		var n := clampi(int(Game.dev["room"]), 1, rooms.size() - 1)
		for i in n:
			rooms[i]["state"] = "cleared"
		player.global_position = (Vector2(rooms[n]["doors"][0]) + Vector2(0.5, 0.5)) * CELL
		_cur = n - 1


func _stage_code() -> String:
	return ("열쇠 던전 %d" % int(st["index"])) if st.has("mode") else ("%d-%d" % [st["act"], st["stage"]])


# ---------------------------------------------------------------- 지형
func _build_walls() -> void:
	var cells: Dictionary = layout["cells"]
	for c in cells:
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				var n: Vector2i = c + Vector2i(dx, dy)
				if not cells.has(n):
					_wall_cells[n] = true
	var shape := RectangleShape2D.new()
	shape.size = Vector2(CELL, CELL)
	for c in _wall_cells:
		var col := CollisionShape2D.new()
		col.shape = shape
		col.position = (Vector2(c) + Vector2(0.5, 0.5)) * CELL
		$Walls.add_child(col)


func _draw_tiles() -> void:
	var cells: Dictionary = layout["cells"]
	for c in cells:
		var p := Vector2(c) * CELL
		tiles.draw_texture_rect_region(_tex["floor"], Rect2(p, Vector2(CELL, CELL)), _used["floor"])
		if _wall_cells.has(c + Vector2i(0, -1)):     # 벽 바로 아래 바닥에는 그림자
			for i in 6:
				tiles.draw_rect(Rect2(p, Vector2(CELL, 34 - i * 5)), Color(0, 0, 0, 0.12))
		if _wall_cells.has(c + Vector2i(-1, 0)):
			for i in 3:
				tiles.draw_rect(Rect2(p, Vector2(16 - i * 5, CELL)), Color(0, 0, 0, 0.1))
	for c in _wall_cells:
		var key := "wall"
		if _tex.has("broken") and absi(c.x * 7 + c.y * 13) % 6 == 0:
			key = "broken"
		tiles.draw_rect(Rect2(Vector2(c) * CELL, Vector2(CELL, CELL)), BG[int(st["act"]) - 1].lightened(0.09))
		tiles.draw_texture_rect_region(_tex[key], Rect2(Vector2(c) * CELL, Vector2(CELL, CELL)), _used[key])
		if layout["cells"].has(c + Vector2i(0, 1)):      # 바닥과 맞닿은 벽 아랫변은 어둡게 눌러 높이감을 준다
			tiles.draw_rect(Rect2(Vector2(c) * CELL + Vector2(0, CELL - 6), Vector2(CELL, 6)), Color(0, 0, 0, 0.45))
	_draw_geo()
	_draw_props()


## 입체 방(DungeonGenerator._geo)을 실제로 세운다: 막힌 곳마다 콜라이더, 기둥 그림, 몬스터·자동 주행용 길찾기 격자.
func _build_geo(room: Dictionary, g: Dictionary) -> void:
	room["geo"] = g
	room["spot"] = g["spot"]
	for b in g["blocked"]:
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = b.size
		col.shape = shape
		col.position = b.get_center()
		$Walls.add_child(col)
	_cover.append_array(g["cover"])
	for i in g["pillars"].size():
		var pd: Dictionary = g["pillars"][i]
		var pl := Pillar.new()
		pl.type = pd["type"]
		pl.act = int(st["act"])
		pl.tex = _tex["wall"]
		pl.region = _used["wall"]
		pl.variant = i + room["index"]
		pl.position = pd["pos"]
		add_child(pl)
	# 길찾기 격자: 막힌 곳에서 14px 안쪽 칸은 못 가는 칸. 계단·다리(폭 48px)는 가운데 한 줄 이상이 남는다
	var rect: Rect2 = room["rect"]
	var nav := AStarGrid2D.new()
	nav.region = Rect2i(Vector2i.ZERO, Vector2i(rect.size / NAV))
	nav.cell_size = Vector2(NAV, NAV)
	nav.offset = rect.position + Vector2(NAV, NAV) * 0.5
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	for b in g["blocked"]:
		var gb: Rect2 = b.grow(14.0)
		for x in range(maxi(0, ceili((gb.position.x - nav.offset.x) / NAV)), mini(nav.region.size.x - 1, floori((gb.end.x - nav.offset.x) / NAV)) + 1):
			for y in range(maxi(0, ceili((gb.position.y - nav.offset.y) / NAV)), mini(nav.region.size.y - 1, floori((gb.end.y - nav.offset.y) / NAV)) + 1):
				nav.set_point_solid(Vector2i(x, y), true)
	room["nav"] = nav


## 소품(석상·상자)을 통과하지 못하게 발밑에 둥근 콜라이더를 단다. 소품이 사라지면 같이 없어진다
func _solid(node: Node2D, radius: float) -> void:
	var body := StaticBody2D.new()
	var col := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = radius
	col.shape = shape
	body.add_child(col)
	node.add_child(body)


## --leaktest : 입체 방마다 플레이어 몸으로 6px 격자를 밀어 보며 이어진 구역을 센다.
##   열림: 구역 대표 지점이 전부 서로 이어져야 하고, 닿지 못하는 외딴 땅이 없어야 한다.
##   막음: 계단·다리 통로를 임시로 막으면 대표 지점이 전부 끊겨야 한다(= 계단·다리 말고는 새는 곳이 없다).
func _leak_test() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var total := 0
	var bad := 0
	for room in rooms:
		if not room.has("geo"):
			continue
		var g: Dictionary = room["geo"]
		total += 1
		var open := _regions(room)
		var plugs: Array = []
		for gate in g["gates"]:
			var col := CollisionShape2D.new()
			var shape := RectangleShape2D.new()
			shape.size = gate.size
			col.shape = shape
			col.position = gate.get_center()
			$Walls.add_child(col)
			plugs.append(col)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var shut := _regions(room)
		for col in plugs:
			col.queue_free()
		await get_tree().physics_frame
		var joined := true
		var sealed := true
		for i in g["probes"].size():
			if open["of"][i] != open["of"][0] or open["of"][i] < 0:
				joined = false
			for j in i:
				if shut["of"][i] == shut["of"][j]:
					sealed = false
		var ok: bool = joined and sealed and open["islands"] == 0
		bad += 0 if ok else 1
		print("TEST leak 방 %d %s: 통로 %d곳 · 열림 %s · 막으면 %s · 외딴 땅 %d · 격자 %d칸 → %s" % [room["index"], g["kind"], g["gates"].size(),
			"이어짐" if joined else "끊김!", "전부 끊김" if sealed else "샘!", open["islands"], open["nodes"], "정상" if ok else "문제"])
	print("TEST leak 입체 방 %d개 검사 · 문제 %d" % [total, bad])


## 방 안을 6px 격자로 나눠 걸어서 이어진 덩어리마다 번호를 매긴다. of: 대표 지점별 덩어리 번호, islands: 가장 큰 덩어리 말고 40칸 넘는 덩어리 수
func _regions(room: Dictionary) -> Dictionary:
	var r: Rect2 = room["rect"].grow(-9.0)
	var step := 6.0
	var nx := int(r.size.x / step) + 1
	var ny := int(r.size.y / step) + 1
	var label := PackedInt32Array()
	label.resize(nx * ny)
	label.fill(-2)       # -2 아직 안 봄, -1 서 있을 수 없음
	var sizes: Array = []
	for start in nx * ny:
		if label[start] != -2:
			continue
		var sp := r.position + Vector2(start % nx, start / nx) * step
		if player.test_move(Transform2D(0.0, sp), Vector2.ZERO):
			label[start] = -1
			continue
		var id := sizes.size()
		var count := 0
		var queue: Array = [start]
		label[start] = id
		while not queue.is_empty():
			var cur: int = queue.pop_back()
			count += 1
			var cp := r.position + Vector2(cur % nx, cur / nx) * step
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var x: int = cur % nx + d.x
				var y: int = cur / nx + d.y
				if x < 0 or y < 0 or x >= nx or y >= ny or label[y * nx + x] != -2:
					continue
				if not player.test_move(Transform2D(0.0, cp), Vector2(d) * step):
					label[y * nx + x] = id
					queue.append(y * nx + x)
		sizes.append(count)
	var biggest := 0
	for c in sizes:
		biggest = maxi(biggest, c)
	var islands := 0
	var seen_big := false
	for c in sizes:
		if c == biggest and not seen_big:
			seen_big = true
		elif c > 40:
			islands += 1
	var of: Array = []
	for pr in room["geo"]["probes"]:
		var q: Vector2 = ((pr - r.position) / step).round()
		of.append(label[clampi(int(q.y), 0, ny - 1) * nx + clampi(int(q.x), 0, nx - 1)])
	return {"of": of, "islands": islands, "nodes": nx * ny}


## 그 지점이 절벽·구덩이·기둥에 걸리는가 (몬스터 이동용. 플레이어는 콜라이더로 막힌다)
func is_blocked(room_rect: Rect2, p: Vector2, pad := 6.0) -> bool:
	for room in rooms:
		if room.has("geo") and room["rect"] == room_rect:
			for b in room["geo"]["blocked"]:
				if b.grow(pad).has_point(p):
					return true
	return false


## 그 지점이 엄폐물(기둥)에 가려지는가 — 플레이어·적 투사체가 여기서 터진다. 기둥은 위로 솟아 있어 윗쪽으로 조금 넓게 본다
func shot_blocked(p: Vector2) -> bool:
	for c in _cover:
		if c.grow_individual(2, 14, 2, 2).has_point(p):
			return true
	return false


func _nav_cell(room: Dictionary, p: Vector2) -> Vector2i:
	var nav: AStarGrid2D = room["nav"]
	var c := Vector2i(((p - room["rect"].position) / NAV).floor())
	return c.clamp(Vector2i.ZERO, nav.region.size - Vector2i.ONE)


## 못 가는 칸이면 가장 가까운 갈 수 있는 칸
func _nav_open(nav: AStarGrid2D, c: Vector2i) -> Vector2i:
	if not nav.is_point_solid(c):
		return c
	for r in range(1, 7):
		var best := c
		var best_d := INF
		for x in range(c.x - r, c.x + r + 1):
			for y in range(c.y - r, c.y + r + 1):
				var q := Vector2i(x, y)
				if (absi(x - c.x) == r or absi(y - c.y) == r) and nav.is_in_boundsv(q) and not nav.is_point_solid(q):
					var d := Vector2(q - c).length()
					if d < best_d:
						best_d = d
						best = q
		if best_d < INF:
			return best
	return c


## p에서 실제로 걸어서 닿는 가장 가까운 길찾기 칸. 벽이나 턱 가까이(길찾기로는 못 가는 칸)에 서 있을 때,
## 그냥 가까운 칸을 고르면 턱 너머(다른 층)의 칸이 잡혀 몬스터가 턱 밑에서 제자리걸음을 한다.
func _nav_near(room: Dictionary, p: Vector2) -> Vector2i:
	var nav: AStarGrid2D = room["nav"]
	var c := _nav_cell(room, p)
	if not nav.is_point_solid(c):
		return c
	var best := c
	var best_d := INF
	for r in range(1, 5):
		for x in range(c.x - r, c.x + r + 1):
			for y in range(c.y - r, c.y + r + 1):
				var q := Vector2i(x, y)
				if (absi(x - c.x) == r or absi(y - c.y) == r) and nav.is_in_boundsv(q) and not nav.is_point_solid(q):
					var center := nav.get_point_position(q)
					var d := center.distance_to(p)
					if d < best_d and _nav_clear(room, p, center):
						best_d = d
						best = q
		if best_d < INF:
			return best
	return _nav_open(nav, c)


## a에서 b까지 곧장 걸어갈 수 있는가 (8px마다 격자 칸을 본다. 방 밖은 열린 것으로 친다)
func _nav_clear(room: Dictionary, a: Vector2, b: Vector2) -> bool:
	# 길찾기 칸(16px)이 아니라 몬스터가 실제로 움직일 때 쓰는 규칙(막힌 곳에서 6px 이내는 못 감)으로 4px마다 본다.
	# 칸으로 보면 벽 가까이(6~14px)에 선 몬스터는 어디로도 '곧장 못 간다'고 나와 모서리에서 제자리걸음을 했다.
	var steps := int(a.distance_to(b) / 4.0) + 1
	for i in range(1, steps + 1):
		var p := a.lerp(b, float(i) / steps)
		for blk in room["geo"]["blocked"]:
			if blk.grow(7.5).has_point(p):
				return false
	return true


## from에서 to로 가려면 지금 어디를 향해 걸어야 하는가. 곧장 갈 수 있으면 to 그대로,
## 절벽·해자·기둥이 가로막으면 계단·다리·모서리를 도는 길의 다음 지점을 돌려준다.
## plain이면 질러가지 않고 길찾기 칸을 한 칸씩 따라간다(끼었을 때 빠져나오는 용도).
func route(from: Vector2, to: Vector2, plain := false) -> Vector2:
	for room in rooms:
		if room.has("nav") and room["rect"].grow(8.0).has_point(from):
			# 몬스터는 방 벽에서 14px 안쪽까지만 갈 수 있다. 벽에 붙은 플레이어나 가장자리 칸의 중심을 그대로 목표로 주면
			# 닿지 못할 점을 향해 벽에 대고 제자리걸음을 하므로, 목표와 경유점을 모두 갈 수 있는 범위 안으로 당겨 준다.
			var inner: Rect2 = room["rect"].grow(-15.0)
			var goal := to.clamp(inner.position, inner.end)
			if not plain and _nav_clear(room, from, goal):
				return to
			var nav: AStarGrid2D = room["nav"]
			var a := _nav_near(room, from)
			var b := _nav_near(room, goal)
			var path := nav.get_point_path(a, b, true)
			if path.size() <= 1:
				return goal
			if plain:
				var p0: Vector2 = path[0].clamp(inner.position, inner.end)
				return p0 if from.distance_to(p0) > 3.0 else path[1].clamp(inner.position, inner.end)
			# 곧장 보이는 가장 먼 지점까지 질러간다
			for i in range(mini(path.size(), 16) - 1, 0, -1):
				var pi: Vector2 = path[i].clamp(inner.position, inner.end)
				if _nav_clear(room, from, pi):
					return pi
			var q0: Vector2 = path[0].clamp(inner.position, inner.end)
			return q0 if from.distance_to(q0) > 5.0 else path[1].clamp(inner.position, inner.end)
	return to


# ---------------------------------------------------------------- 입체 방 그리기
## r의 아랫변 아래로 떨어지는 그림자
func _shade_down(r: Rect2, depth: float, strength := 0.13) -> void:
	for i in 6:
		tiles.draw_rect(Rect2(r.position.x, r.end.y, r.size.x, depth * (1.0 - i / 6.0)), Color(0, 0, 0, strength))


## r의 오른쪽 옆으로 떨어지는 그림자 (빛은 왼쪽 위에서 온다)
func _shade_right(r: Rect2, depth: float, strength := 0.1) -> void:
	for i in 4:
		tiles.draw_rect(Rect2(r.end.x, r.position.y, depth * (1.0 - i / 4.0), r.size.y), Color(0, 0, 0, strength))


## 바닥 타일을 area 모양대로 잘라 tone 색으로 다시 깐다(칸 경계와 어긋난 구역도 타일 무늬가 이어진다)
func _floor_patch(area: Rect2, tone: Color) -> void:
	var u: Rect2 = _used["floor"]
	var k := u.size / float(CELL)
	var c0 := Vector2i((area.position / CELL).floor())
	var c1 := Vector2i(((area.end - Vector2(0.01, 0.01)) / CELL).floor())
	for cx in range(c0.x, c1.x + 1):
		for cy in range(c0.y, c1.y + 1):
			var cr := Rect2(Vector2(cx, cy) * CELL, Vector2(CELL, CELL))
			var d := cr.intersection(area)
			tiles.draw_texture_rect_region(_tex["floor"], d, Rect2(u.position + (d.position - cr.position) * k, d.size * k), tone)


## 가로로 그려진 그림을 90도 돌려 rect에 맞춰 그린다(세로 다리·옆 계단)
func _draw_turned(tex: Texture2D, rect: Rect2, region: Rect2, tone := Color.WHITE) -> void:
	tiles.draw_set_transform(rect.get_center(), PI * 0.5, Vector2.ONE)
	tiles.draw_texture_rect_region(tex, Rect2(-rect.size.y * 0.5, -rect.size.x * 0.5, rect.size.y, rect.size.x), region, tone)
	tiles.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_geo() -> void:
	var a := int(st["act"])
	var wall_tex: Texture2D = _tex["wall"]
	var used: Rect2 = _used["wall"]
	var rim := Color(0.85, 0.88, 0.95, 0.8)
	var dark := Color(0, 0, 0, 0.6)
	for room in rooms:
		if not room.has("geo"):
			continue
		var g: Dictionary = room["geo"]
		# 높은 바닥은 밝게, 낮은 바닥은 어둡게
		for plat in g["high"]:
			_floor_patch(plat, Color(1.38, 1.38, 1.46))
			_shade_right(Rect2(plat.position + Vector2(0, 12), plat.size + Vector2(0, STEP)), 26.0, 0.14)
		for low in g["low"]:
			_floor_patch(low, Color(0.66, 0.66, 0.73))
			for i in 5:      # 서쪽 난간이 드리우는 그늘
				tiles.draw_rect(Rect2(low.position.x + 4, low.position.y + STEP, 24.0 * (1.0 - i / 5.0), low.size.y - STEP), Color(0, 0, 0, 0.09))
		# 구덩이: 1지역 심연 틈 · 2지역 용암 강 · 3지역 공허 균열
		for ch in g["chasm"]:
			if a == 2:
				tiles.draw_rect(ch.grow(9.0), Color(1.0, 0.4, 0.1, 0.09))
			tiles.draw_rect(ch.grow(3.0), Color(0.02, 0.02, 0.03, 0.95))
			tiles.draw_rect(ch, [Color(0.015, 0.025, 0.05), Color(0.78, 0.25, 0.04), Color(0.05, 0.01, 0.1)][a - 1])
			if a == 2:
				var lr := Rect2(LAVA.get_image().get_used_rect())
				var x: float = ch.position.x + 6.0
				while x < ch.end.x - 6.0:
					var y: float = ch.position.y + 14.0
					while y < ch.end.y - 4.0:
						var d := Rect2(x, y, minf(32.0, ch.end.x - 6.0 - x), minf(26.0, ch.end.y - 4.0 - y))
						tiles.draw_texture_rect_region(LAVA, d, lr)
						y += 26.0
					x += 32.0
			else:
				for i in 3:
					tiles.draw_rect(ch.grow(-8.0 - i * 8.0), Color(0.2, 0.35, 0.55, 0.05) if a == 1 else Color(0.45, 0.15, 0.8, 0.07))
				if a == 3:
					for i in int(ch.get_area() / 600.0):
						var hsh := absi(int(ch.position.x) * 31 + int(ch.position.y) * 17 + i * 7919)
						tiles.draw_rect(Rect2(ch.position + Vector2(6 + hsh % int(ch.size.x - 12), 16 + (hsh / 97) % int(ch.size.y - 22)), Vector2(1 + i % 2, 1 + i % 2)), Color(0.85, 0.7, 1.0, 0.75))
			for i in 4:      # 건너편 벽이 아래로 꺼지는 면
				tiles.draw_rect(Rect2(ch.position.x, ch.position.y, ch.size.x, 18.0 - i * 4.0), Color(0, 0, 0, 0.3))
			for i in 3:
				tiles.draw_rect(Rect2(ch.position.x, ch.position.y, 9.0 - i * 3.0, ch.size.y), Color(0, 0, 0, 0.25))
			tiles.draw_rect(Rect2(ch.position.x - 3, ch.position.y - 3, ch.size.x + 6, 2), Color(1, 1, 1, 0.2))
			tiles.draw_rect(Rect2(ch.position.x - 3, ch.position.y - 3, 2, ch.size.y + 6), Color(1, 1, 1, 0.14))
		# 절벽 면: 벽 타일 윗부분을 잘라 세우고, 그 아래로 짙은 그림자
		for face in g["faces"]:
			var x2: float = face.position.x
			while x2 < face.end.x:
				var w := minf(CELL, face.end.x - x2)
				tiles.draw_texture_rect_region(wall_tex, Rect2(x2, face.position.y, w, STEP), Rect2(used.position, Vector2(used.size.x * w / CELL, used.size.y * 0.4)), Color(0.72, 0.72, 0.78))
				x2 += CELL
			tiles.draw_rect(Rect2(face.position, Vector2(face.size.x, 3)), Color(1, 1, 1, 0.3))
			tiles.draw_rect(Rect2(face.position.x, face.end.y - 5, face.size.x, 5), Color(0, 0, 0, 0.4))
			_shade_down(face, 42.0, 0.16)
		# 얇은 턱
		for r in g["rims"]:
			if r.size.x >= r.size.y:
				tiles.draw_rect(r.grow_individual(0, -1, 0, -1), dark)
				tiles.draw_rect(Rect2(r.position.x, r.get_center().y - 1, r.size.x, 2), rim)
			else:
				tiles.draw_rect(r.grow_individual(-1, 0, -1, 0), dark)
				tiles.draw_rect(Rect2(r.get_center().x - 1, r.position.y, 2, r.size.y), rim)
		# 계단
		var sr := Rect2(STAIRS.get_image().get_used_rect())
		for sd in g["stairs"]:
			var s: Rect2 = sd["rect"]
			if sd["dir"] == "v":
				tiles.draw_rect(s.grow_individual(2, 0, 2, 0), Color(0.05, 0.04, 0.04, 0.9))
				tiles.draw_texture_rect_region(STAIRS, s, sr)
				for i in 4:
					tiles.draw_rect(Rect2(s.position.x, s.position.y + i * s.size.y / 4.0, s.size.x, 1), Color(1, 1, 1, 0.22))
			else:
				tiles.draw_rect(s.grow_individual(0, 2, 0, 2), Color(0.05, 0.04, 0.04, 0.9))
				_draw_turned(STAIRS, s, sr)
				for i in 4:
					tiles.draw_rect(Rect2(s.position.x + i * s.size.x / 4.0, s.position.y, 1, s.size.y), Color(1, 1, 1, 0.22))
				_shade_down(Rect2(s.position.x, s.end.y + 2, s.size.x, 0), 8.0, 0.08)
		# 회랑 난간: 턱과 절벽 면 위에 기둥과 가로대
		if g["rail"]:
			var post := Color(0.78, 0.8, 0.86)
			var lines: Array = g["rims"].duplicate()
			for b in g["blocked"]:
				if not g["rims"].has(b) and not g["cover"].has(b):
					lines.append(Rect2(b.position.x, b.position.y - 4, b.size.x, 8))
			for r in lines:
				if r.size.x >= r.size.y:
					var y0: float = r.get_center().y
					tiles.draw_rect(Rect2(r.position.x, y0 - 10, r.size.x, 2), post)
					tiles.draw_rect(Rect2(r.position.x, y0 - 8, r.size.x, 1), Color(0, 0, 0, 0.5))
					var px: float = r.position.x + 2
					while px < r.end.x - 2:
						tiles.draw_rect(Rect2(px, y0 - 10, 3, 9), post)
						tiles.draw_rect(Rect2(px + 3, y0 - 8, 1, 7), Color(0, 0, 0, 0.45))
						px += 16.0
				else:
					var x0: float = r.get_center().x
					var py: float = r.position.y + 4
					while py < r.end.y - 2:
						tiles.draw_rect(Rect2(x0 - 3, py - 8, 6, 9), Color(0.05, 0.05, 0.07, 0.8))
						tiles.draw_rect(Rect2(x0 - 2, py - 8, 4, 7), post)
						py += 16.0
		# 다리: 아래로 그림자를 먼저 깔고 널판을 얹는다
		var br := Rect2(BRIDGE.get_image().get_used_rect())
		var tint: Color = [Color.WHITE, Color(0.72, 0.68, 0.7), Color(0.72, 0.68, 0.98)][a - 1]
		for bd in g["bridges"]:
			var b2: Rect2 = bd["rect"]
			tiles.draw_rect(Rect2(b2.position + Vector2(3, 6), b2.size), Color(0, 0, 0, 0.5))
			if bd["dir"] == "h":
				tiles.draw_texture_rect_region(BRIDGE, b2, br, tint)
			else:
				_draw_turned(BRIDGE, b2, br, tint)


# ---------------------------------------------------------------- 벽가 소품(장식만, 충돌 없음)
func _prop_ok(room: Dictionary, p: Vector2) -> bool:
	if p.distance_to(room["spot"]) < 30.0:
		return false
	if room.has("geo"):
		var g: Dictionary = room["geo"]
		for b in g["blocked"]:
			if b.grow(18.0).has_point(p):
				return false
		for sd in g["stairs"]:
			if sd["rect"].grow(18.0).has_point(p):
				return false
		for bd in g["bridges"]:
			if bd["rect"].grow(18.0).has_point(p):
				return false
	return true


## 소품 하나. base는 바닥에 닿는 아래 가운데 점
func _prop(room: Dictionary, name: String, base: Vector2, size: float, h: int) -> void:
	if not _prop_ok(room, base):
		return
	if name == "rubble":
		var stone: Color = [Color(0.42, 0.47, 0.43), Color(0.4, 0.3, 0.27), Color(0.34, 0.3, 0.46)][int(st["act"]) - 1]
		for i in 4:
			var o := Vector2(((h >> (i * 3)) % 22) - 11, -((h >> (i * 2 + 1)) % 7))
			var sz := Vector2(5 + (h >> i) % 6, 4 + (h >> (i + 2)) % 4)
			tiles.draw_rect(Rect2(base + o - Vector2(0, sz.y) + Vector2(1, 2), sz), Color(0, 0, 0, 0.4))
			tiles.draw_rect(Rect2(base + o - Vector2(0, sz.y), sz), stone.darkened(0.1 * (i % 3)))
			tiles.draw_rect(Rect2(base + o - Vector2(0, sz.y), Vector2(sz.x, 1)), stone.lightened(0.3))
		return
	if not _props.has(name):
		_props[name] = load("res://assets/tiles/biome_prop_%s.png" % name)
	tiles.draw_rect(Rect2(base + Vector2(-size * 0.3, -3), Vector2(size * 0.66, 5)), Color(0, 0, 0, 0.32))
	tiles.draw_texture_rect(_props[name], Rect2(base - Vector2(size * 0.5, size), Vector2(size, size)), false)


func _draw_props() -> void:
	var a := int(st["act"])
	var seed_v := int(Game.run.get("seed", 0))
	var tall: Array = PROPS_TALL[a]
	var flat: Array = PROPS_FLAT[a]
	for room in rooms:
		var cr: Rect2i = room["cells"]
		for cx in range(cr.position.x, cr.end.x):
			for cy in range(cr.position.y, cr.end.y):
				var near_door := false
				for d in room["doors"]:
					if absi(d.x - cx) + absi(d.y - cy) <= 1:
						near_door = true
				if near_door:
					continue
				var h := absi((cx * 73856093) ^ (cy * 19349663) ^ (seed_v * 83492791)) + 7
				var o := Vector2(cx, cy) * CELL
				var n := cy == cr.position.y
				var w := cx == cr.position.x
				var e := cx == cr.end.x - 1
				if n:
					# 북쪽 벽 아래: 벽에 기대 놓는다. 플레이어는 항상 그 앞(남쪽)에 서므로 키 큰 소품도 괜찮다
					var corner := w or e
					var k: int = 3 if corner else [0, 1, 2, 2][h % 4]
					for i in k:
						var px := 14.0 + ((h >> (i * 5 + 3)) % 68)
						if corner:
							px = 14.0 + i * 25.0 if w else 82.0 - i * 25.0
						var name: String = tall[(h >> (i * 4)) % tall.size()]
						_prop(room, name, o + Vector2(px, 20 + ((h >> (i * 3 + 2)) % 9)), 44.0 if name in ["r1_c8", "r1_c9"] else 32.0, h >> i)
				elif w and (h / 3) % 100 < 34:
					_prop(room, flat[h % flat.size()], o + Vector2(15, 34 + h % 44), 28.0, h)
				elif e and (h / 3) % 100 < 34:
					_prop(room, flat[h % flat.size()], o + Vector2(81, 34 + h % 44), 28.0, h)
				elif cy == cr.end.y - 1 and (h / 5) % 100 < 30:
					_prop(room, flat[h % flat.size()], o + Vector2(20 + h % 56, 92), 28.0, h)
	if a == 3:      # 공허 지역: 벽면 곳곳에 닫힌 차원문 문양
		for c in _wall_cells:
			if layout["cells"].has(c + Vector2i(0, 1)) and absi(c.x * 7 + c.y * 13 + seed_v) % 9 == 0:
				if not _props.has("r1_c11"):
					_props["r1_c11"] = load("res://assets/tiles/biome_prop_r1_c11.png")
				tiles.draw_texture_rect(_props["r1_c11"], Rect2(Vector2(c) * CELL + Vector2(24, 30), Vector2(48, 48)), false, Color(1, 1, 1, 0.8))


# ---------------------------------------------------------------- 부서지는 소품
## 전투 방 벽가에 상자·항아리·해골 더미·작은 수정을 놓는다. 충돌이 없고 벽에서 16px 안쪽 가장자리에만 둬서 길을 막지 않는다
func _place_breakables(room: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Game.run.get("seed", 0)) * 131 + int(room["index"]) * 977 + 5
	var kinds: Array = [["crate", "jar", "skulls"], ["crate", "jar", "crate"], ["crystal", "jar", "skulls"]][int(st["act"]) - 1]
	var r: Rect2 = room["rect"]
	var placed: Array = []
	var want := rng.randi_range(5, 8)
	for attempt in 60:
		if placed.size() >= want:
			break
		var p := Vector2.ZERO
		match rng.randi() % 4:
			0: p = Vector2(r.position.x + 16, rng.randf_range(r.position.y + 50, r.end.y - 14))
			1: p = Vector2(r.end.x - 16, rng.randf_range(r.position.y + 50, r.end.y - 14))
			2: p = Vector2(rng.randf_range(r.position.x + 16, r.end.x - 16), r.end.y - 10)
			_: p = Vector2(rng.randf_range(r.position.x + 16, r.end.x - 16), r.position.y + 46)
		if attempt % 3 == 0:      # 셋 중 하나는 모서리로 몰아 무더기를 만든다
			p = Vector2(r.position.x + 16 + rng.randf() * 26 if rng.randf() < 0.5 else r.end.x - 16 - rng.randf() * 26,
				r.position.y + 46 + rng.randf() * 22 if rng.randf() < 0.5 else r.end.y - 10 - rng.randf() * 22)
		p = p.round()
		var ok := _prop_ok(room, p)
		for d in room["doors"]:
			if p.distance_to((Vector2(d) + Vector2(0.5, 0.5)) * CELL) < 105.0:
				ok = false
		for q in placed:
			if p.distance_to(q) < 19.0:
				ok = false
		if not ok:
			continue
		placed.append(p)
		var b := Destructible.new()
		b.kind = kinds[rng.randi() % kinds.size()]
		b.dungeon = self
		b.position = p
		add_child(b)


## 소품이 부서졌다: 낮은 확률로 동전 몇 닢이나 작은 회복 구슬
func on_break(b: Destructible) -> void:
	var cfg: Dictionary = Game.expedition()["drops"]["breakable"]
	Game.test("break", b.kind)
	if state != "play":
		return
	var roll := randf()
	if roll < float(cfg["gold_chance"]):
		for i in randi_range(int(cfg["gold_coins"][0]), int(cfg["gold_coins"][1])):
			_drop(b.global_position, {"kind": "gold", "amount": int(Game.expedition()["drops"]["gold_per_coin"])})
	elif roll < float(cfg["gold_chance"]) + float(cfg["heal_chance"]):
		_drop(b.global_position, {"kind": "heal", "id": "small"})


# ---------------------------------------------------------------- 분위기: 조명·부유 입자
func _light(pos: Vector2, color: Color, radius: float, energy: float) -> PointLight2D:
	if _light_tex == null:
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.set_color(1, Color(0, 0, 0, 1))
		_light_tex = GradientTexture2D.new()
		_light_tex.gradient = grad
		_light_tex.width = 128
		_light_tex.height = 128
		_light_tex.fill = GradientTexture2D.FILL_RADIAL
		_light_tex.fill_from = Vector2(0.5, 0.5)
		_light_tex.fill_to = Vector2(1.0, 0.5)
	var l := PointLight2D.new()
	l.texture = _light_tex
	l.texture_scale = radius * 2.0 / 128.0
	l.color = color
	l.energy = energy
	l.position = pos
	l.enabled = false          # 가까운 것만 _update_lights가 켠다(한 그림에 닿는 광원 수 제한)
	add_child(l)
	_lights.append({"node": l, "e": energy, "speed": randf_range(2.0, 4.5), "phase": randf() * TAU})
	return l


func _build_atmosphere() -> void:
	var a := int(st["act"])
	# 전체를 살짝 어둡게 눌러 광원 주변이 살아나게 한다
	var cm := CanvasModulate.new()
	cm.color = [Color(0.8, 0.84, 0.86), Color(0.86, 0.79, 0.77), Color(0.8, 0.78, 0.9)][a - 1]
	add_child(cm)
	var hero := _light(Vector2(0, -12), Color(1.0, 0.97, 0.9), 120.0, 0.45)       # 주인공 주변은 원래 밝기로
	remove_child(hero)
	player.add_child(hero)
	hero.enabled = true
	_lights.pop_back()
	var warm: Color = [Color(1.0, 0.62, 0.25), Color(1.0, 0.5, 0.18), Color(0.7, 0.45, 1.0)][a - 1]
	for room in rooms:
		# 횃불: 북쪽 벽에 두 칸에 하나꼴
		var cr: Rect2i = room["cells"]
		for cx in range(cr.position.x, cr.end.x):
			if (cx - cr.position.x) % 2 == 0 and _wall_cells.has(Vector2i(cx, cr.position.y - 1)):
				var t := Torch.new()
				t.color = warm
				t.position = Vector2(cx + 0.5, cr.position.y) * CELL + Vector2(0, -26)
				add_child(t)
				_light(t.position + Vector2(0, 34), warm, 96.0, 0.75)
		if room.has("geo"):
			var g: Dictionary = room["geo"]
			# 해자: 용암 강은 주황빛이 세게, 심연·공허는 옅게 올라온다
			var glow: Color = [Color(0.35, 0.6, 1.0), Color(1.0, 0.45, 0.12), Color(0.6, 0.3, 1.0)][a - 1]
			for ch in g["chasm"]:
				var vertical: bool = ch.size.y > ch.size.x
				var length: float = ch.size.y if vertical else ch.size.x
				var n := maxi(2, int(length / (120.0 if a == 2 else 190.0)))
				for i in n:
					var k2 := (i + 0.5) / n
					_light(ch.position + (Vector2(ch.size.x * 0.5, length * k2) if vertical else Vector2(length * k2, ch.size.y * 0.5)), glow,
						100.0 if a == 2 else 80.0, 0.95 if a == 2 else 0.45)
			for pd in g["pillars"]:
				if pd["type"] == "crystal":
					_light(pd["pos"] + Vector2(0, -22), Color(0.7, 0.45, 1.0), 76.0, 0.75)
	# 화면 맨 위에 떠다니는 입자: 지하묘지 포자 · 용광로 상승 불티 · 첨탑 빛가루
	hud.layer = 5
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var ps := CPUParticles2D.new()
	ps.position = Vector2(320, 180)
	ps.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	ps.emission_rect_extents = Vector2(340, 200)
	ps.amount = [44, 60, 52][a - 1]
	ps.lifetime = [7.0, 4.5, 6.0][a - 1]
	ps.preprocess = ps.lifetime
	ps.direction = Vector2(0.3, -1)
	ps.spread = [180.0, 25.0, 180.0][a - 1]
	ps.gravity = [Vector2(2, -3), Vector2(3, -30), Vector2(0, -6)][a - 1]
	ps.initial_velocity_min = [3.0, 8.0, 2.0][a - 1]
	ps.initial_velocity_max = [9.0, 20.0, 7.0][a - 1]
	ps.scale_amount_min = 1.0
	ps.scale_amount_max = [2.4, 2.0, 2.2][a - 1]
	ps.color = [Color(0.78, 0.95, 0.7), Color(1.0, 0.55, 0.15), Color(0.85, 0.72, 1.0)][a - 1]
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.25, Color(1, 1, 1, [0.4, 0.85, 0.7][a - 1]))
	ramp.add_point(0.7, Color(1, 1, 1, [0.3, 0.6, 0.5][a - 1]))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	ps.color_ramp = ramp
	layer.add_child(ps)


## 가까운 광원 11개만 켜고 일렁이게 한다
func _update_lights(delta: float) -> void:
	_light_t -= delta
	var p := player.global_position
	if _light_t <= 0.0:
		_light_t = 0.25
		var near: Array = []
		for L in _lights:
			var d: float = L["node"].position.distance_to(p)
			L["node"].enabled = false
			if d < 470.0:
				near.append([d, L])
		near.sort_custom(func(x, y) -> bool: return x[0] < y[0])
		for i in mini(11, near.size()):
			near[i][1]["node"].enabled = true
	for L in _lights:
		if L["node"].enabled:
			L["node"].energy = float(L["e"]) * (0.86 + 0.1 * sin(_t * float(L["speed"]) + float(L["phase"])) + 0.05 * sin(_t * 13.0 + float(L["phase"]) * 3.0))


func add_hazard(h: Dictionary, _room_rect: Rect2) -> void:
	var hz := Hazard.new()
	hz.kind = h["kind"]
	hz.radius = float(h.get("radius", 30.0))
	hz.rect = h.get("rect", Rect2())
	hz.position = h["pos"]
	hz.target = player
	hazards.add_child(hz)


# ---------------------------------------------------------------- 적 스폰
func _monster_def(id: String) -> Dictionary:
	var pool: Array = st.get("enemy_pool", st.get("enemies", []))
	if pool.is_empty():
		pool = ["skeleton_bare"]
	if not Game.stages["monsters"].has(id):
		# 기본 하수인: 풀에서 가장 약한 몬스터
		id = pool[0]
		for other in pool:
			if float(Game.stages["monsters"][other]["hp"]) < float(Game.stages["monsters"][id]["hp"]):
				id = other
	var def: Dictionary = Game.stages["monsters"][id].duplicate()
	def["id"] = id
	return def


func _scale(key: String) -> float:
	var s = st.get("enemy_scale")
	return float(s[key]) if s != null else 1.0


func spawn(id: String, pos: Vector2, room: Dictionary, elite := false, hp_mult := 1.0) -> Monster:
	var def := _monster_def(id)
	var m := Monster.new()
	m.configure(def, float(def["hp"]) * _scale("hp") * (1.0 + Game.contract("enemy_hp")) * hp_mult,
		float(def["damage"]) * _scale("damage") * (1.0 + Game.contract("enemy_damage")), elite)
	m.set_meta("mid", id)
	_add_monster(m, pos, room)
	return m


func _add_monster(m: Monster, pos: Vector2, room: Dictionary) -> void:
	m.player = player
	m.room = room["rect"]
	m.dungeon = self
	m.position = pos.clamp(room["rect"].position + Vector2(20, 20), room["rect"].end - Vector2(20, 20))
	enemies.add_child(m)
	m.died.connect(_on_kill.bind(m))


## 보스·사제·분열 엘리트가 부른다. 하수인은 약하고 보상에 세지 않는다
func spawn_add(id: String, pos: Vector2, hp_mult := 0.5) -> Monster:
	var room: Dictionary = _fight if not _fight.is_empty() else rooms[_cur]
	var m := spawn(id, pos, room, false, hp_mult)
	m.is_add = true
	return m


func add_count() -> int:
	var n := 0
	for m in get_tree().get_nodes_in_group("enemies"):
		if m is Monster and m.is_add and m.hp > 0.0:
			n += 1
	return n


func _alive() -> Array:
	var out: Array = []
	for m in get_tree().get_nodes_in_group("enemies"):
		if m is Monster and m.hp > 0.0:
			out.append(m)
	return out


func _on_kill(m: Monster) -> void:
	Game.run["kills"] = int(Game.run["kills"]) + 1
	Game.test("enemy_killed", m.display_name)
	_last_kill = m.global_position
	Game.snap("loot", 0.22)
	if not m.is_add:
		Game.bounty_kill(String(m.get_meta("mid", "")))
	_drop_kill(m)


# ---------------------------------------------------------------- 필드 드랍
func _drop_rate() -> float:
	return 1.0 + Game.storm_bonus(int(act["index"]))


func _drop(pos: Vector2, p: Dictionary) -> FieldDrop:
	p["target"] = player
	p["on_collect"] = _collect
	for room in rooms:
		if room["rect"].has_point(pos):
			p["bounds"] = room["rect"]
	return FieldDrop.spawn(self, pos, p)


## 재료를 아이콘 여러 개로 나눠 뿌린다(최대 8개)
func _drop_material(pos: Vector2, id: String, amount: int) -> void:
	var grades: Dictionary = Game.expedition()["drops"]["material_grade"]
	var pieces := mini(amount, 8)
	for i in pieces:
		var n := amount / pieces + (1 if i < amount % pieces else 0)
		_drop(pos, {"kind": "material", "id": id, "amount": n, "grade": grades.get(id, "")})


func _drop_kill(m: Monster) -> void:
	if state != "play":
		return
	var d: Dictionary = Game.expedition()["drops"]
	var rate := _drop_rate()
	var pos := m.global_position
	if not m.is_add:
		var coins := randi_range(int(d["gold_coins_per_kill"][0]), int(d["gold_coins_per_kill"][1]))
		if m.is_elite or m.is_boss:
			coins *= int(d["elite_coin_mult"])
		for i in coins:
			_drop(pos, {"kind": "gold", "amount": int(d["gold_per_coin"])})
		var ids: Array = st.get("drops", {}).keys()
		if not ids.is_empty() and randf() < float(d["material_chance_per_kill"]) * rate:
			_drop_material(pos, ids[randi() % ids.size()], 1)
	if randf() < float(d["heal_orb_chance"]) * rate:
		_drop(pos, {"kind": "heal"})
	if randf() < float(d["shield_shard_chance"]) * rate:
		_drop(pos, {"kind": "shield"})


## 스테이지 끝 보상(열쇠·룬·장비 상자)을 굴려 바닥에 뿌린다. 보스 방 클리어나 보물 상자를 열 때 부른다
func _drop_final(pos: Vector2) -> void:
	var bonus := Game.contract_reward()
	var rate := _drop_rate()
	var key_id: String = act["key_item"]
	if randf() < float(st.get("key_drop_chance", 0.0)) * (1.0 + bonus) * rate:
		_drop(pos, {"kind": "key", "id": key_id, "grade": "rare", "burst": 1.3})
	# 룬: 보스는 확정, 정예 35%, 일반 12% — 아직 없는 룬 중 하나
	var chance := 1.0 if st.has("boss") else (0.35 if st.get("type", "") == "elite" else 0.12)
	if randf() < chance * (1.0 + bonus) * rate:
		var all: Array = []
		for w in Game.combat["weapon_classes"].values():
			all.append_array(w["form_runes"])
		all.append_array(Game.combat["skill_runes"]["modifier_pool"])
		all.append_array(Game.combat["skill_runes"]["catalyst_pool"])
		all = all.filter(func(r) -> bool: return not Game.runes_owned.has(r["id"]))
		if not all.is_empty():
			var rune: Dictionary = all[randi() % all.size()]
			_drop(pos, {"kind": "rune", "id": rune["id"], "label": rune["name"], "grade": "legendary", "burst": 1.3})
	var chest: Dictionary = Game.expedition()["drops"]["gear_chest_chance"]
	var kind := "boss" if st.has("boss") else ("elite" if st.get("type", "") == "elite" else "normal")
	if randf() < float(chest[kind]) * (1.0 + bonus) * rate:
		_drop(pos, {"kind": "chest", "grade": Game.roll_chest_grade(), "burst": 1.3})
	Game.snap("drops", 1.35)
	# 빛기둥이 오르는 것을 잠깐 보여 준 뒤 한꺼번에 끌어온다
	get_tree().create_timer(1.7).timeout.connect(func() -> void: get_tree().call_group("drops", "pull_all"))


## --droptest : 드랍 종류를 하나씩 플레이어 둘레(자석 범위 밖)에 떨어뜨려 모양과 빛기둥을 확인한다
func _drop_test() -> void:
	await get_tree().create_timer(0.4).timeout
	var kinds := [{"kind": "heal"}, {"kind": "shield"}, {"kind": "gold", "amount": 1}, {"kind": "material", "id": "scrap"},
		{"kind": "material", "id": "ember", "grade": "rare"}, {"kind": "material", "id": "heart", "grade": "legendary"},
		{"kind": "key", "id": act["key_item"], "grade": "rare"}, {"kind": "rune", "id": "mod_ember", "label": "불씨의 룬", "grade": "legendary"},
		{"kind": "chest", "grade": "mythic"}]
	for i in kinds.size():
		var p: Dictionary = kinds[i]
		p["burst"] = 0.12
		_drop(player.global_position + Vector2(-128 + i * 32, 92 if i % 2 == 0 else 112), p)
	if Game.dev.has("pull"):
		await get_tree().create_timer(float(Game.dev["pull"])).timeout
		get_tree().call_group("drops", "pull_all")


## 주운 것 이름을 머리 위에 띄운다. 여러 개를 한꺼번에 주우면 겹치지 않게 차례로 띄운다
var _say_at := 0.0
func _say_pick(text: String, color: Color) -> void:
	var wait := maxf(0.0, _say_at - _t)
	_say_at = _t + wait + 0.28
	if wait <= 0.0:
		player._say(text, color)
	else:
		get_tree().create_timer(wait).timeout.connect(func() -> void:
			if is_instance_valid(player):
				player._say(text, color))


func _collect(d: FieldDrop) -> void:
	var cfg: Dictionary = Game.expedition()["drops"]
	match d.kind:
		"heal":
			player.heal(Game.max_hp() * float(cfg["heal_ratio"]) * (float(cfg["breakable"]["small_heal_mult"]) if d.id == "small" else 1.0))
			Sfx.play("bless", 1.7)
			Game.test("orb_heal", "체력 %.0f" % player.hp)
		"shield":
			var gain := Game.max_hp() * float(cfg["shield_ratio"])
			player.shield = minf(Game.max_hp() * float(cfg["shield_cap_ratio"]), player.shield + gain)
			player._say("보호막 +%d" % int(round(gain)), Color(0.5, 0.85, 1.0))
			Sfx.play("bless", 2.0)
			Game.test("orb_shield", "보호막 %.0f" % player.shield)
		"gold":
			_gold_found += d.amount
			Sfx.play("coin", 1.2 + randf() * 0.4)
			Game.test("pickup_gold")
		"material":
			loot[d.id] = int(loot.get(d.id, 0)) + d.amount
			Sfx.play("coin", 0.9)
			Game.test("pickup_material", d.id)
		"key":
			Game.materials[d.id] = int(Game.materials.get(d.id, 0)) + 1
			_end_lines.append(["열쇠   %s +1" % Game.material_name(d.id), Color(0.4, 0.9, 1.0)])
			_say_pick(Game.material_name(d.id), Color(0.4, 0.9, 1.0))
			Sfx.play("bless", 1.3)
			Game.test("pickup_key", d.id)
		"rune":
			Game.runes_owned[d.id] = true
			_end_lines.append(["룬   %s" % d.label, Color(0.85, 0.6, 1.0)])
			_say_pick(d.label, Color(0.85, 0.6, 1.0))
			Sfx.play("bless", 1.3)
			Game.test("pickup_rune", d.label)
		"chest":
			var it := Game.add_random_item(d.grade)
			_end_lines.append(["장비 상자   %s" % Game.item_name(it), Game.GRADE_COLOR[d.grade]])
			_say_pick(Game.item_name(it), Game.GRADE_COLOR[d.grade])
			Sfx.play("bless", 1.1)
			Game.test("pickup_chest", Game.item_name(it))


func _enter(room: Dictionary) -> void:
	_cur = room["index"]
	if room["kind"] == "trap" or room["kind"] == "reward":
		room["state"] = "cleared"
		return
	room["state"] = "fight"
	_fight = room
	_auto_path.clear()
	Sfx.play("door")
	for d in room["doors"]:
		var body := StaticBody2D.new()
		body.position = Vector2(d) * CELL
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(CELL, CELL)
		col.shape = shape
		col.position = Vector2(CELL, CELL) * 0.5
		body.add_child(col)
		var spr := Sprite2D.new()
		spr.texture = _tex["wall"]
		spr.centered = false
		spr.region_enabled = true
		spr.region_rect = _used["wall"]
		spr.scale = Vector2(CELL, CELL) / _used["wall"].size
		spr.modulate = Color(1.0, 0.55, 0.5, 0.0)
		body.add_child(spr)
		add_child(body)
		create_tween().tween_property(spr, "modulate:a", 0.95, 0.25)
		room["door_nodes"].append(body)

	var rect: Rect2 = room["rect"]
	if room["kind"] == "boss":
		var b: Dictionary = st["boss"]
		var count := int(b.get("count", 1))
		var base: Dictionary = _monster_def(String(b.get("base", "")))
		if not b.has("base"):
			base = {"id": "", "name": b["name"], "ai": "melee_chase", "speed": 60, "hp": 1, "damage": 1}
		for i in count:
			var boss := Boss.new()
			boss.configure_boss(b, float(b["hp"]) / count * (1.0 + Game.contract("enemy_hp")), float(b["damage"]) * (1.0 + Game.contract("enemy_damage")), base)
			_add_monster(boss, rect.get_center() + Vector2((i - (count - 1) * 0.5) * 80.0, -30), room)
			_bosses.append(boss)
		_boss_l.text = b["name"]
		_boss_box.visible = true
		_say_banner(b["name"], Color(1.0, 0.4, 0.3), 2.0)
		Game.test("boss_spawn", "%s 체력 %d 피해 %.1f" % [b["name"], int(b["hp"]), float(b["damage"])])
		Game.snap("boss", 4.0)
		Game.snap("boss2", 9.0)
		return
	var pool: Array = st.get("enemy_pool", st.get("enemies", []))
	var per: Array = st.get("enemies_per_room", [5, 8])
	var n := int(round(randi_range(int(per[0]), int(per[1])) * (1.0 + Game.contract("enemy_count"))))
	var elites := 0
	if st.get("type", "") == "elite" or st.get("mode", "") == "elite_rush":
		elites = 1
	elif int(st.get("order", 9)) >= 3 and randf() < 0.18:
		elites = 1
	if Game.dev.has("elite"):
		elites = 1
	room["elite"] = elites > 0
	for i in n:
		var pos := rect.get_center()
		for attempt in 20:
			pos = Vector2(randf_range(rect.position.x + 40, rect.end.x - 40), randf_range(rect.position.y + 40, rect.end.y - 40))
			if pos.distance_to(player.global_position) > 130.0 and not is_blocked(rect, pos, 14.0):
				break
		spawn(pool[randi() % pool.size()], pos, room, i < elites)
	Game.test("room_enter", "방 %d: 적 %d마리 (엘리트 %d)" % [room["index"], n, elites])
	Game.snap("fight", 2.5)


func _clear(room: Dictionary) -> void:
	room["state"] = "cleared"
	_fight = {}
	for d in room["door_nodes"]:
		d.queue_free()
	room["door_nodes"].clear()
	for b in enemies.get_children():
		if b is EnemyBullet:
			b.queue_free()
	Sfx.play("door", 1.4)
	Game.test("room_clear", "방 %d" % room["index"])
	if Game.bless("heal_on_room_clear") > 0.0:
		player.heal(Game.bless("heal_on_room_clear"))
	# 방마다 재료를 굴려 마지막에 쓰러진 적 자리에서 바닥에 뿌린다(주워야 정산에 들어간다)
	var at: Vector2 = _last_kill if _last_kill != Vector2.INF and room["rect"].has_point(_last_kill) else room["rect"].get_center()
	for id in st.get("drops", {}):
		var range_: Array = st["drops"][id]
		var got := int(round(randi_range(int(range_[0]), int(range_[1])) * _drop_rate()))
		if got > 0:
			_drop_material(at, id, got)
	if room["kind"] == "boss":
		_boss_box.visible = false
		_say_banner("보스 처치!", Game.GOLD, 2.0)
		_drop_final(at)
		await get_tree().create_timer(3.3).timeout
		_finish()
		return
	# 방을 비우면 남은 전리품이 한꺼번에 날아온다
	get_tree().call_group("drops", "pull_all")
	Game.snap("scatter", 0.3)
	Game.snap("magnet", 0.75)
	_say_banner("방 클리어!", Color(0.6, 1.0, 0.7), 1.2)
	if int(Game.run["picks_left"]) > 0:
		var s := Sprite2D.new()
		s.texture = STATUE
		s.scale = Vector2(0.2, 0.2)
		s.offset = Vector2(0, -12)
		s.position = room["spot"]
		add_child(s)
		create_tween().tween_property(s, "scale", Vector2(1.8, 1.8), 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		CombatFx.spawn($Fx, "ring", {"pos": s.position, "r0": 6, "r1": 70, "color": Color(0.5, 0.95, 1.0), "dur": 0.6, "width": 4.0})
		Sfx.play("bless")
		room["statue"] = s
		room["statue_t"] = _t + 0.7
		_solid(s, 5.0)


# ---------------------------------------------------------------- 축복 3지선다
func _roll_blessings(after_elite: bool) -> Array:
	var rules: Dictionary = Game.combat["blessings"]["rules"]
	var weights: Dictionary = rules["rarity_weights_after_elite" if after_elite else "rarity_weights"]
	var pool: Array = []
	for b in Game.combat["blessings"]["pool"]:
		if b.has("requires_weapon") and not b["requires_weapon"].has(Game.weapon_class):
			continue
		if b.has("requires_element"):
			var need = b["requires_element"]
			if Game.weapon_element == "" or (need is Array and not need.has(Game.weapon_element)):
				continue
		if b.has("requires_option"):
			continue        # 무기 특수 옵션은 아직 없다
		if int(Game.run["blessings"].get(b["id"], 0)) >= int(b.get("max_stacks", rules["max_stacks_default"])):
			continue
		pool.append(b)
	var out: Array = []
	var want := int(rules["choices"]) + int(Game.bless("blessing_choices"))
	if Game.dev.has("offer"):       # --offer=b_split,b_dash_flame,b_chain_lightning (테스트용 고정 선택지)
		for id in Game.dev["offer"].split(","):
			out.append(Game._find(Game.combat["blessings"]["pool"], id))
		return out
	var spare: Array = []      # 같은 일러스트라 뒤로 미뤄 둔 후보
	while out.size() < want and not (pool.is_empty() and spare.is_empty()):
		if pool.is_empty():      # 서로 다른 그림으로는 다 못 채울 때만 같은 그림을 허용한다
			pool = spare
			spare = []
		var total := 0.0
		for b in pool:
			total += float(weights[b["rarity"]])
		var roll := randf() * total
		for b in pool:
			roll -= float(weights[b["rarity"]])
			if roll <= 0.0:
				out.append(b)
				pool.erase(b)
				# 한 화면에 같은 아르카나 일러스트가 두 번 나오지 않게, 같은 그림의 나머지 후보는 미뤄 둔다
				for other in pool.duplicate():
					if other.get("art", "") == b.get("art", "") and b.has("art"):
						pool.erase(other)
						spare.append(other)
				break
	return out


func _open_blessing(room: Dictionary) -> void:
	state = "bless"
	player.can_move = false
	player.velocity = Vector2.ZERO
	_offer = _roll_blessings(room.get("elite", false))
	_card_ready = _t + 0.2        # 카드가 다 떠오를 때까지만 막는다(싸우던 클릭이 그대로 선택되지 않게)
	_bless_ui = BlessingSelectUI.open(hud, _offer)
	_bless_ui.picked.connect(_pick)
	Game.snap("bless", 0.6)
	Game.test("bless_offer", ", ".join(_offer.map(func(b) -> String: return b["name"])))
	var arts: Dictionary = {}
	for b in _offer:
		arts[b.get("art", b["id"])] = true
	if arts.size() < _offer.size():
		Game.test("bless_same_art", ", ".join(_offer.map(func(b) -> String: return b.get("art", ""))))


func _pick(i: int) -> void:
	if state != "bless" or _t < _card_ready or i >= _offer.size():
		return
	var b: Dictionary = _offer[i]
	var hp_before := Game.max_hp()
	Game.add_blessing(b["id"])
	Game.run["picks_left"] = int(Game.run["picks_left"]) - 1
	# 즉시 적용되는 수치: 최대 체력 변화, 회복
	if Game.max_hp() > hp_before:
		player.hp += Game.max_hp() - hp_before
	player.hp = minf(player.hp, Game.max_hp())
	if b["stat"].has("heal"):
		player.heal(float(b["stat"]["heal"]))
	Game.test("bless_pick", "%s — %s" % [b["name"], b["effect"]])
	_bless_ui.confirm(i)          # 짧게 번쩍이고 사라진다. 게임은 바로 전투로 돌아간다
	_bless_ui = null
	state = "play"
	player.can_move = true
	for room in rooms:
		if room["statue"] != null:
			var s: Sprite2D = room["statue"]
			room["statue"] = null
			var tw := s.create_tween()
			tw.tween_property(s, "modulate:a", 0.0, 0.4)
			tw.tween_callback(s.queue_free)
	CombatFx.spawn($Fx, "ring", {"pos": player.global_position, "r0": 8, "r1": 60, "color": RARITY_COLOR[b["rarity"]], "dur": 0.5, "width": 4.0})
	_say_banner(b["name"], RARITY_COLOR[b["rarity"]], 1.4)
	_refresh_bless_list()


# ---------------------------------------------------------------- 정산·사망
func _finish() -> void:
	if state == "result" or state == "dead":
		return
	state = "result"
	player.can_move = false
	for d in get_tree().get_nodes_in_group("drops"):      # 아직 날아오는 중인 전리품은 그대로 줍는다
		if d is FieldDrop and not d._done:
			d._done = true
			_collect(d)
			d.queue_free()
	var bonus := Game.contract_reward()
	var gain := 1.0 + bonus + Game.bless("material_gain")
	var first := not Game.cleared.has(st["id"])
	var lines: Array = []     # [글, 색]
	var names: Dictionary = Game.stages["materials"]
	var total: Dictionary = {}
	for id in loot:
		total[id] = int(round(int(loot[id]) * gain))
	for id in st.get("reward", {}):
		total[id] = int(total.get(id, 0)) + int(round(float(st["reward"][id]) * gain))
	if first:
		for id in st.get("first_clear_bonus", {}):
			total[id] = int(total.get(id, 0)) + int(st["first_clear_bonus"][id])
	var mats: Array = []
	for id in total:
		Game.materials[id] = int(Game.materials.get(id, 0)) + int(total[id])
		mats.append("%s +%d" % [names[id]["name"], total[id]])
	lines.append(["재료   " + (", ".join(mats) if not mats.is_empty() else "없음") + ("  (첫 클리어 보너스 포함)" if first and st.has("first_clear_bonus") else ""), Color(0.75, 0.9, 1.0)])

	lines.append_array(_end_lines)      # 바닥에서 주운 열쇠·룬·장비 상자

	var kills := int(Game.run["kills"])
	var xp := 0
	if st.has("xp_reward"):
		xp = int(round((int(st["xp_reward"]["clear"]) + int(st["xp_reward"]["per_kill"]) * kills) * (1.0 + bonus)))
	var lv := Game.level
	var ups := Game.add_xp(xp)
	lines.append(["경험치   +%d%s" % [xp, ("   레벨 업! Lv.%d → Lv.%d" % [lv, Game.level]) if ups > 0 else ("   (Lv.%d  %d / %d)" % [Game.level, Game.xp, Game.xp_to_next()])], Color(0.7, 1.0, 0.6)])
	var gold := int(round((20.0 + float(st["recommended_power"]) * 0.15 + _gold_found) * (1.0 + bonus)))
	Game.gold += gold
	lines.append(["골드   +%d  (보유 %d)" % [gold, Game.gold], Game.GOLD])
	if bonus > 0.0:
		lines.append(["위험도 계약 %d개 — 보상 +%d%%" % [Game.run["contracts"].size(), int(bonus * 100.0)], Color(1.0, 0.55, 0.4)])
	if first and st.has("milestone"):
		var ms: Dictionary = st["milestone"]
		for id in ms.get("unlock", []):
			Game.unlocked[id] = true
		if ms.get("npc_rescue") != null:
			Game.rescued[ms["npc_rescue"]] = true
		lines.append([ms["summary"], Color(1.0, 0.9, 0.55)])
	Game.cleared[st["id"]] = int(Game.cleared.get(st["id"], 0)) + 1
	Game.test("result", "clear %s %s time %.1f hits %d power %d" % [st["id"], Game.weapon_class, _t, int(Game.run.get("hits", 0)), Game.combat_power()])
	var bounty_done := Game.on_stage_clear()
	var day_line := "원정 %d일차" % Game.expedition_day
	if Game.supply_ready() > 0:
		day_line += " — 게시판에서 보급 %d회 수령 가능" % Game.supply_ready()
	if not bounty_done.is_empty():
		day_line += "   의뢰 달성: " + ", ".join(bounty_done)
	lines.append([day_line, Color(0.6, 0.9, 1.0)])
	if _drop_rate() > 1.0:
		lines.append(["오늘의 에테르 폭풍 — 이 지역 드랍률 +%d%%" % int((_drop_rate() - 1.0) * 100.0), Color(0.5, 0.8, 1.0)])
	Game.test("stage_clear", "%s 처치 %d · 경험치 %d · 골드 %d · 재료 %s · Lv.%d" % [st["id"], kills, xp, gold, str(total), Game.level])
	Sfx.play("bless")
	_result_panel("스테이지 클리어!  %s %s" % [_stage_code(), st["name"]], Game.GOLD, lines)
	Game.snap("result", 0.5)


func _on_player_died() -> void:
	Game.test("result", "dead %s %s time %.1f hits %d power %d" % [st["id"], Game.weapon_class, _t, int(Game.run.get("hits", 0)), Game.combat_power()])
	state = "dead"
	var kills := int(Game.run["kills"])
	var xp := int(st.get("xp_reward", {}).get("per_kill", 0)) * kills
	Game.add_xp(xp)
	if _overlay != null:
		_overlay.queue_free()
	await get_tree().create_timer(1.0).timeout
	_result_panel("쓰러졌습니다", Color(1.0, 0.4, 0.35), [
		["%s %s — 처치 %d" % [_stage_code(), st["name"], kills], Color.WHITE],
		["재료와 클리어 보상은 받지 못합니다. 처치 경험치 +%d" % xp, Color(0.8, 0.82, 0.9)],
		["축복은 사라지고 에테르 광장으로 돌아갑니다.", Color(0.8, 0.82, 0.9)]])
	Game.snap("dead", 0.4)


func _result_panel(title: String, color: Color, lines: Array) -> void:
	_card_ready = _t + 0.6
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0.03, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Game.panel_style(color))
	panel.custom_minimum_size = Vector2(400, 0)
	_overlay.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var t := Game.label(title, 12, color)
	t.add_theme_font_override("font", Game.BOLD)
	box.add_child(t)
	box.add_child(HSeparator.new())
	for line in lines:
		var l := Game.label(line[0], 12, line[1])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(386, 0)
		box.add_child(l)
	var names: Array = []
	for id in Game.run["blessings"]:
		names.append(Game._find(Game.combat["blessings"]["pool"], id)["name"] + ("x%d" % Game.run["blessings"][id] if int(Game.run["blessings"][id]) > 1 else ""))
	if not names.is_empty():
		var bl := Game.label("이번 판의 축복: " + ", ".join(names), 12, Color(0.6, 0.95, 1.0))
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.custom_minimum_size = Vector2(386, 0)
		box.add_child(bl)
	box.add_child(HSeparator.new())
	box.add_child(Game.label("E / Enter / 클릭 — 에테르 광장으로 귀환", 12, Color(1, 0.9, 0.5)))
	await get_tree().process_frame
	panel.position = (Vector2(640, 360) - panel.size) * 0.5
	_card_ready = _t + 0.6


func _leave() -> void:
	if _t < _card_ready:
		return
	_card_ready = INF
	set_process(false)
	RenderingServer.set_default_clear_color(Color.BLACK)
	Game.end_run()


# ---------------------------------------------------------------- HUD
func _build_hud() -> void:
	var title := Game.label("%s  %s" % [_stage_code(), st["name"]], 12, Game.GOLD)
	title.position = Vector2(8, 5)
	hud.add_child(title)
	_info_l = Game.label("", 12, Color(0.72, 0.9, 1.0))
	_info_l.position = Vector2(8, 19)
	hud.add_child(_info_l)
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.6)
	back.position = Vector2(8, 39)
	back.size = Vector2(122, 8)
	hud.add_child(back)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.86, 0.2, 0.22)
	_hp_fill.position = Vector2(9, 40)
	_hp_fill.size = Vector2(120, 6)
	hud.add_child(_hp_fill)
	_shield_fill = ColorRect.new()
	_shield_fill.color = Color(0.45, 0.88, 1.0, 0.9)
	_shield_fill.position = Vector2(9, 40)
	_shield_fill.size = Vector2(0, 2)
	hud.add_child(_shield_fill)
	_hp_l = Game.label("", 12, Color.WHITE)
	_hp_l.position = Vector2(134, 34)
	hud.add_child(_hp_l)

	_bless_l = Game.label("", 12, Color(0.6, 0.95, 1.0))
	_bless_l.position = Vector2(440, 5)
	_bless_l.size = Vector2(192, 0)
	_bless_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(_bless_l)
	_refresh_bless_list()

	var row := HBoxContainer.new()
	row.position = Vector2(8, 335)
	row.add_theme_constant_override("separation", 4)
	hud.add_child(row)
	for i in 3:
		var box := PanelContainer.new()
		var sb := Game.panel_style(Color(0.45, 0.46, 0.55), Color(0.05, 0.05, 0.09, 0.8))
		sb.set_content_margin_all(3)
		box.add_theme_stylebox_override("panel", sb)
		row.add_child(box)
		var l := Game.label("", 12, Color.WHITE)
		box.add_child(l)
		_slot_l.append(l)

	_boss_box = Control.new()
	_boss_box.visible = false
	hud.add_child(_boss_box)
	var bb := ColorRect.new()
	bb.color = Color(0, 0, 0, 0.7)
	bb.position = Vector2(210, 22)
	bb.size = Vector2(260, 9)
	_boss_box.add_child(bb)
	_boss_fill = ColorRect.new()
	_boss_fill.color = Color(0.95, 0.3, 0.2)
	_boss_fill.position = Vector2(211, 23)
	_boss_fill.size = Vector2(258, 7)
	_boss_box.add_child(_boss_fill)
	_boss_l = Game.label("", 12, Color(1.0, 0.85, 0.7))
	_boss_l.add_theme_font_override("font", Game.BOLD)
	_boss_l.size = Vector2(260, 14)
	_boss_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_l.position = Vector2(210, 6)
	_boss_box.add_child(_boss_l)

	_banner = Game.label("", 16, Color.WHITE)
	_banner.add_theme_font_override("font", Game.BOLD)
	_banner.size = Vector2(640, 22)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.position = Vector2(0, 110)
	_banner.modulate.a = 0.0
	hud.add_child(_banner)


func _say_banner(text: String, color: Color, hold: float) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	var tw := _banner.create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.15)
	tw.tween_interval(hold)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.4)


func _refresh_bless_list() -> void:
	var lines: Array = []
	for c in Game.contracts():
		if Game.run["contracts"].has(c["id"]):
			lines.append("계약: " + c["effect"])
	for id in Game.run["blessings"]:
		var n := int(Game.run["blessings"][id])
		lines.append(Game._find(Game.combat["blessings"]["pool"], id)["name"] + (" x%d" % n if n > 1 else ""))
	_bless_l.text = "\n".join(lines)


func _update_hud() -> void:
	var max_hp := Game.max_hp()
	_hp_fill.size.x = 120.0 * clampf(player.hp / max_hp, 0.0, 1.0)
	_shield_fill.size.x = 120.0 * clampf(player.shield / max_hp, 0.0, 1.0)
	_hp_l.text = "%d / %d%s" % [int(ceil(maxf(player.hp, 0.0))), int(max_hp), ("  +%d" % int(player.shield)) if player.shield > 0.5 else ""]
	var done := 0
	var total := 0
	for room in rooms:
		if room["kind"] == "combat" or room["kind"] == "boss" or room["kind"] == "trap":
			total += 1
			if room["state"] == "cleared":
				done += 1
	_info_l.text = "방 %d/%d · 처치 %d · 남은 축복 %d" % [done, total, Game.run["kills"], Game.run["picks_left"]]
	_slot_l[0].text = "좌클릭 " + Game.weapon()["basic_attack"]["name"]
	var skill := Game.skill_def()
	if player.skill_charges > 0:
		_slot_l[1].text = "우클릭 %s%s" % [skill["name"], (" x%d" % player.skill_charges) if Game.skill_max_charges() > 1 else ""]
		_slot_l[1].modulate = Color(1, 0.92, 0.55)
	else:
		_slot_l[1].text = "우클릭 %s  %.1f" % [skill["name"], player.skill_cd]
		_slot_l[1].modulate = Color(0.55, 0.55, 0.62)
	_slot_l[2].text = "Space 대시" + ("  %.1f" % player.dash_cd if player.dash_cd > 0.0 else "")
	_slot_l[2].modulate = Color(0.55, 0.55, 0.62) if player.dash_cd > 0.0 else Color(0.6, 0.95, 1.0)
	if _boss_box.visible:
		var hp := 0.0
		var cap := 0.0
		for b in _bosses:
			if is_instance_valid(b):
				hp += maxf(b.hp, 0.0)
				cap += b.max_hp
		_boss_fill.size.x = 258.0 * clampf(hp / maxf(cap, 1.0), 0.0, 1.0)


# ---------------------------------------------------------------- 매 프레임
func _process(delta: float) -> void:
	_t += delta
	_update_hud()
	_update_lights(delta)
	if state == "play":
		var p := player.global_position
		for room in rooms:
			if room["state"] == "idle" and room["rect"].grow(-30.0).has_point(p):
				_enter(room)
			elif room["rect"].has_point(p):
				_cur = room["index"]
			if room["statue"] != null and _t > float(room["statue_t"]) and p.distance_to(room["statue"].position) < 30.0:
				_open_blessing(room)
				break
		if not _fight.is_empty() and _fight["state"] == "fight" and _alive().is_empty():
			_clear(_fight)
		if _chest != null and not _chest_open and state == "play" and p.distance_to(_chest.position) < 26.0:
			_open_chest()
	_auto(delta)


## 보물 상자: 열쇠·룬·장비 상자가 튀어나오고, 다 빨려 들어온 뒤 정산한다
func _open_chest() -> void:
	_chest_open = true
	Sfx.play("coin")
	_chest.modulate = Color(1.6, 1.4, 0.8)
	CombatFx.spawn($Fx, "ring", {"pos": _chest.position, "r0": 6, "r1": 60, "color": Game.GOLD, "dur": 0.5, "width": 3.0})
	var d: Dictionary = Game.expedition()["drops"]
	for i in 6:
		_drop(_chest.position, {"kind": "gold", "amount": int(d["gold_per_coin"]) * 2, "burst": 1.3})
	_drop_final(_chest.position)
	await get_tree().create_timer(3.0).timeout
	_finish()


func _unhandled_input(e: InputEvent) -> void:
	if state == "bless" and e is InputEventKey and e.pressed and not e.echo:
		var i: int = e.physical_keycode - KEY_1
		if i >= 0 and i < _offer.size():
			_pick(i)
	elif state == "result" or state == "dead":
		var click: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
		var enter: bool = e is InputEventKey and e.pressed and (e.physical_keycode == KEY_ENTER or e.physical_keycode == KEY_KP_ENTER)
		if click or enter or e.is_action_pressed("interact"):
			_leave()


# ---------------------------------------------------------------- 자동 테스트(--autoplay): 스스로 싸우고 다음 방으로 간다
func _auto(delta: float) -> void:
	if not Game.dev.has("autoplay"):
		return
	player.auto_move = Vector2.ZERO
	var p := player.global_position
	if state == "bless":
		if _t > _card_ready + 0.5 and not Game.dev.has("holdbless"):
			_pick(int(Game.dev.get("pick", "0")) % _offer.size())
		return
	if state == "result" or state == "dead":
		if _overlay != null and _t > _card_ready + 2.5:
			_leave()
		return
	# 예고 장판 피하기 (--nododge 면 서서 맞는다)
	if not Game.dev.has("nododge"):
		for t in enemies.get_children():
			if t is Telegraph and not t._fired and t.contains(p, 16.0):
				var away: Vector2 = p - t.global_position
				if t.shape == "line" or t.shape == "cone":
					var side: Vector2 = t.dir.orthogonal()
					away = side * (1.0 if side.dot(away) >= 0.0 else -1.0)
				if away == Vector2.ZERO:
					away = Vector2.RIGHT
				player.auto_move = away.normalized()
				return
	var target: Monster = null
	var best := INF
	for m in _alive():
		var d: float = m.global_position.distance_to(p)
		if d < best:
			best = d
			target = m
	if target != null:
		var to: Vector2 = route(p, target.global_position) - p
		if Game.weapon_class == "bow" or Game.weapon_class == "staff":
			if best > 150.0:
				player.auto_move = to.normalized()
			elif best < 90.0:
				player.auto_move = (-to).rotated(0.6).normalized()
		elif best > target.hit_radius + 18.0:
			player.auto_move = to.normalized()
		return
	# 싸울 적이 없다: 석상 → 상자 → 다음 방
	var goal := Vector2.INF
	for room in rooms:
		if room["statue"] != null:
			goal = room["statue"].position
	if goal == Vector2.INF and _chest != null and rooms[-1]["rect"].has_point(p):
		goal = _chest.position
	if goal == Vector2.INF:
		if _auto_path.is_empty() and _cur + 1 < rooms.size():
			var a: Dictionary = rooms[_cur]
			var b: Dictionary = rooms[_cur + 1]
			var out_door: Vector2 = (Vector2(a["doors"][-1]) + Vector2(0.5, 0.5)) * CELL
			var in_door: Vector2 = (Vector2(b["doors"][0]) + Vector2(0.5, 0.5)) * CELL
			_auto_path = [out_door.clamp(a["rect"].position + Vector2(48, 48), a["rect"].end - Vector2(48, 48)), out_door, in_door,
				in_door.clamp(b["rect"].position + Vector2(48, 48), b["rect"].end - Vector2(48, 48)), b["spot"]]
			_auto_wait = 0.0
		if not _auto_path.is_empty():
			goal = _auto_path[0]
			_auto_wait += delta
			if p.distance_to(goal) < 10.0 or _auto_wait > 6.0:
				_auto_path.pop_front()
				_auto_wait = 0.0
	if goal != Vector2.INF and p.distance_to(goal) > 4.0:
		player.auto_move = (route(p, goal) - p).normalized()
