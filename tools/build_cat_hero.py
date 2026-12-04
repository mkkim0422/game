"""고양이 용사 그림을 만든다(코드로 찍는 48x48 픽셀아트).
  외형 5종(wanderer 방랑자 · plate 판금 · ranger 순찰자 · shadow 그림자 · arcane 비전 로브) × 성별 2종마다
  - assets/sprites/cat/cat_<외형>_<성별>.png       : 프레임 시트(48px 칸, 순서는 FRAMES)
  - assets/sprites/cat/cat_<외형>_<성별>_mask.png  : 염색 마스크(빨강 = 포인트 천(머리 염색약) · 초록 = 의상(의상 염색약) · 파랑 = 금속)
                                                   털·눈·수염·외곽선·금장식은 마스크에 없어 염색되지 않는다
  - assets/sprites/cat/cat_ears_<성별>.png         : 귀만 그린 시트(모자를 쓰면 모자 위에 겹쳐 귀가 모자를 뚫고 나온다)
  - assets/sprites/cat/cat_meta.json               : 프레임 순서와 프레임마다 머리 꼭대기(모자 자리) 보정값
  색은 모두 0.95(242) 이하: HDR 글로우(임계 1.05)에 번지지 않는다.
  python tools/build_cat_hero.py [미리보기를 저장할 폴더]      (필요: pillow)
"""
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "sprites" / "cat"
N = 48
FRAMES = ["down_idle0", "down_idle1", "down_walk0", "down_walk1",
          "up_idle0", "up_idle1", "up_walk0", "up_walk1",
          "side_idle0", "side_idle1", "side_walk0", "side_walk1",
          "attack0", "attack1", "dash0", "dash1", "jump_down", "jump_up", "jump_side"]
LOOKS = ["wanderer", "plate", "ranger", "shadow", "arcane"]
MAXC = 242

INK = (54, 34, 42)
FUR = {
    "male": {"base": (236, 150, 74), "light": (242, 186, 116), "dark": (198, 110, 50), "stripe": (188, 98, 44), "iris": (96, 176, 84)},
    "female": {"base": (222, 220, 232), "light": (240, 238, 242), "dark": (172, 170, 192), "stripe": (148, 146, 172), "iris": (84, 148, 226)},
}
WHITE = (240, 236, 228)
PINK = (238, 150, 166)
NOSE = (226, 106, 132)
BLUSH = (240, 170, 176)
GOLD = (232, 188, 76)
GOLD_D = (186, 136, 48)
# 의상 색: [의상(초록 채널), 포인트(빨강 채널)]
OUTFIT = {
    "wanderer": {"cloth": (150, 100, 60), "accent": (206, 64, 64), "belt": (92, 62, 42)},
    "plate": {"cloth": (180, 190, 210), "accent": (64, 96, 186), "belt": (122, 132, 158)},
    "ranger": {"cloth": (76, 150, 86), "accent": (214, 172, 82), "belt": (112, 80, 56)},
    "shadow": {"cloth": (118, 74, 168), "accent": (210, 64, 126), "belt": (58, 52, 76)},
    "arcane": {"cloth": (72, 86, 186), "accent": (160, 96, 214), "belt": (72, 86, 186)},
}


class Canvas:
    def __init__(self):
        self.c = [[None] * N for _ in range(N)]     # (rgb, tag)

    def put(self, x, y, rgb, tag):
        if 0 <= x < N and 0 <= y < N:
            self.c[y][x] = (tuple(min(MAXC, max(0, int(v))) for v in rgb), tag)

    def get(self, x, y):
        return self.c[y][x] if 0 <= x < N and 0 <= y < N else None

    def shape(self, draw_fn, rgb, tag, shade=True, light=None, dark=None, only_over=None, border=False):
        m = Image.new("L", (N, N), 0)
        draw_fn(ImageDraw.Draw(m))
        px = m.load()
        pts = [(x, y) for y in range(N) for x in range(N) if px[x, y] > 127]
        s = set(pts)
        for x, y in pts:
            if only_over is not None:
                cur = self.get(x, y)
                if cur is None or cur[1] not in only_over:
                    continue
            col = rgb
            if shade:
                if (x, y + 1) not in s or (x + 1, y + 1) not in s:
                    col = dark or tuple(v * 0.78 for v in rgb)
                elif (x, y - 1) not in s and (x - 1, y) in s:
                    col = light or tuple(min(MAXC, v * 1.12 + 8) for v in rgb)
            self.put(x, y, col, tag)
        if border:      # 겹친 부분 둘레에 외곽선(꼬리·팔·머리가 옷 위에서도 또렷하게)
            for x, y in pts:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    n = self.get(x + dx, y + dy)
                    if (x + dx, y + dy) not in s and n is not None and n[1] not in ("ink", "eye"):
                        self.put(x + dx, y + dy, INK, "ink")
        return s

    def ellipse(self, cx, cy, rx, ry, rgb, tag, **kw):
        return self.shape(lambda d: d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=255), rgb, tag, **kw)

    def rect(self, x0, y0, x1, y1, rgb, tag, **kw):
        x0, x1 = min(x0, x1), max(x0, x1)
        y0, y1 = min(y0, y1), max(y0, y1)
        return self.shape(lambda d: d.rectangle([x0, y0, x1, y1], fill=255), rgb, tag, **kw)

    def poly(self, pts, rgb, tag, **kw):
        return self.shape(lambda d: d.polygon(pts, fill=255), rgb, tag, **kw)

    def line(self, pts, w, rgb, tag, **kw):
        return self.shape(lambda d: d.line(pts, fill=255, width=w, joint="curve"), rgb, tag, **kw)

    def outline(self):
        add = []
        for y in range(N):
            for x in range(N):
                if self.c[y][x] is None:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        n = self.get(x + dx, y + dy)
                        if n is not None and n[1] != "ink":
                            add.append((x, y))
                            break
        for x, y in add:
            self.put(x, y, INK, "ink")


def tail(cv, fur, base, phase, up=False):
    """꼬리: base에서 위로 휘어 올라가는 굵은 곡선. phase(-1~1)로 끝이 살랑인다."""
    bx, by = base
    pts = []
    for i in range(9):
        t = i / 8.0
        x = bx + (6 * t + 3 * math.sin(t * 2.6) + phase * 2 * t * t) * (1 if not up else 1.1)
        y = by - (12 if not up else 9) * t + 4 * t * t * t
        pts.append((x, y))
    cv.line(pts, 4, fur["base"], "fur", dark=fur["dark"], border=up)
    tx, ty = pts[-1]
    cv.ellipse(tx, ty, 2, 2, fur["stripe"], "fur", shade=False)
    return pts


def head_front(cv, fur, g, hx, hy, back=False, mood="normal"):
    # 귀(바깥 털 + 분홍 귓속)
    for s in (-1, 1):
        ex = hx + s * 7
        cv.poly([(ex - 5 * s, hy - 3), (ex + 2 * s, hy - 13), (ex + 4 * s, hy - 2)][::s], fur["base"], "fur", dark=fur["dark"])
        if not back:
            cv.poly([(ex - 2 * s, hy - 4), (ex + 2 * s, hy - 10), (ex + 2 * s, hy - 3)][::s], PINK, "skin", shade=False)
    cv.ellipse(hx, hy + 1, 11, 9, fur["base"], "fur", light=fur["light"], dark=fur["dark"], border=True)
    # 이마 줄무늬
    for dx in (-3, 0, 3):
        cv.rect(hx + dx, hy - 8 + (1 if dx else 0), hx + dx, hy - 5, fur["stripe"], "fur", shade=False)
    if back:
        cv.ellipse(hx, hy + 6, 5, 2, fur["dark"], "fur", shade=False, only_over={"fur"})
        return
    # 주둥이·볼
    cv.ellipse(hx, hy + 5, 5, 3, WHITE, "fur", shade=False)
    for s in (-1, 1):
        cv.rect(hx + s * 7 - (1 if s > 0 else 0), hy + 4, hx + s * 7 + (0 if s > 0 else 1), hy + 4, BLUSH, "fur", shade=False)
    # 눈: 크고 반짝이는 눈망울
    for s in (-1, 1):
        ex = hx + s * 4 - (2 if s > 0 else 1)
        if mood == "blink":
            cv.rect(ex, hy + 2, ex + 2, hy + 2, INK, "eye", shade=False)
            continue
        cv.rect(ex, hy - 1, ex + 2, hy + 3, (40, 30, 52), "eye", shade=False)
        cv.rect(ex, hy + 1, ex + 2, hy + 3, fur["iris"], "eye", shade=False)
        cv.rect(ex + 1, hy + 2, ex + 1, hy + 3, (40, 30, 52), "eye", shade=False)
        cv.put(ex, hy - 1, (242, 242, 242), "eye")
        cv.put(ex + 2, hy + 3, (214, 232, 242), "eye")
        if g == "female":
            cv.put(ex + (3 if s > 0 else -1), hy - 2, INK, "eye")       # 속눈썹
    cv.rect(hx - 1, hy + 4, hx, hy + 4, NOSE, "skin", shade=False)
    cv.put(hx - 2, hy + 6, INK, "ink")
    cv.put(hx + 1, hy + 6, INK, "ink")
    cv.put(hx - 1, hy + 5, INK, "ink")
    cv.put(hx, hy + 5, INK, "ink")


def whiskers(cv, hx, hy, side=False):
    col = (120, 100, 110)
    if side:
        for dy in (4, 6):
            for i in range(4):
                cv.put(hx + 8 + i, hy + dy - (i // 2 if dy == 4 else -(i // 3)), col, "ink")
        return
    for s in (-1, 1):
        for dy in (3, 5):
            for i in range(3):
                cv.put(hx + s * (10 + i), hy + dy + (i // 2) * (1 if dy == 5 else -1) * 0, col, "ink")


def head_side(cv, fur, g, hx, hy, ears_back=False, mood="normal"):
    # 뒤쪽 귀(조금 어둡게) → 머리 → 앞쪽 귀
    if ears_back:
        cv.poly([(hx - 5, hy - 3), (hx - 12, hy - 7), (hx - 3, hy - 7)], fur["dark"], "fur", shade=False)
        cv.poly([(hx - 1, hy - 6), (hx - 9, hy - 10), (hx + 3, hy - 8)], fur["base"], "fur")
        cv.poly([(hx - 1, hy - 7), (hx - 6, hy - 9), (hx + 1, hy - 8)], PINK, "skin", shade=False)
    else:
        cv.poly([(hx - 7, hy - 3), (hx - 6, hy - 13), (hx - 1, hy - 6)], fur["dark"], "fur", shade=False)
    cv.ellipse(hx, hy + 1, 10, 9, fur["base"], "fur", light=fur["light"], dark=fur["dark"], border=True)
    cv.ellipse(hx + 8, hy + 4, 4, 3, WHITE, "fur", shade=False)       # 주둥이가 앞으로 나온다
    if not ears_back:
        cv.poly([(hx - 1, hy - 5), (hx + 2, hy - 14), (hx + 6, hy - 5)], fur["base"], "fur", dark=fur["dark"])
        cv.poly([(hx + 1, hy - 6), (hx + 2, hy - 11), (hx + 4, hy - 6)], PINK, "skin", shade=False)
    for dx in (-5, -2):
        cv.rect(hx + dx, hy - 7, hx + dx, hy - 4, fur["stripe"], "fur", shade=False)
    ex = hx + 4
    if mood == "blink":
        cv.rect(ex, hy + 2, ex + 2, hy + 2, INK, "eye", shade=False)
    else:
        cv.rect(ex, hy - 1, ex + 2, hy + 3, (40, 30, 52), "eye", shade=False)
        cv.rect(ex, hy + 1, ex + 1, hy + 3, fur["iris"], "eye", shade=False)
        cv.put(ex + 1, hy - 1, (242, 242, 242), "eye")
        if g == "female":
            cv.put(ex + 3, hy - 2, INK, "eye")
    cv.rect(hx + 11, hy + 3, hx + 12, hy + 3, NOSE, "skin", shade=False)
    cv.put(hx + 10, hy + 6, INK, "ink")
    cv.put(hx + 11, hy + 5, INK, "ink")
    cv.rect(hx - 6, hy + 4, hx - 5, hy + 4, BLUSH, "fur", shade=False) if False else None
    cv.rect(hx + 3, hy + 5, hx + 4, hy + 5, BLUSH, "fur", shade=False)


def paw(cv, x, y, r=2):
    cv.ellipse(x, y, r, r - 0.5, WHITE, "fur", dark=(206, 200, 196))


def body_front(cv, fur, look, bx, by, legs=(0, 0), arms=(0, 0), back=False):
    """몸통(의상)·팔·다리. bx,by = 몸통 위 가운데. legs = 왼·오른 다리 들기(px), arms = 팔 흔들기(px)"""
    o = OUTFIT[look]
    # 다리 + 흰 솜방망이 발
    for i, s in enumerate((-1, 1)):
        lx = bx + s * 4
        lift = legs[i]
        cv.rect(lx - 2, by + 12, lx + 2, by + 17 - lift, fur["base"], "fur", dark=fur["dark"])
        if look == "plate":
            cv.rect(lx - 2, by + 14, lx + 2, by + 17 - lift, o["belt"], "metal")
        paw(cv, lx, by + 18 - lift, 3)
    # 몸통
    long = look == "arcane"
    if long:
        cv.poly([(bx - 6, by), (bx + 6, by), (bx + 9, by + 17), (bx - 9, by + 17)], o["cloth"], "cloth")
        cv.rect(bx - 9, by + 16, bx + 9, by + 17, GOLD, "prot", shade=False)
        if not back:
            cv.rect(bx, by + 2, bx, by + 15, GOLD, "prot", shade=False)
    else:
        cv.ellipse(bx, by + 7, 7, 7, o["cloth"], "cloth")
        if look == "plate":
            cv.ellipse(bx, by + 6, 5, 5, o["cloth"], "metal")
            if not back:
                cv.rect(bx - 3, by + 3, bx + 3, by + 11, o["accent"], "accent")       # 휘장
                cv.rect(bx - 1, by + 5, bx + 1, by + 7, GOLD, "prot", shade=False)
        if not back:
            cv.ellipse(bx, by + 8, 3, 4, WHITE, "fur", shade=False, only_over={"cloth"}) if look in ("wanderer",) else None
        cv.rect(bx - 7, by + 10, bx + 7, by + 11, o["belt"], "prot" if look != "plate" else "metal", shade=False)
        if not back:
            cv.rect(bx - 1, by + 10, bx + 1, by + 11, GOLD, "prot", shade=False)
    # 팔(흔들림) + 흰 발
    for i, s in enumerate((-1, 1)):
        ax = bx + s * 8
        sw = arms[i]
        sleeve = o["cloth"] if look != "plate" else o["cloth"]
        cv.rect(ax - 1, by + 2 + sw, ax + 1, by + 7 + sw, sleeve, "cloth" if look != "plate" else "metal")
        paw(cv, ax, by + 9 + sw, 2)
    if look == "plate":
        for s in (-1, 1):
            cv.ellipse(bx + s * 7, by + 2, 3, 2, o["cloth"], "metal")       # 어깨 갑옷


def outfit_head(cv, look, hx, hy, view):
    """머리 위 의상(두건·투구·복면·스카프). view = front|back|side"""
    o = OUTFIT[look]
    if look == "wanderer":
        # 목에 두른 스카프
        if view == "side":
            cv.rect(hx - 6, hy + 9, hx + 5, hy + 11, o["accent"], "accent")
            cv.poly([(hx - 6, hy + 10), (hx - 12, hy + 13), (hx - 11, hy + 15), (hx - 5, hy + 12)], o["accent"], "accent")
        else:
            cv.rect(hx - 7, hy + 9, hx + 7, hy + 11, o["accent"], "accent")
            if view == "front":
                cv.rect(hx + 3, hy + 11, hx + 5, hy + 15, o["accent"], "accent")
    elif look == "plate":
        # 귀 구멍이 난 강철 투구(이마까지). 얼굴은 보인다
        if view == "side":
            cv.shape(lambda d: d.chord([hx - 10, hy - 8, hx + 10, hy + 6], 180, 360, fill=255), o["cloth"], "metal")
            cv.rect(hx - 10, hy - 1, hx + 3, hy + 1, o["belt"], "metal", shade=False)
        else:
            cv.shape(lambda d: d.chord([hx - 11, hy - 8, hx + 11, hy + 8], 180, 360, fill=255), o["cloth"], "metal")
            cv.rect(hx - 11, hy - 1, hx + 11, hy, o["belt"], "metal", shade=False)
            if view == "front":
                cv.rect(hx - 1, hy - 7, hx + 1, hy - 1, GOLD, "prot", shade=False)
            else:
                cv.ellipse(hx, hy + 2, 10, 7, o["cloth"], "metal", only_over={"fur"})
        cv.rect(hx - 7 if view != "side" else hx - 6, hy + 9, hx + 7 if view != "side" else hx + 5, hy + 10, o["belt"], "metal", shade=False)
    elif look in ("ranger", "shadow"):
        # 두건: 머리 뒤를 감싼 큰 두건(outfit_behind) + 이마 덮개. 얼굴은 열려 있고 귀는 구멍으로 나온다
        if view == "front":
            cv.shape(lambda d: d.chord([hx - 11, hy - 9, hx + 11, hy + 5], 180, 360, fill=255), o["cloth"], "cloth", only_over={"fur", "ink"})
        elif view == "back":
            cv.ellipse(hx, hy + 1, 12, 10, o["cloth"], "cloth")
            cv.poly([(hx - 9, hy + 6), (hx + 9, hy + 6), (hx + 4, hy + 15), (hx - 4, hy + 15)], o["cloth"], "cloth")
        else:
            cv.shape(lambda d: d.chord([hx - 10, hy - 9, hx + 8, hy + 5], 180, 360, fill=255), o["cloth"], "cloth", only_over={"fur", "ink"})
            cv.ellipse(hx - 5, hy + 2, 5, 7, o["cloth"], "cloth", only_over={"fur", "ink"})
        if look == "shadow" and view != "back":
            # 입을 가리는 복면(눈은 보인다)
            if view == "front":
                cv.ellipse(hx, hy + 7, 6, 2, o["belt"], "prot", only_over={"fur", "skin", "ink"})
            else:
                cv.poly([(hx + 4, hy + 5), (hx + 12, hy + 4), (hx + 11, hy + 8), (hx + 3, hy + 8)], o["belt"], "prot", only_over={"fur", "skin", "ink"})
        cv.rect(hx - 7 if view != "side" else hx - 6, hy + 9, hx + 7 if view != "side" else hx + 5, hy + 11, o["accent"], "accent")
    elif look == "arcane":
        # 높은 옷깃 + 이마의 작은 보석 띠
        if view == "front":
            cv.poly([(hx - 9, hy + 13), (hx - 6, hy + 8), (hx, hy + 11), (hx + 6, hy + 8), (hx + 9, hy + 13)], o["accent"], "accent")
            cv.rect(hx - 7, hy - 6, hx + 7, hy - 6, GOLD, "prot", shade=False)
            cv.rect(hx - 1, hy - 7, hx + 1, hy - 5, (110, 210, 236), "prot", shade=False)
        elif view == "back":
            cv.poly([(hx - 10, hy + 13), (hx - 7, hy + 6), (hx + 7, hy + 6), (hx + 10, hy + 13)], o["accent"], "accent")
            cv.rect(hx - 9, hy - 5, hx + 9, hy - 5, GOLD, "prot", shade=False, only_over={"fur"})
        else:
            cv.poly([(hx - 8, hy + 13), (hx - 7, hy + 6), (hx + 3, hy + 9), (hx + 5, hy + 13)], o["accent"], "accent")
            cv.rect(hx - 8, hy - 6, hx + 6, hy - 6, GOLD, "prot", shade=False, only_over={"fur"})


def outfit_behind(cv, look, hx, hy, view):
    """머리보다 먼저(뒤에) 그리는 두건 바깥 자락."""
    o = OUTFIT[look]
    if look in ("ranger", "shadow"):
        if view == "front":
            cv.ellipse(hx, hy + 2, 13, 11, o["cloth"], "cloth")
        elif view == "side":
            cv.ellipse(hx - 2, hy + 2, 12, 11, o["cloth"], "cloth")


def cape_back(cv, look, bx, by, sway=0, wide=9):
    o = OUTFIT[look]
    if look == "wanderer":
        cv.poly([(bx - 7, by), (bx + 7, by), (bx + wide + sway, by + 16), (bx - wide + sway, by + 16)], o["accent"], "accent")
    elif look in ("ranger", "shadow"):
        cv.poly([(bx - 7, by), (bx + 7, by), (bx + wide + 1 + sway, by + 17), (bx - wide - 1 + sway, by + 17)], o["cloth"], "cloth")
    elif look == "plate":
        cv.poly([(bx - 7, by), (bx + 7, by), (bx + wide + sway, by + 15), (bx - wide + sway, by + 15)], o["accent"], "accent")


def crystals(cv, t):
    for i, (cx, cy) in enumerate(((7, 20), (41, 16), (5, 34), (43, 32))):
        yy = cy + round(math.sin(t * 2 + i * 1.7) * 1.5)
        col = (176, 120, 236) if i % 2 == 0 else (110, 196, 236)
        cv.poly([(cx, yy - 3), (cx + 2, yy), (cx, yy + 3), (cx - 2, yy)], col, "prot", shade=False)
        cv.put(cx, yy - 1, (232, 226, 242), "prot")


def frame(look, g, name):
    cv = Canvas()
    fur = FUR[g]
    hx, hy = 24, 17          # 머리 가운데
    bx, by = 24, 25          # 몸통 위 가운데
    head_dy = {}
    direction, _, var = name.partition("_")
    blink = name in ("down_idle1", "side_idle1")
    if name.startswith("down") or name == "jump_down":
        jump = name == "jump_down"
        walk = var.startswith("walk")
        legs = (3, 0) if var == "walk0" else ((0, 3) if var == "walk1" else ((4, 4) if jump else (0, 0)))
        arms = (-2, 1) if var == "walk0" else ((1, -2) if var == "walk1" else ((-5, -5) if jump else (0, 0)))
        sway = {"idle0": -1, "idle1": 1, "walk0": -1, "walk1": 1}.get(var, 0)
        tail(cv, fur, (bx + 6, by + 12), sway)
        cape_back(cv, look, bx, by + 1, 0)
        if look == "arcane":
            crystals(cv, FRAMES.index(name))
        body_front(cv, fur, look, bx, by, legs, arms)
        outfit_behind(cv, look, hx, hy, "front")
        head_front(cv, fur, g, hx, hy, mood="blink" if blink else "normal")
        whiskers(cv, hx, hy)
        outfit_head(cv, look, hx, hy, "front")
        if look in ("ranger", "shadow", "plate"):     # 두건·투구 위로 귀를 다시 세운다
            ears_front(cv, fur, hx, hy)
        if g == "female":
            bow(cv, hx + 8, hy - 8)
    elif name.startswith("up") or name == "jump_up":
        jump = name == "jump_up"
        legs = (3, 0) if var == "walk0" else ((0, 3) if var == "walk1" else ((4, 4) if jump else (0, 0)))
        arms = (-2, 1) if var == "walk0" else ((1, -2) if var == "walk1" else ((-5, -5) if jump else (0, 0)))
        sway = {"idle0": -1, "idle1": 1, "walk0": -1, "walk1": 1}.get(var, 0)
        if look == "arcane":
            crystals(cv, FRAMES.index(name))
        body_front(cv, fur, look, bx, by, legs, arms, back=True)
        cape_back(cv, look, bx, by + 1, sway, 10)
        head_front(cv, fur, g, hx, hy, back=True)
        outfit_head(cv, look, hx, hy, "back")
        if look in ("ranger", "shadow", "plate"):
            ears_front(cv, fur, hx, hy, back=True)
        tail(cv, fur, (bx, by + 13), sway, up=True)      # 뒷모습: 꼬리가 몸 앞(화면 앞쪽)으로 보인다
        if g == "female":
            bow(cv, hx - 8, hy - 8)
    else:
        # 옆모습(오른쪽을 본다): 대기·걷기·공격·대시·점프
        lean = 0
        legs = [0, 0]
        arm = 0
        tail_ph = 0
        ears_back = False
        hx2, hy2, bx2, by2 = hx + 1, hy, bx - 1, by
        if var in ("idle0", "idle1"):
            tail_ph = -1 if var == "idle0" else 1
        elif var == "walk0":
            legs = [3, -3]
            arm = -2
            tail_ph = -1
        elif var == "walk1":
            legs = [-3, 3]
            arm = 2
            tail_ph = 1
        elif name == "attack0":
            arm = -5
            hx2 -= 1
            tail_ph = 1
        elif name == "attack1":
            arm = 6
            hx2 += 2
            bx2 += 1
            tail_ph = -1
        elif name.startswith("dash"):
            hx2 += 5
            hy2 += 5
            bx2 += 2
            by2 += 4
            legs = [-5, 5] if name == "dash0" else [-4, 4]
            arm = 6
            ears_back = True
        elif name == "jump_side":
            legs = [2, -2]
            arm = -4
            hy2 -= 0
        head_dy[name] = (hx2 - hx, hy2 - hy)
        side(cv, fur, g, look, name, hx2, hy2, bx2, by2, legs, arm, tail_ph, ears_back)
    cv.outline()
    dx, dy = {"dash0": (6, 5), "dash1": (6, 5), "attack1": (2, 0), "attack0": (0, 0)}.get(name, (1, 0) if direction in ("side", "jump") and name == "jump_side" else ((1, 0) if direction == "side" else (0, 0)))
    return cv, (dx, dy)


def ears_front(cv, fur, hx, hy, back=False):
    for s in (-1, 1):
        ex = hx + s * 7
        cv.poly([(ex - 4 * s, hy - 6), (ex + 2 * s, hy - 13), (ex + 4 * s, hy - 5)][::s], fur["base"], "fur", dark=fur["dark"])
        if not back:
            cv.poly([(ex - 1 * s, hy - 6), (ex + 2 * s, hy - 10), (ex + 2 * s, hy - 6)][::s], PINK, "skin", shade=False)


def bow(cv, x, y):
    col = (236, 112, 150)
    cv.poly([(x, y), (x - 3, y - 2), (x - 3, y + 2)], col, "prot", shade=False)
    cv.poly([(x, y), (x + 3, y - 2), (x + 3, y + 2)], col, "prot", shade=False)
    cv.put(x, y, (200, 70, 110), "prot")


def side(cv, fur, g, look, name, hx, hy, bx, by, legs, arm, tail_ph, ears_back):
    o = OUTFIT[look]
    dash = name.startswith("dash")
    # 꼬리(몸 뒤 = 왼쪽)
    if dash:
        cv.line([(bx - 5, by + 10), (bx - 12, by + 8), (bx - 18, by + 5)], 4, fur["base"], "fur", dark=fur["dark"])
        cv.ellipse(bx - 18, by + 5, 2, 2, fur["dark"], "fur", shade=False)
    else:
        pts = [(bx - 4 - 6 * t - tail_ph * 2 * t * t, by + 12 - 13 * t + 3 * t * t * t) for t in [i / 8.0 for i in range(9)]]
        cv.line(pts, 4, fur["base"], "fur", dark=fur["dark"])
        cv.ellipse(pts[-1][0], pts[-1][1], 2, 2, fur["dark"], "fur", shade=False)
    # 망토 자락(뒤로 날린다)
    if look in ("wanderer", "plate", "ranger", "shadow"):
        col = o["accent"] if look in ("wanderer", "plate") else o["cloth"]
        tag = "accent" if look in ("wanderer", "plate") else "cloth"
        flow = 8 if dash else 3
        cv.poly([(bx - 2, by), (bx + 2, by), (bx - 3 - flow, by + 15 - (5 if dash else 0)), (bx - 7 - flow, by + 13 - (6 if dash else 0))], col, tag)
    if look == "arcane":
        crystals(cv, FRAMES.index(name))
    # 다리 2개(뒤 다리는 조금 어둡게)
    for i, off in enumerate(legs):
        lx = bx + off
        col = fur["dark"] if i == 0 else fur["base"]
        if dash:
            cv.line([(bx, by + 12), (lx, by + 16)], 4, col, "fur", shade=False)
            paw(cv, lx, by + 16, 2)
        elif name == "jump_side":
            cv.rect(lx - 2, by + 11, lx + 2, by + 14, col, "fur", shade=False)
            paw(cv, lx + 1, by + 15, 2)
        else:
            cv.rect(lx - 2, by + 12, lx + 2, by + 17 - (1 if abs(off) > 0 and i == 0 else 0), col, "fur", shade=False)
            if look == "plate":
                cv.rect(lx - 2, by + 14, lx + 2, by + 16, o["belt"], "metal", shade=False)
            paw(cv, lx + 1, by + 18, 3)
    # 몸통
    if look == "arcane":
        cv.poly([(bx - 5, by), (bx + 5, by), (bx + 7 + (3 if dash else 0), by + 17 - (4 if dash else 0)), (bx - 8, by + 17 - (2 if dash else 0))], o["cloth"], "cloth")
        cv.rect(bx - 8, by + 16 - (3 if dash else 0), bx + 7, by + 17 - (3 if dash else 0), GOLD, "prot", shade=False)
        cv.rect(bx + 3, by + 2, bx + 3, by + 14 - (3 if dash else 0), GOLD, "prot", shade=False)
    else:
        cv.ellipse(bx, by + 7, 6, 7, o["cloth"], "cloth" if look != "plate" else "metal")
        cv.rect(bx - 6, by + 10, bx + 6, by + 11, o["belt"], "prot" if look != "plate" else "metal", shade=False)
        cv.rect(bx + 3, by + 10, bx + 4, by + 11, GOLD, "prot", shade=False)
        if look == "plate":
            cv.ellipse(bx + 1, by + 2, 4, 3, o["cloth"], "metal")
    # 머리
    outfit_behind(cv, look, hx, hy, "side")
    head_side(cv, fur, g, hx, hy, ears_back=ears_back, mood="blink" if name == "side_idle1" else "normal")
    whiskers(cv, hx, hy, side=True)
    outfit_head(cv, look, hx, hy, "side")
    if look in ("ranger", "shadow", "plate") and not ears_back:
        cv.poly([(hx - 1, hy - 6), (hx + 2, hy - 14), (hx + 6, hy - 6)], fur["base"], "fur", dark=fur["dark"])
        cv.poly([(hx + 1, hy - 7), (hx + 2, hy - 11), (hx + 4, hy - 7)], PINK, "skin", shade=False)
    if g == "female":
        bow(cv, hx - 5, hy - 8)
    # 앞팔(+흰 발): 공격 때는 앞으로 뻗는다
    ax, ay = bx + 1, by + 3
    tx, ty = ax + max(0, arm) + 2, ay + 5 - max(0, arm) // 2 + (min(0, arm) // 2)
    if arm < 0:
        tx, ty = ax - 3, ay + 4
    sleeve = o["cloth"]
    cv.line([(ax, ay), (tx, ty)], 3, sleeve, "cloth" if look != "plate" else "metal", shade=False, border=True)
    paw(cv, tx + (1 if arm >= 0 else -1), ty + 1, 2)


def ears_only(g, name):
    """모자 위에 겹칠 귀만 그린 그림(같은 프레임 자리)."""
    cv = Canvas()
    fur = FUR[g]
    hx, hy = 24, 17
    if name.startswith("down") or name == "jump_down":
        ears_front(cv, fur, hx, hy)
    elif name.startswith("up") or name == "jump_up":
        ears_front(cv, fur, hx, hy, back=True)
    else:
        f = frame("wanderer", g, name)[1]
        dash = name.startswith("dash")
        x, y = hx + f[0], hy + f[1]
        if dash:
            cv.poly([(x - 1, y - 6), (x - 9, y - 10), (x + 3, y - 8)], fur["base"], "fur")
            cv.poly([(x - 1, y - 7), (x - 6, y - 9), (x + 1, y - 8)], PINK, "skin", shade=False)
        else:
            cv.poly([(x - 1, y - 6), (x + 2, y - 14), (x + 6, y - 6)], fur["base"], "fur", dark=fur["dark"])
            cv.poly([(x + 1, y - 7), (x + 2, y - 11), (x + 4, y - 7)], PINK, "skin", shade=False)
    # 귀 아래쪽(모자에 묻히는 밑동)은 잘라 낸다: 머리 꼭대기 위로 나온 부분만
    for yy in range(N):
        for xx in range(N):
            if yy > hy - 6 + (5 if name.startswith("dash") else 0):
                cv.c[yy][xx] = None
    cv.outline()
    return cv


def to_images(cv):
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    mask = Image.new("RGBA", (N, N), (0, 0, 0, 255))
    ip = img.load()
    mp = mask.load()
    for y in range(N):
        for x in range(N):
            cell = cv.c[y][x]
            if cell is None:
                continue
            rgb, tag = cell
            ip[x, y] = rgb + (255,)
            mp[x, y] = (255 if tag == "accent" else 0, 255 if tag in ("cloth", "metal") else 0, 255 if tag == "metal" else 0, 255)
    return img, mask


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    meta = {"frames": FRAMES, "cell": N, "head": {}}
    previews = []
    for g in ("male",):      # 주인공은 고양이 용사 한 명(성별 구분 없음). 예전 "female" 색 정의는 남겨 둠
        ears = Image.new("RGBA", (N * len(FRAMES), N), (0, 0, 0, 0))
        for i, name in enumerate(FRAMES):
            ears.paste(to_images(ears_only(g, name))[0], (i * N, 0))
        ears.save(OUT / ("cat_ears_%s.png" % g))
        for look in LOOKS:
            sheet = Image.new("RGBA", (N * len(FRAMES), N), (0, 0, 0, 0))
            msheet = Image.new("RGBA", (N * len(FRAMES), N), (0, 0, 0, 255))
            for i, name in enumerate(FRAMES):
                cv, head = frame(look, g, name)
                img, mask = to_images(cv)
                sheet.paste(img, (i * N, 0))
                msheet.paste(mask, (i * N, 0))
                meta["head"][name] = list(head)
            sheet.save(OUT / ("cat_%s_%s.png" % (look, g)))
            msheet.save(OUT / ("cat_%s_%s_mask.png" % (look, g)))
            previews.append(sheet)
            print("cat_%s_%s.png" % (look, g))
        previews.append(ears)
    (OUT / "cat_meta.json").write_text(json.dumps(meta, indent=1), encoding="utf-8")
    if len(sys.argv) > 1:
        k = 4
        bg = Image.new("RGBA", (N * len(FRAMES) * k, N * len(previews) * k), (150, 200, 120, 255))
        for j, p in enumerate(previews):
            bg.paste(p.resize((p.width * k, N * k), Image.NEAREST), (0, j * N * k), p.resize((p.width * k, N * k), Image.NEAREST))
        bg.save(Path(sys.argv[1]) / "cat_preview.png")


if __name__ == "__main__":
    main()
