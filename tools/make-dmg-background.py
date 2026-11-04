# Draws the background of the macOS disk image (package-macos.sh): the ochenta logo, an arrow from
# where the app's icon goes to where the Applications link goes, and a line telling to drag one onto
# the other. Writes it at 1x and 2x (Retina); package-macos.sh joins both in one TIFF.
#   python3 tools/make-dmg-background.py [src/dmg-background.png]   (and src/dmg-background@2x.png)
# The layout (660x400 points, icons at x 165 and 495, y 190) must match package-macos.sh.
import os, sys
from PIL import Image, ImageDraw, ImageFont

W, H = 660, 400
APP_X, APPS_X, ICON_Y = 165, 495, 190
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', 'src', 'dmg-background.png')

def font(size, bold=False):
    names = (['DejaVuSans-Bold.ttf', 'Arial Bold.ttf', 'arialbd.ttf'] if bold else
             ['DejaVuSans.ttf', 'Arial.ttf', 'arial.ttf'])
    dirs = ['/usr/share/fonts/truetype/dejavu', '/Library/Fonts', '/System/Library/Fonts/Supplemental',
            '/mnt/c/Windows/Fonts', 'C:/Windows/Fonts']
    for d in dirs:
        for n in names:
            p = os.path.join(d, n)
            if os.path.exists(p):
                return ImageFont.truetype(p, size)
    return ImageFont.load_default()

def draw(scale):
    S = 4 * scale                       # drawn 4 times bigger, then reduced (smooth edges)
    img = Image.new('RGB', (W * S, H * S))
    d = ImageDraw.Draw(img)
    # A soft vertical gradient, light (Finder writes the icons' names in black)
    top, bottom = (250, 250, 252), (222, 226, 234)
    for y in range(H * S):
        t = y / (H * S - 1)
        d.line([(0, y), (W * S, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    # The logo, at the top
    logo = Image.open(os.path.join(HERE, 'logo.png')).convert('RGBA')
    lw = 220 * S
    logo = logo.resize((lw, round(logo.height * lw / logo.width)), Image.LANCZOS)
    img.paste(logo, ((W * S - lw) // 2, 34 * S), logo)
    # The arrow, between the two icons (128 points wide)
    c = (110, 118, 134)
    x1, x2, y = (APP_X + 92) * S, (APPS_X - 92) * S, ICON_Y * S
    shaft, head = 7 * S, 26 * S
    d.rounded_rectangle([x1, y - shaft, x2 - head + 4 * S, y + shaft], radius=shaft, fill=c)
    d.polygon([(x2 - head - 8 * S, y - 22 * S), (x2, y), (x2 - head - 8 * S, y + 22 * S)], fill=c)
    # What to do
    f = font(15 * S, bold=True)
    text = 'Drag ochenta to Applications to install it'
    tw = d.textlength(text, font=f)
    d.text(((W * S - tw) / 2, 318 * S), text, font=f, fill=(70, 76, 90))
    f = font(12 * S)
    text = 'Your settings and ROMs go in ~/Library/Application Support/ochenta'
    tw = d.textlength(text, font=f)
    d.text(((W * S - tw) / 2, 346 * S), text, font=f, fill=(120, 126, 140))
    return img.resize((W * scale, H * scale), Image.LANCZOS)

draw(1).save(OUT, optimize=True)
root, ext = os.path.splitext(OUT)
draw(2).save(root + '@2x' + ext, optimize=True)
print('Wrote', OUT, 'and', root + '@2x' + ext)
