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
	_build_walls()
	for i in layout["rooms"].size():
		var r: Dictionary = layout["rooms"][i]
		var room := {"index": i, "kind": r["kind"], "cells": r["rect"], "doors": r["doors"], "state": "idle", "door_nodes": [], "statue": null,
			"rect": Rect2(Vector2(r["rect"].position) * CELL, Vector2(r["rect"].size) * CELL)}
		rooms.append(room)
		if r.has("terrace"):
			_build_terrace(room, r["terrace"])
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
			for i in 4:
				tiles.draw_rect(Rect2(p, Vector2(CELL, 22 - i * 5)), Color(0, 0, 0, 0.13))
		if _wall_cells.has(c + Vector2i(-1, 0)):
			tiles.draw_rect(Rect2(p, Vector2(8, CELL)), Color(0, 0, 0, 0.16))
	for c in _wall_cells:
		var key := "wall"
		if _tex.has("broken") and absi(c.x * 7 + c.y * 13) % 6 == 0:
			key = "broken"
		tiles.draw_rect(Rect2(Vector2(c) * CELL, Vector2(CELL, CELL)), BG[int(st["act"]) - 1].lightened(0.09))
		tiles.draw_texture_rect_region(_tex[key], Rect2(Vector2(c) * CELL, Vector2(CELL, CELL)), _used[key])
		if layout["cells"].has(c + Vector2i(0, 1)):      # 바닥과 맞닿은 벽 아랫변은 어둡게 눌러 높이감을 준다
			tiles.draw_rect(Rect2(Vector2(c) * CELL + Vector2(0, CELL - 6), Vector2(CELL, 6)), Color(0, 0, 0, 0.45))
	_draw_terraces()


## 단차 방 한 칸 올리기/내리기. plat은 높은(또는 낮은) 구역, face는 절벽 면이 보이는 띠, stairs는 그 면에 뚫린 계단.
##   dais(제단): 구역이 높다. 남쪽 변 바로 아래에 절벽 면이 보이고 계단이 그 면을 가로지른다.
##   pit(투기장): 구역이 낮다. 북쪽 변 안쪽에 위쪽 땅의 절벽 면이 보이고 계단이 내려온다.
## 계단이 아닌 경계는 전부 blocked(절벽 콜라이더)로 막는다.
func _build_terrace(room: Dictionary, t: Dictionary) -> void:
	var plat := Rect2(Vector2(t["cells"].position) * CELL, Vector2(t["cells"].size) * CELL)
	var dais: bool = t["kind"] == "dais"
	var face := Rect2(plat.position.x, plat.end.y, plat.size.x, STEP) if dais else Rect2(plat.position.x, plat.position.y, plat.size.x, STEP)
	var inside := plat if dais else Rect2(plat.position + Vector2(0, STEP), plat.size - Vector2(0, STEP))
	var stairs: Array = []
	var n := int(t["stairs"])
	for i in n:
		var cx := plat.position.x + plat.size.x * (i + 1.0) / (n + 1.0)
		stairs.append(Rect2(cx - 24.0, face.position.y, 48.0, STEP))
	var blocked: Array = []
	# 절벽 면: 계단 사이사이를 막는다
	var x := face.position.x
	for s in stairs:
		blocked.append(Rect2(x, face.position.y, s.position.x - x, STEP))
		x = s.end.x
	blocked.append(Rect2(x, face.position.y, face.end.x - x, STEP))
	# 나머지 세 변: 얇은 턱
	var top := minf(plat.position.y, face.position.y)
	var bottom := maxf(plat.end.y, face.end.y)
	blocked.append(Rect2(plat.position.x - 4, top, 8, bottom - top))
	blocked.append(Rect2(plat.end.x - 4, top, 8, bottom - top))
	if dais:
		blocked.append(Rect2(plat.position.x - 4, plat.position.y - 4, plat.size.x + 8, 8))
	else:
		blocked.append(Rect2(plat.position.x - 4, plat.end.y - 4, plat.size.x + 8, 8))
	room["terrace"] = {"kind": t["kind"], "plat": plat, "face": face, "inside": inside, "stairs": stairs, "blocked": blocked}
	for b in blocked:
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = b.size
		col.shape = shape
		col.position = b.get_center()
		$Walls.add_child(col)


## 소품(석상·상자)을 통과하지 못하게 발밑에 둥근 콜라이더를 단다. 소품이 사라지면 같이 없어진다
func _solid(node: Node2D, radius: float) -> void:
	var body := StaticBody2D.new()
	var col := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = radius
	col.shape = shape
	body.add_child(col)
	node.add_child(body)


## --leaktest : 단차 방마다 절벽 둘레를 4px 간격으로 밀어 보며 계단 말고 통과되는 곳이 있는지 센다
func _leak_test() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var checked := 0
	var leaks := 0
	var stairs_ok := 0
	var stairs_n := 0
	var n_rooms := 0
	for room in rooms:
		if not room.has("terrace"):
			continue
		n_rooms += 1
		var t: Dictionary = room["terrace"]
		var r: Rect2 = t["plat"].merge(t["face"])
		var dais: bool = t["kind"] == "dais"
		var probes: Array = []       # [바깥 점, 안쪽으로 미는 벡터, 계단이 있는 변인가]
		var x := r.position.x + 2.0
		while x < r.end.x:
			probes.append([Vector2(x, r.position.y - 14.0), Vector2(0, 30), not dais])
			probes.append([Vector2(x, r.end.y + 14.0), Vector2(0, -30), dais])
			x += 4.0
		var y := r.position.y + 2.0
		while y < r.end.y:
			probes.append([Vector2(r.position.x - 14.0, y), Vector2(30, 0), false])
			probes.append([Vector2(r.end.x + 14.0, y), Vector2(-30, 0), false])
			y += 4.0
		for pr in probes:
			var on_stair := false
			var near_stair := false
			if pr[2]:
				for s in t["stairs"]:
					if pr[0].x > s.position.x + 7.0 and pr[0].x < s.end.x - 7.0:
						on_stair = true
					elif pr[0].x > s.position.x - 7.0 and pr[0].x < s.end.x + 7.0:
						near_stair = true
			if near_stair:
				continue
			var hit := player.test_move(Transform2D(0.0, pr[0]), pr[1])
			if on_stair:
				stairs_n += 1
				stairs_ok += 0 if hit else 1
			else:
				checked += 1
				if not hit:
					leaks += 1
					print("TEST leak_at ", pr[0], " ", t["kind"])
	print("TEST leak 단차 방 %d개 · 절벽 둘레 %d곳 검사 · 통과되는 곳 %d · 계단 통과 %d/%d" % [n_rooms, checked, leaks, stairs_ok, stairs_n])


## 그 지점이 절벽 턱·면에 걸리는가 (몬스터 이동용. 플레이어는 콜라이더로 막힌다)
func is_blocked(room_rect: Rect2, p: Vector2, pad := 6.0) -> bool:
	for room in rooms:
		if room.has("terrace") and room["rect"] == room_rect:
			for b in room["terrace"]["blocked"]:
				if b.grow(pad).has_point(p):
					return true
	return false


func _crosses(rect: Rect2, a: Vector2, b: Vector2) -> bool:
	var steps := int(a.distance_to(b) / 8.0) + 1
	for i in steps + 1:
		if rect.has_point(a.lerp(b, float(i) / steps)):
			return true
	return false


## from에서 to로 가려면 지금 어디를 향해 걸어야 하는가. 높이가 다르면 계단 끝점을, 절벽이 가로막으면 모서리를 돌려준다
func route(from: Vector2, to: Vector2) -> Vector2:
	var t: Dictionary = {}
	for room in rooms:
		if room.has("terrace") and room["rect"].grow(8.0).has_point(from):
			t = room["terrace"]
	if t.is_empty():
		return to
	var inside: Rect2 = t["inside"]
	var a_in := inside.has_point(from)
	var b_in := inside.has_point(to)
	var dais: bool = t["kind"] == "dais"
	# 계단 발판 위에 서 있으면(구역 안도 밖도 아닌 절벽 면 구간) 목적지 쪽 끝까지 곧장 걷는다
	for s in t["stairs"]:
		if s.grow_individual(2, 6, 2, 6).has_point(from) and not (a_in and b_in):
			var cx0: float = s.get_center().x
			var up := Vector2(cx0, s.position.y - 14.0)
			var down := Vector2(cx0, s.end.y + 14.0)
			var in_end := up if dais else down
			var out_end := down if dais else up
			if not a_in or not b_in:
				var end := in_end if b_in else out_end
				if from.distance_to(end) > 6.0 and (a_in != b_in or not a_in):
					return end
	var goal := to
	var on_stairs := false      # 계단을 타는 중이면 절벽 우회 검사를 하지 않는다
	if a_in != b_in:
		# 가장 가까운 계단을 지난다. in_pt는 구역 안쪽 끝, out_pt는 바깥쪽 끝
		var best := INF
		for s in t["stairs"]:
			var cx: float = s.get_center().x
			var in_pt := Vector2(cx, s.position.y - 12.0) if dais else Vector2(cx, s.end.y + 12.0)
			var out_pt := Vector2(cx, s.end.y + 12.0) if dais else Vector2(cx, s.position.y - 12.0)
			var near := in_pt if a_in else out_pt
			var far := out_pt if a_in else in_pt
			var cost := from.distance_to(near) + far.distance_to(to)
			if cost < best:
				best = cost
				# 계단 위에 있거나 입구에 닿았으면 반대쪽 끝으로, 아니면 입구로
				on_stairs = s.grow(13.0).has_point(from) or from.distance_to(near) < 10.0
				goal = far if on_stairs else near
		if a_in or on_stairs:
			return goal
	elif a_in:
		return to
	# 바깥에서 바깥으로: 구역(절벽)이 길을 막으면 모서리를 돌아간다
	var wall: Rect2 = t["plat"].merge(t["face"]).grow(7.0)
	if not _crosses(wall, from, goal):
		return goal
	var ring := wall.grow(14.0)
	var best_c := goal
	var best_d := INF
	for c in [ring.position, Vector2(ring.end.x, ring.position.y), ring.end, Vector2(ring.position.x, ring.end.y)]:
		if _crosses(wall, from, c):
			continue
		var dd: float = from.distance_to(c) + c.distance_to(goal) + (200.0 if _crosses(wall, c, goal) else 0.0)
		if dd < best_d and from.distance_to(c) > 6.0:
			best_d = dd
			best_c = c
	return best_c


func _draw_terraces() -> void:
	var floor_tex: Texture2D = _tex["floor"]
	var wall_tex: Texture2D = _tex["wall"]
	var used: Rect2 = _used["wall"]
	for room in rooms:
		if not room.has("terrace"):
			continue
		var t: Dictionary = room["terrace"]
		var plat: Rect2 = t["plat"]
		var face: Rect2 = t["face"]
		var dais: bool = t["kind"] == "dais"
		# 구역 바닥: 높은 곳은 밝게, 낮은 곳은 어둡게
		var tone := Color(1.25, 1.25, 1.3) if dais else Color(0.62, 0.62, 0.68)
		var x := plat.position.x
		while x < plat.end.x:
			var y := plat.position.y
			while y < plat.end.y:
				tiles.draw_texture_rect_region(floor_tex, Rect2(x, y, CELL, CELL), _used["floor"], tone)
				y += CELL
			x += CELL
		# 절벽 면: 벽 타일의 윗부분을 잘라 세운다
		x = face.position.x
		while x < face.end.x:
			tiles.draw_texture_rect_region(wall_tex, Rect2(x, face.position.y, CELL, STEP), Rect2(used.position, Vector2(used.size.x, used.size.y * 0.4)), Color(0.7, 0.7, 0.76))
			x += CELL
		tiles.draw_rect(Rect2(face.position, Vector2(face.size.x, 3)), Color(1, 1, 1, 0.28))               # 윗단 모서리 빛
		for i in 4:
			tiles.draw_rect(Rect2(face.position.x, face.end.y, face.size.x, 16 - i * 4), Color(0, 0, 0, 0.14))  # 면 아래 그림자
		# 나머지 세 변의 턱
		var top := minf(plat.position.y, face.position.y)
		var h := maxf(plat.end.y, face.end.y) - top
		var rim := Color(0.85, 0.88, 0.95, 0.75)
		var dark := Color(0, 0, 0, 0.55)
		for ex in [plat.position.x, plat.end.x]:
			tiles.draw_rect(Rect2(ex - 3, top, 6, h), dark)
			tiles.draw_rect(Rect2(ex - 1, top, 2, h), rim)
		var ey := plat.position.y if dais else plat.end.y
		tiles.draw_rect(Rect2(plat.position.x - 3, ey - 3, plat.size.x + 6, 6), dark)
		tiles.draw_rect(Rect2(plat.position.x - 3, ey - 1, plat.size.x + 6, 2), rim)
		if not dais:      # 낮은 구역 안쪽 가장자리에 그늘
			for i in 3:
				tiles.draw_rect(Rect2(plat.position.x + 3, face.end.y, 10 - i * 3, plat.end.y - face.end.y), Color(0, 0, 0, 0.12))
				tiles.draw_rect(Rect2(plat.end.x - 13 + i * 3, face.end.y, 10 - i * 3, plat.end.y - face.end.y), Color(0, 0, 0, 0.12))
		for s in t["stairs"]:
			tiles.draw_rect(s.grow_individual(2, 0, 2, 0), Color(0.05, 0.04, 0.04, 0.9))
			tiles.draw_texture_rect_region(STAIRS, s, Rect2(STAIRS.get_image().get_used_rect()))
			for i in 4:       # 디딤판 모서리 선
				tiles.draw_rect(Rect2(s.position.x, s.position.y + i * STEP / 4.0, s.size.x, 1), Color(1, 1, 1, 0.22))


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
			player.heal(Game.max_hp() * float(cfg["heal_ratio"]))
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
		s.position = room["rect"].get_center()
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
	while out.size() < want and not pool.is_empty():
		var total := 0.0
		for b in pool:
			total += float(weights[b["rarity"]])
		var roll := randf() * total
		for b in pool:
			roll -= float(weights[b["rarity"]])
			if roll <= 0.0:
				out.append(b)
				pool.erase(b)
				break
	return out


func _open_blessing(room: Dictionary) -> void:
	state = "bless"
	player.can_move = false
	player.velocity = Vector2.ZERO
	_offer = _roll_blessings(room.get("elite", false))
	_card_ready = _t + 0.45       # 싸우던 손으로 바로 눌러 버리지 않게 잠깐 막는다
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0.03, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)
	var title := Game.label("에테르의 축복 — 하나를 고르세요", 12, Color(0.6, 0.95, 1.0))
	title.add_theme_font_override("font", Game.BOLD)
	title.size = Vector2(640, 16)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 62)
	_overlay.add_child(title)
	_cards.clear()
	var w := 150.0
	var gap := 10.0
	var x0 := (640.0 - (_offer.size() * w + (_offer.size() - 1) * gap)) * 0.5
	for i in _offer.size():
		var b: Dictionary = _offer[i]
		var color: Color = RARITY_COLOR[b["rarity"]]
		var card := Button.new()
		card.focus_mode = Control.FOCUS_NONE
		card.position = Vector2(x0 + i * (w + gap), 88)
		card.size = Vector2(w, 176)
		for s_name in ["normal", "hover", "pressed"]:
			var sb := Game.panel_style(color if s_name == "normal" else Color.WHITE, Color(0.07, 0.08, 0.13, 0.97) if s_name == "normal" else Color(0.13, 0.15, 0.24, 0.98))
			sb.set_border_width_all(2)
			card.add_theme_stylebox_override(s_name, sb)
		card.pressed.connect(_pick.bind(i))
		_overlay.add_child(card)
		var box := VBoxContainer.new()
		box.position = Vector2(9, 9)
		box.size = Vector2(w - 18, 158)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 5)
		card.add_child(box)
		var num := Game.label("%d   %s" % [i + 1, RARITY_NAME[b["rarity"]]], 12, color)
		box.add_child(num)
		var name_l := Game.label(b["name"], 12, Color.WHITE)
		name_l.add_theme_font_override("font", Game.BOLD)
		box.add_child(name_l)
		box.add_child(HSeparator.new())
		var eff := Game.label(b["effect"], 12, Color(0.9, 0.92, 0.98))
		eff.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		eff.custom_minimum_size = Vector2(w - 18, 0)
		eff.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(eff)
		var have := int(Game.run["blessings"].get(b["id"], 0))
		box.add_child(Game.label(("보유 %d → %d" % [have, have + 1]) if have > 0 else "새 축복", 12, Color(0.6, 0.63, 0.72)))
		card.modulate.a = 0.0
		card.position.y += 14
		var tw := card.create_tween()
		tw.tween_interval(0.08 * i)
		tw.tween_property(card, "modulate:a", 1.0, 0.18)
		tw.parallel().tween_property(card, "position:y", 88.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_cards.append(card)
	var hint := Game.label("클릭 또는 숫자 키 1~%d" % _offer.size(), 12, Color(1, 1, 1, 0.6))
	hint.size = Vector2(640, 16)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(0, 272)
	_overlay.add_child(hint)
	Game.snap("bless", 0.6)
	Game.test("bless_offer", ", ".join(_offer.map(func(b) -> String: return b["name"])))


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
	Sfx.play("bless")
	Game.test("bless_pick", "%s — %s" % [b["name"], b["effect"]])
	_overlay.queue_free()
	_overlay = null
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
				in_door.clamp(b["rect"].position + Vector2(48, 48), b["rect"].end - Vector2(48, 48)), b["rect"].get_center()]
			_auto_wait = 0.0
		if not _auto_path.is_empty():
			goal = _auto_path[0]
			_auto_wait += delta
			if p.distance_to(goal) < 10.0 or _auto_wait > 6.0:
				_auto_path.pop_front()
				_auto_wait = 0.0
	if goal != Vector2.INF and p.distance_to(goal) > 4.0:
		player.auto_move = (route(p, goal) - p).normalized()
