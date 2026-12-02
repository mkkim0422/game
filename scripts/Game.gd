extends Node
## 전역 상태(자동 로드). 선택한 주인공, 마스터 데이터, 씬 전환, 개발용 캡처를 담당한다.

const TITLE := "res://scenes/Title.tscn"
const TOWN := "res://scenes/TownPlaza.tscn"
const DUNGEON := "res://scenes/DungeonRun.tscn"
const OPEN_FROM_START := ["a1_s01", "a1_s02", "a1_s03", "a1_s04", "a1_s05"]   # 초기 테스트용 기본 개방
const GOLD := Color(0.93, 0.76, 0.36)
const INK := Color(0.06, 0.06, 0.1, 0.93)
const BOLD := preload("res://assets/fonts/Galmuri11-Bold.ttf")
const GRADES := ["common", "uncommon", "rare", "legendary", "mythic"]

var gender := "male"            # male | female
var armor_look := "wanderer"    # player_progression.armor.looks[].id
var level := 1
var weapon_class := "greatsword"
var weapon_grade := "common"
var armor_grade := "common"
var weapon_enhance := 0
var armor_enhance := 0
# 장착: 무기 원소(희귀 이상), 개조 룬 3슬롯. 빈 문자열이면 없음
var weapon_element := ""
var rune_form := ""
var rune_modifier := ""
var rune_catalyst := ""
var shake := 0.0                # 카메라 흔들림 세기(px). ShakeCamera가 읽고 줄인다
var unlocked: Dictionary = {}   # 마일스톤 해금 id -> true
# 진행 상황(아직 저장 파일 없음 — 게임을 끄면 초기화)
var xp := 0
var gold := 0
var materials: Dictionary = {}  # 재료·열쇠 id -> 개수
var runes_owned: Dictionary = {}
var cleared: Dictionary = {}    # 스테이지 id -> 클리어 횟수
var rescued: Dictionary = {}    # 구출한 NPC id -> true
var run: Dictionary = {}        # 진행 중인 던전 한 판. 마을에서는 비어 있다

var combat: Dictionary = {}
var stages: Dictionary = {}
var dev: Dictionary = {}        # `-- --key=value` 로 넘긴 개발용 인자

var base_time_scale := 1.0      # 개발용 배속(--speed=3). 히트스톱이 끝나면 이 값으로 돌아온다
var _fade: ColorRect
var _busy := false


func _ready() -> void:
	combat = _load_json("res://data/combat_build_master.json")
	stages = _load_json("res://data/stages_master.json")
	_setup_input()
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	_read_dev_args()


func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("데이터를 열 수 없음: " + path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


func _setup_input() -> void:
	var keys := {
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"interact": [KEY_E], "dash": [KEY_SPACE], "cancel": [KEY_ESCAPE],
	}
	for action in ["attack", "skill"]:
		InputMap.add_action(action)
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for code in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = code
			InputMap.action_add_event(action, ev)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("attack", click)
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("skill", right)


func goto(scene: String) -> void:
	if _busy:
		return
	_busy = true
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.35)
	await t.finished
	get_tree().change_scene_to_file(scene)
	await get_tree().process_frame
	t = create_tween()
	t.tween_property(_fade, "color:a", 0.0, 0.45)
	await t.finished
	_busy = false


# ---------------------------------------------------------------- 능력치 공식 (player_progression.formulas)
func grade_mult(grade: String) -> float:
	return float(combat["grades"][grade]["power_mult"])


func attack() -> float:
	var p: Dictionary = combat["player_progression"]
	var w: Dictionary = combat["weapon_classes"][weapon_class]
	return float(w["base_attack"]) * pow(float(p["aether_level"]["attack_growth_per_level"]), level - 1) \
		* grade_mult(weapon_grade) * pow(float(p["enhancement"]["mult_per_step"]), weapon_enhance)


func max_hp() -> float:
	var p: Dictionary = combat["player_progression"]
	return maxf(10.0, float(p["aether_level"]["base_max_hp"]) * pow(float(p["aether_level"]["max_hp_growth_per_level"]), level - 1) \
		* grade_mult(armor_grade) * pow(float(p["enhancement"]["mult_per_step"]), armor_enhance) + bless("max_hp"))


func armor_value() -> float:
	var p: Dictionary = combat["player_progression"]
	return float(p["armor"]["base_armor_value"]) * grade_mult(armor_grade) * pow(float(p["enhancement"]["mult_per_step"]), armor_enhance)


## 받는 피해 감소율: min(0.6, 방어도 / (방어도 + 60 × 스테이지 적 피해 배율))
func damage_reduction() -> float:
	var scale := 1.0
	var st: Dictionary = run.get("stage", {})
	if st.get("enemy_scale") != null:
		scale = float(st["enemy_scale"]["damage"])
	return minf(0.6, armor_value() / (armor_value() + 60.0 * scale))


func effective_dps() -> float:
	var crit: Dictionary = combat["player_progression"]["crit"]
	var w: Dictionary = combat["weapon_classes"][weapon_class]
	return attack() * float(w["basic_dps_mult"]) * (1.0 + float(crit["base_chance"]) * (float(crit["base_mult"]) - 1.0))


func combat_power() -> int:
	return int((effective_dps() * 2.5) + (max_hp() * 0.4) + (armor_value() * 3.0))


# ---------------------------------------------------------------- 장착·룬
func weapon() -> Dictionary:
	return combat["weapon_classes"][weapon_class]


func set_weapon(id: String) -> void:
	weapon_class = id
	rune_form = ""      # 형태 룬은 무기마다 다르다


func set_grade(grade: String) -> void:
	weapon_grade = grade
	if GRADES.find(grade) < 2:
		weapon_element = ""     # 원소는 희귀 이상 무기에만 붙는다


func set_element(element: String) -> void:
	weapon_element = element
	if element != "" and GRADES.find(weapon_grade) < 2:
		weapon_grade = "rare"


func _find(list: Array, id: String) -> Dictionary:
	for item in list:
		if item["id"] == id:
			return item
	return {}


func form_rune() -> Dictionary:
	return _find(weapon()["form_runes"], rune_form)


func modifier() -> Dictionary:
	return _find(combat["skill_runes"]["modifier_pool"], rune_modifier)


func catalyst() -> Dictionary:
	return _find(combat["skill_runes"]["catalyst_pool"], rune_catalyst)


## 촉매 룬의 수치 하나. 없으면 0
func cat(key: String) -> float:
	return float(catalyst().get("stat", {}).get(key, 0.0))


## 형태 룬이 적용된 최종 우클릭 스킬: change의 값이 skill의 같은 키를 덮어쓴다
func skill_def() -> Dictionary:
	var s: Dictionary = weapon()["skill"].duplicate(true)
	var form := form_rune()
	if not form.is_empty():
		s.merge(form["change"], true)
		s["name"] = "%s (%s)" % [s["name"], form["name"]]
	return s


func skill_cooldown() -> float:
	return float(skill_def().get("cooldown", 6.0)) * (1.0 + cat("skill_cooldown")) * maxf(0.3, 1.0 + bless("skill_cooldown"))


func skill_max_charges() -> int:
	return 1 + int(cat("skill_charges"))


func crit_chance() -> float:
	return float(combat["player_progression"]["crit"]["base_chance"]) + bless("crit_chance")


func crit_mult() -> float:
	return float(combat["player_progression"]["crit"]["base_mult"]) + cat("crit_mult")


func element_color(element: String) -> Color:
	if combat["elements"].has(element):
		return Color(combat["elements"][element]["color"])
	return Color(0.75, 0.85, 1.0)


func weapon_icon() -> Texture2D:
	return load(weapon()["icons"][weapon_grade])


# ---------------------------------------------------------------- 스테이지·던전 한 판(run)
func stage(id: String) -> Dictionary:
	var d := _find(stages["stages"], id)
	return d if not d.is_empty() else _find(stages["hidden_dungeons"], id)


## 잠겨 있으면 이유를, 열려 있으면 빈 문자열을 돌려준다
func stage_lock_reason(st: Dictionary) -> String:
	if dev.has("unlockall"):
		return ""
	if st.has("mode"):      # 열쇠 던전
		var need: Dictionary = stage(st["requires_stage"])
		if not cleared.has(st["requires_stage"]):
			return "%d-%d '%s' 클리어 필요" % [need["act"], need["stage"], need["name"]]
		for key in st["entry_cost"]:
			if int(materials.get(key, 0)) < int(st["entry_cost"][key]):
				return "%s %d개 필요 (보유 %d)" % [stages["keys"][key]["name"], st["entry_cost"][key], materials.get(key, 0)]
		return ""
	if OPEN_FROM_START.has(st["id"]) or st["requires"] == null or cleared.has(st["requires"]):
		return ""
	var prev: Dictionary = stage(st["requires"])
	return "%d-%d '%s' 클리어 필요" % [prev["act"], prev["stage"], prev["name"]]


func start_run(id: String, contracts: Array) -> void:
	var st := stage(id)
	if st.has("entry_cost") and not dev.has("unlockall"):
		for key in st["entry_cost"]:
			materials[key] = int(materials.get(key, 0)) - int(st["entry_cost"][key])
	run = {"stage": st, "contracts": contracts.duplicate(), "blessings": {}, "stat": {}, "kills": 0,
		"picks_left": int(st.get("blessing_picks", 0)), "revive_used": false, "seed": randi()}
	goto(DUNGEON)


func end_run() -> void:
	run = {}
	test("returned_to_town")
	goto(TOWN)
	if dev.has("untiltown"):
		dev["delay"] = "2.5"
		_dev_shot()


## 자동 테스트용 기록: --testlog 를 주면 표준 출력에 한 줄씩 남긴다
var test_count: Dictionary = {}
func test(event: String, detail := "") -> void:
	test_count[event] = int(test_count.get(event, 0)) + 1
	if dev.has("testlog") and int(test_count[event]) <= int(dev.get("testmax", "6")):
		print("TEST %s %s" % [event, detail])


## 자동 테스트용 화면 저장: --snaps=접두사 를 주면 .shots/접두사_tag.png 로 태그당 한 번 저장
var _snapped: Dictionary = {}
func snap(tag: String, delay := 0.0) -> void:
	if not dev.has("snaps") or _snapped.has(tag):
		return
	_snapped[tag] = true
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("C:/game/.shots/%s_%s.png" % [dev["snaps"], tag])


## 이번 판에서 고른 축복의 수치 합. 마을에서는 0
func bless(key: String) -> float:
	return float(run.get("stat", {}).get(key, 0.0))


func add_blessing(id: String) -> void:
	var b := _find(combat["blessings"]["pool"], id)
	run["blessings"][id] = int(run["blessings"].get(id, 0)) + 1
	for key in b["stat"]:
		run["stat"][key] = float(run["stat"].get(key, 0.0)) + float(b["stat"][key])


func contracts() -> Array:
	return combat["risk_contracts"]["pool"]


## 고른 위험도 계약의 수치 합
func contract(key: String, chosen: Array = run.get("contracts", [])) -> float:
	var total := 0.0
	for c in contracts():
		if chosen.has(c["id"]):
			total += float(c["stat"].get(key, 0.0))
	return total


func contract_reward(chosen: Array = run.get("contracts", [])) -> float:
	var total := 0.0
	for c in contracts():
		if chosen.has(c["id"]):
			total += float(c["reward"])
	return total


func xp_to_next(lv: int = level) -> int:
	return int(round(80.0 * pow(lv, 1.6) / 10.0) * 10.0)


## 경험치를 더하고 오른 레벨 수를 돌려준다
func add_xp(amount: int) -> int:
	var ups := 0
	var top := int(combat["player_progression"]["aether_level"]["max"])
	xp += amount
	while level < top and xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		ups += 1
	return ups


func type_name(st: Dictionary) -> String:
	if st.has("mode"):
		return "열쇠 던전"
	if st.has("boss") and st["boss"]["kind"] == "final_boss":
		return "최종 보스"
	return {"normal": "일반", "elite": "정예", "mid_boss": "중간 보스", "act_boss": "액트 보스"}[st["type"]]


# ---------------------------------------------------------------- 타격감
func hitstop(seconds := 0.04) -> void:
	if Engine.time_scale < base_time_scale:
		return
	Engine.time_scale = 0.05 * base_time_scale
	await get_tree().create_timer(seconds / base_time_scale, true, false, true).timeout
	Engine.time_scale = base_time_scale


func add_shake(amount: float) -> void:
	shake = maxf(shake, amount)


func looks() -> Array:
	return combat["player_progression"]["armor"]["looks"]


func look_info(id: String) -> Dictionary:
	for l in looks():
		if l["id"] == id:
			return l
	return looks()[0]


# ---------------------------------------------------------------- UI 공용
func panel_style(border := GOLD, bg := INK) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(2)
	s.set_content_margin_all(7)
	return s


func label(text: String, size := 12, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 3)
	return l


# ---------------------------------------------------------------- 개발용: 화면 캡처
# 예) godot --path . -- --scene=town --at=800,400 --shot=C:/tmp/town.png --delay=1.5
func _read_dev_args() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		dev[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if dev.has("gender"):
		gender = dev["gender"]
	if dev.has("look"):
		armor_look = dev["look"]
	if dev.has("weapon"):
		set_weapon(dev["weapon"])
	if dev.has("grade"):
		set_grade(dev["grade"])
	if dev.has("element") and combat["elements"].has(dev["element"]):
		set_element(dev["element"])
	rune_form = dev.get("form", rune_form)
	rune_modifier = dev.get("mod", rune_modifier)
	rune_catalyst = dev.get("cat", rune_catalyst)
	if dev.has("level"):
		level = int(dev["level"])
	if dev.has("agrade"):
		armor_grade = dev["agrade"]
	if dev.has("enh"):
		weapon_enhance = int(dev["enh"])
		armor_enhance = int(dev["enh"])
	if dev.get("scene", "") == "town":
		get_tree().change_scene_to_file.call_deferred(TOWN)
	if dev.has("run"):      # --run=a1_s05 --contracts=rc_swift,rc_brutal : 던전으로 바로 들어간다
		var chosen: Array = Array(dev["contracts"].split(",")) if dev.has("contracts") else []
		start_run.call_deferred(dev["run"], chosen)
	if dev.has("press"):
		for action in dev["press"].split(","):
			Input.action_press(action)
	if dev.has("speed"):
		base_time_scale = float(dev["speed"])
		Engine.time_scale = base_time_scale
	if dev.has("untiltown"):
		# 던전을 끝내고 마을로 돌아오면 캡처하고 끝낸다. 너무 오래 걸리면 포기
		get_tree().create_timer(float(dev.get("maxtime", "400"))).timeout.connect(func() -> void:
			print("TEST TIMEOUT ", test_count)
			get_tree().quit())
	elif dev.has("shot"):
		_dev_shot()


func _dev_shot() -> void:
	await get_tree().create_timer(float(dev.get("delay", "1.5"))).timeout
	await RenderingServer.frame_post_draw
	# burst=N 이면 4프레임 간격으로 N장을 연속 저장한다(_0, _1, ...) — 움직임 확인용
	var n := int(dev.get("burst", "1"))
	for i in n:
		var path: String = dev["shot"] if n == 1 else dev["shot"].replace(".png", "_%d.png" % i)
		get_viewport().get_texture().get_image().save_png(path)
		for f in int(dev.get("gap", "4")):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
	print("SFX ", Sfx.play_count)
	var pl := get_tree().current_scene.get_node_or_null("Player")
	if pl != null and dev.has("where"):      # --where : 끝날 때 플레이어 위치(ref 좌표)를 찍는다
		print("TEST where %d,%d" % [int(pl.global_position.x / 0.615), int(pl.global_position.y / 0.615)])
	if dev.has("testlog"):
		print("TEST SUMMARY ", test_count)
	get_tree().quit()
