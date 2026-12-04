extends Node

signal feed(text: String, color: Color)      # 화면 왼쪽 아래 획득 로그 한 줄(HUD가 받는다)
signal leveled(new_level: int)
## 전역 상태(자동 로드). 선택한 주인공, 마스터 데이터, 씬 전환, 개발용 캡처를 담당한다.

const TITLE := "res://scenes/Title.tscn"
const TOWN := "res://scenes/TownPlaza.tscn"
const DUNGEON := "res://scenes/DungeonRun.tscn"
const ARENA := "res://scenes/ArenaRun.tscn"
const UPG_IDS := ["atk", "aspd", "crit", "critdmg", "hp"]      # [장비 · 성장] 영구 골드 성장 5종
const SKILL_IDS := ["blade", "field", "drone", "molotov", "boomerang", "main"]      # 판 한정 보조 무기(3지선다)
const OPEN_FROM_START := ["a1_s01", "a1_s02", "a1_s03", "a1_s04", "a1_s05"]   # 초기 테스트용 기본 개방
const GOLD := Color(0.93, 0.76, 0.36)
const INK := Color(0.06, 0.06, 0.1, 0.93)      # (예전 어두운 창 바탕. panel_style이 밝은 크림으로 바꿔 그린다)
# ---- 밝은 캐주얼 UI 팔레트(모두 0.95 이하: HDR 글로우 임계 1.05에 닿지 않는다)
const CREAM := Color(0.95, 0.92, 0.82)          # 창 바탕(따뜻한 크림·아이보리)
const CREAM_HI := Color(0.95, 0.88, 0.62)       # 고른 줄 바탕(연한 금빛)
const ROYAL := Color(0.2, 0.36, 0.78)           # 제목 띠·주 버튼(로열 블루)
const ROYAL_D := Color(0.12, 0.22, 0.52)
const GOLD_EDGE := Color(0.82, 0.6, 0.2)        # 둥근 금테
const GOLD_EDGE_D := Color(0.58, 0.38, 0.1)     # 금테 아래쪽(베벨 그림자)
const TEXT_DARK := Color(0.17, 0.17, 0.32)      # 진한 남색 글씨
const TEXT_OUTLINE := Color(0.95, 0.93, 0.86)   # 글씨 테두리(밝은 크림)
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
var shake_from := 0.0           # 이번 흔들림의 처음 세기(감쇠 속도 계산용)
var shake := 0.0                # 카메라 흔들림 세기(px). ShakeCamera가 읽고 줄인다
var kick := Vector2.ZERO        # 카메라 방향 반동(px). 공격 방향으로 밀렸다가 ShakeCamera가 되돌린다
var unlocked: Dictionary = {}   # 마일스톤 해금 id -> true
# 진행 상황(아직 저장 파일 없음 — 게임을 끄면 초기화)
var xp := 0
var gold := 0
var materials: Dictionary = {}  # 재료·열쇠 id -> 개수
var runes_owned: Dictionary = {}
var cleared: Dictionary = {}    # 스테이지 id -> 클리어 횟수
var rescued: Dictionary = {}    # 구출한 NPC id -> true
var run: Dictionary = {}        # 진행 중인 던전 한 판. 마을에서는 비어 있다
# 보유 장비. 한 점 = {"uid", "slot": weapon|armor|trinket, "cls"(무기만), "grade", "enhance", "element"}
var inventory: Array = []
var equipped: Dictionary = {"weapon": -1, "armor": -1, "ring1": -1, "ring2": -1, "earring": -1, "helm": -1, "neck": -1, "gloves": -1, "boots": -1}   # 장착 칸 -> uid (-1이면 없음)
# 옷장: 전투 스탯과 무관한 외형. 모자·염색은 한 번 해금하면 계속 쓴다
var hats_owned: Dictionary = {}
var dyes_owned: Dictionary = {}
var hat := ""                   # 쓴 모자 id
var advanced := false           # 1차 전직을 마쳤는가(세 무기 계열이 한꺼번에 전직한다)
## 관리자 패널(F1)의 런타임 치트. 저장하지 않는다(to_save에 없음). 끄면 원래 능력치로 바로 돌아온다
var cheat: Dictionary = {"god": false, "inf_res": false, "no_cd": false, "drop100": false, "move": 1.0, "atk": 1.0, "zoom": 0.0}
## 관리자 패널 '본캐 세이브 보호': 패널을 처음 열면 켜진다(기본 ON). 켜져 있는 동안 자동 저장이 멈춘다. 이번 실행에만 적용
var admin_save_guard := false
var admin_seen := false
var stats: Dictionary = {"str": 0, "agi": 0, "vit": 0, "wis": 0}   # 찍은 스탯 포인트
var stat_points := 0            # 아직 안 찍은 포인트
var pets_owned: Dictionary = {}  # 펫 id -> 펫 레벨(1~5)
var pet := ""                   # 데리고 다니는 펫 id ("" = 없음)
var hat_show := true            # false면 모자를 벗어 머리카락이 보인다
var hair_dye := ""              # 머리 염색 id ("" = 원래 색)
var cloth_dye := ""             # 의상·망토 염색 id
var trinket_grade := ""         # 장착한 장신구 등급. 없으면 빈 문자열
var pity := 0.0                 # 연금 천장 게이지 0~100. 100이면 다음 연성이 신화 확정
var plaza_buff := 0             # 광장의 축복이 남은 원정 횟수
var crafts := 0                 # 지금까지 연성한 횟수
var _next_uid := 1
var expedition_day := 1         # 원정 일차. 던전을 클리어하고 돌아올 때마다 1씩 오른다
var supply_claimed := 0         # 지금까지 받은 일차 보급 횟수(받을 수 있는 횟수 = 일차 - 받은 횟수)
var bounties: Array = []        # 현상수배 의뢰 3개 {type, target, need, have, limit, reward}
var loop_phase := 0             # 자동 순환 검증(--loop)이 어디까지 갔는가
# ---- 방치형 전투 루프(아레나): 스테이지 1-1~3-10 · 자동 사냥 · 하단 실시간 골드 성장
var arena_stage := 0            # 지금 스테이지(0 = 1-1 … 29 = 3-10)
var arena_best := 0             # 가장 멀리 간 스테이지
var upgrades: Dictionary = {"atk": 0, "aspd": 0, "crit": 0, "critdmg": 0, "hp": 0}   # 골드 성장 카드 레벨
var build: Dictionary = {}      # 판 한정 빌드: 보조 무기·패시브 id -> Lv(1~5). 판이 끝나면 비운다(저장하지 않는다)
var evo: Dictionary = {}        # 초월 진화한 보조 무기 id -> true
var auto_card := false          # 3지선다 자동 선택
var slot_lv: Dictionary = {}    # [장비 · 성장] 6부위 슬롯 레벨(장비를 바꿔 껴도 남는다)
var pet_team: Array = []        # 동행 펫(최대 2마리). 비어 있으면 보유 펫에서 지상 1 + 공중 1을 자동으로 고른다
var auto_hunt := true           # [자동 사냥 ON/OFF]
var auto_boss := false          # [보스 자동 도전 ON/OFF]
var buy_mode := 1               # 구매 배수 1 | 10 | 0(MAX)
var calm_fx := false            # 자동 전투 중: 역경직·흔들림·카메라 킥·줌 펀치를 약하게(Player가 매 틱 맞춘다)
var return_arena := false       # 특수 던전(비룡 둥지·황금 목장)을 끝내면 아레나로 돌아온다
const FACILITIES_OPEN := true   # 초기 테스트용: 대장간·용광로·룬 슬롯을 처음부터 연다(스테이지 1-1~1-5 기본 개방과 같은 취지)
const ITEM_ICON := "res://assets/icons/items/alchemy_icon_r%d_c%d.png"
const MATERIAL_ICON := {"scrap": [3, 0], "mana": [3, 2], "ember": [3, 3], "heart": [3, 4], "rune": [3, 1]}
const GRADE_COLOR := {"common": Color(0.82, 0.84, 0.88), "uncommon": Color(0.45, 0.9, 0.5), "rare": Color(0.4, 0.7, 1.0),
	"legendary": Color(1.0, 0.62, 0.2), "mythic": Color(1.0, 0.35, 0.45)}
const SLOT_NAME := {"weapon": "무기", "armor": "갑옷", "ring": "반지", "earring": "귀걸이", "helm": "투구", "neck": "목걸이", "gloves": "장갑", "boots": "신발"}
const EQUIP_SLOTS := ["weapon", "armor", "ring1", "ring2", "earring", "helm", "neck", "gloves", "boots"]      # 뒤 넷은 [장비 · 성장] 6부위용
const EQUIP_NAME := {"weapon": "무기", "armor": "갑옷", "ring1": "반지 1", "ring2": "반지 2", "earring": "귀걸이", "helm": "투구", "neck": "목걸이", "gloves": "장갑", "boots": "신발"}
const WEAPON_KEYS := ["greatsword", "bow", "staff"]      # 숫자 키 1~3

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
	new_game()
	_setup_glow()
	_install_theme()
	get_tree().node_added.connect(_on_node_added)
	# 물리 틱을 화면 주사율에 맞춘다(아래 _sync_tick_rate). 창을 다른 모니터로 옮겨도 따라가게 1초마다 다시 본다
	var tick_timer := Timer.new()
	tick_timer.wait_time = 1.0
	tick_timer.ignore_time_scale = true
	tick_timer.autostart = true
	tick_timer.timeout.connect(_sync_tick_rate)
	add_child(tick_timer)
	_sync_tick_rate.call_deferred()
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


## 2D 글로우: HDR 1.05 이상으로 그린 것(이펙트의 순백 코어 등)만 은은하게 번진다. HUD·창(캔버스 층 1 이상)은 번지지 않는다
var world_env: WorldEnvironment
func _setup_glow() -> void:
	var gcfg: Dictionary = combat["player_base"]["glow"]
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = int(gcfg["canvas_max_layer"])
	env.glow_enabled = true
	env.glow_hdr_threshold = float(gcfg["hdr_threshold"])
	env.glow_intensity = float(gcfg["intensity"])
	env.glow_bloom = float(gcfg["bloom"])
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


## 관리자 패널: F1 또는 ` 키로 어디서든 열고 닫는다(제목 화면 제외)
var admin: AdminPanel
func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo and (e.physical_keycode == KEY_F1 or e.physical_keycode == KEY_QUOTELEFT)):
		return
	get_viewport().set_input_as_handled()
	toggle_admin()


func toggle_admin() -> AdminPanel:
	if admin != null and is_instance_valid(admin):
		admin.close()
		return null
	var sc := get_tree().current_scene
	if sc == null or sc.get("player") == null:
		return null
	if not admin_seen:
		admin_seen = true
		admin_save_guard = true      # 기본 ON: 테스트로 준 레벨·아이템이 본캐 저장에 덮어써지지 않게
	admin = AdminPanel.new()
	add_child(admin)
	var opened := admin
	admin.closed.connect(func() -> void:
		opened.queue_free()
		if admin == opened:
			admin = null)
	test("admin_open")
	return admin


func _setup_input() -> void:
	var keys := {
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"interact": [KEY_E], "dash": [KEY_SPACE], "sprint": [KEY_SHIFT], "cancel": [KEY_ESCAPE], "inventory": [KEY_I],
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
	# Tab은 던전의 전체 지도 키다. 엔진 기본 UI 포커스 이동(ui_focus_next/prev)이 가로채지 않게 뗀다
	for action in ["ui_focus_next", "ui_focus_prev"]:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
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
		* grade_mult(weapon_grade) * pow(float(p["enhancement"]["mult_per_step"]), weapon_enhance) * (1.0 + plaza_attack()) * (1.0 + gear("attack_pct")) \
		* (1.0 + stat("attack_pct")) * upg_value("atk") * (1.0 + pet_collection("atk")) * gear6_mult("atk") * (1.0 + run_mod("gloves")) * main_atk_mult() * float(cheat["atk"])


func max_hp() -> float:
	var p: Dictionary = combat["player_progression"]
	return maxf(10.0, float(p["aether_level"]["base_max_hp"]) * pow(float(p["aether_level"]["max_hp_growth_per_level"]), level - 1) \
		* grade_mult(armor_grade) * pow(float(p["enhancement"]["mult_per_step"]), armor_enhance) * (1.0 + gear("max_hp_pct")) * (1.0 + adv("max_hp_pct")) * upg_value("hp") * (1.0 + pet_collection("hp")) * gear6_mult("hp") * (1.0 + run_mod("armor")) + bless("max_hp") + stat("max_hp"))


# ---------------------------------------------------------------- 전직(승급)
func advancement() -> Dictionary:
	return combat["player_progression"]["advancement"]


## 전직 조건: 레벨 + 지정 스테이지(1막 최종 보스) 클리어. 저장된 진행 상황으로 그때그때 판정한다
func can_advance() -> bool:
	var a := advancement()
	return not advanced and level >= int(a["require_level"]) and int(cleared.get(String(a["require_stage"]), 0)) > 0


## 전직 의식. 세 무기 계열이 한꺼번에 전직하고 기념 모자 3종이 옷장에 열린다. 곧바로 저장한다
func advance() -> bool:
	if not can_advance():
		return false
	advanced = true
	for cls in advancement()["classes"]:
		hats_owned[String(advancement()["classes"][cls]["hat"])] = true
	test("advanced", "기사 · 호크아이 · 아크메이지")
	Save.save()
	return true


## 지금 든 무기의 전직 정의(전직 전이면 빈 Dictionary)
func adv_class(cls := "") -> Dictionary:
	if not advanced:
		return {}
	return advancement()["classes"].get(cls if cls != "" else weapon_class, {})


## 전직 패시브 수치 하나. 전직 전이거나 없는 키면 0
func adv(key: String) -> float:
	return float(adv_class().get("passive", {}).get(key, 0.0))


## 직업 이름: 전직 전 전사·궁수·마법사, 전직 후 기사·호크아이·아크메이지
func class_title(cls := "") -> String:
	var id := cls if cls != "" else weapon_class
	var a := adv_class(id)
	return String(a["name"]) if not a.is_empty() else String(combat["weapon_classes"][id]["class_name"])


## 우클릭이 지금 전직 각성기인가(형태 룬을 끼우면 룬 스킬이 우선한다)
func skill_awakened() -> bool:
	return advanced and form_rune().is_empty() and adv_class().has("skill")


func armor_value() -> float:
	var p: Dictionary = combat["player_progression"]
	return float(p["armor"]["base_armor_value"]) * grade_mult(armor_grade) * pow(float(p["enhancement"]["mult_per_step"]), armor_enhance) * (1.0 + gear("armor_pct")) + stat("armor")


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
	return attack() * float(w["basic_dps_mult"]) * (1.0 + (float(crit["base_chance"]) + trinket_crit()) * (float(crit["base_mult"]) - 1.0))


func combat_power() -> int:
	return int((effective_dps() * 2.5) + (max_hp() * 0.4) + (armor_value() * 3.0))


# ---------------------------------------------------------------- 장착·룬
func weapon() -> Dictionary:
	return combat["weapon_classes"][weapon_class]


func set_weapon(id: String) -> void:
	weapon_class = id
	rune_form = ""      # 형태 룬은 무기마다 다르다


## 숫자 키 1~3: 그 직업의 무기 중 가장 좋은 것(등급 → 강화 순)으로 바꿔 든다. 가진 것이 없으면 false
func switch_class(cls: String, save := true) -> bool:
	var best: Dictionary = {}
	for it in inventory:
		if it["slot"] == "weapon" and it["cls"] == cls:
			if best.is_empty() or GRADES.find(it["grade"]) * 100 + int(it["enhance"]) > GRADES.find(best["grade"]) * 100 + int(best["enhance"]):
				best = it
	if best.is_empty():
		return false
	if int(equipped["weapon"]) != int(best["uid"]):
		equipped["weapon"] = best["uid"]
		apply_equipped()
		if save:      # 자동 전투의 각성기 순환은 1초에도 몇 번씩 바꾸므로 저장하지 않는다(다음 자동 저장에 실린다)
			Save.save()
	test("weapon_switch", item_name(best))
	return true


## HUD의 무기 칸 글: "1 대검  2 활  3 지팡이" (든 무기는 대괄호, 없는 무기는 ×)
func weapon_slots_text() -> String:
	var out: Array = []
	for i in WEAPON_KEYS.size():
		var cls: String = WEAPON_KEYS[i]
		var has := false
		for it in inventory:
			if it["slot"] == "weapon" and it["cls"] == cls:
				has = true
		var n: String = combat["weapon_classes"][cls]["name"]
		out.append(("[%d %s]" if cls == weapon_class else ("%d %s" if has else "%d %s×")) % [i + 1, n])
	return "   ".join(out)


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
	if skill_awakened():
		return adv_class()["skill"].duplicate(true)
	var s: Dictionary = weapon()["skill"].duplicate(true)
	var form := form_rune()
	if not form.is_empty():
		s.merge(form["change"], true)
		s["name"] = "%s (%s)" % [s["name"], form["name"]]
	return s


func skill_cooldown(def: Dictionary = {}) -> float:
	var s := def if not def.is_empty() else skill_def()
	return float(s.get("cooldown", 6.0)) * (1.0 + cat("skill_cooldown")) * maxf(0.3, 1.0 + bless("skill_cooldown")) * (1.0 - minf(0.5, gear("skill_cdr"))) \
		/ (1.0 + upg_value("aspd") * float(upg_def("aspd")["skill_share"]))


func skill_max_charges() -> int:
	return 1 + int(cat("skill_charges"))


## 치명타 확률은 100%가 상한. 넘친 만큼은 crit_mult()에 치명타 피해로 옮겨 간다
func crit_chance() -> float:
	return minf(1.0, _crit_raw())


func _crit_raw() -> float:
	return float(combat["player_progression"]["crit"]["base_chance"]) + bless("crit_chance") + trinket_crit() + stat("crit_chance") + upg_value("crit")


func crit_overflow() -> float:
	return maxf(0.0, _crit_raw() - 1.0)


func crit_mult() -> float:
	return float(combat["player_progression"]["crit"]["base_mult"]) + cat("crit_mult") + gear("crit_mult") + adv("crit_mult") \
		+ upg_value("critdmg") + crit_overflow() * float(upg_def("crit")["overflow_to_mult"])


func element_color(element: String) -> Color:
	if combat["elements"].has(element):
		return Color(combat["elements"][element]["color"])
	return Color(0.75, 0.85, 1.0)


func weapon_icon() -> Texture2D:
	return load(weapon()["icons"][weapon_grade])


# ---------------------------------------------------------------- 장비 보관·장착
func alchemy() -> Dictionary:
	return combat["alchemy"]


## 새 게임: 진행 상황을 지우고 기본 장비(일반 무기 5종·일반 갑옷)와 초기 재료를 준다
func new_game() -> void:
	level = 1
	xp = 0
	gold = 0
	materials = {}
	runes_owned = {}
	cleared = {}
	rescued = {}
	unlocked = {}
	run = {}
	inventory = []
	equipped = {"weapon": -1, "armor": -1, "ring1": -1, "ring2": -1, "earring": -1, "helm": -1, "neck": -1, "gloves": -1, "boots": -1}
	hats_owned = {}
	dyes_owned = {}
	hat = ""
	advanced = false
	stats = {"str": 0, "agi": 0, "vit": 0, "wis": 0}
	stat_points = 0
	pets_owned = {}
	pet = ""
	hat_show = true
	hair_dye = ""
	cloth_dye = ""
	pity = 0.0
	plaza_buff = 0
	crafts = 0
	_next_uid = 1
	rune_form = ""
	rune_modifier = ""
	rune_catalyst = ""
	expedition_day = 1
	supply_claimed = 0
	bounties = []
	arena_stage = 0
	arena_best = 0
	upgrades = {"atk": 0, "aspd": 0, "crit": 0, "critdmg": 0, "hp": 0}
	slot_lv = {}
	auto_card = false
	reset_build()
	pet_team = []
	auto_hunt = true
	auto_boss = true      # [보스직행] 기본 ON: 게이지가 차면 그 단계 보스가 바로 나온다
	buy_mode = 1
	fill_bounties()
	var st: Dictionary = alchemy()["starter"]
	for key in st["materials"]:
		materials[key] = int(st["materials"][key])
	for cls in st["weapons"]:
		var it := add_item("weapon", "common", cls)
		if equipped["weapon"] == -1:
			equipped["weapon"] = it["uid"]
	equipped["armor"] = add_item("armor", "common")["uid"]
	apply_equipped()


func add_item(slot: String, grade: String, cls := "", element := "", act := 0) -> Dictionary:
	if slot == "trinket":      # 예전 이름(연금 마법진의 장신구): 반지나 귀걸이 중 하나가 나온다
		slot = "ring" if randf() < 0.6 else "earring"
	var it := {"uid": _next_uid, "slot": slot, "cls": cls, "grade": grade, "enhance": 0, "element": element, "opts": {}, "unique": ""}
	it["opts"] = roll_options(slot, grade, act if act > 0 else int(open_acts()[-1]))
	_next_uid += 1
	inventory.append(it)
	return it


## 부위별 기본 스탯 + 랜덤 옵션 줄. 막이 높을수록, 등급이 높을수록 수치가 크다
func roll_options(slot: String, grade: String, act: int) -> Dictionary:
	var gd: Dictionary = combat["gear"]
	var def: Dictionary = gd["options"].get(slot, {})
	if def.is_empty():
		return {}
	var k := float(gd["act_mult"][clampi(act, 1, 3) - 1]) * float(gd["grade_mult"][grade])
	var out: Dictionary = {}
	for key in def["base"]:
		out[key] = snappedf(float(def["base"][key]) * k, 0.001)
	var range_: Array = gd["lines"][slot][grade]
	var keys: Array = def["pool"].keys()
	keys.shuffle()
	for i in mini(keys.size(), randi_range(int(range_[0]), int(range_[1]))):
		var v = def["pool"][keys[i]]
		if v is Array:
			# [최소, 최대]로 적힌 옵션은 그 범위를 벗어나지 않는다. 막·등급이 높을수록 위쪽에서 나온다(70%는 막·등급, 30%는 운)
			var k_max := float(gd["act_mult"][2]) * float(gd["grade_mult"]["mythic"])
			var t := clampf((k - 1.0) / (k_max - 1.0) * 0.7 + randf() * 0.3, 0.0, 1.0)
			out[keys[i]] = snappedf(lerpf(float(v[0]), float(v[1]), t), 0.001)
		else:
			out[keys[i]] = snappedf(float(v) * k * randf_range(0.85, 1.15), 0.001)
	return out


## 고정 옵션이 붙은 고유 장비 한 점을 만든다(인벤토리에 넣지 않는다)
func make_unique(id: String) -> Dictionary:
	var u: Dictionary = combat["gear"]["uniques"][id]
	var it := {"uid": _next_uid, "slot": u["slot"], "cls": String(u.get("cls", "")), "grade": u["grade"], "enhance": 0,
		"element": String(u.get("element", "")), "opts": u["opts"].duplicate(), "unique": id}
	_next_uid += 1
	return it


## 바닥에 떨어질 장비 한 점을 만든다(인벤토리에 넣지 않는다). 무기는 70% 확률로 지금 든 직업의 것
func make_drop_item(grade: String, act: int) -> Dictionary:
	var slot := _weighted(expedition()["drops"]["gear_slot_weights"])
	var cls := ""
	var element := ""
	if slot == "weapon":
		cls = weapon_class if randf() < float(expedition()["drops"]["smart_drop"]) else combat["weapon_classes"].keys()[randi() % combat["weapon_classes"].size()]
		if combat["grades"][grade]["element"]:
			element = combat["elements"].keys()[randi() % combat["elements"].size()]
	var it := {"uid": _next_uid, "slot": slot, "cls": cls, "grade": grade, "enhance": 0, "element": element, "opts": roll_options(slot, grade, act), "unique": ""}
	_next_uid += 1
	return it


func item(uid: int) -> Dictionary:
	for it in inventory:
		if int(it["uid"]) == uid:
			return it
	return {}


## 그 장비가 들어갈 수 있는 장착 칸들
func slots_for(it: Dictionary) -> Array:
	return ["ring1", "ring2"] if it["slot"] == "ring" else [it["slot"]]


func is_equipped(it: Dictionary) -> bool:
	for s in slots_for(it):
		if int(equipped.get(s, -1)) == int(it["uid"]):
			return true
	return false


## 끼울 칸: 반지는 빈 칸이 있으면 빈 칸, 둘 다 차 있으면 1번 칸과 바꾼다
func equip_slot(it: Dictionary) -> String:
	for s in slots_for(it):
		if int(equipped.get(s, -1)) == -1:
			return s
	return slots_for(it)[0]


## 장착한 장비 5칸의 옵션 합. 강화 +1마다 옵션 수치가 10%씩 커진다. 옷장 도감 보너스도 여기에 더한다
func gear(key: String) -> float:
	var total := 0.0
	var per := float(combat["gear"]["enchant"]["option_per_step"])
	for s in EQUIP_SLOTS:
		var it := item(int(equipped.get(s, -1)))
		if not it.is_empty() and it.get("opts", {}).has(key):
			total += float(it["opts"][key]) * pow(1.0 + per, int(it["enhance"]))
	var col: Dictionary = combat["gear"]["collection"]
	if col.has(key):
		total += float(col[key]) * (hats_owned.size() + dyes_owned.size())
	return total


func option_text(it: Dictionary) -> Array:
	var out: Array = []
	var per := float(combat["gear"]["enchant"]["option_per_step"])
	for key in it.get("opts", {}):
		out.append("%s +%.1f%%" % [combat["gear"]["option_names"].get(key, key), float(it["opts"][key]) * pow(1.0 + per, int(it["enhance"])) * 100.0])
	return out


func item_color(it: Dictionary) -> Color:
	return Color(combat["gear"]["unique_color"]) if String(it.get("unique", "")) != "" else GRADE_COLOR[it["grade"]]


func item_name(it: Dictionary) -> String:
	var base: String = SLOT_NAME[it["slot"]]
	if it["slot"] == "weapon":
		base = combat["weapon_classes"][it["cls"]]["name"]
	var text := "%s %s" % [combat["grades"][it["grade"]]["name"], base]
	if String(it.get("unique", "")) != "":
		text = "[고유] %s" % combat["gear"]["uniques"][it["unique"]]["name"]
	if int(it["enhance"]) > 0:
		text += " +%d" % int(it["enhance"])
	if String(it["element"]) != "":
		text += " (%s)" % combat["elements"][it["element"]]["name"]
	return text


func item_icon(it: Dictionary) -> Texture2D:
	var order: int = GRADES.find(it["grade"])
	if it["slot"] == "weapon":
		return load(combat["weapon_classes"][it["cls"]]["icons"][it["grade"]])
	if ["helm", "neck", "gloves", "boots"].has(it["slot"]):
		return GearIcons.icon(String(it["slot"]), String(it["grade"]))
	return load(ITEM_ICON % [1 if it["slot"] == "armor" else 2, order])


## 무기 강화 오라(+7 푸른, +9 황금, +11 붉은 신화). 없으면 빈 사전
func weapon_aura() -> Dictionary:
	var out: Dictionary = {}
	for a in combat["gear"]["enchant"]["aura"]:
		if weapon_enhance >= int(a["at"]):
			out = a
	return out


func material_icon(id: String) -> Texture2D:
	var rc: Array = MATERIAL_ICON.get(id, MATERIAL_ICON["rune"])
	return load(ITEM_ICON % rc)


func material_name(id: String) -> String:
	if stages["materials"].has(id):
		return stages["materials"][id]["name"]
	if stages["keys"].has(id):
		return stages["keys"][id]["name"]
	for group in ["scrolls", "items", "dyes", "hats"]:
		if combat["gear"][group].has(id):
			return combat["gear"][group][id]["name"]
	return id


## 장착 슬롯의 내용을 전투에 쓰는 변수(weapon_class, weapon_grade …)로 옮긴다
func apply_equipped() -> void:
	var w := item(int(equipped["weapon"]))
	if not w.is_empty():
		if weapon_class != w["cls"]:
			weapon_class = w["cls"]
			if _find(weapon()["form_runes"], rune_form).is_empty():
				rune_form = ""
		weapon_grade = w["grade"]
		weapon_enhance = int(w["enhance"])
		weapon_element = w["element"]
	var a := item(int(equipped["armor"]))
	if not a.is_empty():
		armor_grade = a["grade"]
		armor_enhance = int(a["enhance"])


## 개발용 인자(--weapon, --grade …)로 바꾼 값을 장착 장비에도 반영한다
func sync_equipped_from_vars() -> void:
	var w := item(int(equipped["weapon"]))
	if not w.is_empty():
		w["cls"] = weapon_class
		w["grade"] = weapon_grade
		w["enhance"] = weapon_enhance
		w["element"] = weapon_element
	var a := item(int(equipped["armor"]))
	if not a.is_empty():
		a["grade"] = armor_grade
		a["enhance"] = armor_enhance


func equip(uid: int) -> void:
	var it := item(uid)
	if it.is_empty() or is_equipped(it):
		return
	equipped[equip_slot(it)] = uid
	apply_equipped()
	Save.save()


## 그 장비를 끼웠을 때의 전투력
func power_with(it: Dictionary) -> int:
	var slot := equip_slot(it)
	var keep: int = equipped[slot]
	var form := rune_form
	equipped[slot] = it["uid"]
	apply_equipped()
	var p := combat_power()
	equipped[slot] = keep
	apply_equipped()
	rune_form = form
	return p


## 예전 이름. 지금은 장착한 장비 옵션의 치명타 확률 합
func trinket_crit() -> float:
	return gear("crit_chance")


## 광장의 축복(신화 연성 보상): 남은 원정 동안 공격력 증가
func plaza_attack() -> float:
	var on: bool = run.get("plaza_buff", false) if not run.is_empty() else plaza_buff > 0
	return float(alchemy()["mythic_blessing"]["attack_mult"]) if on else 0.0


# ---------------------------------------------------------------- 연금 마법진
func slot_cost(material: String) -> int:
	return int(alchemy()["slot_cost"][material])


## 재료 3칸으로 치를 수 있는가 (같은 재료를 여러 칸에 넣으면 합쳐서 센다)
func alchemy_need(mats: Array) -> Dictionary:
	var need: Dictionary = {}
	for m in mats:
		if m != "":
			need[m] = int(need.get(m, 0)) + slot_cost(m)
	return need


func alchemy_ready(mats: Array) -> bool:
	if mats.has(""):
		return false
	var need := alchemy_need(mats)
	for m in need:
		if int(materials.get(m, 0)) < int(need[m]):
			return false
	return true


func alchemy_score(mats: Array) -> int:
	var total := 0
	for m in mats:
		if m != "":
			total += int(stages["materials"][m]["score"])
	return total


## 등급별 확률(합 1.0). 천장이 찼으면 신화 100%
func alchemy_odds(mats: Array, rune: String) -> Dictionary:
	var a := alchemy()
	var out: Dictionary = {}
	if pity >= 100.0:
		for g in GRADES:
			out[g] = 1.0 if g == "mythic" else 0.0
		return out
	var lo := float(a["score_range"][0])
	var hi := float(a["score_range"][1])
	var t := clampf((alchemy_score(mats) - lo) / (hi - lo), 0.0, 1.0)
	var sum := 0.0
	for g in GRADES:
		var wgt := lerpf(float(a["weights_low"][g]), float(a["weights_high"][g]), t)
		if rune != "" and (g == "legendary" or g == "mythic"):
			wgt *= float(a["rune_high_grade_mult"])
		out[g] = wgt
		sum += wgt
	for g in GRADES:
		out[g] = float(out[g]) / sum
	return out


func pity_gain(mats: Array) -> float:
	var a := alchemy()
	var lo := float(a["score_range"][0])
	var hi := float(a["score_range"][1])
	return lerpf(float(a["pity_per_craft"][0]), float(a["pity_per_craft"][1]), clampf((alchemy_score(mats) - lo) / (hi - lo), 0.0, 1.0))


## 연성 한 번. target: weapon | armor | trinket. 재료가 모자라면 빈 사전
func alchemy_craft(mats: Array, rune: String, target: String) -> Dictionary:
	if not alchemy_ready(mats):
		return {}
	var odds := alchemy_odds(mats, rune)
	var guaranteed := pity >= 100.0
	var need := alchemy_need(mats)
	for m in need:
		materials[m] = int(materials[m]) - int(need[m])
	var roll := randf()
	var grade := "common"
	var acc := 0.0
	for g in GRADES:
		acc += float(odds[g])
		if roll <= acc:
			grade = g
			break
	if dev.has("forcegrade"):
		grade = dev["forcegrade"]
	var element := ""
	if target == "weapon" and combat["grades"][grade]["element"]:
		element = String(_find(combat["skill_runes"]["modifier_pool"], rune).get("element", ""))
		if element == "":
			element = combat["elements"].keys()[randi() % combat["elements"].size()]
	var cls := ""
	if target == "weapon":
		cls = combat["weapon_classes"].keys()[randi() % combat["weapon_classes"].size()]
	var it := add_item(target, grade, cls, element)
	crafts += 1
	if grade == "mythic":
		pity = 0.0
		plaza_buff = int(alchemy()["mythic_blessing"]["runs"])
	else:
		pity = minf(100.0, pity + pity_gain(mats))
	test("craft", "%s%s · 천장 %.0f%%" % [item_name(it), " (천장 확정)" if guaranteed else "", pity])
	Save.save()
	return it


# ---------------------------------------------------------------- 분해 용광로
## 장착하지 않은 장비 중 고른 등급들
func dismantle_targets(grades: Array) -> Array:
	return inventory.filter(func(it) -> bool: return grades.has(it["grade"]) and not is_equipped(it))


## '일반~희귀 일괄 분해' 대상: 장착하지 않은 일반·고급·희귀 장비 가운데 강화하지 않은(+0) 것만.
## +1 이상 강화한 장비와 전설·신화·고유 장비는 어떤 경우에도 들어가지 않는다.
const BULK_GRADES := ["common", "uncommon", "rare"]

func bulk_dismantle_targets() -> Array:
	return inventory.filter(func(it) -> bool:
		return BULK_GRADES.has(it["grade"]) and int(it.get("enhance", 0)) <= 0 and String(it.get("unique", "")) == "" and not is_equipped(it))


func bulk_dismantle_preview() -> Dictionary:
	var gain: Dictionary = {}
	for it in bulk_dismantle_targets():
		var d: Dictionary = alchemy()["dismantle"][it["grade"]]
		for key in d:
			gain[key] = float(gain.get(key, 0)) + float(d[key])
	return gain


func bulk_dismantle() -> Dictionary:
	var targets := bulk_dismantle_targets()
	var gain := bulk_dismantle_preview()
	for it in targets:
		inventory.erase(it)
	for key in gain:
		if key == "pity":
			pity = minf(100.0, pity + float(gain[key]))
		else:
			materials[key] = int(materials.get(key, 0)) + int(gain[key])
	gain["count"] = targets.size()
	test("bulk_dismantle", "%d점 → %s · 천장 %.0f%%" % [targets.size(), str(gain), pity])
	Save.save()
	return gain


## 분해하면 얻는 것: {"scrap": n, ..., "pity": n}
func dismantle_preview(grades: Array) -> Dictionary:
	var gain: Dictionary = {}
	for it in dismantle_targets(grades):
		var d: Dictionary = alchemy()["dismantle"][it["grade"]]
		for key in d:
			gain[key] = float(gain.get(key, 0)) + float(d[key])
	return gain


func dismantle(grades: Array) -> Dictionary:
	var targets := dismantle_targets(grades)
	var gain := dismantle_preview(grades)
	for it in targets:
		inventory.erase(it)
	for key in gain:
		if key == "pity":
			pity = minf(100.0, pity + float(gain[key]))
		else:
			materials[key] = int(materials.get(key, 0)) + int(gain[key])
	gain["count"] = targets.size()
	test("dismantle", "%d점 → %s · 천장 %.0f%%" % [targets.size(), str(gain), pity])
	Save.save()
	return gain


# ---------------------------------------------------------------- 대장간 강화
func enhance_max() -> int:
	return int(combat["player_progression"]["enhancement"]["max"])




## 러쉬 인챈트: 이 수치까지는 100% 안전하다
func enchant_safe(it: Dictionary) -> int:
	return int(combat["gear"]["enchant"]["safe"][it["slot"]])


## 지금 수치에서 주문서를 발랐을 때의 성공 확률(바르기 직전 수치 기준). 안전 구간이면 1.0
func enchant_chance(it: Dictionary) -> float:
	var over := int(it["enhance"]) - enchant_safe(it)
	if over <= 0:      # 지금 수치가 안전 수치 이하면(무기·갑옷 +6, 장신구 +3 포함) 실패하지 않는다
		return 1.0
	var table: Array = combat["gear"]["enchant"]["chance_main" if it["slot"] == "weapon" or it["slot"] == "armor" else "chance_accessory"]
	return float(table[mini(over - 1, table.size() - 1)])


func scroll_count(id: String) -> int:
	return int(materials.get(id, 0))


## 주문서 한 장을 바른다. 판정 순서: ① 바르기 직전 수치로 안전/확률 판정 → ② 실패면 주문서 종류와 무관하게 파괴
## → ③ 통과하면 주문서 종류에 따라 수치 변동(하한 +0). 결과는 즉시 저장한다(연출 전에 꺼도 되돌릴 수 없다).
## 반환: {} = 바를 수 없음, 아니면 {"ok", "destroyed", "from", "to", "delta", "name", "shards"}
func enchant(uid: int, scroll: String) -> Dictionary:
	var it := item(uid)
	var def: Dictionary = combat["gear"]["scrolls"].get(scroll, {})
	if it.is_empty() or def.is_empty() or scroll_count(scroll) <= 0:
		return {}
	materials[scroll] = scroll_count(scroll) - 1
	var from := int(it["enhance"])
	var chance := enchant_chance(it)
	var roll := randf()
	if dev.has("enchantroll"):      # --enchantroll=0.99 : 판정 주사위 고정(테스트용)
		roll = float(dev["enchantroll"])
	var res := {"ok": true, "destroyed": false, "from": from, "to": from, "delta": 0, "name": item_name(it), "chance": chance, "shards": 0}
	if chance < 1.0 and roll >= chance:
		res["ok"] = false
		res["destroyed"] = true
		res["shards"] = 1 + from / 2
		materials["broken_crystal"] = int(materials.get("broken_crystal", 0)) + int(res["shards"])
		_destroy_item(it)
	else:
		var delta := randi_range(int(def["min"]), int(def["max"]))
		if dev.has("enchantdelta"):
			delta = clampi(int(dev["enchantdelta"]), int(def["min"]), int(def["max"]))
		it["enhance"] = clampi(from + delta, 0, enhance_max())
		res["to"] = int(it["enhance"])
		res["delta"] = int(it["enhance"]) - from
	apply_equipped()
	Save.save()
	test("enchant", "%s %s: +%d → %s (확률 %d%%)" % [res["name"], def["name"], from, "파괴" if res["destroyed"] else "+%d" % int(res["to"]), int(chance * 100.0)])
	return res


## 장비가 부서졌다. 끼고 있던 무기·갑옷이면 다른 것을 끼우고, 하나도 없으면 일반 등급을 하나 쥐여 준다(빈손이 되지 않게)
func _destroy_item(it: Dictionary) -> void:
	var slot: String = it["slot"]
	var cls: String = it["cls"]
	for s in EQUIP_SLOTS:
		if int(equipped[s]) == int(it["uid"]):
			equipped[s] = -1
	inventory.erase(it)
	if (slot == "weapon" or slot == "armor") and int(equipped[slot]) == -1:
		var pick: Dictionary = {}
		for other in inventory:
			if other["slot"] == slot and (pick.is_empty() or (slot == "weapon" and other["cls"] == cls and pick["cls"] != cls)):
				pick = other
		if pick.is_empty():
			pick = add_item(slot, "common", cls)
		equipped[slot] = pick["uid"]


func rune_slot_open(slot: String) -> bool:
	return FACILITIES_OPEN or unlocked.has(combat["skill_runes"]["slots"][slot]["unlock"])


## 그 슬롯에 지금 끼울 수 있는 룬 목록. 형태 룬은 무기에 딸린 3종, 나머지는 보유한 것만
func rune_choices(slot: String) -> Array:
	if slot == "form":
		return weapon()["form_runes"]
	var pool: Array = combat["skill_runes"]["modifier_pool" if slot == "modifier" else "catalyst_pool"]
	return pool.filter(func(r) -> bool: return runes_owned.has(r["id"]))


# ---------------------------------------------------------------- 저장할 내용
func to_save() -> Dictionary:
	return {"version": 2, "hats_owned": hats_owned, "dyes_owned": dyes_owned, "hat": hat, "hat_show": hat_show, "hair_dye": hair_dye, "cloth_dye": cloth_dye,
		"gender": gender, "armor_look": armor_look, "level": level, "xp": xp, "gold": gold, "advanced": advanced,
		"stats": stats, "stat_points": stat_points, "pets_owned": pets_owned, "pet": pet,
		"materials": materials, "runes_owned": runes_owned, "cleared": cleared, "rescued": rescued, "unlocked": unlocked,
		"inventory": inventory, "equipped": equipped, "next_uid": _next_uid, "pity": pity, "plaza_buff": plaza_buff, "crafts": crafts,
		"runes": {"form": rune_form, "modifier": rune_modifier, "catalyst": rune_catalyst},
		"expedition_day": expedition_day, "supply_claimed": supply_claimed, "bounties": bounties,
		"arena": {"stage": arena_stage, "best": arena_best, "upgrades": upgrades.duplicate(), "auto_hunt": auto_hunt, "auto_boss": auto_boss, "buy_mode": buy_mode, "slot_lv": slot_lv.duplicate(), "auto_card": auto_card},
		"pet_team": pet_team}


## 저장 파일 내용을 적용한다. 없는 항목은 새 게임 기본값을 그대로 둔다(버전이 올라가도 옛 저장이 깨지지 않게)
func from_save(d: Dictionary) -> void:
	new_game()
	gender = d.get("gender", gender)
	armor_look = d.get("armor_look", armor_look)
	level = int(d.get("level", level))
	advanced = bool(d.get("advanced", false))
	xp = int(d.get("xp", xp))
	gold = int(d.get("gold", gold))
	pity = float(d.get("pity", pity))
	plaza_buff = int(d.get("plaza_buff", plaza_buff))
	crafts = int(d.get("crafts", crafts))
	expedition_day = maxi(1, int(d.get("expedition_day", expedition_day)))
	supply_claimed = clampi(int(d.get("supply_claimed", supply_claimed)), 0, expedition_day)
	if d.get("bounties") is Array:
		bounties = []
		for raw in d["bounties"]:
			var b := _clean_bounty(raw)
			if not b.is_empty() and bounties.size() < 3:
				bounties.append(b)
		fill_bounties()
	for key in ["materials", "runes_owned", "cleared", "rescued", "unlocked"]:
		if d.get(key) is Dictionary:
			var clean: Dictionary = {}
			for k2 in d[key]:
				clean[k2] = int(d[key][k2]) if (key == "materials" or key == "cleared") else d[key][k2]
			set(key, clean)
	for key in ["hats_owned", "dyes_owned"]:
		if d.get(key) is Dictionary:
			var owned: Dictionary = {}
			for k3 in d[key]:
				if combat["gear"]["hats" if key == "hats_owned" else "dyes"].has(k3):
					owned[k3] = true
			set(key, owned)
	hat = String(d.get("hat", ""))
	if not hats_owned.has(hat):
		hat = ""
	hat_show = bool(d.get("hat_show", true))
	hair_dye = String(d.get("hair_dye", ""))
	cloth_dye = String(d.get("cloth_dye", ""))
	if not dyes_owned.has(hair_dye):
		hair_dye = ""
	if not dyes_owned.has(cloth_dye):
		cloth_dye = ""
	if d.get("inventory") is Array and not d["inventory"].is_empty():
		inventory = []
		var migrated := 0
		for raw in d["inventory"]:
			if not (raw is Dictionary) or not GRADES.has(raw.get("grade", "")):
				continue
			var slot := String(raw.get("slot", ""))
			var cls := String(raw.get("cls", ""))
			var opts: Dictionary = {}
			if raw.get("opts") is Dictionary:
				for k4 in raw["opts"]:
					if combat["gear"]["option_names"].has(k4):
						opts[k4] = float(raw["opts"][k4])
			if slot == "trinket":      # 예전 장신구(치명타 반지) → 반지
				slot = "ring"
				opts = {"crit_chance": float(alchemy()["trinket"]["crit_chance"].get(raw["grade"], 0.02))}
				migrated += 1
			if not SLOT_NAME.has(slot):
				continue
			if slot == "weapon" and not combat["weapon_classes"].has(cls):
				# 없어진 무기(쌍단검·전투 해머)는 같은 등급·같은 강화 수치의 대검으로 바꾼다. 그 밖의 알 수 없는 무기는 버린다
				if cls != "daggers" and cls != "hammer":
					continue
				cls = "greatsword"
				migrated += 1
			var unique := String(raw.get("unique", ""))
			if not combat["gear"]["uniques"].has(unique):
				unique = ""
			inventory.append({"uid": int(raw.get("uid", 0)), "slot": slot, "cls": cls, "grade": raw["grade"],
				"enhance": clampi(int(raw.get("enhance", 0)), 0, enhance_max()), "element": String(raw.get("element", "")), "opts": opts, "unique": unique})
		_next_uid = int(d.get("next_uid", 1))
		for it in inventory:
			_next_uid = maxi(_next_uid, int(it["uid"]) + 1)
		var eq: Dictionary = d.get("equipped", {})
		for slot in equipped:      # 새 칸(반지 1·2, 귀걸이)이 저장 파일에 없어도 -1로 채워진다
			var from_key: String = "trinket" if slot == "ring1" and not eq.has("ring1") else slot
			equipped[slot] = int(eq.get(from_key, -1))
			var got := item(int(equipped[slot]))
			if got.is_empty() or not slots_for(got).has(slot):
				equipped[slot] = -1
		if int(equipped["ring1"]) != -1 and int(equipped["ring1"]) == int(equipped["ring2"]):
			equipped["ring2"] = -1
		for slot in ["weapon", "armor"]:       # 무기·갑옷은 비워 두지 않는다
			if int(equipped[slot]) == -1:
				for it in inventory:
					if it["slot"] == slot:
						equipped[slot] = it["uid"]
						break
		if migrated > 0:
			test("save_migrated", "장비 %d점 변환" % migrated)
	# 없어진 무기(쌍단검·해머)의 형태 룬은 보유 목록에서 지운다
	var known: Dictionary = {}
	for w in combat["weapon_classes"].values():
		for rune in w["form_runes"]:
			known[rune["id"]] = true
	for rune in combat["skill_runes"]["modifier_pool"] + combat["skill_runes"]["catalyst_pool"]:
		known[rune["id"]] = true
	for id in runes_owned.keys():
		if not known.has(id):
			runes_owned.erase(id)
	var r: Dictionary = d.get("runes", {})
	apply_equipped()
	rune_form = String(r.get("form", ""))
	rune_modifier = String(r.get("modifier", ""))
	rune_catalyst = String(r.get("catalyst", ""))
	if form_rune().is_empty():
		rune_form = ""
	# 스탯: 스탯이 없던 예전 저장은 (레벨-1)×3점을 소급해 준다. 있으면 그대로(모르는 키·음수는 버린다)
	if d.get("stats") is Dictionary:
		for k5 in stats:
			stats[k5] = maxi(0, int(d["stats"].get(k5, 0)))
		stat_points = maxi(0, int(d.get("stat_points", 0)))
	else:
		stat_points = (level - 1) * int(stat_cfg()["points_per_level"])
		if level > 1:
			test("stats_migrated", "Lv.%d → 포인트 %d" % [level, stat_points])
	# 펫: 알 수 없는 펫은 버리고 레벨은 1~5로. 레벨 조건 펫은 지금 레벨로 바로 연다(예전 저장 포함)
	if d.get("pets_owned") is Dictionary:
		for k6 in d["pets_owned"]:
			if combat["pets"]["defs"].has(k6):
				pets_owned[k6] = clampi(int(d["pets_owned"][k6]), 1, int(combat["pets"]["max_level"]))
	pet = String(d.get("pet", ""))
	if not pets_owned.has(pet):
		pet = ""
	check_pet_unlocks()
	if d.get("arena") is Dictionary:      # 방치형 루프 진행(예전 저장에는 없다 → 1-1·성장 0)
		var ar: Dictionary = d["arena"]
		arena_stage = clampi(int(ar.get("stage", 0)), 0, arena_count() - 1)
		arena_best = clampi(int(ar.get("best", arena_stage)), arena_stage, arena_count() - 1)
		if ar.get("upgrades") is Dictionary:
			upgrades = {}
			for k7 in UPG_IDS:
				upgrades[k7] = maxi(0, int(ar["upgrades"].get(k7, 0)))
		auto_hunt = bool(ar.get("auto_hunt", true))
		auto_boss = bool(ar.get("auto_boss", true))
		buy_mode = int(ar.get("buy_mode", 1)) if [0, 1, 10].has(int(ar.get("buy_mode", 1))) else 1
		auto_card = bool(ar.get("auto_card", false))
		slot_lv = {}
		if ar.get("slot_lv") is Dictionary:
			for k8 in ar["slot_lv"]:
				slot_lv[String(k8)] = maxi(1, int(ar["slot_lv"][k8]))
	pet_team = []
	if d.get("pet_team") is Array:
		for id in d["pet_team"]:
			if pets_owned.has(String(id)) and not pet_team.has(String(id)) and pet_team.size() < pet_team_max():
				pet_team.append(String(id))
	elif pet != "":
		pet_team = [pet]


# ---------------------------------------------------------------- 레벨업 스탯
func stat_cfg() -> Dictionary:
	return combat["player_progression"]["stats"]


## 스탯 효과 하나의 합(예: "attack_pct", "max_hp"). 네 스탯의 포인트 × 포인트당 수치
func stat(key: String) -> float:
	var total := 0.0
	var defs: Dictionary = stat_cfg()["defs"]
	for id in stats:
		total += float(defs[id]["per_point"].get(key, 0.0)) * int(stats[id])
	return total


func stat_spent() -> int:
	var n := 0
	for id in stats:
		n += int(stats[id])
	return n


## 포인트 1점을 찍는다. 남은 포인트가 없으면 false
func stat_add(id: String, n := 1) -> bool:
	if not stats.has(id) or stat_points < n or n <= 0:
		return false
	stats[id] = int(stats[id]) + n
	stat_points -= n
	test("stat_add", "%s +%d (남은 %d)" % [id, n, stat_points])
	return true


## 찍은 포인트를 모두 돌려받는다
func stat_reset() -> int:
	var back := stat_spent()
	stat_points += back
	for id in stats:
		stats[id] = 0
	test("stat_reset", "%d점 반환" % back)
	return back


# ---------------------------------------------------------------- 수호 펫
func pet_def(id := "") -> Dictionary:
	return combat["pets"]["defs"].get(id if id != "" else pet, {})


func pet_level(id := "") -> int:
	return int(pets_owned.get(id if id != "" else pet, 0))


## 펫 고유 능력 효율 배율: 1 + 0.15 × (레벨 - 1)
func pet_mult(id := "") -> float:
	return 1.0 + float(combat["pets"]["per_level"]) * maxi(0, pet_level(id) - 1)


## 데리고 다니는 펫의 상시 보너스(황금 송아지의 magnet·drop_rate). 레벨 효율이 곱해진다
## 동행 중인 펫(최대 2마리)의 상시 보너스를 더한다(지금은 황금 송아지만 가진다)
func pet_bonus(key: String) -> float:
	var total := 0.0
	for id in pet_team_list():
		total += float(pet_def(id).get("bonus", {}).get(key, 0.0)) * pet_mult(id)
	return total


func unlock_pet(id: String) -> bool:
	if not combat["pets"]["defs"].has(id) or pets_owned.has(id):
		return false
	pets_owned[id] = 1
	if pet == "":
		pet = id      # 처음 얻은 펫은 바로 데리고 다닌다
	if pet_team.size() < pet_team_max() and not pet_team.has(id):
		pet_team.append(id)
	test("pet_unlock", id)
	feed.emit("새 수호 펫: %s" % pet_def(id)["name"], Color(1.0, 0.85, 0.45))
	return true


## 레벨 조건 펫(강아지 Lv.5, 요정 Lv.12)을 지금 레벨로 연다. 새로 연 펫 목록
func check_pet_unlocks() -> Array:
	var got: Array = []
	for id in combat["pets"]["order"]:
		var u: Dictionary = combat["pets"]["defs"][id]["unlock"]
		if u.has("level") and level >= int(u["level"]) and unlock_pet(id):
			got.append(id)
	return got


func set_pet(id: String) -> bool:
	if id != "" and not pets_owned.has(id):
		return false
	pet = id
	if id != "" and not pet_team.has(id):      # 대표 펫으로 고르면 동행 맨 앞에(2마리를 넘으면 가장 오래된 쪽이 쉰다)
		pet_team.push_front(id)
		while pet_team.size() > pet_team_max():
			pet_team.pop_back()
	test("pet_set", id)
	return true


## 먹이 비용(Lv.N → N+1). kind: gold | crystal. 최대 레벨이면 -1
func pet_feed_cost(id: String, kind: String) -> int:
	var lv := pet_level(id)
	if lv <= 0 or lv >= int(combat["pets"]["max_level"]):
		return -1
	return int(combat["pets"]["feed"][kind][lv - 1])


## 먹이를 주어 레벨을 1 올린다(골드 또는 부서진 에테르 결정)
func feed_pet(id: String, kind: String) -> bool:
	var cost := pet_feed_cost(id, kind)
	if cost < 0:
		return false
	if kind == "gold":
		if gold < cost:
			return false
		gold -= cost
	else:
		if int(materials.get("broken_crystal", 0)) < cost:
			return false
		materials["broken_crystal"] = int(materials["broken_crystal"]) - cost
	pets_owned[id] = pet_level(id) + 1
	test("pet_level", "%s Lv.%d" % [id, pet_level(id)])
	return true


## 가방에서 알을 쓴다: 그 펫이 없으면 부화, 이미 있으면 부서진 에테르 결정 5개로. 결과 "hatched" | "crystal" | ""
func use_egg(egg: String) -> String:
	var e: Dictionary = combat["pets"]["eggs"].get(egg, {})
	if e.is_empty() or int(materials.get(egg, 0)) <= 0:
		return ""
	if hatch_egg(egg):
		return "hatched"
	materials[egg] = int(materials[egg]) - 1
	if int(materials[egg]) <= 0:
		materials.erase(egg)
	materials["broken_crystal"] = int(materials.get("broken_crystal", 0)) + 5
	test("egg_to_crystal", egg)
	return "crystal"


## 관리자 워프: act막의 그 자리로 곧바로 들어간다. target: floor1 | floor2 | boss | lair_red | lair_blue | ranch
## floor1·floor2는 그 층의 끝 방(계단 방 — 1·2층에는 보스 방이 없다), boss는 3층 최종 보스 방, lair_*는 2층 비룡 둥지
## go=false면 run만 꾸리고 장면은 바꾸지 않는다(자가 검사용)
func warp(act_n: int, target: String, go := true) -> bool:
	var a: Dictionary = stages["acts"][clampi(act_n, 1, 3) - 1]
	drop_parked()
	if target == "ranch":
		run = {"stage": ranch_stage(), "contracts": [], "blessings": {}, "stat": {}, "kills": 0, "picks_left": 0, "revive_used": false, "seed": randi(),
			"plaza_buff": false, "floor": 1, "buffs": {}, "bonus_kills": 0, "time": 0.0, "warp": "ranch"}
	else:
		var floor_i: int = int({"floor1": 1, "floor2": 2, "boss": 3}.get(target, 2))
		var st: Dictionary = stage(String(a["stages"][-1]))
		run = {"stage": st, "contracts": [], "blessings": {}, "stat": {}, "kills": 0, "picks_left": int(st.get("blessing_picks", 0)), "revive_used": false,
			"seed": randi(), "plaza_buff": false, "floor": floor_i, "buffs": {}, "bonus_kills": 0, "time": 0.0, "warp": target}
		if target.begins_with("lair_"):
			run["warp_dragon"] = target.substr(5)
	test("warp", "%d막 %s" % [act_n, target])
	if go:
		goto(DUNGEON)
	return true


## 비룡의 알을 부화시켜 아기 비룡을 연다
func hatch_egg(egg: String) -> bool:
	var e: Dictionary = combat["pets"]["eggs"].get(egg, {})
	if e.is_empty() or int(materials.get(egg, 0)) <= 0 or pets_owned.has(String(e["pet"])):
		return false
	materials[egg] = int(materials[egg]) - 1
	if int(materials[egg]) <= 0:
		materials.erase(egg)
	return unlock_pet(String(e["pet"]))


## 자동 검증용: 저장 전후를 비교할 한 줄 요약
func digest() -> String:
	var items: Array = []
	for it in inventory:
		items.append("%s%s" % [item_name(it), "*" if is_equipped(it) else ""])
	items.sort()
	var mats: Array = []
	for key in materials:
		mats.append("%s=%d" % [key, int(materials[key])])
	mats.sort()
	var done: Array = cleared.keys()
	done.sort()
	var res: Array = rescued.keys()
	res.sort()
	var un: Array = unlocked.keys()
	un.sort()
	var ru: Array = runes_owned.keys()
	ru.sort()
	var bo: Array = []
	for b in bounties:
		bo.append("%s:%s:%d/%d:%d" % [b["type"], b["target"], int(b["have"]), int(b["need"]), int(b["limit"])])
	return "Lv%d xp%d gold%d pity%.1f buff%d power%d | %s | %s | cleared %s | rescued %s | unlocked %s | runes %s [%s/%s/%s] | day%d supply%d | %s" % [level, xp, gold, pity, plaza_buff,
		combat_power(), ", ".join(mats), ", ".join(items), ",".join(done), ",".join(res), ",".join(un), ",".join(ru), rune_form, rune_modifier, rune_catalyst,
		expedition_day, supply_claimed, " ".join(bo)]


# ---------------------------------------------------------------- 스테이지·던전 한 판(run)
func stage(id: String) -> Dictionary:
	var d := _find(stages["stages"], id)
	return d if not d.is_empty() else _find(stages["hidden_dungeons"], id)


## 관리자 진행도 보기: "" 평소 · "all" 1~3막 전 스테이지·보스방·둥지·황금 목장 모두 열림 · "fresh" 1막 시작 상태.
## 이번 실행에만 적용된다. 세이브 보호가 꺼져 있을 때만 저장에도 남긴다(admin_progress)
var progress_view := ""


func all_unlocked() -> bool:
	if progress_view == "fresh":
		return false
	return dev.has("unlockall") or progress_view == "all" or bool(unlocked.get("admin_all", false))


## 관리자: mode = "all"(전체 해금) | "fresh"(1막 시작 상태로). 저장에 남겼으면 true
func admin_progress(mode: String) -> bool:
	progress_view = mode
	var saved := false
	if not admin_save_guard:
		if mode == "all":
			unlocked["admin_all"] = true
		else:
			unlocked.erase("admin_all")
			cleared = {}
		Save.save()
		saved = true
	test("admin_progress", "%s · 저장 %s" % [mode, "함" if saved else "안 함(세이브 보호)"])
	return saved


## 잠겨 있으면 이유를, 열려 있으면 빈 문자열을 돌려준다
func stage_lock_reason(st: Dictionary) -> String:
	if all_unlocked():
		return ""
	var done: Dictionary = {} if progress_view == "fresh" else cleared
	if st.has("mode"):      # 열쇠 던전
		var need: Dictionary = stage(st["requires_stage"])
		if not done.has(st["requires_stage"]):
			return "%d막 깊이 %d '%s' 클리어 필요" % [need["act"], need["stage"], need["name"]]
		for key in st["entry_cost"]:
			if int(materials.get(key, 0)) < int(st["entry_cost"][key]):
				return "%s %d개 필요 (보유 %d)" % [stages["keys"][key]["name"], st["entry_cost"][key], materials.get(key, 0)]
		return ""
	if OPEN_FROM_START.has(st["id"]) or st["requires"] == null or done.has(st["requires"]):
		return ""
	var prev: Dictionary = stage(st["requires"])
	return "%d막 깊이 %d '%s' 클리어 필요" % [prev["act"], prev["stage"], prev["name"]]


## 귀환 포탈로 마을에 와 있는 동안 멈춰 둔 던전(DungeonRun 노드). 없으면 null
var parked: Node = null


## 귀환 포탈: 던전을 통째로 멈춰 둔 채(몬스터·지도·제단 상태 유지) 마을 광장을 연다
func portal_to_town(dungeon: Node) -> void:
	if _busy or parked != null:
		return
	_busy = true
	var dp = dungeon.get("player")
	if dp != null and is_instance_valid(dp) and dp.has_method("cancel_cast"):
		dp.cancel_cast()      # 시전 중 포탈: 공중에 뜬 채 멈추지 않게 땅으로, 남은 단계는 버린다
	get_tree().call_group("skill_fields", "queue_free")      # 잔류 장판은 그 층에만 있다
	# 화면이 어두워지는 0.3초 동안에도 던전이 돌아가면, 날아가던 공격에 적이 쓰러지다 만 채로 멈춰
	# 돌아왔을 때 한 마리가 사라진 것처럼 보였다(29 → 28). 포탈을 타는 순간 던전 전체를 멈춘다(화면은 그대로 보인다)
	dungeon.process_mode = Node.PROCESS_MODE_DISABLED
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.3)
	await t.finished
	parked = dungeon
	dungeon.set_parked(true)
	var town: Node = load(TOWN).instantiate()
	get_tree().root.add_child(town)
	get_tree().current_scene = town
	var cam := town.get_node_or_null("Player/Camera")
	if cam != null:
		cam.make_current()
	Save.save()
	test("portal_to_town")
	t = create_tween()
	t.tween_property(_fade, "color:a", 0.0, 0.4)
	await t.finished
	_busy = false


## 마을의 귀환 포탈을 타고 아까 그 던전, 그 자리로 돌아간다
func portal_return() -> void:
	if _busy or parked == null or not is_instance_valid(parked):
		return
	_busy = true
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.3)
	await t.finished
	var town := get_tree().current_scene
	get_tree().root.remove_child(town)
	town.queue_free()
	var d := parked
	parked = null
	get_tree().current_scene = d
	d.set_parked(false)
	t = create_tween()
	t.tween_property(_fade, "color:a", 0.0, 0.4)
	await t.finished
	_busy = false


## 멈춰 둔 던전을 버린다(새 원정을 떠나면 열려 있던 귀환 포탈은 닫힌다)
func drop_parked() -> void:
	if parked != null and is_instance_valid(parked):
		parked.queue_free()
	parked = null


## 그 막에서 지금 들어갈 수 있는 깊이들(스테이지 사전). 맨 뒤가 가장 깊다
func act_depths(act_index: int) -> Array:
	var out: Array = []
	for id in stages["acts"][act_index - 1]["stages"]:
		var s := stage(id)
		if stage_lock_reason(s) == "":
			out.append(s)
	return out


func start_run(id: String, contracts: Array) -> void:
	drop_parked()
	var st := stage(id)
	if st.has("entry_cost") and not all_unlocked():
		for key in st["entry_cost"]:
			materials[key] = int(materials.get(key, 0)) - int(st["entry_cost"][key])
	if not dev.has("run"):
		apply_equipped()       # 무기 거치대에서 시험하던 설정은 훈련용이다. 원정은 실제 장착 장비로 간다
	run = {"stage": st, "contracts": contracts.duplicate(), "blessings": {}, "stat": {}, "kills": 0,
		"picks_left": int(st.get("blessing_picks", 0)), "revive_used": false, "seed": randi(), "plaza_buff": plaza_buff > 0,
		"floor": int(dev.get("floor", "1")), "buffs": {}, "bonus_kills": 0, "time": 0.0}
	plaza_buff = maxi(0, plaza_buff - 1)
	goto(DUNGEON)


## 비밀 던전 '에테르 황금 목장'의 스테이지 사전. 지금까지 깬 가장 깊은 곳의 몬스터가 황금 수호자로 나온다
func ranch_stage() -> Dictionary:
	var base: Dictionary = stage("a1_s01")
	for s in stages["stages"]:
		if cleared.has(s["id"]) and int(s["recommended_power"]) > int(base["recommended_power"]):
			base = s
	var st: Dictionary = base.duplicate(true)
	for key in ["boss", "milestone", "first_clear_bonus", "reward", "requires", "entry_cost"]:
		st.erase(key)
	st["id"] = "ranch"
	st["name"] = String(combat["gear"]["ranch"]["name"])
	st["mode"] = "ranch"
	st["type"] = "hidden"
	st["key_drop_chance"] = 0.0
	return st


func hidden_keys() -> int:
	return int(materials.get("hidden_key", 0))


## 히든 던전 열쇠 하나를 써서 황금 목장으로 들어간다. 열쇠가 없으면 false
## free: 관리자 황금 차원문(열쇠를 쓰지 않는다)
func start_ranch(free := false) -> bool:
	var no_key := free or all_unlocked()
	if hidden_keys() < int(combat["gear"]["ranch"]["key_cost"]) and not no_key:
		return false
	drop_parked()
	if not no_key:
		materials["hidden_key"] = hidden_keys() - int(combat["gear"]["ranch"]["key_cost"])
	apply_equipped()
	run = {"stage": ranch_stage(), "contracts": [], "blessings": {}, "stat": {}, "kills": 0, "picks_left": 0, "revive_used": false, "seed": randi(),
		"plaza_buff": false, "floor": 1, "buffs": {}, "bonus_kills": 0, "time": 0.0}
	Save.save()
	test("ranch_enter", "남은 열쇠 %d" % hidden_keys())
	goto(DUNGEON)
	return true


func end_run() -> void:
	run = {}
	Save.save()
	if return_arena:      # 아레나 상단 버튼으로 들어간 특수 던전: 끝나면 사냥터로 돌아온다
		return_arena = false
		test("returned_to_arena")
		start_arena()
		return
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
	if not dev.has("snaps") or _snapped.has(tag) or DisplayServer.get_name() == "headless":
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
## 1234567 → "1,234,567"
func commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## 지금 쓸 카메라 줌: 관리자 패널의 런타임 줌(0이면 없음) 또는 기본값(0.90)
func camera_zoom() -> float:
	return float(cheat["zoom"]) if float(cheat["zoom"]) > 0.0 else float(combat["player_base"]["camera"].get("zoom", 1.0))


func level_cap() -> int:
	return int(combat["player_progression"]["aether_level"]["max"])


func add_xp(amount: int) -> int:
	var ups := 0
	var top := level_cap()
	xp += amount
	if amount > 0:
		feed.emit("경험치 +%s" % commas(amount), Color(0.6, 0.9, 1.0))
	while level < top and xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		ups += 1
		stat_points += int(stat_cfg()["points_per_level"])
		leveled.emit(level)
		feed.emit("레벨 업! Lv.%d  (스탯 +%d)" % [level, int(stat_cfg()["points_per_level"])], Color(1.0, 0.9, 0.4))
	if ups > 0:
		check_pet_unlocks()
	return ups


func type_name(st: Dictionary) -> String:
	if st.has("mode"):
		return "열쇠 던전"
	if st.has("boss") and st["boss"]["kind"] == "final_boss":
		return "최종 보스"
	return {"normal": "일반", "elite": "정예", "mid_boss": "중간 보스", "act_boss": "액트 보스"}[st["type"]]


# ---------------------------------------------------------------- 타격감
func hitstop(seconds := 0.04) -> void:
	if calm_fx:      # 자동 전투: 역경직을 최소로(어지럼 방지)
		seconds *= float(idle_cfg()["arena"]["calm_fx"]["hitstop"])
		if seconds < 0.012:
			return
	if Engine.time_scale < base_time_scale:
		return
	Engine.time_scale = 0.05 * base_time_scale
	await get_tree().create_timer(seconds / base_time_scale, true, false, true).timeout
	Engine.time_scale = base_time_scale


## 화면 흔들림. 전투 중의 흔들림은 player_base.camera의 min~max px로 눌러 담는다(멀미 방지). ui = true는 연성·강화 같은 화면 연출이라 그대로 둔다
func add_shake(amount: float, ui := false) -> void:
	if not ui:
		var c: Dictionary = combat["player_base"]["camera"]
		amount = clampf(amount, float(c["min"]), float(c["max"]))
		if calm_fx:
			amount *= float(idle_cfg()["arena"]["calm_fx"]["shake"])
	shake = maxf(shake, amount)
	shake_from = shake


func add_kick(v: Vector2) -> void:
	if calm_fx:
		v *= float(idle_cfg()["arena"]["calm_fx"]["kick"])
	if v.length() > kick.length():
		kick = v


func looks() -> Array:
	return combat["player_progression"]["armor"]["looks"]


func look_info(id: String) -> Dictionary:
	for l in looks():
		if l["id"] == id:
			return l
	return looks()[0]


# ---------------------------------------------------------------- UI 공용
## 창·칸 모양: 따뜻한 크림 바탕 + 둥근 금테 + 아래쪽이 두꺼운 테(입체감) + 옅은 갈색 그림자.
## 예전 코드가 넘기던 어두운 바탕색은 크림으로(따뜻한 어두운 색 = 고른 줄 → 연한 금빛), 회색 테는 금테로 바꿔 그린다.
## 등급·속성 같은 뜻 있는 테두리 색은 살리되 크림 위에서 보이게 조금 진하게.
func panel_style(border := GOLD, bg := INK) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = ui_bg(bg)
	if border.a < 0.05:
		s.border_color = Color(GOLD_EDGE, 0.0)
	elif border.s < 0.2:
		s.border_color = GOLD_EDGE
	else:
		s.border_color = _cap(border.darkened(0.18))
	s.set_border_width_all(2)
	s.border_width_bottom = 3
	s.set_corner_radius_all(6)
	s.set_content_margin_all(7)
	s.shadow_color = Color(0.35, 0.22, 0.1, 0.22 * s.bg_color.a)
	s.shadow_size = 2
	s.shadow_offset = Vector2(0, 2)
	s.anti_aliasing = true
	return s


static func _cap(c: Color) -> Color:
	return Color(minf(c.r, 0.95), minf(c.g, 0.95), minf(c.b, 0.95), c.a)


## 바탕색 바꾸기: 어두운 바탕 → 크림(투명도는 살린다), 따뜻한 어두운 바탕(고른 줄) → 연한 금빛, 밝은 색은 0.95 아래로만
func ui_bg(bg: Color) -> Color:
	if bg.a < 0.02:
		return bg
	if bg.v < 0.42:
		var warm := bg.r > bg.b + 0.06 and bg.s > 0.3
		var base := CREAM_HI if warm else CREAM
		return Color(base, clampf(bg.a + 0.15, 0.0, 0.97))
	return _cap(bg)


## 글씨 색 바꾸기(밝은 창 위에서 읽히게): 흰·회색 → 진한 남색, 밝은 색 → 같은 색조의 진한 색. 이미 어두운 색은 그대로
func ui_ink(c: Color) -> Color:
	if c.a < 0.05 or c.v <= 0.56:
		return c
	var a := lerpf(c.a, 1.0, 0.45)
	if c.s < 0.22:
		return Color(TEXT_DARK, a)
	var v := 0.42 if (c.h > 0.08 and c.h < 0.2) else 0.5      # 금·노랑은 더 진하게(갈색빛)
	return Color.from_hsv(c.h, clampf(c.s * 1.15 + 0.15, 0.0, 1.0), v, a)


# ---------------------------------------------------------------- 캐주얼 UI: 모든 화면 글씨·버튼에 자동으로
## 새로 생긴 노드 가운데 화면(CanvasLayer) 위의 글씨·버튼을 밝은 테마로 칠하고, 버튼엔 눌렸다 튀어 오르는 움직임을 단다.
## 나중에 색을 바꿔도(theme_changed) 다시 칠한다. 메타 "ui_keep"이 있으면(파란 제목 띠·주 버튼 위 흰 글씨) 건드리지 않는다.
var ui_casual := true
var ui_styled := 0            # 자가 검사용: 지금까지 칠한 UI 노드 수
var ui_bounced := 0


func _on_node_added(n: Node) -> void:
	if not ui_casual or not (n is Label or n is Button or n is RichTextLabel):
		return
	_style_ui.call_deferred(n)


static func on_screen_ui(n: Node) -> bool:
	var p := n.get_parent()
	while p != null:
		if p is CanvasLayer:
			return true
		if p is Node2D:
			return false
		p = p.get_parent()
	return n.get_tree() != null and n.get_tree().current_scene != null and n.get_tree().current_scene is Control      # 제목 화면(Control 장면)


func _style_ui(n) -> void:      # 타입을 적지 않는다: 그 사이 지워진 노드가 넘어올 수 있다
	if not is_instance_valid(n) or not n.is_inside_tree() or not on_screen_ui(n):
		return
	var c := n as Control
	if not c.has_meta("ui_hooked"):
		c.set_meta("ui_hooked", true)
		c.theme_changed.connect(_restyle.bind(c))
		if c is Button:
			_add_bounce(c)
	_restyle(c)
	ui_styled += 1


func _restyle(c) -> void:
	if not is_instance_valid(c) or c.has_meta("ui_keep") or c.has_meta("ui_busy"):
		return
	c.set_meta("ui_busy", true)
	var keys: Array = ["font_color"] if not c is Button else ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]
	if c is RichTextLabel:
		keys = ["default_color"]
	for k in keys:
		if c.has_theme_color_override(k) or k == "font_color" or k == "default_color":
			var cur: Color = c.get_theme_color(k)
			var to := ui_ink(cur)
			if not to.is_equal_approx(cur):
				c.add_theme_color_override(k, to)
	if c.get_theme_color("font_outline_color").v < 0.5:
		c.add_theme_color_override("font_outline_color", Color(TEXT_OUTLINE, 0.85))
	if c is Label or c is Button:
		c.add_theme_constant_override("outline_size", maxi(3, c.get_theme_constant("outline_size")))
	c.remove_meta("ui_busy")


## 버튼: 마우스를 올리면 살짝 커지고, 누르면 0.92로 눌렸다 놓으면 1.08로 튀어 올랐다 제자리(쫀득)
func _add_bounce(b: Button) -> void:
	ui_bounced += 1
	var to := func(k: float, t: float, trans := Tween.TRANS_QUAD) -> void:
		if not is_instance_valid(b) or not b.is_inside_tree():
			return
		b.pivot_offset = b.size * 0.5
		if b.has_meta("ui_tw"):
			var old: Tween = b.get_meta("ui_tw")
			if old != null and old.is_valid():
				old.kill()
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2(k, k), t).set_trans(trans).set_ease(Tween.EASE_OUT)
		b.set_meta("ui_tw", tw)
	b.mouse_entered.connect(func() -> void: to.call(1.04, 0.08))
	b.mouse_exited.connect(func() -> void: to.call(1.0, 0.1))
	b.button_down.connect(func() -> void: to.call(0.92, 0.05))
	b.button_up.connect(func() -> void:
		to.call(1.08, 0.07)
		get_tree().create_timer(0.07, true, false, true).timeout.connect(func() -> void: to.call(1.0, 0.16, Tween.TRANS_BACK)))


## 버튼 모양(크림 베벨 / 로열 블루 주 버튼 / 고른 상태). state: normal·hover·pressed·disabled
func button_style(kind: String, state: String) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	var bg: Color = {"plain": Color(0.95, 0.9, 0.74), "primary": ROYAL, "on": CREAM_HI}[kind]
	if state == "hover":
		bg = _cap(bg.lightened(0.08))
	elif state == "pressed":
		bg = bg.darkened(0.08)
	elif state == "disabled":
		bg = Color(0.8, 0.78, 0.74)
	s.bg_color = bg
	s.border_color = ROYAL_D if kind == "primary" else (GOLD_EDGE if state != "disabled" else Color(0.62, 0.6, 0.58))
	s.set_border_width_all(2)
	s.border_width_bottom = 1 if state == "pressed" else 4      # 눌리면 아래 테가 얇아져 쑥 들어간 것처럼
	s.set_corner_radius_all(7)
	s.content_margin_left = 6
	s.content_margin_right = 6
	s.content_margin_top = 2 + (2 if state == "pressed" else 0)
	s.content_margin_bottom = 2
	s.anti_aliasing = true
	return s


## 앱 전체 기본 테마(직접 모양을 안 준 버튼·창·글씨도 밝게)
func _install_theme() -> void:
	var th := Theme.new()
	th.set_color("font_color", "Label", TEXT_DARK)
	th.set_color("font_outline_color", "Label", Color(TEXT_OUTLINE, 0.85))
	th.set_constant("outline_size", "Label", 3)
	for st in ["normal", "hover", "pressed", "disabled"]:
		th.set_stylebox(st, "Button", button_style("plain", st))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		th.set_color(k, "Button", TEXT_DARK)
	th.set_color("font_outline_color", "Button", Color(TEXT_OUTLINE, 0.85))
	th.set_stylebox("panel", "Panel", panel_style(GOLD_EDGE, CREAM))
	th.set_stylebox("panel", "PanelContainer", panel_style(GOLD_EDGE, CREAM))
	get_tree().root.theme = th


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
	sync_equipped_from_vars()
	if dev.has("adv"):        # --adv : 전직을 마친 상태로 시작(밸런스 테스트용)
		advanced = true
	if dev.has("level") or dev.has("stats"):
		# --level=N 이면 그 레벨의 포인트를 준다. --stats=even(기본) 이면 네 스탯에 고르게, --stats=none 이면 안 찍는다(밸런스 테스트는 기대치대로 고르게)
		stats = {"str": 0, "agi": 0, "vit": 0, "wis": 0}
		stat_points = (level - 1) * int(stat_cfg()["points_per_level"])
		if String(dev.get("stats", "even")) == "even":
			var each := stat_points / 4
			for id in stats:
				stat_add(id, each)
	if dev.has("warp"):       # --warp=3:boss : 관리자 워프로 바로 들어간다(floor1|floor2|boss|lair_red|lair_blue|ranch)
		var wp: PackedStringArray = String(dev["warp"]).split(":")
		warp.call_deferred(int(wp[0]), wp[1] if wp.size() > 1 else "boss")
	if dev.has("pets"):       # --pets=all 또는 --pets=dog,fairy : 펫을 열고 첫 번째를 데리고 다닌다. --pet=fairy 로 고른다
		var want: Array = combat["pets"]["order"] if dev["pets"] == "all" else String(dev["pets"]).split(",")
		for id in want:
			unlock_pet(String(id))
	if dev.has("pet"):
		set_pet(String(dev["pet"]) if dev["pet"] != "none" else "")
	if dev.has("petlv"):
		for id in pets_owned:
			pets_owned[id] = clampi(int(dev["petlv"]), 1, int(combat["pets"]["max_level"]))
	if dev.has("wear"):       # --wear=hat_crown --hairdye=dye_cobalt --clothdye=dye_blood : 외형을 전부 해금하고 입는다(캡처용)
		for id in combat["gear"]["hats"]:
			hats_owned[id] = true
		for id in combat["gear"]["dyes"]:
			dyes_owned[id] = true
		hat = String(dev["wear"]) if combat["gear"]["hats"].has(dev["wear"]) else ""
		hair_dye = String(dev.get("hairdye", ""))
		cloth_dye = String(dev.get("clothdye", ""))
	if dev.has("scrolls"):    # --scrolls=20 : 주문서 3종과 반지·귀걸이를 들고 시작(캡처용)
		for id in combat["gear"]["scrolls"]:
			materials[id] = int(dev["scrolls"])
		equip(int(add_item("ring", "rare")["uid"]))
		equip(int(add_item("ring", "legendary")["uid"]))
		equip(int(add_item("earring", "rare")["uid"]))
		take_item(make_unique("u_red_sword"))
	_read_dev_args_again()
	if dev.get("scene", "") == "town":
		get_tree().change_scene_to_file.call_deferred(TOWN)
	if dev.has("run"):      # --run=a1_s05 --contracts=rc_swift,rc_brutal : 던전으로 바로 들어간다
		var chosen: Array = Array(dev["contracts"].split(",")) if dev.has("contracts") else []
		if dev["run"] == "ranch":      # --run=ranch : 황금 목장으로
			start_ranch.call_deferred()
		else:
			start_run.call_deferred(dev["run"], chosen)
	if dev.has("arena"):    # --arena 또는 --arena=12 : 사냥터(그 스테이지)로 바로 들어간다. --arenatest 면 사냥터 자가 검사
		start_arena.call_deferred(int(dev["arena"]) - 1 if String(dev["arena"]).is_valid_int() and dev["arena"] != "1" else (0 if dev["arena"] == "1" else -1))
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
			var dg := get_tree().get_first_node_in_group("dungeon")
			if dg != null and dg.has_method("stuck_report"):
				print("TEST STUCK ", dg.stuck_report())
			get_tree().quit())
	elif dev.has("shot"):
		_dev_shot()
	if dev.has("jittertest"):
		_jitter_test()


## 새 게임을 시작한 뒤에도 다시 적용하는 개발용 인자
func _read_dev_args_again() -> void:
	if dev.has("give"):         # --give=scrap:50,mana:20,gold:300
		for part in dev["give"].split(","):
			var kv2: PackedStringArray = part.split(":")
			if kv2[0] == "gold":
				gold += int(kv2[1])
			else:
				materials[kv2[0]] = int(materials.get(kv2[0], 0)) + int(kv2[1])
	if dev.has("pity"):
		pity = float(dev["pity"])


## 주인공·투사체는 물리 틱에, 카메라·몬스터·연출은 그려지는 프레임에 맞춰 움직인다. 틱이 60으로 고정이면 75Hz·120Hz 화면에서
## 주인공이 안 움직이는 프레임과 두 배 움직이는 프레임이 섞여 떨려 보인다. 그래서 틱 수를 화면 주사율과 같게 둔다(60~240).
## 수치는 전부 delta를 곱해 쓰므로 틱 수가 달라져도 속도·쿨타임은 같다. 고정하려면 --tick=60.
func _sync_tick_rate() -> void:
	var hz := 60.0
	if dev.has("tick"):
		hz = float(dev["tick"])
	elif DisplayServer.get_name() != "headless":
		hz = DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
		if hz < 30.0:      # 주사율을 못 읽으면 -1
			hz = 60.0
	var ticks := clampi(roundi(hz), 60, 240)
	if Engine.physics_ticks_per_second != ticks:
		Engine.physics_ticks_per_second = ticks


## --jittertest : 한 방향으로 걷게 하고(예: --press=move_right) 그려진 프레임마다 주인공이 월드·화면에서 몇 px 움직였는지 잰다.
## 프레임마다 이동량이 고르면(편차 ≈ 0) 부드럽고, 0px 프레임과 2배 프레임이 섞이면 떨려 보인다.
func _jitter_test() -> void:
	await get_tree().create_timer(float(dev.get("wait", "0.4")), true, false, true).timeout
	var pl: Node2D = get_tree().current_scene.get_node_or_null("Player")
	if pl == null:
		return
	var world: Array = []
	var screen: Array = []
	var pw := pl.global_position
	var ps := pl.get_global_transform_with_canvas().origin
	var from := pw
	var t0 := Time.get_ticks_usec()
	for i in int(dev.get("frames", "90")):
		await get_tree().process_frame
		var w := pl.global_position
		var sc := pl.get_global_transform_with_canvas().origin
		world.append(w.distance_to(pw))
		screen.append(sc.distance_to(ps))
		pw = w
		ps = sc
	var out := "hz %.0f tick %d fps %.0f" % [DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen()), Engine.physics_ticks_per_second, Engine.get_frames_per_second()]
	for pair in [["world", world], ["screen", screen]]:
		var arr: Array = pair[1]
		var mean := 0.0
		var still := 0
		for v in arr:
			mean += v
			if v < 0.001:
				still += 1
		mean /= arr.size()
		var dev_sum := 0.0
		for v in arr:
			dev_sum += absf(v - mean)
		out += " | %s 평균 %.3f 편차 %.3f 최대 %.3f 멈춘프레임 %d/%d" % [pair[0], mean, dev_sum / arr.size(), arr.max(), still, arr.size()]
	out += " | 위치 (%.0f, %.0f) → (%.0f, %.0f)" % [from.x, from.y, pw.x, pw.y]
	out += " | 속도 %.0f px/초" % (from.distance_to(pw) / maxf(0.001, (Time.get_ticks_usec() - t0) / 1000000.0))
	out += " (velocity %.0f, 질주 %s)" % [pl.velocity.length(), pl.get("sprinting")]
	print("TEST jitter ", out)
	get_tree().quit()


func _dev_shot() -> void:
	await get_tree().create_timer(float(dev.get("delay", "1.5"))).timeout
	var headless := DisplayServer.get_name() == "headless"      # 화면이 없으면 캡처는 건너뛰고 기록만 남긴다
	if not headless:
		await RenderingServer.frame_post_draw
	# burst=N 이면 4프레임 간격으로 N장을 연속 저장한다(_0, _1, ...) — 움직임 확인용
	var n := 0 if headless else int(dev.get("burst", "1"))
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
	if dev.has("digest"):
		print("TEST digest ", digest())
	if dev.has("testlog"):
		print("TEST SUMMARY ", test_count)
	get_tree().quit()


# ---------------------------------------------------------------- 원정 일차 보급 · 현상수배 · 에테르 폭풍
func expedition() -> Dictionary:
	return combat["expedition"]


func supply_ready() -> int:
	return maxi(0, expedition_day - supply_claimed)


## 지금 갈 수 있는 액트 번호들
func open_acts() -> Array:
	var out: Array = [1]
	for n in [2, 3]:
		if unlocked.has("act%d" % n):
			out.append(n)
	return out


## 아직 없는 룬 하나를 고른다. spec: "any"(부여+촉매) | "modifier" | "catalyst" | [룬 id, ...]. 다 가졌으면 빈 사전
func pick_rune(spec) -> Dictionary:
	var pool: Array = []
	var mods: Array = combat["skill_runes"]["modifier_pool"]
	var cats: Array = combat["skill_runes"]["catalyst_pool"]
	if spec is Array:
		for r in mods + cats:
			if spec.has(r["id"]):
				pool.append(r)
	else:
		if spec == "any" or spec == "modifier":
			pool.append_array(mods)
		if spec == "any" or spec == "catalyst":
			pool.append_array(cats)
	pool = pool.filter(func(r) -> bool: return not runes_owned.has(r["id"]))
	return {} if pool.is_empty() else pool[randi() % pool.size()]


func _weighted(weights: Dictionary) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var roll := randf() * total
	for k in weights:
		roll -= float(weights[k])
		if roll <= 0.0:
			return k
	return weights.keys()[0]


## 장비 상자: 등급이 정해진 무작위 장비 한 점(무기·갑옷·장신구)
## 바닥에 떨어진 장비를 주웠다: 인벤토리에 넣는다
func take_item(it: Dictionary) -> void:
	inventory.append(it)


## 신단·물약 버프가 켜져 있는가(던전 안에서만)
func buff(id: String) -> bool:
	return float(run.get("buffs", {}).get(id, 0.0)) > 0.0


## 버프 정의: 신단이면 gear.shrines, 물약이면 gear.potions
func buff_def(id: String) -> Dictionary:
	var gd: Dictionary = combat["gear"]
	return gd["shrines"][id] if gd["shrines"].has(id) else gd["potions"].get(id, {})


## 켜져 있는 물약 효과 합(move_speed, attack_speed)
func potion(key: String) -> float:
	var total := 0.0
	for id in combat["gear"]["potions"]:
		if buff(id):
			total += float(combat["gear"]["potions"][id].get(key, 0.0))
	return total


## 가방에 든 염색약 목록(가진 것만)
func dyes_in_bag() -> Array:
	return combat["gear"]["dyes"].keys().filter(func(id) -> bool: return int(materials.get(id, 0)) > 0)


## 가방의 염색약을 쓴다. part: "hair" | "cloth". 처음 쓰는 색이면 한 병을 써서 옷장에 영구 해금하고, 어느 쪽이든 그 색을 바로 입힌다.
## 이미 해금한 색은 병을 쓰지 않고 색만 바꾼다(남는 병은 sell_dye로 판다). 돌려주는 값: "unlock" | "apply" | ""(실패)
func use_dye(id: String, part: String) -> String:
	if not combat["gear"]["dyes"].has(id) or int(materials.get(id, 0)) <= 0:
		return ""
	var result := "apply"
	if not dyes_owned.has(id):
		materials[id] = int(materials[id]) - 1
		dyes_owned[id] = true
		result = "unlock"
	if part == "cloth":
		cloth_dye = id
	else:
		hair_dye = id
	test("dye_use", "%s %s %s" % [id, part, result])
	Save.save()
	return result


## 이미 해금한 색의 남는 염색약 한 병을 골드로 바꾼다
func sell_dye(id: String) -> int:
	if not dyes_owned.has(id) or int(materials.get(id, 0)) <= 0:
		return 0
	var g := int(combat["gear"]["drops"]["dye_sell_gold"])
	materials[id] = int(materials[id]) - 1
	gold += g
	test("dye_sell", id)
	Save.save()
	return g


func unlock_cosmetic(id: String) -> bool:
	if combat["gear"]["dyes"].has(id) and not dyes_owned.has(id):
		dyes_owned[id] = true
		return true
	if combat["gear"]["hats"].has(id) and not hats_owned.has(id):
		hats_owned[id] = true
		return true
	return false


func add_random_item(grade: String) -> Dictionary:
	var slot := _weighted(expedition()["drops"]["gear_slot_weights"])
	var cls := ""
	var element := ""
	if slot == "weapon":
		cls = combat["weapon_classes"].keys()[randi() % combat["weapon_classes"].size()]
		if combat["grades"][grade]["element"]:
			element = combat["elements"].keys()[randi() % combat["elements"].size()]
	return add_item(slot, grade, cls, element)


func roll_chest_grade() -> String:
	return _weighted(expedition()["drops"]["gear_chest_weights"])


## 보상 묶음을 지급하고, 받은 것을 한 줄씩 돌려준다
func grant(r: Dictionary) -> Array:
	var out: Array = []
	if r.has("gold"):
		gold += int(r["gold"])
		out.append("골드 +%d" % int(r["gold"]))
	var mats: Dictionary = r.get("materials", {}).duplicate()
	if r.has("rune"):
		var rune := pick_rune(r["rune"])
		if rune.is_empty():
			for id in r.get("fallback", {}):
				mats[id] = int(mats.get(id, 0)) + int(r["fallback"][id])
			out.append("해당 룬을 모두 가지고 있어 재료로 받습니다")
		else:
			runes_owned[rune["id"]] = true
			out.append("룬 획득: %s" % rune["name"])
	for id in mats:
		materials[id] = int(materials.get(id, 0)) + int(mats[id])
		out.append("%s +%d" % [material_name(id), int(mats[id])])
	if r.has("item"):
		var it := add_random_item(String(r["item"]))
		out.append("장비 획득: %s" % item_name(it))
	if r.has("key"):
		var key_id: String = stages["acts"][int(open_acts()[-1]) - 1]["key_item"]
		materials[key_id] = int(materials.get(key_id, 0)) + int(r["key"])
		out.append("%s +%d" % [material_name(key_id), int(r["key"])])
	if r.has("pity"):
		pity = minf(100.0, pity + float(r["pity"]))
		out.append("연금 천장 게이지 +%d%% (지금 %d%%)" % [int(r["pity"]), int(pity)])
	return out


func reward_text(r: Dictionary) -> String:
	var parts: Array = []
	if r.has("gold"):
		parts.append("골드 %d" % int(r["gold"]))
	for id in r.get("materials", {}):
		parts.append("%s %d" % [material_name(id), int(r["materials"][id])])
	if r.has("rune"):
		parts.append("룬 1개")
	if r.has("item"):
		parts.append("%s 장비 1점" % combat["grades"][r["item"]]["name"])
	if r.has("key"):
		parts.append("히든 던전 열쇠 %d" % int(r["key"]))
	if r.has("pity"):
		parts.append("천장 게이지 +%d%%" % int(r["pity"]))
	return " · ".join(parts)


## 다음 차례 일차 보급을 받는다. 받을 것이 없으면 빈 배열
func claim_supply() -> Array:
	if supply_ready() <= 0:
		return []
	var list: Array = expedition()["supply"]
	var day := supply_claimed % list.size()
	var got := grant(list[day]["reward"])
	supply_claimed += 1
	test("supply", "%d일차 %s → %s" % [day + 1, list[day]["name"], ", ".join(got)])
	Save.save()
	return got


func _new_bounty(type: String, avoid := "") -> Dictionary:
	var cfg: Dictionary = expedition()["bounty"][type]
	var b := {"type": type, "target": "", "need": 1, "have": 0, "limit": 0, "reward": cfg["reward"]}
	match type:
		"kill":
			var ids: Array = []
			for id in stages["monsters"]:
				if open_acts().has(int(stages["monsters"][id]["act"])) and id != avoid:
					ids.append(id)
			b["target"] = ids[randi() % ids.size()]
			b["need"] = randi_range(int(cfg["need"][0]), int(cfg["need"][1]))
		"weapon_clear":
			var classes: Array = combat["weapon_classes"].keys().filter(func(c) -> bool: return c != avoid)
			b["target"] = classes[randi() % classes.size()]
		"low_hit":
			b["limit"] = randi_range(int(cfg["limit"][0]), int(cfg["limit"][1]))
	return b


## 저장 파일에서 읽은 의뢰를 검사한다. 알 수 없는 내용이면 빈 사전(→ 새 의뢰로 채워진다)
func _clean_bounty(raw) -> Dictionary:
	if not (raw is Dictionary) or not expedition()["bounty"].has(raw.get("type", "")):
		return {}
	var type: String = raw["type"]
	var target := String(raw.get("target", ""))
	if type == "kill" and not stages["monsters"].has(target):
		return {}
	if type == "weapon_clear" and not combat["weapon_classes"].has(target):
		return {}
	return {"type": type, "target": target, "need": maxi(1, int(raw.get("need", 1))), "have": maxi(0, int(raw.get("have", 0))),
		"limit": int(raw.get("limit", 0)), "reward": expedition()["bounty"][type]["reward"]}


func fill_bounties() -> void:
	var types: Array = expedition()["bounty"].keys()
	while bounties.size() < 3:
		var used: Array = bounties.map(func(b) -> String: return b["type"])
		var free: Array = types.filter(func(t) -> bool: return not used.has(t))
		bounties.append(_new_bounty(free[0] if not free.is_empty() else types[randi() % types.size()]))


func bounty_done(b: Dictionary) -> bool:
	return int(b["have"]) >= int(b["need"])


func bounty_text(b: Dictionary) -> String:
	match b["type"]:
		"kill":
			return "%s %d마리 처치" % [stages["monsters"][b["target"]]["name"], int(b["need"])]
		"weapon_clear":
			return "[%s] 장착하고 스테이지 클리어" % combat["weapon_classes"][b["target"]]["name"]
		"low_hit":
			return "피격 %d회 이하로 스테이지 클리어" % int(b["limit"])
	return ""


## 달성한 의뢰를 수령한다. 그 자리에는 바로 새 의뢰가 붙는다
func claim_bounty(i: int) -> Array:
	if i < 0 or i >= bounties.size() or not bounty_done(bounties[i]):
		return []
	var old: Dictionary = bounties[i]
	var got := grant(old["reward"])
	bounties[i] = _new_bounty(old["type"], String(old["target"]))
	test("bounty_claim", "%s → %s · 새 의뢰: %s" % [bounty_text(old), ", ".join(got), bounty_text(bounties[i])])
	Save.save()
	return got


func bounty_kill(monster_id: String) -> void:
	for b in bounties:
		if b["type"] == "kill" and b["target"] == monster_id and not bounty_done(b):
			b["have"] = int(b["have"]) + 1
			if bounty_done(b):
				test("bounty_done", bounty_text(b))


## 스테이지를 클리어했을 때: 원정 일차가 하루 오르고, 클리어 조건 의뢰를 판정한다. 방금 달성한 의뢰 글을 돌려준다
func on_stage_clear() -> Array:
	expedition_day += 1
	var done: Array = []
	var hits := int(run.get("hits", 0))
	for b in bounties:
		if bounty_done(b):
			continue
		if (b["type"] == "weapon_clear" and b["target"] == weapon_class) or (b["type"] == "low_hit" and hits <= int(b["limit"])):
			b["have"] = int(b["need"])
			done.append(bounty_text(b))
			test("bounty_done", bounty_text(b))
	test("expedition_day", "%d일차 · 받을 보급 %d회 · 이번 판 피격 %d회" % [expedition_day, supply_ready(), hits])
	return done


## 오늘의 에테르 폭풍이 부는 액트(1~3). 현실 날짜가 시드라 하루 동안 같다
func storm_act() -> int:
	if dev.has("storm"):
		return clampi(int(dev["storm"]), 1, 3)
	return int(Time.get_date_string_from_system().hash() % 3) + 1


func storm_bonus(act_index: int) -> float:
	return float(expedition()["storm"]["drop_bonus"]) if act_index == storm_act() else 0.0


# ---------------------------------------------------------------- 방치형 전투 루프(아레나)
func idle_cfg() -> Dictionary:
	return combat["idle"]


func arena_count() -> int:
	return stages["acts"].size() * int(idle_cfg()["arena"]["per_act"])


## "1-3" 같은 스테이지 번호
func arena_code(i := -1) -> String:
	var n := arena_stage if i < 0 else i
	var per := int(idle_cfg()["arena"]["per_act"])
	return "%d-%d" % [n / per + 1, n % per + 1]


## n번째 아레나 스테이지 사전. 그 막 s(2k) 스테이지의 몬스터 풀·배율을 빌리고, 적·보스는 스테이지가 오를수록 지수로 세진다
func arena_stage_def(i := -1) -> Dictionary:
	var ic: Dictionary = idle_cfg()["arena"]
	var per := int(ic["per_act"])
	var n := clampi(arena_stage if i < 0 else i, 0, arena_count() - 1)
	var a: Dictionary = stages["acts"][n / per]
	var ids: Array = a["stages"]
	var k := n % per
	var src := stage(String(ids[mini(ids.size() - 1, (k + 1) * 2 - 1)]))
	var st: Dictionary = src.duplicate(true)
	for key in ["milestone", "first_clear_bonus", "reward", "requires", "entry_cost", "boss"]:
		st.erase(key)
	st["mode"] = "arena"
	st["arena"] = n
	st["id"] = "arena_%d" % n
	st["name"] = String(a["name"])
	var hp_g := pow(float(ic["enemy_growth"]), n)
	var dmg_g := pow(float(ic["damage_growth"]), n)
	st["enemy_scale"] = {"hp": float(src["enemy_scale"]["hp"]) * hp_g, "damage": float(src["enemy_scale"]["damage"]) * dmg_g}
	# 보스: 막 10번째는 막 최종 보스, 나머지는 그 막 중간 보스(s05·s10·s15)를 돌려 쓴다. 체력·피해는 이 깊이의 기대 보스 수치(floor3_boss)
	var boss_src: Dictionary = stage(String(ids[-1]))
	if k < per - 1:
		var mids: Array = []
		for id in ids:
			var s2 := stage(String(id))
			if s2.has("boss") and String(s2["boss"].get("kind", "")) == "mid_boss":
				mids.append(s2)
		if not mids.is_empty():
			boss_src = mids[k % mids.size()]
	var b: Dictionary = boss_src["boss"].duplicate(true)
	var fb: Dictionary = src.get("floor3_boss", {"hp": b["hp"], "damage": b["damage"]})
	b["hp"] = float(fb["hp"]) * hp_g * float(ic["boss_hp_mult"])
	b["damage"] = float(fb["damage"]) * dmg_g * float(ic["boss_damage_mult"])
	b["count"] = 1
	st["boss"] = b
	# 1·2단계 중간 보스: 이 막의 중간 보스 중 최종 보스와 다른 것을 골라 최종 보스 체력의 35%·55%
	var ph: Dictionary = idle_cfg()["phases"]
	var pool: Array = []
	for id in ids:
		var s3 := stage(String(id))
		if s3.has("boss") and String(s3["boss"].get("kind", "")) == "mid_boss" and String(s3["boss"]["name"]) != String(b["name"]):
			pool.append(s3["boss"])
	if pool.is_empty():
		pool.append(b)
	var mids: Array = []
	for j in 2:
		var mb: Dictionary = (pool[(k + j) % pool.size()] as Dictionary).duplicate(true)
		mb["hp"] = float(b["hp"]) * float(ph["mid_hp"][j])
		mb["damage"] = float(b["damage"]) * 0.8
		mb["count"] = 1
		mb["kind"] = "mid_boss"
		mids.append(mb)
	st["mid_bosses"] = mids
	return st


## 지금(또는 i번) 스테이지의 아레나로 들어간다
func start_arena(i := -1) -> void:
	if i >= 0:
		arena_stage = clampi(i, 0, arena_count() - 1)
	drop_parked()
	return_arena = false
	if not dev.has("run"):
		apply_equipped()
	run = {"stage": arena_stage_def(), "contracts": [], "blessings": {}, "stat": {}, "kills": 0, "picks_left": 0, "revive_used": false,
		"seed": randi(), "plaza_buff": false, "floor": 1, "buffs": {}, "bonus_kills": 0, "time": 0.0}
	test("arena_enter", arena_code())
	goto(ARENA)


## 큰 숫자 축약: 1,250 → 12.5K → 3.45M → 1.20B → 4.50T (만 미만은 쉼표)
func big(v: float) -> String:
	var a := absf(v)
	var sign := "-" if v < 0.0 else ""
	if a < 10000.0:
		return sign + commas(int(round(a)))
	var units := ["K", "M", "B", "T", "Qa", "Qi", "Sx"]
	var i := -1
	while a >= 1000.0 and i < units.size() - 1:
		a /= 1000.0
		i += 1
	var txt := ("%.2f" % a) if a < 10.0 else (("%.1f" % a) if a < 100.0 else str(int(a)))
	return sign + txt + String(units[i])


func upg_def(id: String) -> Dictionary:
	return idle_cfg()["upgrades"][id]


func upg_level(id: String) -> int:
	return int(upgrades.get(id, 0))


## 성장 카드 하나의 효과. atk·hp는 곱하는 배율(1이 기본), aspd·crit·critdmg는 더하는 값
func upg_value(id: String, lv := -1) -> float:
	if combat.is_empty() or not combat.has("idle"):
		return 1.0 if id == "atk" or id == "hp" else 0.0
	var d := upg_def(id)
	var l := upg_level(id) if lv < 0 else lv
	match id:
		"atk", "hp":
			return pow(float(d["growth"]), l) * (1.0 + float(d["linear"]) * l)
		"aspd":
			return minf(float(d["cap"]), float(d["per_level"]) * l)
	return float(d["per_level"]) * l


## 체력 카드의 초당 자연 회복(최대 체력 대비)
func upg_regen() -> float:
	var d := upg_def("hp")
	return minf(float(d["regen_cap"]), float(d["regen_per_level"]) * upg_level("hp"))


## 더 올릴 수 없는가(공격 속도는 상한이 있다)
func upg_maxed(id: String) -> bool:
	return id == "aspd" and upg_value("aspd") >= float(upg_def("aspd")["cap"]) - 0.0001


## lv → lv+1 비용. 64비트 정수를 넘을 만큼 커지면 INF(살 수 없음)
func upg_cost(id: String, lv := -1) -> float:
	var d := upg_def(id)
	var c := float(d["base_cost"]) * pow(float(d["cost_growth"]), upg_level(id) if lv < 0 else lv)
	return c if c < 9.0e18 else INF


## 지금 배수(1·10·MAX)로 누르면 몇 레벨을 얼마에 사는가. [레벨 수, 총비용]. MAX는 가진 골드로 살 수 있는 만큼(한 번에 최대 5000)
func upg_plan(id: String, mode := -1) -> Array:
	var m := buy_mode if mode < 0 else mode
	var want := 5000 if m == 0 else m
	var lv := upg_level(id)
	var n := 0
	var total := 0.0
	var cap_lv := 1 << 30
	if id == "aspd":
		cap_lv = int(ceil(float(upg_def("aspd")["cap"]) / float(upg_def("aspd")["per_level"])))
	while n < want and lv + n < cap_lv:
		var c := upg_cost(id, lv + n)
		if total + c > float(gold):
			break
		total += c
		n += 1
	return [n, total]


## 산다. 산 레벨 수(골드가 모자라면 0)
func upg_buy(id: String, mode := -1) -> int:
	var plan := upg_plan(id, mode)
	var n := int(plan[0])
	if n <= 0:
		return 0
	gold -= int(ceil(float(plan[1])))
	upgrades[id] = upg_level(id) + n
	test("upgrade_buy", "%s +%d → Lv.%d (골드 %s)" % [id, n, upg_level(id), big(gold)])
	return n


## 카드에 적는 효과 한 줄
func upg_text(id: String) -> String:
	match id:
		"atk":
			return "피해 ×%s" % big_mult(upg_value("atk"))
		"aspd":
			return "공속 +%d%%" % int(round(upg_value("aspd") * 100.0))
		"crit":
			return ("확률 %d%%" % int(round(crit_chance() * 100.0))) + (" +%d%%" % int(round(crit_overflow() * 100.0)) if crit_overflow() > 0.0 else "")
		"critdmg":
			return "배율 ×%s" % big_mult(crit_mult())
		"hp":
			return "×%s+%.1f%%" % [big_mult(upg_value("hp")), upg_regen() * 100.0]
	return ""


# ---------------------------------------------------------------- 판 한정 빌드(3지선다): 보조 무기 6 · 패시브 6 · 초월 진화
## build: id -> Lv(1~5). 보조 무기(blade·field·drone·molotov·boomerang·main)와 패시브(magnet·explosive·cube·shoes·gloves·armor)를 같은 사전에 둔다.
## evo: 진화한 보조 무기 id -> true. 판이 끝나면(돌파·사망·장면 이동) reset_build()로 비운다
func reset_build() -> void:
	build = {}
	evo = {}


func draft_cfg() -> Dictionary:
	return idle_cfg()["draft"]


func is_draft_weapon(id: String) -> bool:
	return (draft_cfg()["weapons"] as Array).has(id)


func build_name(id: String) -> String:
	if is_draft_weapon(id):
		return String(skill_cfg(id)["evo"]["name"] if evo.has(id) else skill_cfg(id)["name"])
	return String(draft_cfg()["passives"][id]["name"])


## 패시브 효과(판 한정): magnet 줍는 거리 · explosive 범위 · cube 재사용 감소 · shoes 이동 · gloves 피해 · armor 체력
func run_mod(key: String) -> float:
	if build.is_empty() or combat.is_empty() or not combat.has("idle"):
		return 0.0
	var ps: Dictionary = draft_cfg()["passives"]
	return float(ps[key]["per_level"]) * int(build.get(key, 0)) if ps.has(key) else 0.0


func build_count(weapons: bool) -> int:
	var n := 0
	for id in build:
		if is_draft_weapon(id) == weapons:
			n += 1
	return n


## 초월 진화 가능: 보조 무기 Lv.5 + 짝 패시브 보유 + 아직 진화 전
func evo_ready() -> Array:
	var out: Array = []
	var pairs: Dictionary = draft_cfg()["evo_pairs"]
	for id in pairs:
		if int(build.get(id, 0)) >= int(draft_cfg()["max_level"]) and int(build.get(pairs[id], 0)) > 0 and not evo.has(id):
			out.append(id)
	return out


## 3지선다 카드 n장. 진화할 수 있는 무기가 있으면 맨 앞에 반드시 넣는다(chest면 진화 카드가 2장까지).
## 카드: {"kind": "weapon"|"passive"|"evo"|"gold"|"heal", "id", "name", "desc", "lv"(뽑으면 될 레벨)}
func draft_options(n := 3, chest := false) -> Array:
	var out: Array = []
	for id in evo_ready():
		if out.size() < (2 if chest else 1):
			var pair: String = draft_cfg()["evo_pairs"][id]
			out.append({"kind": "evo", "id": id, "name": String(skill_cfg(id)["evo"]["name"]), "desc": "초월 진화! (%s Lv.5 + %s)" % [skill_cfg(id)["name"], draft_cfg()["passives"][pair]["name"]], "lv": 5})
	var pool: Array = []
	var cap := int(draft_cfg()["max_level"])
	var slots := int(draft_cfg()["slots"])
	for id in draft_cfg()["weapons"]:
		var lv := int(build.get(id, 0))
		if (lv > 0 and lv < cap and not evo.has(id)) or (lv == 0 and build_count(true) < slots):
			pool.append({"kind": "weapon", "id": id, "name": String(skill_cfg(id)["name"]), "desc": build_desc(id, lv + 1), "lv": lv + 1})
	for id in draft_cfg()["passives"]:
		var lv2 := int(build.get(id, 0))
		if (lv2 > 0 and lv2 < cap) or (lv2 == 0 and build_count(false) < slots):
			pool.append({"kind": "passive", "id": id, "name": String(draft_cfg()["passives"][id]["name"]), "desc": String(draft_cfg()["passives"][id]["desc"]), "lv": lv2 + 1})
	pool.shuffle()
	for c in pool:
		if out.size() >= n:
			break
		out.append(c)
	if out.is_empty():      # 다 키웠으면 골드·회복
		out.append({"kind": "gold", "id": "gold", "name": "황금 주머니", "desc": "골드 듬뿍", "lv": 0})
		out.append({"kind": "heal", "id": "heal", "name": "통구이 고기", "desc": "체력 회복", "lv": 0})
	return out


func build_desc(id: String, lv: int) -> String:
	match id:
		"blade":
			return "빛나는 검 %d자루가 주위를 돈다" % mini(6, lv + 1)
		"field":
			return "발밑 전기 장판: 감속 + 0.25초마다 전격"
		"drone":
			return "어깨 위 드론이 유도탄·레이저 난사"
		"molotov":
			return "적 무리에 화염병: 불바다 지속 피해"
		"boomerang":
			return "날아갔다 돌아오며 관통하는 부메랑"
		"main":
			return "기본 공격 +12% · 궁극기 +15%"
	return ""


## 카드 하나를 고른다. 진화면 그 무기를 진화, 무기·패시브면 Lv+1, 골드·회복은 바로
func draft_pick(c: Dictionary) -> void:
	var id := String(c["id"])
	match String(c["kind"]):
		"evo":
			evo[id] = true
		"weapon", "passive":
			build[id] = mini(int(draft_cfg()["max_level"]), int(build.get(id, 0)) + 1)
		"gold":
			gold += int(200.0 * pow(float(idle_cfg()["arena"]["gold_growth"]), arena_stage))
	test("draft_pick", "%s %s Lv.%d" % [c["kind"], id, int(build.get(id, 0))])


# ---------------------------------------------------------------- 보조 무기(판 한정, AutoSkills)
func skill_cfg(id: String) -> Dictionary:
	return idle_cfg()["skills"][id]


func skill_level(id: String) -> int:
	return int(build.get(id, 0))


## 공격력에 곱하는 한 번 피해 배율(진화하면 evo.mult배)
func skill_mult(id: String) -> float:
	var c := skill_cfg(id)
	var m := float(c["base"]) + float(c["per_level"]) * maxi(0, skill_level(id) - 1)
	return m * (float(c["evo"]["mult"]) if evo.has(id) else 1.0)


## 회전검 수: Lv.1 2자루 → Lv.5 6자루, 진화 8자루
func skill_blades() -> int:
	var c := skill_cfg("blade")
	if evo.has("blade"):
		return int(c["evo"]["count"])
	return mini(int(c["count"][1]), int(c["count"][0]) + maxi(0, skill_level("blade") - 1) / int(c["count_every"]))


func skill_blade_awake() -> bool:
	return evo.has("blade")


func skill_blade_spin() -> float:
	var c := skill_cfg("blade")
	var sp: Array = c["spin"]
	return float(c["evo"]["spin"]) if evo.has("blade") else minf(float(sp[2]), float(sp[0]) + float(sp[1]) * maxi(0, skill_level("blade") - 1))


func skill_blade_radius() -> float:
	var c := skill_cfg("blade")
	return float(c["evo"]["radius"] if evo.has("blade") else c["radius"]) * (1.0 + run_mod("explosive"))


func skill_field_radius() -> float:
	var c := skill_cfg("field")
	var r: Array = c["radius"]
	var base := float(c["evo"]["radius"]) if evo.has("field") else minf(float(r[2]), float(r[0]) + float(r[1]) * maxi(0, skill_level("field") - 1))
	return base * (1.0 + run_mod("explosive"))


## 재사용 간격 공통: 에너지 큐브만큼 줄고 공격 속도의 절반만큼 빨라진다
func skill_interval(base: float) -> float:
	return base * maxf(0.3, 1.0 - run_mod("cube")) / (1.0 + upg_value("aspd") * 0.5)


func skill_drone_interval() -> float:
	var iv: Array = skill_cfg("drone")["interval"]
	return skill_interval(maxf(float(iv[2]), float(iv[0]) - float(iv[1]) * maxi(0, skill_level("drone") - 1)))


## 주무기 강화: 기본 공격(공격력)과 궁극기 배율
func main_atk_mult() -> float:
	var c := skill_cfg("main")
	return 1.0 + float(c["atk_per_level"]) * skill_level("main") + (float(c["evo"]["atk"]) if evo.has("main") else 0.0)


# ---------------------------------------------------------------- 필살 궁극기(장착한 주무기 하나)
func ult_cfg() -> Dictionary:
	return idle_cfg()["ultimate"]


func ult_def(cls := "") -> Dictionary:
	return ult_cfg()[cls if cls != "" else weapon_class]


func ult_cooldown() -> float:
	return float(ult_cfg()["cooldown"]) * (float(skill_cfg("main")["evo"]["ult_cd_mult"]) if evo.has("main") else 1.0)


## 궁극기 피해 배율(주무기 강화 반영)
func ult_mult() -> float:
	return 1.0 + float(skill_cfg("main")["ult_per_level"]) * skill_level("main")


## 장착 무기 등급 순위(일반 0 … 신화 4): 합성으로 오르면 궁극기 고유 옵션이 붙는다
func weapon_grade_order() -> int:
	return maxi(0, GRADES.find(weapon_grade))


# ---------------------------------------------------------------- [장비 · 성장] 6부위
func gear6() -> Dictionary:
	return idle_cfg()["gear6"]


func slot_level(slot: String) -> int:
	return maxi(1, int(slot_lv.get(slot, 1)))


## 다음 레벨 비용 [골드, 장비 도면]
func slot_up_cost(slot: String) -> Array:
	var g := gear6()
	var lv := slot_level(slot)
	return [int(round(float(g["base_gold"]) * pow(float(g["gold_growth"]), lv - 1))), 1 + (lv - 1) / int(g["blueprint_every"])]


func slot_level_up(slot: String) -> bool:
	var c := slot_up_cost(slot)
	if gold < int(c[0]) or int(materials.get("blueprint", 0)) < int(c[1]):
		return false
	gold -= int(c[0])
	materials["blueprint"] = int(materials.get("blueprint", 0)) - int(c[1])
	slot_lv[slot] = slot_level(slot) + 1
	test("slot_level", "%s Lv.%d" % [slot, slot_level(slot)])
	return true


## 6부위가 공격력(무기·목걸이·장갑) / 체력(투구·갑옷·신발)에 곱하는 값: 슬롯 레벨 성장 × 끼운 장신구 등급 × 합성 등급 보너스
func gear6_mult(kind: String) -> float:
	if combat.is_empty() or not combat.has("idle"):
		return 1.0
	var g := gear6()
	var m := 1.0
	for s2 in g["slots"]:
		var is_atk: bool = (g["atk_slots"] as Array).has(s2)
		if is_atk != (kind == "atk"):
			continue
		m *= pow(float(g["growth"]), slot_level(s2) - 1)
		if s2 != "weapon" and s2 != "armor":      # 무기·갑옷 등급은 원래 공식에 이미 들어 있다
			var it := item(int(equipped.get(s2, -1)))
			if not it.is_empty():
				m *= (1.0 + float(g["piece"][kind]) * grade_mult(it["grade"])) * (1.0 + merge_bonus(it))
		elif s2 == "armor":
			var ar := item(int(equipped.get("armor", -1)))
			if not ar.is_empty():
				m *= 1.0 + merge_bonus(ar)
	return m


## 등급이 오를수록 붙는 고유 추가 옵션(무기 외 부위는 공격력/체력 %, 일반 0 · 고급 8% · 희귀 16% …)
func merge_bonus(it: Dictionary) -> float:
	return float(gear6()["merge_per_grade"]) * maxi(0, GRADES.find(it["grade"]))


func merge_bonus_text(it: Dictionary) -> String:
	var o := maxi(0, GRADES.find(it["grade"]))
	if o == 0:
		return ""
	if it["slot"] == "weapon":
		match String(it["cls"]):
			"greatsword":
				return "검기 폭 +%d%%" % (15 * o)
			"bow":
				return "추가 화살 +%d" % (4 * o)
			"staff":
				return "스킬 범위 +%d%%" % (15 * o)
		return ""
	var kind := "공격력" if (gear6()["atk_slots"] as Array).has(it["slot"]) else "최대 체력"
	return "%s +%d%%" % [kind, int(round(merge_bonus(it) * 100.0))]


## 합성 묶음 열쇠: 부위 + 계열 + 등급(고유 장비는 합성하지 않는다)
func merge_key(it: Dictionary) -> String:
	return "%s|%s|%s" % [it["slot"], it["cls"], it["grade"]]


## 3개 이상 모인 묶음들 {열쇠: [장비…]} (신화는 더 오를 곳이 없어 빠진다)
func merge_groups() -> Dictionary:
	var out: Dictionary = {}
	for it in inventory:
		if String(it.get("unique", "")) != "" or it["grade"] == GRADES[-1] or it["slot"] == "ring" or it["slot"] == "earring":
			continue
		var k := merge_key(it)
		if not out.has(k):
			out[k] = []
		out[k].append(it)
	for k in out.keys():
		if out[k].size() < int(gear6()["merge_count"]):
			out.erase(k)
	return out


## 같은 부위·계열·등급 3개 → 다음 등급 1개. 끼고 있던 것이 섞였으면 새 장비를 그 자리에 끼운다. 강화 수치는 셋 중 가장 높은 값을 잇는다
func merge(key: String) -> Dictionary:
	var groups := merge_groups()
	if not groups.has(key):
		return {}
	var list: Array = groups[key]
	list.sort_custom(func(a, b) -> bool: return int(is_equipped(a)) > int(is_equipped(b)) or (is_equipped(a) == is_equipped(b) and int(a["enhance"]) > int(b["enhance"])))
	var use: Array = list.slice(0, int(gear6()["merge_count"]))
	var first: Dictionary = use[0]
	var worn := ""
	for s2 in equipped:
		for it in use:
			if int(equipped[s2]) == int(it["uid"]):
				worn = s2
	var nxt: String = GRADES[GRADES.find(first["grade"]) + 1]
	var enh := 0
	for it in use:
		enh = maxi(enh, int(it["enhance"]))
		inventory.erase(it)
	var made := add_item(String(first["slot"]), nxt, String(first["cls"]), String(first["element"]))
	made["enhance"] = enh
	if worn != "":
		equipped[worn] = made["uid"]
		apply_equipped()
	test("merge", "%s → %s" % [key, item_name(made)])
	return made


## [일괄 합성]: 합칠 수 있는 묶음이 없어질 때까지(낮은 등급부터, 올라간 것도 다시 합친다). 만든 개수
func merge_all() -> int:
	var n := 0
	for guard in 200:
		var groups := merge_groups()
		if groups.is_empty():
			break
		var keys: Array = groups.keys()
		keys.sort_custom(func(a, b) -> bool: return GRADES.find(String(a).get_slice("|", 2)) < GRADES.find(String(b).get_slice("|", 2)))
		if merge(String(keys[0])).is_empty():
			break
		n += 1
	return n


# ---------------------------------------------------------------- 동행 펫(최대 2) · 보유 패시브
func pet_team_max() -> int:
	return int(idle_cfg()["pets"]["team_max"]) if not combat.is_empty() and combat.has("idle") else 2


## 지금 동행하는 펫. 정해 둔 것이 없으면 보유 펫에서 지상 1(강아지·송아지) + 공중 1(요정·비룡)
func pet_team_list() -> Array:
	var out: Array = pet_team.filter(func(id) -> bool: return pets_owned.has(id))
	if out.is_empty():
		var ground := ""
		var air := ""
		for id in combat["pets"]["order"]:
			if not pets_owned.has(id):
				continue
			var is_air := ["fairy", "drake_red", "drake_blue"].has(id)
			if is_air and air == "":
				air = id
			elif not is_air and ground == "":
				ground = id
		for id in [ground, air]:
			if id != "":
				out.append(id)
	return out.slice(0, pet_team_max())


## 동행 넣기/빼기. 넣을 때 자리가 꽉 찼으면 먼저 들어온 쪽이 쉰다. 동행 중이면 true를 돌려준다
func toggle_team(id: String) -> bool:
	if not pets_owned.has(id):
		return false
	pet_team = pet_team_list()
	if pet_team.has(id):
		pet_team.erase(id)
	else:
		pet_team.append(id)
		while pet_team.size() > pet_team_max():
			pet_team.pop_front()
	pet = pet_team[0] if not pet_team.is_empty() else ""
	test("pet_team", ",".join(pet_team))
	return pet_team.has(id)


## 보유 패시브: 가진 모든 펫(동행 여부와 상관없이)의 레벨 합 × 계수. key: atk | hp | gold
func pet_collection(key: String) -> float:
	if combat.is_empty() or not combat.has("idle"):
		return 0.0
	var lv := 0
	for id in pets_owned:
		lv += int(pets_owned[id])
	return float(idle_cfg()["pets"]["collection"][key]) * lv


func big_mult(v: float) -> String:
	return ("%.2f" % v) if v < 10.0 else (("%.1f" % v) if v < 100.0 else big(v))


## --sidetest: 사냥터 상단 [비룡 둥지]/[황금 목장] → 특수 던전 → 끝(end_run) → 사냥터로 돌아오는지
func side_test(which: String) -> void:
	await get_tree().create_timer(1.0).timeout
	var ar := get_tree().current_scene
	if which == "ranch":
		ar.enter_ranch()
	else:
		ar.enter_lair()
	await get_tree().create_timer(4.0).timeout
	var dg := get_tree().current_scene
	var ok := dg != null and dg.has_method("spawn_swarm") and not dg.has_method("challenge") and bool(run.get("arena_side", false))
	print("TEST check %s side_enter %s (%s)" % ["PASS" if ok else "FAIL", which, dg.name if dg != null else "없음"])
	end_run()
	await get_tree().create_timer(2.0).timeout
	var back := get_tree().current_scene
	print("TEST check %s side_return %s" % ["PASS" if back != null and back.has_method("challenge") else "FAIL", back.name if back != null else "없음"])
	get_tree().quit()
