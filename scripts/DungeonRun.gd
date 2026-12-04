extends Node2D
## 던전 한 판. Game.run(월드맵에서 고른 막·깊이·위험도 계약)을 읽어 방과 복도가 한 맵에 이어진 던전을 만든다.
## 몬스터는 처음부터 방마다 서 있다가 플레이어가 다가오면 깨어나 복도를 건너 쫓아온다(문 잠김·방 클리어 팝업 없음).
## 축복은 측면 방의 타로 제단에서 E로 고른다. T로 귀환 포탈을 열어 마을에 다녀올 수 있다(던전 상태 유지).
## 맨 끝 보스 방을 비우면 정산 후 마을로 돌아간다. 죽어도 마을로 돌아간다.

const CELL := DungeonGenerator.CELL
## 밝은 동화풍(햇살 초원 · 황금 사암 협곡 · 천공의 성역). 바탕·타일·소품 색은 0.95 이하(HDR 글로우 임계 1.05에 번지지 않게)
const BG := [Color(0.42, 0.62, 0.34), Color(0.8, 0.6, 0.42), Color(0.6, 0.78, 0.92)]
const SUNNY := true            # 어두운 암전(CanvasModulate)·점광원을 쓰지 않는다. 빛나는 것은 가산 혼합 스킬 이펙트·오라뿐
const CHASM := [Color(0.3, 0.62, 0.78), Color(0.26, 0.72, 0.7), Color(0.66, 0.84, 0.95)]      # 연못 · 오아시스 · 하늘 틈
const STEP := DungeonGenerator.STEP
const STAIRS := preload("res://assets/tiles/biome_prop_r0_c0.png")
const CHEST := preload("res://assets/tiles/biome_prop_r1_c2.png")
const STATUE := preload("res://assets/tiles/biome_prop_r1_c10.png")
const BRIDGE := preload("res://assets/tiles/biome_prop_r0_c3.png")
const LAVA := preload("res://assets/tiles/biome_prop_r0_c4.png")
const NAV := 16               # 길찾기 격자 한 칸(px)
const MG := 4                 # 이동 가능 격자 한 칸(px)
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
var _gold_burst := 0          # 방금 연달아 주운 골드(0.35초 모아 머리 위에 한 번 띄운다)
var _gold_burst_t := 0.0
var pet: Pet                  # 부대의 첫 펫(예전 코드·자가 검사용). 없으면 null
var pets: Array = []          # 5종 전원 출격: 보유한 펫이 모두 따라와 싸운다
var phud: PlayerHud
var _title_l: Label
var _keys_l: Label
var _slot_row: HBoxContainer
var _char_ui: CharacterUI
var _end_lines: Array = []    # 주운 열쇠·룬·장비 상자 — 정산 화면에 적는다
var _last_kill := Vector2.INF
var _t := 0.0
var _org := Vector2.ZERO      # 격자 원점(px). 던전 전체를 덮는다
var _gw := 0
var _gh := 0
var _mgrid := PackedByteArray()   # 4px 칸마다 1 = 몬스터가 설 수 없는 곳(벽 12px 이내, 절벽·해자·기둥 6px 이내)
var _nav: AStarGrid2D             # 던전 전체 16px 길찾기 격자(방과 복도가 한 장으로 이어진다)
var _shrines: Array = []          # 타로 제단 {"node", "pos", "used", "light"}
var _shrine: Dictionary = {}      # 지금 열어 본 제단
var _portal: Node2D               # 귀환 포탈
var _boss_room: Dictionary = {}
var _boss_awake := false
var _map_full: Image              # 지도 전체(16px = 1픽셀)
var _map_seen: Image              # 그중 밝혀진 부분
var _map_tex: ImageTexture
var _map_t := 0.0
var _minimap: Minimap
var _prompt_l: Label
var _near := ""                   # 지금 E로 쓸 수 있는 것: shrine | portal
var _near_shrine: Dictionary = {}
var parked := false               # 귀환 포탈로 마을에 가 있는 동안 true
var _parked_layers: Array = []
var _portal_ids: Dictionary = {}      # 자동 포탈 테스트: 떠날 때 살아 있던 적
var _auto_portal := false
var floor_n := 1                  # 지하 1~3층
var ranch := false                # 비밀 던전(황금 목장)
var _spots: Array = []            # E로 쓰는 것들(DungeonSpot): 필드 신단·샘·보물 상자·피의 석상·계단·귀환 차원문
var _near_spot: DungeonSpot
var _boss: Dictionary = {}        # 이 층 보스 방의 보스 정의
var _lair: Dictionary = {}        # 비룡 둥지 방
var _lair_awake := false
var _dragon: Dictionary = {}      # 둥지의 비룡 정의(gear.dragons의 한 항목 + "id")
var _bar: Array = []              # 지금 체력바에 띄운 보스들
var _buff_l: Label
var _ranch_left := 0
var _boss_t0 := 0.0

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
var _avoid_off := 0.0        # 자동 봇: 장판 피하기를 잠깐 끈 남은 시간
var _stall_t := 0.0
var _stall_from := Vector2.ZERO

# 자동 테스트
var _auto_path: Array = []
var _auto_wait := 0.0


func _ready() -> void:
	if Game.run.is_empty():
		Game.run = {"stage": Game.stage("a1_s01"), "contracts": [], "blessings": {}, "stat": {}, "kills": 0, "picks_left": 2, "revive_used": false, "seed": randi()}
	st = Game.run["stage"]
	act = Game.stages["acts"][int(st["act"]) - 1]
	floor_n = int(Game.run.get("floor", 1))
	ranch = st.get("mode", "") == "ranch"
	if not Game.run.has("buffs"):
		Game.run["buffs"] = {}
	var carry: Dictionary = Game.run.get("carry", {})      # 윗층에서 들고 내려온 것
	loot = carry.get("loot", {})
	_gold_found = int(carry.get("gold", 0))
	_end_lines = carry.get("lines", [])
	layout = DungeonGenerator.generate(st, int(Game.dev.get("seed", str(Game.run["seed"]))))
	RenderingServer.set_default_clear_color(BG[int(st["act"]) - 1])
	_tex = {"floor": load(act["tiles"]["floor"]), "wall": load(act["tiles"]["wall"])}
	if act["tiles"].has("wall_broken"):
		_tex["broken"] = load(act["tiles"]["wall_broken"])
	if act["tiles"].has("floor_alt"):
		_tex["alt"] = load(act["tiles"]["floor_alt"])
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
	if float(carry.get("hp", 0.0)) > 0.0:
		player.hp = minf(Game.max_hp(), float(carry["hp"]))
	_build_grid()
	var boss_only := Game.dev.has("bossonly")      # --bossonly : 보스만 남긴다(보스전 시간 비교용)
	for room in rooms:
		if boss_only and room["kind"] != "boss":
			room["state"] = "cleared"
			continue
		match room["kind"]:
			"combat":
				_populate(room)
			"boss":
				_boss_room = room
				_populate_boss(room)
			"shrine":
				_build_shrine(room)
			"lair":
				_lair = room
				_populate_lair(room)
			"ranch":
				_populate_ranch(room)
			"fshrine", "fountain", "treasure", "statue", "stairs":
				_build_special(room)
			_:
				room["state"] = "cleared"
	if not _shrines.is_empty():
		Game.run["picks_left"] = _shrines.size()
	if boss_only and not _boss_room.is_empty():
		player.global_position = (Vector2(_boss_room["doors"][0]) + Vector2(0.5, 0.5)) * CELL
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
	pets = Pet.squad(player, player.get_parent(), self)
	pet = pets[0] if not pets.is_empty() else null
	# 층 이동·워프마다 이 층의 펫은 정확히 한 마리(멈춰 둔 던전의 펫은 세지 않는다)
	Game.test("pet_count", "%d마리" % get_tree().get_nodes_in_group("pets").filter(func(p) -> bool: return is_ancestor_of(p)).size())
	_build_map()
	_build_atmosphere()
	if Game.dev.has("droptest"):
		_drop_test.call_deferred()
	if Game.dev.has("mapopen"):     # --mapopen : Tab 전체 지도를 켠 채로 시작(캡처용)
		_minimap.overlay = true
	if Game.dev.has("admintest"):      # --admintest : 던전 안에서 관리자 지도 밝히기·황금 차원문(→ 목장 안에서는 중복 방지)
		_admin_test.call_deferred()
	if Game.run.has("warp"):      # 관리자 워프: 목표 방 입구로 바로 옮긴다(펫도 따라온다). 한 번만(다음 층에서는 평소대로)
		_warp_arrive.call_deferred(String(Game.run["warp"]))
		Game.run.erase("warp")
	if Game.dev.has("chartest"):    # --chartest : 던전에서 캐릭터 창(C)을 열면 시간이 멈추고, 닫으면 다시 흐르는지(첫 층에서 한 번)
		Game.dev.erase("chartest")
		get_tree().create_timer(2.0).timeout.connect(func() -> void:
			var ui := open_character()
			if ui == null:
				print("TEST check FAIL dungeon_char_pause state %s" % state)
				return
			await get_tree().process_frame
			var t0 := _t
			await get_tree().create_timer(0.5, true).timeout
			print("TEST check %s dungeon_char_pause %s" % ["PASS" if ui != null and get_tree().paused and is_equal_approx(_t, t0) else "FAIL", str(ui != null)])
			ui.close()
			await get_tree().process_frame
			await get_tree().process_frame
			print("TEST check %s dungeon_char_resume" % ["PASS" if not get_tree().paused and _char_ui == null else "FAIL"]))
	if Game.dev.has("portal"):      # --portal : 시작하자마자 귀환 포탈을 연다(캡처용)
		_open_portal.call_deferred()
	if Game.dev.has("portalgo"):    # --portalgo : 포탈을 열고 바로 마을로(캡처용)
		_open_portal.call_deferred()
		get_tree().create_timer(1.0).timeout.connect(func() -> void: Game.portal_to_town(self))
	if Game.dev.has("atshrine") and not _shrines.is_empty():      # --atshrine : 첫 제단 앞에서 시작(캡처용)
		player.global_position = _shrines[0]["pos"] + Vector2(0, 30)
	if Game.dev.has("goto"):        # --goto=sign|fshrine|fountain|treasure|blood|stairs : 그 앞에서 시작(캡처용)
		for sp in _spots:
			if sp.kind == Game.dev["goto"]:
				player.global_position = sp.position + Vector2(0, 34)
				break
	if Game.dev.has("dropshow"):    # --dropshow : 발밑에 고유 장비·주문서·염색약·모자를 떨어뜨린다(캡처용)
		get_tree().create_timer(0.3).timeout.connect(func() -> void:
			var at := player.global_position
			_drop_item(at + Vector2(-60, -30), Game.make_unique("u_red_sword"))
			_drop_item(at + Vector2(60, -30), Game.make_drop_item("mythic", 3))
			_drop_item(at + Vector2(0, -70), Game.make_drop_item("rare", 1))
			_drop_scroll(at + Vector2(-90, 20), "scroll_cursed")
			_drop_cosmetic(at + Vector2(90, 20), "dye_gold", true)
			_drop_cosmetic(at + Vector2(0, 50), "hat_dragon", true))
	if Game.dev.has("leaktest"):
		_leak_test()
	_say_banner("%s  %s" % [_stage_code(), st["name"]], Game.GOLD, 2.2)
	if ranch:
		_say_banner("%s — 황금 수호자 %d마리를 모두 쓰러뜨려라" % [st["name"], _ranch_left], Game.GOLD, 3.0)
	Game.test("dungeon_start", "%s 방 %d개 (계약 %s)" % [st["id"], rooms.size(), ",".join(Game.run["contracts"])])
	if Game.dev.has("bless"):       # --bless=b_split,b_dash_flame : 축복을 미리 들고 시작(테스트용)
		for id in Game.dev["bless"].split(","):
			Game.add_blessing(id)
	if Game.dev.has("room") and String(Game.dev["room"]).is_valid_int():        # --room=3 : 그 방 앞에서 시작(테스트용)
		var n := clampi(int(Game.dev["room"]), 1, rooms.size() - 1)
		player.global_position = (Vector2(rooms[n]["doors"][0]) + Vector2(0.5, 0.5)) * CELL
		_cur = n - 1


func _stage_code() -> String:
	if ranch:
		return "비밀 던전"
	return ("열쇠 던전 %d" % int(st["index"])) if st.has("mode") else ("%d막 깊이 %d · 지하 %d층" % [st["act"], st["stage"], floor_n])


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
		var fk := "alt" if _tex.has("alt") and absi(c.x * 5 + c.y * 11 + (c.x * c.y) % 7) % 4 == 0 else "floor"      # 잔디·모래·문장 칸을 섞는다
		tiles.draw_texture_rect_region(_tex[fk], Rect2(p, Vector2(CELL, CELL)), _used[fk])
		if _wall_cells.has(c + Vector2i(0, -1)):     # 벽 바로 아래 바닥에는 옅은 그늘(낮 햇살이라 짧고 푸르스름하게)
			for i in 5:
				tiles.draw_rect(Rect2(p, Vector2(CELL, 26 - i * 5)), Color(0.1, 0.16, 0.3, 0.06))
		if _wall_cells.has(c + Vector2i(-1, 0)):
			for i in 3:
				tiles.draw_rect(Rect2(p, Vector2(14 - i * 4, CELL)), Color(0.1, 0.16, 0.3, 0.05))
	for c in _wall_cells:
		var key := "wall"
		if _tex.has("broken") and absi(c.x * 7 + c.y * 13) % 6 == 0:
			key = "broken"
		tiles.draw_rect(Rect2(Vector2(c) * CELL, Vector2(CELL, CELL)), BG[int(st["act"]) - 1])
		tiles.draw_texture_rect_region(_tex[key], Rect2(Vector2(c) * CELL, Vector2(CELL, CELL)), _used[key])
		if layout["cells"].has(c + Vector2i(0, 1)):      # 바닥과 맞닿은 벽 아랫변은 살짝 눌러 높이감을 준다
			tiles.draw_rect(Rect2(Vector2(c) * CELL + Vector2(0, CELL - 5), Vector2(CELL, 5)), Color(0.18, 0.12, 0.16, 0.3))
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


# ---------------------------------------------------------------- 이동 격자 · 길찾기 (던전 전체 한 장)
func _fill(r: Rect2, v: int) -> void:
	var x0 := maxi(0, int(floor((r.position.x - _org.x) / MG)))
	var y0 := maxi(0, int(floor((r.position.y - _org.y) / MG)))
	var x1 := mini(_gw, int(ceil((r.end.x - _org.x) / MG)))
	var y1 := mini(_gh, int(ceil((r.end.y - _org.y) / MG)))
	for y in range(y0, y1):
		var row := y * _gw
		for x in range(x0, x1):
			_mgrid[row + x] = v


## 던전 전체를 덮는 이동 격자(4px)와 길찾기 격자(16px)를 만든다. 방·복도·계단·다리가 모두 한 격자에 들어가
## 몬스터가 복도를 건너 다른 방까지 쫓아올 수 있다.
func _build_grid() -> void:
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-(1 << 20), -(1 << 20))
	for c in _wall_cells:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	_org = Vector2(lo) * CELL
	_gw = (hi.x - lo.x + 1) * CELL / MG
	_gh = (hi.y - lo.y + 1) * CELL / MG
	_mgrid.resize(_gw * _gh)
	_mgrid.fill(1)
	for c in layout["cells"]:
		_fill(Rect2(Vector2(c) * CELL, Vector2(CELL, CELL)), 0)
	for c in _wall_cells:
		_fill(Rect2(Vector2(c) * CELL, Vector2(CELL, CELL)).grow(12.0), 1)
	for room in rooms:
		if room.has("geo"):
			for b in room["geo"]["blocked"]:
				_fill(b.grow(6.0), 1)
	_nav = AStarGrid2D.new()
	_nav.region = Rect2i(0, 0, _gw * MG / NAV, _gh * MG / NAV)
	_nav.cell_size = Vector2(NAV, NAV)
	_nav.offset = _org + Vector2(NAV, NAV) * 0.5
	_nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_nav.update()
	# 길찾기 칸은 가운데와 사방 8px이 모두 비어 있어야 열린 칸이다(길이 벽·턱에 바짝 붙지 않게)
	var k := NAV / MG
	for y in _nav.region.size.y:
		for x in _nav.region.size.x:
			var gx := x * k + k / 2
			var gy := y * k + k / 2
			if _mgrid[gy * _gw + gx] == 1 or _mgrid[gy * _gw + gx - 2] == 1 or _mgrid[gy * _gw + gx + 2] == 1 \
					or _mgrid[(gy - 2) * _gw + gx] == 1 or _mgrid[(gy + 2) * _gw + gx] == 1:
				_nav.set_point_solid(Vector2i(x, y), true)


## 몬스터가 설 수 없는 곳인가(벽·절벽·해자·기둥과 그 가장자리, 던전 밖)
func walk_solid(p: Vector2) -> bool:
	var gx := int(floor((p.x - _org.x) / MG))
	var gy := int(floor((p.y - _org.y) / MG))
	if gx < 0 or gy < 0 or gx >= _gw or gy >= _gh:
		return true
	return _mgrid[gy * _gw + gx] == 1


## 예전 이름. pad가 크면(스폰 자리 고르기) 주변까지 본다
func is_blocked(_room_rect: Rect2, p: Vector2, pad := 6.0) -> bool:
	if walk_solid(p):
		return true
	if pad > 8.0:
		var e := pad - 6.0
		return walk_solid(p + Vector2(e, 0)) or walk_solid(p - Vector2(e, 0)) or walk_solid(p + Vector2(0, e)) or walk_solid(p - Vector2(0, e))
	return false


## 바닥이 아닌 곳(벽 속·던전 밖)인가 — 적 투사체가 여기서 사라진다
func wall_at(p: Vector2) -> bool:
	return not layout["cells"].has(Vector2i((p / CELL).floor()))


func bounds() -> Rect2:
	return Rect2(_org, Vector2(_gw, _gh) * MG)


## 그 지점이 엄폐물(기둥)에 가려지는가 — 플레이어·적 투사체가 여기서 터진다. 기둥은 위로 솟아 있어 윗쪽으로 조금 넓게 본다
func shot_blocked(p: Vector2) -> bool:
	for c in _cover:
		if c.grow_individual(2, 14, 2, 2).has_point(p):
			return true
	return false


func _nav_cell(p: Vector2) -> Vector2i:
	var c := Vector2i(((p - _org) / NAV).floor())
	return c.clamp(Vector2i.ZERO, _nav.region.size - Vector2i.ONE)


## p에서 실제로 걸어서 닿는 가장 가까운 길찾기 칸. 벽이나 턱 가까이(길찾기로는 못 가는 칸)에 서 있을 때,
## 그냥 가까운 칸을 고르면 턱 너머(다른 층)의 칸이 잡혀 몬스터가 턱 밑에서 제자리걸음을 한다.
func _nav_near(p: Vector2) -> Vector2i:
	var c := _nav_cell(p)
	if not _nav.is_point_solid(c):
		return c
	var best := c
	var best_d := INF
	var loose := c
	var loose_d := INF
	for r in range(1, 6):
		for x in range(c.x - r, c.x + r + 1):
			for y in range(c.y - r, c.y + r + 1):
				var q := Vector2i(x, y)
				if (absi(x - c.x) == r or absi(y - c.y) == r) and _nav.is_in_boundsv(q) and not _nav.is_point_solid(q):
					var center := _nav.get_point_position(q)
					var dd := center.distance_to(p)
					if dd < loose_d:
						loose_d = dd
						loose = q
					if dd < best_d and _nav_clear(p, center):
						best_d = dd
						best = q
		if best_d < INF:
			return best
	return loose


## a에서 b까지 곧장 걸어갈 수 있는가. 몬스터가 실제로 움직일 때 쓰는 이동 격자를 4px마다 본다(출발점은 보지 않는다)
func _nav_clear(a: Vector2, b: Vector2) -> bool:
	var steps := int(a.distance_to(b) / 4.0) + 1
	for i in range(1, steps + 1):
		if walk_solid(a.lerp(b, float(i) / steps)):
			return false
	return true


func sees(a: Vector2, b: Vector2) -> bool:
	return _nav_clear(a, b)


## from에서 to로 가려면 지금 어디를 향해 걸어야 하는가. 곧장 갈 수 있으면 to 그대로,
## 벽·절벽·해자·기둥이 가로막으면 복도·계단·다리·모서리를 도는 길의 다음 지점을 돌려준다.
## plain이면 질러가지 않고 길찾기 칸을 한 칸씩 따라간다(끼었을 때 빠져나오는 용도).
func route(from: Vector2, to: Vector2, plain := false) -> Vector2:
	if _nav == null:
		return to
	if not plain and _nav_clear(from, to):
		return to
	var a := _nav_near(from)
	var b := _nav_near(to)
	var path := _nav.get_point_path(a, b, true)
	if path.size() <= 1:
		return to
	if plain:
		return path[0] if from.distance_to(path[0]) > 3.0 else path[1]
	# 곧장 보이는 가장 먼 지점까지 질러간다
	for i2 in range(mini(path.size(), 16) - 1, 0, -1):
		if _nav_clear(from, path[i2]):
			return path[i2]
	return path[0] if from.distance_to(path[0]) > 5.0 else path[1]


func _room_at(p: Vector2) -> Dictionary:
	var best: Dictionary = rooms[0]
	var best_d := INF
	for room in rooms:
		if room["rect"].has_point(p):
			return room
		var dd: float = room["rect"].get_center().distance_to(p)
		if dd < best_d:
			best_d = dd
			best = room
	return best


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
			_floor_patch(plat, Color(1.0, 1.0, 1.0))      # 1.0을 넘기면 HDR 글로우로 번진다(밝은 타일이 0.95라 높은 단은 그대로, 낮은 단만 어둡게)
			_shade_right(Rect2(plat.position + Vector2(0, 12), plat.size + Vector2(0, STEP)), 26.0, 0.14)
		for low in g["low"]:
			_floor_patch(low, Color(0.8, 0.82, 0.88))
			for i in 5:      # 서쪽 난간이 드리우는 그늘
				tiles.draw_rect(Rect2(low.position.x + 4, low.position.y + STEP, 24.0 * (1.0 - i / 5.0), low.size.y - STEP), Color(0, 0, 0, 0.09))
		# 구덩이: 1막 맑은 연못 · 2막 청록 오아시스 · 3막 구름이 흐르는 하늘 틈
		for ch in g["chasm"]:
			var water: Color = CHASM[a - 1]
			tiles.draw_rect(ch.grow(3.0), Color(0.36, 0.26, 0.22, 0.9) if a != 3 else Color(0.9, 0.78, 0.42))      # 물가 흙 둔덕 / 금테
			tiles.draw_rect(ch, water)
			for i in 3:      # 가장자리일수록 얕고 밝게
				tiles.draw_rect(ch.grow(-6.0 - i * 7.0), water.darkened(0.06 * (i + 1)))
			var hsh0 := absi(int(ch.position.x) * 31 + int(ch.position.y) * 17)
			for i in int(ch.get_area() / 900.0):
				var hsh := hsh0 + i * 7919
				var at: Vector2 = ch.position + Vector2(8 + hsh % maxi(1, int(ch.size.x - 20)), 10 + (hsh / 97) % maxi(1, int(ch.size.y - 20)))
				if a == 1 and i % 3 == 0:      # 연잎
					tiles.draw_circle(at, 5.0, Color(0.36, 0.66, 0.34))
					tiles.draw_circle(at + Vector2(1, -1), 1.5, Color(0.92, 0.6, 0.72))
				elif a == 3:      # 흐르는 구름
					tiles.draw_circle(at, 7.0, Color(0.95, 0.95, 0.95, 0.85))
					tiles.draw_circle(at + Vector2(7, 2), 5.0, Color(0.95, 0.95, 0.95, 0.85))
				else:      # 물결 반짝임
					tiles.draw_rect(Rect2(at, Vector2(6, 1)), Color(0.85, 0.95, 0.95, 0.7))
			for i in 3:      # 건너편 둑이 드리우는 그늘
				tiles.draw_rect(Rect2(ch.position.x, ch.position.y, ch.size.x, 12.0 - i * 4.0), Color(0.1, 0.2, 0.35, 0.12))
			tiles.draw_rect(Rect2(ch.position.x - 3, ch.position.y - 3, ch.size.x + 6, 2), Color(0.95, 0.92, 0.8, 0.5))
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
				tiles.draw_rect(s.grow_individual(2, 0, 2, 0), Color(0.36, 0.28, 0.24, 0.9))
				tiles.draw_texture_rect_region(STAIRS, s, sr)
				for i in 4:
					tiles.draw_rect(Rect2(s.position.x, s.position.y + i * s.size.y / 4.0, s.size.x, 1), Color(1, 1, 1, 0.22))
			else:
				tiles.draw_rect(s.grow_individual(0, 2, 0, 2), Color(0.36, 0.28, 0.24, 0.9))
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
		var tint: Color = [Color(0.95, 0.92, 0.86), Color(0.95, 0.85, 0.75), Color(0.92, 0.9, 0.95)][a - 1]
		for bd in g["bridges"]:
			var b2: Rect2 = bd["rect"]
			tiles.draw_rect(Rect2(b2.position + Vector2(3, 6), b2.size), Color(0.1, 0.2, 0.35, 0.25))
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
		var stone: Color = [Color(0.78, 0.76, 0.66), Color(0.82, 0.58, 0.42), Color(0.86, 0.86, 0.92)][int(st["act"]) - 1]
		for i in 4:
			var o := Vector2(((h >> (i * 3)) % 22) - 11, -((h >> (i * 2 + 1)) % 7))
			var sz := Vector2(5 + (h >> i) % 6, 4 + (h >> (i + 2)) % 4)
			tiles.draw_rect(Rect2(base + o - Vector2(0, sz.y) + Vector2(1, 2), sz), Color(0, 0, 0, 0.4))
			tiles.draw_rect(Rect2(base + o - Vector2(0, sz.y), sz), stone.darkened(0.1 * (i % 3)))
			tiles.draw_rect(Rect2(base + o - Vector2(0, sz.y), Vector2(sz.x, 1)), stone.lightened(0.12))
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
	if SUNNY:      # 밝은 낮 테마: 점광원은 더하기라 0.95 바닥을 1.05 넘게 밀어 하얗게 번진다 → 만들되 켜지 않는다
		l.visible = false
		return l
	_lights.append({"node": l, "e": energy, "speed": randf_range(2.0, 4.5), "phase": randf() * TAU})
	return l


func _build_atmosphere() -> void:
	var a := int(st["act"])
	# 밝은 낮 테마: 화면 전체를 누르던 암전(CanvasModulate)과 주인공 조명은 쓰지 않는다
	var warm: Color = [Color(0.95, 0.62, 0.25), Color(0.95, 0.55, 0.2), Color(0.95, 0.8, 0.35)][a - 1]
	for room in rooms:
		# 횃불: 북쪽 벽에 두 칸에 하나꼴
		var cr: Rect2i = room["cells"]
		for cx in range(cr.position.x, cr.end.x):
			if a != 1 and (cx - cr.position.x) % 2 == 0 and _wall_cells.has(Vector2i(cx, cr.position.y - 1)):      # 1막 초원엔 횃불이 없다(2막 화로 · 3막 금빛 화로)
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
	# 화면 맨 위에 떠다니는 입자: 1막 햇살 먼지 + 나비 · 2막 반짝이는 모래·청록 마력 · 3막 금빛 빛가루 + 발밑을 흐르는 구름
	hud.layer = 5
	var layer := CanvasLayer.new()
	layer.layer = 2
	layer.name = "Ambient"
	add_child(layer)
	var ps := CPUParticles2D.new()
	ps.name = "Motes"
	ps.position = Vector2(320, 180)
	ps.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	ps.emission_rect_extents = Vector2(340, 200)
	ps.amount = [36, 44, 52][a - 1]
	ps.lifetime = [7.0, 5.5, 6.0][a - 1]
	ps.preprocess = ps.lifetime
	ps.direction = Vector2(0.4, -1)
	ps.spread = [180.0, 60.0, 180.0][a - 1]
	ps.gravity = [Vector2(3, -2), Vector2(9, -4), Vector2(0, -6)][a - 1]
	ps.initial_velocity_min = [2.0, 6.0, 2.0][a - 1]
	ps.initial_velocity_max = [7.0, 14.0, 7.0][a - 1]
	ps.scale_amount_min = 1.0
	ps.scale_amount_max = [2.4, 1.8, 2.2][a - 1]
	ps.color = [Color(0.95, 0.92, 0.62), Color(0.55, 0.92, 0.88), Color(0.95, 0.85, 0.45)][a - 1]
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.25, Color(1, 1, 1, 0.7))
	ramp.add_point(0.7, Color(1, 1, 1, 0.5))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	ps.color_ramp = ramp
	layer.add_child(ps)
	if a == 1:      # 나비: 날갯짓 2장 그림을 번갈아(좌우 폭이 줄었다 늘었다) 하며 천천히 떠다닌다
		var bf := CPUParticles2D.new()
		bf.name = "Butterflies"
		bf.texture = _butterfly_tex()
		bf.position = Vector2(320, 180)
		bf.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		bf.emission_rect_extents = Vector2(330, 190)
		bf.amount = 7
		bf.lifetime = 9.0
		bf.preprocess = 9.0
		bf.direction = Vector2(1, -0.3)
		bf.spread = 180.0
		bf.gravity = Vector2.ZERO
		bf.initial_velocity_min = 8.0
		bf.initial_velocity_max = 16.0
		bf.angular_velocity_min = 0.0
		bf.scale_amount_min = 1.0
		bf.scale_amount_max = 1.4
		var wing := Curve.new()      # 날갯짓: 크기가 빠르게 들썩인다
		for i in 21:
			wing.add_point(Vector2(i / 20.0, 0.55 + 0.45 * absf(sin(i * 2.4))))
		bf.scale_amount_curve = wing
		var hues := Gradient.new()
		hues.set_color(0, Color(0.95, 0.62, 0.78))
		hues.add_point(0.35, Color(0.95, 0.86, 0.42))
		hues.add_point(0.7, Color(0.6, 0.78, 0.95))
		hues.set_color(hues.get_point_count() - 1, Color(0.95, 0.95, 0.92))
		bf.color_initial_ramp = hues
		layer.add_child(bf)
	elif a == 3:      # 발밑을 흐르는 구름: 바닥 바로 위(캐릭터 뒤)에 반투명 흰 덩어리가 천천히 흘러간다
		var cl := CPUParticles2D.new()
		cl.name = "Clouds"
		cl.texture = _cloud_tex()
		cl.z_index = -2
		cl.local_coords = false
		cl.position = Vector2.ZERO
		cl.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		var b := bounds()
		cl.position = b.get_center()
		cl.emission_rect_extents = b.size * 0.5
		cl.amount = clampi(int(b.get_area() / 60000.0), 12, 60)
		cl.lifetime = 14.0
		cl.preprocess = 14.0
		cl.direction = Vector2(1, 0.1)
		cl.spread = 10.0
		cl.gravity = Vector2.ZERO
		cl.initial_velocity_min = 6.0
		cl.initial_velocity_max = 12.0
		cl.scale_amount_min = 1.5
		cl.scale_amount_max = 3.0
		var fade := Gradient.new()
		fade.set_color(0, Color(0.95, 0.95, 0.95, 0))
		fade.add_point(0.3, Color(0.95, 0.95, 0.95, 0.32))
		fade.add_point(0.7, Color(0.95, 0.95, 0.95, 0.32))
		fade.set_color(fade.get_point_count() - 1, Color(0.95, 0.95, 0.95, 0))
		cl.color_ramp = fade
		add_child(cl)


func _butterfly_tex() -> Texture2D:
	var img := Image.create(7, 5, false, Image.FORMAT_RGBA8)
	for p in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(5, 0), Vector2i(6, 0), Vector2i(4, 1), Vector2i(5, 1), Vector2i(6, 1), Vector2i(5, 2),
			Vector2i(1, 3), Vector2i(2, 3), Vector2i(4, 3), Vector2i(5, 3)]:
		img.set_pixelv(p, Color(0.95, 0.95, 0.95))
	for y in 5:
		img.set_pixel(3, y, Color(0.25, 0.18, 0.2))
	return ImageTexture.create_from_image(img)


func _cloud_tex() -> Texture2D:
	var img := Image.create(24, 12, false, Image.FORMAT_RGBA8)
	for y in 12:
		for x in 24:
			var d := minf(Vector2(x - 8, y - 7).length() / 6.0, minf(Vector2(x - 15, y - 6).length() / 7.0, Vector2(x - 20, y - 8).length() / 4.0))
			if d < 1.0:
				img.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - d) * 2.0, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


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
	hz.life = float(h.get("life", -1.0))
	hz.warm = float(h.get("warm", 0.0))
	hz.ratio = float(h.get("ratio", 0.0))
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


## 자동 테스트가 시간 초과로 끝났을 때: 플레이어 위치와 남은 적(이름·위치·벽 속인지·깨어났는지)
func stuck_report() -> String:
	var out: Array = ["상태 %s 플레이어 (%.0f, %.0f)" % [state, player.global_position.x, player.global_position.y]]
	for m in _alive():
		out.append("%s (%.0f, %.0f)%s%s 방%d" % [m.display_name, m.global_position.x, m.global_position.y,
			" 벽속" if walk_solid(m.global_position) else "", " 깸" if m.awake else " 잠", int(m.get_meta("room", -1))])
	return " | ".join(out.slice(0, 12))


## 경량 잡몹 무리(2·3막의 몰이사냥 물량): 풀의 몬스터를 작고 빠르고 약하게 만든 것. 떼로 달려들고 광역기 한 번에 쓸려 나간다
func spawn_swarm(id: String, pos: Vector2, room: Dictionary) -> Monster:
	var sw: Dictionary = Game.expedition()["horde"]["swarm"]
	var def := _monster_def(id)
	def["ai"] = "swarm"
	def["name"] = String(def["name"]) + String(sw["name_suffix"])
	def["speed"] = float(def.get("speed", 55.0)) * float(sw["speed_mult"])
	def["scale"] = float(def.get("scale", 1.0)) * float(sw["scale"])
	var m := Monster.new()
	m.configure(def, float(def["hp"]) * _scale("hp") * (1.0 + Game.contract("enemy_hp")) * float(sw["hp_mult"]),
		float(def["damage"]) * _scale("damage") * (1.0 + Game.contract("enemy_damage")) * float(sw["damage_mult"]), false)
	m.set_meta("mid", id)
	m.set_meta("swarm", true)
	_add_monster(m, pos, room)
	return m


func _add_monster(m: Monster, pos: Vector2, room: Dictionary) -> void:
	m.player = player
	m.room = room["rect"]
	m.dungeon = self
	m.position = pos.clamp(room["rect"].position + Vector2(20, 20), room["rect"].end - Vector2(20, 20))
	m.set_meta("room", room["index"])
	enemies.add_child(m)
	m.died.connect(_on_kill.bind(m))


## 보스·사제·분열 엘리트가 부른다. 하수인은 약하고 보상에 세지 않는다
func spawn_add(id: String, pos: Vector2, hp_mult := 0.5) -> Monster:
	var room: Dictionary = _room_at(pos)
	var m := spawn(id, pos, room, false, hp_mult)
	m.is_add = true
	m.awake = true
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
	if Game.run.is_empty():      # 정산이 끝나 마을로 떠나는 중에 쓰러진 적
		return
	Game.run["kills"] = int(Game.run["kills"]) + 1
	Game.test("enemy_killed", m.display_name)
	_last_kill = m.global_position
	Game.snap("loot", 0.22)
	if not m.is_add:
		Game.bounty_kill(String(m.get_meta("mid", "")))
		if Game.buff("xp"):      # 경험치의 신단: 이 처치는 두 번으로 센다
			Game.run["bonus_kills"] = int(Game.run.get("bonus_kills", 0)) + 1
	_drop_kill(m)
	if ranch:
		Game.run["bonus_kills"] = int(Game.run.get("bonus_kills", 0)) + int(float(Game.combat["gear"]["ranch"]["reward_mult"])) - 1
		_ranch_left -= 1
		if _ranch_left == 0:
			_say_banner("황금 목장 정복!", Game.GOLD, 2.4)
			Game.test("ranch_clear", "처치 %d" % int(Game.run["kills"]))
			if Game.unlock_pet("calf"):      # 비밀 황금 목장을 처음 정복하면 황금 송아지가 따라온다
				_say_banner("황금 송아지가 따라오기 시작했다! (C 캐릭터 → 펫)", Game.GOLD, 2.4)
			_open_exit(rooms[0]["rect"].get_center())
		return
	# 그 방에 원래 있던 몬스터를 다 잡았으면 방을 비운 것으로 친다(어디로 끌고 가서 잡았든 상관없다)
	var ri := int(m.get_meta("room", -1))
	if ri >= 0 and not m.is_add and rooms[ri]["state"] != "cleared":
		for o in _alive():
			if o != m and not o.is_add and int(o.get_meta("room", -1)) == ri:
				return
		_clear(rooms[ri])


# ---------------------------------------------------------------- 필드 드랍
func _drop_rate() -> float:
	if Game.cheat["drop100"]:      # 관리자: 모든 확률 드랍이 100%
		return 1000.0
	return 1.0 + Game.storm_bonus(int(act["index"])) + Game.gear("drop_rate") + Game.pet_bonus("drop_rate")


## 장비 한 점을 바닥에 떨어뜨린다. 전설 이상(고유 포함)은 빛기둥이 높게 서고 묵직한 종소리가 난다
func _drop_item(pos: Vector2, it: Dictionary) -> void:
	_drop(pos, {"kind": "gear", "item": it, "grade": it["grade"], "label": Game.item_name(it), "burst": 1.25})
	if it["grade"] == "legendary" or it["grade"] == "mythic":
		Sfx.play("bell")
		Game.add_shake(3.0)
	Game.test("gear_drop", Game.item_name(it))


func _drop_scroll(pos: Vector2, id: String) -> void:
	_drop(pos, {"kind": "scroll", "id": id, "grade": "" if id == "scroll_normal" else "rare", "label": Game.material_name(id), "burst": 1.2})
	Game.test("scroll_drop", id)


## 염색약·모자. special이면 특수 색/희귀 모자라서 전설 빛기둥이 선다
func _drop_cosmetic(pos: Vector2, id: String, special := false) -> void:
	_drop(pos, {"kind": "cosmetic", "id": id, "grade": "legendary" if special else "rare", "label": Game.material_name(id), "burst": 1.2})
	if special:
		Sfx.play("bell", 1.3)
	Game.test("cosmetic_drop", id)


## 물약: 주우면 그 자리에서 마신다(가방에 쌓이지 않는다)
func _drop_potion(pos: Vector2, id: String) -> void:
	_drop(pos, {"kind": "potion", "id": id, "grade": "rare", "label": Game.combat["gear"]["potions"][id]["name"], "burst": 1.2})
	Game.test("potion_drop", id)


func _dye_ids(special: bool) -> Array:
	var out: Array = []
	for id in Game.combat["gear"]["dyes"]:
		if bool(Game.combat["gear"]["dyes"][id]["special"]) == special:
			out.append(id)
	return out


## 아직 없는 것을 먼저 고른다
func _pick_new(ids: Array) -> String:
	var fresh: Array = ids.filter(func(id) -> bool: return not Game.dyes_owned.has(id) and not Game.hats_owned.has(id) and int(Game.materials.get(id, 0)) == 0)
	var from: Array = fresh if not fresh.is_empty() else ids
	return from[randi() % from.size()]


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
	if m.has_meta("swarm"):      # 무리는 수가 많은 만큼 한 마리의 전리품이 적다(골드는 절반 확률로 1닢)
		rate *= float(Game.expedition()["horde"]["swarm"]["drop_mult"])
		if randf() < 0.5:
			_drop(pos, {"kind": "gold", "amount": int(d["gold_per_coin"])})
	elif not m.is_add:
		var coins := randi_range(int(d["gold_coins_per_kill"][0]), int(d["gold_coins_per_kill"][1]))
		if m.is_elite or m.is_boss:
			coins *= int(d["elite_coin_mult"])
		for i in coins:
			_drop(pos, {"kind": "gold", "amount": int(d["gold_per_coin"])})
		var ids: Array = st.get("drops", {}).keys()
		if not ids.is_empty() and randf() < float(d["material_chance_per_kill"]) * rate:
			_drop_material(pos, ids[randi() % ids.size()], 1)
	if not m.is_add and not m.is_boss:
		# 장비·주문서·염색약·모자가 상자 없이 그대로 떨어진다(무리는 위에서 확률을 낮췄다)
		var kind := "elite" if m.is_elite else "normal"
		var act_i := int(st["act"])
		var rd: Dictionary = Game.combat["gear"]["ranch"]
		if Game.buff("wealth"):      # 재물의 신단: 골드 폭발
			for i in int(Game.combat["gear"]["shrines"]["wealth"]["coins"]):
				_drop(pos, {"kind": "gold", "amount": int(d["gold_per_coin"]), "burst": 1.5})
		if ranch:
			for i in coins_extra(d):
				_drop(pos, {"kind": "gold", "amount": int(d["gold_per_coin"])})
			if randf() < float(rd["scroll_blessed_chance"]):
				_drop_scroll(pos, "scroll_blessed")
			if randf() < float(rd["hat_chance"]):
				_drop_cosmetic(pos, "hat_cow" if not Game.hats_owned.has("hat_cow") else _pick_new(["hat_cow", "hat_crown", "hat_feather"]), true)
			if randf() < float(rd["dye_chance"]):
				_drop_cosmetic(pos, _pick_new(_dye_ids(true)), true)
			if not Game.pets_owned.has("calf") and randf() < float(rd.get("calf_chance", 0.0)) and Game.unlock_pet("calf"):      # 황금 송아지: 드물게 따라온다
				_say_banner("황금 송아지가 따라오기 시작했다! (C 캐릭터 → 펫)", Game.GOLD, 2.4)
		if randf() < float(d["gear_drop_chance"][kind]) * rate:
			_drop_item(pos, Game.make_drop_item(Game.roll_chest_grade(), act_i))
		if randf() < float(d["scroll_chance"][kind]) * rate:
			var r := randf()
			_drop_scroll(pos, "scroll_normal" if kind == "normal" or r < 0.7 else ("scroll_blessed" if r < 0.9 else "scroll_cursed"))
		if randf() < float(d["dye_chance"]) * rate:
			_drop_cosmetic(pos, _pick_new(_dye_ids(false)))
		if randf() < float(d["hat_chance"]) * rate:
			_drop_cosmetic(pos, _pick_new(["hat_hood", "hat_wizard", "hat_feather"]))
		if kind == "normal" and not ranch and (randf() < float(d["potion_chance"]["normal"]) * rate or Game.dev.has("potiondrop")):
			_drop_potion(pos, "swift")
	if randf() < float(d["heal_orb_chance"]) * rate:
		_drop(pos, {"kind": "heal"})
	if randf() < float(d["shield_shard_chance"]) * rate:
		_drop(pos, {"kind": "shield"})


func coins_extra(d: Dictionary) -> int:
	return randi_range(int(d["gold_coins_per_kill"][0]), int(d["gold_coins_per_kill"][1])) * (int(float(Game.combat["gear"]["ranch"]["reward_mult"])) - 1)


## 스테이지 끝 보상(열쇠·룬)을 굴려 바닥에 뿌린다. 3층 보스를 잡으면 부른다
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
	# 3층 보스는 전설 이상 장비를 반드시 하나 떨어뜨린다(장비 상자는 없어졌다)
	var gd: Dictionary = Game.combat["gear"]["drops"]
	_drop_item(pos, Game.make_drop_item("mythic" if randf() < float(gd["boss_mythic"]) else "legendary", int(st["act"])))
	if randf() < float(gd["boss_blessed_scroll"]):
		_drop_scroll(pos, "scroll_blessed")
	if randf() < float(gd["hidden_key_boss"]) or Game.dev.has("keydrop"):
		_drop(pos, {"kind": "key", "id": "hidden_key", "grade": "legendary", "burst": 1.3})
	if st.get("type", "") == "act_boss" and randf() < float(gd["crown_chance"]):
		_drop_cosmetic(pos, "hat_crown", true)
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
			var g := int(round(d.amount * (1.0 + Game.pet_bonus("drop_rate"))))      # 황금 송아지: 골드 +15%
			_gold_found += g
			_gold_burst += g
			_gold_burst_t = 0.35
			Sfx.play("coin", 1.2 + randf() * 0.4)
			Game.test("pickup_gold")
		"potion":
			var pd: Dictionary = Game.combat["gear"]["potions"][d.id]
			Game.run["buffs"][d.id] = float(pd["time"])      # 다시 마시면 시간이 처음부터 다시 흐른다(겹치지 않는다)
			_say_pick("%s — 이동 +%d%% 공속 +%d%%" % [pd["name"], int(round(float(pd["move_speed"]) * 100.0)), int(round(float(pd["attack_speed"]) * 100.0))], Color(String(pd["color"])))
			Sfx.play("bless", 1.6)
			Game.test("potion_drink", "%s %d초" % [d.id, int(pd["time"])])
		"material":
			loot[d.id] = int(loot.get(d.id, 0)) + d.amount
			Game.feed.emit("%s +%d" % [Game.material_name(d.id), d.amount], Color(0.75, 0.9, 1.0))
			Sfx.play("coin", 0.9)
			Game.test("pickup_material", d.id)
		"key" when d.id.begins_with("egg_"):      # 비룡의 알: 가방에 들어간다. 가방(I) → 재료 탭에서 '부화'를 눌러 쓴다
			Game.materials[d.id] = int(Game.materials.get(d.id, 0)) + 1
			_end_lines.append(["펫 알   %s +1 (가방에서 부화)" % Game.material_name(d.id), Color(1.0, 0.85, 0.45)])
			_say_pick("가방에 추가: %s" % Game.material_name(d.id), Color(1.0, 0.85, 0.45))
			Game.feed.emit("★ %s" % Game.material_name(d.id), Color(1.0, 0.85, 0.45))
			Sfx.play("bell", 1.3)
			Game.test("pickup_egg", d.id)
		"key":
			Game.materials[d.id] = int(Game.materials.get(d.id, 0)) + 1
			if d.id == "hidden_key":
				Sfx.play("bell", 1.5)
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
		"gear":
			Game.take_item(d.item)
			_end_lines.append(["장비   %s" % Game.item_name(d.item), Game.item_color(d.item)])
			_say_pick(Game.item_name(d.item), Game.item_color(d.item))
			if Game.GRADES.find(d.item["grade"]) >= Game.GRADES.find("rare") or String(d.item.get("unique", "")) != "":
				Game.feed.emit("★ %s" % Game.item_name(d.item), Game.item_color(d.item))
			Sfx.play("bless", 1.1)
			Game.test("pickup_gear", Game.item_name(d.item))
		"scroll":
			Game.materials[d.id] = int(Game.materials.get(d.id, 0)) + d.amount
			_say_pick(Game.material_name(d.id), Color(0.8, 0.9, 1.0))
			Sfx.play("coin", 0.8)
			Game.test("pickup_scroll", d.id)
		"cosmetic":
			if Game.combat["gear"]["dyes"].has(d.id):
				# 염색약은 가방에 실물로 쌓인다(같은 색은 수량이 는다). 가방(I)의 염색약 탭에서 써야 옷장에 해금된다
				Game.materials[d.id] = int(Game.materials.get(d.id, 0)) + 1
				_end_lines.append(["염색약   %s +1" % Game.material_name(d.id), Color(1.0, 0.7, 0.9)])
				_say_pick("가방에 추가: %s" % Game.material_name(d.id), Color(1.0, 0.7, 0.9))
				Sfx.play("bless", 1.4)
			elif Game.unlock_cosmetic(d.id):
				_end_lines.append(["외형 해금   %s" % Game.material_name(d.id), Color(1.0, 0.7, 0.9)])
				_say_pick("옷장에 추가: %s" % Game.material_name(d.id), Color(1.0, 0.7, 0.9))
				Sfx.play("bless", 1.4)
			else:      # 이미 가진 외형은 골드로 바뀐다
				_gold_found += 40
				_say_pick("이미 가진 외형 — 골드 +40", Game.GOLD)
				Sfx.play("coin")
			Game.test("pickup_cosmetic", d.id)
		"chest":
			var it := Game.add_random_item(d.grade)
			_end_lines.append(["장비   %s" % Game.item_name(it), Game.GRADE_COLOR[d.grade]])
			_say_pick(Game.item_name(it), Game.GRADE_COLOR[d.grade])
			Sfx.play("bless", 1.1)
			Game.test("pickup_chest", Game.item_name(it))


## 전투 방에 몬스터를 미리 세워 둔다. 플레이어가 다가오기 전까지는 잠들어 있다
func _populate(room: Dictionary, extra_elite := false) -> void:
	var rect: Rect2 = room["rect"]
	var pool: Array = st.get("enemy_pool", st.get("enemies", []))
	var per: Array = st.get("enemies_per_room", [5, 8])
	var n := int(round(randi_range(int(per[0]), int(per[1])) * (1.0 + Game.contract("enemy_count"))))
	var elites := 0
	if st.get("type", "") == "elite" or st.get("mode", "") == "elite_rush":
		elites = 1
	elif int(st.get("order", 9)) >= 3 and randf() < 0.18:
		elites = 1
	if Game.dev.has("elite") or extra_elite:
		elites = 1
	room["elite"] = elites > 0
	room["state"] = "fight"
	for i in n:
		var pos := rect.get_center()
		for attempt in 30:
			pos = Vector2(randf_range(rect.position.x + 40, rect.end.x - 40), randf_range(rect.position.y + 40, rect.end.y - 40))
			if not is_blocked(rect, pos, 14.0):
				break
		spawn(pool[randi() % pool.size()], pos, room, i < elites, 2.2 if extra_elite and i < elites else 1.0)
	# 경량 잡몹 무리: 두세 군데에 뭉쳐서 나온다(광역기로 한 번에 쓸어 담는 맛)
	var sper: Array = st.get("swarm_per_room", [0, 0])
	var sn := int(round(randi_range(int(sper[0]), int(sper[1])) * (1.0 + Game.contract("enemy_count"))))
	# 자리는 반드시 걸을 수 있는 칸이어야 한다(벽·해자 속에 생기면 봇도 사람도 못 잡아 방이 끝나지 않는다)
	var hub := Vector2.INF
	for i in sn:
		if i % 4 == 0 or hub == Vector2.INF:
			hub = Vector2.INF
			for attempt in 40:
				var h := Vector2(randf_range(rect.position.x + 50, rect.end.x - 50), randf_range(rect.position.y + 50, rect.end.y - 50))
				if not is_blocked(rect, h, 14.0):
					hub = h
					break
		var spos := Vector2.INF
		if hub != Vector2.INF:
			for attempt in 12:
				var q := hub + Vector2(randf_range(-30, 30), randf_range(-24, 24))
				if not is_blocked(rect, q, 14.0):
					spos = q
					break
			if spos == Vector2.INF:
				spos = hub
		if spos == Vector2.INF:      # 뭉칠 자리를 못 찾았으면 보통 몬스터처럼 아무 빈 곳에
			for attempt in 60:
				var q2 := Vector2(randf_range(rect.position.x + 40, rect.end.x - 40), randf_range(rect.position.y + 40, rect.end.y - 40))
				if not is_blocked(rect, q2, 14.0):
					spos = q2
					break
		if spos == Vector2.INF:
			continue
		spawn_swarm(pool[randi() % pool.size()], spos, room)
	Game.test("room_spawn", "방 %d: 적 %d마리 (엘리트 %d) + 무리 %d마리 = %d" % [room["index"], n, elites, sn, n + sn])


## 이 막 마지막 보스(가장 깊은 곳)의 정의를 지금 깊이에 맞춰 줄인 것
func _act_boss_scaled(hp_k: float, damage_k: float) -> Dictionary:
	var last: Dictionary = Game.stage(act["stages"][-1])
	var b: Dictionary = last["boss"].duplicate(true)
	b["hp"] = float(b["hp"]) * _scale("hp") / float(last["enemy_scale"]["hp"]) * hp_k
	b["damage"] = float(b["damage"]) * _scale("damage") / float(last["enemy_scale"]["damage"]) * damage_k
	return b


func _make_boss(b: Dictionary, room: Dictionary, pos: Vector2, hp_value: float) -> Boss:
	var base: Dictionary = _monster_def(String(b.get("base", "")))
	if not b.has("base"):
		base = {"id": "", "name": b["name"], "ai": "melee_chase", "speed": 60, "hp": 1, "damage": 1}
	var boss := Boss.new()
	boss.configure_boss(b, hp_value * (1.0 + Game.contract("enemy_hp")), float(b["damage"]) * (1.0 + Game.contract("enemy_damage")), base)
	_add_monster(boss, pos, room)
	Game.test("boss_size", "%s ×%.2f 판정 %.0fpx" % [b["name"], float(b.get("size_mult", 1.0)), boss.hit_radius])
	return boss


## 3층 맨 끝 방의 보스. 보스가 있는 깊이면 그 보스, 아니면 이 막의 진짜 최종 보스(이름·패턴·페이즈 그대로, 수치는 지금 깊이의 적 배율)
func _populate_boss(room: Dictionary) -> void:
	var rect: Rect2 = room["rect"]
	room["state"] = "fight"
	if st.has("boss"):
		_boss = st["boss"]
	else:
		# 이 막의 진짜 최종 보스. 체력·피해는 stages_master가 이 깊이의 기대 장비 기준으로 미리 계산해 둔 값(floor3_boss)을 쓴다
		var gd: Dictionary = Game.combat["gear"]["drops"]
		_boss = Game.stage(act["stages"][-1])["boss"].duplicate(true)
		if st.has("floor3_boss"):
			_boss["hp"] = float(st["floor3_boss"]["hp"]) * float(gd["floor3_boss_hp"])
			_boss["damage"] = float(st["floor3_boss"]["damage"]) * float(gd["floor3_boss_damage"])
		else:      # 황금 목장처럼 스테이지 표에 없는 곳: 적 배율로 줄인다
			_boss = _act_boss_scaled(float(gd["floor3_boss_hp"]), float(gd["floor3_boss_damage"]))
	if ["act_boss", "final_boss"].has(String(_boss.get("kind", ""))):      # 막 최종 보스는 1.3배
		_boss = _boss.duplicate(true)
		_boss["size_mult"] = float(Game.combat["gear"]["drops"]["boss_size"]["final"])
	var count := int(_boss.get("count", 1))
	for i in count:
		_bosses.append(_make_boss(_boss, room, rect.get_center() + Vector2((i - (count - 1) * 0.5) * 80.0, -30), float(_boss["hp"]) / count))
	Game.test("boss_spawn", "%s 체력 %d 피해 %.1f" % [_boss["name"], int(_boss["hp"]), float(_boss["damage"])])


## 비룡의 둥지: 이 막 최종 보스 그림을 1.7배로 키우고 속성 오라를 두른 네임드. 입구에 속성 색 횃불과 경고 팻말이 선다
func _populate_lair(room: Dictionary) -> void:
	var a := int(st["act"])
	var id := "red"
	if a == 2 and floor_n >= 3:
		id = "blue"
	elif a == 3:
		id = "storm" if floor_n >= 3 else "blue"
	id = String(Game.run.get("warp_dragon", Game.dev.get("dragon", id)))
	_dragon = Game.combat["gear"]["dragons"][id].duplicate(true)
	_dragon["id"] = id
	var b := _act_boss_scaled(float(_dragon["hp_mult"]), float(_dragon["damage_mult"]))
	b["id"] = "dragon_" + id
	b["name"] = _dragon["name"]
	b["element"] = _dragon["element"]
	b["phases"] = 2
	b["visual"] = {"scale": float(b.get("visual", {}).get("scale", 1.0)) * 1.7, "modulate": _dragon["color"], "aura": {"color": _dragon["color"]}}
	b["size_mult"] = float(Game.combat["gear"]["drops"]["boss_size"]["dragon"])      # 네임드 비룡 1.3배
	room["state"] = "fight"
	var boss := _make_boss(b, room, room["rect"].get_center() + Vector2(0, -20), float(b["hp"]))
	room["dragons"] = [boss]
	var col := Color(String(_dragon["color"]))
	var door: Vector2 = (Vector2(room["doors"][0]) + Vector2(0.5, 0.5)) * CELL
	var side := Vector2(30, 0) if absf(door.y - room["rect"].get_center().y) > absf(door.x - room["rect"].get_center().x) else Vector2(0, 30)
	for k in [-1.0, 1.0]:
		_light(door + side * k, col, 120.0, 1.5)
	var sign := _add_spot("sign", door + side * 1.2, room, col)
	sign.used = false
	Game.test("lair_spawn", "%s 체력 %d 피해 %.1f" % [b["name"], int(b["hp"]), float(b["damage"])])


func _wake_lair() -> void:
	_lair_awake = true
	for m in _lair["dragons"]:
		if is_instance_valid(m):
			m.awake = true
	_bar = _lair["dragons"]
	_boss_l.text = _dragon["name"]
	_boss_box.visible = true
	_say_banner(_dragon["name"], Color(String(_dragon["color"])), 2.4)
	Sfx.play("door", 0.6)
	Game.add_shake(6.0)
	Game.test("lair_wake", String(_dragon["id"]))
	warning(String(_dragon["name"]))      # 네임드 비룡 조우
	Game.snap("lair", 3.0)


## 비밀 던전: 탁 트인 큰 방에 황금 수호자 80마리. 체력은 낮고 보상은 3배
func _populate_ranch(room: Dictionary) -> void:
	var rd: Dictionary = Game.combat["gear"]["ranch"]
	var rect: Rect2 = room["rect"]
	var pool: Array = st.get("enemy_pool", st.get("enemies", []))
	room["state"] = "cleared"
	var n := int(Game.dev.get("ranchcount", str(int(rd["count"]))))
	for i in n:
		var pos := rect.get_center()
		for attempt in 30:
			pos = Vector2(randf_range(rect.position.x + 40, rect.end.x - 40), randf_range(rect.position.y + 40, rect.end.y - 40))
			if pos.distance_to(rect.get_center()) > 190.0 and not is_blocked(rect, pos, 14.0):
				break
		var m := spawn(pool[randi() % pool.size()], pos, room, false, float(rd["hp_mult"]))
		m.damage *= 0.6
		m.display_name = "황금 수호자"
		m.modulate = Color(1.7, 1.35, 0.45)
	_ranch_left = n
	Game.test("ranch_spawn", "황금 수호자 %d마리" % n)


# ---------------------------------------------------------------- E로 쓰는 특수 방
func _add_spot(kind: String, pos: Vector2, room: Dictionary, color := Color.WHITE, data: Dictionary = {}) -> DungeonSpot:
	var s := DungeonSpot.new()
	s.kind = kind
	s.position = pos
	s.color = color
	s.data = data
	s.room = int(room["index"])
	add_child(s)
	_spots.append(s)
	return s


func _build_special(room: Dictionary) -> void:
	room["state"] = "cleared"
	var pos: Vector2 = room["rect"].get_center()
	match room["kind"]:
		"fshrine":
			var ids: Array = Game.combat["gear"]["shrines"].keys()
			var id: String = ids[randi() % ids.size()]
			var col := Color(String(Game.combat["gear"]["shrines"][id]["color"]))
			_add_spot("fshrine", pos, room, col, {"id": id})
			_light(pos + Vector2(0, -30), col, 100.0, 1.0)
		"fountain":
			_add_spot("fountain", pos, room, Color(0.4, 0.8, 1.0))
			_light(pos + Vector2(0, -10), Color(0.4, 0.8, 1.0), 110.0, 0.9)
		"treasure":
			_add_spot("treasure", pos, room, Game.GOLD)
			_light(pos + Vector2(0, -10), Color(1.0, 0.85, 0.4), 90.0, 0.8)
		"statue":
			_add_spot("blood", pos, room, Color(0.9, 0.15, 0.15))
			_light(pos + Vector2(0, -20), Color(1.0, 0.2, 0.2), 120.0, 1.1)
		"stairs":
			_add_spot("stairs", pos, room, Color(1.0, 0.95, 0.8))
			_light(pos, Color(1.0, 0.9, 0.6), 110.0, 1.0)


func _spot_prompt(s: DungeonSpot) -> String:
	match s.kind:
		"fshrine":
			var def: Dictionary = Game.combat["gear"]["shrines"][s.data["id"]]
			return "[E] %s — %s" % [def["name"], def["desc"]]
		"fountain":
			return "[E] 정화의 샘 — 체력과 화살·마나를 모두 채운다"
		"treasure":
			return "[E] 보물 상자를 연다"
		"blood":
			return "[E] 피의 도전 석상 — 정예 무리를 불러내고, 이기면 전리품을 얻는다"
		"stairs":
			return "[E] 계단 — 지하 %d층으로 내려간다" % (floor_n + 1)
		"exit":
			return "[E] 마을 귀환 차원문 — 정산하고 에테르 광장으로"
	return ""


func _use_spot(s: DungeonSpot) -> void:
	if state != "play" or not s.usable():
		return
	var pos := s.position
	match s.kind:
		"fshrine":
			s.used = true
			var id: String = s.data["id"]
			var def: Dictionary = Game.combat["gear"]["shrines"][id]
			Game.run["buffs"][id] = float(def["time"])
			_say_banner("%s — %s" % [def["name"], def["desc"]], s.color, 2.2)
			Sfx.play("bless", 0.8)
			CombatFx.spawn($Fx, "ring", {"pos": pos, "r0": 6, "r1": 90, "color": s.color, "dur": 0.6, "width": 4.0})
			Game.test("field_shrine", id)
		"fountain":
			s.used = true
			player.heal(Game.max_hp())
			player.res = player._res_max()
			_say_banner("정화의 샘 — 체력과 화살·마나 회복", Color(0.5, 0.85, 1.0), 1.6)
			Sfx.play("bless", 1.5)
			Game.test("fountain", "체력 %.0f" % player.hp)
		"treasure":
			s.used = true
			var dd: Dictionary = Game.expedition()["drops"]
			Sfx.play("coin")
			CombatFx.spawn($Fx, "ring", {"pos": pos, "r0": 6, "r1": 60, "color": Game.GOLD, "dur": 0.5, "width": 3.0})
			for i in 8:
				_drop(pos, {"kind": "gold", "amount": int(dd["gold_per_coin"]) * 2, "burst": 1.3})
			_drop_item(pos + Vector2(0, 26), Game.make_drop_item(Game.roll_chest_grade(), int(st["act"])))
			if randf() < 0.6:
				_drop_scroll(pos, "scroll_normal" if randf() < 0.75 else "scroll_blessed")
			if randf() < float(dd["potion_chance"]["treasure"]) or Game.dev.has("potiondrop"):
				_drop_potion(pos + Vector2(0, -20), "swift")
			Game.test("treasure_open", "")
		"blood":
			s.used = true
			var room: Dictionary = rooms[s.room]
			room["state"] = "fight"
			room["wave"] = true
			var pool: Array = st.get("enemy_pool", st.get("enemies", []))
			for i in 6:
				var at: Vector2 = pos + Vector2.from_angle(TAU * i / 6.0) * 90.0
				var m := spawn(pool[randi() % pool.size()], at, room, i < 2)
				m.awake = true
			_say_banner("피의 도전!", Color(1.0, 0.25, 0.25), 1.6)
			Sfx.play("door", 0.7)
			Game.add_shake(5.0)
			Game.test("blood_start", "정예 2 + 4")
		"stairs":
			_next_floor()
		"exit":
			s.used = true
			_finish()


## 3층 보스를 잡았거나 목장을 정복했다: 방 한가운데에 마을 귀환 차원문이 열린다
func _open_exit(pos: Vector2) -> void:
	var room: Dictionary = _room_at(pos)
	_add_spot("exit", pos, room if not room.is_empty() else rooms[0], Game.GOLD)
	_light(pos, Color(1.0, 0.85, 0.4), 140.0, 1.2)
	Sfx.play("skill", 0.8)
	Game.test("exit_open", "(%.0f, %.0f)" % [pos.x, pos.y])


## 계단: 들고 있던 전리품·체력·축복·버프를 그대로 가지고 다음 층으로 내려간다
func _next_floor() -> void:
	if state != "play":
		return
	state = "leaving"
	player.can_move = false
	set_process_unhandled_input(false)
	player.cancel_cast()
	get_tree().call_group("skill_fields", "queue_free")      # 잔류 장판은 그 층에만 있다
	Game.run["carry"] = {"loot": loot, "gold": _gold_found, "lines": _end_lines, "hp": player.hp}
	Game.run["time"] = float(Game.run.get("time", 0.0)) + _t
	Game.run["floor"] = floor_n + 1
	Game.run["seed"] = randi()
	Sfx.play("door")
	Game.test("floor_down", "지하 %d층 → %d층 (처치 %d)" % [floor_n, floor_n + 1, int(Game.run["kills"])])
	Game.drop_parked()
	Game.goto(Game.DUNGEON)


## 보스 방에 들어서면 보스가 깨어난다(문은 잠기지 않는다)
func _wake_boss() -> void:
	_boss_awake = true
	for m in _alive():
		if int(m.get_meta("room", -1)) == int(_boss_room["index"]):
			m.awake = true
	_bar = _bosses
	_boss_t0 = _t
	_boss_l.text = _boss["name"]
	_boss_box.visible = true
	_say_banner(_boss["name"], Color(1.0, 0.4, 0.3), 2.0)
	if int(st.get("stage", 0)) == 20 and not st.has("mode"):      # 각 막 최종 보스
		warning(_boss["name"])
	Sfx.play("door")
	Game.test("boss_wake", "")
	Game.snap("boss", 4.0)
	Game.snap("boss2", 9.0)


## 방 하나의 몬스터를 다 잡았다: 팝업 없이 재료만 떨어진다. 보스 방이면 정산으로
func _clear(room: Dictionary) -> void:
	room["state"] = "cleared"
	Game.test("room_clear", "방 %d" % room["index"])
	if Game.bless("heal_on_room_clear") > 0.0:
		player.heal(Game.bless("heal_on_room_clear"))
	# 방마다 재료를 굴려 마지막에 쓰러진 적 자리에서 바닥에 뿌린다(주워야 정산에 들어간다)
	var at: Vector2 = _last_kill if _last_kill != Vector2.INF else room["rect"].get_center()
	for id in st.get("drops", {}):
		var range_: Array = st["drops"][id]
		var got := int(round(randi_range(int(range_[0]), int(range_[1])) * _drop_rate()))
		if got > 0:
			_drop_material(at, id, got)
	if room["kind"] == "statue":      # 피의 도전을 이겼다
		_say_banner("피의 도전 완료!", Color(1.0, 0.45, 0.4), 1.8)
		var gd: Dictionary = Game.combat["gear"]["drops"]
		var grade := Game.roll_chest_grade()
		if Game.GRADES.find(grade) < Game.GRADES.find("rare"):
			grade = "rare"
		_drop_item(at, Game.make_drop_item(grade, int(st["act"])))
		_drop_scroll(at, "scroll_blessed" if randf() < 0.3 else "scroll_normal")
		if randf() < float(gd["hidden_key_statue"]) or Game.dev.has("keydrop"):
			_drop(at, {"kind": "key", "id": "hidden_key", "grade": "legendary", "burst": 1.3})
		Game.test("blood_clear", "")
	if room["kind"] == "lair":        # 비룡 처치: 고유 장비와 저주받은 주문서가 바닥에 떨어진다
		_boss_box.visible = false
		for o in _alive():
			if o.is_add:
				o.take_hit(o.max_hp * 10.0, {})
		_say_banner("%s 처치!" % _dragon["name"], Color(String(_dragon["color"])), 2.4)
		var gd2: Dictionary = Game.combat["gear"]["drops"]
		var ids: Array = _dragon["drops"]
		_drop_item(at, Game.make_unique(ids[randi() % ids.size()]))
		_drop_scroll(at, "scroll_cursed")
		if randf() < float(gd2["dragon_dye"]) or Game.dev.has("keydrop"):
			_drop_cosmetic(at, _pick_new(_dye_ids(true)), true)
		if randf() < float(gd2["dragon_hat"]) or Game.dev.has("keydrop"):
			_drop_cosmetic(at, "hat_dragon", true)
		for egg in Game.combat["pets"]["eggs"]:      # 붉은·푸른 비룡은 가끔 알을 남긴다(수호 펫 아기 비룡)
			var eg: Dictionary = Game.combat["pets"]["eggs"][egg]
			if String(eg["dragon"]) == String(_dragon["id"]) and (randf() < float(eg["chance"]) or Game.dev.has("keydrop") or Game.cheat["drop100"]):
				_drop(at, {"kind": "key", "id": egg, "grade": "legendary", "label": String(eg["name"]), "burst": 1.3})
		Game.test("lair_clear", String(_dragon["id"]))
		Game.snap("lairdrop", 1.2)
		if Game.run.get("arena_side", false):      # 사냥터 [비룡 둥지] 버튼으로 왔다: 처치하면 돌아가는 차원문
			await get_tree().create_timer(1.8).timeout
			_open_exit(room["rect"].get_center())
			_say_banner("사냥터 귀환 차원문이 열렸습니다", Color(1.0, 0.9, 0.5), 2.2)
	if room["kind"] == "boss":
		_boss_box.visible = false
		for o in _alive():      # 남은 하수인은 함께 쓰러진다
			if o.is_add:
				o.take_hit(o.max_hp * 10.0, {})
		_say_banner("보스 처치!", Game.GOLD, 2.0)
		Game.test("boss_time", "%s %s %.1f hp %d%%" % [st["id"], Game.weapon_class, _t - _boss_t0, int(100.0 * player.hp / Game.max_hp())])
		_drop_final(at)
		await get_tree().create_timer(1.8).timeout
		_open_exit(room["rect"].get_center())
		_say_banner("마을 귀환 차원문이 열렸습니다", Color(1.0, 0.9, 0.5), 2.2)


# ---------------------------------------------------------------- 타로 제단
func _build_shrine(room: Dictionary) -> void:
	room["state"] = "cleared"
	var pos: Vector2 = room["rect"].get_center()
	var s := Sprite2D.new()
	s.texture = STATUE
	s.scale = Vector2(1.8, 1.8)
	s.offset = Vector2(0, -12)
	s.position = pos
	s.modulate = Color(1.25, 1.12, 0.8)
	add_child(s)
	_solid(s, 5.0)
	var l := _light(pos + Vector2(0, -14), Color(1.0, 0.85, 0.45), 110.0, 1.1)
	_shrines.append({"node": s, "pos": pos, "used": false, "light": l, "room": room["index"]})


func _use_shrine(sh: Dictionary) -> void:
	if sh["used"] or state != "play":
		return
	_shrine = sh
	Sfx.play("bless")
	CombatFx.spawn($Fx, "ring", {"pos": sh["pos"], "r0": 6, "r1": 70, "color": Color(1.0, 0.88, 0.5), "dur": 0.6, "width": 4.0})
	Game.test("shrine_open", "제단 방 %d" % sh["room"])
	_open_blessing(sh)


# ---------------------------------------------------------------- 귀환 포탈
func _open_portal() -> void:
	if state != "play" or parked:
		return
	if _portal != null and is_instance_valid(_portal):
		_portal.queue_free()
	_portal = Portal.new()
	_portal.position = player.global_position
	add_child(_portal)
	Sfx.play("skill")
	_say_banner("귀환 포탈", Color(0.5, 0.8, 1.0), 1.0)
	Game.test("portal_open", "(%.0f, %.0f) 살아 있는 적 %d" % [_portal.position.x, _portal.position.y, _alive().size()])


func portal_pos() -> Vector2:
	return _portal.position if _portal != null and is_instance_valid(_portal) else Vector2.INF


## 마을에 다녀오는 동안 던전을 통째로 멈춰 둔다(노드는 그대로 살아 있어 몬스터·지도·제단 상태가 유지된다)
func set_parked(on: bool) -> void:
	parked = on
	if on:
		_parked_layers.clear()
		for n in find_children("*", "CanvasLayer", true, false):
			if n.visible:
				_parked_layers.append(n)
				n.visible = false
		visible = false
		process_mode = Node.PROCESS_MODE_DISABLED
		RenderingServer.set_default_clear_color(Color.BLACK)
	else:
		process_mode = Node.PROCESS_MODE_INHERIT
		visible = true
		for n in _parked_layers:
			if is_instance_valid(n):
				n.visible = true
		_parked_layers.clear()
		RenderingServer.set_default_clear_color(BG[int(st["act"]) - 1])
		$Player/Camera.make_current()
		player.can_move = true
		player.refresh_loadout()
		if _portal != null and is_instance_valid(_portal):
			_portal.queue_free()      # 돌아오면 포탈은 닫힌다
		_portal = null
		_say_banner("던전으로 복귀", Color(0.5, 0.8, 1.0), 1.2)
		Game.test("portal_return", "살아 있는 적 %d · 쓴 제단 %d" % [_alive().size(), _shrines.filter(func(s) -> bool: return s["used"]).size()])
		for id in _portal_ids:      # 다녀오는 사이 사라진 적이 있으면 무엇인지 찍는다(자동 테스트용)
			var gone = _portal_ids[id]
			if not is_instance_valid(gone):
				Game.test("portal_lost", "노드가 지워짐")
			elif gone.hp <= 0.0:
				Game.test("portal_lost", "%s 체력 %.0f 상태 %s" % [gone.display_name, gone.hp, gone.get("_state")])
		_portal_ids.clear()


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
	if not _shrine.is_empty():
		_shrine["used"] = true
		_shrine["node"].modulate = Color(0.45, 0.45, 0.5)      # 쓴 제단은 빛을 잃는다
		for li in _lights:
			if li["node"] == _shrine["light"]:
				li["e"] = 0.0
		_shrine = {}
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
	var first: bool = not Game.cleared.has(st["id"]) and not Game.run.get("arena_side", false)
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
		xp = int(round((int(st["xp_reward"]["clear"]) + int(st["xp_reward"]["per_kill"]) * (kills + int(Game.run.get("bonus_kills", 0)))) * (1.0 + bonus) * (1.0 + Game.gear("xp_gain"))))
	var lv := Game.level
	var ups := Game.add_xp(xp)
	lines.append(["경험치   +%d%s" % [xp, ("   레벨 업! Lv.%d → Lv.%d" % [lv, Game.level]) if ups > 0 else ("   (Lv.%d  %d / %d)" % [Game.level, Game.xp, Game.xp_to_next()])], Color(0.7, 1.0, 0.6)])
	var gold := int(round((20.0 + float(st["recommended_power"]) * 0.15 + _gold_found) * (1.0 + bonus) * (1.0 + Game.gear("gold_gain"))))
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
	if not ranch and not Game.run.get("arena_side", false):      # 사냥터에서 들른 비룡 둥지는 막 최종 보스 클리어로 치지 않는다
		Game.cleared[st["id"]] = int(Game.cleared.get(st["id"], 0)) + 1
	Game.test("result", "clear %s %s time %.1f hits %d power %d" % [st["id"], Game.weapon_class, _t + float(Game.run.get("time", 0.0)), int(Game.run.get("hits", 0)), Game.combat_power()])
	var bounty_done: Array = Game.on_stage_clear() if not ranch else []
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
	_result_panel("%s  %s %s" % ["목장 정복!" if ranch else "던전 정복!", _stage_code(), st["name"]], Game.GOLD, lines)
	Game.snap("result", 0.5)


func _on_player_died() -> void:
	Game.test("result", "dead %s %s time %.1f hits %d power %d" % [st["id"], Game.weapon_class, _t + float(Game.run.get("time", 0.0)), int(Game.run.get("hits", 0)), Game.combat_power()])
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
	dim.color = Color(0.32, 0.24, 0.16, 0.4)      # 밝은 테마: 따뜻한 옅은 베일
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
	title.position = Vector2(212, 5)      # 왼쪽 위는 프로필 카드(PlayerHud)
	hud.add_child(title)
	_title_l = title
	_info_l = Game.label("", 12, Color(0.72, 0.9, 1.0))
	_info_l.position = Vector2(212, 19)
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
	for old in [back, _hp_fill, _shield_fill, _hp_l]:      # 예전 체력 바: 값은 계속 맞추되 보이지 않는다(프로필 카드가 대신)
		old.visible = false

	_bless_l = Game.label("", 12, Color(0.6, 0.95, 1.0))
	_bless_l.position = Vector2(440, 132)
	_bless_l.size = Vector2(192, 0)
	_bless_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(_bless_l)
	_refresh_bless_list()

	var row := HBoxContainer.new()
	_slot_row = row
	row.position = Vector2(8, 318)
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

	_prompt_l = Game.label("", 12, Color(1.0, 0.95, 0.7))
	_prompt_l.size = Vector2(640, 16)
	_prompt_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_l.position = Vector2(0, 262)
	_prompt_l.visible = false
	hud.add_child(_prompt_l)
	var keys := Game.label("T 귀환 포탈 · Tab 지도 · C 캐릭터", 12, Color(1, 1, 1, 0.55))
	keys.position = Vector2(8, 302)
	hud.add_child(keys)
	_keys_l = keys
	phud = PlayerHud.new()
	phud.player = player      # 프로필 카드(고양이 얼굴·체력·자원·골드)
	phud.log_bottom = 300.0
	phud.extra_gold = func() -> int: return _gold_found
	hud.add_child(phud)
	phud.open_character.connect(open_character)

	_banner = Game.label("", 16, Color.WHITE)
	_banner.add_theme_font_override("font", Game.BOLD)
	_banner.size = Vector2(640, 22)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.position = Vector2(0, 110)
	_banner.modulate.a = 0.0
	hud.add_child(_banner)


## 화면 위·아래에 붉은 반투명 WARNING! 띠가 1.6초 동안 흘러가고 경고음이 울린다(막 최종 보스·네임드 비룡)
func warning(who: String) -> Control:
	var box := WarningBand.make(hud)
	Sfx.play("warning", 1.0, 0.5)
	Game.test("warning", who)
	return box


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
	_info_l.text = "구역 %d/%d · 처치 %d · 남은 제단 %d" % [done, total, Game.run["kills"], _shrines.filter(func(s) -> bool: return not s["used"]).size()]
	if ranch:
		_info_l.text = "남은 황금 수호자 %d" % _ranch_left
	# 신단 버프: 남은 시간을 줄이고 화면에 적는다
	var buffs: Dictionary = Game.run.get("buffs", {})
	var on: Array = []
	for id in buffs.keys():
		if state == "play":
			buffs[id] = float(buffs[id]) - get_process_delta_time()
		if float(buffs[id]) <= 0.0:
			buffs.erase(id)
			Game.test("buff_end", id)
		else:
			on.append("%s %d초" % [Game.buff_def(id).get("name", id), int(ceil(float(buffs[id])))])
	if _buff_l == null:
		_buff_l = Game.label("", 12, Color(1.0, 0.9, 0.55))
		_buff_l.position = Vector2(8, 52)
		hud.add_child(_buff_l)
	_buff_l.text = "  ·  ".join(on)
	_slot_l[0].text = Game.weapon_slots_text() + "   좌클릭 " + Game.weapon()["basic_attack"]["name"]
	var skill := Game.skill_def()
	if player.skill_charges > 0:
		_slot_l[1].text = "우클릭 %s%s" % [skill["name"], (" x%d" % player.skill_charges) if Game.skill_max_charges() > 1 else ""]
		_slot_l[1].modulate = Color(1, 0.92, 0.55)
	else:
		_slot_l[1].text = "우클릭 %s  %.1f" % [skill["name"], player.skill_cd]
		_slot_l[1].modulate = Color(0.55, 0.55, 0.62)
	_slot_l[2].text = "Space 대시" + ("  %.1f" % player.dash_cd if player.dash_cd > 0.0 else "") + ("  ·  질주" if player.sprinting else "")
	_slot_l[2].modulate = Color(0.55, 0.55, 0.62) if player.dash_cd > 0.0 else Color(0.6, 0.95, 1.0)
	if _boss_box.visible:
		var hp := 0.0
		var cap := 0.0
		for b in _bar:
			if is_instance_valid(b):
				hp += maxf(b.hp, 0.0)
				cap += b.max_hp
		_boss_fill.size.x = 258.0 * clampf(hp / maxf(cap, 1.0), 0.0, 1.0)


# ---------------------------------------------------------------- 매 프레임
func _process(delta: float) -> void:
	_t += delta
	if _gold_burst > 0:
		_gold_burst_t -= delta
		if _gold_burst_t <= 0.0:
			player._say("+%s G" % Game.big(_gold_burst), Game.GOLD)
			Game.feed.emit("골드 +%s" % Game.big(_gold_burst), Game.GOLD)
			_gold_burst = 0
	_update_hud()
	_update_lights(delta)
	_near = ""
	if state == "play":
		var p := player.global_position
		for room in rooms:
			if room["rect"].has_point(p):
				_cur = room["index"]
		for sh in _shrines:
			if not sh["used"] and p.distance_to(sh["pos"]) < 40.0:
				_near = "shrine"
				_near_shrine = sh
		if _near == "":
			var best_d := 40.0
			for sp in _spots:
				if sp.usable() and p.distance_to(sp.position) < best_d:
					best_d = p.distance_to(sp.position)
					_near = "spot"
					_near_spot = sp
		if _near == "" and _portal != null and is_instance_valid(_portal) and p.distance_to(_portal.position) < 30.0:
			_near = "portal"
		if not _lair.is_empty() and not _lair_awake and _lair["state"] == "fight":
			var hurt2 := false
			for b2 in _lair["dragons"]:
				if is_instance_valid(b2) and b2.hp < b2.max_hp:
					hurt2 = true
			if hurt2 or _lair["rect"].grow(-24.0).has_point(p):
				_wake_lair()
		if not _boss_awake and not _boss_room.is_empty() and _boss_room["state"] == "fight":
			var hurt := false
			for b in _bosses:
				if is_instance_valid(b) and b.hp < b.max_hp:
					hurt = true
			if hurt or _boss_room["rect"].grow(-24.0).has_point(p):
				_wake_boss()
		if _chest != null and not _chest_open and state == "play" and p.distance_to(_chest.position) < 26.0:
			_open_chest()
		_map_t -= delta
		if _map_t <= 0.0:
			_map_t = 0.12
			_reveal(p)
	_prompt_l.visible = _near != ""
	if _near == "shrine":
		_prompt_l.text = "[E] 타로 제단 — 축복을 고른다"
	elif _near == "spot":
		_prompt_l.text = _spot_prompt(_near_spot)
	elif _near == "portal":
		_prompt_l.text = "[E] 귀환 포탈 — 에테르 광장으로 (던전은 그대로 남는다)"
	_auto(delta)
	_auto_avoid()


# ---------------------------------------------------------------- 지도 (미니맵·Tab 전체 지도가 같이 쓴다)
## 16px = 1픽셀 지도를 만든다. _map_full은 전체, _map_seen은 플레이어가 지나가며 밝힌 부분
func _build_map() -> void:
	var w := _nav.region.size.x
	var h := _nav.region.size.y
	_map_full = Image.create(w, h, false, Image.FORMAT_RGBA8)
	_map_seen = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var floor_c := Color(0.62, 0.57, 0.46)
	var hall_c := Color(0.5, 0.47, 0.4)
	var block_c := Color(0.3, 0.27, 0.24)
	var wall_c := Color(0.16, 0.14, 0.13)
	var corridor: Dictionary = layout.get("corridor", {})
	for y in h:
		for x in w:
			var wp := _org + (Vector2(x, y) + Vector2(0.5, 0.5)) * NAV
			var c := Vector2i((wp / CELL).floor())
			if layout["cells"].has(c):
				var blocked := false
				if not corridor.has(c):
					var gx := int((wp.x - _org.x) / MG)
					var gy := int((wp.y - _org.y) / MG)
					blocked = _mgrid[gy * _gw + gx] == 1 and not _near_wall(wp)
				_map_full.set_pixel(x, y, block_c if blocked else (hall_c if corridor.has(c) else floor_c))
			elif _wall_cells.has(c):
				# 바닥과 맞닿은 벽 테두리 한 줄만 그린다
				for o in [Vector2(NAV, 0), Vector2(-NAV, 0), Vector2(0, NAV), Vector2(0, -NAV)]:
					if layout["cells"].has(Vector2i(((wp + o) / CELL).floor())):
						_map_full.set_pixel(x, y, wall_c)
						break
	if Game.dev.has("revealall"):
		_map_seen.copy_from(_map_full)
	_map_tex = ImageTexture.create_from_image(_map_seen)
	_minimap = Minimap.new()
	_minimap.dungeon = self
	hud.add_child(_minimap)


func _near_wall(wp: Vector2) -> bool:
	for o in [Vector2(14, 0), Vector2(-14, 0), Vector2(0, 14), Vector2(0, -14)]:
		if wall_at(wp + o):
			return true
	return false


## 플레이어 주변 시야 반경만큼 안개를 걷는다
func _reveal(p: Vector2) -> void:
	var c := Vector2i(((p - _org) / NAV).floor())
	var r := 11
	var changed := false
	for y in range(maxi(0, c.y - r), mini(_map_full.get_height(), c.y + r + 1)):
		for x in range(maxi(0, c.x - r), mini(_map_full.get_width(), c.x + r + 1)):
			if (x - c.x) * (x - c.x) + (y - c.y) * (y - c.y) <= r * r and _map_seen.get_pixel(x, y).a == 0.0:
				var col := _map_full.get_pixel(x, y)
				if col.a > 0.0:
					_map_seen.set_pixel(x, y, col)
					changed = true
	if changed:
		_map_tex.update(_map_seen)


func _admin_test() -> void:
	await get_tree().create_timer(1.0).timeout
	Game.toggle_admin()
	await get_tree().create_timer(0.2).timeout
	var ad: AdminPanel = Game.admin
	if ad == null:
		return
	var seen0 := seen_ratio()
	Game.test("admintest_reveal", "%s · 밝혀진 비율 %.2f → %.2f" % [ad.reveal_map(), seen0, seen_ratio()])
	Game.test("admintest_gate", ad.summon_ranch_gate())
	Game.test("admintest_gate2", ad.summon_ranch_gate())
	ad.close()
	if ranch:
		Game.dev.erase("admintest")
		return
	await get_tree().create_timer(1.0).timeout
	var gates := get_tree().get_nodes_in_group("ranch_gate")
	if not gates.is_empty():
		player.global_position = gates[0].global_position      # 차원문 안으로 들어선다
		Game.test("admintest_enter", "플레이어 → 차원문")


## 관리자: 이 층의 모든 방·복도·비밀방·신단·보스방을 미니맵과 Tab 지도에 공개. 새로 밝힌 픽셀 수
func reveal_all() -> int:
	var before := 0
	for y in _map_seen.get_height():
		for x in _map_seen.get_width():
			if _map_seen.get_pixel(x, y).a > 0.0:
				before += 1
	_map_seen.copy_from(_map_full)
	_map_tex.update(_map_seen)
	var total := 0
	for y in _map_full.get_height():
		for x in _map_full.get_width():
			if _map_full.get_pixel(x, y).a > 0.0:
				total += 1
	Game.test("map_reveal_all", "%d → %d 픽셀" % [before, total])
	return total - before


func map_px(world: Vector2) -> Vector2:
	return (world - _org) / NAV


func map_seen(world: Vector2) -> bool:
	var c := Vector2i(map_px(world).floor())
	return c.x >= 0 and c.y >= 0 and c.x < _map_seen.get_width() and c.y < _map_seen.get_height() and _map_seen.get_pixel(c.x, c.y).a > 0.0


func seen_ratio() -> float:
	var total := 0
	var seen := 0
	for y in _map_full.get_height():
		for x in _map_full.get_width():
			if _map_full.get_pixel(x, y).a > 0.0:
				total += 1
				if _map_seen.get_pixel(x, y).a > 0.0:
					seen += 1
	return float(seen) / maxf(1.0, total)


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


func _warp_arrive(target: String) -> void:
	var dest: Dictionary = {}
	if target.begins_with("lair_"):
		dest = _lair
	elif target != "ranch":
		for room in rooms:
			if room["kind"] == "boss" or room["kind"] == "stairs":
				dest = room
	if not dest.is_empty():
		var door := (Vector2(dest["doors"][0]) + Vector2(0.5, 0.5)) * CELL
		var inside: Vector2 = dest["rect"].get_center()
		player.global_position = door + (inside - door).normalized() * 30.0
	for pt in pets:
		pt.snap()
	Game.test("warp_arrived", "%s 방 %s 펫 거리 %.0f" % [target, String(dest.get("kind", "ranch")), pet.global_position.distance_to(player.global_position) if pet != null else -1.0])


## 캐릭터 창(C). 던전에서는 여는 동안 시간이 멈춘다(창만 움직인다)
func open_character() -> CharacterUI:
	if _char_ui != null or state != "play" or parked:
		return _char_ui
	Sfx.play("ui")
	_char_ui = CharacterUI.new()
	_char_ui.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	add_child(_char_ui)
	_char_ui.closed.connect(func() -> void:
		_char_ui.queue_free()
		_char_ui = null
		get_tree().paused = false
		player.hp = minf(player.hp, Game.max_hp())
		player.res = minf(player.res, player._res_max()))
	return _char_ui


func _unhandled_input(e: InputEvent) -> void:
	if parked:
		return
	if state == "bless" and e is InputEventKey and e.pressed and not e.echo:
		var i: int = e.physical_keycode - KEY_1
		if i >= 0 and i < _offer.size():
			_pick(i)
	elif state == "result" or state == "dead":
		var click: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
		var enter: bool = e is InputEventKey and e.pressed and (e.physical_keycode == KEY_ENTER or e.physical_keycode == KEY_KP_ENTER)
		if click or enter or e.is_action_pressed("interact"):
			_leave()
	elif state == "play":
		if e.is_action_pressed("interact"):
			if _near == "shrine":
				_use_shrine(_near_shrine)
			elif _near == "spot":
				_use_spot(_near_spot)
			elif _near == "portal":
				Game.portal_to_town(self)
		elif e is InputEventKey and e.pressed and not e.echo:
			if e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_3:      # 1 대검 · 2 활 · 3 지팡이
				if Game.switch_class(Game.WEAPON_KEYS[e.physical_keycode - KEY_1]):
					Sfx.play("ui")
					player.refresh_loadout()
				else:
					Sfx.play("deny")
			elif e.physical_keycode == KEY_T:
				_open_portal()
			elif e.physical_keycode == KEY_C:
				open_character()
			elif e.physical_keycode == KEY_TAB:
				_minimap.overlay = not _minimap.overlay
				Sfx.play("ui")


# ---------------------------------------------------------------- 자동 테스트(--autoplay): 스스로 싸우고 다음 방으로 간다
## 봇이 고른 방향으로 한 걸음 가면 독·용암에 들어가게 될 때, 좌우로 비켜 가는 방향으로 바꾸거나 멈춘다(지금 장판 밖에 있을 때만).
## 사람은 장판을 보고 돌아가지만 봇의 길찾기는 장판을 모른다. --nododge 면 끈다
func _auto_avoid() -> void:
	if not Game.dev.has("autoplay") or Game.dev.has("nododge") or player.auto_move == Vector2.ZERO or _avoid_off > 0.0:
		return
	var p := player.global_position
	if _in_hazard(p):
		return      # 이미 안에 있으면 _auto가 빠져나오는 방향을 줬다
	for turn in [0.0, 0.7, -0.7, 1.4, -1.4, 2.2, -2.2]:
		var dir: Vector2 = player.auto_move.rotated(turn)
		if not _in_hazard(p + dir * 14.0) and not _in_hazard(p + dir * 28.0):
			player.auto_move = dir
			return
	player.auto_move = Vector2.ZERO


func _in_hazard(p: Vector2) -> bool:
	for hz in hazards.get_children():
		if hz is Hazard and hz.escape_dir(p) != Vector2.ZERO:
			return true
	return false


func _auto(delta: float) -> void:
	if not Game.dev.has("autoplay") or parked:
		return
	player.auto_move = Vector2.ZERO
	var p := player.global_position
	if state == "leaving":
		return
	if state == "bless":
		if _t > _card_ready + 0.5 and not Game.dev.has("holdbless"):
			_pick(int(Game.dev.get("pick", "0")) % _offer.size())
		return
	if state == "result" or state == "dead":
		if _t > _card_ready + 1.0:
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
	# 독 웅덩이·용암·가시 위에 서 있으면 먼저 걸어 나온다(사람이라면 보고 피한다. --nododge 면 그대로 서 있는다).
	# 주우러 가는 장비가 장판 안에 떨어졌을 때처럼 피하다가 제자리에 묶이면 잠깐 피하기를 끄고 그냥 지나간다(_avoid_off)
	_avoid_off = maxf(0.0, _avoid_off - delta)
	_stall_t += delta
	if _stall_t >= 3.0:
		# 싸우는 중(근처에 적)에는 제자리에 서 있는 게 정상이라 세지 않는다
		if p.distance_to(_stall_from) < 24.0 and state == "play" and player._nearest_enemy(player.center(), 260.0) == null:
			_avoid_off = 3.0
			Game.test("auto_unstick", "(%.0f, %.0f)" % [p.x, p.y])
		_stall_t = 0.0
		_stall_from = p
	if not Game.dev.has("nododge") and _avoid_off <= 0.0:
		for hz in hazards.get_children():
			if hz is Hazard:
				var out: Vector2 = hz.escape_dir(p)
				if out != Vector2.ZERO:
					player.auto_move = out
					return
	# 싸울 상대: 깨어난 적이 먼저, 없으면 보스 방 밖의 가장 가까운 적
	var target: Monster = null
	var best := INF
	var awake_n := 0
	var boss_i := -1 if _boss_room.is_empty() else int(_boss_room["index"])
	var lair_i := -1 if _lair.is_empty() else int(_lair["index"])
	for m in _alive():
		var dm: float = m.global_position.distance_to(p)
		if int(m.get_meta("room", -1)) == lair_i and not m.awake:
			if not Game.dev.has("lair"):      # 비룡 둥지는 선택 콘텐츠: --lair 를 줘야 들어간다
				continue
			dm += 50000.0
		if m.awake:
			awake_n += 1
			dm -= 100000.0
		elif int(m.get_meta("room", -1)) == boss_i:
			dm += 100000.0      # 보스 방은 제단을 다 쓴 뒤 마지막에
		if dm < best:
			best = dm
			target = m
	# --portaltest : 한 번, 주변이 조용할 때 포탈을 열어 마을에 다녀온다
	# --portalfight : 깨어난 적 2마리 이상과 싸우는 도중에 다녀온다(사람이 실제로 하는 경우)
	var portal_now := awake_n == 0 if not Game.dev.has("portalfight") else awake_n >= 2
	if (Game.dev.has("portaltest") or Game.dev.has("portalfight")) and not _auto_portal and portal_now and _t > 5.0 and int(Game.run["kills"]) >= 3:
		_auto_portal = true
		_open_portal()
		_portal_ids.clear()
		for m in _alive():
			_portal_ids[m.get_instance_id()] = m
		Game.test("portal_before", "살아 있는 적 %d · 쓴 제단 %d · 지도 %.3f" % [_alive().size(), _shrines.filter(func(s) -> bool: return s["used"]).size(), seen_ratio()])
		Game.portal_to_town(self)
		return
	var goal := Vector2.INF
	if awake_n == 0:
		for sh in _shrines:      # 조용하면 안 쓴 제단부터 들른다
			if not sh["used"] and (goal == Vector2.INF or p.distance_to(sh["pos"]) < p.distance_to(goal)):
				goal = sh["pos"] + Vector2(0, 26)
				if p.distance_to(sh["pos"]) < 38.0:
					_use_shrine(sh)
					return
	if awake_n == 0 and goal == Vector2.INF:
		# 조용하면 신단·샘·보물 상자·피의 석상을 쓰고, 바닥에 남은 장비를 줍는다
		for sp in _spots:
			if not sp.usable() or sp.kind == "stairs" or sp.kind == "exit":
				continue
			if sp.kind == "fountain" and player.hp > Game.max_hp() * 0.75:
				continue
			if sp.kind == "blood" and Game.dev.has("noblood"):
				continue
			if goal == Vector2.INF or p.distance_to(sp.position) < p.distance_to(goal):
				goal = sp.position + Vector2(0, 22)
				if p.distance_to(sp.position) < 36.0:
					_use_spot(sp)
					return
		if goal == Vector2.INF:
			for dr in get_tree().get_nodes_in_group("drops"):
				if dr is FieldDrop and dr.heavy() and dr.landed() and (goal == Vector2.INF or p.distance_to(dr.global_position) < p.distance_to(goal)):
					goal = dr.global_position
	if goal == Vector2.INF and target != null:
		var real: float = target.global_position.distance_to(p)
		var to: Vector2 = route(p, target.global_position) - p
		if Game.weapon_class == "bow" or Game.weapon_class == "staff":
			if real > 150.0 or not _nav_clear(p, target.global_position):
				player.auto_move = to.normalized()
			elif real < 90.0:
				player.auto_move = (-to).rotated(0.6).normalized()
		elif real > target.hit_radius + 18.0:
			player.auto_move = to.normalized()
		return
	if goal == Vector2.INF and _chest != null:
		goal = _chest.position
	if goal == Vector2.INF:      # 할 일이 끝났다: 계단으로 내려가거나 귀환 차원문을 탄다
		for sp in _spots:
			if sp.usable() and (sp.kind == "stairs" or sp.kind == "exit"):
				goal = sp.position
				if p.distance_to(sp.position) < 30.0:
					_use_spot(sp)
					return
	if goal != Vector2.INF and p.distance_to(goal) > 4.0:
		player.auto_move = (route(p, goal) - p).normalized()
