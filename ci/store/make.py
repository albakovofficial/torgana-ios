#!/usr/bin/env python3
"""Кадры для App Store (8 декабря): снимок экрана iPhone 6,9″ в рамке телефона + заголовок, 1320×2868 (6,9″);
копия 1206×2622 (6,1″/6,3″ — этот набор App Store Connect требует обязательно) — в папке «6.3».

Запуск: python3 ci/store/make.py <папка со снимками> <папка для кадров>. Снимки — с CI: device «iPhone 16 Pro Max»,
shots «/ /c/electronics /?tab=near /l/2 /new#furniture#step2 /profile/reviews /l/9 /messages/1 /u/4» (27.12, 2.2).
Под нижней панелью снимок размывается здесь, на кадре (в самом приложении размытия нет — решение владельца 8 декабря).
Рендер — Chrome через playwright (NODE_PATH; CHROME — путь к Chrome), шрифт Onest — ONEST_FONTS.
"""
import json, os, pathlib, subprocess, sys

from PIL import Image, ImageDraw, ImageFilter

FONTS = pathlib.Path(os.environ.get('ONEST_FONTS', '../torgana/public/assets/fonts')).resolve()  # Onest из репозитория сайта
W, H = 1320, 2868
# 22.12 (владелец: «размеры не те, зафиксируй нужные»): App Store Connect у Торганы просит набор iPhone 6,1″/6,3″ —
# 1206×2622 (или 1179×2556). Кадры рисуются в 6,9″ и сразу сохраняются ещё и в этом размере, в папку «6.3».
# Пропорции у 1320×2868 и 1206×2622 одинаковые, поэтому кадр просто уменьшается — без искажений и обрезки.
# Номер версии на кадрах не пишем (правило владельца 22.12).
SIZES = {'6.9': (1320, 2868), '6.3': (1206, 2622)}
VARIANTS = 'l-9'  # объявление с цветами и размерами (без прокрутки — видна галерея)

# Кадр: файл снимка (без light-/dark- и номера), тема снимка, фон кадра, заголовок, подзаголовок.
# Заголовок — строки через «|»: переносы заданы вручную, чтобы предлоги и тире не повисали.
SLIDES = [
    ('',                         'light', 'blue',  'Покупайте|и продавайте рядом', 'Объявления вашего города в одной ленте'),
    ('c-electronics',            'light', 'light', 'Всё|по полочкам', 'Нажмите раздел — подразделы сразу видны'),
    ('tab-near',                 'light', 'blue',  'Рядом —|в пешей доступности', 'От ближних к дальним, до 100 км'),
    ('l-2',                      'light', 'light', 'Цена, торг|и доставка — сразу', 'Всё главное о товаре на одном экране'),
    ('new-furniture-step2',      'light', 'blue',  'Объявление|за пять шагов', 'Характеристики в одно касание'),
    ('profile-reviews',          'light', 'light', 'Отзывы|о продавцах', 'Оценка после сделки — видно, кому доверять'),
    ('messages-1',               'light', 'blue',  'Договаривайтесь|в чате', 'Фото, файлы и своя цена — без звонков'),
    (VARIANTS,                   'light', 'light', 'Цвета и размеры|в одном объявлении', 'Покупатель выберет сам'),
    ('u-4',                      'light', 'blue',  'Магазины|на Торгане', 'Обложка, товары и подписка на новинки'),
    ('',                         'dark',  'night', 'Красиво|днём и ночью', 'Светлая и тёмная тема'),
]

# 22.12 (2.0): фон кадров — кобальт и светло-серый палитры Б, как в самом приложении.
BG = {
    'blue':  ('linear-gradient(160deg, #3A5CE0 0%, #2A47C9 50%, #223CB0 100%)', '#FFFFFF', 'rgba(255,255,255,.86)'),
    'light': ('linear-gradient(180deg, #F5F6F8 0%, #E7EAEF 100%)', '#15171C', '#4A4F5B'),
    'night': ('linear-gradient(160deg, #2A2C33 0%, #1E1F23 70%)', '#FFFFFF', 'rgba(255,255,255,.78)'),
}

# Нижняя панель на снимке iPhone 16 Pro Max (пиксели 1320×2868): верх и радиус углов. «Далее» в подаче
# — плашка со скруглением 28 pt; обе с отступом 12 pt по бокам и 4 pt над домашней полоской.
# С 24.12 нижнее меню — во всю ширину у края экрана: под ним размывать нечего, осталась только плашка подачи.
DOCKS = {'form': (2556, 84)}
DOCK_X, DOCK_BOTTOM = (37, 1283), 2752   # по внешнему краю обводки, на пиксель внутрь: под панелью ничего не просвечивает
DOCK_OF = {'new-furniture-step2': 'form'}
TINT = {'light': (245, 246, 248), 'dark': (30, 31, 35)}          # дымка как у материала iOS

def soften(shot, key, theme, tmp):
    """Размыть всё под нижней панелью — от её верха до края экрана; сама панель остаётся чёткой."""
    kind = DOCK_OF.get(key)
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

def page(shot, bg, title, sub):
    grad, fg, fg2 = BG[bg]
    face = ''.join(f"@font-face{{font-family:Onest;font-weight:400 800;src:url('file://{FONTS}/{n}.woff2') format('woff2')}}"
                   for n in ('onest-cyrillic', 'onest-latin', 'onest-latin-ext'))
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>{face}
html,body{{margin:0;width:{W}px;height:{H}px;overflow:hidden}}
body{{background:{grad};font-family:Onest,sans-serif;position:relative}}
.t{{position:absolute;left:80px;right:80px;top:120px;text-align:center}}
h1{{margin:0;font-size:112px;line-height:1.04;font-weight:800;letter-spacing:-3px;color:{fg}}}
p{{margin:36px 0 0;font-size:50px;line-height:1.22;font-weight:500;color:{fg2}}}
.phone{{position:absolute;left:50%;top:560px;width:1000px;transform:translateX(-50%);border-radius:140px;padding:22px;
 background:#0B0D14;box-shadow:0 60px 140px rgba(0,0,0,.25), inset 0 0 0 4px #2A2F3D}}
.phone img{{display:block;width:100%;border-radius:118px}}
</style></head><body><div class="t"><h1>{title.replace('|', '<br>')}</h1><p>{sub}</p></div>
<div class="phone"><img src="file://{shot}"></div></body></html>"""

def main():
    shots, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    jobs = []
    for i, (key, theme, bg, title, sub) in enumerate(SLIDES, 1):
        html = out / f'{i:02d}.html'
        html.write_text(page(soften(find(shots, key, theme), key, theme, out), bg, title, sub), encoding='utf-8')
        jobs.append([str(html), str(out / f'Torgana-{i:02d}.png')])
    js = pathlib.Path(__file__).with_name('render.js')
    subprocess.run(['node', str(js), json.dumps(jobs), str(W), str(H)], check=True,
                   env={**os.environ})
    for h, png in jobs:
        pathlib.Path(h).unlink()
        for name, (w, h2) in SIZES.items():
            if (w, h2) == (W, H): continue
            d = out / name; d.mkdir(exist_ok=True)
            Image.open(png).convert('RGB').resize((w, h2), Image.LANCZOS).save(d / pathlib.Path(png).name, optimize=True)
    for f in out.glob('soft-*.png'):
        f.unlink()

if __name__ == '__main__':
    main()
