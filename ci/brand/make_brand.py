"""Растровые файлы знака Торганы («В слове»): иконка приложения (светлая и тёмная), знак для экрана запуска,
аватар поддержки. Геометрия — та же, что у BrandMark в Torgana/Design/Brand.swift (сетка 73 × 86,5):
перекладина 68 × 19,5 (x 2,5…70,5), ножка 19 × 54 по центру, улыбка — кривая (6,5; 66) → (66,5; 66) с опорой
(36,5; 94), толщина 13, круглые концы. Цвета: синий #2F6BFF, коралловый #FF5A4E.
Запуск: python3 ci/brand/make_brand.py (из корня репозитория, нужен Pillow)."""
from PIL import Image, ImageDraw
import os

BLUE, SMILE = (47, 107, 255, 255), (255, 90, 78, 255)
W, H = 73.0, 86.5
ASSETS = "Torgana/Resources/Assets.xcassets"


def draw_mark(img, cx, cy, width, blue=BLUE, smile=SMILE):
    """Знак шириной width с центром рамки (73 × 86,5) в (cx, cy)."""
    s = width / W
    ox, oy = cx - W * s / 2, cy - H * s / 2
    d = ImageDraw.Draw(img)
    X = lambda u: ox + u * s
    Y = lambda v: oy + v * s
    d.rounded_rectangle([X(2.5), Y(0), X(70.5), Y(19.5)], radius=9.75 * s, fill=blue)
    d.rounded_rectangle([X(27), Y(0), X(46), Y(54)], radius=9.5 * s, fill=blue)
    r = 6.5 * s
    p0, c, p2 = (6.5, 66.0), (36.5, 94.0), (66.5, 66.0)
    n = 600
    for i in range(n + 1):
        t = i / n
        u = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * c[0] + t * t * p2[0]
        v = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * c[1] + t * t * p2[1]
        d.ellipse([X(u) - r, Y(v) - r, X(u) + r, Y(v) + r], fill=smile)


def render(size, bg, mark_frac, circle=False, ss=4):
    big = size * ss
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0) if circle or bg is None else bg)
    if circle:
        ImageDraw.Draw(img).ellipse([0, 0, big - 1, big - 1], fill=bg)
    draw_mark(img, big / 2, big / 2 + big * 0.006, big * mark_frac)
    return img.resize((size, size), Image.LANCZOS)


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    print("→", path, img.size)


# Иконка приложения: как на макете — знак занимает 45,6 % ширины плитки. Светлая и тёмная (iOS 18).
save(render(1024, (255, 255, 255, 255), 0.456).convert("RGB"), f"{ASSETS}/AppIcon.appiconset/AppIcon.png")
save(render(1024, (19, 26, 46, 255), 0.456).convert("RGB"), f"{ASSETS}/AppIcon.appiconset/AppIcon-Dark.png")

# Экран запуска: знак 64 pt по центру на цвете LaunchBackground.
for k in (1, 2, 3):
    w = 64 * k
    h = round(w * H / W)
    big = Image.new("RGBA", (w * 4, h * 4), (0, 0, 0, 0))
    draw_mark(big, w * 2, h * 2, w * 4)
    save(big.resize((w, h), Image.LANCZOS), f"{ASSETS}/LaunchMark.imageset/LaunchMark{'' if k == 1 else f'@{k}x'}.png")

# Аватар поддержки и официального магазина: белый круг со знаком.
for k in (1, 2, 3):
    save(render(56 * k, (255, 255, 255, 255), 0.47, circle=True), f"{ASSETS}/SupportAvatar.imageset/SupportAvatar{'' if k == 1 else f'@{k}x'}.png")
