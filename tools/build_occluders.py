"""마을 배경에서 '세워진 구조물'만 오려 내 플레이어 앞에 그릴 가림막 그림을 만든다.
    python tools/build_occluders.py
배경은 한 장짜리 평면 그림이라, 아치 돌담 뒤로 걸어 들어가는 느낌을 내려면 돌담만 따로 떼어 위에 덧그려야 한다.
아치 구멍은 투명하게 뚫어 그 사이로 캐릭터가 보이게 한다. 좌표는 원본 그림(3168px) 픽셀.
결과 PNG와 data/town_plaza.json의 occluders 항목(rect는 ref 좌표)이 짝을 이룬다.
"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
MAP = ROOT / "assets" / "maps" / "town_plaza_v2.png"
OUT = ROOT / "assets" / "maps" / "occluders"
REF_WIDTH = 2576

OCCLUDERS = {
    "ruin_arches": {
        "box": (2016, 656, 2448, 862),                     # 잘라 낼 영역
        "outline": [(2020, 862), (2020, 748), (2030, 722), (2058, 700), (2078, 680), (2098, 662),
                    (2402, 662), (2422, 688), (2442, 716), (2446, 748), (2446, 862)],   # 돌담 윤곽(이 바깥은 투명)
        "arches": [(2082, 2158), (2200, 2278), (2320, 2396)],   # 아치 구멍의 좌우 x
        "arch_top": 716, "arch_bottom": 812,
    },
}


def main():
    src = Image.open(MAP).convert("RGBA")
    px = src.width / REF_WIDTH
    OUT.mkdir(parents=True, exist_ok=True)
    for name, o in OCCLUDERS.items():
        x0, y0, x1, y1 = o["box"]
        mask = Image.new("L", src.size, 0)
        d = ImageDraw.Draw(mask)
        d.polygon(o["outline"], fill=255)
        for ax0, ax1 in o["arches"]:
            r = (ax1 - ax0) / 2
            d.ellipse([ax0, o["arch_top"], ax1, o["arch_top"] + 2 * r], fill=0)      # 아치 윗부분(반원)
            d.rectangle([ax0, o["arch_top"] + r, ax1, o["arch_bottom"]], fill=0)      # 아래 직사각형
        img = src.crop(o["box"])
        img.putalpha(mask.crop(o["box"]))
        img.save(OUT / f"{name}.png")
        print(f'{name}: {img.size}  rect(ref) = [{x0 / px:.2f}, {y0 / px:.2f}, {x1 / px:.2f}, {y1 / px:.2f}]')


if __name__ == "__main__":
    main()
