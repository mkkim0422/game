class_name GearHub
extends CanvasLayer
## [장비 · 성장] 허브 창(사냥터 하단 버튼·E 키). 크림 & 금색. 열면 전투가 멈추고(get_tree().paused) 닫으면 풀린다.
##   탭 1 장비 — 가운데 고양이 용사 + 6부위(무기·투구·갑옷 / 목걸이·장갑·신발). 칸을 누르면 오른쪽에 그 부위 가방 목록.
##        무기 칸에서 대검·활·지팡이를 바꿔 끼우면 손에 든 무기와 필살 궁극기가 바로 바뀐다.
##        [Lv↑] 골드 + 장비 도면으로 슬롯 레벨업(장비를 바꿔 껴도 남는다). 같은 부위·계열·등급 3개 → [합성] / [일괄 합성]으로 다음 등급
##   탭 2 영구 성장 — 골드 성장 카드 5종(x1/x10/MAX, 꾹 누르기) + 레벨업 스탯 4종
##   탭 3 펫 · 옷장 — 동행 2마리 고르기, 먹이, 보유 패시브 / 모자·염색

const BOX := Rect2(16, 14, 608, 332)
const SLOT_POS := {"weapon": Vector2(30, 70), "helm": Vector2(30, 126), "armor": Vector2(30, 182), "neck": Vector2(232, 70), "gloves": Vector2(232, 126), "boots": Vector2(232, 182)}
const SLOT_SIZE := Vector2(110, 50)

var player: Node
var arena: Node
var tab := 0
var sel := "weapon"
var page := 0
var upbar: UpgradeBar
var _root: Control
var _body: Control
var _tabs: Array = []
var _msg := ""
static var showing := 0       # 열려 있는 허브 수(멈춤 풀기 판단용)


static func open(parent: Node, p: Node, ar: Node) -> GearHub:
	var h := GearHub.new()
	h.player = p
	h.arena = ar
	parent.add_child(h)
	return h


func _ready() -> void:
	layer = 35
	showing += 1
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	_root = Control.new()
	_root.size = Vector2(640, 360)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.08, 0.05, 0.5)
	dim.size = Vector2(640, 360)
	_root.add_child(dim)
	var panel := Panel.new()
	var ps := Game.panel_style(Game.GOLD_EDGE, Game.CREAM)
	ps.set_corner_radius_all(14)
	ps.set_border_width_all(3)
	panel.add_theme_stylebox_override("panel", ps)
	panel.position = BOX.position
	panel.size = BOX.size
	_root.add_child(panel)
	for i in 3:
		var b := _btn(["장비", "영구 성장", "펫 · 옷장"][i], Rect2(28 + i * 104, 22, 98, 22), set_tab.bind(i), _root)
		_tabs.append(b)
	_btn("닫기 ✕", Rect2(546, 22, 66, 22), close, _root)
	_body = Control.new()
	_body.size = Vector2(640, 360)
	_root.add_child(_body)
	Game.test("hub_open", "")
	refresh()


func set_tab(i: int) -> void:
	tab = i
	Sfx.play("ui")
	refresh()


func _btn(text: String, r: Rect2, f: Callable, parent: Node, kind := "plain", fs := 12) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.position = r.position
	b.size = r.size
	b.add_theme_font_size_override("font_size", fs)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(k, Color(0.95, 0.93, 0.84) if kind == "primary" else Game.TEXT_DARK)
	for st_name in ["normal", "hover", "pressed", "disabled"]:
		var sb := Game.button_style(kind, st_name)
		sb.content_margin_top = 0
		sb.content_margin_bottom = 1
		b.add_theme_stylebox_override(st_name, sb)
	b.pressed.connect(f)
	parent.add_child(b)
	return b


func _text(t: String, pos: Vector2, col := Game.TEXT_DARK, w := 0.0, fs := 12, bold := false) -> Label:
	var l := Game.label(t, fs, col)
	l.position = pos
	if w > 0.0:
		l.size = Vector2(w, 14)
		l.clip_text = true
	if bold:
		l.add_theme_font_override("font", Game.BOLD)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(l)
	return l


func _icon(tex: Texture2D, r: Rect2, tint := Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.position = r.position
	t.size = r.size
	t.modulate = tint
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(t)
	return t


func refresh() -> void:
	for c in _body.get_children():
		c.queue_free()
	upbar = null
	for i in _tabs.size():
		for st_name in ["normal", "hover", "pressed"]:
			_tabs[i].add_theme_stylebox_override(st_name, Game.button_style("on" if i == tab else "plain", st_name))
	match tab:
		0:
			_gear_tab()
		1:
			_growth_tab()
		2:
			_pet_tab()
	_text("골드 %s   장비 도면 %d" % [Game.big(Game.gold), int(Game.materials.get("blueprint", 0))], Vector2(330, 24), Color(0.6, 0.4, 0.05), 210, 12, true)
	if _msg != "":
		_text(_msg, Vector2(30, 322), Color(0.15, 0.45, 0.2), 580)


# ---------------------------------------------------------------- 탭 1: 장비
func _gear_tab() -> void:
	# 가운데 고양이 용사(초상 + 든 무기)
	var face: Texture2D = arena.phud.face.texture if arena != null and arena.get("phud") != null and arena.phud.face != null else null
	var frame := Panel.new()
	var fs := Game.panel_style(Game.GOLD_EDGE, Color(1.0, 0.97, 0.88))
	fs.set_corner_radius_all(40)
	frame.add_theme_stylebox_override("panel", fs)
	frame.position = Vector2(146, 78)
	frame.size = Vector2(80, 92)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(frame)
	if face != null:
		_icon(face, Rect2(152, 84, 68, 68))
	_icon(Game.weapon_icon(), Rect2(196, 132, 30, 30))
	_text(Game.class_title() if Game.has_method("class_title") else "", Vector2(130, 176), Game.TEXT_DARK, 112, 11).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text("궁극기: %s" % Game.ult_def()["name"], Vector2(116, 192), Color(0.7, 0.3, 0.1), 140, 11).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text("공격력 %s · 체력 %s" % [Game.big(Game.attack()), Game.big(Game.max_hp())], Vector2(30, 240), Game.TEXT_DARK, 300, 12, true)
	_text("슬롯 레벨: 공격 ×%s · 체력 ×%s (장비를 바꿔도 남는다)" % [Game.big_mult(Game.gear6_mult("atk")), Game.big_mult(Game.gear6_mult("hp"))], Vector2(30, 256), Color(0.35, 0.35, 0.45), 300, 11)
	for slot in Game.gear6()["slots"]:
		_slot_box(String(slot))
	_btn("일괄 합성", Rect2(30, 280, 140, 30), func() -> void:
		var n := Game.merge_all()
		_msg = "일괄 합성 %d번" % n if n > 0 else "합성할 묶음이 없다(같은 부위·계열·등급 3개)"
		Sfx.play("bless" if n > 0 else "deny")
		_after_change(), _body, "primary")
	_bag(sel)


func _slot_box(slot: String) -> void:
	var at: Vector2 = SLOT_POS[slot]
	var it := Game.item(int(Game.equipped.get(slot, -1)))
	var b := _btn("", Rect2(at, SLOT_SIZE), func() -> void:
		sel = slot
		page = 0
		refresh(), _body, "on" if sel == slot else "plain")
	b.set_meta("slot", slot)
	if not it.is_empty():
		_icon(Game.item_icon(it), Rect2(at + Vector2(4, 4), Vector2(26, 26)), Color.WHITE)
	var nm := Game.item_name(it) if not it.is_empty() else "(비어 있음)"
	_text(String(Game.gear6()["names"][slot]), at + Vector2(34, 2), Color(0.45, 0.35, 0.2), 74, 11, true)
	_text(nm, at + Vector2(34, 16), Game.item_color(it).darkened(0.35) if not it.is_empty() else Color(0.55, 0.55, 0.6), 74, 10)
	_text("Lv.%d" % Game.slot_level(slot), at + Vector2(4, 32), Game.TEXT_DARK, 40, 11, true)
	var cost := Game.slot_up_cost(slot)
	var up := _btn("Lv↑ %sG·도면%d" % [Game.big(float(cost[0])), int(cost[1])], Rect2(at + Vector2(40, 32), Vector2(68, 16)), func() -> void:
		if Game.slot_level_up(slot):
			_msg = "%s 슬롯 Lv.%d" % [Game.gear6()["names"][slot], Game.slot_level(slot)]
			Sfx.play("coin", 1.4)
		else:
			_msg = "골드나 장비 도면이 모자라다"
			Sfx.play("deny")
		_after_change(), _body, "plain", 9)
	up.disabled = Game.gold < int(cost[0]) or int(Game.materials.get("blueprint", 0)) < int(cost[1])


## 오른쪽: 고른 부위의 가방 목록(8개씩) + 합성 묶음
func _bag(slot: String) -> void:
	var item_slot := slot
	var list: Array = Game.inventory.filter(func(it) -> bool: return it["slot"] == item_slot)
	list.sort_custom(func(a, b) -> bool: return Game.GRADES.find(a["grade"]) * 100 + int(a["enhance"]) > Game.GRADES.find(b["grade"]) * 100 + int(b["enhance"]))
	_text("%s 가방 (%d)" % [Game.gear6()["names"][slot], list.size()], Vector2(354, 50), Game.TEXT_DARK, 200, 12, true)
	var per := 7
	page = clampi(page, 0, maxi(0, (list.size() - 1) / per))
	for i in mini(per, list.size() - page * per):
		var it: Dictionary = list[page * per + i]
		var y := 68 + i * 30
		var worn := Game.is_equipped(it)
		var row := Panel.new()
		var rs := Game.panel_style(Game.GOLD if worn else Color(0.8, 0.72, 0.55), Color(1.0, 0.98, 0.9))
		rs.set_corner_radius_all(6)
		row.add_theme_stylebox_override("panel", rs)
		row.position = Vector2(350, y)
		row.size = Vector2(262, 27)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_child(row)
		_icon(Game.item_icon(it), Rect2(354, y + 2, 22, 22))
		_text(Game.item_name(it), Vector2(380, y + 1), Game.item_color(it).darkened(0.4), 150, 11, true)
		var extra := Game.merge_bonus_text(it)
		_text(extra if extra != "" else "고유 옵션: 고급부터", Vector2(380, y + 13), Color(0.7, 0.3, 0.1) if extra != "" else Color(0.6, 0.6, 0.62), 150, 10)
		if worn:
			_text("장착 중", Vector2(560, y + 7), Game.GOLD.darkened(0.3), 50, 11, true)
		else:
			_btn("장착", Rect2(556, y + 4, 50, 19), equip.bind(int(it["uid"])), _body, "plain", 11)
	if list.size() > per:
		_btn("◀", Rect2(354, 280, 24, 18), func() -> void:
			page -= 1
			refresh(), _body)
		_btn("▶", Rect2(382, 280, 24, 18), func() -> void:
			page += 1
			refresh(), _body)
	# 이 부위의 합성 묶음
	var groups := Game.merge_groups()
	var shown := 0
	for k in groups:
		if String(k).get_slice("|", 0) != slot or shown >= 1:
			continue
		var g: Array = groups[k]
		var name := Game.item_name({"slot": g[0]["slot"], "cls": g[0]["cls"], "grade": g[0]["grade"], "enhance": 0, "element": "", "unique": ""})
		var nxt: String = Game.combat["grades"][Game.GRADES[Game.GRADES.find(g[0]["grade"]) + 1]]["name"]
		_btn("합성: %s ×3 → %s" % [name, nxt], Rect2(414, 280, 198, 30), func() -> void:
			var made := Game.merge(String(k))
			_msg = "합성 성공! %s  (%s)" % [Game.item_name(made), Game.merge_bonus_text(made)] if not made.is_empty() else "합성 실패"
			Sfx.play("bless")
			_after_change(), _body, "primary", 11)
		shown += 1
	if shown == 0:
		_text("같은 부위·계열·등급 3개면 합성", Vector2(414, 288), Color(0.5, 0.5, 0.55), 198, 11)


## 장착(무기면 손의 무기·궁극기가 바로 바뀐다)
func equip(uid: int) -> void:
	var it := Game.item(uid)
	if it.is_empty():
		return
	Game.equipped[Game.equip_slot(it)] = uid
	Game.apply_equipped()
	_msg = "%s 장착" % Game.item_name(it)
	if it["slot"] == "weapon":
		_msg += " — 궁극기: %s" % Game.ult_def()["name"]
	Sfx.play("ui", 1.2)
	Game.test("hub_equip", Game.item_name(it))
	_after_change()


func _after_change() -> void:
	if player != null and is_instance_valid(player):
		player.refresh_loadout()
	Save.save()
	refresh()


# ---------------------------------------------------------------- 탭 2: 영구 성장
func _growth_tab() -> void:
	_text("영구 골드 성장 (꾹 누르면 연속 구매)", Vector2(30, 54), Game.TEXT_DARK, 300, 12, true)
	upbar = UpgradeBar.new()
	upbar.y_pos = 74.0
	upbar.card = Vector2(100, 52)
	upbar.x0 = 30.0
	upbar.right = 610.0
	upbar.player = player
	_body.add_child(upbar)
	var sc := Game.stat_cfg()
	_text("레벨업 스탯 (남은 포인트 %d)" % Game.stat_points, Vector2(30, 146), Game.TEXT_DARK, 300, 12, true)
	var order: Array = sc["order"]
	for i in order.size():
		var id := String(order[i])
		var d: Dictionary = sc["defs"][id]
		var x := 30 + i * 146
		var card := Panel.new()
		var cs := Game.panel_style(Game.GOLD_EDGE, Color(1.0, 0.98, 0.9))
		cs.set_corner_radius_all(8)
		card.add_theme_stylebox_override("panel", cs)
		card.position = Vector2(x, 166)
		card.size = Vector2(140, 92)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_child(card)
		_text("%s  %d" % [d["name"], int(Game.stats.get(id, 0))], Vector2(x + 8, 172), Game.TEXT_DARK, 124, 13, true)
		var desc := _text(String(d["desc"]), Vector2(x + 8, 192), Color(0.35, 0.35, 0.45), 124, 10)
		desc.clip_text = false
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.size = Vector2(124, 30)
		var b1 := _btn("+1", Rect2(x + 8, 230, 58, 20), func() -> void:
			Game.stat_add(id, 1)
			_after_change(), _body, "plain")
		var b5 := _btn("+5", Rect2(x + 74, 230, 58, 20), func() -> void:
			Game.stat_add(id, mini(5, Game.stat_points))
			_after_change(), _body, "plain")
		b1.disabled = Game.stat_points <= 0
		b5.disabled = Game.stat_points <= 0
	_text("공격력 %s · 체력 %s · 치명 %d%% ×%.2f" % [Game.big(Game.attack()), Game.big(Game.max_hp()), int(round(Game.crit_chance() * 100.0)), Game.crit_mult()], Vector2(30, 270), Game.TEXT_DARK, 560, 12, true)


# ---------------------------------------------------------------- 탭 3: 펫 · 옷장
func _pet_tab() -> void:
	var team := Game.pet_team_list()
	_text("동행 %d/%d (지상 1 + 공중 1 권장) · 보유 패시브 공격 +%d%% 체력 +%d%% 골드 +%d%%" % [team.size(), Game.pet_team_max(),
		int(round(Game.pet_collection("atk") * 100.0)), int(round(Game.pet_collection("hp") * 100.0)), int(round(Game.pet_collection("gold") * 100.0))], Vector2(30, 52), Color(0.6, 0.4, 0.05), 580, 11, true)
	var order: Array = Game.combat["pets"]["order"]
	for i in order.size():
		var id := String(order[i])
		var d: Dictionary = Game.pet_def(id)
		var own := Game.pets_owned.has(id)
		var y := 70 + i * 32
		_icon(Pet.texture(id), Rect2(30, y, 26, 26), Color.WHITE if own else Color(0, 0, 0, 0.5))
		_text(("%s Lv.%d%s" % [d["name"], Game.pet_level(id), "  [동행]" if team.has(id) else ""]) if own else "??? — %s" % d["unlock_text"], Vector2(60, y), Game.TEXT_DARK if own else Color(0.55, 0.55, 0.6), 210, 11, true)
		_text("[%s] %s" % [d["type_name"], d["desc"]], Vector2(60, y + 14), Color(0.35, 0.4, 0.55), 210, 10)
		if own:
			_btn("쉬게" if team.has(id) else "동행", Rect2(276, y + 4, 44, 20), func() -> void:
				Game.toggle_team(id)
				_after_change(), _body, "on" if team.has(id) else "plain", 11)
			var cg := Game.pet_feed_cost(id, "gold")
			var fb := _btn("먹이 %sG" % Game.big(float(cg)) if cg >= 0 else "최대", Rect2(324, y + 4, 70, 20), func() -> void:
				if Game.feed_pet(id, "gold"):
					_msg = "%s Lv.%d" % [Game.pet_def(id)["name"], Game.pet_level(id)]
				_after_change(), _body, "plain", 10)
			fb.disabled = cg < 0 or Game.gold < cg
	# 옷장: 모자·머리 염색·의상 염색 고르기(가진 것 사이를 돈다)
	_text("옷장", Vector2(420, 70), Game.TEXT_DARK, 120, 13, true)
	var hats: Array = [""] + Game.hats_owned.keys()
	var dyes: Array = [""] + Game.dyes_owned.keys()
	_wardrobe_row("모자", hats, Game.hat, 92, func(v: String) -> void: Game.hat = v, func(v: String) -> String: return Game.material_name(v) if v != "" else "없음")
	_wardrobe_row("머리 염색", dyes, Game.hair_dye, 140, func(v: String) -> void: Game.hair_dye = v, func(v: String) -> String: return Game.material_name(v) if v != "" else "원래 색")
	_wardrobe_row("의상 염색", dyes, Game.cloth_dye, 188, func(v: String) -> void: Game.cloth_dye = v, func(v: String) -> String: return Game.material_name(v) if v != "" else "원래 색")
	_btn("모자 %s" % ("보이기" if Game.hat_show else "숨기기"), Rect2(420, 236, 180, 20), func() -> void:
		Game.hat_show = not Game.hat_show
		_wear(), _body, "plain", 11)


func _wardrobe_row(title: String, list: Array, cur: String, y: int, setter: Callable, namer: Callable) -> void:
	_text(title, Vector2(420, y), Color(0.45, 0.35, 0.2), 180, 11, true)
	var i := maxi(0, list.find(cur))
	_btn("◀", Rect2(420, y + 16, 24, 20), func() -> void:
		setter.call(String(list[(i - 1 + list.size()) % list.size()]))
		_wear(), _body)
	_text(namer.call(cur), Vector2(448, y + 18), Game.TEXT_DARK, 124, 11).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_btn("▶", Rect2(576, y + 16, 24, 20), func() -> void:
		setter.call(String(list[(i + 1) % list.size()]))
		_wear(), _body)


func _wear() -> void:
	if player != null and is_instance_valid(player):
		player.refresh_wardrobe()
	Sfx.play("ui")
	Save.save()
	refresh()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and (e.physical_keycode == KEY_ESCAPE or e.physical_keycode == KEY_E):
		close()
		get_viewport().set_input_as_handled()


func close() -> void:
	Sfx.play("ui")
	queue_free()


## 안전장치: 닫히거나 장면이 바뀌어 사라지면 멈춤을 푼다(3지선다 창이 떠 있으면 그대로 둔다)
func _exit_tree() -> void:
	showing = maxi(0, showing - 1)
	if get_tree() != null and DraftPopup.showing <= 0:
		get_tree().paused = false
