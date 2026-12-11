#!/usr/bin/env python3
"""Шапка страницы в App Store (8 декабря): одна картинка 16:9, 5244×2950 PNG — App Store Connect берёт её и для шапки
страницы, и для карточки в поиске, а на iPhone обрезает обе сильно — главное по центру (10 декабря: прежняя шапка
с текстом слева обрезалась на «…ргана»).

Запуск: python3 ci/store/header.py <папка со снимками> <файл.png>. Снимки и окружение — как у make.py.
Слоган — TITLE, одной строкой.
"""
import json, os, pathlib, subprocess, sys

from make import FONTS, find, soften

W, H = 5244, 2950
# Безопасная зона универсальной картинки (замер шаблона Apple): 1402×962 от (1921, 660) — по центру по ширине и выше
# середины. Телефон обрезает и шапку страницы, и карточку в поиске примерно до x 1100–4000, поэтому знак, слово и слоган —
# столбиком по центру (x 2622), а телефоны — только по краям, как украшение: им можно обрезаться.
CX, CY = W // 2, 1200
PY = 1475   # центр телефонов по высоте — середина того, что показывает iPhone на странице (x 1100–4000, y 535–2415)
# Знак на белой плитке (как BrandTile): перекладина и ножка «т» по сетке 73 × 86,5, коралловая улыбка.
MARK = ('<svg viewBox="-7.5 -0.75 88 88" width="170" height="170"><rect x="2.5" width="68" height="19.5" rx="9.75" fill="#2F6BFF"/>'
        '<rect x="27" width="19" height="54" rx="9.5" fill="#2F6BFF"/>'
        '<path d="M6.5 66Q36.5 94 66.5 66" fill="none" stroke="#FF5A4E" stroke-width="13" stroke-linecap="round"/></svg>')
TITLE = 'Найдётся всё — и все'   # слоган Торганы (8 декабря)
# Телефоны по бокам от надписи — целиком в том, что видно на странице на iPhone (11 декабря: владелец хочет их видеть);
# в карточке поиска обрез уже, там они видны частично. Снимок, тема, центр по x, поворот, масштаб.
PHONES = [
    ('', 'dark', 1625, -6, 0.68),
    ('', 'light', 3615, 6, 0.68),
]


def page(shots, tmp):
    face = ''.join(f"@font-face{{font-family:Onest;font-weight:400 800;src:url('file://{FONTS}/{n}.woff2') format('woff2')}}"
                   for n in ('onest-cyrillic', 'onest-latin', 'onest-latin-ext'))
    phones = ''.join(
        f'<div class="phone" style="left:{x}px;transform:translate(-50%,-50%) rotate({rot}deg) scale({k})">'
        f'<img src="file://{soften(find(shots, key, theme), key, theme, tmp)}"></div>'
        for key, theme, x, rot, k in PHONES)
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>{face}
html,body{{margin:0;width:{W}px;height:{H}px;overflow:hidden}}
body{{background:radial-gradient(90% 120% at 50% 40%, #5B92FF 0%, #2F6BFF 45%, #1E4FD8 100%);font-family:Onest,sans-serif;position:relative}}
.glow{{position:absolute;left:{CX}px;top:{CY}px;width:2400px;height:2400px;transform:translate(-50%,-50%);border-radius:50%;
 background:radial-gradient(circle, rgba(255,255,255,.24) 0%, rgba(255,255,255,0) 60%)}}
.t{{position:absolute;left:{CX}px;top:{CY}px;transform:translate(-50%,-50%);display:flex;flex-direction:column;align-items:center;color:#fff;text-align:center}}
.t i{{display:grid;place-items:center;width:280px;height:280px;border-radius:64px;background:#fff;box-shadow:0 40px 90px rgba(8,20,70,.32)}}
.t b{{margin-top:56px;font-size:172px;line-height:1;font-weight:800;letter-spacing:-5px}}
h1{{margin:46px 0 0;font-size:100px;line-height:1.1;font-weight:700;letter-spacing:-2px;white-space:nowrap;color:rgba(255,255,255,.92)}}
.phone{{position:absolute;top:{PY}px;width:900px;border-radius:126px;padding:20px;background:#0B0D14;
 box-shadow:0 80px 180px rgba(8,20,70,.45), inset 0 0 0 4px #2A2F3D}}
.phone img{{display:block;width:100%;border-radius:106px}}
</style></head><body><div class="glow"></div>
{phones}
<div class="t"><i>{MARK}</i><b>Торгана</b><h1>{TITLE}</h1></div></body></html>"""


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
