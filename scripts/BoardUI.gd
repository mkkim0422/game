extends UiPanel
## 서쪽 원정 게시판. [일차 보급] 던전을 한 번 클리어하고 돌아올 때마다 원정 일차가 하루 오르고, 1~7일차 보급을 차례로 받는다(7일 주기 반복).
## [현상수배] 의뢰 3개가 늘 걸려 있고, 달성한 의뢰를 수령하면 바로 새 의뢰로 바뀐다.
## 조작: Q 탭, Enter 보급 수령, 1·2·3 의뢰 수령, M 월드맵, Esc 닫기.

signal open_map

const TABS := ["원정 일차 보급", "현상수배 의뢰"]

var tab := 0
var _tab_btns: Array = []
var _body: Control
var _msg: Array = []          # 방금 받은 보상 줄


func build() -> void:
	box(Rect2(8, 8, 624, 344), Color(0.85, 0.65, 0.35))
	text(root, "원정 게시판", Vector2(16, 14), Game.GOLD)
	for i in TABS.size():
		_tab_btns.append(button(root, TABS[i], Rect2(100 + i * 134, 12, 128, 20), set_tab.bind(i)))
	button(root, "월드맵 (M)", Rect2(530, 12, 94, 20), func() -> void: open_map.emit())
	_body = Control.new()
	root.add_child(_body)
	text(root, "Q 탭  Enter 보급 수령  1·2·3 의뢰 수령  M 월드맵  Esc 닫기", Vector2(16, 334), Color(1, 1, 1, 0.55))


func set_tab(i: int) -> void:
	tab = i
	_msg = []
	Sfx.play("ui")
	refresh()


func refresh() -> void:
	for i in TABS.size():
		paint(_tab_btns[i], false, i == tab)
	_tab_btns[0].text = TABS[0] + (" !" if Game.supply_ready() > 0 else "")
	var done := 0
	for b in Game.bounties:
		if Game.bounty_done(b):
			done += 1
	_tab_btns[1].text = TABS[1] + (" !" if done > 0 else "")
	clear(_body)
	if tab == 0:
		_draw_supply()
	else:
		_draw_bounties()
	var storm: Dictionary = Game.stages["acts"][Game.storm_act() - 1]
	text(_body, "오늘의 에테르 폭풍: %s — 드랍률 +%d%%" % [storm["name"], int(Game.expedition()["storm"]["drop_bonus"] * 100.0)],
		Vector2(16, 314), Color(0.6, 0.9, 1.0), 608)


func _draw_supply() -> void:
	var list: Array = Game.expedition()["supply"]
	var pos := Game.supply_claimed % list.size()
	var ready_n := Game.supply_ready()
	text(_body, "원정 %d일차 · 지금까지 받은 보급 %d회 · 받을 수 있는 보급 %d회" % [Game.expedition_day, Game.supply_claimed, ready_n], Vector2(16, 40), Color(0.55, 0.9, 1.0), 608)
	text(_body, "던전을 클리어하고 돌아올 때마다 하루가 지납니다. 7일차를 받으면 1일차부터 다시 시작합니다.", Vector2(16, 56), Color(0.7, 0.72, 0.8), 608)
	for i in list.size():
		var s: Dictionary = list[i]
		var x := 16.0 + i * 87.0
		var got := i < pos
		var now := i == pos
		var open := now and ready_n > 0
		var border := Game.GOLD if open else (Color(0.3, 0.55, 0.35) if got else Color(0.3, 0.3, 0.38))
		var card := box(Rect2(x, 80, 83, 150), border, Color(0.2, 0.16, 0.08, 0.95) if open else Color(0.07, 0.07, 0.11, 0.9), _body)
		if open:
			card.modulate = Color(1, 1, 1)      # UI는 1.0을 넘기지 않는다(HDR 글로우)
		text(card, "%d일차" % (i + 1), Vector2(0, 5), Game.GOLD if not got else Color(0.5, 0.75, 0.55), 83, HORIZONTAL_ALIGNMENT_CENTER)
		var ic := icon(card, _supply_icon(s), Vector2(25, 26), 32)
		ic.modulate = Color(1, 1, 1, 0.35) if got else Color.WHITE
		var name_l := text(card, String(s["name"]).replace(" ", "
"), Vector2(4, 64), Color.WHITE if not got else Color(0.55, 0.55, 0.6))
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.add_theme_constant_override("line_spacing", 0)
		name_l.size = Vector2(75, 50)
		text(card, "수령 완료" if got else ("수령 가능" if open else ("다음 차례" if now else "")), Vector2(0, 128),
			Color(0.5, 0.75, 0.55) if got else (Color(1, 0.95, 0.6) if open else Color(0.6, 0.6, 0.68)), 83, HORIZONTAL_ALIGNMENT_CENTER)
	var btn := button(_body, "%d일차 보급 수령 (Enter)" % (pos + 1) if ready_n > 0 else "받을 보급이 없습니다 — 던전을 클리어하고 돌아오세요", Rect2(16, 240, 608, 26), claim_supply, ready_n > 0)
	btn.disabled = ready_n == 0
	for i in _msg.size():
		text(_body, _msg[i], Vector2(16 + (i % 2) * 304, 272 + (i / 2) * 16), Color(0.5, 1.0, 0.55), 300)


func _supply_icon(s: Dictionary) -> Texture2D:
	var r: Dictionary = s["reward"]
	if r.has("item"):
		return load(Game.ITEM_ICON % [0, Game.GRADES.find(r["item"])])
	if r.has("pity"):
		return Game.material_icon("heart")
	if r.has("rune") or r.has("key"):
		return Game.material_icon("rune")
	for id in r.get("materials", {}):
		return Game.material_icon(id)
	return Game.material_icon("scrap")


func claim_supply() -> Array:
	var got := Game.claim_supply()
	if got.is_empty():
		Sfx.play("deny")
		return got
	Sfx.play("bless")
	_msg = got
	refresh()
	return got


func _draw_bounties() -> void:
	text(_body, "의뢰는 늘 3개가 걸려 있습니다. 달성한 의뢰를 수령하면 바로 새 의뢰가 붙습니다.", Vector2(16, 40), Color(0.7, 0.72, 0.8), 608)
	for i in Game.bounties.size():
		var b: Dictionary = Game.bounties[i]
		var y := 62.0 + i * 70.0
		var done := Game.bounty_done(b)
		box(Rect2(16, y, 608, 64), Game.GOLD if done else Color(0.3, 0.3, 0.38), Color(0.2, 0.16, 0.08, 0.95) if done else Color(0.07, 0.07, 0.11, 0.9), _body)
		text(_body, "%d. %s" % [i + 1, Game.bounty_text(b)], Vector2(26, y + 6), Game.GOLD if done else Color.WHITE, 470)
		var fill := bar(_body, Rect2(26, y + 28, 300, 7), Color(0.5, 1.0, 0.55) if done else Color(0.4, 0.7, 1.0))
		fill.size.x = 300.0 * clampf(float(b["have"]) / float(b["need"]), 0.0, 1.0)
		text(_body, "%d / %d" % [mini(int(b["have"]), int(b["need"])), int(b["need"])], Vector2(334, y + 22), Color.WHITE)
		text(_body, "보상: " + Game.reward_text(b["reward"]), Vector2(26, y + 42), Color(1, 0.9, 0.5), 470)
		var btn := button(_body, "수령 (%d)" % (i + 1) if done else "진행 중", Rect2(510, y + 20, 104, 24), claim_bounty.bind(i), done)
		btn.disabled = not done
	for i in _msg.size():
		text(_body, _msg[i], Vector2(16 + (i % 2) * 304, 276 + (i / 2) * 16), Color(0.5, 1.0, 0.55), 300)


func claim_bounty(i: int) -> Array:
	var got := Game.claim_bounty(i)
	if got.is_empty():
		Sfx.play("deny")
		return got
	Sfx.play("coin")
	_msg = got
	refresh()
	return got


func on_key(e: InputEvent) -> bool:
	if key(e, [KEY_Q]) or e.is_action_pressed("move_left") or e.is_action_pressed("move_right"):
		set_tab((tab + 1) % TABS.size())
	elif key(e, [KEY_M]):
		open_map.emit()
	elif key(e, [KEY_ENTER, KEY_KP_ENTER]) or e.is_action_pressed("interact"):
		if tab == 0:
			claim_supply()
	elif key(e, [KEY_1, KEY_2, KEY_3]):
		if tab == 1:
			claim_bounty(e.physical_keycode - KEY_1)
	else:
		return false
	return true
