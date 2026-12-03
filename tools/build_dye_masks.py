"""염색 마스크를 만든다: 캐릭터 그림마다 '어디가 머리카락이고 어디가 의상인가'를 칠한 48x48 그림.
  빨강(R) = 머리카락   초록(G) = 의상·망토   파랑(B) = 금속(의상 가운데 판금처럼 채도를 낮춰 물들일 곳)
게임(scripts/Wardrobe.gd)은 이 마스크가 칠해진 픽셀만 염색하므로 피부·검은 외곽선·금장식·허리띠는 색이 변하지 않는다.
외형마다 그림의 색 구성이 전혀 달라서(판금은 회청색, 그림자 복면은 보라, 외곽선은 어디서나 남색) 색조 범위 하나로는
얼룩이 생긴다. 그래서 외형별 규칙을 따로 두고, 떨어진 점은 지우고 구멍은 메운다.
  입력: assets/sprites/hero/hero_*.png, assets/sprites/characters/char_r{0,2}_c{2,4,5,6}.png
  출력: assets/sprites/dye_masks/<같은 파일 이름>.png
  python tools/build_dye_masks.py [미리보기를 저장할 폴더]      (필요: pillow, numpy)
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "sprites" / "dye_masks"
LOOKS = {"plate": 2, "ranger": 4, "shadow": 5, "arcane": 6}      # 외형 -> char 시트의 열


def hsv(a):
    r, g, b = [a[..., i] / 255.0 for i in range(3)]
    mx = a[..., :3].max(axis=2) / 255.0
    mn = a[..., :3].min(axis=2) / 255.0
    d = mx - mn
    h = np.zeros_like(mx)
    m = d > 1e-6
    rr = (mx == r) & m
    gg = (mx == g) & m & ~rr
    bb = m & ~rr & ~gg
    h[rr] = ((g - b)[rr] / d[rr]) % 6
    h[gg] = (b - r)[gg] / d[gg] + 2
    h[bb] = (r - g)[bb] / d[bb] + 4
    return h / 6.0, np.where(mx > 0, d / np.maximum(mx, 1e-6), 0), mx


def neighbors(m):
    """8방향 이웃 가운데 m이 참인 개수."""
    p = np.pad(m.astype(np.int32), 1)
    return sum(p[1 + dy:p.shape[0] - 1 + dy, 1 + dx:p.shape[1] - 1 + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dx or dy)


def tidy(m, allowed):
    """떨어진 점은 지우고(이웃 1개 이하), 마스크에 둘러싸인 구멍은 메운다(이웃 6개 이상, allowed 안에서만)."""
    for _ in range(2):
        m = m | (allowed & (neighbors(m) >= 6))
        m = m & (neighbors(m) >= 2)
    return m


def body(alpha):
    """가장 큰 덩어리만 남긴다(비전 로브 둘레에 떠 있는 수정 같은 것은 뺀다)."""
    lab = np.zeros(alpha.shape, np.int32)
    n = 0
    best = (0, 0)
    for sy, sx in zip(*np.nonzero(alpha)):
        if lab[sy, sx]:
            continue
        n += 1
        stack = [(sy, sx)]
        lab[sy, sx] = n
        size = 0
        while stack:
            y, x = stack.pop()
            size += 1
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    yy, xx = y + dy, x + dx
                    if 0 <= yy < alpha.shape[0] and 0 <= xx < alpha.shape[1] and alpha[yy, xx] and not lab[yy, xx]:
                        lab[yy, xx] = n
                        stack.append((yy, xx))
        best = max(best, (size, n))
    return lab == best[1]


def classify(look, a):
    h, s, v = hsv(a)
    al = a[..., 3] > 128
    ink = v <= 0.13                      # 검은 외곽선·눈
    skin = (h > 0.02) & (h < 0.11) & (v > 0.45) & (s > 0.18) & (s < 0.62)
    free = al & ~ink
    hair = np.zeros_like(al)
    cloth = np.zeros_like(al)
    metal = np.zeros_like(al)
    ys = np.arange(a.shape[0])[:, None] * np.ones((1, a.shape[1]), np.int32)
    if look == "wanderer":
        # 실측: 머리카락은 청록빛 녹색, 의상은 어두운 갈색 옷과 붉은 망토
        ok = free & (s > 0.08)
        hair = ok & (h > 0.43) & (h < 0.59)
        cloth = ok & ((((h < 0.065) | (h > 0.86)) & (v > 0.17) & (v < 0.38) & (s < 0.24)) | ((h > 0.88) & (s > 0.32) & (v > 0.14)))
        cloth &= ~skin
    elif look == "plate":
        # 투구로 머리카락이 안 보인다. 판금(회청색 강철)과 남색 천을 통째로 물들이되 강철은 채도를 낮춘다
        cloth = free & body(al) & (ys < 45)      # 맨 아래 줄은 발밑 그림자
        metal = cloth & (s < 0.42)
    elif look == "ranger":
        # 녹색 두건·망토가 의상, 두건 아래로 보이는 짙은 청록 머리카락이 머리
        green = free & (h > 0.2) & (h < 0.47) & (s > 0.1) & (ys < 45)
        # 앞머리: 얼굴(피부) 바로 위 5줄 안의 어두운 녹색·청록. 눈동자는 피부 아래쪽이라 들어가지 않는다
        for x in range(a.shape[1]):
            col = np.nonzero(skin[:, x] & al[:, x] & (np.arange(a.shape[0]) < 26))[0]
            if col.size:
                y0 = col.min()
                seg = slice(max(0, y0 - 5), y0)
                hair[seg, x] = free[seg, x] & (v[seg, x] < 0.33) & (h[seg, x] > 0.2) & (h[seg, x] < 0.62)
        cloth = green & ~hair
    elif look == "shadow":
        # 보라색 두건과 망토가 의상. 복면이라 머리카락은 없다. 몸통의 검남색 가죽은 그대로 둔다
        cloth = free & (h > 0.7) & (h < 0.9) & (s > 0.28) & (v > 0.16) & (ys < 45)
    elif look == "arcane":
        # 남보라 로브가 의상. 금장식(노랑)과 둘레에 떠 있는 수정은 그대로 둔다
        cloth = free & body(al) & (h > 0.6) & (h < 0.86) & (((s > 0.3) & (v > 0.16)) | ((s > 0.16) & (v > 0.3))) & (ys < 45)
    cloth = tidy(cloth & ~skin, free & ~skin) & ~hair if look != "wanderer" else tidy(cloth, free & ~skin & ~hair)
    hair = tidy(hair, free & ~skin & ~cloth)
    metal &= cloth
    return hair, cloth & ~hair, metal


def tint(a, hair, cloth, metal, hair_rgb, cloth_rgb):
    """Wardrobe.gd의 염색과 같은 계산(미리보기용)."""
    import colorsys
    out = a.copy()
    _, _, v = hsv(a)
    for mask, rgb in ((hair, hair_rgb), (cloth, cloth_rgb)):
        if rgb is None or not mask.any():
            continue
        lo, hi = np.percentile(v[mask], 4), np.percentile(v[mask], 96)
        th, ts, tv = colorsys.rgb_to_hsv(*[c / 255.0 for c in rgb])
        for y, x in zip(*np.nonzero(mask)):
            n = min(1.0, max(0.0, (v[y, x] - lo) / max(0.05, hi - lo)))
            sat = ts * (0.55 if metal[y, x] else 1.0)
            r, g, b = colorsys.hsv_to_rgb(th, sat, (0.42 + 0.58 * n) * (0.2 + 0.8 * tv))
            out[y, x, :3] = (r * 255, g * 255, b * 255)
    return out


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    jobs = [("wanderer", p) for p in sorted((ROOT / "assets" / "sprites" / "hero").glob("hero_*.png"))]
    for look, col in LOOKS.items():
        jobs += [(look, ROOT / "assets" / "sprites" / "characters" / ("char_r%d_c%d.png" % (row, col))) for row in (0, 2)]
    preview = []
    for look, path in jobs:
        a = np.array(Image.open(path).convert("RGBA")).astype(np.float64)
        hair, cloth, metal = classify(look, a)
        m = np.zeros(a.shape, np.uint8)
        m[..., 0] = hair * 255
        m[..., 1] = cloth * 255
        m[..., 2] = metal * 255
        m[..., 3] = 255
        Image.fromarray(m).save(OUT / path.name)
        print("%-9s %-24s hair %4d cloth %4d metal %4d" % (look, path.name, hair.sum(), cloth.sum(), metal.sum()))
        if path.name in ("hero_male_r0_c0.png", "hero_female_r0_c0.png", "hero_male_r1_c0.png", "hero_male_r0_c4.png") or look != "wanderer":
            preview.append((a, hair, cloth, metal))
    if len(sys.argv) > 1:
        dyes = [(None, None), ((111, 180, 232), (181, 104, 58)), ((230, 70, 90), (95, 154, 74)), ((245, 240, 230), (40, 40, 48)), ((250, 200, 60), (120, 60, 200))]
        k = 4
        sheet = Image.new("RGBA", (len(preview) * 50 * k, (len(dyes) + 1) * 50 * k), (58, 58, 68, 255))
        for i, (a, hair, cloth, metal) in enumerate(preview):
            m = np.zeros(a.shape, np.uint8)
            m[..., 0] = hair * 255
            m[..., 1] = cloth * 255
            m[..., 2] = metal * 255
            m[..., 3] = (a[..., 3] > 128) * 255
            cells = [tint(a, hair, cloth, metal, d[0], d[1]).astype(np.uint8) for d in dyes] + [m]
            for j, c in enumerate(cells):
                im = Image.fromarray(c).resize((48 * k, 48 * k), Image.NEAREST)
                sheet.paste(im, (i * 50 * k, j * 50 * k), im)
        sheet.save(Path(sys.argv[1]) / "dye_preview.png")


if __name__ == "__main__":
    main()
