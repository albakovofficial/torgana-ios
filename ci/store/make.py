#!/usr/bin/env python3
"""Кадры для App Store (8 декабря): снимок экрана iPhone в рамке телефона + заголовок — 1320×2868 (6,9″), 1206×2622 (6,3″)
и 2007×2853 (iPhone Duo).

Запуск: python3 ci/store/make.py <папка со снимками> <папка для кадров>. Снимки — с CI: device «iPhone 16 Pro Max»,
shots «/ /l/2 /c/electronics /new#furniture#step1 /l/9 /messages/1 /notices /u/4 /profile/business/stats».
Под нижней панелью снимок размывается здесь, на кадре (в самом приложении размытия нет — решение владельца 8 декабря).
Рендер — Chrome через playwright (NODE_PATH; CHROME — путь к Chrome), шрифт Onest — ONEST_FONTS.
"""
import json, os, pathlib, subprocess, sys

from PIL import Image, ImageDraw, ImageFilter

FONTS = pathlib.Path(os.environ.get('ONEST_FONTS', '../torgana/public/assets/fonts')).resolve()  # Onest из репозитория сайта
W, H = 1320, 2868
# Раскладка кадра: iPhone 6,9″ (1320×2868) и развёрнутый iPhone Duo (2007×2853, шире — телефон по центру, крупнее текст).
LAYOUTS = {
    '': dict(w=W, h=H, top=120, h1=112, p=50, gap=36, ptop=560, pw=1000),
    'Duo-': dict(w=2007, h=2853, top=150, h1=150, p=66, gap=44, ptop=760, pw=930),
}
VARIANTS = 'l-9'  # объявление с цветами и размерами (без прокрутки — видна галерея)

# Кадр: файл снимка (без light-/dark- и номера), тема снимка, фон кадра, заголовок, подзаголовок.
# Заголовок — строки через «|»: переносы заданы вручную, чтобы предлоги и тире не повисали.
SLIDES = [
    ('',                         'light', 'blue',  'Покупайте|и продавайте рядом', 'Объявления вашего города в одной ленте'),
    ('l-2',                      'light', 'light', 'Цена, торг|и доставка — сразу', 'Всё главное о товаре на одном экране'),
    ('c-electronics',            'light', 'blue',  'Найдётся всё —|и все', 'Вещи, авто, жильё, работа и услуги'),
    ('new-furniture-step1',      'light', 'light', 'Объявление|за минуту', 'Название соберётся из характеристик'),
    (VARIANTS,                   'light', 'blue',  'Цвета и размеры|в одном объявлении', 'Покупатель выберет сам'),
    ('messages-1',               'light', 'light', 'Договаривайтесь|в чате', 'Фото, файлы и своя цена — без звонков'),
    ('notices',                  'light', 'blue',  'Узнаете первым', 'Когда подешевеет товар из избранного'),
    ('u-4',                      'light', 'light', 'Свой магазин|на Торгане', 'Обложка, разделы и подписчики'),
    ('profile-business-stats',   'light', 'blue',  'Статистика|для бизнеса', 'Просмотры, избранное и показы'),
    ('',                         'dark',  'night', 'Красиво|днём и ночью', 'Светлая и тёмная тема'),
]

BG = {
    'blue':  ('linear-gradient(160deg, #4A85FF 0%, #2F6BFF 45%, #2457EB 100%)', '#FFFFFF', 'rgba(255,255,255,.86)'),
    'light': ('linear-gradient(180deg, #F3F6FF 0%, #E6EDFF 100%)', '#161A2B', '#3D4256'),
    'night': ('linear-gradient(160deg, #1B2340 0%, #0F121B 70%)', '#FFFFFF', 'rgba(255,255,255,.78)'),
}

# Нижняя панель на снимке iPhone 16 Pro Max (пиксели 1320×2868): верх и радиус углов. Меню — «таблетка» 64 pt,
# «Далее» в подаче — плашка со скруглением 28 pt; обе с отступом 12 pt по бокам и 4 pt над домашней полоской.
DOCKS = {'tab': (2562, 96), 'form': (2556, 84)}
DOCK_X, DOCK_BOTTOM = (37, 1283), 2752   # по внешнему краю обводки, на пиксель внутрь: под панелью ничего не просвечивает
DOCK_OF = {'messages-1': None, 'new-furniture-step1': 'form'}   # остальные кадры — с меню
TINT = {'light': (247, 248, 252), 'dark': (15, 18, 27)}          # дымка как у материала iOS

def soften(shot, key, theme, tmp):
    """Размыть всё под нижней панелью — от её верха до края экрана; сама панель остаётся чёткой."""
    kind = DOCK_OF.get(key, 'tab')
    if not kind:
        return shot
    top, radius = DOCKS[kind]
    im = Image.open(shot).convert('RGB')
    w, h = im.size
    frost = Image.blend(im.filter(ImageFilter.GaussianBlur(36)), Image.new('RGB', im.size, TINT[theme]), 0.35)
    mask = Image.new('L', im.size, 0)
    fade = int((h - top) * 0.3)                      # сверху — мягкий край, без линии
    for y in range(top, h):
        mask.paste(min(255, int(255 * (y - top) / fade)), (0, y, w, y + 1))
    ImageDraw.Draw(mask).rounded_rectangle((DOCK_X[0], top + 1, DOCK_X[1], DOCK_BOTTOM), radius - 1, fill=0)
    im.paste(frost, (0, 0), mask)
    out = tmp / f'soft-{theme}-{key or "home"}.png'
    im.save(out)
    return out

def find(shots, key, theme):
    for f in sorted(shots.glob(f'{theme}-*.png')):
        name = f.stem.split('-', 2)[2] if f.stem.count('-') >= 2 else ''
        if name == key:
            return f
    raise SystemExit(f'нет снимка {theme} «{key}»')

def page(shot, bg, title, sub, L=LAYOUTS['']):
    grad, fg, fg2 = BG[bg]
    face = ''.join(f"@font-face{{font-family:Onest;font-weight:400 800;src:url('file://{FONTS}/{n}.woff2') format('woff2')}}"
                   for n in ('onest-cyrillic', 'onest-latin', 'onest-latin-ext'))
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>{face}
html,body{{margin:0;width:{L['w']}px;height:{L['h']}px;overflow:hidden}}
body{{background:{grad};font-family:Onest,sans-serif;position:relative}}
.t{{position:absolute;left:80px;right:80px;top:{L['top']}px;text-align:center}}
h1{{margin:0;font-size:{L['h1']}px;line-height:1.04;font-weight:800;letter-spacing:-3px;color:{fg}}}
p{{margin:{L['gap']}px 0 0;font-size:{L['p']}px;line-height:1.22;font-weight:500;color:{fg2}}}
.phone{{position:absolute;left:50%;top:{L['ptop']}px;width:{L['pw']}px;transform:translateX(-50%);border-radius:140px;padding:22px;
 background:#0B0D14;box-shadow:0 60px 140px rgba(10,20,60,.35), inset 0 0 0 4px #2A2F3D}}
.phone img{{display:block;width:100%;border-radius:118px}}
</style></head><body><div class="t"><h1>{title.replace('|', '<br>')}</h1><p>{sub}</p></div>
<div class="phone"><img src="file://{shot}"></div></body></html>"""

def main():
    shots, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    js = pathlib.Path(__file__).with_name('render.js')
    soft = [soften(find(shots, key, theme), key, theme, out) for key, theme, *_ in SLIDES]
    for prefix, L in LAYOUTS.items():
        jobs = []
        for i, ((key, theme, bg, title, sub), shot) in enumerate(zip(SLIDES, soft), 1):
            html = out / f'{prefix}{i:02d}.html'
            html.write_text(page(shot, bg, title, sub, L), encoding='utf-8')
            jobs.append([str(html), str(out / f'Torgana-{prefix}{i:02d}.png')])
        subprocess.run(['node', str(js), json.dumps(jobs), str(L['w']), str(L['h'])], check=True, env={**os.environ})
        for h, _ in jobs:
            pathlib.Path(h).unlink()
    for f in out.glob('soft-*.png'):
        f.unlink()
    # Вкладка «iPhone с Dynamic Island (средний дисплей)» — 6,1″/6,3″, 1206×2622: те же кадры, уменьшенные (пропорции совпадают).
    for i in range(1, len(SLIDES) + 1):
        Image.open(out / f'Torgana-{i:02d}.png').resize((1206, 2622), Image.LANCZOS).save(out / f'Torgana-6.3-{i:02d}.png')

if __name__ == '__main__':
    main()
