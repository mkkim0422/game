class_name Pet
extends Node2D
## 수호 펫 한 마리. 마을과 던전이 각자 하나씩 만들고, Game.pet(데리고 다니는 펫 id)이 바뀌면 모습이 바로 바뀐다.
## 물리 몸이 없는 Node2D라 충돌이 전혀 없다(벽·적·플레이어를 밀지 않는다). 주인과 snap_dist보다 멀어지면(포탈·층 이동) 곧바로 옆에 나타난다.
##
## 그림: 글자 지도(ART)를 픽셀로 찍고, 같은 지도에서 프레임을 절차적으로 만든다.
##   지상형(강아지·송아지) — idle 2(숨쉬기) · run 2(다리 교차) · cast 1(고개 들기)
##   공중형(요정·비룡)     — idle/run 4(날개 위·가운데·아래·가운데) · cast 1(고개 젖히기)
##   땅에 붙은 그림자와 몸(Body, 높이 z만큼 위로)이 나뉘어 있어 깡총 뛰기·부유가 입체로 보인다.
## 진화: Lv.1~2 아기(1.0배) · Lv.3~4 1.12배 + 빛나는 눈 + 원소 궤적 입자 · Lv.5 1.22배 + 황금 왕관(비룡은 원소 뿔) + 발밑 회전 오라 링
##
## 행동:
##   강아지 — 떨어진 골드·재료로 직접 달려가 깡총 뛰며 물어 온다(2.5초 넘게 걸리거나 주인과 320px 넘게 벌어지면 곧바로 복귀).
##            적이 주인 110px 안에 오면(5초마다) 앞장서 뛰어오르며 "!"와 붉은 음파 고리 — 밀어내고 0.4초 경직
##   송아지 — 뒤뚱뒤뚱 걸으며 금가루를 남기고, 6초마다 몸을 털어 황금 자석 파동으로 멀리 있는 전리품까지 끌어당긴다
##   요정   — 별가루 꼬리(Line2D). 주인 HP 80% 이하면(6초마다) 머리 위로 날아가 한 바퀴 돈 뒤 치유 빛기둥(최대 HP 6%·독 해제)
##   비룡   — 주인 주위를 선회하며 불티/서리 입자. 2.8초마다 고개를 젖혀 원소 구슬을 모으고(0.15초) 화염탄/서리 브레스, 반동으로 살짝 밀린다
## 모든 펫은 주인 근처의 골드·재료를 끌어당긴다(자석 루팅).

const ART := {
	"dog": [
		"...........oo.",
		"..........oBBo",
		"..........oBkB",
		".o.......oBBBn",
		"oBo.....oBBBo.",
		".oBoooooBBBo..",
		"..oBBBBBBBBo..",
		"..oBWWWWWBBo..",
		"..oBo.oBooBo..",
		"..oo..oo..oo.."],
	"calf": [
		"..h........h..",
		"..hoo....ooh..",
		"...oBBooBBo...",
		"...oBkBBkBo...",
		"...oBBBBBBo...",
		"....oppppo....",
		"...ooBBBBoo...",
		"..oBBBWWBBBo..",
		"..oBBBWWBBBo..",
		"..oBo.oo.oBo..",
		"..oo......oo.."],
	"fairy": [
		".....yyyy.....",
		"....yssssy....",
		"....skssks....",
		".ww..ssss..ww.",
		"wWww.gggg.wwWw",
		"wWWwggggggwWWw",
		".wwwggggggwww.",
		"....gggggg....",
		".....s..s....."],
	"drake": [
		"......oo......",
		".....oBBo..o..",
		"ww..oBkBBooBo.",
		"wWw.oBBBBBBo..",
		"wWWwoyyBBo....",
		".wWoyyyBBBo...",
		"..ooyyyBBBBo..",
		"...oyyBBBBoBo.",
		"...oBo.oBo.oBo",
		"...oo..oo...oo"],
}
const PAL := {
	"dog": {"o": "3a2414", "B": "b07840", "W": "f0e0c0", "k": "111111", "n": "222222"},
	"calf": {"o": "5a3a08", "B": "f2c94c", "W": "fff3c0", "h": "eeeeee", "k": "111111", "p": "f0a0a0"},
	"fairy": {"y": "ffe680", "s": "ffd9c0", "k": "333366", "g": "7ef0b0", "w": "bfe8ff", "W": "ffffff"},
	"drake_red": {"o": "4a1008", "B": "e0503a", "k": "ffe060", "y": "ffd060", "w": "ff9a6a", "W": "ffd0b0"},
	"drake_blue": {"o": "08244a", "B": "4aa8f0", "k": "ffffff", "y": "c8f0ff", "w": "8ad8ff", "W": "e0f6ff"},
}
const AURA := {"dog": Color(1.0, 0.8, 0.45), "calf": Color(1.0, 0.86, 0.3), "fairy": Color(0.5, 1.0, 0.75),
	"drake_red": Color(1.0, 0.45, 0.25), "drake_blue": Color(0.45, 0.8, 1.0)}
const FETCH_ALL := ["gold", "material", "scroll", "rune", "key", "cosmetic", "chest", "gear", "potion"]
const FETCH := ["gold", "material"]
const EVOLVE := [1.0, 1.0, 1.0, 1.12, 1.12, 1.22]      # 레벨별 몸집(Lv.1~2 아기, 3~4 성장, 5 각성)

static var _cache: Dictionary = {}        # "id" -> 첫 프레임(UI 아이콘)
static var _frame_cache: Dictionary = {}  # "id" -> {anim: [Texture2D]}

var player: Node2D
var dungeon: Node = null       # 던전(DungeonRun)이면 싸운다. 마을이면 따라다니기만 한다
var fixed := ""                # 전원 출격 부대의 한 자리: 이 종류로 고정(Game.pet과 상관없다). 비어 있으면 예전처럼 Game.pet을 따른다
var kind := ""
var level := 0
var _body: Node2D              # 높이(z)만큼 위로 올라가는 몸
var _sprite: Sprite2D
var _deco: Node2D              # 눈빛·왕관·뿔·구슬·말풍선(몸 위에 그린다)
var _trail: Line2D             # 요정 별가루 꼬리
var _frames: Dictionary = {}
var anim := "idle"
var frame := 0
var frames_seen: Dictionary = {}   # 애니메이션별로 실제로 보여 준 프레임 번호(자가 검사용)
var _anim_t := 0.0
var z := 0.0                   # 높이(양수 = 위로)
var _hop_t := -1.0             # 깡총 뛰기 진행(초), -1이면 안 뜀
var _hop_h := 8.0
var _cd := 1.5
var _wave_cd := 3.0
var _loot_t := 0.0
var _t := 0.0
var _face := 1.0
var _vel := Vector2.ZERO
var _shots: Array = []         # 붉은 비룡의 화염탄 {pos, target, at}
var _parts: Array = []         # 입자 {pos(월드), vel, t, life, color, size}
var _part_t := 0.0
var casts := 0                 # 고유 능력을 쓴 횟수(자가 검사용)
var fetches := 0               # 강아지가 직접 물어 온 횟수
var fetch_timeouts := 0        # 2.5초·320px 안전장치로 포기하고 돌아온 횟수
var waves := 0                 # 송아지 황금 파동 횟수
var state := "follow"          # follow · fetch · return · bark · heal_fly · heal_spin · windup · shake
var _st_t := 0.0
var _fetch: FieldDrop = null
var _target: Monster = null
var _bubble_t := 0.0
var _spin_a := 0.0
var _recoil := Vector2.ZERO


## UI 아이콘(첫 프레임)
static func texture(id: String) -> Texture2D:
	if not _cache.has(id):
		_cache[id] = frames(id)["idle"][0]
	return _cache[id]


static func _art(id: String) -> Array:
	return ART["drake" if id.begins_with("drake") else id]


static func _is_air_id(id: String) -> bool:
	return id == "fairy" or id.begins_with("drake")


## 글자 지도 한 장 → 텍스처. move(x, y, ch) -> Vector2i 로 각 픽셀을 옮겨 프레임을 만든다
static func _paint(id: String, move: Callable) -> Texture2D:
	var art := _art(id)
	var pal: Dictionary = PAL[id]
	var w := 0
	for row in art:
		w = maxi(w, String(row).length())
	var img := Image.create(w + 2, art.size() + 2, false, Image.FORMAT_RGBA8)      # 사방 1px 여유(프레임 이동용)
	for y in art.size():
		var row: String = art[y]
		for x in row.length():
			var ch := row[x]
			if not pal.has(ch):
				continue
			var c := Color(String(pal[ch]))
			if ch == "w" and id == "fairy":
				c.a = 0.75
			var to: Vector2i = move.call(x, y, ch)
			var px := to.x + 1
			var py := to.y + 1
			if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
				img.set_pixel(px, py, pop(c))
	_outline(img)
	return ImageTexture.create_from_image(img)


## 밝은 필드용 색 보정: 채도를 올리고 어두운 곳을 살짝 들되 0.95를 넘지 않는다(HDR 글로우 임계 1.05)
static func pop(c: Color) -> Color:
	if c.v < 0.14:      # 원래 외곽선·눈은 그대로
		return c
	var out := Color.from_hsv(c.h, clampf(c.s * 1.2 + 0.04, 0.0, 1.0), clampf(0.08 + c.v * 0.96, 0.0, 0.95), c.a)
	return Color(minf(out.r, 0.95), minf(out.g, 0.95), minf(out.b, 0.95), out.a)


## 둘레 1px 진한 자주빛 외곽선(밝은 바닥 위에서 윤곽이 또렷하게)
static func _outline(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var add: Array = []
	for y in h:
		for x in w:
			if img.get_pixel(x, y).a > 0.1:
				continue
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + o
				if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and img.get_pixelv(q).a > 0.5:
					add.append(Vector2i(x, y))
					break
	for p2 in add:
		img.set_pixelv(p2, Color(0.21, 0.13, 0.16))


static func _same(x: int, y: int, _c: String) -> Vector2i:
	return Vector2i(x, y)


## 펫 하나의 모든 프레임(한 번만 만들어 둔다)
static func frames(id: String) -> Dictionary:
	if _frame_cache.has(id):
		return _frame_cache[id]
	var art := _art(id)
	var h := art.size()
	var w := String(art[0]).length()
	var out := {}
	if _is_air_id(id):
		# 날갯짓: 날개 픽셀(w·W)만 위·가운데·아래·가운데로
		var up := func(x: int, y: int, c: String) -> Vector2i: return Vector2i(x, y - (1 if (c == "w" or c == "W") else 0))
		var down := func(x: int, y: int, c: String) -> Vector2i: return Vector2i(x, y + (1 if (c == "w" or c == "W") else 0))
		var mid := _paint(id, _same)
		out["idle"] = [_paint(id, up), mid, _paint(id, down), mid]
		out["run"] = out["idle"]
		# 시전: 머리(위쪽 절반)를 뒤로 1px 젖히고 날개는 위로
		out["cast"] = [_paint(id, func(x: int, y: int, c: String) -> Vector2i:
			if c == "w" or c == "W":
				return Vector2i(x, y - 1)
			return Vector2i(x - (1 if y < h / 2 else 0), y - (1 if y < h / 2 else 0)))]
	else:
		# 숨쉬기: 귀·다리를 뺀 몸이 1px 내려앉는다
		out["idle"] = [_paint(id, _same), _paint(id, func(x: int, y: int, _c: String) -> Vector2i: return Vector2i(x, y + (1 if (y < h - 2 and y > 1) else 0)))]
		# 달리기: 아래 2줄(다리)의 앞·뒷다리가 엇갈린다
		var legs_a := func(x: int, y: int, _c: String) -> Vector2i: return Vector2i(x + ((1 if x < w / 2 else -1) if y >= h - 2 else 0), y)
		var legs_b := func(x: int, y: int, _c: String) -> Vector2i: return Vector2i(x + ((-1 if x < w / 2 else 1) if y >= h - 2 else 0), y)
		out["run"] = [_paint(id, legs_a), _paint(id, legs_b)]
		# 시전(짖기·털기): 위 절반이 1px 들린다
		out["cast"] = [_paint(id, func(x: int, y: int, _c: String) -> Vector2i: return Vector2i(x, y - (1 if y < h / 2 else 0)))]
	_frame_cache[id] = out
	return out


## 눈(k) 픽셀 위치들(텍스처 왼쪽 위 기준, 여유 1px 포함)
static func eyes(id: String) -> Array:
	var out: Array = []
	var art := _art(id)
	for y in art.size():
		var row: String = art[y]
		for x in row.length():
			if row[x] == "k":
				out.append(Vector2(x + 1, y + 1))
	return out


static func make(owner_player: Node2D, dungeon_node: Node = null, kind_id := "") -> Pet:
	var p := Pet.new()
	p.player = owner_player
	p.dungeon = dungeon_node
	p.fixed = kind_id
	return p


## 동행 부대(최대 2마리, Game.pet_team_list)를 만들어 parent에 붙인다. 하나도 없으면 빈 배열.
## 화면이 난잡해지지 않게 2마리로 줄였고, 나머지 펫은 보유 패시브(Game.pet_collection)로만 힘을 보탠다
static func squad(owner_player: Node2D, parent: Node, dungeon_node: Node = null) -> Array:
	var out: Array = []
	for id in Game.pet_team_list():
		if Game.pets_owned.has(id):
			var p := make(owner_player, dungeon_node, String(id))
			parent.add_child(p)
			out.append(p)
	Game.test("pet_squad", "%d마리 %s" % [out.size(), ",".join(out.map(func(q) -> String: return q.kind))])
	return out


func _want() -> String:
	if fixed != "":
		return fixed if Game.pets_owned.has(fixed) else ""
	return Game.pet


func _ready() -> void:
	add_to_group("pets")
	z_index = 0
	_body = Node2D.new()
	_body.name = "Body"
	add_child(_body)
	_sprite = Sprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.offset = Vector2(0, -6)
	_body.add_child(_sprite)
	_deco = Node2D.new()
	_deco.name = "Deco"
	_body.add_child(_deco)
	_deco.draw.connect(_draw_deco)
	_trail = Line2D.new()
	_trail.top_level = true      # 점은 월드 좌표
	_trail.width = 3.0
	_trail.z_index = -1
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.8, 0.95, 0.0))
	g.set_color(1, Color(0.75, 1.0, 0.9, 0.8))
	g.add_point(0.5, Color(0.8, 0.85, 1.0, 0.45))
	_trail.gradient = g
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_trail.material = mat
	add_child(_trail)
	_refresh()
	snap()


func cfg() -> Dictionary:
	return Game.combat["pets"]


func is_air() -> bool:
	return _is_air_id(kind)


## 레벨별 몸집 배율(요정은 원래 조금 작다)
func evolve_scale(lv: int = -1) -> float:
	var l := clampi(lv if lv > 0 else Game.pet_level(kind), 1, 5)
	return float(EVOLVE[l]) * (0.9 if kind == "fairy" else 1.0)


## 진화 단계: 1 아기 · 2 성장(Lv.3~4) · 3 각성(Lv.5)
func stage() -> int:
	var lv := Game.pet_level(kind)
	return 3 if lv >= 5 else (2 if lv >= 3 else 1)


## 주인 옆 자리. 지상형은 주인이 바라보는 반대쪽 뒤, 요정은 8자 부유, 비룡은 주인 주위 선회.
## 전원 출격 대형: 강아지는 뒤 왼쪽, 송아지는 뒤 오른쪽(조금 아래), 요정은 머리 위, 두 비룡은 서로 반대편에서 선회
func home() -> Vector2:
	var side := 1.0 if player.get("facing_left") == true else -1.0
	match kind:
		"fairy":
			if fixed != "":
				return player.global_position + Vector2(sin(_t * 1.6) * 16.0, -30.0 + sin(_t * 3.2) * 5.0)
			return player.global_position + Vector2(side * 18.0 + sin(_t * 1.6) * 14.0, -6.0 + sin(_t * 3.2) * 5.0)
		"drake_red", "drake_blue":
			var a := _t * 1.5 + (PI if kind == "drake_blue" and fixed != "" else 0.0)
			var r := 38.0 if fixed != "" else 30.0
			return player.global_position + Vector2(cos(a) * r, -4.0 + sin(a) * 14.0)
		"calf":
			if fixed != "":
				return player.global_position + Vector2(-side * float(cfg()["follow_dist"]), 12.0)
	return player.global_position + Vector2(side * float(cfg()["follow_dist"]), 2.0)


func snap() -> void:
	if player != null and is_instance_valid(player):
		global_position = home()
		_vel = Vector2.ZERO
		if _fetch != null and is_instance_valid(_fetch):
			_fetch.set_meta("pet_fetch", false)
		_fetch = null
		if state != "follow":
			_set_state("follow")
		if _trail != null:
			_trail.clear_points()


func _refresh() -> void:
	kind = _want()
	visible = kind != ""
	if kind == "":
		return
	level = Game.pet_level(kind)
	_frames = frames(kind)
	_sprite.texture = _frames["idle"][0]
	var s := evolve_scale()
	_sprite.scale = Vector2(s, s)
	frames_seen = {}
	_set_state("follow")


func _set_state(s: String) -> void:
	state = s
	_st_t = 0.0


func _process(delta: float) -> void:
	if kind != _want() or (kind != "" and level != Game.pet_level(kind)):
		_refresh()
		snap()
	if kind == "" or player == null or not is_instance_valid(player):
		return
	_t += delta
	_st_t += delta
	_bubble_t = maxf(0.0, _bubble_t - delta)
	var before := global_position
	_think(delta)
	# 주인과 너무 멀어지면(포탈·층 이동·대시) 곧바로 옆에 나타난다. 물어오는 중에는 320px 안전장치가 먼저 판단한다
	if global_position.distance_to(player.global_position) > (340.0 if state == "fetch" else float(cfg()["snap_dist"])):
		snap()
	_recoil = _recoil.lerp(Vector2.ZERO, minf(1.0, delta * 10.0))
	var moved := (global_position - before) / maxf(delta, 0.001)
	_vel = _vel.lerp(moved, minf(1.0, delta * 12.0))
	if absf(_vel.x) > 8.0:
		_face = signf(_vel.x)
	_animate(delta)
	_loot_t -= delta
	if _loot_t <= 0.0:
		_loot_t = 0.2
		_loot()
	if dungeon != null and player.get("dead") != true and state in ["follow", "return"]:
		_cd -= delta
		if _cd <= 0.0:
			_skill()
	if kind == "calf":
		_wave_cd -= delta
		if _wave_cd <= 0.0 and state == "follow":
			_start_shake()
	_move_shots(delta)
	_tick_parts(delta)
	_update_trail()
	queue_redraw()
	_deco.queue_redraw()


## 상태별 움직임
func _think(delta: float) -> void:
	match state:
		"follow":
			_move_to(home(), delta, 1.0)
			if kind == "dog":
				_look_for_fetch()
		"fetch":
			# 안전장치: 2.5초 넘게 걸리거나 주인과 320px 넘게 벌어지면 즉시 복귀(벽 끼임·미아 방지)
			if _fetch == null or not is_instance_valid(_fetch) or not _fetch.landed():
				_fetch = null
				_set_state("return")
				return
			_move_to(_fetch.global_position, delta, 2.2, 220.0)      # 쪼르르(최고 220px/초)
			if _st_t > 2.5 or global_position.distance_to(player.global_position) > 320.0:
				fetch_timeouts += 1
				Game.test("pet_fetch_timeout", "%.1f초 · 주인과 %.0fpx" % [_st_t, global_position.distance_to(player.global_position)])
				_fetch.set_meta("pet_fetch", false)
				_fetch.set_meta("pet_skip", true)      # 못 가는 곳: 다시 쫓아가지 않는다
				_fetch = null
				_set_state("return")
				return
			if global_position.distance_to(_fetch.global_position) < 10.0:
				_hop(10.0)
				_fetch.pet_pull()      # 물어서 주인에게 날려 보낸다
				fetches += 1
				Game.test("pet_fetch", "%s %.1f초" % [String(_fetch.get("kind")), _st_t])
				_fetch = null
				_set_state("return")
		"return":
			_move_to(home(), delta, 2.0)
			if global_position.distance_to(home()) < 12.0 or _st_t > 2.0:
				_set_state("follow")
		"bark":
			_move_to(home(), delta, 0.5)
			if _st_t > 0.45:
				_set_state("follow")
		"shake":
			if _st_t > 0.45:
				_set_state("follow")
		"heal_fly":
			var head: Vector2 = player.global_position + Vector2(0, -30)
			_move_to(head, delta, 3.0)
			if global_position.distance_to(head) < 6.0 or _st_t > 0.9:
				_spin_a = 0.0
				_set_state("heal_spin")
		"heal_spin":      # 머리 위에서 한 바퀴
			_spin_a += delta * TAU / 0.4
			global_position = player.global_position + Vector2(0, -30) + Vector2(cos(_spin_a), sin(_spin_a) * 0.5) * 10.0
			if _st_t >= 0.4:
				_heal_beam()
				_set_state("follow")
		"windup":         # 비룡: 고개를 젖혀 원소 구슬을 모은다
			_move_to(home(), delta, 0.3)
			if _st_t >= 0.15:
				_fire()
				_set_state("follow")


## 부드럽게 다가간다(가까울수록 느리게)
func _move_to(to: Vector2, delta: float, mult: float, cap := INF) -> void:
	var d := to - global_position
	var speed := minf(maxf(80.0 * mult, d.length() * 6.0), cap)
	global_position += d.normalized() * minf(speed * delta, d.length()) + _recoil * delta * 8.0


func _hop(h: float) -> void:
	_hop_t = 0.0
	_hop_h = h


## 프레임·기울기·높이·입자
func _animate(delta: float) -> void:
	var spd := _vel.length()
	var moving := spd > 20.0
	var want := "cast" if state in ["bark", "windup", "shake", "heal_spin"] else ("run" if moving else "idle")
	if want != anim:
		anim = want
		_anim_t = 0.0
	var list: Array = _frames.get(anim, _frames["idle"])
	var fps := 3.0 if anim == "idle" and not is_air() else (10.0 if is_air() else 6.0 + spd * 0.06)
	_anim_t += delta * fps
	frame = int(_anim_t) % list.size()
	_sprite.texture = list[frame]
	if not frames_seen.has(anim):
		frames_seen[anim] = {}
	frames_seen[anim][frame] = true
	_sprite.flip_h = _face < 0.0
	# 높이: 지상형은 깡총·발걸음, 공중형은 늘 떠 있다
	var bob := 0.0
	if _hop_t >= 0.0:
		_hop_t += delta
		bob = sin(minf(_hop_t / 0.3, 1.0) * PI) * _hop_h
		if _hop_t >= 0.3:
			_hop_t = -1.0
	if is_air():
		z = 12.0 + sin(_t * 4.0) * 2.0
	else:
		z = bob + (absf(sin(_t * 12.0)) * 1.5 if moving else 0.0)
	_body.position = Vector2(0, -z)
	# 기울기: 지상형은 속도에 비례해 앞으로 숙인다(송아지는 좌우로 뒤뚱). 털기는 부르르
	var tilt := 0.0
	if not is_air():
		tilt = clampf(_vel.x / 400.0, -0.22, 0.22)
		if kind == "calf" and moving:
			tilt += sin(_t * 9.0) * 0.12
		if state == "shake":
			tilt = sin(_st_t * 60.0) * 0.18
	else:
		tilt = clampf(_vel.x / 600.0, -0.18, 0.18)
		if state == "windup":
			tilt = -0.25 * _face      # 고개를 뒤로 젖힌다
	_sprite.rotation = tilt
	# 입자: 지상형 흙먼지·송아지 금가루, 비룡 불티·서리, Lv.3+ 원소 궤적
	_part_t -= delta
	if _part_t <= 0.0:
		_part_t = 0.07
		var col: Color = AURA[kind]
		if not is_air() and moving and z < 2.0:
			_emit(global_position + Vector2(randf_range(-4, 4), 0), Vector2(-_face * randf_range(8, 18), randf_range(-14, -4)), 0.35, Color(0.65, 0.58, 0.45, 0.7), 2.0)
		if kind == "calf" and moving:
			_emit(global_position + Vector2(randf_range(-5, 5), -1), Vector2(0, randf_range(-6, -2)), 0.8, Color(1.0, 0.9, 0.4, 0.9), 1.0)
		if kind == "drake_red":
			_emit(global_position + Vector2(_face * 6.0, -z - 6.0), Vector2(_face * randf_range(5, 15), randf_range(-20, -8)), 0.45, Color(1.0, 0.55, 0.2, 0.9), 1.5)
		elif kind == "drake_blue":
			_emit(global_position + Vector2(_face * 6.0, -z - 6.0), Vector2(randf_range(-6, 6), randf_range(6, 14)), 0.6, Color(0.75, 0.92, 1.0, 0.9), 1.5)
		if stage() >= 2 and (moving or is_air()):
			_emit(global_position + Vector2(randf_range(-3, 3), -z - 4.0), -_vel * 0.05 + Vector2(0, -4), 0.5, Color(col, 0.8), 1.5)


func _emit(pos: Vector2, vel: Vector2, life: float, color: Color, size: float) -> void:
	if _parts.size() < 60:
		_parts.append({"pos": pos, "vel": vel, "t": 0.0, "life": life, "color": color, "size": size})


func _tick_parts(delta: float) -> void:
	for p in _parts.duplicate():
		p["t"] += delta
		if p["t"] >= p["life"]:
			_parts.erase(p)
			continue
		p["pos"] += p["vel"] * delta


func _update_trail() -> void:
	if kind != "fairy":
		if _trail.get_point_count() > 0:
			_trail.clear_points()
		return
	var head := global_position + Vector2(0, -z - 4.0)
	if _trail.get_point_count() == 0 or _trail.get_point_position(_trail.get_point_count() - 1).distance_to(head) > 2.0:
		_trail.add_point(head)
	while _trail.get_point_count() > 16:
		_trail.remove_point(0)


func trail_points() -> int:
	return _trail.get_point_count()


# ---------------------------------------------------------------- 루팅
## 주변에 떨어진 골드·재료(강아지는 장비 등 거의 모두)를 주인에게 끌어다 준다(자석 루팅)
func _loot() -> void:
	var kinds: Array = FETCH_ALL if kind == "dog" else FETCH
	var r := float(cfg()["loot_radius"])
	for d in get_tree().get_nodes_in_group("drops"):
		if d is FieldDrop and kinds.has(d.kind) and d.landed() and (d.global_position.distance_to(global_position) <= r * 0.5 or d.global_position.distance_to(player.global_position) <= r):
			if kind == "dog" and FETCH.has(d.kind) and not d.get_meta("pet_skip", false) and d.global_position.distance_to(player.global_position) > r * 0.5:
				continue      # 강아지는 조금 먼 골드·재료는 직접 달려가 물어 온다
			d.pet_pull()


## 강아지: 주인 200px 안에 떨어진 골드·재료로 달려간다
func _look_for_fetch() -> void:
	if _st_t < 0.3:
		return
	var best: FieldDrop = null
	var bd := 200.0
	for d in get_tree().get_nodes_in_group("drops"):
		if d is FieldDrop and FETCH.has(d.kind) and d.landed() and not d.get_meta("pet_fetch", false) and not d.get_meta("pet_skip", false):
			var dist: float = d.global_position.distance_to(player.global_position)
			if dist < bd and dist > float(cfg()["loot_radius"]) * 0.5:
				bd = dist
				best = d
	if best != null:
		fetch(best)


## 이 전리품을 물어 오게 한다(자가 검사도 부른다)
func fetch(d: FieldDrop) -> void:
	_fetch = d
	d.set_meta("pet_fetch", true)
	_set_state("fetch")


# ---------------------------------------------------------------- 고유 능력
func _enemies(center: Vector2, radius: float) -> Array:
	var out: Array = []
	for m in get_tree().get_nodes_in_group("enemies"):
		if m is Monster and m.hp > 0.0 and m.can_process() and m.global_position.distance_to(center) <= radius:
			out.append(m)
	out.sort_custom(func(a, b) -> bool: return a.global_position.distance_to(center) < b.global_position.distance_to(center))
	return out


func _fx_parent() -> Node:
	if dungeon != null and is_instance_valid(dungeon):
		return dungeon.get_node("Fx") if dungeon.has_node("Fx") else dungeon
	return get_parent()


func _skill() -> void:
	var sk: Dictionary = Game.pet_def(kind).get("skill", {})
	if sk.is_empty():
		_cd = 1.0
		return
	match kind:
		"dog":      # 짖기: 적이 주인 110px 안에 오면 앞장서 뛰어올라 음파 고리로 밀어내고 경직
			var es := _enemies(player.global_position, float(sk["range"]))
			if es.is_empty():
				_cd = 0.5
				return
			bark(es[0])
		"fairy":    # 치유: 체력이 80% 이하일 때만 머리 위로 날아가 한 바퀴 돈 뒤 빛기둥
			if player.hp > Game.max_hp() * float(sk["hp_below"]):
				_cd = 0.4
				return
			_set_state("heal_fly")
		"drake_red", "drake_blue":    # 고개를 젖혀 원소 구슬을 0.15초 모은 뒤 쏜다
			var es2 := _enemies(player.global_position, float(sk["range"]))
			if es2.is_empty():
				_cd = 0.4
				return
			_target = es2[0]
			if absf(_target.global_position.x - global_position.x) > 1.0:
				_face = signf(_target.global_position.x - global_position.x)
			_set_state("windup")
			Sfx.play("ui", 0.7 if kind == "drake_red" else 1.3)
	casts += 1
	Game.test("pet_skill", "%s Lv.%d" % [kind, Game.pet_level(kind)])
	_cd = float(sk["interval"])


func bark(e0: Monster) -> void:
	var sk: Dictionary = Game.pet_def("dog")["skill"]
	if absf(e0.global_position.x - global_position.x) > 1.0:
		_face = signf(e0.global_position.x - global_position.x)
	_set_state("bark")
	_hop(9.0)
	_bubble_t = 0.7
	global_position += (e0.global_position - global_position).limit_length(14.0)      # 앞장서 튀어 나간다
	CombatFx.spawn(_fx_parent(), "ring", {"pos": global_position + Vector2(0, -8), "r0": 4, "r1": 44, "color": Color(1.0, 0.3, 0.25), "dur": 0.35, "width": 3.0})
	CombatFx.spawn(_fx_parent(), "ring", {"pos": global_position + Vector2(0, -8), "r0": 2, "r1": 28, "color": Color(1.0, 0.6, 0.45), "dur": 0.25, "width": 2.0})
	var hit := 0
	for e in _enemies(global_position, 50.0):
		hit += 1
		e.take_hit(Game.attack() * float(sk["damage"]) * Game.pet_mult("dog"), {"quiet": false})
		if is_instance_valid(e) and e.hp > 0.0:
			e.stagger(float(sk["stun"]), (e.global_position - global_position).normalized() * 20.0)
	if hit == 0 and is_instance_valid(e0):      # 고리가 닿지 않아도 노린 적은 멈춘다
		e0.stagger(float(sk["stun"]), Vector2.ZERO)
		hit = 1
	Sfx.play("ui", 1.6)
	Game.test("pet_bark", "%d마리 경직 %.1f초" % [hit, float(sk["stun"])])


func _heal_beam() -> void:
	var sk: Dictionary = Game.pet_def("fairy")["skill"]
	player.heal(Game.max_hp() * float(sk["heal"]) * Game.pet_mult("fairy"))
	player.poison_guard = float(sk["cleanse_time"])
	player.hazard_slow = 0.0
	var top := global_position + Vector2(0, -z)
	var to: Vector2 = player.global_position - top
	CombatFx.spawn(_fx_parent(), "line", {"pos": top, "dir": to.normalized(), "length": to.length(), "width": 10.0, "color": Color(1.0, 0.95, 0.7), "dur": 0.45})
	CombatFx.spawn(_fx_parent(), "line", {"pos": top, "dir": to.normalized(), "length": to.length(), "width": 4.0, "color": AURA["fairy"], "dur": 0.5})
	CombatFx.spawn(_fx_parent(), "ring", {"pos": player.global_position, "r0": 6, "r1": 30, "color": AURA["fairy"], "dur": 0.45, "width": 2.0})
	for i in 8:
		_emit(player.global_position + Vector2(randf_range(-12, 12), randf_range(-30, 0)), Vector2(0, -20), 0.6, Color(1.0, 0.9, 1.0), 1.5)
	Sfx.play("bless", 1.8)
	Game.test("pet_heal", "최대 HP %d%% · 독 해제" % int(round(float(sk["heal"]) * Game.pet_mult("fairy") * 100.0)))


## 비룡: 화염탄/서리 브레스 발사 + 반동
func _fire() -> void:
	var sk: Dictionary = Game.pet_def(kind)["skill"]
	if _target == null or not is_instance_valid(_target) or _target.hp <= 0.0 or dungeon == null:
		_target = null
		return
	var mouth := global_position + Vector2(_face * 6.0, -z - 6.0)
	var at: Vector2 = _target.global_position
	var dir := (at - mouth).normalized()
	if kind == "drake_red":
		_shots.append({"pos": mouth, "target": _target, "at": at})
		Sfx.play("ui", 0.7)
	else:
		var d2: Vector2 = at - mouth
		CombatFx.spawn(_fx_parent(), "line", {"pos": mouth, "dir": d2.normalized(), "length": d2.length(), "width": 9.0, "color": AURA["drake_blue"], "dur": 0.35})
		CombatFx.spawn(_fx_parent(), "ring", {"pos": at, "r0": 6, "r1": 30, "color": AURA["drake_blue"], "dur": 0.4, "width": 2.0})
		for e2 in _enemies(at, 30.0):
			e2.take_hit(Game.attack() * float(sk["damage"]) * Game.pet_mult(kind), {})
			if is_instance_valid(e2) and e2.hp > 0.0:
				e2.apply_status("slow", 1, Game.attack(), {"duration": float(sk["slow_time"])})
		Sfx.play("ui", 1.3)
	_recoil = -dir * 6.0      # 반동으로 살짝 뒤로
	global_position -= dir * 4.0
	_target = null
	Game.test("pet_fire", "%s 반동" % kind)


## 송아지: 몸을 털며 황금 자석 파동 — 화면 안의 전리품을 한 번에 끌어당긴다
func _start_shake() -> void:
	_wave_cd = float(Game.pet_def("calf").get("wave_interval", 6.0))
	_set_state("shake")
	waves += 1
	var reach := 520.0
	CombatFx.spawn(_fx_parent(), "ring", {"pos": global_position + Vector2(0, -6), "r0": 8, "r1": reach, "color": Color(1.0, 0.85, 0.35), "dur": 0.7, "width": 3.0})
	CombatFx.spawn(_fx_parent(), "ring", {"pos": global_position + Vector2(0, -6), "r0": 4, "r1": reach * 0.6, "color": Color(1.0, 0.95, 0.7), "dur": 0.5, "width": 1.5})
	var pulled := 0
	for d in get_tree().get_nodes_in_group("drops"):
		if d is FieldDrop and FETCH.has(d.kind) and d.landed() and d.global_position.distance_to(player.global_position) <= reach:
			d.pet_pull()
			pulled += 1
	for i in 10:
		_emit(global_position + Vector2(randf_range(-8, 8), -6), Vector2.from_angle(randf() * TAU) * 40.0, 0.5, Color(1.0, 0.85, 0.3), 1.5)
	if pulled > 0:
		Sfx.play("coin", 1.3)
	Game.test("pet_gold_wave", "전리품 %d개" % pulled)


func _move_shots(delta: float) -> void:
	if _shots.is_empty():
		return
	var sk: Dictionary = Game.pet_def("drake_red").get("skill", {})
	for s in _shots.duplicate():
		if is_instance_valid(s["target"]) and s["target"].hp > 0.0:
			s["at"] = s["target"].global_position
		var to: Vector2 = s["at"] - s["pos"]
		s["pos"] += to.normalized() * minf(300.0 * delta, to.length())
		_emit(s["pos"], Vector2(randf_range(-8, 8), randf_range(-8, 8)), 0.25, Color(1.0, 0.6, 0.25), 1.5)
		if to.length() < 6.0:
			_shots.erase(s)
			if sk.is_empty() or dungeon == null:
				continue
			CombatFx.spawn(_fx_parent(), "ring", {"pos": s["at"], "r0": 4, "r1": float(sk["splash"]), "color": AURA["drake_red"], "dur": 0.35, "width": 3.0})
			for e in _enemies(s["at"], float(sk["splash"])):
				e.take_hit(Game.attack() * float(sk["damage"]) * Game.pet_mult("drake_red"), {})


# ---------------------------------------------------------------- 그리기
## 몸 아래: 그림자 · 발광 오라 · Lv.5 회전 링 · 입자 · 화염탄
func _draw() -> void:
	if kind == "":
		return
	var c: Color = AURA.get(kind, Color.WHITE)
	var st := stage()
	# 땅에 붙은 그림자: 높이 뜰수록 작고 옅다
	var hk := clampf(z / 24.0, 0.0, 1.0)
	draw_set_transform(Vector2(0, 1), 0.0, Vector2(1.0, 0.42))
	draw_circle(Vector2.ZERO, 7.0 * evolve_scale() * (1.0 - 0.35 * hk), Color(0, 0, 0, 0.32 * (1.0 - 0.45 * hk)))
	draw_set_transform(Vector2.ZERO)
	if level >= 2:      # 발광 오라(몸 높이에 맞춰)
		var pulse := 0.75 + 0.25 * sin(_t * 4.0)
		draw_circle(Vector2(0, -6 - z), (7.0 + level * 2.0) * pulse, Color(c, 0.08 + 0.03 * level))
	if st >= 3:         # 각성: 발밑 회전 링
		draw_set_transform(Vector2(0, 1), 0.0, Vector2(1.0, 0.45))
		for i in 3:
			var a0 := _t * 2.5 + i * TAU / 3.0
			draw_arc(Vector2.ZERO, 13.0, a0, a0 + 1.4, 10, Color(c, 0.75), 1.5)
		draw_arc(Vector2.ZERO, 15.5, 0, TAU, 24, Color(c, 0.25), 1.0)
		draw_set_transform(Vector2.ZERO)
	for p in _parts:
		var k: float = 1.0 - float(p["t"]) / float(p["life"])
		var pc: Color = p["color"]
		draw_rect(Rect2(to_local(p["pos"]) - Vector2.ONE * float(p["size"]) * 0.5, Vector2.ONE * float(p["size"])), Color(pc, pc.a * k))
	for s in _shots:
		var sp: Vector2 = to_local(s["pos"])
		draw_circle(sp, 4.0, Color(1.0, 0.5, 0.2, 0.9))
		draw_circle(sp, 2.0, Color(1.0, 0.95, 0.6))


## 그림 픽셀 좌표 → 데코 좌표(뒤집기·크기·기울기 반영)
func _px(p: Vector2) -> Vector2:
	var tex := _sprite.texture
	var half := Vector2(tex.get_width(), tex.get_height()) * 0.5
	var s := _sprite.scale.x
	var lp := (p - half) * s
	if _sprite.flip_h:
		lp.x = -lp.x
	return lp.rotated(_sprite.rotation) + _sprite.offset * s


## 몸 위: 빛나는 눈(Lv.3+) · 왕관/원소 뿔(Lv.5) · 시전 구슬 · "!" 말풍선
func _draw_deco() -> void:
	if kind == "" or _sprite.texture == null:
		return
	var c: Color = AURA.get(kind, Color.WHITE)
	var st := stage()
	var w := float(_sprite.texture.get_width())
	if st >= 2:
		for e in eyes(kind):
			var ep := _px(e + Vector2(0.5, 0.5))
			_deco.draw_circle(ep, 1.6, Color(c, 0.35 + 0.2 * sin(_t * 6.0)))
			_deco.draw_rect(Rect2(ep - Vector2(0.5, 0.5), Vector2(1, 1)), Color(1.0, 1.0, 0.85))
	if st >= 3:
		# 머리 꼭대기: 강아지·비룡은 오른쪽(머리), 송아지·요정은 가운데
		var hx := w * 0.5
		if kind == "dog":
			hx = 12.0
		elif kind.begins_with("drake"):
			hx = 7.5
		var top := _px(Vector2(hx, 1.0)) + Vector2(0, -2)
		if kind.begins_with("drake"):      # 각성 원소 뿔 두 개
			for sx in [-1.0, 1.0]:
				var b: Vector2 = top + Vector2(sx * 3.0, 2.0)
				_deco.draw_colored_polygon(PackedVector2Array([b + Vector2(-1.5, 0), b + Vector2(1.5, 0), b + Vector2(sx * 2.0, -6.0)]), c.lightened(0.3))
		else:      # 황금 왕관
			var cr := Color(1.0, 0.84, 0.25)
			_deco.draw_rect(Rect2(top + Vector2(-4, -1), Vector2(8, 2)), cr)
			for i in 3:
				_deco.draw_rect(Rect2(top + Vector2(-4 + i * 3, -4), Vector2(2, 3)), cr)
			_deco.draw_rect(Rect2(top + Vector2(-0.5, -3), Vector2(1, 1)), Color(1.0, 0.35, 0.4))
	if state == "windup":      # 입안에 원소 구슬이 커진다
		var m := _px(Vector2(12.0, 4.0))
		var r := 1.5 + minf(_st_t / 0.15, 1.0) * 2.5
		_deco.draw_circle(m, r + 1.5, Color(c, 0.4))
		_deco.draw_circle(m, r, Color(1.0, 0.97, 0.85))
	if _bubble_t > 0.0:        # "!" 말풍선
		var bp := Vector2(0, -24.0 * _sprite.scale.x)
		_deco.draw_rect(Rect2(bp + Vector2(-5, -11), Vector2(10, 12)), Color(1, 1, 1, 0.95))
		_deco.draw_rect(Rect2(bp + Vector2(-1, -9), Vector2(2, 5)), Color(0.85, 0.1, 0.1))
		_deco.draw_rect(Rect2(bp + Vector2(-1, -3), Vector2(2, 2)), Color(0.85, 0.1, 0.1))
