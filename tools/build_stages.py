"""data/stages_master.json 생성기. 수치를 바꾸려면 이 파일을 고치고 다시 실행한다.
    python tools/build_stages.py
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
M = "res://assets/sprites/monsters_bright/biome_monster_"      # 밝은 필드용으로 한 톤 올린 그림(tools/build_bright_monsters.py)
B = "res://assets/sprites/bosses_bright/biome_boss_"
T = "res://assets/tiles/sunny/"      # 밝은 동화풍 타일(tools/build_sunny_tiles.py가 만든다)

MONSTERS = {
    "skeleton_sword": {"name": "해골 검병", "act": 1, "hp": 40, "damage": 8, "speed": 55, "ai": "melee_chase", "sprites": [M + "r0_c0.png", M + "r0_c1.png"]},
    "skeleton_bare": {"name": "해골 떼", "act": 1, "hp": 22, "damage": 5, "speed": 70, "ai": "swarm", "sprites": [M + "r1_c0.png", M + "r1_c1.png"]},
    "goblin_knife": {"name": "도굴 고블린", "act": 1, "hp": 30, "damage": 10, "speed": 85, "ai": "hit_and_run", "sprites": [M + "r0_c2.png", M + "r0_c3.png"]},
    "goblin_thrower": {"name": "투석 고블린", "act": 1, "hp": 26, "damage": 9, "speed": 60, "ai": "ranged_kite", "sprites": [M + "r1_c2.png", M + "r1_c3.png"]},
    "ember_imp": {"name": "잿불 임프", "act": 2, "hp": 34, "damage": 12, "speed": 90, "ai": "ranged_kite", "element": "fire", "sprites": [M + "r0_c4.png", M + "r0_c5.png", M + "r0_c6.png"]},
    "furnace_golem": {"name": "화로 골렘", "act": 2, "hp": 110, "damage": 18, "speed": 35, "ai": "slow_slam", "element": "fire", "sprites": [M + "r1_c4.png", M + "r1_c5.png", M + "r1_c6.png"]},
    "abyss_stalker": {"name": "심연 추적자", "act": 3, "hp": 70, "damage": 20, "speed": 95, "ai": "leap_ambush", "element": "dark", "sprites": [M + "r0_c7.png", M + "r0_c8.png", M + "r0_c9.png"]},
    "void_cultist": {"name": "공허 사제", "act": 3, "hp": 55, "damage": 22, "speed": 50, "ai": "caster_summon", "element": "dark", "sprites": [M + "r1_c7.png", M + "r1_c8.png", M + "r1_c9.png"]},
}

BOSSES = {
    "drowned_king": {"name": "가라앉은 왕", "act": 1, "base_hp_kind": "act_boss", "phases": 2,
                     "patterns": ["대검 내려찍기(부채꼴 예고)", "돌진 베기", "해골 떼 소환", "2페이즈: 물결 충격파 3연속"],
                     "sprites": [B + f"r0_c{i}.png" for i in range(4)]},
    "forge_warden": {"name": "용광로의 감시자", "act": 2, "base_hp_kind": "act_boss", "phases": 2, "element": "fire",
                     "patterns": ["망치 지면 강타(원형 예고)", "용암 균열 직선", "잿불 임프 소환", "2페이즈: 과열 — 바닥 용암 지대 확장"],
                     "sprites": [B + f"r0_c{i}.png" for i in range(4, 7)]},
    "spire_eye": {"name": "첨탑의 눈", "act": 3, "base_hp_kind": "final_boss", "phases": 3, "element": "dark",
                  "patterns": ["응시 광선(회전)", "촉수 내려치기", "공허 구체 탄막", "2페이즈: 암흑 장막(시야 축소)", "3페이즈: 광선 2줄 + 추적자 소환"],
                  "sprites": [B + f"r0_c{i}.png" for i in range(7, 10)]},
}

# 중간 보스는 전용 그림이 없어 일반 몬스터를 키우고 색을 입혀서 쓴다.
ELITES = {
    "a1_s05": {"id": "elite_grave_captain", "name": "묘지기 대장", "base": "skeleton_sword", "tint": "#9fd0ff", "patterns": ["3연속 베기", "방패 돌진"]},
    "a1_s10": {"id": "elite_goblin_chief", "name": "도굴단 두목", "base": "goblin_knife", "tint": "#ffd27a", "patterns": ["연막 후 기습", "단검 부채 투척", "부하 호출"]},
    "a1_s15": {"id": "elite_bone_colossus", "name": "뼈무덤 거상", "base": "skeleton_bare", "tint": "#c9b8ff", "patterns": ["뼈 파편 방사", "지면 강타"]},
    "a2_s05": {"id": "elite_bellows_imp", "name": "풀무 임프장", "base": "ember_imp", "tint": "#ffe08a", "patterns": ["화염구 3갈래", "순간이동 폭발"]},
    "a2_s10": {"id": "elite_slag_golem", "name": "슬래그 골렘", "base": "furnace_golem", "tint": "#ff9a6b", "patterns": ["용암 웅덩이 생성", "돌진 박치기", "과열 폭발"]},
    "a2_s15": {"id": "elite_twin_stokers", "name": "쌍둥이 화부", "base": "furnace_golem", "tint": "#8fd3ff", "count": 2, "patterns": ["교대 강타", "한쪽이 쓰러지면 남은 쪽 광폭화"]},
    "a3_s05": {"id": "elite_void_prior", "name": "공허 수도원장", "base": "void_cultist", "tint": "#ff8ad8", "patterns": ["암흑 탄막 나선", "추적자 소환"]},
    "a3_s10": {"id": "elite_alpha_stalker", "name": "우두머리 추적자", "base": "abyss_stalker", "tint": "#9affc7", "patterns": ["그림자 잠행 후 도약", "3연속 할퀴기", "분신"]},
    "a3_s15": {"id": "elite_choir", "name": "심연의 성가대", "base": "void_cultist", "tint": "#b0a0ff", "count": 3, "patterns": ["합창 광선(셋을 잇는 삼각형)", "한 명씩 부활 — 동시에 처치해야 함"]},
}

ACTS = [
    {"id": "act1", "index": 1, "name": "햇살 초원 유적", "name_en": "Sunlit Meadow Ruins", "boss": "drowned_king",
     "tiles": {"floor": T + "act1_floor.png", "floor_alt": T + "act1_floor_alt.png", "wall": T + "act1_wall.png", "wall_broken": T + "act1_wall_broken.png"},
     "primary_material": "scrap", "secondary_material": "mana", "key": "catacomb_key",
     "pool": ["skeleton_sword", "skeleton_bare", "goblin_knife", "goblin_thrower"],
     "names": ["젖은 입구", "이끼 낀 회랑", "무너진 납골당", "도굴꾼의 야영지", "묘지기의 문",
               "잠긴 예배당", "뼈의 수로", "썩은 나무다리", "고블린 굴", "도굴단 본거지",
               "가라앉은 서고", "물안개 묘역", "기사들의 안치소", "촛불 없는 지하도", "뼈무덤",
               "왕가의 계단", "침수된 보물고", "왕의 근위 묘실", "옥좌로 가는 수문", "가라앉은 옥좌"]},
    {"id": "act2", "index": 2, "name": "황금 사암 협곡", "name_en": "Golden Sandstone Canyon", "boss": "forge_warden",
     "tiles": {"floor": T + "act2_floor.png", "floor_alt": T + "act2_floor_alt.png", "wall": T + "act2_wall.png", "wall_broken": T + "act2_wall_broken.png"},
     "primary_material": "ember", "secondary_material": "mana", "key": "foundry_key",
     "pool": ["ember_imp", "furnace_golem"],
     "names": ["재의 하역장", "식은 컨베이어", "풀무실", "슬래그 수로", "임프의 화덕",
               "톱니 통로", "증기 배관실", "녹슨 주형 창고", "용암 다리", "슬래그 처리장",
               "제련 구역", "과열된 보일러", "쇳물 운하", "화부들의 숙소", "쌍둥이 화로",
               "중앙 승강기", "주조 대공방", "냉각 실패 구역", "감시자의 대문", "대용광로"]},
    {"id": "act3", "index": 3, "name": "천공의 황금 성역", "name_en": "Golden Sky Sanctum", "boss": "spire_eye",
     "tiles": {"floor": T + "act3_floor.png", "floor_alt": T + "act3_floor_alt.png", "wall": T + "act3_wall.png", "wall_broken": T + "act3_wall_broken.png"},
     "primary_material": "heart", "secondary_material": "ember", "key": "spire_key",
     "pool": ["abyss_stalker", "void_cultist"],
     "names": ["첨탑 기단", "거꾸로 선 계단", "속삭임의 회랑", "수정 정원", "수도원장의 방",
               "룬 벽 미로", "공허 균열", "별 없는 관측소", "추적자의 둥지", "사냥터",
               "부유하는 서가", "거울의 방", "기억 보관소", "침묵의 예배당", "성가대석",
               "무너지는 나선", "시간이 멈춘 층", "눈꺼풀의 문", "응시의 복도", "첨탑의 정점"]},
]

# 5·10·15·20 스테이지 보상. NPC 4명은 Act 1~3에 걸쳐 구출하고, 구출 이후의 5·15는 시설 강화로 채운다.
MILESTONES = {
    "a1_s05": {"npc_rescue": "blacksmith", "town": None, "unlock": ["dismantle", "salvage_bonus_1"],
               "summary": "대장장이 구출 — 무기 분해와 재료 환원 해금"},
    "a1_s10": {"npc_rescue": None, "town": "rebuild_smithy", "unlock": ["circle_slot_3", "rune_smith"],
               "summary": "대장간 재건 — 마법진 재료 슬롯 3칸, '대장장이의 룬' 사용 가능"},
    "a1_s15": {"npc_rescue": "herbalist", "town": None, "unlock": ["potion_slot_1", "greenhouse_seed"],
               "summary": "약초상 구출 — 던전 물약 1칸, 온실 터 확보"},
    "a1_s20": {"npc_rescue": None, "town": "rebuild_plaza_fountain", "unlock": ["weapon_awakening_1", "act2", "hidden_tier_2"],
               "summary": "가라앉은 왕 처치 — 무기 각성 1단계, Act 2 개방"},
    "a2_s05": {"npc_rescue": "rune_engraver", "town": None, "unlock": ["skill_rune_socket_1", "rune_fire"],
               "summary": "룬 각인사 구출 — 무기에 개조 스킬 룬 1개 장착, '화염의 룬' 사용 가능"},
    "a2_s10": {"npc_rescue": None, "town": "rebuild_greenhouse", "unlock": ["potion_slot_2", "element_reroll"],
               "summary": "온실 재건 — 물약 2칸, 약초상이 무기 원소 재부여 제공"},
    "a2_s15": {"npc_rescue": None, "town": "upgrade_smithy_2", "unlock": ["skill_rune_socket_2", "salvage_bonus_2"],
               "summary": "대장간 2단계 — 개조 스킬 룬 2개 장착, 분해 환원량 증가"},
    "a2_s20": {"npc_rescue": None, "town": "rebuild_training_ground", "unlock": ["weapon_awakening_2", "act3", "hidden_tier_3", "rune_gamble"],
               "summary": "용광로의 감시자 처치 — 무기 각성 2단계, Act 3 개방, '도박사의 룬' 사용 가능"},
    "a3_s05": {"npc_rescue": "ancient_scholar", "town": None, "unlock": ["codex", "option_lock_1"],
               "summary": "고대 학자 구출 — 도감, 연성 시 특수 옵션 1개 고정"},
    "a3_s10": {"npc_rescue": None, "town": "rebuild_grand_library", "unlock": ["circle_level_cap_up", "blessing_reroll_1"],
               "summary": "대도서관 재건 — 마법진 레벨 상한 증가, 던전 축복 다시 뽑기 1회"},
    "a3_s15": {"npc_rescue": None, "town": "upgrade_rune_workshop_2", "unlock": ["skill_rune_socket_3", "mythic_pity_boost"],
               "summary": "룬 공방 2단계 — 개조 스킬 룬 3개 장착, 신화 천장 단축"},
    "a3_s20": {"npc_rescue": None, "town": "restore_aether_plaza", "unlock": ["weapon_awakening_3", "endless_spire", "hard_mode"],
               "summary": "첨탑의 눈 처치 — 무기 각성 3단계(신화 고유기 해방), 무한 첨탑과 고난 모드 개방"},
}

# (이름, 해금 스테이지, 모드, 규칙, 보상)
HIDDEN = {
    1: [("잊힌 납골 금고", 3, "treasure", "적 없음. 함정 방 3개를 통과하면 상자", {"mana": 8}),
        ("고블린 암시장", 6, "gauntlet", "제한 시간 90초 안에 5웨이브", {"scrap": 30, "mana": 6}),
        ("왕비의 묘실", 10, "elite_rush", "정예 3마리 연속전, 회복 없음", {"mana": 14}),
        ("침수 통로", 14, "hazard", "수위가 차오름 — 높은 곳으로 이동하며 전투", {"scrap": 40, "mana": 10}),
        ("왕의 무기고", 18, "weapon_trial", "주어진 일반 등급 무기로만 클리어", {"mana": 20, "ember": 2})],
    2: [("봉인된 주형실", 3, "treasure", "용암이 차오르기 전에 상자 회수", {"ember": 8}),
        ("임프 도박장", 6, "gamble", "방마다 보상 2배 또는 0 선택", {"ember": 10, "mana": 10}),
        ("과열 시험로", 10, "hazard", "바닥이 주기적으로 달아오름", {"ember": 16}),
        ("쇳물 저장고", 14, "gauntlet", "골렘 6마리 동시 등장", {"ember": 22}),
        ("감시자의 설계실", 18, "elite_rush", "정예 4마리 연속전", {"ember": 28, "heart": 1})],
    3: [("거울 뒤의 방", 3, "mirror", "자기 무기를 든 분신과 1:1", {"heart": 2, "ember": 10}),
        ("금서 보관실", 6, "curse", "저주 1개를 받고 시작, 보상 증가", {"heart": 3}),
        ("별이 지는 방", 10, "gauntlet", "어둠 속 7웨이브, 시야 축소", {"heart": 4}),
        ("시간의 틈", 14, "time_attack", "60초. 처치할 때마다 +3초", {"heart": 5}),
        ("눈의 요람", 18, "boss_rematch", "강화된 중간 보스 3종 연속전", {"heart": 8})],
}


# 플레이어 성장·전투력 공식은 combat_build_master.json의 player_progression이 단일 기준이다.
COMBAT = json.loads((ROOT / "data" / "combat_build_master.json").read_text(encoding="utf-8"))
PROG = COMBAT["player_progression"]
GRADE = {k: v["power_mult"] for k, v in COMBAT["grades"].items()}
TARGET = PROG["boss_targets"]
HORDE = COMBAT["expedition"]["horde"]
HP_GROWTH, DMG_GROWTH = PROG["enemy_growth"]["hp_per_stage"], PROG["enemy_growth"]["damage_per_stage"]
LATE_FROM = PROG["enemy_growth"]["late_from_order"]
HP_LATE, DMG_LATE = PROG["enemy_growth"]["hp_per_stage_late"], PROG["enemy_growth"]["damage_per_stage_late"]
ENH_CAP = PROG["expected_build"]["enhance_cap"]


def hp_scale(n):
    """적 체력 배율. n = 성장 횟수(일반 몹은 순번-1, 보스 체력은 순번). 순번 21 뒤로는 완만한 성장률을 쓴다(안전 강화 기준)."""
    k = LATE_FROM - 1
    return HP_GROWTH ** min(n, k) * HP_LATE ** max(0, n - k)


def dmg_scale(n):
    k = LATE_FROM - 1
    return DMG_GROWTH ** min(n, k) * DMG_LATE ** max(0, n - k)

REF_DPS = sum(w["base_attack"] * w["basic_dps_mult"] for w in COMBAT["weapon_classes"].values()) / len(COMBAT["weapon_classes"])
CRIT = 1 + PROG["crit"]["base_chance"] * (PROG["crit"]["base_mult"] - 1)
# 중간 보스 9종 공통 연출: 전용 그림 없이 기존 몬스터를 1.4배로 키우고 틴트 + 오라
MID_BOSS_SCALE = 1.4
MONSTER_BASE_XP = 6

TREASURE_OBJECTS = {
    1: {"chests": [{"type": "treasure_chest", "count": 1, "sprite": "res://assets/tiles/biome_prop_r0_c5.png"}],
        "breakables": [{"type": "bone_pile", "count": [6, 9], "sprite": "res://assets/tiles/biome_prop_r0_c4.png", "drop": {"scrap": [1, 2]}},
                       {"type": "crate", "count": [4, 6], "sprite": "res://assets/tiles/biome_prop_r0_c2.png", "drop": {"scrap": [1, 3]}}],
        "traps": [{"type": "spike_floor", "damage_max_hp_ratio": 0.12, "cycle": 1.6}, {"type": "arrow_wall", "damage_max_hp_ratio": 0.1, "interval": 2.0},
                  {"type": "collapsing_floor", "damage_max_hp_ratio": 0.15, "delay": 0.7}]},
    2: {"chests": [{"type": "treasure_chest", "count": 1, "sprite": "res://assets/tiles/biome_prop_r0_c5.png"}],
        "breakables": [{"type": "slag_urn", "count": [6, 9], "sprite": "res://assets/tiles/biome_prop_r1_c5.png", "drop": {"ember": [1, 2]}}],
        "traps": [{"type": "rising_lava", "damage_max_hp_ratio": 0.2, "time_limit": 75}, {"type": "steam_vent", "damage_max_hp_ratio": 0.1, "cycle": 2.2},
                  {"type": "gear_crusher", "damage_max_hp_ratio": 0.18, "cycle": 2.8}]},
}


def expected_build(g):
    """전체 순번 g(1~60)에서 기대하는 플레이어 장비 — recommended_power의 기준."""
    grade = next(name for limit, name in PROG["expected_build"]["grade_by_order"] if g <= limit)
    return {"level": g, "grade": grade, "enhance": min(ENH_CAP, (g - 1) // 4)}


STATS = PROG["stats"]
PROC = COMBAT["gear"]["on_hit_proc"]


def proc_mult(grade):
    """전설 이상 무기의 타격 시 발동 마법(벼락·유성)이 더해 주는 기대 DPS 배율."""
    return 1 + PROC["expected_dps_bonus"] if grade in PROC["grades"] else 1.0


def stat_points(level):
    """그 레벨에서 기대하는 스탯 분배: 받은 포인트((레벨-1)×3)를 expected_split대로 나눈 것."""
    total = (level - 1) * STATS["points_per_level"]
    return {k: total * v for k, v in STATS["expected_split"].items()}


def stat_sum(level, key):
    pts = stat_points(level)
    return sum(STATS["defs"][k]["per_point"].get(key, 0.0) * pts[k] for k in pts)


def stat_dps_mult(level):
    """스탯이 기본 공격 DPS에 곱하는 배율(힘의 공격력, 민첩의 공격 속도·치명타 확률)."""
    c0, m = PROG["crit"]["base_chance"], PROG["crit"]["base_mult"]
    crit = (1 + (c0 + stat_sum(level, "crit_chance")) * (m - 1)) / (1 + c0 * (m - 1))
    return (1 + stat_sum(level, "attack_pct")) * (1 + stat_sum(level, "attack_speed")) * crit


def player_stats(level, grade, enhance, with_stats=True):
    lv = PROG["aether_level"]
    step = PROG["enhancement"]["mult_per_step"] ** enhance
    dps = REF_DPS * lv["attack_growth_per_level"] ** (level - 1) * GRADE[grade] * step * CRIT
    max_hp = lv["base_max_hp"] * lv["max_hp_growth_per_level"] ** (level - 1) * GRADE[grade] * step
    armor = PROG["armor"]["base_armor_value"] * GRADE[grade] * step
    if with_stats:
        dps *= stat_dps_mult(level) * proc_mult(grade)
        max_hp += stat_sum(level, "max_hp")
        armor += stat_sum(level, "armor")
    return {"effective_dps": dps, "max_hp": max_hp, "armor_value": armor,
            "combat_power": int(dps * 2.5 + max_hp * 0.4 + armor * 3.0)}


def boss_seconds(kind, sid):
    return TARGET["seconds_to_kill"]["overrides"].get(sid, TARGET["seconds_to_kill"][kind])


def enemy_hp_scale(g, n):
    """적 체력 배율. 성장률 × 기대 스탯(고르게 찍었을 때)의 DPS 배율 — 스탯을 찍어도 처치 시간이 예전과 같게."""
    return hp_scale(n) * stat_dps_mult(g) * proc_mult(expected_build(g)["grade"])


def enemy_dmg_scale(g, n):
    """적 피해 배율. 성장률 × 기대 스탯의 최대 체력 배율 — 체력 스탯을 찍어도 몇 대 맞으면 쓰러지는지가 예전과 같게."""
    b = expected_build(g)
    return dmg_scale(n) * player_stats(**b)["max_hp"] / player_stats(**b, with_stats=False)["max_hp"]


def boss_numbers(g, seconds, hits):
    """기대 장비로 seconds초 만에 잡히고 hits대 맞으면 쓰러지는 보스의 (체력, 한 방 피해)."""
    p = player_stats(**expected_build(g))
    red = min(0.6, p["armor_value"] / (p["armor_value"] + 60 * enemy_dmg_scale(g, g - 1)))
    return int(round(seconds * p["effective_dps"])), round(p["max_hp"] / hits / (1 - red), 1)


def xp_to_next(lv):
    return int(round(80 * lv ** 1.6, -1))


def balance(stages):
    """기대 장비(expected_build)로 싸울 때의 체감 난이도. 플레이테스트 전 눈으로 확인하는 용도."""
    rows = []
    for st in stages:
        if st["stage"] not in (1, 5, 10, 15, 20):
            continue
        g = st["order"]
        p = player_stats(**expected_build(g))
        pool = [MONSTERS[m] for m in st["enemy_pool"]]
        mob_hp = sum(m["hp"] for m in pool) / len(pool) * st["enemy_scale"]["hp"]
        mob_dmg = sum(m["damage"] for m in pool) / len(pool) * st["enemy_scale"]["damage"]
        red = min(0.6, p["armor_value"] / (p["armor_value"] + 60 * st["enemy_scale"]["damage"]))
        row = {"stage": st["id"], "build": expected_build(g), "combat_power": p["combat_power"],
               "player_dps": round(p["effective_dps"]), "player_max_hp": round(p["max_hp"]),
               "mob_hp": round(mob_hp), "seconds_to_kill_mob": round(mob_hp / p["effective_dps"], 2),
               "mob_hits_to_die": round(p["max_hp"] / (mob_dmg * (1 - red)), 1)}
        if "boss" in st:
            row["boss_hp"] = st["boss"]["hp"]
            row["seconds_to_kill_boss"] = round(st["boss"]["hp"] / p["effective_dps"])
            row["boss_hits_to_die"] = round(p["max_hp"] / (st["boss"]["damage"] * (1 - red)), 1)
        rows.append(row)
    return rows


def build():
    acts, stages, hidden = [], [], []
    for act in ACTS:
        a = act["index"]
        stage_ids = []
        for s in range(1, 21):
            g = (a - 1) * 20 + s  # 전체 순번 1~60
            sid = f"a{a}_s{s:02d}"
            stage_ids.append(sid)
            kind = "act_boss" if s == 20 else "mid_boss" if s in (5, 10, 15) else "elite" if s in (9, 14, 19) else "normal"
            pool = act["pool"] if s > 3 else act["pool"][: max(1, len(act["pool"]) // 2)]
            st = {
                "id": sid, "act": a, "stage": s, "order": g, "name": act["names"][s - 1], "type": kind,
                "requires": None if g == 1 else (f"a{a}_s{s - 1:02d}" if s > 1 else f"a{a - 1}_s20"),
                "recommended_power": int(round(player_stats(**expected_build(g))["combat_power"], -1)),
                "enemy_scale": {"hp": round(enemy_hp_scale(g, g - 1), 3), "damage": round(enemy_dmg_scale(g, g - 1), 3)},
                "rooms": {"normal": 4 + (s - 1) // 5, "act_boss": 2, "mid_boss": 3, "elite": 5 + (s - 1) // 5}[kind],
                "blessing_picks": {"normal": 2, "elite": 3, "mid_boss": 2, "act_boss": 1}[kind],
                "enemy_pool": pool,
                "enemies_per_room": HORDE["per_act"][str(a)]["regular"],
                "swarm_per_room": HORDE["per_act"][str(a)]["swarm"],      # 경량 잡몹 무리(체력 40%·빠름). 2·3막의 몰이사냥 물량
                "drops": {
                    act["primary_material"]: [3 + s // 4, 6 + s // 3],
                    act["secondary_material"]: [0 if s < 6 else 1, 1 + s // 6],
                },
                "key_drop_chance": {"normal": 0.06, "elite": 0.25, "mid_boss": 0.5, "act_boss": 1.0}[kind],
                "first_clear_bonus": {act["primary_material"]: 10 + 2 * s},
            }
            kills = st["rooms"] * (sum(st["enemies_per_room"]) + sum(st["swarm_per_room"])) / 2
            st["xp_reward"] = {"clear": int(round(xp_to_next(min(g, 59)) * 0.7, -1)),
                               "per_kill": max(1, int(round(xp_to_next(min(g, 59)) * 0.3 / kills)))}
            if kind == "mid_boss":
                e = ELITES[sid]
                st["boss"] = {"id": e["id"], "name": e["name"], "kind": "mid_boss", "base": e["base"],
                              "sprites": MONSTERS[e["base"]]["sprites"],
                              "visual": {"scale": MID_BOSS_SCALE, "modulate": e["tint"],
                                         "aura": {"effect": "boss_aura", "color": e["tint"], "radius": 34, "pulse": 1.2}},
                              "count": e.get("count", 1),
                              "patterns": e["patterns"]}
                st["boss"]["hp"], st["boss"]["damage"] = boss_numbers(g, boss_seconds("mid_boss", sid), TARGET["hits_to_die"]["mid_boss"])
                if st["boss"]["count"] > 1:      # 여럿이 한꺼번에 공격하므로 한 마리의 한 방은 마리 수로 나눈다
                    st["boss"]["damage"] = round(st["boss"]["damage"] / st["boss"]["count"], 1)
                if st["boss"]["count"] > 1:
                    st["boss"]["hp_note"] = "hp는 전체 합계. count마리가 똑같이 나눠 가진다."
            if kind == "act_boss":
                b = dict(BOSSES[act["boss"]])
                k = b.pop("base_hp_kind")
                st["boss"] = {"id": act["boss"], "kind": k, **b}
                st["boss"]["hp"], st["boss"]["damage"] = boss_numbers(g, boss_seconds(k, sid), TARGET["hits_to_die"][k])
                st["drops"]["heart"] = [1, 1] if a < 3 else [6, 10]
            if "boss" not in st:
                # 보스가 없는 깊이의 3층 끝 방: 이 막의 최종 보스가 그대로 나온다. 수치만 이 깊이의 기대 장비에 맞춘다
                hp, dmg = boss_numbers(g, TARGET["floor3"]["seconds_to_kill"], TARGET["floor3"]["hits_to_die"])
                st["floor3_boss"] = {"hp": hp, "damage": dmg}
            if sid in MILESTONES:
                st["milestone"] = MILESTONES[sid]
            stages.append(st)
        hid_ids = []
        for i, (name, req, mode, rule, reward) in enumerate(HIDDEN[a], 1):
            hid = f"a{a}_h{i}"
            hid_ids.append(hid)
            g = (a - 1) * 20 + req
            treasure = mode == "treasure"
            hidden.append({
                "id": hid, "act": a, "index": i, "name": name, "type": "key_dungeon", "mode": mode, "rule": rule,
                "requires_stage": f"a{a}_s{req:02d}", "entry_cost": {act["key"]: 1},
                "recommended_power": int(round(player_stats(**expected_build(min(60, g + 3)))["combat_power"], -1)),
                "enemy_scale": None if treasure else {"hp": round(enemy_hp_scale(min(g + 3, 60), g + 2), 3), "damage": round(enemy_dmg_scale(min(g + 3, 60), g + 2), 3)},
                "enemies": [] if treasure else act["pool"], "rooms": 3, "blessing_picks": 0 if treasure else 1,
                **({"objects": TREASURE_OBJECTS[a]} if treasure else {}),
                "reward": reward,
                "first_clear_reward": {"guaranteed_grade_floor": ["rare", "rare", "rare", "legendary", "legendary"][i - 1],
                                       "note": "첫 클리어 시 다음 연성 1회의 최저 등급 보장"},
            })
        acts.append({k: act[k] for k in ("id", "index", "name", "name_en", "tiles", "primary_material", "secondary_material")}
                    | {"key_item": act["key"], "final_boss": act["boss"], "stages": stage_ids, "hidden_dungeons": hid_ids})

    data = {
        "version": 1,
        "note": "tools/build_stages.py가 생성. 수치는 플레이테스트 전 초안이므로 직접 고치지 말고 생성기를 수정할 것.",
        "materials": {
            "scrap": {"name": "고철 조각", "score": 10}, "mana": {"name": "마력석", "score": 30},
            "ember": {"name": "불꽃 광석", "score": 55}, "heart": {"name": "심연의 심장", "score": 100},
        },
        "keys": {"catacomb_key": {"name": "묘지 열쇠", "act": 1}, "foundry_key": {"name": "용광로 열쇠", "act": 2}, "spire_key": {"name": "첨탑 열쇠", "act": 3}},
        "npcs": {
            "blacksmith": {"name": "대장장이", "rescued_at": "a1_s05", "service": "무기 분해, 재료 환원, 개조 룬 슬롯 확장"},
            "herbalist": {"name": "약초상", "rescued_at": "a1_s15", "service": "던전 물약, 무기 원소 재부여"},
            "rune_engraver": {"name": "룬 각인사", "rescued_at": "a2_s05", "service": "개조 스킬 룬 장착·교체"},
            "ancient_scholar": {"name": "고대 학자", "rescued_at": "a3_s05", "service": "도감, 특수 옵션 고정, 마법진 레벨 상한"},
        },
        "weapon_awakening": {
            "weapon_awakening_1": {"unlocked_at": "a1_s20", "effect": "희귀 이상 무기 각성 가능 — 기본 공격 콤보 마지막 타에 원소 효과 확정 발동"},
            "weapon_awakening_2": {"unlocked_at": "a2_s20", "effect": "전설 이상 무기 각성 가능 — 우클릭 스킬 재사용 대기시간 -20%, 특수 옵션 수치 +25%"},
            "weapon_awakening_3": {"unlocked_at": "a3_s20", "effect": "신화 무기 각성 가능 — 무기별 신화 고유기 해방"},
        },
        "boss_hp": {"formula": PROG["formulas"]["boss_hp"], "damage_formula": PROG["formulas"]["boss_damage"], "targets": TARGET,
                    "note": "보스의 hp·damage 필드는 이 공식으로 미리 계산한 값이다. enemy_scale을 다시 곱하지 않는다."},
        "recommended_power_basis": {"formula": PROG["formulas"]["combat_power"], "expected_build": PROG["expected_build"],
                                    "reference_dps_lv1": round(REF_DPS, 1), "note": "5개 무기 기본 공격 DPS의 평균을 기준으로 삼는다."},
        "balance_check": balance(stages),
        "monsters": {k: {**v, "xp": MONSTER_BASE_XP} for k, v in MONSTERS.items()},
        "acts": acts,
        "stages": stages,
        "hidden_dungeons": hidden,
    }
    out = ROOT / "data" / "stages_master.json"
    out.parent.mkdir(exist_ok=True)
    out.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")

    # 검증
    assert len(stages) == 60 and len(hidden) == 15
    ids = {s["id"] for s in stages}
    assert all(s["requires"] in ids for s in stages[1:]) and all(h["requires_stage"] in ids for h in hidden)
    assert sum("milestone" in s for s in stages) == 12 and sum("boss" in s for s in stages) == 12
    assert {s["milestone"]["npc_rescue"] for s in stages if "milestone" in s} - {None} == set(data["npcs"])
    assert all(m in MONSTERS for s in stages for m in s["enemy_pool"]) and all(m in MONSTERS for h in hidden for m in h["enemies"])
    assert all((h["mode"] == "treasure") == (h["enemies"] == []) == ("objects" in h) for h in hidden)
    assert all(("boss" in s) != ("floor3_boss" in s) for s in stages)
    missing = set()

    def walk(o):
        if isinstance(o, dict):
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)
        elif isinstance(o, str) and o.startswith("res://") and not (ROOT / o[6:]).exists():
            missing.add(o)

    walk(data)
    assert not missing, missing
    print(f"stages {len(stages)}, hidden {len(hidden)}, milestones 12, asset paths ok -> {out}")


if __name__ == "__main__":
    build()
