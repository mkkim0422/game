"""몬스터·보스 그림을 밝은 필드에 맞게 한 톤 올린다(원본은 그대로 두고 *_bright 폴더에 새로 쓴다).
  - 채도 1.3배, 어두운 곳을 들어 올려 또렷하게(최대 0.95 = 242: HDR 글로우 임계 1.05에 닿지 않는다)
  - 둘레에 진한 자주빛 1px 외곽선을 더해 밝은 바닥 위에서도 윤곽이 산다
  python tools/build_bright_monsters.py      (필요: pillow, numpy)
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
INK = np.array([54, 34, 42])
JOBS = [("monsters", "monsters_bright"), ("bosses", "bosses_bright")]


def tone(a):
    out = a.copy().astype(np.float64)
    rgb = out[..., :3] / 255.0
    op = out[..., 3] > 127
    gray = rgb.mean(axis=2, keepdims=True)
    rgb = gray + (rgb - gray) * 1.3
    rgb = np.clip(rgb, 0, 1) ** 0.55               # 감마로 어두운 곳을 크게 들어 올린다(원본 평균 밝기 ~70/255 → ~130)
    rgb = 0.06 + rgb * 0.94
    out[..., :3] = np.where(op[..., None], np.clip(rgb * 255.0, 0, 242), out[..., :3])
    # 외곽선: 투명한 칸 가운데 불투명 칸과 맞닿은 곳
    p = np.pad(op, 1)
    near = p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]
    edge = near & ~op
    out[edge, :3] = INK
    out[edge, 3] = 255
    return out.astype(np.uint8)


def main():
    for src, dst in JOBS:
        d = ROOT / "assets" / "sprites" / dst
        d.mkdir(parents=True, exist_ok=True)
        for f in sorted((ROOT / "assets" / "sprites" / src).glob("*.png")):
            a = np.array(Image.open(f).convert("RGBA"))
            Image.fromarray(tone(a)).save(d / f.name)
            print(dst, f.name)


if __name__ == "__main__":
    main()
