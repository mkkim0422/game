"""마을 배경의 연금 마법진 5시 방향 얼룩을 고친다.
원본 그림에는 주인공이 불타는 검을 들고 마법진 5시 방향 고리 위에 서 있었다. clean_town_map.py가 그 자리를
주변 색으로 번지게 메우면서 고리와 룬 문양이 뭉개져 희끄무레한 얼룩이 남았다.
마법진은 좌우 대칭이므로, 멀쩡한 7시 방향을 좌우로 뒤집어 5시 방향에 이어 붙인다(seamlessClone: 무늬는 왼쪽 것,
색은 붙는 자리 둘레에 맞춘다 — 오른쪽 절반은 불빛 때문에 노란빛이라 그냥 덮으면 네모난 경계가 보인다).
clean_town_map.py로 배경을 다시 만든 뒤에는 이 스크립트를 한 번 돌린다(이미 고친 그림에 또 돌려도 눈에 띄는 변화는 없다).
  python tools/repair_circle.py            (필요: opencv-python, numpy)
"""
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
PATH = ROOT / "assets" / "maps" / "town_plaza_v2.png"
CENTER_GUESS = (1596, 719)            # 마법진 중심(그림 픽셀). town_plaza.json의 circle 지점 [1298, 585] × 3168/2576
DAMAGE = (1656, 734, 1826, 872)       # 얼룩과 그 오른쪽 뿌연 자국이 남은 영역 (x1, y1, x2, y2)
EDGE = 3


def find_axis(a):
    """마법진 위쪽 절반(손상 없음)의 밝은 선이 좌우로 가장 잘 겹치는 세로축을 찾는다.
    돌려주는 값 s: 왼쪽 열 x와 짝이 되는 오른쪽 열은 s - x. (청록 정도로 비교하면 오른쪽 절반의 노란 불빛 때문에 축이 틀어진다)"""
    gx, gy = CENTER_GUESS
    band = (a[gy - 200:gy - 20].max(axis=2) > 170).astype(np.float32)
    half = 210
    best = None
    for s in range(2 * gx - 60, 2 * gx + 61):      # s = 왼쪽 x + 오른쪽 x (반 픽셀 단위로 축을 옮겨 본다)
        left_end = (s - 1) // 2
        right_start = s - left_end
        left = band[:, left_end - half + 1:left_end + 1][:, ::-1]
        right = band[:, right_start:right_start + half]
        score = float((left * right).sum() / max(1.0, np.maximum(left, right).sum()))
        if best is None or score > best[0]:
            best = (score, s)
    return best[1]


def main():
    img = cv2.imread(str(PATH), cv2.IMREAD_COLOR)      # BGR
    axis = find_axis(img)
    x1, y1, x3, y3 = DAMAGE
    cols = axis - np.arange(x1, x3)      # 오른쪽 열 x의 짝은 왼쪽 열 (axis - x)
    patch = np.ascontiguousarray(img[y1:y3][:, cols])
    mask = np.zeros(patch.shape[:2], np.uint8)
    cv2.ellipse(mask, ((x3 - x1) // 2, (y3 - y1) // 2), ((x3 - x1) // 2 - 3, (y3 - y1) // 2 - 3), 0, 0, 360, 255, cv2.FILLED)
    mask[:EDGE] = 0
    mask[-EDGE:] = 0
    mask[:, :EDGE] = 0
    mask[:, -EDGE:] = 0
    out = cv2.seamlessClone(patch, img, mask, ((x1 + x3) // 2, (y1 + y3) // 2), cv2.NORMAL_CLONE)
    cv2.imwrite(str(PATH), out)
    print("axis x = %.1f, patched %s from x %d..%d" % (axis / 2.0, DAMAGE, cols.min(), cols.max()))


if __name__ == "__main__":
    main()
