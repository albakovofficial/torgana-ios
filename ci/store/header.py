#!/usr/bin/env python3
"""Шапка страницы в App Store (8 декабря): одна картинка 16:9, 5244×2950 PNG — App Store Connect берёт её и для шапки
страницы (обрезает до 21:9), и для карточки в поиске (до 3:2). Поэтому всё главное — в средней зоне 4425×2247.

Запуск: python3 ci/store/header.py <папка со снимками> <файл.png>. Снимки и окружение — как у make.py.
Слоган — TITLE («|» — перенос строки), под ним — SUB.
"""
import json, os, pathlib, subprocess, sys

from make import FONTS, find, soften

W, H = 5244, 2950
# Знак на белой плитке (как BrandTile): перекладина и ножка «т» по сетке 73 × 86,5, коралловая улыбка.
MARK = ('<svg viewBox="-7.5 -0.75 88 88" width="150" height="150"><rect x="2.5" width="68" height="19.5" rx="9.75" fill="#2F6BFF"/>'
        '<rect x="27" width="19" height="54" rx="9.5" fill="#2F6BFF"/>'
        '<path d="M6.5 66Q36.5 94 66.5 66" fill="none" stroke="#FF5A4E" stroke-width="13" stroke-linecap="round"/></svg>')
CX = 3680   # центр веера телефонов
TITLE = 'Найдётся всё —|и все'   # слоган Торганы (8 декабря, вместо «Сторгуемся!»)
SUB = 'Покупайте и продавайте рядом'
# Телефоны веером: снимок, тема, сдвиг от центра правой половины, поворот, масштаб, слой.
PHONES = [
    ('l-2', 'light', -620, -7, 0.86, 1),
    ('', 'light', 0, 0, 1.0, 3),
    ('', 'dark', 620, 7, 0.86, 2),
]


def page(shots, tmp):
    face = ''.join(f"@font-face{{font-family:Onest;font-weight:400 800;src:url('file://{FONTS}/{n}.woff2') format('woff2')}}"
                   for n in ('onest-cyrillic', 'onest-latin', 'onest-latin-ext'))
    phones = ''.join(
        f'<div class="phone" style="left:{CX + dx}px;transform:translate(-50%,-50%) rotate({rot}deg) scale({k});z-index:{z}">'
        f'<img src="file://{soften(find(shots, key, theme), key, theme, tmp)}"></div>'
        for key, theme, dx, rot, k, z in PHONES)
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>{face}
html,body{{margin:0;width:{W}px;height:{H}px;overflow:hidden}}
body{{background:radial-gradient(120% 140% at 78% 50%, #5B92FF 0%, #2F6BFF 42%, #1E4FD8 100%);font-family:Onest,sans-serif;position:relative}}
.glow{{position:absolute;left:{CX}px;top:50%;width:2600px;height:2600px;transform:translate(-50%,-50%);border-radius:50%;
 background:radial-gradient(circle, rgba(255,255,255,.22) 0%, rgba(255,255,255,0) 62%)}}
.t{{position:absolute;left:560px;top:50%;transform:translateY(-50%);width:2050px;color:#fff}}
.brand{{display:flex;align-items:center;gap:56px}}
.brand i{{display:grid;place-items:center;width:290px;height:290px;border-radius:66px;background:#fff;box-shadow:0 40px 90px rgba(8,20,70,.3)}}
.brand b{{font-size:190px;font-weight:800;letter-spacing:-5px}}
h1{{margin:140px 0 0;font-size:172px;line-height:1.04;font-weight:800;letter-spacing:-5px}}
p{{margin:72px 0 0;font-size:80px;line-height:1.25;font-weight:500;color:rgba(255,255,255,.86)}}
.phone{{position:absolute;top:50%;width:900px;border-radius:126px;padding:20px;background:#0B0D14;
 box-shadow:0 80px 180px rgba(8,20,70,.45), inset 0 0 0 4px #2A2F3D}}
.phone img{{display:block;width:100%;border-radius:106px}}
</style></head><body><div class="glow"></div>
<div class="t"><div class="brand"><i>{MARK}</i><b>Торгана</b></div>
<h1>{TITLE.replace('|', '<br>')}</h1><p>{SUB}</p></div>
{phones}</body></html>"""


def main():
    shots, png = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
    tmp = png.parent
    html = tmp / 'header.html'
    html.write_text(page(shots, tmp), encoding='utf-8')
    js = pathlib.Path(__file__).with_name('render.js')
    subprocess.run(['node', str(js), json.dumps([[str(html), str(png)]]), str(W), str(H)], check=True, env={**os.environ})
    html.unlink()
    for f in tmp.glob('soft-*.png'):
        f.unlink()


if __name__ == '__main__':
    main()
