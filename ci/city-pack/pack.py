"""Карта города → один файл для приложения: дома, улицы, парки, вода, метро и деревья квадратами ~1 км (те же, что CityCell).
Запуск: python3 pack.py область.osm.pbf вых.citypack юг,запад,север,восток [юг,запад,…]
Данные — OpenStreetMap (ODbL): в приложении подпись «© OpenStreetMap»."""
import sys, math, zlib, struct, collections
import osmium

LAT, LNG = 0.01, 0.015
ROADS = {k: n for n, k in enumerate(['motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'residential', 'unclassified', 'living_street', 'road', 'pedestrian', 'service', 'footway', 'path', 'steps', 'track', 'cycleway'])}
KEEP = ['building', 'building:part', 'height', 'min_height', 'building:levels', 'building:min_level', 'roof:shape', 'roof:height', 'roof:colour', 'building:colour', 'addr:housenumber',
        'highway', 'name', 'natural', 'leisure', 'landuse', 'tunnel', 'foot', 'access', 'area', 'station', 'lanes', 'oneway', 'bridge', 'place']
PLACES = ('city', 'town', 'suburb', 'quarter', 'neighbourhood', 'village')
MAIN = ('motorway', 'trunk', 'primary', 'secondary', 'tertiary')
SMALL = ('residential', 'unclassified', 'living_street')

def wanted(t):
    if 'building' in t: return t['building'] != 'no'
    if 'building:part' in t: return t['building:part'] != 'no'
    if 'highway' in t: return t['highway'].replace('_link', '') in ROADS and t.get('area') != 'yes'
    return t.get('leisure') == 'park' or t.get('landuse') == 'forest' or t.get('natural') in ('wood', 'water', 'tree_row')

def tags(o):
    t = {k: o.tags[k] for k in KEEP if k in o.tags}
    if 'highway' not in t and 'station' not in t and 'place' not in t: t.pop('name', None)
    if t.get('highway') in ('footway', 'path', 'steps', 'track', 'cycleway', 'service'):
        for k in ('name', 'lanes', 'oneway'): t.pop(k, None)
    if t.get('oneway') not in (None, 'yes', '-1'): t.pop('oneway')
    if 'building' in t:
        if t['building'] in ('yes', 'residential', 'commercial', 'retail', 'office', 'public', 'school', 'industrial', 'construction', 'university', 'civic'): t['building'] = 'yes'
        for k in ('natural', 'leisure', 'landuse', 'area', 'access', 'foot'): t.pop(k, None)
    if t.get('access') not in (None, 'private'): t.pop('access')
    if t.get('foot') not in (None, 'no'): t.pop('foot')
    return t

class Rel(osmium.SimpleHandler):
    def __init__(s): super().__init__(); s.rel = {}; s.need = set()
    def relation(s, r):
        if r.tags.get('type') not in ('multipolygon', 'building') or not wanted(dict(r.tags)) or 'highway' in r.tags: return
        m = [(x.ref, x.role == 'inner') for x in r.members if x.type == 'w' and x.role in ('outer', 'inner', '')]
        if r.tags.get('type') == 'multipolygon' and m: s.rel[r.id] = (tags(r), m); s.need.update(i for i, _ in m)

class All(osmium.SimpleHandler):
    def __init__(s, need, boxes): super().__init__(); s.need, s.boxes, s.line, s.out = need, boxes, {}, []
    def inside(s, la, lo): return any(a <= la < c and b <= lo < d for a, b, c, d in s.boxes)
    def node(s, n):
        k = n.tags
        if not k or not s.inside(n.location.lat, n.location.lon): return
        t = {'natural': 'tree'} if k.get('natural') == 'tree' else {'highway': 'crossing'} if k.get('highway') == 'crossing' else \
            {'station': 'subway', 'name': k['name']} if k.get('station') == 'subway' and 'name' in k else \
            {'place': k['place'], 'name': k['name']} if k.get('place') in PLACES and 'name' in k else None
        if t: s.out.append((n.id, 0, t, [([(n.location.lat, n.location.lon)], False)]))
    def way(s, w):
        want = wanted(dict(w.tags)) if w.tags else False
        if not want and w.id not in s.need: return
        g = [(n.lat, n.lon) for n in w.nodes if n.location.valid()]
        if len(g) < 2: return
        if w.id in s.need: s.line[w.id] = g
        if want and any(s.inside(*p) for p in g[::3] + g[-1:]): s.out.append((w.id, 1, tags(w), [(g, False)]))

def thin(g, eps):
    """Меньше точек там, где линия почти прямая (Дуглас — Пекер); eps — метры."""
    k = math.cos(math.radians(g[0][0])) * 111320
    p = [(lo * k, la * 111132) for la, lo in g]; keep = {0, len(g) - 1}; todo = [(0, len(g) - 1)]
    while todo:
        a, b = todo.pop(); (x0, y0), (x1, y1) = p[a], p[b]; dx, dy = x1 - x0, y1 - y0; l = math.hypot(dx, dy); best, at = eps, None
        for i in range(a + 1, b):
            x, y = p[i][0] - x0, p[i][1] - y0; d = abs(x * dy - y * dx) / l if l > 1 else math.hypot(x, y)
            if d > best: best, at = d, i
        if at: keep.add(at); todo += [(a, at), (at, b)]
    return [g[i] for i in sorted(keep)]

def size(g):
    k = math.cos(math.radians(g[0][0])) * 111320; o = g[0]
    p = [((lo - o[1]) * k, (la - o[0]) * 111132) for la, lo in g]
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(p, p[1:] + p[:1]))) / 2

def far(es, box):
    """Город издалека: улицы (названия — у главных), большая вода и парки, районы и метро."""
    a, b, c, d = box; out = []
    for id_, kind, t, gs in es:
        if not any(a - .01 <= p[0] < c + .01 and b - .02 <= p[1] < d + .02 for g, _ in gs for p in g): continue
        if kind == 0:
            if 'place' in t or 'station' in t: out.append((id_, 0, t, gs))
        elif 'highway' in t:
            k = t['highway']
            if k in MAIN + SMALL and 'tunnel' not in t:
                out.append((id_, 1, {'highway': k, 'name': t['name']} if k in MAIN and 'name' in t else {'highway': k}, [(thin(gs[0][0], 9), False)]))
        elif 'building' not in t and 'building:part' not in t and t.get('natural') != 'tree_row':
            whole = sum(size(g) for g, inner in gs if not inner)
            if whole > (15000 if t.get('natural') == 'water' else 40000):
                out.append((id_, kind, {'natural': 'water'} if t.get('natural') == 'water' else {'leisure': 'park'}, [(thin(g, 12), inner) for g, inner in gs if not inner or kind == 2]))
    return out

def vi(n):
    n = (n << 1) ^ (n >> 63); o = bytearray()
    while n > 127: o.append(n & 127 | 128); n >>= 7
    o.append(n); return o

def main(src, dst, *boxes):
    boxes = [tuple(map(float, b.split(','))) for b in boxes]
    r = Rel(); r.apply_file(src)
    a = All(r.need, boxes); a.apply_file(src, locations=True)
    for i, (t, m) in r.rel.items():
        g = [(a.line[w], inner) for w, inner in m if w in a.line]
        if len(g) == len(m) and any(a.inside(*p) for l, _ in g for p in l[::5]): a.out.append((i, 2, t, g))
    cells = collections.defaultdict(list)
    for e in a.out:
        pts = [p for g, _ in e[3] for p in g]
        la, lo = [p[0] for p in pts], [p[1] for p in pts]
        if 'place' in e[2]: continue
        for i in range(math.floor(min(la) / LAT), math.floor(max(la) / LAT) + 1):
            for j in range(math.floor(min(lo) / LNG), math.floor(max(lo) / LNG) + 1):
                if a.inside((i + .5) * LAT, (j + .5) * LNG): cells[i, j].append(e)
    # Вид издалека — отдельная запись (−1, номер участка).
    for n, b in enumerate(boxes): cells[-1, n] = far(a.out, b)
    body, index, stat = bytearray(), [], collections.Counter()
    for (i, j), es in sorted(cells.items()):
        words, text = {}, []
        def word(s):
            if s not in words: words[s] = len(words); text.append(s)
            return words[s]
        raw = bytearray()
        # Полметра точности хватает: разница на экране меньше точки.
        south, west, kx, ky = i * LAT, j * LNG, 2 * 111320 * math.cos(math.radians(i * LAT)), 2 * 111132
        es.sort(key=lambda e: (e[1], e[0]))
        raw += vi(len(es))
        for id_, kind, t, gs in es:
            raw += bytes([kind, id_ % 61, len(t)])
            for k, v in t.items(): raw += vi(word(k)) + vi(word(v))
            raw += vi(len(gs))
            for g, inner in gs:
                q = []
                for la, lo in g:
                    p = (round((lo - west) * kx), round((la - south) * ky))
                    if not q or p != q[-1]: q.append(p)
                raw += vi(len(q) * 2 + inner); x = y = 0
                for p in q: raw += vi(p[0] - x) + vi(p[1] - y); x, y = p
        head = '\n'.join(text).encode()
        z = zlib.compressobj(9, zlib.DEFLATED, -15); c = z.compress(struct.pack('<I', len(head)) + head + bytes(raw)) + z.flush()
        index.append((i, j, len(body), len(c))); body += c; stat['домов'] += sum(1 for e in es if 'building' in e[2])
    with open(dst, 'wb') as f:
        f.write(b'TGC1' + struct.pack('<I', len(index)) + b''.join(struct.pack('<iiII', *x) for x in index) + body)
    print(dst, 'квадратов', len(index), 'домов', stat['домов'], 'вес', round((len(body) + len(index) * 16) / 1e6, 1), 'МБ, издалека', sum(x[3] for x in index if x[0] == -1) // 1024, 'КБ')

main(*sys.argv[1:])
