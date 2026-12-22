"""App Store 6.3" görselleri (1206x2622): başlık + telefon çerçevesi.
Önce ekranlar üretilir, sonra bu dosya çalıştırılır:
    flutter test --tags screenshot --run-skipped --update-goldens --plain-name "mağaza" test/screenshots
    python3 tool/store_screenshots.py
"""
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 1206, 2622
GOLD, CREAM, INK = (242, 178, 51), (246, 231, 201), (44, 4, 20)
BURGUNDY, WINE, GREEN = (68, 8, 32), (122, 22, 54), (47, 106, 79)
SHOTS = [
    ('1_yuvam', ['Evin işleri', 'tek ekranda'], 'Bugün kimde ne var, herkes görsün', WINE, INK, CREAM, GOLD),
    ('2_is_ekle', ['İşe dokun,', 'eklensin'], 'Çöp, bulaşık, market: yazmadan ekle', (250, 200, 92), (222, 150, 28), INK, BURGUNDY),
    ('3_rehberler', ['Nasıl yapılır,', 'herkes bilsin'], 'Evin bilgisini adım adım yaz', (72, 140, 108), (24, 62, 46), CREAM, GOLD),
    ('4_ailem', ['Aileni davet et,', 'yükü paylaş'], 'Davet koduyla katılsınlar', BURGUNDY, INK, CREAM, GOLD),
]


def font(name, size):
    return ImageFont.truetype(os.path.join(ROOT, f'assets/fonts/{name}.ttf'), size)


def rounded(size, radius):
    m = Image.new('L', (size[0] * 2, size[1] * 2), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size[0] * 2 - 1, size[1] * 2 - 1], radius * 2, fill=255)
    return m.resize(size, Image.LANCZOS)


def status_bar(im):
    """Saat, dinamik ada, sinyal ve pil; ekranın kendi zemin rengine göre."""
    d = ImageDraw.Draw(im)
    bright = sum(im.getpixel((20, 90))[:3]) > 380
    ink = (30, 10, 18) if bright else (255, 255, 255)
    d.text((190, 98), '09:41', font=font('Figtree-700', 52), fill=ink, anchor='mm')
    d.rounded_rectangle([W // 2 - 186, 40, W // 2 + 186, 150], 55, fill=(0, 0, 0))
    for i in range(4):
        d.rounded_rectangle([908 + i * 17, 106 - i * 9, 919 + i * 17, 116], 3, fill=ink)
    d.rounded_rectangle([1000, 79, 1074, 116], 11, outline=ink, width=4)
    d.rounded_rectangle([1007, 86, 1067, 109], 6, fill=ink)
    d.rounded_rectangle([1078, 91, 1083, 104], 2, fill=ink)
    d.rounded_rectangle([W // 2 - 210, H - 39, W // 2 + 210, H - 24], 8, fill=ink)


out_dir = os.path.join(ROOT, 'docs/store/screenshots')
for name, title, sub, top, bottom, ink, accent in SHOTS:
    img = Image.new('RGB', (1, H))
    for y in range(H):
        t = y / H
        img.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    img = img.resize((W, H))

    d = ImageDraw.Draw(img)
    for i, line in enumerate(title):
        f = font('InterTight-900', 146)
        assert d.textlength(line, font=f) < W - 120, line
        d.text((W // 2, 190 + i * 150), line, font=f, fill=accent if i else ink, anchor='mm')
    assert d.textlength(sub, font=font('Figtree-600', 52)) < W - 100, sub
    d.text((W // 2, 478), sub, font=font('Figtree-600', 52), fill=ink, anchor='mm')

    screen = Image.open(os.path.join(ROOT, f'test/screenshots/out/store_{name}.png')).convert('RGB')
    assert screen.size == (W, H), screen.size
    status_bar(screen)
    sw = 936
    sh = round(sw * H / W)
    screen = screen.resize((sw, sh), Image.LANCZOS)
    x, y, b = (W - sw) // 2, 610, 20

    shadow = Image.new('L', (W, H), 0)
    ImageDraw.Draw(shadow).rounded_rectangle([x - b, y + 20, x + sw + b, H + 200], 140, fill=150)
    img.paste((20, 0, 8), (0, 0), shadow.filter(ImageFilter.GaussianBlur(45)))
    img.paste((74, 66, 70), (x - b - 4, y - b - 4), rounded((sw + 2 * b + 8, sh + 2 * b + 8), 144))
    img.paste((12, 8, 10), (x - b, y - b), rounded((sw + 2 * b, sh + 2 * b), 140))
    img.paste(screen, (x, y), rounded((sw, sh), 120))
    img.save(os.path.join(out_dir, f'store_{name}.png'), optimize=True)
print('Mağaza görselleri üretildi.')
