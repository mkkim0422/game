extends UiPanel
## 옷장: 전투 능력치와 무관한 겉모습(성별·갑옷 외형·모자·머리 염색·의상 염색)을 고른다.
## 모자는 던전에서 주우면, 염색약은 가방(I)의 염색약 탭에서 쓰면 영구히 해금되고, 해금한 개수만큼 도감 보너스(드랍률·골드)가 붙는다.
## W/S 줄 이동, A/D 바꾸기, Esc 닫기. 마우스로도 누를 수 있다.

const ROWS := ["성별", "갑옷 외형", "모자", "모자 보이기", "머리 염색", "의상·망토 염색"]

var sel := 0
var _body: Control


func build() -> void:
	box(Rect2(8, 8, 624, 344))
	text(root, "옷장 — 능력치는 그대로, 겉모습만 바꾼다", Vector2(20, 14), Game.GOLD)
	text(root, "W/S 고르기 · A/D 바꾸기 · Esc 닫기", Vector2(330, 14), Color(1, 1, 1, 0.6), 290, HORIZONTAL_ALIGNMENT_RIGHT)
	_body = Control.new()
	root.add_child(_body)


func _options(row: int) -> Array:
	match row:
		0:
			return ["male", "female"]
		1:
			return Game.looks().map(func(l) -> String: return l["id"])
		2:
			return [""] + Wardrobe.HAT_IDS.filter(func(id) -> bool: return Game.hats_owned.has(id))
		3:
			return ["on", "off"]
		_:
			return [""] + Game.combat["gear"]["dyes"].keys().filter(func(id) -> bool: return Game.dyes_owned.has(id))


func _value(row: int) -> String:
	match row:
		0:
			return Game.gender
		1:
			return Game.armor_look
		2:
			return Game.hat
		3:
			return "on" if Game.hat_show else "off"
		4:
			return Game.hair_dye
	return Game.cloth_dye


func _name(row: int, v: String) -> String:
	match row:
		0:
			return "남성" if v == "male" else "여성"
		1:
			return String(Game.look_info(v).get("name", v))
		2:
			return "없음" if v == "" else String(Game.combat["gear"]["hats"][v]["name"])
		3:
			return "[v] 모자 보이기" if v == "on" else "[  ] 모자 벗기 (머리카락이 보인다)"
	return "원래 색" if v == "" else String(Game.combat["gear"]["dyes"][v]["name"])


func change(row: int, step: int) -> void:
	var opts := _options(row)
	var v: String = opts[(maxi(0, opts.find(_value(row))) + step + opts.size()) % opts.size()]
	match row:
		0:
			Game.gender = v
		1:
			Game.armor_look = v
		2:
			Game.hat = v
		3:
			Game.hat_show = v == "on"
		4:
			Game.hair_dye = v
		5:
			Game.cloth_dye = v
	sel = row
	Sfx.play("ui")
	Save.save()
	Game.test("wardrobe", "%s → %s" % [ROWS[row], _name(row, v)])
	refresh()


func refresh() -> void:
	clear(_body)
	# ---- 왼쪽: 미리 보기(4배)
	box(Rect2(20, 36, 216, 216), Color(0.4, 0.36, 0.3), Color(0.08, 0.08, 0.11, 0.95), _body)
	var body := TextureRect.new()
	body.texture = CatHero.frames(Game.armor_look, Game.gender, Game.hair_dye, Game.cloth_dye)["down_idle"][0]
	body.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	body.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	body.position = Vector2(32, 52)
	body.size = Vector2(192, 192)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(body)
	if Game.hat != "" and Game.hat_show:
		var hat := TextureRect.new()
		hat.texture = Wardrobe.hat_texture(Game.hat, Game.hair_dye)
		hat.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		hat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hat.position = body.position + Vector2(14, -2) * 4.0
		hat.size = Vector2(80, 64)
		hat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_child(hat)
		var ears := TextureRect.new()      # 고양이 귀는 모자를 뚫고 나온다
		ears.texture = CatHero.ears(Game.gender)["down_idle"][0]
		ears.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ears.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ears.position = body.position
		ears.size = body.size
		ears.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_child(ears)
	var col: Dictionary = Game.combat["gear"]["collection"]
	var n := Game.hats_owned.size() + Game.dyes_owned.size()
	text(_body, "도감 %d / %d" % [n, Game.combat["gear"]["hats"].size() + Game.combat["gear"]["dyes"].size()], Vector2(20, 260), Game.GOLD, 216)
	text(_body, "아이템 드랍률 +%.1f%%   골드 획득 +%d%%" % [float(col["drop_rate"]) * n * 100.0, int(round(float(col["gold_gain"]) * n * 100.0))],
		Vector2(20, 276), Color(0.6, 1.0, 0.65), 216)
	para(_body, "외형 하나를 해금할 때마다 드랍률 +0.5%, 골드 +1%. 모자는 주우면, 염색약은 가방(I)에서 쓰면 해금된다 (특수 색은 비룡 둥지·황금 목장).", Rect2(20, 292, 216, 56), Color(0.7, 0.72, 0.8))
	# ---- 가운데: 고르는 줄
	for i in ROWS.size():
		var y := 38.0 + i * 46.0
		text(_body, ROWS[i], Vector2(250, y), Color(1, 0.9, 0.5) if i == sel else Color(0.7, 0.72, 0.8))
		button(_body, "<", Rect2(250, y + 16, 20, 24), change.bind(i, -1))
		var b := button(_body, _name(i, _value(i)), Rect2(272, y + 16, 180, 24), change.bind(i, 1))
		paint(b, false, i == sel)
		button(_body, ">", Rect2(454, y + 16, 20, 24), change.bind(i, 1))
		if i == 4 or i == 5:      # 고른 염색 색
			var c := Wardrobe.dye_color(_value(i))
			if c.a > 0.0:
				var sw := ColorRect.new()
				sw.color = c
				sw.position = Vector2(438, y + 3)
				sw.size = Vector2(36, 9)
				_body.add_child(sw)
	# ---- 오른쪽: 해금 목록
	text(_body, "모자", Vector2(488, 40), Game.GOLD)
	var y2 := 56.0
	for id in Wardrobe.HAT_IDS:
		var own: bool = Game.hats_owned.has(id)
		icon(_body, Wardrobe.hat_texture(id), Vector2(488, y2 - 2), 16).modulate = Color.WHITE if own else Color(0.25, 0.25, 0.3)
		var adv_hat: bool = Game.combat["gear"]["hats"][id].get("source", "") == "advance"
		text(_body, String(Game.combat["gear"]["hats"][id]["name"]) if own else ("??? (전직)" if adv_hat else "???"), Vector2(508, y2 - 2), (Color(1.0, 0.85, 0.5) if adv_hat else Color.WHITE) if own else Color(0.5, 0.5, 0.56))
		y2 += 13.0
	text(_body, "염색약", Vector2(488, y2 + 2), Game.GOLD)
	y2 += 17.0
	for id in Game.combat["gear"]["dyes"]:
		var dd: Dictionary = Game.combat["gear"]["dyes"][id]
		var own2: bool = Game.dyes_owned.has(id)
		var sw2 := ColorRect.new()
		sw2.color = Wardrobe.dye_color(id) if own2 else Color(0.2, 0.2, 0.24)
		sw2.position = Vector2(490, y2 + 2)
		sw2.size = Vector2(12, 9)
		_body.add_child(sw2)
		text(_body, String(dd["name"]) if own2 else ("??? (특수)" if dd["special"] else "???"), Vector2(508, y2 - 1),
			(Color(1.0, 0.8, 0.5) if dd["special"] else Color.WHITE) if own2 else Color(0.5, 0.5, 0.56))
		y2 += 14.0


func on_key(e: InputEvent) -> bool:
	if e.is_action_pressed("move_down"):
		sel = (sel + 1) % ROWS.size()
	elif e.is_action_pressed("move_up"):
		sel = (sel - 1 + ROWS.size()) % ROWS.size()
	elif e.is_action_pressed("move_left"):
		change(sel, -1)
		return true
	elif e.is_action_pressed("move_right") or e.is_action_pressed("interact") or key(e, [KEY_ENTER, KEY_KP_ENTER]):
		change(sel, 1)
		return true
	else:
		return false
	Sfx.play("ui")
	refresh()
	return true
