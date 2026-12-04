class_name AdminPanel
extends UiPanel
## 관리자(테스트) 패널. 마을·던전 어디서든 F1 또는 ` 키로 열고 닫는다(Game._input). 열려 있는 동안 입력은 뒤로 새지 않는다(UiPanel).
## 치트 토글·배율은 Game.cheat(런타임 전용, 저장 안 함)에만 쓴다 → 끄면 원래 능력치로 돌아오고 세이브는 오염되지 않는다.
## 레벨·골드·아이템 지급, 강제 강화, 전직, 펫 해금은 실제로 바뀌는 '지급'이다(테스트용).
##   탭 1 캐릭터 & 치트 · 탭 2 아이템 & 강화 · 탭 3 펫 & 던전 워프 · 탭 4 사냥터 스테이지(1-1~3-10 이동·보스 소환·성장 카드)

const TABS := ["캐릭터 & 치트", "아이템 & 강화", "펫 & 워프", "스테이지"]
const GRADE_IDS := ["common", "uncommon", "rare", "legendary", "unique", "mythic"]
const GRADE_NAMES := ["일반", "고급", "희귀", "전설", "고유", "신화"]
const MULTS := [1.0, 2.0, 5.0]
const WARPS := [["floor1", "1층 끝 방"], ["floor2", "2층 끝 방"], ["boss", "3층 최종 보스"], ["lair_red", "둥지: 빨용"], ["lair_blue", "둥지: 파용"], ["ranch", "황금 목장"]]

var tab := 0
var gen_i := 0          # 생성기에서 고른 항목
var gen_grade := 3
var gen_enh := 0
var gen_qty := 1
var warp_act := 1
var last := ""          # 마지막으로 한 일(화면 아래 한 줄)
var _body: Control
var _tab_b: Array = []
var _player_lock := false


func build() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	box(Rect2(14, 10, 612, 340), Color(1.0, 0.45, 0.35))
	text(root, "관리자 패널 — F1 / ` 닫기", Vector2(26, 16), Color(1.0, 0.6, 0.5))
	for i in TABS.size():
		_tab_b.append(button(root, TABS[i], Rect2(230 + i * 98, 14, 94, 18), set_tab.bind(i)))
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_body)
	var p := _player()
	if p != null and p.get("can_move") == true:
		p.can_move = false
		_player_lock = true
	closed.connect(func() -> void:
		var q := _player()
		if _player_lock and q != null:
			q.can_move = true)


func set_tab(i: int) -> void:
	tab = i
	refresh()


func _scene() -> Node:
	return get_tree().current_scene


func _player() -> Node:
	var s := _scene()
	return s.get("player") if s != null else null


func _dungeon() -> Node:
	var s := _scene()
	return s if s != null and s.has_method("spawn_swarm") else null


func refresh() -> void:
	for i in _tab_b.size():
		paint(_tab_b[i], false, i == tab)
	clear(_body)
	match tab:
		0:
			_page_char()
		1:
			_page_items()
		2:
			_page_pets()
		3:
			_page_stage()
	# 맨 위 세이브 보호(모든 탭 공통)
	var g := _btn("%s 본캐 세이브 보호 (테스트 중 자동저장 일시정지)" % ("[v]" if Game.admin_save_guard else "[  ]"), 26, 36, 360, toggle_save_guard, Game.admin_save_guard)
	g.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if Game.admin_save_guard else Color(1.0, 0.6, 0.5))
	text(_body, last, Vector2(26, 330), Color(0.7, 1.0, 0.7), 590)


func toggle_save_guard() -> void:
	Game.admin_save_guard = not Game.admin_save_guard
	_done("본캐 세이브 보호 %s" % ("ON — 자동저장 멈춤" if Game.admin_save_guard else "OFF — 다음 자동저장부터 지금 상태가 저장된다"))


## 카메라 줌을 런타임으로 바꾼다(저장 안 함, 장면이 바뀌어도 이번 실행 동안 유지)
func set_zoom(z: float) -> void:
	Game.cheat["zoom"] = z
	var p := _player()
	if p != null and p.has_node("Camera"):
		var cam: Camera2D = p.get_node("Camera")
		if cam.has_method("set_base_zoom"):
			cam.set_base_zoom(z)
		else:
			cam.zoom = Vector2.ONE * z
	_done("카메라 줌 %.2f" % z)


func _done(msg: String) -> void:
	last = msg
	Game.test("admin", msg)
	Sfx.play("ui", 1.3)
	refresh()


func _btn(label: String, x: float, y: float, w: float, f: Callable, on := false) -> Button:
	var b := button(_body, label, Rect2(x, y, w, 18), f)
	paint(b, false, on)
	return b


# ---------------------------------------------------------------- 탭 1 캐릭터 & 치트
func _page_char() -> void:
	text(_body, "Lv.%d  포인트 %d  골드 %s  결정 %d  %s" % [Game.level, Game.stat_points, Game.commas(Game.gold), int(Game.materials.get("broken_crystal", 0)), "전직함" if Game.advanced else "전직 전"],
		Vector2(392, 38), Game.GOLD, 230)
	var row := [["레벨 +1", func() -> void: level_up(1)], ["레벨 +5", func() -> void: level_up(5)], ["Lv.15 달성", func() -> void: level_up(15 - Game.level)],
		["스탯 포인트 +10", func() -> void: give("points", 10)], ["골드 +100,000 G", func() -> void: give("gold", 100000)], ["에테르 결정 +100", func() -> void: give("crystal", 100)]]
	for i in row.size():
		_btn(row[i][0], 26 + (i % 3) * 196, 60 + (i / 3) * 22, 190, row[i][1])
	_btn("3직업 즉시 전직(기사·호크아이·아크메이지)", 26, 112, 290, force_advance.bind(true))
	_btn("전직 초기화", 322, 112, 120, force_advance.bind(false))
	text(_body, "실시간 치트 — 저장되지 않음, 끄면 원래대로", Vector2(26, 140), Color(1.0, 0.7, 0.6))
	var toggles := [["god", "무적(HP 고정)"], ["inf_res", "무한 마나/화살"], ["no_cd", "스킬 쿨타임 0"], ["drop100", "드랍률 100%(아이템·알)"]]
	for i in toggles.size():
		var id: String = toggles[i][0]
		_btn("%s  %s" % ["ON " if Game.cheat[id] else "OFF", toggles[i][1]], 26 + (i % 2) * 296, 160 + (i / 2) * 22, 290, toggle.bind(id), Game.cheat[id])
	for j in 2:
		var key: String = ["move", "atk"][j]
		text(_body, ["이동속도 배율", "공격력 배율"][j], Vector2(26, 212 + j * 22), Color.WHITE)
		for m in MULTS:
			_btn("%dx" % int(m), 140 + MULTS.find(m) * 50, 210 + j * 22, 46, set_mult.bind(key, m), is_equal_approx(float(Game.cheat[key]), m))
	text(_body, "카메라 줌", Vector2(26, 258), Color.WHITE)
	var zs := [[0.8, "줌 0.80 (넓게)"], [0.9, "줌 0.90 (기본)"], [1.0, "줌 1.00 (원본)"]]
	for i in zs.size():
		_btn(zs[i][1], 140 + i * 150, 256, 144, set_zoom.bind(zs[i][0]), is_equal_approx(Game.camera_zoom(), zs[i][0]))


func level_up(n: int) -> void:
	for i in maxi(0, n):
		if Game.level >= Game.level_cap():
			break
		Game.add_xp(maxi(1, Game.xp_to_next() - Game.xp))
	var p := _player()
	if p != null:
		p.hp = Game.max_hp()
	_done("레벨 → Lv.%d (포인트 %d)" % [Game.level, Game.stat_points])


func give(what: String, n: int) -> void:
	match what:
		"points":
			Game.stat_points += n
		"gold":
			Game.gold += n
		"crystal":
			Game.materials["broken_crystal"] = int(Game.materials.get("broken_crystal", 0)) + n
	_done("%s +%s" % [{"points": "스탯 포인트", "gold": "골드", "crystal": "부서진 에테르 결정"}[what], Game.commas(n)])


func force_advance(on: bool) -> void:
	Game.advanced = on
	if on:
		for cls in Game.advancement()["classes"]:
			Game.hats_owned[String(Game.advancement()["classes"][cls]["hat"])] = true
	var p := _player()
	if p != null and p.has_method("refresh_loadout"):
		p.refresh_loadout()
	_done("전직 %s" % ("해금: 기사·호크아이·아크메이지" if on else "초기화"))


func toggle(id: String) -> void:
	Game.cheat[id] = not Game.cheat[id]
	_done("%s %s" % [id, "ON" if Game.cheat[id] else "OFF"])


func set_mult(key: String, m: float) -> void:
	Game.cheat[key] = m
	_done("%s 배율 %dx" % ["이동속도" if key == "move" else "공격력", int(m)])


# ---------------------------------------------------------------- 탭 2 아이템 & 강화
## 생성기 항목: [id, 이름]. id: w_대검 같은 무기, armor/ring/earring, u_ 고유, dye:, egg_, potion:, scroll_
func entries() -> Array:
	var out: Array = []
	for cls in Game.combat["weapon_classes"]:
		out.append(["w_" + cls, "무기: " + String(Game.combat["weapon_classes"][cls]["name"])])
	out.append(["armor", "갑옷"])
	out.append(["ring", "반지"])
	out.append(["earring", "귀걸이"])
	for u in Game.combat["gear"]["uniques"]:
		out.append([u, "고유: " + String(Game.combat["gear"]["uniques"][u].get("name", u))])
	for e in Game.combat["pets"]["eggs"]:
		out.append([e, "펫 알: " + Game.material_name(e)])
	for s in Game.combat["gear"]["scrolls"]:
		out.append([s, "주문서: " + Game.material_name(s)])
	for pid in Game.combat["gear"]["potions"]:
		out.append(["potion:" + pid, "물약: " + String(Game.combat["gear"]["potions"][pid]["name"]) + " (던전에서 발밑에)"])
	for d in Game.combat["gear"]["dyes"]:
		out.append(["dye:" + d, "염색약: " + Game.material_name(d)])
	return out


func _page_items() -> void:
	var list := entries()
	gen_i = posmod(gen_i, list.size())
	text(_body, "전체 아이템 생성기", Vector2(392, 38), Game.GOLD)
	var rows := [["항목", list[gen_i][1], func(s: int) -> void: gen_i += s],
		["등급", GRADE_NAMES[gen_grade], func(s: int) -> void: gen_grade = clampi(gen_grade + s, 0, GRADE_IDS.size() - 1)],
		["강화", "+%d" % gen_enh, func(s: int) -> void: gen_enh = clampi(gen_enh + s, 0, 15)],
		["수량", "%d" % gen_qty, func(s: int) -> void: gen_qty = clampi(gen_qty + (s * (5 if gen_qty >= 5 else 1)), 1, 50)]]
	for i in rows.size():
		var y := 60 + i * 22
		text(_body, rows[i][0], Vector2(26, y + 1), Color.WHITE)
		_btn("◀", 70, y, 26, func() -> void:
			rows[i][2].call(-1)
			refresh())
		text(_body, rows[i][1], Vector2(100, y + 1), Color(0.85, 0.95, 1.0), 300)
		_btn("▶", 404, y, 26, func() -> void:
			rows[i][2].call(1)
			refresh())
	var b := button(_body, "[가방에 생성]", Rect2(440, 104, 160, 22), func() -> void:
		var n := generate(String(entries()[gen_i][0]), GRADE_IDS[gen_grade], gen_enh, gen_qty)
		_done("%s × %d 생성" % [entries()[gen_i][1], n]), true)
	b.size = Vector2(160, 22)
	text(_body, "원클릭 지급", Vector2(26, 156), Game.GOLD)
	var quick := [["일반 주문서 +10", func() -> void: _done("일반 주문서 %d" % generate("scroll_normal", "", 0, 10))],
		["축복받은 주문서 +10", func() -> void: _done("축복 주문서 %d" % generate("scroll_blessed", "", 0, 10))],
		["신속의 물약 +5", func() -> void: _done("신속의 물약 %d (던전에서만)" % generate("potion:swift", "", 0, 5))],
		["모든 염색약 1개씩", func() -> void: _done("염색약 %d종" % give_all_dyes())],
		["전설 무기 3종(+7)", func() -> void: _done("전설 무기 %d점" % legendary_set())]]
	for i in quick.size():
		_btn(quick[i][0], 26 + (i % 3) * 196, 176 + (i / 3) * 22, 190, quick[i][1])
	text(_body, "착용 장비 강제 강화(무기·갑옷·장신구 전부)", Vector2(26, 228), Game.GOLD)
	for i in 4:
		var lv: int = [5, 7, 10, 15][i]
		_btn("+%d" % lv, 26 + i * 70, 248, 64, func() -> void: _done("착용 장비 %d점 → +%d" % [force_enhance(lv), lv]))
	text(_body, "지금 무기 %s +%d" % [GRADE_NAMES[maxi(0, GRADE_IDS.find(Game.weapon_grade))], Game.weapon_enhance], Vector2(320, 250), Color(0.8, 0.9, 1.0), 290)


## 가방에 넣는다. 만든 개수
func generate(id: String, grade: String, enh: int, qty: int) -> int:
	var n := 0
	for i in maxi(1, qty):
		if id.begins_with("w_") or id == "armor" or id == "ring" or id == "earring":
			var slot := "weapon" if id.begins_with("w_") else id
			var cls := id.substr(2) if id.begins_with("w_") else ""
			var it: Dictionary = {}
			if grade == "unique":
				for u in Game.combat["gear"]["uniques"]:
					var ud: Dictionary = Game.combat["gear"]["uniques"][u]
					if String(ud["slot"]) == slot and String(ud.get("cls", "")) == cls:
						it = Game.make_unique(u)
						Game.take_item(it)
						break
				if it.is_empty():
					it = Game.add_item(slot, "legendary", cls, _element_for("legendary") if slot == "weapon" else "")
					it["unique"] = ""
			else:
				it = Game.add_item(slot, grade, cls, _element_for(grade) if slot == "weapon" else "")
			it["enhance"] = clampi(enh, 0, Game.enhance_max())
		elif Game.combat["gear"]["uniques"].has(id):
			var u2 := Game.make_unique(id)
			u2["enhance"] = clampi(enh, 0, Game.enhance_max())
			Game.take_item(u2)
		elif id.begins_with("dye:"):
			var d := id.substr(4)
			Game.materials[d] = int(Game.materials.get(d, 0)) + 1
		elif id.begins_with("potion:"):
			var dg := _dungeon()
			if dg == null:
				return 0      # 물약은 마시는 것: 던전에서만 발밑에 떨어뜨린다
			var pl := _player()
			dg._drop_potion(pl.global_position + Vector2(randf_range(-20, 20), randf_range(-12, 12)), id.substr(7))
		else:      # 알·주문서 등 쌓이는 것
			Game.materials[id] = int(Game.materials.get(id, 0)) + 1
		n += 1
	return n


func _element_for(grade: String) -> String:
	if not Game.combat["grades"][grade]["element"]:
		return ""
	var keys: Array = Game.combat["elements"].keys()
	return keys[randi() % keys.size()]


func give_all_dyes() -> int:
	for d in Game.combat["gear"]["dyes"]:
		Game.materials[d] = int(Game.materials.get(d, 0)) + 1
	return Game.combat["gear"]["dyes"].size()


func legendary_set() -> int:
	for cls in Game.combat["weapon_classes"]:
		var it := Game.add_item("weapon", "legendary", cls, _element_for("legendary"))
		it["enhance"] = 7
	return Game.combat["weapon_classes"].size()


## 지금 장착한 무기·갑옷·장신구를 모두 +lv로. 바뀐 개수
func force_enhance(lv: int) -> int:
	var n := 0
	for slot in Game.EQUIP_SLOTS:
		var it := Game.item(int(Game.equipped[slot]))
		if not it.is_empty():
			it["enhance"] = clampi(lv, 0, Game.enhance_max())
			n += 1
	Game.apply_equipped()
	var p := _player()
	if p != null and p.has_method("refresh_loadout"):
		p.refresh_loadout()
	return n


# ---------------------------------------------------------------- 탭 3 펫 & 워프
func _page_pets() -> void:
	text(_body, "펫: %s Lv.%d · 보유 %d종" % [Game.pet_def()["name"] if Game.pet != "" else "없음", Game.pet_level(), Game.pets_owned.size()], Vector2(392, 38), Game.GOLD, 230)
	_btn("5종 펫 전체 해금", 26, 60, 170, func() -> void: _done("펫 %d종 해금" % unlock_all_pets()))
	for i in 3:
		var lv: int = [1, 3, 5][i]
		_btn("전체 펫 Lv.%d" % lv, 204 + i * 104, 60, 100, func() -> void: _done("보유 펫 전체 레벨 → %d" % set_pet_level(lv)))
	text(_body, "스테이지 즉시 이동", Vector2(26, 92), Game.GOLD)
	for a in 3:
		_btn("%d막" % (a + 1), 160 + a * 54, 90, 50, func() -> void:
			warp_act = a + 1
			refresh(), warp_act == a + 1)
	for i in WARPS.size():
		_btn(WARPS[i][1], 26 + (i % 3) * 196, 114 + (i / 3) * 22, 190, func() -> void: warp(warp_act, WARPS[i][0]))
	text(_body, "전투 · 연출 테스트 (던전에서)", Vector2(26, 170), Game.GOLD)
	_btn("현재 방 몬스터 일괄 처치", 26, 190, 190, func() -> void: _done("처치 %d" % kill_all()))
	_btn("경량 잡몹 10마리 소환", 222, 190, 190, func() -> void: _done("소환 %d" % summon_swarm(10)))
	_btn("WARNING! 미리보기", 418, 190, 190, func() -> void:
		preview_warning()
		_done("WARNING 미리보기"))
	text(_body, "맵 · 필드 · 진행도%s" % ("  (세이브 보호 ON: 이번 실행에만 적용)" if Game.admin_save_guard else "  (세이브 보호 OFF: 저장에도 남는다)"), Vector2(26, 220), Game.GOLD, 590)
	_btn("전체 액트(1~3막) & 전 필드 즉시 해금", 26, 240, 290, func() -> void: _done(unlock_all_fields()), Game.progress_view == "all")
	_btn("현재 던전 전체 맵 시야 밝히기", 322, 240, 290, func() -> void: _done(reveal_map()))
	_btn("비밀 황금 목장 포탈 즉시 소환", 26, 262, 290, func() -> void: _done(summon_ranch_gate()))
	_btn("진행도 초기화 (1막 시작 상태)", 322, 262, 290, func() -> void: _done(reset_progress()), Game.progress_view == "fresh")


## 1~3막 모든 스테이지·보스방·비룡 둥지·황금 목장 진입 조건을 연다(마을 지도 창이 열려 있으면 바로 갱신)
func unlock_all_fields() -> String:
	var saved := Game.admin_progress("all")
	_refresh_maps()
	return "전체 액트·필드 해금 (%s)" % ("저장함" if saved else "이번 실행만")


## 액트 잠금을 1막 시작 상태로
func reset_progress() -> String:
	var saved := Game.admin_progress("fresh")
	_refresh_maps()
	return "진행도 1막 시작 상태 (%s)" % ("저장함 — 클리어 기록 삭제" if saved else "이번 실행만")


func _refresh_maps() -> void:
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if n.has_method("_refresh") and n.has_method("_set_act"):      # 월드맵(액트 선택) 창
			n._refresh()


## 던전 안에서만: 이 층 지도를 전부 밝힌다
func reveal_map() -> String:
	var dg := _dungeon()
	if dg == null or not dg.has_method("reveal_all"):
		Game.feed.emit("던전 내부에서만 사용 가능합니다", Color(1.0, 0.6, 0.5))
		return "던전 내부에서만 사용 가능합니다"
	return "지도 공개 (+%d칸)" % dg.reveal_all()


## 플레이어 근처 빈 바닥에 황금 목장 직통 차원문. 이미 있거나 목장 안이면 만들지 않는다
func summon_ranch_gate() -> String:
	var s := _scene()
	var pl := _player()
	if s == null or pl == null:
		return "플레이어가 없다"
	if s.get("ranch") == true:
		Game.feed.emit("이미 황금 목장 안이다", Color(1.0, 0.85, 0.4))
		return "이미 황금 목장 안이다"
	for g in get_tree().get_nodes_in_group("ranch_gate"):
		if is_instance_valid(g) and not g.used and s.is_ancestor_of(g):
			Game.feed.emit("황금 차원문이 이미 열려 있다", Color(1.0, 0.85, 0.4))
			return "황금 차원문이 이미 열려 있다"
	var gate := RanchGate.new()
	gate.player = pl
	var at := RanchGate.safe_spot(pl, _dungeon())
	var parent: Node = pl.get_parent()
	parent.add_child(gate)
	gate.global_position = at
	Sfx.play("skill", 0.8)
	Game.test("ranch_gate", "(%.0f, %.0f) 플레이어와 %.0fpx" % [at.x, at.y, at.distance_to(pl.global_position)])
	return "황금 차원문 소환 — 들어가면 황금 목장"


func unlock_all_pets() -> int:
	for id in Game.combat["pets"]["order"]:
		Game.unlock_pet(String(id))
	return Game.pets_owned.size()


## 5종 전원 출격이라 보유한 모든 펫의 레벨을 맞춘다
func set_pet_level(lv: int) -> int:
	if Game.pets_owned.is_empty():
		return 0
	for id in Game.pets_owned:
		Game.pets_owned[id] = clampi(lv, 1, int(Game.combat["pets"]["max_level"]))
	return Game.pet_level(Game.pets_owned.keys()[0])


func warp(act_n: int, target: String) -> void:
	last = "워프 %d막 %s" % [act_n, target]
	close()
	Game.warp(act_n, target)


func kill_all() -> int:
	var dg := _dungeon()
	var pl := _player()
	if dg == null or pl == null:
		return 0
	var room: Dictionary = dg._room_at(pl.global_position)
	var n := 0
	for m in get_tree().get_nodes_in_group("enemies"):
		if m is Monster and m.hp > 0.0 and (room.is_empty() or room["rect"].has_point(m.global_position)):
			m.take_hit(m.max_hp * 10.0, {"quiet": true})
			n += 1
	return n


func summon_swarm(count: int) -> int:
	var dg := _dungeon()
	var pl := _player()
	if dg == null or pl == null:
		return 0
	var room: Dictionary = dg._room_at(pl.global_position)
	if room.is_empty():
		room = dg.rooms[0]
	var pool: Array = dg.st.get("enemy_pool", [])
	if pool.is_empty():
		return 0
	for i in count:
		var at: Vector2 = pl.global_position + Vector2.from_angle(TAU * i / count) * 80.0
		var m: Monster = dg.spawn_swarm(String(pool[i % pool.size()]), at, room)
		m.awake = true
	return count


# ---------------------------------------------------------------- 탭 4 사냥터 스테이지
func _page_stage() -> void:
	text(_body, "지금 %s · 최고 %s · 골드 %s" % [Game.arena_code(), Game.arena_code(Game.arena_best), Game.big(Game.gold)], Vector2(392, 38), Game.GOLD, 230)
	text(_body, "스테이지 즉시 이동 (사냥터로 바로 들어간다)", Vector2(26, 60), Game.GOLD)
	var per := int(Game.idle_cfg()["arena"]["per_act"])
	for i in Game.arena_count():
		var a := i / per
		_btn(Game.arena_code(i), 26 + (i % per) * 58, 80 + a * 22, 54, goto_stage.bind(i), i == Game.arena_stage)
	text(_body, "보스 · 궁극기 · 카드 · 장비", Vector2(26, 148), Game.GOLD)
	_btn("최종 보스 즉시 소환(3단계)", 26, 166, 290, func() -> void: _done(summon_stage_boss()))
	_btn("하단 골드 업그레이드 전종 +100레벨", 322, 166, 290, func() -> void: _done("성장 카드 %d종 +100 (합계 +%d레벨)" % [Game.UPG_IDS.size(), upgrade_all(100)]))
	_btn("1차 중간 보스 소환", 26, 188, 290, func() -> void: _done(summon_mid(1)))
	_btn("2차 중간 보스 소환", 322, 188, 290, func() -> void: _done(summon_mid(2)))
	_btn("필살 궁극기 즉시 발동", 26, 210, 290, func() -> void: _done(trigger_ult()))
	_btn("3지선다 카드 즉시 열기", 322, 210, 290, func() -> void: _done(open_draft_now()))
	_btn("합성 테스트용 대검·활·지팡이 세트 & 장비 도면 +500", 26, 232, 586, func() -> void: _done(give_merge_set()))
	_btn("돌발 몹 러시 즉시 발동", 26, 254, 290, func() -> void: _done(trigger_rush()))
	_btn("골드 +1.00B", 322, 254, 290, func() -> void:
		Game.gold += 1000000000
		_done("골드 +1.00B → %s" % Game.big(Game.gold)))
	_btn("%s  자동전투" % ("ON " if Game.auto_hunt else "OFF"), 26, 276, 190, func() -> void: _toggle_arena("hunt"), Game.auto_hunt)
	_btn("%s  보스직행" % ("ON " if Game.auto_boss else "OFF"), 222, 276, 190, func() -> void: _toggle_arena("boss"), Game.auto_boss)
	_btn("성장 카드 초기화", 418, 276, 194, func() -> void: _done(reset_upgrades()))
	for i in Game.UPG_IDS.size():
		var id: String = Game.UPG_IDS[i]
		text(_body, "%s Lv.%d  %s" % [Game.upg_def(id)["name"], Game.upg_level(id), Game.upg_text(id)], Vector2(26 + (i % 3) * 197, 300 + (i / 3) * 15), Color.WHITE, 192)


## 사냥터: n차 중간 보스를 바로 부른다(보스전 중이면 바꿔 부른다)
func summon_mid(n: int) -> String:
	var ar := _arena()
	if ar == null:
		return "사냥터에서만 사용 가능합니다"
	if not ar.summon_phase_boss(true, n):
		return "지금은 소환할 수 없다(%s)" % ar.mode
	return "%d차 중간 보스 소환: %s" % [n, String(ar._boss.get("name", ""))]


func trigger_ult() -> String:
	var ar := _arena()
	if ar == null:
		return "사냥터에서만 사용 가능합니다"
	ar.ult._slash = {}
	ar.ult._volley = {}
	ar.ult._storm = {}
	return "필살 궁극기: %s" % ar.ult.cls_name() if ar.ult.fire(true) else "지금은 쓸 수 없다"


func open_draft_now() -> String:
	var ar := _arena()
	if ar == null:
		return "사냥터에서만 사용 가능합니다"
	close()
	var d: DraftPopup = ar.open_draft(false)
	return "3지선다 카드: %s" % ", ".join(d.cards.map(func(c) -> String: return String(c["name"]))) if d != null else "열 수 없다"


## 합성 시험용: 대검·활·지팡이 일반 등급 3개씩 + 장비 도면 500
func give_merge_set() -> String:
	for cls in Game.WEAPON_KEYS:
		for i in 3:
			Game.add_item("weapon", "common", cls)
	Game.materials["blueprint"] = int(Game.materials.get("blueprint", 0)) + 500
	Game.test("admin", "합성 세트")
	return "일반 대검·활·지팡이 3개씩 + 장비 도면 +500 (도면 %d)" % int(Game.materials["blueprint"])


func _arena() -> Node:
	var s := _scene()
	return s if s != null and s.has_method("challenge") else null


## 1-1(0) ~ 3-10(29) 사냥터로 곧바로 간다(진행 기록도 그 스테이지로)
func goto_stage(i: int) -> void:
	last = "사냥터 %s로 이동" % Game.arena_code(i)
	Game.test("admin", last)
	Game.arena_best = maxi(Game.arena_best, i)
	close()
	Game.start_arena(i)


## 사냥터에서 지금 스테이지 보스를 바로 부른다(이미 보스전이면 그대로)
func summon_stage_boss() -> String:
	var ar := _arena()
	if ar == null:
		Game.feed.emit("사냥터에서만 사용 가능합니다", Color(1.0, 0.6, 0.5))
		return "사냥터에서만 사용 가능합니다"
	if ar.mode == "boss":
		return "이미 보스전 중이다"
	if not ar.summon_phase_boss(true, 3):
		return "지금은 소환할 수 없다(%s)" % ar.mode
	return "%s 최종 보스 소환: %s" % [Game.arena_code(), String(ar._boss.get("name", ""))]


## 사냥터에서 돌발 몹 러시(25~35마리)를 바로 일으킨다
func trigger_rush() -> String:
	var ar := _arena()
	if ar == null:
		return "사냥터에서만 사용 가능합니다"
	var n: int = ar.rush()
	return "몹 러시 %d마리" % n if n > 0 else "지금은 러시를 부를 수 없다(%s)" % ar.mode


## 성장 카드 전종(기본 스탯 5 + 지속 스킬 3)에 n레벨씩(골드는 쓰지 않는다). 공격 속도는 상한에서 멈춘다. 늘린 레벨 합
func upgrade_all(n: int) -> int:
	var total := 0
	for id in Game.UPG_IDS:
		var before := Game.upg_level(id)
		Game.upgrades[id] = before + n
		if id == "aspd":
			var cap_lv := int(ceil(float(Game.upg_def("aspd")["cap"]) / float(Game.upg_def("aspd")["per_level"])))
			Game.upgrades[id] = maxi(before, mini(before + n, cap_lv)) if before < cap_lv else before
			total += n      # 상한에 막혀도 '눌렀다'는 기준으로 센다(실제 레벨은 상한)
			continue
		total += Game.upg_level(id) - before
	var p := _player()
	if p != null and p.get("hp") != null:
		p.hp = Game.max_hp()
	return total


func reset_upgrades() -> String:
	for id in Game.UPG_IDS:
		Game.upgrades[id] = 0
	return "성장 카드 %d종 Lv.0" % Game.UPG_IDS.size()


func _toggle_arena(which: String) -> void:
	var ar := _arena()
	if which == "hunt":
		if ar != null:
			ar.toggle_hunt()
		else:
			Game.auto_hunt = not Game.auto_hunt
	else:
		if ar != null:
			ar.toggle_auto_boss()
		else:
			Game.auto_boss = not Game.auto_boss
	_done("자동 사냥 %s · 보스 자동 %s" % ["ON" if Game.auto_hunt else "OFF", "ON" if Game.auto_boss else "OFF"])


func preview_warning() -> void:
	var dg := _dungeon()
	if dg != null:
		dg.warning("미리보기")
	else:
		WarningBand.make(self)
		Sfx.play("warning", 1.0, 0.5)


func on_key(e: InputEvent) -> bool:
	if key(e, [KEY_F1, KEY_QUOTELEFT]):
		close()
		return true
	if key(e, [KEY_Q]):
		set_tab((tab + 1) % TABS.size())
		return true
	return false
