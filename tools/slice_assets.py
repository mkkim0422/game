"""raw_images/manifest.json 을 읽어 assets/ 폴더로 정리한다. (numpy + Pillow만 사용)

keep      : 원본 그대로 복사 (배경 유지)
reference : 참고용 원본 복사
slice     : 우하단 워터마크 제거 -> 배경 투명화 -> 여백 병합(Dilation) -> 개별 PNG 분리
crop      : 우하단 워터마크 제거 -> parts에 적은 조각만 골라 투명 배경 PNG로 저장(나머지는 버림)

사용법: python tools/slice_assets.py            (전부 다시 만든다 — sprites/icons/tiles 폴더를 지우고 시작)
        python tools/slice_assets.py --only=tarot   (prefix가 tarot인 항목 하나만 처리, 다른 에셋은 건드리지 않음)
"""
import json
import shutil
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "raw_images"
PREVIEW = ROOT / "assets" / "_preview"

T_LOW = 12         # 배경 영역 안에서 이보다 가까우면 완전 투명
NEAR = 30          # 배경색과 이 거리 안쪽이면서 바깥 테두리와 이어진 픽셀 = 배경
STRONG = 45        # 이보다 먼 색(검은 외곽선 등)은 배경이 넘을 수 없는 벽
SCALE = 4          # 조각 찾기는 1/4 해상도에서 수행
ERODE_SMALL = 3    # 1/4 해상도 침식 크기 — 얇은 오라 다리를 끊어 이웃 스프라이트를 분리
GROW_STEPS = 6     # 침식 후 라벨을 다시 키우는 칸 수 (오라/입자까지 본체에 포함)
HOLE_MEAN = 9      # 외곽선 안에 갇힌 영역이라도 평균 색이 배경과 이만큼 가까우면 배경(활 시위 안쪽 등)
MIN_AREA = 3000    # 원본 기준 불투명 픽셀 수가 이 이상이면 독립 스프라이트
MIN_EXTENT = 190   # 또는 긴 변이 이 이상이면 독립 스프라이트 (가는 화살 등)
#    # 원본 기준 불투명 픽셀 수가 이보다 작으면 '작은 조각'
ATTACH_DIST = 70   # 작은 조각(부유 수정, 불똥)을 큰 조각에 붙이는 최대 거리(px)
PAD = 6


def dilate(mask: np.ndarray, size: int) -> np.ndarray:
    im = Image.fromarray(mask.astype(np.uint8) * 255)
    return np.array(im.filter(ImageFilter.MaxFilter(size))) > 0


def label(mask: np.ndarray):
    """4-연결 라벨링 (BFS)."""
    h, w = mask.shape
    lab = np.zeros((h, w), dtype=np.int32)
    n = 0
    ys, xs = np.nonzero(mask)
    for y, x in zip(ys, xs):
        if lab[y, x]:
            continue
        n += 1
        lab[y, x] = n
        q = deque([(y, x)])
        while q:
            cy, cx = q.popleft()
            for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not lab[ny, nx]:
                    lab[ny, nx] = n
                    q.append((ny, nx))
    return lab, n


def flood_background(near: np.ndarray, strong: np.ndarray) -> np.ndarray:
    """이미지 가장자리에서 시작해 '배경색에 가까운' 픽셀을 따라 번지는 영역만 배경으로 본다.
    스프라이트의 검은 외곽선이 벽이 되므로, 외곽선 안쪽의 어두운 머리·옷은 지워지지 않는다.
    (1/2 해상도에서 반복 팽창으로 계산)"""
    h, w = near.shape
    hh, hw = h // 2, w // 2
    # 외곽선(강한 색)을 3px 두껍게 해서 외곽선의 작은 틈으로 배경이 새어 들어가지 않게 막음
    wall = dilate(strong, 7)
    passable = near & ~wall
    nr = passable[: hh * 2, : hw * 2].reshape(hh, 2, hw, 2).all(axis=(1, 3))
    seed = np.zeros_like(nr)
    seed[0, :] = nr[0, :]; seed[-1, :] = nr[-1, :]; seed[:, 0] = nr[:, 0]; seed[:, -1] = nr[:, -1]
    cur = Image.fromarray(seed.astype(np.uint8) * 255)
    allow = Image.fromarray(nr.astype(np.uint8) * 255)
    from PIL import ImageChops
    prev_sum = -1
    for it in range(4000):
        cur = ImageChops.multiply(cur.filter(ImageFilter.MaxFilter(3)), allow)
        if it % 20 == 0:
            s = int(np.asarray(cur, dtype=np.uint32).sum())
            if s == prev_sum:
                break
            prev_sum = s
    reg = np.asarray(cur) > 0
    full = np.zeros((h, w), dtype=bool)
    full[: hh * 2, : hw * 2] = reg.repeat(2, axis=0).repeat(2, axis=1)
    full &= near
    # 두껍게 만든 벽 때문에 남은 3~4px 배경 테두리를 다시 배경으로 돌려놓음
    halo = dilate(full, 9) & near & ~strong
    return full | halo

def erode(mask: np.ndarray, size: int) -> np.ndarray:
    im = Image.fromarray(mask.astype(np.uint8) * 255)
    return np.array(im.filter(ImageFilter.MinFilter(size))) > 0


def grow_labels(lab: np.ndarray, allow: np.ndarray, steps: int) -> np.ndarray:
    """라벨을 allow 영역 안에서 한 칸씩 번지게 한다 (비어 있는 칸만 채움)."""
    lab = lab.copy()
    for _ in range(steps):
        p = np.pad(lab, 1)
        nb = np.maximum.reduce([p[:-2, 1:-1], p[2:, 1:-1], p[1:-1, :-2], p[1:-1, 2:]])
        fill = (lab == 0) & allow & (nb > 0)
        if not fill.any():
            break
        lab[fill] = nb[fill]
    return lab


def enclosed_holes(dist: np.ndarray, bg_region: np.ndarray) -> np.ndarray:
    """외곽선에 갇혔지만 색이 사실상 배경인 영역(활과 시위 사이 등)을 찾는다.
    어두운 머리카락처럼 질감이 있는 영역은 평균 거리가 커서 남는다."""
    h, w = dist.shape
    hh, hw = h // 2, w // 2
    d2 = dist[: hh * 2, : hw * 2].reshape(hh, 2, hw, 2).mean(axis=(1, 3))
    cand = (d2 < NEAR) & ~bg_region[: hh * 2, : hw * 2].reshape(hh, 2, hw, 2).any(axis=(1, 3))
    lab, n = label(cand)
    if n == 0:
        return np.zeros_like(bg_region)
    cnt = np.bincount(lab.ravel(), minlength=n + 1)
    tot = np.bincount(lab.ravel(), weights=d2.ravel(), minlength=n + 1)
    mean = tot / np.maximum(cnt, 1)
    hole_ids = np.nonzero((mean < HOLE_MEAN) & (cnt > 60))[0]
    hole_ids = hole_ids[hole_ids > 0]
    holes = np.isin(lab, hole_ids)
    full = np.zeros((h, w), dtype=bool)
    full[: hh * 2, : hw * 2] = holes.repeat(2, axis=0).repeat(2, axis=1)
    return full & (dist < NEAR)

def estimate_background(rgb: np.ndarray) -> np.ndarray:
    """화면 전체 배경색(약한 비네팅 포함)을 부드러운 필드로 추정."""
    h, w, _ = rgb.shape
    bs = 64
    gh, gw = h // bs, w // bs
    blocks = rgb[: gh * bs, : gw * bs].reshape(gh, bs, gw, bs, 3).astype(np.float32)
    blocks = blocks.transpose(0, 2, 1, 3, 4).reshape(gh, gw, bs * bs, 3)
    lum = blocks.mean(axis=3)
    thr = np.percentile(lum, 40, axis=2, keepdims=True)
    masked = np.where((lum <= thr)[..., None], blocks, np.nan)
    med = np.nanmedian(masked, axis=2)
    glob = np.nanmedian(med.reshape(-1, 3), axis=0)
    bad = np.linalg.norm(med - glob, axis=2) > 18
    med[bad] = glob
    small = Image.fromarray(np.clip(med, 0, 255).astype(np.uint8)).filter(ImageFilter.BoxBlur(2))
    return np.array(small.resize((w, h), Image.BILINEAR), dtype=np.float32)


def remove_watermark(rgb: np.ndarray, bg: np.ndarray):
    """우하단 Gemini 반짝이 마크: 채도 낮고 배경보다 밝은 픽셀만 배경색으로 덮는다.
    근처 스프라이트의 유채색 픽셀은 건드리지 않는다."""
    out = rgb.copy()
    h, w, _ = rgb.shape
    # 우하단 모서리: 가로·세로 끝 8% 이상(마크 전체가 들어오도록 최소 230x200px)
    y0, x0 = h - max(200, int(h * 0.08)), w - max(230, int(w * 0.08))
    reg = out[y0:, x0:].astype(np.float32)
    mx, mn = reg.max(axis=2), reg.min(axis=2)
    sat = (mx - mn) / np.maximum(mx, 1)
    brighter = reg.mean(axis=2) - bg[y0:, x0:].mean(axis=2)
    mark = (sat < 0.18) & (brighter > 12)
    mark = dilate(mark, 7) & (sat < 0.25)
    reg[mark] = bg[y0:, x0:][mark]
    out[y0:, x0:] = reg.astype(np.uint8)
    return out, int(mark.sum())


def slice_sheet(path: Path, prefix: str, groups: list, join=None, exclude=()):
    rgb = np.array(Image.open(path).convert("RGB"))
    h, w, _ = rgb.shape
    bg = estimate_background(rgb)
    rgb, wm_px = remove_watermark(rgb, bg)

    dist = np.linalg.norm(rgb.astype(np.float32) - bg, axis=2)
    bg_region = flood_background(dist < NEAR, dist > STRONG)
    bg_region |= enclosed_holes(dist, bg_region)
    # 배경 영역 안에서만 거리 기반 부드러운 가장자리, 외곽선 안쪽은 전부 불투명
    alpha = np.where(bg_region, np.clip((dist - T_LOW) / (NEAR - T_LOW), 0, 1) * 0.6, 1.0)
    solid = ~bg_region

    # 1/4 해상도: 본체를 살짝 깎아(침식) 오라로 이어진 이웃끼리 떼어낸 뒤 라벨링,
    # 그다음 깎인 부분과 오라를 가장 가까운 본체 라벨로 다시 키워서 돌려줌
    sh, sw = h // SCALE, w // SCALE
    fg_small = solid[: sh * SCALE, : sw * SCALE].reshape(sh, SCALE, sw, SCALE).mean(axis=(1, 3)) > 0.5
    soft_small = alpha[: sh * SCALE, : sw * SCALE].reshape(sh, SCALE, sw, SCALE).max(axis=(1, 3)) > 0.05
    core = erode(fg_small, ERODE_SMALL)
    lab_s, n = label(core)
    lab_s = grow_labels(lab_s, soft_small, GROW_STEPS)
    # 침식으로 통째로 사라진 가는 물체(화살 등)는 따로 라벨링해서 살림
    thin_small = solid[: sh * SCALE, : sw * SCALE].reshape(sh, SCALE, sw, SCALE).any(axis=(1, 3))
    rest_lab, rest_n = label(dilate(thin_small & (lab_s == 0), 3) & (lab_s == 0))
    lab_s = np.where(rest_lab > 0, rest_lab + n, lab_s)
    n += rest_n
    lab = np.zeros((h, w), dtype=np.int32)
    lab[: sh * SCALE, : sw * SCALE] = lab_s.repeat(SCALE, axis=0).repeat(SCALE, axis=1)

    areas = np.bincount(lab[solid].ravel(), minlength=n + 1)
    boxes = {}
    for i in range(1, n + 1):
        ys, xs = np.nonzero(lab_s == i)
        if len(ys) == 0:
            continue
        boxes[i] = [ys.min() * SCALE, (ys.max() + 1) * SCALE, xs.min() * SCALE, (xs.max() + 1) * SCALE]
    # --- 맞닿은 조각 합치기 (화살촉+화살대처럼 쪼개진 가는 물체 복원) ---
    parent = {i: i for i in boxes}

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    def stats(root):
        mem = [i for i in boxes if find(i) == root]
        area = sum(int(areas[i]) for i in mem)
        y0 = min(boxes[i][0] for i in mem); y1 = max(boxes[i][1] for i in mem)
        x0 = min(boxes[i][2] for i in mem); x1 = max(boxes[i][3] for i in mem)
        return area, max(y1 - y0, x1 - x0)

    def is_big(root):
        area, extent = stats(root)
        return area >= MIN_AREA or extent >= MIN_EXTENT

    pairs = set()
    for a, b in ((lab_s[:, :-1], lab_s[:, 1:]), (lab_s[:-1, :], lab_s[1:, :]),
                 (lab_s[:-1, :-1], lab_s[1:, 1:]), (lab_s[:-1, 1:], lab_s[1:, :-1])):
        m = (a != b) & (a > 0) & (b > 0)
        for p, q in zip(a[m].tolist(), b[m].tolist()):
            pairs.add((min(p, q), max(p, q)))
    pairs = [p for p in pairs if p[0] in boxes and p[1] in boxes]
    # 1단계: 작은 조각끼리 / 2단계: 작은 조각을 맞닿은 큰 조각에 (큰 조각끼리는 절대 합치지 않음)
    # 1단계: 혼자서는 본체가 못 되는 조각끼리는 크기 제한 없이 이어 붙임 (가는 화살대는 수십 조각으로 끊겨 있음)
    body = {i: areas[i] >= MIN_AREA for i in boxes}
    for p, q in sorted(pairs):
        rp, rq = find(p), find(q)
        if rp != rq and not body[rp] and not body[rq]:
            parent[rq] = rp
    # 2단계: 그래도 작은 묶음(불똥, 수정)만 맞닿은 큰 묶음에 흡수
    bigroot = {r: is_big(r) for r in {find(i) for i in boxes}}
    for p, q in sorted(pairs):
        rp, rq = find(p), find(q)
        if rp != rq and bigroot[rp] != bigroot[rq]:
            if bigroot[rq]:
                rp, rq = rq, rp
            parent[rq] = rp
    # 3단계: 본체가 하나도 없는 조각 묶음(예: 불꽃 화살의 꼬리 쪽 절반)은 맞닿은 묶음에 합침
    has_body = {}
    for i in boxes:
        r = find(i)
        has_body[r] = has_body.get(r, False) or body[i]
    for p, q in sorted(pairs):
        rp, rq = find(p), find(q)
        if rp != rq and not (has_body[rp] and has_body[rq]):
            if has_body[rq]:
                rp, rq = rq, rp
            parent[rq] = rp
            has_body[rp] = has_body[rp] or has_body[rq]
    # 수동 지정: manifest의 join 영역 [x0, y0, x1, y1] 안에 중심이 있는 조각은 하나로 합침
    for jx0, jy0, jx1, jy1 in (join or []):
        inside = [find(i) for i in boxes
                  if jx0 <= (boxes[i][2] + boxes[i][3]) / 2 <= jx1 and jy0 <= (boxes[i][0] + boxes[i][1]) / 2 <= jy1]
        for r in inside[1:]:
            if find(r) != find(inside[0]):
                parent[find(r)] = find(inside[0])
    roots = sorted({find(i) for i in boxes})
    for r in roots:
        mem = [i for i in boxes if find(i) == r]
        if len(mem) > 1:
            boxes[r] = [min(boxes[i][0] for i in mem), max(boxes[i][1] for i in mem),
                        min(boxes[i][2] for i in mem), max(boxes[i][3] for i in mem)]
            areas[r] = sum(int(areas[i]) for i in mem)
            for i in mem:
                if i != r:
                    lab_s[lab_s == i] = r
                    del boxes[i]
    lab[: sh * SCALE, : sw * SCALE] = lab_s.repeat(SCALE, axis=0).repeat(SCALE, axis=1)

    def big_now(i):
        y0, y1, x0, x1 = boxes[i]
        return areas[i] >= MIN_AREA or max(y1 - y0, x1 - x0) >= MIN_EXTENT

    big = [i for i in boxes if big_now(i)]
    small = [i for i in boxes if areas[i] > 0 and not big_now(i)]

    group = {i: i for i in big}
    for s in small:
        sy = (boxes[s][0] + boxes[s][1]) / 2
        sx = (boxes[s][2] + boxes[s][3]) / 2
        best, bd = None, 1e9
        for b in big:
            y0, y1, x0, x1 = boxes[b]
            dy = max(y0 - sy, 0, sy - y1)
            dx = max(x0 - sx, 0, sx - x1)
            d = (dx * dx + dy * dy) ** 0.5
            if d < bd:
                best, bd = b, d
        if best is not None and bd <= ATTACH_DIST:
            group[s] = best

    merged = {}
    for comp, g in group.items():
        y0, y1, x0, x1 = boxes[comp]
        if g in merged:
            a = merged[g]
            merged[g] = [min(a[0], y0), max(a[1], y1), min(a[2], x0), max(a[3], x1)]
        else:
            merged[g] = [y0, y1, x0, x1]

    # 반투명 테두리의 배경색 섞임 제거 (색 역계산)
    a3 = alpha[..., None]
    fg = np.where(a3 > 0.01, (rgb.astype(np.float32) - (1 - a3) * bg) / np.maximum(a3, 0.01), 0)
    rgba = np.dstack([np.clip(fg, 0, 255), alpha * 255]).astype(np.uint8)

    # 조각별로 잘라내기 (투명 여백 없이 딱 맞게)
    sprites = []
    for g, (y0, y1, x0, x1) in merged.items():
        members = [comp for comp, gg in group.items() if gg == g]
        y0, x0, y1, x1 = max(0, y0 - PAD), max(0, x0 - PAD), min(h, y1 + PAD), min(w, x1 + PAD)
        keep = np.isin(lab[y0:y1, x0:x1], members)
        crop = rgba[y0:y1, x0:x1].copy()
        crop[..., 3] = np.where(keep, crop[..., 3], 0)
        ys, xs = np.nonzero(crop[..., 3] > 8)
        if not len(ys):
            continue
        crop = crop[ys.min(): ys.max() + 1, xs.min(): xs.max() + 1]
        bx0, by0 = x0 + int(xs.min()), y0 + int(ys.min())
        sprites.append({"crop": crop, "box": [bx0, by0, bx0 + crop.shape[1], by0 + crop.shape[0]]})

    # manifest의 그룹(영역)에 배정
    by_group = {}
    for sp in sprites:
        cx = (sp["box"][0] + sp["box"][2]) / 2
        cy = (sp["box"][1] + sp["box"][3]) / 2
        for gi, grp in enumerate(groups):
            b = grp.get("box")
            if b is None or (b[0] <= cx <= b[2] and b[1] <= cy <= b[3]):
                by_group.setdefault(gi, []).append(sp)
                break

    written, skipped = [], []
    for gi in sorted(by_group):
        grp, sps = groups[gi], by_group[gi]
        sps.sort(key=lambda sp: (sp["box"][1] + sp["box"][3]) / 2)
        med_h = float(np.median([sp["box"][3] - sp["box"][1] for sp in sps]))
        rows, last = [], None
        for sp in sps:
            cy = (sp["box"][1] + sp["box"][3]) / 2
            if last is None or cy - last > 0.35 * med_h:
                rows.append([])
            rows[-1].append(sp)
            last = cy
        size = grp.get("size")
        # 같은 그룹은 같은 배율로 줄여서 캐릭터끼리 체격이 달라지지 않게 함 (상위 10% 큰 것 기준)
        ref = float(np.percentile([max(sp["crop"].shape[:2]) for sp in sps], 90))
        out_dir = ROOT / grp["out_dir"]
        hires_dir = ROOT / "assets" / "_hires" / Path(grp["out_dir"]).relative_to("assets")
        out_dir.mkdir(parents=True, exist_ok=True)
        hires_dir.mkdir(parents=True, exist_ok=True)
        for r, row in enumerate(rows):
            row.sort(key=lambda sp: sp["box"][0])
            for c, sp in enumerate(row):
                stem = "_".join(x for x in (prefix, grp.get("name", ""), f"r{r}", f"c{c}") if x)
                sp["label"] = f"{grp.get('name', '')} r{r}c{c}".strip()
                if stem in exclude:
                    skipped.append(stem)
                    sp["label"] += " (제외)"
                    continue
                im = Image.fromarray(sp["crop"], "RGBA")
                im.save(hires_dir / f"{stem}.png")
                if size:
                    im = normalize(im, size, ref, grp.get("anchor", "center"))
                im.save(out_dir / f"{stem}.png")
                written.append({"file": f"{grp['out_dir']}/{stem}.png", "group": grp.get("name", ""),
                                "row": r, "col": c, "size": list(im.size), "source_box": sp["box"]})

    # 검수용 미리보기: 체크무늬 위에 투명화 결과 + 자른 영역 박스
    PREVIEW.mkdir(parents=True, exist_ok=True)
    checker = (np.indices((h, w)).sum(axis=0) // 16) % 2
    base = np.where(checker == 1, 200, 160).astype(np.uint8)
    prev = Image.fromarray(np.dstack([base, base, base])).convert("RGBA")
    prev.alpha_composite(Image.fromarray(rgba, "RGBA"))
    d = ImageDraw.Draw(prev)
    for sp in sprites:
        x0, y0, x1, y1 = sp["box"]
        d.rectangle([x0, y0, x1, y1], outline=(255, 0, 80, 255), width=3)
        d.text((x0 + 5, y0 + 5), sp.get("label", "?"), fill=(255, 0, 80, 255))
    prev.convert("RGB").resize((w // 2, h // 2)).save(PREVIEW / f"{prefix}_preview.png")

    counts = {}
    for wi in written:
        counts[wi["group"] or "all"] = counts.get(wi["group"] or "all", 0) + 1
    return {"watermark_pixels_removed": wm_px, "counts": counts, "count": len(written), "excluded": skipped, "files": written}


def solid_box(fg: np.ndarray, frac: float = 0.55):
    """네모난 조각(카드 프레임·정사각 일러스트)의 테두리 상자를 찾는다.
    조각 밖으로 삐져나온 연기·불똥은 한 줄을 채우지 못하므로 무시된다."""
    cols = np.nonzero(fg.mean(axis=0) > frac * fg.mean(axis=0).max())[0]
    x0, x1 = int(cols.min()), int(cols.max()) + 1
    rows_frac = fg[:, x0:x1].mean(axis=1)
    rows = np.nonzero(rows_frac > frac * rows_frac.max())[0]
    return x0, int(rows.min()), x1, int(rows.max()) + 1


def edge_flood(passable: np.ndarray) -> np.ndarray:
    """가장자리와 이어진 passable 픽셀(=바깥 배경). 프레임 안쪽의 어두운 창은 벽에 막혀 남는다."""
    h, w = passable.shape
    im = Image.new("L", (w + 2, h + 2), 255)
    im.paste(Image.fromarray(passable.astype(np.uint8) * 255), (1, 1))
    ImageDraw.floodfill(im, (0, 0), 128)
    return np.asarray(im)[1:-1, 1:-1] == 128


def region_box(mask: np.ndarray, frac: float = 0.5):
    """mask가 한 줄의 절반 넘게 채우는 가로·세로 범위 [x0, y0, x1, y1] (프레임 안의 창·명판 위치 재기)."""
    mask = mask.copy()
    m = max(2, mask.shape[1] // 25)      # 바깥 외곽선은 재지 않는다
    mask[:m] = False; mask[-m:] = False; mask[:, :m] = False; mask[:, -m:] = False
    if not mask.any():
        return None

    def longest_run(v: np.ndarray):      # 가장 긴 연속 구간 — 창을 두른 얇은 몰딩 선에서 끊긴다
        best, start = (0, 0), None
        for i, on in enumerate(list(v) + [False]):
            if on and start is None:
                start = i
            elif not on and start is not None:
                if i - start > best[1] - best[0]:
                    best = (start, i)
                start = None
        return best

    cols = mask.mean(axis=0)
    x0, x1 = longest_run(cols > frac * cols.max())
    rows = mask[:, x0:x1].mean(axis=1)
    y0, y1 = longest_run(rows > frac * rows.max())
    return [int(x0), int(y0), int(x1), int(y1)]


def crop_parts(path: Path, parts: list, out_dir: str):
    """parts: [{name, box:[x0,y0,x1,y1](대략적인 탐색 범위), width(저장 가로 px, 없으면 원본), layout(true면 창·명판 위치 기록),
    inset(테두리를 이만큼 안쪽으로 잘라 내고 네모 전체를 불투명하게 — 정사각 일러스트용)}]"""
    rgb = np.array(Image.open(path).convert("RGB"))
    bg = estimate_background(rgb)
    rgb, wm_px = remove_watermark(rgb, bg)
    dist = np.linalg.norm(rgb.astype(np.float32) - bg, axis=2)
    dst = ROOT / out_dir
    dst.mkdir(parents=True, exist_ok=True)
    written = []
    for part in parts:
        bx0, by0, bx1, by1 = part["box"]
        d = dist[by0:by1, bx0:bx1]
        x0, y0, x1, y1 = solid_box(d > NEAR)
        inset = int(part.get("inset", 0))
        x0, y0, x1, y1 = x0 + inset, y0 + inset, x1 - inset, y1 - inset
        d = d[y0:y1, x0:x1]
        px = rgb[by0 + y0:by0 + y1, bx0 + x0:bx0 + x1]
        outside = edge_flood(d < NEAR) if inset == 0 else np.zeros(d.shape, dtype=bool)
        alpha = np.where(outside, 0, 255).astype(np.uint8)
        im = Image.fromarray(np.dstack([px, alpha]), "RGBA")
        src_box = [bx0 + x0, by0 + y0, bx0 + x1, by0 + y1]
        if part.get("width"):
            wpx = int(part["width"])
            im = im.resize((wpx, round(im.height * wpx / im.width)), Image.LANCZOS)
            a = np.asarray(im)[..., 3]
            im.putalpha(Image.fromarray(np.where(a > 127, 255, 0).astype(np.uint8)))      # 가장자리는 반투명 없이 또렷하게
        out = dst / f"{part['name']}.png"
        im.save(out)
        info = {"file": out.relative_to(ROOT).as_posix(), "size": [im.width, im.height], "source_box": src_box}
        if part.get("layout"):
            arr = np.asarray(im).astype(np.int32)
            r, g, b, a = arr[..., 0], arr[..., 1], arr[..., 2], arr[..., 3]
            window = region_box((a > 0) & (r + g + b < 130))                 # 가운데 어두운 창
            plate = region_box((a > 0) & (r > 140) & (r - b > 35))          # 아래 황갈색 명판
            layout = {"size": [im.width, im.height], "window": window, "plate": plate}
            (dst / "tarot_layout.json").write_text(json.dumps(layout, indent=2), encoding="utf-8")
            info["layout"] = layout
        written.append(info)
    return {"watermark_pixels_removed": wm_px, "count": len(written), "files": written}


def normalize(im: Image.Image, size: int, ref: float, anchor: str) -> Image.Image:
    """NEAREST 리샘플링으로 size x size 캔버스에 비율 유지 + 투명 패딩."""
    w, h = im.size
    scale = min(size / ref, size / max(w, h))
    nw, nh = max(1, round(w * scale)), max(1, round(h * scale))
    small = im.resize((nw, nh), Image.NEAREST)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    x = (size - nw) // 2
    y = size - nh if anchor == "bottom" else (size - nh) // 2
    canvas.paste(small, (x, y))
    return canvas


def contact_sheet(files, out_path: Path, cell: int, zoom: int, cols: int = 16):
    """규격화 결과를 한눈에 검수하기 위한 모음 이미지 (NEAREST 확대)."""
    if not files:
        return
    rows = (len(files) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * cell * zoom, rows * cell * zoom), (70, 76, 90, 255))
    for i, f in enumerate(files):
        im = Image.open(ROOT / f).convert("RGBA")
        im = im.resize((im.width * zoom, im.height * zoom), Image.NEAREST)
        sheet.alpha_composite(im, ((i % cols) * cell * zoom + (cell * zoom - im.width) // 2,
                                   (i // cols) * cell * zoom + (cell * zoom - im.height) // 2))
    sheet.convert("RGB").save(out_path)


def main():
    manifest = json.loads((RAW / "manifest.json").read_text(encoding="utf-8"))
    only = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--only=")), None)
    report_path = ROOT / "assets" / "slice_report.json"
    if only:      # 한 항목만: 다른 에셋 폴더는 지우지 않고, 보고서도 그 항목만 고쳐 쓴다
        report = json.loads(report_path.read_text(encoding="utf-8")) if report_path.exists() else {}
        items = [i for i in manifest["images"] if only in (i.get("prefix"), i["file"])]
        if not items:
            sys.exit(f"--only={only}: manifest.json에 그런 prefix나 파일이 없습니다")
    else:
        for d in ("sprites", "icons", "tiles", "_hires", "_preview"):
            shutil.rmtree(ROOT / "assets" / d, ignore_errors=True)
        report, items = {}, manifest["images"]
    all_files = []
    for item in items:
        src = RAW / item["file"]
        act = item["action"]
        if act == "crop":
            res = crop_parts(src, item["parts"], item["out_dir"])
            report[item["file"]] = {"action": act, **res}
            print(f"[crop] {item['prefix']}: {res['count']}개, 워터마크 픽셀 {res['watermark_pixels_removed']}")
            for f in res["files"]:
                print("   ", f["file"], f["size"], "원본 상자", f["source_box"])
            continue
        if act in ("keep", "reference"):
            dst = ROOT / item["out"]
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)
            report[item["file"]] = {"action": act, "out": item["out"]}
            print(f"[{act}] {item['file']} -> {item['out']}")
        elif act == "slice":
            res = slice_sheet(src, item["prefix"], item["groups"], item.get("join"), set(item.get("exclude", [])))
            report[item["file"]] = {"action": act, **res}
            all_files += res["files"]
            print(f"[slice] {item['prefix']}: {res['count']}개 {res['counts']}, 제외 {res['excluded']}, 워터마크 픽셀 {res['watermark_pixels_removed']}")
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2, default=int), encoding="utf-8")
    if only:
        return
    for size in (32, 48, 96):
        fs = [f["file"] for f in all_files if f["size"] == [size, size]]
        contact_sheet(fs, PREVIEW / f"normalized_{size}.png", size, 96 // size * 2 if size < 96 else 1, 16 if size < 96 else 12)
        print(f"{size}x{size}: {len(fs)}개")


if __name__ == "__main__":
    main()