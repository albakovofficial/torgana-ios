"""Карта страны → один файл приложения russia.landpack: от всей России до улиц любого посёлка, четырьмя уровнями подробности.
Запуск: python3 land.py папка_со_слоями вых.landpack (слои готовит land.sh). Дома сюда не входят — они в *.citypack и с сервера.
Границ на карте нет нарочно: это вопрос юридический, его решает владелец с юристом."""
import sys, json, math, zlib, struct, collections, re
import numpy as np, shapely, shapefile
from shapely import from_geojson, STRtree

SRC, DST = sys.argv[1:3]
# Уровень: шаг широты и долготы плитки, точность записи и упрощение в метрах. Те же числа — в CityLand.swift.
LEVEL = {1: (60, 200, 150, 1100), 2: (2, 4, 20, 130), 3: (0.5, 1, 4, 22), 4: (0.25, 0.5, 4, 14)}
R = 6378137.0


def merc(g):
    def f(p):
        lo = np.where(p[:, 0] < -160, p[:, 0] + 360, p[:, 0])
        return np.column_stack([np.radians(lo) * R, np.log(np.tan(np.pi / 4 + np.radians(np.clip(p[:, 1], -84, 84)) / 2)) * R])
    return shapely.transform(g, f)


def back(p): return np.column_stack([np.degrees(p[:, 0] / R), np.degrees(2 * np.arctan(np.exp(p[:, 1] / R)) - np.pi / 2)])
def my(la): return math.log(math.tan(math.pi / 4 + math.radians(la) / 2)) * R
def mx(lo): return math.radians(lo) * R


def read(name):
    """Слой из osmium export: геометрия и свойства."""
    geo, tag = [], []
    with open(f'{SRC}/layers/{name}.jsonl') as f:
        for s in f:
            s = s.strip('\x1e\n')
            if not s: continue
            d = json.loads(s)
            geo.append(json.dumps(d['geometry'])); tag.append(d['properties'])
    print(name, len(tag), flush=True)
    return merc(from_geojson(np.array(geo), on_invalid='ignore')), tag


BOXES = [tuple(map(float, b.split(','))) for l in open(f'{SRC}/boxes.txt') for b in l.split()[1:]]
packs = shapely.union_all([shapely.box(mx(b), my(a), mx(d), my(c)) for a, b, c, d in BOXES])
shapely.prepare(packs)


def outside(g):
    """Внутри городов приложения карта точнее — там страну не повторяем."""
    hit = shapely.intersects(g, packs); g = g.copy(); g[hit] = shapely.difference(g[hit], packs)
    return g[~shapely.is_empty(g)]


tiles = collections.defaultdict(lambda: collections.defaultdict(list))   # (уровень, строка, столбец) → класс → фигуры
marks = collections.defaultdict(list)


def rect(n, i, j):
    la, lo = LEVEL[n][:2]
    return (mx(j * lo), my(i * la), mx((j + 1) * lo), my(min(84, (i + 1) * la))) if n > 1 else (mx(10), my(30), mx(195), my(83))


def cut(n, g, key):
    """Разложить по плиткам: что целиком внутри — как есть, остальное режем по краю."""
    g = shapely.get_parts(g); g = g[~shapely.is_empty(g)]
    if not len(g): return
    if n == 1:
        tiles[1, 0, 0][key] += list(shapely.get_parts(shapely.clip_by_rect(g, *rect(1, 0, 0))))
        return
    la, lo = LEVEL[n][:2]; b = shapely.bounds(g); p = back(b[:, :2]); q = back(b[:, 2:])
    i0, j0, i1, j1 = [np.floor(v).astype(int) for v in (p[:, 1] / la, p[:, 0] / lo, q[:, 1] / la, q[:, 0] / lo)]
    one = (i0 == i1) & (j0 == j1)
    for x, i, j in zip(g[one], i0[one].tolist(), j0[one].tolist()): tiles[n, i, j][key].append(x)
    for x, a, b_, c, d in zip(g[~one], i0[~one].tolist(), j0[~one].tolist(), i1[~one].tolist(), j1[~one].tolist()):
        for i in range(a, c + 1):
            for j in range(b_, d + 1):
                y = shapely.clip_by_rect(x, *rect(n, i, j))
                if not y.is_empty: tiles[n, i, j][key] += list(shapely.get_parts(y))


def eps(n): return LEVEL[n][3] * 1.8   # меркатор на наших широтах растянут примерно вдвое


def lines(n, g, key, least=0):
    if not len(g): return
    g = shapely.get_parts(shapely.line_merge(shapely.multilinestrings(g)))
    if least: g = g[shapely.length(g) > least * 1.8]
    g = shapely.simplify(g, eps(n))
    cut(n, outside(g) if n > 2 else g, key)


def areas(n, g, key, least):
    g = g[shapely.area(g) > least * 1e6 * 3.3]   # км² → меркатор
    g = shapely.get_parts(shapely.make_valid(shapely.simplify(g, eps(n))))
    g = shapely.get_parts(g); g = g[(shapely.get_type_id(g) == 3) & (shapely.area(g) > least * 2e6)]
    cut(n, outside(g) if n > 2 else g, key)


# Дороги. Выше — только большие, ниже — все улицы.
g, t = read('roads'); kind = np.array([x['highway'] for x in t]); del t
fed = np.isin(kind, ['motorway', 'trunk'])
lines(1, g[fed], 'highway=trunk', least=6000)
for k in ('trunk', 'primary', 'secondary'): lines(2, g[fed if k == 'trunk' else kind == k], f'highway={k}', least=400)
for k in ('trunk', 'primary', 'secondary', 'tertiary'): lines(3, g[fed if k == 'trunk' else kind == k], f'highway={k}')
lines(3, g[np.isin(kind, ['motorway_link', 'trunk_link', 'primary_link'])], 'highway=tertiary')
lines(4, g[np.isin(kind, ['residential', 'unclassified', 'living_street'])], 'highway=residential')
del g, kind
g, t = read('rails'); lines(1, g, 'railway=rail', least=25000); lines(2, g, 'railway=rail', least=2500); lines(3, g, 'railway=rail', least=300)
# Вода: озёра и широкие реки — площадями, остальные реки — линией.
g, t = read('water'); areas(1, g, 'natural=water', 60); areas(2, g, 'natural=water', 1.2); areas(3, g, 'natural=water', 0.03)
g, t = read('rivers'); whole = collections.Counter()
for x, l in zip(t, shapely.length(g)): whole[x.get('name', '')] += l
long = np.array([whole[x['name']] if x.get('name') else 0 for x in t]) / 1.9
lines(1, g[long > 9e5], 'waterway=river', least=30000); lines(2, g[long > 8e4], 'waterway=river', least=3000); lines(3, g, 'waterway=river', least=800)
g, t = read('wood'); areas(2, g, 'leisure=park', 25); areas(3, g, 'leisure=park', 1.2)
del g, t


def shp(path, box=None):
    out = []
    for s in shapefile.Reader(path).iterShapes():
        if box:
            a, b, c, d = s.bbox
            if d < box[1] or b > box[3] or not (c > box[0] and a < box[2] or a < -168): continue
        out.append(from_geojson(json.dumps(s.__geo_interface__)))
    return np.array(out)


g = merc(shp(f'{SRC}/sea/water_polygons', (18, 40.5, 180, 82))); print('море', len(g), flush=True)
areas(3, g, 'natural=sea', 0.002)
g = shp(f'{SRC}/sea/simplified_water_polygons')   # уже в меркаторе
far = shapely.bounds(g)[:, 2] < mx(-168) + 1; g[far] = shapely.transform(g[far], lambda p: p + [mx(360), 0])
b = shapely.bounds(g); g = g[(b[:, 2] > mx(10)) & (b[:, 0] < mx(195)) & (b[:, 3] > my(30)) & (b[:, 1] < my(83))]
areas(2, g, 'natural=sea', 0.3)
areas(1, np.array([shapely.union_all(shapely.buffer(shapely.make_valid(shapely.simplify(g, 400)), 60))]), 'natural=sea', 8)
del g


# Подписи. Население решает, с какой высоты видно город.
def pop(x):
    d = re.match(r'[\d\s]+', str(x.get('population', '')).strip()); d = re.sub(r'\s', '', d.group()) if d else ''
    return int(d) if d else 0


def size(p, place):
    for n, v in enumerate((1_000_000, 300_000, 100_000, 50_000)):
        if p >= v: return n
    return 4 if place in ('city', 'town') or p >= 10_000 else 5


def add(levels, e):
    _, _, _, la, lo = e
    for n in levels: marks[(1, 0, 0) if n == 1 else (n, math.floor(la / LEVEL[n][0]), math.floor(lo / LEVEL[n][1]))].append(e)


g, t = read('places'); xy = shapely.get_coordinates(g); ll = back(xy); spots = []
for (lo, la), p in zip(ll.tolist(), t):
    n = p.get('name:ru') or p.get('name')
    if not n or len(n) > 34: continue
    s = size(pop(p), p['place'])
    add([1, 2, 3] if s <= 2 else [2, 3] if s <= 4 else [3], (n, s, pop(p), la, lo))
# Соседи — чтобы карта не обрывалась: крупные города и главные дороги из Natural Earth.
have = shapely.union_all(shapely.buffer(shapely.points(xy[::3]), 30000, quad_segs=2)); shapely.prepare(have)
for f in json.load(open(f'{SRC}/ne_10m_populated_places.geojson'))['features']:
    p = {k.lower(): v for k, v in f['properties'].items()}; lo, la = f['geometry']['coordinates'][:2]; n = p.get('name_ru'); q = int(p.get('pop_max') or 0)
    if not n or len(n) > 34 or not (18 < lo < 180 and 34 < la < 82) or have.contains(shapely.Point(mx(lo), my(la))): continue
    s = size(q, 'town'); add([1, 2, 3] if s <= 1 else [2, 3], (n, s, q, la, lo))
road = np.array([from_geojson(json.dumps(f['geometry'])) for f in json.load(open(f'{SRC}/ne_10m_roads.geojson'))['features'] if f['geometry'] and 'erry' not in str(f['properties'].get('type'))])
b = shapely.bounds(road); road = merc(road[(b[:, 0] > 18) & (b[:, 2] < 180) & (b[:, 1] > 34)])
road = shapely.get_parts(shapely.difference(road, have)); road = road[~shapely.is_empty(road)]
for n in (1, 2, 3): cut(n, shapely.simplify(road, eps(n)), 'highway=primary')


def vi(n):
    n = (n << 1) ^ (n >> 63); o = bytearray()
    while n > 127: o.append(n & 127 | 128); n >>= 7
    o.append(n); return o


body, index, weigh = bytearray(), [], collections.Counter()
for n, i, j in sorted(set(tiles) | set(marks)):
    la, lo, step, _ = LEVEL[n]; south, west = (i * la, j * lo) if n > 1 else (30, 10)
    kx, ky = 111320 * math.cos(math.radians(south)) / step, 111132 / step
    words, text, es, raw = {}, [], [], bytearray()

    def word(s):
        if s not in words: words[s] = len(words); text.append(s)
        return words[s]

    def put(p):
        q = back(p); a = np.column_stack([np.round((q[:, 0] - west) * kx), np.round((q[:, 1] - south) * ky)]).astype(int)
        return a[np.concatenate([[True], (a[1:] != a[:-1]).any(1)])]

    for key, gs in tiles.get((n, i, j), {}).items():
        k, v = key.split('=')
        if k in ('highway', 'railway') or v == 'river':
            ls = [a for a in (put(shapely.get_coordinates(x)) for x in gs if shapely.get_type_id(x) == 1) if len(a) > 1]
            ls.sort(key=lambda a: (a[0][1] // 400, a[0][0]))   # соседние линии рядом в файле: сдвиги короче
            if ls: es.append((1, {k: v}, [(a, 0) for a in ls]))
        else:
            for x in gs:
                if shapely.get_type_id(x) != 3: continue
                rings = [put(shapely.get_coordinates(x.exterior))] + [put(shapely.get_coordinates(h)) for h in x.interiors]
                if len(rings[0]) > 3: es.append((2, {k: v}, [(a, int(m > 0)) for m, a in enumerate(rings) if len(a) > 3]))
    for nm, s, q, a, b in sorted(marks.get((n, i, j), []), key=lambda e: -e[2]):
        es.append((0, {'place': 'town', 'name': nm, 'size': str(s)}, [(np.array([[round((b - west) * kx), round((a - south) * ky)]]), 0)]))
    raw += vi(len(es))
    for kind, t, gs in es:
        raw += bytes([kind, 0, len(t)])
        for k, v in t.items(): raw += vi(word(k)) + vi(word(v))
        raw += vi(len(gs))
        for a, inner in gs:
            raw += vi(len(a) * 2 + inner); x = y = 0
            for p, q in a.tolist(): raw += vi(p - x) + vi(q - y); x, y = p, q
    head = '\n'.join(text).encode(); z = zlib.compressobj(9, zlib.DEFLATED, -15)
    c = z.compress(struct.pack('<I', len(head)) + head + bytes(raw)) + z.flush()
    index.append((n * 10000 + i, j, len(body), len(c))); body += c; weigh[n] += len(c)
with open(DST, 'wb') as f: f.write(b'TGC1' + struct.pack('<I', len(index)) + b''.join(struct.pack('<iiII', *x) for x in index) + body)
print(DST, 'плиток', len(index), 'МБ по уровням', {n: round(v / 1e6, 2) for n, v in sorted(weigh.items())}, 'самая тяжёлая, КБ', max(x[3] for x in index) // 1024)
