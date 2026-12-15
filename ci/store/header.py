#!/usr/bin/env python3
"""Шапка страницы в App Store: одна картинка 16:9, 5244×2950 PNG — App Store Connect берёт её и для шапки страницы,
и для карточки в поиске; iPhone обрезает обе. 15 декабря (вариант 2 владельца): знак, «Торгана», слоган и два телефона
(тёмная лента, светлое объявление) собраны в середине — телефоны видны целиком и в шапке (x 1100–4000, y 535–2415),
и в карточке поиска (примерно x 1700–3544, y 857–2094, замер по записи экрана). Без свечений и цветных теней.

Запуск: python3 ci/store/header.py <папка со снимками> <файл.png>. Снимки и окружение — как у make.py
(нужны снимки «/» тёмный и «/l/9» светлый с iPhone Pro Max).
"""
import json, os, pathlib, subprocess, sys

from make import FONTS, find, soften

W, H = 5244, 2950
MARK = ('<svg viewBox="-7.5 -0.75 88 88" width="{s}" height="{s}"><rect x="2.5" width="68" height="19.5" rx="9.75" fill="#2F6BFF"/>'
        '<rect x="27" width="19" height="54" rx="9.5" fill="#2F6BFF"/>'
        '<path d="M6.5 66Q36.5 94 66.5 66" fill="none" stroke="#FF5A4E" stroke-width="13" stroke-linecap="round"/></svg>')
face = ''.join(f"@font-face{{font-family:Onest;font-weight:400 800;src:url('file://{FONTS}/{n}.woff2') format('woff2')}}"
               for n in ('onest-cyrillic', 'onest-latin', 'onest-latin-ext'))
BLUE = 'linear-gradient(160deg, #4A85FF 0%, #2F6BFF 45%, #2457EB 100%)'
def shot(key, theme): return soften(find(SH, key, theme), key, theme, TMP)

def phone(key, theme, cx, cy, h, z=1):
    w = round(h / 2.13)
    return (f'<div class="ph" style="left:{cx-w/2}px;top:{cy-h/2}px;width:{w}px;height:{h}px;z-index:{z};border-radius:{w*.14}px;padding:{w*.022}px">'
            f'<img src="file://{shot(key, theme)}" style="border-radius:{w*.12}px"></div>')
CSS = """html,body{margin:0;width:%dpx;height:%dpx;overflow:hidden}body{font-family:Onest;position:relative;background:%s}
.ph{position:absolute;background:#0B0D14;box-shadow:0 60px 140px rgba(0,0,0,.25),inset 0 0 0 4px #2A2F3D;box-sizing:border-box}
.ph img{display:block;width:100%%;height:100%%;object-fit:cover;object-position:top}
.t{position:absolute;display:flex;flex-direction:column}
.tile{display:grid;place-items:center;border-radius:28%%;background:#fff;box-shadow:0 30px 70px rgba(0,0,0,.14)}
.name{font-weight:800;letter-spacing:-.03em;line-height:1}
.sl{font-weight:700;letter-spacing:-.02em;line-height:1.08}"""
def text(x, cy, color, color2, tile=True, align='flex-start', k=1.0):
    t = f'<div class="tile" style="width:{200*k}px;height:{200*k}px">{MARK.format(s=round(120*k))}</div>' if tile else ''
    return (f'<div class="t" style="left:{x}px;top:{cy}px;transform:translateY(-50%);align-items:{align};text-align:{"left" if align=="flex-start" else "center"}">{t}'
            f'<div class="name" style="font-size:{150*k}px;color:{color};margin-top:{48*k}px">Торгана</div>'
            f'<div class="sl" style="font-size:{96*k}px;color:{color2};margin-top:{34*k}px">Найдётся всё —<br>и все</div></div>')


def main():
    global SH, TMP
    SH, png = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
    TMP = png.parent
    body = (text(1790, 1475, '#fff', 'rgba(255,255,255,.9)', k=.86) + phone('', 'dark', 2830, 1500, 1010, 1)
            + phone('l-9', 'light', 3170, 1450, 1060, 2))
    html = TMP / 'header.html'
    html.write_text(f'<!doctype html><html><head><meta charset="utf-8"><style>{face}{CSS % (W, H, BLUE)}</style></head><body>{body}</body></html>',
                    encoding='utf-8')
    js = pathlib.Path(__file__).with_name('render.js')
    subprocess.run(['node', str(js), json.dumps([[str(html), str(png)]]), str(W), str(H)], check=True, env={**os.environ})
    html.unlink()
    for f in TMP.glob('soft-*.png'):
        f.unlink()


if __name__ == '__main__':
    main()
