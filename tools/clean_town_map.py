"""마을 배경에서 그림에 박혀 있는 캐릭터를 지우고, 훈련 허수아비를 따로 떼어 낸다.
  입력: raw_images/town_plaza_v2_original.png (손대지 않은 원본)
  출력: assets/maps/town_plaza_v2.png            (주인공·주민 5명·허수아비 2개가 지워진 배경)
        assets/sprites/props/training_dummy_{1,2}.png (투명 배경 허수아비)
python tools/clean_town_map.py
이 스크립트를 돌린 뒤에는 tools/repair_circle.py를 한 번 돌린다(주인공을 지운 자리의 마법진 5시 방향 얼룩을 고친다).
"""
import json
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
src = cv2.imread(str(ROOT / "raw_images" / "town_plaza_v2_original.png"))
H, W = src.shape[:2]
out = src.copy()

# 바닥 무늬를 옮겨 붙여 지울 영역 (x1, y1, x2, y2) — 원본 픽셀 좌표
CLONE = {
    "hero": (1728, 766, 1836, 900),
    "villager_woman": (1790, 528, 1852, 622),
    "villager_blond": (1852, 556, 1902, 648),
    "villager_brown": (1906, 596, 1964, 692),
    "villager_elder": (2306, 542, 2362, 636),
    "villager_logs": (1128, 622, 1178, 716),
    "dummy_2": (2906, 1092, 2994, 1202),
}
# 주변 색을 번지게 해서 지울 영역 (다각형)
SMEAR = {
    "hero_sword": [(1670, 760), (1714, 756), (1732, 800), (1732, 874), (1698, 874)],
}
DUMMY_1 = (2652, 846, 2748, 962)     # 뒤에 울타리가 있어 따로 처리
FENCE_BOTTOM = 908                   # 이 위쪽은 울타리가 반복되는 무늬


def all_masks():
    m = np.zeros((H, W), np.uint8)
    for x1, y1, x2, y2 in list(CLONE.values()) + [DUMMY_1]:
        m[y1:y2, x1:x2] = 255
    for poly in SMEAR.values():
        cv2.fillPoly(m, [np.array(poly, np.int32)], 255)
    return m


BUSY = cv2.dilate(all_masks(), np.ones((9, 9), np.uint8))


def ring_cost(box, dx, dy):
    """지울 영역 테두리와, (dx,dy)만큼 떨어진 후보 영역 테두리의 색 차이."""
    x1, y1, x2, y2 = box
    sx1, sy1, sx2, sy2 = x1 + dx, y1 + dy, x2 + dx, y2 + dy
    if sx1 < 8 or sy1 < 8 or sx2 > W - 8 or sy2 > H - 8:
        return None
    if BUSY[sy1:sy2, sx1:sx2].any():
        return None
    t = 6
    cost = 0.0
    for (a, b) in (((y1 - t, y1), (x1, x2)), ((y2, y2 + t), (x1, x2)), ((y1, y2), (x1 - t, x1)), ((y1, y2), (x2, x2 + t))):
        tgt = src[a[0]:a[1], b[0]:b[1]].astype(np.float32)
        cand = src[a[0] + dy:a[1] + dy, b[0] + dx:b[1] + dx].astype(np.float32)
        cost += np.abs(tgt - cand).mean()
    # 후보 안쪽이 밋밋한 바닥일수록 좋다(물건·벽이 섞이면 감점)
    inner = src[sy1:sy2, sx1:sx2].astype(np.float32)
    border = np.concatenate([src[y1 - t:y1, x1:x2].reshape(-1, 3), src[y2:y2 + t, x1:x2].reshape(-1, 3)]).astype(np.float32)
    cost += 0.6 * np.abs(inner.mean(axis=(0, 1)) - border.mean(axis=0)).mean() + 0.25 * max(0.0, inner.std() - border.std())
    return cost


# 검과 불티를 먼저 주변 색으로 메운다(몸통을 덮을 때 테두리에 불빛이 번지지 않게)
smear = np.zeros((H, W), np.uint8)
for poly in SMEAR.values():
    cv2.fillPoly(smear, [np.array(poly, np.int32)], 255)
sx1, sy1, sx2, sy2 = 1800, 750, 1900, 900
b, g, r = [src[sy1:sy2, sx1:sx2, i].astype(np.int32) for i in range(3)]
sparks = ((r - b > 34) & (r > 105) & (r - g > 14)).astype(np.uint8) * 255
smear[sy1:sy2, sx1:sx2] |= cv2.dilate(sparks, np.ones((7, 7), np.uint8))
hx1, hy1, hx2, hy2 = CLONE["hero"]
smear[hy1:hy2, hx1:hx2] = 255      # 몸통도 같이 메워야 검 손잡이 색이 번지지 않는다(몸통은 뒤에서 바닥 무늬로 다시 덮음)
out = cv2.inpaint(out, smear, 4, cv2.INPAINT_TELEA)

report = {}
for name, box in CLONE.items():
    x1, y1, x2, y2 = box
    best = None
    for dy in range(-170, 171, 6):
        for dx in range(-230, 231, 6):
            c = ring_cost(box, dx, dy)
            if c is not None and (best is None or c < best[0]):
                best = (c, dx, dy)
    _, dx, dy = best
    patch = src[y1 + dy:y2 + dy, x1 + dx:x2 + dx]
    mask = np.full(patch.shape[:2], 255, np.uint8)
    out = cv2.seamlessClone(patch, out, mask, ((x1 + x2) // 2, (y1 + y2) // 2), cv2.NORMAL_CLONE)
    report[name] = {"from_offset": [dx, dy], "cost": round(float(best[0]), 1)}

# 허수아비 1: 울타리 부분은 옆 칸 울타리를 그대로 옮기고, 아래 풀밭은 주변 색으로 메운다
x1, y1, x2, y2 = DUMMY_1
strip = cv2.cvtColor(src[850:900, 2520:2990], cv2.COLOR_BGR2GRAY).astype(np.float32)
strip -= strip.mean()
period = max(range(30, 120), key=lambda p: float((strip[:, :-p] * strip[:, p:]).mean()))
shift = period * int(np.ceil((x2 - x1 + 8) / period))
for x in range(x1, x2):      # 허수아비 자신과 겹치지 않는 가장 가까운 칸에서 가져온다
    sx = x + period if x + period >= x2 else x + 2 * period
    out[y1:FENCE_BOTTOM, x] = src[y1:FENCE_BOTTOM, sx]
low = np.zeros((H, W), np.uint8)
low[FENCE_BOTTOM - 4:y2, x1:x2] = 255
out = cv2.inpaint(out, low, 7, cv2.INPAINT_TELEA)
report["dummy_1"] = {"fence_period": period, "copied_from_dx": shift}

cv2.imwrite(str(ROOT / "assets" / "maps" / "town_plaza_v2.png"), out)

# 허수아비를 투명 배경 스프라이트로 떼어 낸다: 손으로 잡은 윤곽 안에서 풀색(초록이 우세한 픽셀)만 뺀다
SHAPES = {
    1: {"head": (2696, 867, 18, 18), "rects": [(2676, 880, 2720, 934), (2655, 884, 2738, 907), (2691, 930, 2705, 953)]},
    2: {"head": (2948, 1109, 18, 17), "rects": [(2929, 1123, 2971, 1175), (2909, 1123, 2992, 1149), (2944, 1172, 2956, 1198)]},
}
props = ROOT / "assets" / "sprites" / "props"
props.mkdir(parents=True, exist_ok=True)
for i, box in enumerate((DUMMY_1, CLONE["dummy_2"]), 1):
    x1, y1, x2, y2 = box
    shape = np.zeros((H, W), np.uint8)
    cx, cy, rx, ry = SHAPES[i]["head"]
    cv2.ellipse(shape, (cx, cy), (rx, ry), 0, 0, 360, 255, cv2.FILLED)
    for rx1, ry1, rx2, ry2 in SHAPES[i]["rects"]:
        shape[ry1:ry2, rx1:rx2] = 255
    crop = src[y1:y2, x1:x2].astype(np.int32)
    b_, g_, r_ = crop[..., 0], crop[..., 1], crop[..., 2]
    straw = (r_ >= g_ + 4) | (r_ + g_ + b_ < 150)      # 짚·나무·빨간 과녁, 그리고 검은 외곽선
    alpha = (shape[y1:y2, x1:x2] > 0) & straw
    alpha = cv2.morphologyEx(alpha.astype(np.uint8) * 255, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8))
    n, labels, stats, _ = cv2.connectedComponentsWithStats(alpha)
    alpha = np.where(labels == 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA])), 255, 0).astype(np.uint8)
    cnts, _ = cv2.findContours(alpha, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    cv2.drawContours(alpha, cnts, -1, 255, cv2.FILLED)
    cv2.imwrite(str(props / f"training_dummy_{i}.png"), np.dstack([src[y1:y2, x1:x2], alpha]))
    ys, xs = np.nonzero(alpha)
    report[f"dummy_{i}_sprite"] = {"top_left": [x1, y1], "size": [x2 - x1, y2 - y1],
                                   "foot": [int(x1 + xs.mean()), int(y1 + ys.max())]}

print(json.dumps(report, ensure_ascii=False, indent=1))
