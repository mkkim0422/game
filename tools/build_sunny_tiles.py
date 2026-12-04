"""밝은 동화풍 던전 타일(96x96)을 코드로 만든다. 모든 색은 0.95(242) 이하라 HDR 글로우(임계 1.05)에 번지지 않는다.
  1막 햇살 초원 유적 : 아이보리 석판 + 틈새 잔디·들꽃 + 나뭇잎 그림자 / 이끼 덮인 아이보리 돌담(위에 잔디)
  2막 황금 사암 협곡 : 테라코타 사암 판석 / 층진 사암 절벽 + 청록 마력 수정
  3막 천공의 황금 성역: 흰 대리석 + 금 문양 / 대리석 벽 + 금테 + 발치의 구름
  나오는 곳: assets/tiles/sunny/act{1,2,3}_{floor,wall,wall_broken}.png, 그리고 town_plaza_sunny.png(마을 지도 색 보정)
  python tools/build_sunny_tiles.py [미리보기 폴더]      (필요: pillow, numpy)
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "tiles" / "sunny"
S = 96
MAXC = 242


def clamp(a):
    return np.clip(a, 0, MAXC).astype(np.uint8)


def noise(seed, scale=8):
    r = np.random.default_rng(seed)
    small = r.random((S // scale + 2, S // scale + 2))
    img = Image.fromarray((small * 255).astype(np.uint8)).resize((S + scale * 2, S + scale * 2), Image.BICUBIC)
    return np.array(img)[scale:scale + S, scale:scale + S] / 255.0


def to_img(rgb):
    a = np.zeros((S, S, 4), np.uint8)
    a[..., :3] = clamp(rgb)
    a[..., 3] = 255
    return Image.fromarray(a, "RGBA")


def flagstones(base, mortar, seed, rows=3, jitter=14):
    """판석 바닥: 어긋나게 깐 돌 + 돌마다 다른 밝기 + 위·왼 밝은 테두리, 아래·오른 그늘"""
    r = np.random.default_rng(seed)
    rgb = np.zeros((S, S, 3)) + mortar
    n = noise(seed + 1, 6)
    h = S // rows
    for row in range(rows):
        y0 = row * h
        x = -(r.integers(0, 30) if row % 2 else 0)
        while x < S:
            w = int(r.integers(30, 46))
            tone = r.uniform(-14, 10)
            x0, x1 = max(0, x + 1), min(S, x + w - 1)
            y1 = min(S, y0 + h - 1)
            if x1 > x0:
                blk = np.array(base, float) + tone
                rgb[y0 + 1:y1, x0:x1] = blk + (n[y0 + 1:y1, x0:x1, None] - 0.5) * jitter
                rgb[y0 + 1, x0:x1] += 16          # 위 테두리 밝게
                rgb[y0 + 1:y1, x0] += 10
                rgb[y1 - 1, x0:x1] -= 22          # 아래 그늘
                rgb[y0 + 1:y1, x1 - 1] -= 14
            x += w
    return rgb


def dots(rgb, seed, colors, count, size=1, rows=None):
    r = np.random.default_rng(seed)
    for _ in range(count):
        x, y = int(r.integers(2, S - 3)), int(r.integers(2, S - 3))
        if rows is not None and not rows(x, y):
            continue
        c = colors[int(r.integers(0, len(colors)))]
        rgb[y:y + size, x:x + size] = c
    return rgb


def flower(rgb, x, y, petal, center=(242, 214, 90)):
    for dx, dy in ((0, -1), (-1, 0), (1, 0), (0, 1)):
        if 0 <= x + dx < S and 0 <= y + dy < S:
            rgb[y + dy, x + dx] = petal
    rgb[y, x] = center


def grass_tuft(rgb, x, y, col, light):
    for i, (dx, h) in enumerate(((-2, 3), (-1, 4), (0, 5), (1, 4), (2, 3))):
        for k in range(h):
            yy, xx = y - k, x + dx
            if 0 <= xx < S and 0 <= yy < S:
                rgb[yy, xx] = light if k == h - 1 else col


def leaf_shadow(rgb, seed, strength=0.13):
    """나뭇잎 그림자: 둥근 얼룩을 몇 개 겹쳐 살짝 어둡게(푸른빛)"""
    m = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(m)
    r = np.random.default_rng(seed)
    for _ in range(4):
        cx, cy = r.integers(0, S), r.integers(0, S)
        for _ in range(6):
            ox, oy = r.integers(-14, 14), r.integers(-10, 10)
            rr = int(r.integers(5, 11))
            d.ellipse([cx + ox - rr, cy + oy - rr, cx + ox + rr, cy + oy + rr], fill=255)
    a = np.array(m)[..., None] / 255.0
    return rgb * (1 - strength * a) + np.array([20, 40, 70]) * strength * a * 0.6


# ---------------------------------------------------------------- 1막
def act1_floor():
    rgb = flagstones((222, 212, 182), (122, 170, 82), 11)
    r = np.random.default_rng(12)
    for _ in range(26):          # 틈새 잔디
        x, y = int(r.integers(2, S - 3)), int(r.integers(5, S - 1))
        if tuple(clamp(rgb[y, x])) != tuple(clamp(np.array([122, 170, 82]))) and r.random() < 0.6:
            continue
        grass_tuft(rgb, x, y, (104, 172, 72), (160, 214, 104))
    petals = [(240, 120, 150), (242, 236, 236), (150, 170, 240), (242, 196, 80), (200, 130, 230)]
    for i in range(9):
        flower(rgb, int(r.integers(3, S - 3)), int(r.integers(3, S - 3)), petals[i % len(petals)])
    rgb = leaf_shadow(rgb, 13)
    return to_img(rgb)


def act1_wall(broken=False):
    """초원 담: 위 2/3는 동글동글한 짙은 덤불(바닥 잔디보다 어둡고 푸르게), 아래 1/3은 아이보리 돌 받침"""
    rgb = np.zeros((S, S, 3)) + (56, 112, 58)
    r = np.random.default_rng(21 if not broken else 22)
    m = Image.new("RGB", (S, S), (56, 112, 58))
    d = ImageDraw.Draw(m)
    for _ in range(46):          # 덤불 덩어리: 아래쪽 그늘 + 위쪽 밝은 잎
        cx, cy = int(r.integers(-6, S + 6)), int(r.integers(-6, 66))
        rr = int(r.integers(9, 16))
        d.ellipse([cx - rr, cy - rr + 3, cx + rr, cy + rr + 3], fill=(44, 92, 50))
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr - 2], fill=(74, 140, 66))
        d.ellipse([cx - rr + 4, cy - rr + 2, cx + rr - 6, cy - 2], fill=(104, 170, 80))
    rgb = np.array(m).astype(np.float64)
    rgb += (noise(23, 4)[..., None] - 0.5) * 14
    base = flagstones((188, 176, 146), (128, 118, 96), 24, rows=4, jitter=12)
    rgb[66:] = base[66:]
    rgb[66] = (40, 80, 44)
    rgb[67] = (150, 140, 112)
    petals = [(240, 120, 150), (242, 236, 236), (242, 196, 80)]
    for i in range(3 if not broken else 10):
        flower(rgb, int(r.integers(3, S - 3)), int(r.integers(4, 60)), petals[i % 3])
    return to_img(rgb)


def act1_alt():
    """잔디밭 칸(바닥 사이사이에 섞는다): 연두·초록 잔디 + 들꽃"""
    n = noise(15, 6)
    n2 = noise(16, 3)
    rgb = np.array([118, 186, 84]) * (0.86 + 0.22 * n[..., None]) + (n2[..., None] - 0.5) * 18
    r = np.random.default_rng(17)
    for _ in range(60):
        grass_tuft(rgb, int(r.integers(2, S - 3)), int(r.integers(6, S - 1)), (96, 162, 66), (168, 220, 110))
    petals = [(240, 120, 150), (242, 236, 236), (150, 170, 240), (242, 196, 80), (200, 130, 230)]
    for i in range(16):
        flower(rgb, int(r.integers(3, S - 3)), int(r.integers(3, S - 3)), petals[i % len(petals)])
    return to_img(leaf_shadow(rgb, 18, 0.1))


# ---------------------------------------------------------------- 2막
def act2_alt():
    """모래 칸: 바람 무늬"""
    yy, xx = np.mgrid[0:S, 0:S]
    n = noise(35, 8)
    ripple = np.sin(yy * 0.45 + np.sin(xx * 0.08) * 2.5 + n * 3.0)
    rgb = np.array([236, 196, 138]) + ripple[..., None] * np.array([10, 9, 8]) + (n[..., None] - 0.5) * 14
    return to_img(rgb)



def act2_floor():
    rgb = flagstones((222, 150, 104), (176, 104, 70), 31, rows=3, jitter=20)
    n = noise(32, 4)
    rgb += (n[..., None] - 0.5) * 16
    dots(rgb, 33, [(240, 190, 140), (196, 120, 82)], 160)
    r = np.random.default_rng(34)
    for _ in range(3):       # 바닥에 박힌 청록 마력 수정 조각
        x, y = int(r.integers(6, S - 6)), int(r.integers(6, S - 6))
        for dx, dy, c in ((0, -2, (150, 236, 226)), (0, -1, (90, 210, 206)), (-1, 0, (60, 176, 180)), (0, 0, (90, 210, 206)), (1, 0, (60, 176, 180)), (0, 1, (44, 140, 150))):
            rgb[y + dy, x + dx] = c
    return to_img(rgb)


def act2_wall(broken=False):
    rgb = np.zeros((S, S, 3))
    n = noise(41, 10)
    bands = [(186, 98, 64), (168, 84, 56), (196, 108, 70), (150, 74, 50), (178, 92, 60), (160, 80, 54)]      # 바닥(테라코타)보다 짙은 붉은 절벽
    y = 0
    i = 0
    while y < S:
        h = 12 + (i * 7) % 9
        rgb[y:y + h] = np.array(bands[i % len(bands)])
        rgb[y] += 18
        rgb[min(S - 1, y + h - 1)] -= 26
        y += h
        i += 1
    rgb += (n[..., None] - 0.5) * 26
    r = np.random.default_rng(42 if not broken else 43)
    for _ in range(0 if not broken else 2):     # 청록 수정 결정(부서진 벽에만)
        x, y0 = int(r.integers(10, S - 10)), int(r.integers(20, S - 14))
        pts = [(x, y0 - 9), (x + 4, y0), (x, y0 + 6), (x - 4, y0)]
        m = Image.new("L", (S, S), 0)
        ImageDraw.Draw(m).polygon(pts, fill=255)
        a = np.array(m) > 0
        rgb[a] = (70, 196, 196)
        rgb[y0 - 7:y0 - 2, x - 1] = (176, 242, 232)
    return to_img(rgb)


# ---------------------------------------------------------------- 3막
def act3_alt():
    """태양 문장 칸: 대리석 위 금빛 원과 빛살"""
    im = act3_floor()
    d = ImageDraw.Draw(im)
    c = S // 2
    for k in range(12):
        import math
        a = k * math.pi / 6
        d.line([(c + math.cos(a) * 12, c + math.sin(a) * 12), (c + math.cos(a) * 24, c + math.sin(a) * 24)], fill=(236, 196, 92, 255), width=2)
    d.ellipse([c - 10, c - 10, c + 10, c + 10], outline=(196, 150, 60, 255), width=2, fill=(242, 222, 150, 255))
    return im



def act3_floor():
    rgb = np.zeros((S, S, 3)) + (232, 230, 238)
    n = noise(51, 16)
    # 대리석 결: 비스듬한 회색 물결
    yy, xx = np.mgrid[0:S, 0:S]
    vein = np.abs(np.sin((xx * 0.09 + yy * 0.05) + n * 6.0))
    rgb -= (vein < 0.08)[..., None] * np.array([40, 36, 26])
    rgb -= (n[..., None] - 0.5) * 14
    # 판 경계 + 금 문양
    gold, gold_d = (236, 196, 92), (196, 150, 60)
    for k in (0, S // 2):
        rgb[k, :] = gold_d
        rgb[:, k] = gold_d
        rgb[min(S - 1, k + 1), :] = (242, 236, 222)
        rgb[:, min(S - 1, k + 1)] = (242, 236, 222)
    c = S // 4
    for cx, cy in ((c, c), (3 * c, c), (c, 3 * c), (3 * c, 3 * c)):
        for d in range(-5, 6):
            w = 5 - abs(d)
            rgb[cy + d, cx - w] = gold
            rgb[cy + d, cx + w] = gold
        rgb[cy, cx] = gold
    return to_img(rgb)


def act3_wall(broken=False):
    rgb = np.zeros((S, S, 3)) + (226, 224, 236)
    n = noise(61, 12)
    rgb -= (n[..., None] - 0.5) * 18
    # 기둥 홈(세로 줄) + 금테 + 아래 구름
    for x in range(8, S, 16):
        rgb[:, x] -= 30
        rgb[:, x + 1] += 8
    rgb[0:4] = (236, 196, 92)
    rgb[4] = (196, 150, 60)
    rgb[S - 30:S - 27] = (236, 196, 92)
    m = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(m)
    r = np.random.default_rng(62 if not broken else 63)
    for _ in range(7):
        cx = int(r.integers(0, S))
        rr = int(r.integers(9, 16))
        d.ellipse([cx - rr, S - 18 - rr // 2, cx + rr, S - 18 + rr], fill=255)
    a = np.array(m)[..., None] / 255.0
    rgb = rgb * (1 - a) + np.array([240, 242, 242]) * a
    if broken:
        for _ in range(6):
            x, y = int(r.integers(4, S - 4)), int(r.integers(10, S - 34))
            rgb[y, x] = (242, 226, 140)
    return to_img(rgb)


def grade(path, strength=3.2, mix=0.88, sat=1.45):
    """어두운 그림을 낮 햇살 톤으로(마을 지도와 같은 계산). 최대 0.95"""
    src = Image.open(path).convert("RGBA")
    a = np.array(src).astype(np.float64)
    rgb = a[..., :3] / 255.0
    lifted = 1.0 - (1.0 - rgb) ** strength
    rgb = rgb * (1 - mix) + lifted * mix
    rgb = rgb * np.array([1.07, 1.04, 0.9]) + np.array([0.03, 0.03, 0.0])
    gray = rgb.mean(axis=2, keepdims=True)
    rgb = gray + (rgb - gray) * sat
    a[..., :3] = np.clip(rgb * 255.0, 0, MAXC)
    return Image.fromarray(a.astype(np.uint8))


def town():
    """어두운 마을 그림을 낮 햇살 톤으로: 그늘을 들어 올리고, 채도를 올리고, 살짝 따뜻하게. 최대 0.95"""
    src = Image.open(ROOT / "assets" / "maps" / "town_plaza_v2.png").convert("RGBA")
    a = np.array(src).astype(np.float64)
    rgb = a[..., :3] / 255.0
    lum = rgb.mean(axis=2, keepdims=True)
    lifted = 1.0 - (1.0 - rgb) ** 4.2                      # 어두운 곳을 크게 들어 올린다
    rgb = rgb * 0.06 + lifted * 0.94 + 0.03
    rgb = rgb * np.array([1.07, 1.04, 0.88]) + np.array([0.03, 0.03, 0.0])   # 햇살(노란빛)
    gray = rgb.mean(axis=2, keepdims=True)
    rgb = gray + (rgb - gray) * 1.55                       # 채도
    _ = lum
    a[..., :3] = np.clip(rgb * 255.0, 0, MAXC)
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def title_art():
    """제목 화면 배경(640x360): 맑은 하늘 · 햇살 · 뭉게구름 · 초록 언덕과 들꽃 · 먼 성역 · 가운데 고양이 용사(3배)"""
    W, H = 640, 360
    import math
    yy = np.arange(H)[:, None] * np.ones((1, W))
    k = np.clip(yy / 230.0, 0, 1)[..., None]
    sky = np.array([110, 180, 238]) * (1 - k) + np.array([214, 236, 242]) * k
    img = Image.fromarray(clamp(sky).astype(np.uint8)).convert("RGBA")
    d = ImageDraw.Draw(img)
    sx, sy = 520, 60          # 해와 빛살(옅은 쐐기를 반투명으로 겹친다)
    rays = Image.new("L", (W, H), 0)
    rd = ImageDraw.Draw(rays)
    for i in range(16):
        a = i * math.pi / 8 + 0.1
        rd.polygon([(sx, sy), (sx + math.cos(a - 0.07) * 700, sy + math.sin(a - 0.07) * 700), (sx + math.cos(a + 0.07) * 700, sy + math.sin(a + 0.07) * 700)], fill=255)
    ra = np.array(rays)[..., None] / 255.0 * 0.16
    img = Image.fromarray(clamp(sky * (1 - ra) + np.array([242, 242, 214]) * ra).astype(np.uint8)).convert("RGBA")
    d = ImageDraw.Draw(img)
    d.ellipse([sx - 26, sy - 26, sx + 26, sy + 26], fill=(242, 232, 150, 255))
    d.ellipse([sx - 20, sy - 20, sx + 20, sy + 20], fill=(242, 242, 200, 255))
    r = np.random.default_rng(7)
    for cx, cy, w in ((90, 70, 70), (250, 40, 50), (400, 110, 60), (600, 150, 45), (170, 150, 40)):
        for j in range(5):
            ox, oy, rr = int(r.integers(-w, w)), int(r.integers(-6, 6)), int(r.integers(12, 22))
            d.ellipse([cx + ox - rr, cy + oy - rr * 0.7, cx + ox + rr, cy + oy + rr * 0.7], fill=(242, 242, 242, 255))
        d.rounded_rectangle([cx - int(w * 0.75), cy - 2, cx + int(w * 0.75), cy + 8], radius=5, fill=(242, 242, 242, 255))
    # 먼 성역(하늘색 실루엣)과 금빛 첨탑
    for x0, h0 in ((60, 70), (110, 110), (150, 80), (470, 90), (510, 130), (560, 85)):
        d.rectangle([x0, 250 - h0, x0 + 26, 250], fill=(176, 204, 226, 255))
        d.polygon([(x0 - 3, 250 - h0), (x0 + 13, 250 - h0 - 22), (x0 + 29, 250 - h0)], fill=(226, 196, 120, 255))
    # 언덕 3겹
    for base, amp, col in ((230, 16, (150, 206, 110)), (262, 12, (118, 186, 84)), (296, 10, (96, 166, 70))):
        pts = [(0, H)] + [(x, base + amp * math.sin(x / 70.0 + base)) for x in range(0, W + 8, 8)] + [(W, H)]
        d.polygon(pts, fill=col + (255,))
    petals = [(240, 120, 150), (242, 236, 236), (150, 170, 240), (242, 196, 80), (200, 130, 230)]
    for i in range(140):
        x, y = int(r.integers(0, W)), int(r.integers(272, H))
        d.rectangle([x, y, x + 1, y + 1], fill=petals[i % 5] + (255,))
    # 가운데 고양이 용사(정면, 3배) — 마법진 대신 햇살 받은 잔디 위
    cat = Image.open(ROOT / "assets" / "sprites" / "cat" / "cat_wanderer_male.png").crop((0, 0, 48, 48)).resize((144, 144), Image.NEAREST)
    d.ellipse([320 - 36, 226 - 7, 320 + 36, 226 + 7], fill=(96, 150, 70, 255))
    img.alpha_composite(cat, (320 - 72, 226 - 138))
    a = np.array(img)
    a[..., :3] = np.minimum(a[..., :3], MAXC)
    a[..., 3] = 255
    return Image.fromarray(a)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    tiles = {
        "act1_floor": act1_floor(), "act1_floor_alt": act1_alt(), "act2_floor_alt": act2_alt(), "act3_floor_alt": act3_alt(), "act1_wall": act1_wall(), "act1_wall_broken": act1_wall(True),
        "act2_floor": act2_floor(), "act2_wall": act2_wall(), "act2_wall_broken": act2_wall(True),
        "act3_floor": act3_floor(), "act3_wall": act3_wall(), "act3_wall_broken": act3_wall(True),
    }
    for k, im in tiles.items():
        im.save(OUT / (k + ".png"))
        print(k, np.array(im)[..., :3].max())
    ti = title_art()
    ti.save(ROOT / "assets" / "ui" / "title_sunny.png")
    if len(sys.argv) > 1:
        ti.save(Path(sys.argv[1]) / "title_sunny.png")
    grade(ROOT / "assets" / "ui" / "alchemy_panel_r0_c0.png", 2.6, 0.8, 1.3).save(ROOT / "assets" / "ui" / "alchemy_panel_sunny.png")
    t = town()
    t.save(ROOT / "assets" / "maps" / "town_plaza_sunny.png")
    print("town", np.array(t)[..., :3].max())
    if len(sys.argv) > 1:
        sheet = Image.new("RGBA", (S * 3 * 3, S * 3 * 2), (0, 0, 0, 255))
        for i, act in enumerate((1, 2, 3)):
            f, w = tiles["act%d_floor" % act], tiles["act%d_wall" % act]
            for gx in range(3):
                sheet.paste(w, (i * S * 3 + gx * S, 0))
                sheet.paste(f, (i * S * 3 + gx * S, S))
                sheet.paste(f, (i * S * 3 + gx * S, 2 * S))
            sheet.paste(tiles["act%d_wall_broken" % act], (i * S * 3 + S, 0))
        sheet.save(Path(sys.argv[1]) / "tiles_preview.png")
        t.resize((1400, 594)).save(Path(sys.argv[1]) / "town_sunny.png")


if __name__ == "__main__":
    main()
