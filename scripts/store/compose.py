import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from captions import C, ORDER

S = os.environ.get("HARU_STORE_WORK", "/tmp/haru-store")
FONTS = os.path.expanduser("~/Developer/health-app-release/Haru/Resources/Fonts")
PINGFANG = "/System/Library/AssetsV2/com_apple_MobileAsset_Font8/86ba2c91f017a3749571a82f2c6d890ac7ffb2fb.asset/AssetData/PingFang.ttc"

def font(lang, size):
    if lang == "ko": return ImageFont.truetype("/System/Library/Fonts/AppleSDGothicNeo.ttc", size, index=4)
    if lang == "ja": return ImageFont.truetype("/System/Library/Fonts/ヒラギノ角ゴシック W6.ttc", size, index=0)
    if lang == "zh-Hant": return ImageFont.truetype(PINGFANG, size, index=6)
    return ImageFont.truetype(f"{FONTS}/InterDisplay-Medium.ttf", size)

# Hues per screen: the bloom behind the headline echoes the hero.
HUE = {"water": (40, 90, 190), "sleep": (90, 80, 190), "walk": (30, 140, 100), "run": (30, 120, 150),
       "workout": (170, 40, 60), "routine": (90, 100, 140), "walk-insights": (30, 140, 100), "calendar": (70, 90, 160)}
BG = (8, 13, 23)

def compose(lang, screen, size, out, raw="raw"):
    W, H = size
    shot = Image.open(f"{S}/{raw}/{lang}/{screen}.png").convert("RGB")
    canvas = Image.new("RGB", (W, H), BG)
    # soft bloom near the top
    glow = Image.new("RGB", (W, H), BG)
    g = ImageDraw.Draw(glow)
    r, gg, b = HUE[screen]
    g.ellipse((-W * 0.3, -H * 0.18, W * 1.3, H * 0.36), fill=(int(BG[0] + (r - BG[0]) * 0.35), int(BG[1] + (gg - BG[1]) * 0.35), int(BG[2] + (b - BG[2]) * 0.35)))
    glow = glow.filter(ImageFilter.GaussianBlur(W * 0.16))
    canvas.paste(glow)

    # headline
    k = W / 1320
    lines = C[lang][ORDER.index(screen)].split("\n")
    fs = int(104 * k)
    f = font(lang, fs)
    # shrink until every line fits the margins
    while max(f.getlength(l) for l in lines) > W - 2 * 96 * k:
        fs -= 4; f = font(lang, fs)
    d = ImageDraw.Draw(canvas)
    y = int(190 * k)
    lh = int(fs * 1.22)
    for l in lines:
        w = f.getlength(l)
        d.text(((W - w) / 2, y), l, font=f, fill=(240, 243, 250))
        y += lh

    # the screen, scaled, with rounded corners and a hairline edge
    top = int(560 * k)
    sw = int(W * 0.84)
    sh = int(shot.height * sw / shot.width)
    # A squarer screen (iPhone Duo outside) shrinks so it runs off the bottom no more than a phone's does.
    if sh > H - top + 0.035 * H:
        sh = int(H - top + 0.035 * H); sw = int(shot.width * sh / shot.height)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    rad = int(96 * k)
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw - 1, sh - 1), radius=rad, fill=255)
    x = (W - sw) // 2
    # shadow
    sh_img = Image.new("L", (W, H), 0)
    ImageDraw.Draw(sh_img).rounded_rectangle((x, top + 30 * k, x + sw, top + sh), radius=rad, fill=150)
    sh_img = sh_img.filter(ImageFilter.GaussianBlur(50 * k))
    canvas.paste(Image.new("RGB", (W, H), (0, 0, 0)), (0, 0), sh_img)
    canvas.paste(shot, (x, top), mask)
    ImageDraw.Draw(canvas).rounded_rectangle((x, top, x + sw - 1, top + sh - 1), radius=rad, outline=(48, 58, 78), width=max(2, int(3 * k)))
    canvas.save(out, optimize=True)

if __name__ == "__main__":
    out_root = sys.argv[1]
    langs = sys.argv[2:] or list(C)
    for lang in langs:
        # iPhone Duo uses its closed (outer) screen, shot into rawduo/ with `simctl io --display=1`.
        for name, size, raw in [("6.9", (1320, 2868), "raw"), ("6.5", (1284, 2778), "raw"), ("duo", (1398, 2034), "rawduo")]:
            if not os.path.isdir(f"{S}/{raw}/{lang}"): continue
            os.makedirs(f"{out_root}/{lang}/{name}", exist_ok=True)
            for i, sc in enumerate(ORDER):
                compose(lang, sc, size, f"{out_root}/{lang}/{name}/{i + 1:02d}-{sc}.png", raw)
        print(lang, "done")
