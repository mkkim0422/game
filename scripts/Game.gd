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
# 보유 장비. 한 점 = {"uid", "slot": weapon|armor|trinket, "cls"(무기만), "grade", "enhance", "element"}
var inventory: Array = []
var equipped: Dictionary = {"weapon": -1, "armor": -1, "trinket": -1}   # 슬롯 -> uid (-1이면 없음)
var trinket_grade := ""         # 장착한 장신구 등급. 없으면 빈 문자열
var pity := 0.0                 # 연금 천장 게이지 0~100. 100이면 다음 연성이 신화 확정
var plaza_buff := 0             # 광장의 축복이 남은 원정 횟수
var crafts := 0                 # 지금까지 연성한 횟수
var _next_uid := 1
var loop_phase := 0             # 자동 순환 검증(--loop)이 어디까지 갔는가
const FACILITIES_OPEN := true   # 초기 테스트용: 대장간·용광로·룬 슬롯을 처음부터 연다(스테이지 1-1~1-5 기본 개방과 같은 취지)
const ITEM_ICON := "res://assets/icons/items/alchemy_icon_r%d_c%d.png"
const MATERIAL_ICON := {"scrap": [3, 0], "mana": [3, 2], "ember": [3, 3], "heart": [3, 4], "rune": [3, 1]}
const GRADE_COLOR := {"common": Color(0.82, 0.84, 0.88), "uncommon": Color(0.45, 0.9, 0.5), "rare": Color(0.4, 0.7, 1.0),
	"legendary": Color(1.0, 0.62, 0.2), "mythic": Color(1.0, 0.35, 0.45)}
const SLOT_NAME := {"weapon": "무기", "armor": "갑옷", "trinket": "장신구"}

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
		"interact": [KEY_E], "dash": [KEY_SPACE], "cancel": [KEY_ESCAPE], "inventory": [KEY_I, KEY_TAB],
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
		* grade_mult(weapon_grade) * pow(float(p["enhancement"]["mult_per_step"]), weapon_enhance) * (1.0 + plaza_attack())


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
	return attack() * float(w["basic_dps_mult"]) * (1.0 + (float(crit["base_chance"]) + trinket_crit()) * (float(crit["base_mult"]) - 1.0))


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
	return float(combat["player_progression"]["crit"]["base_chance"]) + bless("crit_chance") + trinket_crit()


func crit_mult() -> float:
	return float(combat["player_progression"]["crit"]["base_mult"]) + cat("crit_mult")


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
	equipped = {"weapon": -1, "armor": -1, "trinket": -1}
	pity = 0.0
	plaza_buff = 0
	crafts = 0
	_next_uid = 1
	rune_form = ""
	rune_modifier = ""
	rune_catalyst = ""
	var st: Dictionary = alchemy()["starter"]
	for key in st["materials"]:
		materials[key] = int(st["materials"][key])
	for cls in st["weapons"]:
		var it := add_item("weapon", "common", cls)
		if equipped["weapon"] == -1:
			equipped["weapon"] = it["uid"]
	equipped["armor"] = add_item("armor", "common")["uid"]
	apply_equipped()


func add_item(slot: String, grade: String, cls := "", element := "") -> Dictionary:
	var it := {"uid": _next_uid, "slot": slot, "cls": cls, "grade": grade, "enhance": 0, "element": element}
	_next_uid += 1
	inventory.append(it)
	return it


func item(uid: int) -> Dictionary:
	for it in inventory:
		if int(it["uid"]) == uid:
			return it
	return {}


func is_equipped(it: Dictionary) -> bool:
	return int(equipped.get(it["slot"], -1)) == int(it["uid"])


func item_name(it: Dictionary) -> String:
	var base: String = SLOT_NAME[it["slot"]]
	if it["slot"] == "weapon":
		base = combat["weapon_classes"][it["cls"]]["name"]
	elif it["slot"] == "trinket":
		base = alchemy()["trinket"]["name"]
	var text := "%s %s" % [combat["grades"][it["grade"]]["name"], base]
	if int(it["enhance"]) > 0:
		text += " +%d" % int(it["enhance"])
	if String(it["element"]) != "":
		text += " (%s)" % combat["elements"][it["element"]]["name"]
	return text


func item_icon(it: Dictionary) -> Texture2D:
	var order: int = GRADES.find(it["grade"])
	if it["slot"] == "weapon":
		return load(combat["weapon_classes"][it["cls"]]["icons"][it["grade"]])
	return load(ITEM_ICON % [1 if it["slot"] == "armor" else 2, order])


func material_icon(id: String) -> Texture2D:
	var rc: Array = MATERIAL_ICON.get(id, MATERIAL_ICON["rune"])
	return load(ITEM_ICON % rc)


func material_name(id: String) -> String:
	if stages["materials"].has(id):
		return stages["materials"][id]["name"]
	if stages["keys"].has(id):
		return stages["keys"][id]["name"]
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
	var t := item(int(equipped["trinket"]))
	trinket_grade = "" if t.is_empty() else String(t["grade"])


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
	if it.is_empty():
		return
	equipped[it["slot"]] = uid
	apply_equipped()
	Save.save()


## 그 장비를 끼웠을 때의 전투력
func power_with(it: Dictionary) -> int:
	var keep: int = equipped[it["slot"]]
	var form := rune_form
	equipped[it["slot"]] = it["uid"]
	apply_equipped()
	var p := combat_power()
	equipped[it["slot"]] = keep
	apply_equipped()
	rune_form = form
	return p


func trinket_crit() -> float:
	return float(alchemy()["trinket"]["crit_chance"].get(trinket_grade, 0.0))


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


func enhance_cost(it: Dictionary) -> Dictionary:
	var c: Dictionary = alchemy()["enhance_cost"]
	var next := int(it["enhance"]) + 1
	var cost := {"scrap": int(c["scrap_per_step"]) * next, "gold": int(c["gold_per_step"]) * next}
	if next > int(c["mana_from_step"]):
		cost["mana"] = next - int(c["mana_from_step"])
	return cost


func can_enhance(it: Dictionary) -> bool:
	if it.is_empty() or it["slot"] == "trinket" or int(it["enhance"]) >= enhance_max():
		return false
	var cost := enhance_cost(it)
	for key in cost:
		var have: int = gold if key == "gold" else int(materials.get(key, 0))
		if have < int(cost[key]):
			return false
	return true


func enhance(uid: int) -> bool:
	var it := item(uid)
	if not can_enhance(it):
		return false
	var cost := enhance_cost(it)
	for key in cost:
		if key == "gold":
			gold -= int(cost[key])
		else:
			materials[key] = int(materials[key]) - int(cost[key])
	it["enhance"] = int(it["enhance"]) + 1
	apply_equipped()
	test("enhance", item_name(it))
	Save.save()
	return true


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
	return {"version": 1, "gender": gender, "armor_look": armor_look, "level": level, "xp": xp, "gold": gold,
		"materials": materials, "runes_owned": runes_owned, "cleared": cleared, "rescued": rescued, "unlocked": unlocked,
		"inventory": inventory, "equipped": equipped, "next_uid": _next_uid, "pity": pity, "plaza_buff": plaza_buff, "crafts": crafts,
		"runes": {"form": rune_form, "modifier": rune_modifier, "catalyst": rune_catalyst}}


## 저장 파일 내용을 적용한다. 없는 항목은 새 게임 기본값을 그대로 둔다(버전이 올라가도 옛 저장이 깨지지 않게)
func from_save(d: Dictionary) -> void:
	new_game()
	gender = d.get("gender", gender)
	armor_look = d.get("armor_look", armor_look)
	level = int(d.get("level", level))
	xp = int(d.get("xp", xp))
	gold = int(d.get("gold", gold))
	pity = float(d.get("pity", pity))
	plaza_buff = int(d.get("plaza_buff", plaza_buff))
	crafts = int(d.get("crafts", crafts))
	for key in ["materials", "runes_owned", "cleared", "rescued", "unlocked"]:
		if d.get(key) is Dictionary:
			var clean: Dictionary = {}
			for k2 in d[key]:
				clean[k2] = int(d[key][k2]) if (key == "materials" or key == "cleared") else d[key][k2]
			set(key, clean)
	if d.get("inventory") is Array and not d["inventory"].is_empty():
		inventory = []
		for raw in d["inventory"]:
			if raw is Dictionary and SLOT_NAME.has(raw.get("slot", "")) and GRADES.has(raw.get("grade", "")):
				if raw["slot"] == "weapon" and not combat["weapon_classes"].has(raw.get("cls", "")):
					continue
				inventory.append({"uid": int(raw.get("uid", 0)), "slot": raw["slot"], "cls": String(raw.get("cls", "")), "grade": raw["grade"],
					"enhance": clampi(int(raw.get("enhance", 0)), 0, enhance_max()), "element": String(raw.get("element", ""))})
		_next_uid = int(d.get("next_uid", 1))
		for it in inventory:
			_next_uid = maxi(_next_uid, int(it["uid"]) + 1)
		var eq: Dictionary = d.get("equipped", {})
		for slot in equipped:
			equipped[slot] = int(eq.get(slot, -1))
			if item(int(equipped[slot])).is_empty():
				equipped[slot] = -1
		for slot in ["weapon", "armor"]:       # 무기·갑옷은 비워 두지 않는다
			if int(equipped[slot]) == -1:
				for it in inventory:
					if it["slot"] == slot:
						equipped[slot] = it["uid"]
						break
	var r: Dictionary = d.get("runes", {})
	apply_equipped()
	rune_form = String(r.get("form", ""))
	rune_modifier = String(r.get("modifier", ""))
	rune_catalyst = String(r.get("catalyst", ""))
	if form_rune().is_empty():
		rune_form = ""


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
	return "Lv%d xp%d gold%d pity%.1f buff%d power%d | %s | %s | cleared %s | rescued %s | unlocked %s | runes %s [%s/%s/%s]" % [level, xp, gold, pity, plaza_buff,
		combat_power(), ", ".join(mats), ", ".join(items), ",".join(done), ",".join(res), ",".join(un), ",".join(ru), rune_form, rune_modifier, rune_catalyst]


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
	if not dev.has("run"):
		apply_equipped()       # 무기 거치대에서 시험하던 설정은 훈련용이다. 원정은 실제 장착 장비로 간다
	run = {"stage": st, "contracts": contracts.duplicate(), "blessings": {}, "stat": {}, "kills": 0,
		"picks_left": int(st.get("blessing_picks", 0)), "revive_used": false, "seed": randi(), "plaza_buff": plaza_buff > 0}
	plaza_buff = maxi(0, plaza_buff - 1)
	goto(DUNGEON)


func end_run() -> void:
	run = {}
	Save.save()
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
	sync_equipped_from_vars()
	_read_dev_args_again()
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
