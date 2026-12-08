"""Regenerates every icon/splash asset from the mark geometry (Docs/brand.md).

Run from the repository root:  python tool/brand/generate.py   (needs Pillow)
"""
import sys, os, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mark import *
from PIL import Image, ImageDraw

R = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')) + '/'
RES = R + 'android/app/src/main/res/'
SPLASH_LIGHT = '#0B6BE6'   # brand blue (gradient mid-tone)
SPLASH_DARK = '#000000'
BADGE = '#1670E8'

def w(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, 'w', encoding='utf-8', newline='\n').write(text)

def mark_paths(color='#FFFFFF', attr=''):
    paths = [f'''    <path
        android:pathData="{arc_path(r)}"
        android:strokeColor="{color}"
        android:strokeWidth="{f(AW)}"
        android:strokeLineCap="round" />''' for r in ARCS]
    paths.append(f'''    <path
        android:pathData="{check_path()}"
        android:strokeColor="{color}"
        android:strokeWidth="{f(CW)}"
        android:strokeLineCap="round"
        android:strokeLineJoin="round" />''')
    return '\n'.join(paths)

def vector(body, size='108dp'):
    return f'''<?xml version="1.0" encoding="utf-8"?>
<!-- Generated from the BlueMark mark geometry (see Docs/brand.md). -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:aapt="http://schemas.android.com/aapt"
    android:width="{size}"
    android:height="{size}"
    android:viewportWidth="108"
    android:viewportHeight="108">
{body}
</vector>
'''

# ── Android adaptive launcher icon (API 26+) ──
w(RES + 'drawable/ic_launcher_foreground.xml', vector(mark_paths()))
w(RES + 'drawable/ic_launcher_monochrome.xml', vector(mark_paths()))
w(RES + 'drawable/ic_launcher_background.xml', vector('''    <path android:pathData="M0,0h108v108h-108z">
        <aapt:attr name="android:fillColor">
            <gradient
                android:type="linear"
                android:startX="20" android:startY="0"
                android:endX="88" android:endY="108"
                android:startColor="#FF2F8CFF"
                android:endColor="#FF0052C2" />
        </aapt:attr>
    </path>'''))
adaptive = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />
</adaptive-icon>
'''
w(RES + 'mipmap-anydpi-v26/ic_launcher.xml', adaptive)
w(RES + 'mipmap-anydpi-v26/ic_launcher_round.xml', adaptive)

# ── Legacy PNG icons (Android 7.x) ──
for q, px in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
    os.makedirs(RES + f'mipmap-{q}', exist_ok=True)
    icon = render_icon(px)
    inset = Image.new('RGBA', (px, px), (0, 0, 0, 0))
    body = mask(icon.resize((int(px * 0.92),) * 2, Image.LANCZOS))  # 48dp legacy keyline ≈ 44dp
    inset.alpha_composite(body, ((px - body.size[0]) // 2,) * 2)
    inset.save(RES + f'mipmap-{q}/ic_launcher.png', optimize=True)
    rnd = Image.new('RGBA', (px, px), (0, 0, 0, 0))
    rb = mask(icon.resize((int(px * 0.92),) * 2, Image.LANCZOS), 'circle')
    rnd.alpha_composite(rb, ((px - rb.size[0]) // 2,) * 2)
    rnd.save(RES + f'mipmap-{q}/ic_launcher_round.png', optimize=True)

# ── Status-bar notification icon (must be a white silhouette) ──
w(RES + 'drawable/ic_stat_bluemark.xml', vector(mark_paths(), size='24dp'))

# ── Splash ──
w(RES + 'drawable/splash_mark.xml', vector(mark_paths(), size='288dp'))
w(RES + 'values/colors.xml', f'''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="splash_background">{SPLASH_LIGHT}</color>
    <color name="splash_badge">{BADGE}</color>
</resources>
''')
w(RES + 'values-night/colors.xml', f'''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="splash_background">{SPLASH_DARK}</color>
    <color name="splash_badge">{BADGE}</color>
</resources>
''')
# Pre-Android-12 launch window (also used as the Flutter view's window background).
w(RES + 'drawable/launch_background.xml', '''<?xml version="1.0" encoding="utf-8"?>
<!-- Light: brand blue with the white mark (same size as the Android 12+ splash). -->
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/splash_background" />
    <item android:width="288dp" android:height="288dp" android:gravity="center"
        android:drawable="@drawable/splash_mark" />
</layer-list>
''')
w(RES + 'drawable-night/launch_background.xml', '''<?xml version="1.0" encoding="utf-8"?>
<!-- Dark: black with a blue badge behind the mark (matches Android 12+ dark splash). -->
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/splash_background" />
    <item android:width="160dp" android:height="160dp" android:gravity="center">
        <shape android:shape="oval">
            <solid android:color="@color/splash_badge" />
        </shape>
    </item>
    <item android:width="240dp" android:height="240dp" android:gravity="center"
        android:drawable="@drawable/splash_mark" />
</layer-list>
''')
for d in ('drawable-v21',):
    p = RES + d + '/launch_background.xml'
    if os.path.exists(p): os.remove(p)
styles = '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <!-- Shown while the Flutter engine starts. -->
    <style name="LaunchTheme" parent="@android:style/Theme.{base}.NoTitleBar">
        <item name="android:windowBackground">@drawable/launch_background</item>
        <item name="android:statusBarColor">@color/splash_background</item>
        <item name="android:navigationBarColor">@color/splash_background</item>
    </style>
    <!-- Behind the Flutter UI: same colour, so there is never a white flash. -->
    <style name="NormalTheme" parent="@android:style/Theme.{base}.NoTitleBar">
        <!-- Same picture as the splash, so the mark never blinks out between the
             system splash and Flutter's first frame (BrandSplash, identical). -->
        <item name="android:windowBackground">@drawable/launch_background</item>
    </style>
</resources>
'''
w(RES + 'values/styles.xml', styles.replace('{base}', 'Light'))
w(RES + 'values-night/styles.xml', styles.replace('{base}', 'Black'))
v31 = '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <!-- Android 12+ system splash screen. -->
    <style name="LaunchTheme" parent="@android:style/Theme.{base}.NoTitleBar">
        <item name="android:windowSplashScreenBackground">@color/splash_background</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/splash_mark</item>{badge}
        <item name="android:windowBackground">@drawable/launch_background</item>
    </style>
    <style name="NormalTheme" parent="@android:style/Theme.{base}.NoTitleBar">
        <!-- Same picture as the splash, so the mark never blinks out between the
             system splash and Flutter's first frame (BrandSplash, identical). -->
        <item name="android:windowBackground">@drawable/launch_background</item>
    </style>
</resources>
'''
w(RES + 'values-v31/styles.xml', v31.replace('{base}', 'Light').replace('{badge}', ''))
w(RES + 'values-night-v31/styles.xml', v31.replace('{base}', 'Black').replace('{badge}',
    '\n        <item name="android:windowSplashScreenIconBackgroundColor">@color/splash_badge</item>'))

# ── iOS app icons (opaque, full-bleed; iOS applies the mask) ──
AI = R + 'ios/Runner/Assets.xcassets/AppIcon.appiconset/'
spec = json.load(open(AI + 'Contents.json'))
for img in spec['images']:
    pt = float(img['size'].split('x')[0]); sc = int(img['scale'][0])
    px = int(round(pt * sc))
    render_icon(px).convert('RGB').save(AI + img['filename'], optimize=True)

# ── iOS launch image (light: white mark; dark: badge + mark) ──
LI = R + 'ios/Runner/Assets.xcassets/LaunchImage.imageset/'
for f_ in os.listdir(LI):
    if f_.endswith('.png'): os.remove(LI + f_)
images = []
def badge_mark(px):
    ss = 4; big = px * ss
    img = Image.new('RGBA', (big, big), (0, 0, 0, 0)); d = ImageDraw.Draw(img)
    r = big * (160 / 240) / 2; c = big / 2
    d.ellipse((c - r, c - r, c + r, c + r), fill=(0x16, 0x70, 0xE8, 255))
    draw_mark(img)
    return img.resize((px, px), Image.LANCZOS)
for scale in (1, 2, 3):
    render_mark(288 * scale).save(LI + f'LaunchImage@{scale}x.png' if scale > 1 else LI + 'LaunchImage.png', optimize=True)
    # dark appearance: same 288pt canvas, 240pt mark area with 160pt badge, centred
    canvas = Image.new('RGBA', (288 * scale, 288 * scale), (0, 0, 0, 0))
    bm = badge_mark(240 * scale); canvas.alpha_composite(bm, ((288 - 240) * scale // 2,) * 2)
    canvas.save(LI + (f'LaunchImageDark@{scale}x.png' if scale > 1 else 'LaunchImageDark.png'), optimize=True)
    for dark in (False, True):
        e = {'idiom': 'universal', 'scale': f'{scale}x',
             'filename': ('LaunchImageDark' if dark else 'LaunchImage') + (f'@{scale}x' if scale > 1 else '') + '.png'}
        if dark: e['appearances'] = [{'appearance': 'luminosity', 'value': 'dark'}]
        images.append(e)
json.dump({'images': images, 'info': {'version': 1, 'author': 'xcode'}}, open(LI + 'Contents.json', 'w'), indent=2)
CS = R + 'ios/Runner/Assets.xcassets/LaunchBackground.colorset/'
os.makedirs(CS, exist_ok=True)
def comp(hexv):
    h = hexv.lstrip('#'); return {'red': f'0x{h[0:2]}', 'green': f'0x{h[2:4]}', 'blue': f'0x{h[4:6]}', 'alpha': '1.000'}
json.dump({'colors': [
    {'idiom': 'universal', 'color': {'color-space': 'srgb', 'components': comp(SPLASH_LIGHT)}},
    {'idiom': 'universal', 'appearances': [{'appearance': 'luminosity', 'value': 'dark'}],
     'color': {'color-space': 'srgb', 'components': comp(SPLASH_DARK)}},
], 'info': {'version': 1, 'author': 'xcode'}}, open(CS + 'Contents.json', 'w'), indent=2)

# ── Source asset (1024, full-bleed) ──
render_icon(1024).convert('RGB').save(R + 'assets/icon.png', optimize=True)

# numbers for the Flutter painter
print('ARC_C', ARC_C, 'ARCS', ARCS, 'SPAN', SPAN, 'AW', AW, 'CHECK', CHECK, 'CW', CW)
print('arc paths', [arc_path(r) for r in ARCS], check_path())
