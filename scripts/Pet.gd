class_name Pet
extends Node2D
## 수호 펫 한 마리. 마을과 던전이 각자 하나씩 만들고, Game.pet(데리고 다니는 펫 id)이 바뀌면 모습이 바로 바뀐다.
## 물리 몸이 없는 Node2D라 충돌이 전혀 없다(벽·적·플레이어를 밀지 않는다).
## 주인과 snap_dist보다 멀어지면(포탈·층 이동) 곧바로 옆에 나타난다.
## 모든 펫은 주변의 골드·재료를 주인에게 끌어다 준다. 시골 강아지는 장비·주문서 같은 것도 물어 온다.
## 그림은 글자 지도(ART)를 픽셀로 찍어 만든다. 레벨마다 조금씩 커지고, Lv.2부터 발밑에 빛 오라가 생긴다.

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

static var _cache: Dictionary = {}

var player: Node2D
var dungeon: Node = null       # 던전(DungeonRun)이면 싸운다. 마을이면 따라다니기만 한다
var kind := ""
var _sprite: Sprite2D
var _cd := 1.5
var _loot_t := 0.0
var _t := 0.0
var _face := 1.0
var _shots: Array = []         # 붉은 비룡의 화염탄 {pos, target}
var casts := 0                 # 고유 능력을 쓴 횟수(자가 검사용)


static func texture(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var art: Array = ART["drake" if id.begins_with("drake") else id]
	var pal: Dictionary = PAL[id]
	var w := 0
	for row in art:
		w = maxi(w, String(row).length())
	var img := Image.create(w, art.size(), false, Image.FORMAT_RGBA8)
	for y in art.size():
		var row: String = art[y]
		for x in row.length():
			var ch := row[x]
			if pal.has(ch):
				var c := Color(String(pal[ch]))
				if ch == "w" and id == "fairy":
					c.a = 0.75
				img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_cache[id] = tex
	return tex


static func make(owner_player: Node2D, dungeon_node: Node = null) -> Pet:
	var p := Pet.new()
	p.player = owner_player
	p.dungeon = dungeon_node
	return p


func _ready() -> void:
	z_index = 0
	_sprite = Sprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.offset = Vector2(0, -6)
	add_child(_sprite)
	_refresh()
	snap()


func cfg() -> Dictionary:
	return Game.combat["pets"]


func is_air() -> bool:
	return String(Game.pet_def(kind).get("type", "")) != "ground"


## 주인 옆 자리(주인이 바라보는 반대쪽 뒤). 공중형은 머리 위쪽에서 둥실 뜬다
func home() -> Vector2:
	var side := 1.0 if player.get("facing_left") == true else -1.0
	var off := Vector2(side * float(cfg()["follow_dist"]), 2.0)
	if is_air():
		off = Vector2(side * 20.0, -16.0 + sin(_t * 3.0) * 3.0)
	return player.global_position + off


func snap() -> void:
	if player != null and is_instance_valid(player):
		global_position = home()


func _refresh() -> void:
	kind = Game.pet
	visible = kind != ""
	if kind == "":
		return
	_sprite.texture = texture(kind)
	var s := 1.0 + float(cfg()["scale_per_level"]) * (Game.pet_level(kind) - 1)
	_sprite.scale = Vector2(s, s) * (0.9 if kind == "fairy" else 1.0)


func _process(delta: float) -> void:
	if kind != Game.pet or (kind != "" and _sprite.scale.x != (1.0 + float(cfg()["scale_per_level"]) * (Game.pet_level(kind) - 1)) * (0.9 if kind == "fairy" else 1.0)):
		_refresh()
		snap()
	if kind == "" or player == null or not is_instance_valid(player):
		return
	_t += delta
	var to := home() - global_position
	if to.length() > float(cfg()["snap_dist"]):
		snap()      # 포탈·층 이동·대시로 멀어지면 바로 옆에 나타난다
	else:
		var speed := maxf(80.0, to.length() * 6.0)
		global_position += to.normalized() * minf(speed * delta, to.length())
	if absf(to.x) > 2.0:
		_face = signf(to.x)
	_sprite.flip_h = _face < 0.0
	if not is_air():
		_sprite.position.y = -absf(sin(_t * 10.0)) * 1.5 if to.length() > 4.0 else 0.0
	_loot_t -= delta
	if _loot_t <= 0.0:
		_loot_t = 0.2
		_loot()
	if dungeon != null and player.get("dead") != true:
		_cd -= delta
		if _cd <= 0.0:
			_skill()
	_move_shots(delta)
	queue_redraw()


## 주변에 떨어진 골드·재료(강아지는 장비 등 거의 모두)를 주인에게 끌어다 준다
func _loot() -> void:
	var kinds: Array = FETCH_ALL if kind == "dog" else FETCH
	var r := float(cfg()["loot_radius"])
	for d in get_tree().get_nodes_in_group("drops"):
		if d is FieldDrop and kinds.has(d.kind) and d.landed() and (d.global_position.distance_to(global_position) <= r or d.global_position.distance_to(player.global_position) <= r):
			d.pet_pull()


func _enemies(center: Vector2, radius: float) -> Array:
	var out: Array = []
	for m in get_tree().get_nodes_in_group("enemies"):
		if m is Monster and m.hp > 0.0 and m.can_process() and m.global_position.distance_to(center) <= radius:
			out.append(m)
	out.sort_custom(func(a, b) -> bool: return a.global_position.distance_to(center) < b.global_position.distance_to(center))
	return out


func _fx_parent() -> Node:
	return dungeon.get_node("Fx") if dungeon.has_node("Fx") else dungeon


func _skill() -> void:
	var sk: Dictionary = Game.pet_def(kind).get("skill", {})
	if sk.is_empty():
		_cd = 1.0
		return
	var mult := Game.pet_mult(kind)
	match kind:
		"dog":      # 짖기: 가까운 적 하나를 잠깐 멈추고 약하게 문다
			var es := _enemies(player.global_position, float(sk["range"]) + 40.0)
			if es.is_empty():
				_cd = 0.5
				return
			var e: Monster = es[0]
			e.stun(float(sk["stun"]))
			e.take_hit(Game.attack() * float(sk["damage"]) * mult, {"quiet": false})
			CombatFx.spawn(_fx_parent(), "ring", {"pos": global_position + Vector2(0, -8), "r0": 4, "r1": 26, "color": AURA["dog"], "dur": 0.3, "width": 2.0})
			CombatFx.spawn(_fx_parent(), "burst", {"pos": e.global_position, "color": Color(1.0, 0.9, 0.6), "dur": 0.25, "radius": 12.0})
			Sfx.play("ui", 1.6)
		"fairy":    # 치유 빛줄기: 체력이 80% 이하일 때만
			if player.hp > Game.max_hp() * float(sk["hp_below"]):
				_cd = 0.4
				return
			player.heal(Game.max_hp() * float(sk["heal"]) * mult)
			player.poison_guard = float(sk["cleanse_time"])
			player.hazard_slow = 0.0
			var to: Vector2 = player.global_position - global_position
			CombatFx.spawn(_fx_parent(), "line", {"pos": global_position, "dir": to.normalized(), "length": to.length(), "width": 6.0, "color": AURA["fairy"], "dur": 0.4})
			CombatFx.spawn(_fx_parent(), "ring", {"pos": player.global_position, "r0": 6, "r1": 30, "color": AURA["fairy"], "dur": 0.45, "width": 2.0})
			Sfx.play("bless", 1.8)
		"drake_red":    # 화염탄: 날아가서 작게 터진다
			var es2 := _enemies(player.global_position, float(sk["range"]))
			if es2.is_empty():
				_cd = 0.4
				return
			_shots.append({"pos": global_position + Vector2(0, -8), "target": es2[0], "at": es2[0].global_position})
			Sfx.play("ui", 0.7)
		"drake_blue":   # 서리 브레스: 가장 가까운 적과 그 주변을 얼려 느리게 한다
			var es3 := _enemies(player.global_position, float(sk["range"]))
			if es3.is_empty():
				_cd = 0.4
				return
			var tgt: Monster = es3[0]
			var at: Vector2 = tgt.global_position
			var d2: Vector2 = at - global_position
			CombatFx.spawn(_fx_parent(), "line", {"pos": global_position + Vector2(0, -6), "dir": d2.normalized(), "length": d2.length(), "width": 9.0, "color": AURA["drake_blue"], "dur": 0.35})
			CombatFx.spawn(_fx_parent(), "ring", {"pos": at, "r0": 6, "r1": 30, "color": AURA["drake_blue"], "dur": 0.4, "width": 2.0})
			for e2 in _enemies(at, 30.0):
				e2.take_hit(Game.attack() * float(sk["damage"]) * mult, {})
				if is_instance_valid(e2) and e2.hp > 0.0:
					e2.apply_status("slow", 1, Game.attack(), {"duration": float(sk["slow_time"])})
			Sfx.play("ui", 1.3)
	casts += 1
	Game.test("pet_skill", "%s Lv.%d" % [kind, Game.pet_level(kind)])
	_cd = float(sk["interval"])


func _move_shots(delta: float) -> void:
	if _shots.is_empty():
		return
	var sk: Dictionary = Game.pet_def("drake_red").get("skill", {})
	for s in _shots.duplicate():
		if is_instance_valid(s["target"]) and s["target"].hp > 0.0:
			s["at"] = s["target"].global_position
		var to: Vector2 = s["at"] - s["pos"]
		s["pos"] += to.normalized() * minf(300.0 * delta, to.length())
		if to.length() < 6.0:
			_shots.erase(s)
			if sk.is_empty() or dungeon == null:
				continue
			CombatFx.spawn(_fx_parent(), "ring", {"pos": s["at"], "r0": 4, "r1": float(sk["splash"]), "color": AURA["drake_red"], "dur": 0.35, "width": 3.0})
			for e in _enemies(s["at"], float(sk["splash"])):
				e.take_hit(Game.attack() * float(sk["damage"]) * Game.pet_mult("drake_red"), {})


func _draw() -> void:
	if kind == "":
		return
	var lv := Game.pet_level(kind)
	var c: Color = AURA.get(kind, Color.WHITE)
	if not is_air():
		draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, 7.0, Color(0, 0, 0, 0.3))
		draw_set_transform(Vector2.ZERO)
	if lv >= 2:      # 발광 오라: 레벨이 높을수록 크고 진하다
		var pulse := 0.75 + 0.25 * sin(_t * 4.0)
		draw_circle(Vector2(0, -6), (7.0 + lv * 2.0) * pulse, Color(c, 0.08 + 0.03 * lv))
		draw_arc(Vector2(0, -6), (8.0 + lv * 2.0) * pulse, 0, TAU, 24, Color(c, 0.25 + 0.05 * lv), 1.0)
	for s in _shots:
		var p: Vector2 = to_local(s["pos"])
		draw_circle(p, 4.0, Color(1.0, 0.5, 0.2, 0.9))
		draw_circle(p, 2.0, Color(1.0, 0.95, 0.6))
