"""Geçici uygulama simgesini branding/app_icon.png'den üretir.
Nihai marka varlığı geldiğinde bu dosyayı değiştirip yeniden çalıştırın:
    python3 tool/generate_icons.py
"""
import json, os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = Image.open(os.path.join(ROOT, 'branding/app_icon.png')).convert('RGB')

android = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
for name, size in android.items():
    src.resize((size, size), Image.LANCZOS).save(os.path.join(ROOT, f'android/app/src/main/res/mipmap-{name}/ic_launcher.png'))

ios_dir = os.path.join(ROOT, 'ios/Runner/Assets.xcassets/AppIcon.appiconset')
contents = json.load(open(os.path.join(ios_dir, 'Contents.json')))
for img in contents['images']:
    fn = img.get('filename')
    if not fn:
        continue
    base = float(img['size'].split('x')[0]); scale = int(img['scale'].replace('x', ''))
    px = int(round(base * scale))
    src.resize((px, px), Image.LANCZOS).save(os.path.join(ios_dir, fn))  # iOS: alfa kanalı yok
print('Simgeler üretildi.')
