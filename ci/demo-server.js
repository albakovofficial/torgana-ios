'use strict';
// Демо-сервер для снимков экранов на GitHub Actions: те же адреса /api/…, что у torgana.ru, но с примерами
// объявлений, переписки и уведомлений (на боевом сайте может не быть объявлений, а вход нужен свой).
// Только для снимков: приложение в отладочной сборке запускается с -base http://127.0.0.1:8787.
const http = require('http');
const fs = require('fs');
const path = require('path');
const DIR = path.join(__dirname, 'demo');
const now = Date.now();
const H = 3600e3;
const config = JSON.parse(fs.readFileSync(path.join(DIR, 'config.json'), 'utf8'));
config.leaveReasons = ['Больше не продаю и не покупаю', 'Мало покупателей', 'Завожу другой аккаунт', 'Много уведомлений и писем', 'Беспокоюсь о своих данных', 'Другая причина'];
config.appleMaps = true;
config.ideaTopics = ['Поиск', 'Подача', 'Чат', 'Фото и видео', 'Скорость', 'Внешний вид'];

const salesDemo = { total: 52, confirmed: 37, reasons: { here: 52, elsewhere: 18, keep: 9, pause: 6, other: 3 } };
const seller = { id: 2, name: 'Анна Смирнова', avatar: null, shop: false, rating: { avg: 4.8, n: 23 } };
// 21.12: отзывы о продавце вместо уровней — оценка, частые метки, отзывы (/api/users/2/reviews), форма в чате.
const annaRep = { deals: 34, total: 36, complaints: 0, regulars: 4, reply: { time: 'hour' }, rating: { avg: 4.8, n: 23 },
  tags: [{ tag: 'Всё как на фото', n: 17 }, { tag: 'Быстро отвечает', n: 12 }, { tag: 'Вежливый', n: 9 }] };
const reviewSummary = { avg: 4.8, n: 23, dist: [0, 1, 1, 2, 19], tags: annaRep.tags, withText: 14, low: 4 };
const reviewsList = [
  { id: 1, stars: 5, tags: ['Всё как на фото', 'Пришёл вовремя'], text: 'Анна показала, как всё работает, перед покупкой. Встретились у метро минута в минуту.', at: now - 2 * 24 * H, author: { id: 7, name: 'Дмитрий', avatar: null }, reply: null },
  { id: 2, stars: 5, tags: ['Всё как на фото', 'Вежливый'], text: 'Подробно ответила на вопросы, помогла донести коробку до машины. Всё честно, как в объявлении.', at: now - 5 * 24 * H, author: { id: 8, name: 'Сергей', avatar: null }, reply: { text: 'Спасибо, Сергей! Пусть служит долго.', at: now - 4 * 24 * H } },
  { id: 3, stars: 4, tags: ['Быстро отвечает'], text: 'Вежливая, на встречу немного опоздала.', at: now - 9 * 24 * H, author: { id: 9, name: 'Ольга', avatar: null }, reply: null },
  { id: 4, stars: 5, tags: ['Всё как на фото', 'Быстро отвечает'], text: '', at: now - 14 * 24 * H, author: { id: 10, name: 'Анна', avatar: null }, reply: null }];
const reviewState = { can: true, until: now + 25 * 24 * H, words: ['', 'Плохо', 'Так себе', 'Нормально', 'Хорошо', 'Отлично'],
  tagsGood: ['Всё как на фото', 'Быстро отвечает', 'Честный торг', 'Пришёл вовремя', 'Хорошо упаковал', 'Вежливый'], tagsBad: ['Не как на фото', 'Долго отвечал', 'Опоздал или не пришёл', 'Грубил', 'Просил предоплату'], mine: null };
const me = { id: 1, name: 'Иван Тестов', email: 'ivan@example.com', avatar: null, isAdmin: true, phone: '', emailVerified: true,
  pushMessages: true, pushSearches: true, pushPrices: false, pushHints: true, pushModeration: true, pushDeals: true, pushMoney: true, notifyMessages: true, notifyDigest: false, notifyModeration: true, createdAt: now - 20 * 24 * H,
  rep: { deals: 3, rating: { avg: 4.9, n: 8 } }, badges: { official: false, shop: false }, deactivatedAt: null, business: null, status: null,
  oauth: [], phoneVia: '', shop: { plan: 'pro', official: false, pins: [1], name: 'Иван Тестов' } };
// Объявления — с объёмными фото примеров сайта (1.67.0, demo/photos в репозитории сайта): снимки годятся для App Store.
// Названия — как их собирает сайт из характеристик (1.71.0).
const items = [
  ['Горный велосипед Merida Big Nine · 27,5″', 34000, 'Казань', 'hobby', 'bikes'], ['iPhone 15 Pro · 256 ГБ', 89990, 'Москва', 'electronics', 'phones'],
  ['Диван Икеа Экторп, трёхместный · велюр', 48000, 'Казань', 'home', 'furniture'], ['Сумка кожаная · Coach', 6500, 'Москва', 'personal', 'bags'],
  ['PlayStation 5 с дисководом', 49000, 'Санкт-Петербург', 'electronics', 'games'], ['Коляска прогулочная Cybex Eezy S', 18000, 'Самара', 'personal', 'kids'],
  ['MacBook Air M2 · 8 ГБ · 256 ГБ', 79000, 'Москва', 'electronics', 'laptops'], ['Монстера в керамическом горшке', 3500, 'Москва', 'home', 'garden']
].map(([title, price, city, category, subcategory], i) => ({
  id: i + 1, title, price, priceUnit: '', priceWas: i === 1 ? 95000 : null, city, metro: i === 1 ? 'Тверская' : '', category, subcategory,
  summary: '', photo: `/demo/x${i + 1}-1.jpg`, photos: [1, 2, 3].map((n) => `/demo/x${i + 1}-${n}.jpg`), createdAt: now - i * 5 * H, isFav: i === 1 || i === 4, goodPrice: i === 4, delivery: i % 2 === 0, hasVideo: i === 4,
  status: 'active', boost: { 0: { xl: true, frame: false, tags: ['Как новый', 'Есть гарантия'], photos: ['/demo/x1-2.jpg', '/demo/x1-3.jpg'], more: 4, desc: 'Катался одно лето, стоит в тёплой кладовке. Рама алюминий, вилка с блокировкой, тормоза дисковые. Отдам насос и фонарь.' }, 1: { xl: false, frame: true, tags: ['Возможна рассрочка', 'Доставка сегодня'] }, 2: { xl: false, frame: false, tags: ['С чеком'] } }[i] || null, seller
}));
const nearCards = items.map((x, i) => ({ ...x, ...[{ city: 'Казань', metro: 'Площадь Тукая', km: 0.9 }, { city: 'Казань', metro: 'Кремлёвская', km: 1.4 }, { city: 'Казань', metro: 'Горки', km: 5.1 }, { city: 'Казань', metro: '', km: null },
  { city: 'Иннополис', metro: '', km: 23.3 }, { city: 'Зеленодольск', metro: '', km: 38.7 }, { city: 'Зеленодольск', metro: '', km: 38.7 }, { city: 'Высокая Гора', metro: '', km: 18.2 }][i % 8] }));
const nearSpots = [[55.787, 49.122], [55.795, 49.106], [55.761, 49.19], [55.794, 49.111], [55.752, 48.745], [55.847, 48.518], [55.847, 48.518], [55.913, 49.309]].map(([lat, lng]) => ({ lat, lng }));
const nearPage = { place: { city: 'Казань', metro: 'Площадь Тукая', by: 'metro', known: true, at: { lat: 55.787, lng: 49.122 } }, km: 50, stops: [3, 10, 25, 50, 100], total: 48, cities: 4,
  radar: { w: 350, h: 244, rx: 156, ry: 111, rings: [0.25, 0.5, 0.75, 1], towns: [{ name: 'Зеленодольск', n: 14, km: 39, dx: 47, dy: 106, x: 70, y: 84, w: 132 }, { name: 'Иннополис', n: 9, km: 23, dx: 69, dy: 137, x: 69, y: 159, w: 103 }, { name: 'Высокая Гора', n: 11, km: 18, dx: 241, dy: 72, x: 241, y: 50, w: 132 }] },
  groups: [{ id: 'walk', total: 2, items: nearCards.slice(0, 2) }, { id: 'city', total: 12, items: nearCards.slice(2, 4) }, { id: 'towns', total: 34, items: nearCards.slice(4, 8) }] };
const SPECS = {
  2: [{ label: 'Производитель', value: 'Apple' }, { label: 'Модель', value: 'iPhone 15 Pro' }, { label: 'Память', value: '256 ГБ' }, { label: 'Цвет', value: 'Натуральный титан' }, { label: 'Аккумулятор', value: '92%' }],
  1: [{ label: 'Тип', value: 'Горный' }, { label: 'Колёса', value: '27,5″' }, { label: 'Размер рамы', value: 'M' }]
};
// Продавец объявлений — Анна (id 2); у магазина (id 4) — электроника.
const listing = (c) => ({
  listing: { ...c, metro: c.metro ? { name: c.metro, line: '2', color: '#4FB04F' } : null, description: 'Отличное состояние, всё работает. Полный комплект, чек и коробка. Торг уместен при осмотре. Самовывоз у метро или доставка по городу.',
    condition: 'used', bargain: true, exchange: c.id === 5, views: 128, favCount: 9, updatedAt: c.createdAt, photos: c.photos || [c.photo],
    isOwner: false, specs: SPECS[c.id] || [{ label: 'Состояние', value: 'Б/у, отличное' }],
    rejectReason: '' },
  seller: { id: 2, name: 'Анна Смирнова', avatar: null, activeCount: 6, sales: { total: 36, confirmed: 34 }, rep: annaRep, style: annaStyle,
    badges: { official: false, shop: false }, followers: 12, following: false },
  similar: items.filter((x) => x.id !== c.id).slice(0, 4)
});
// 1.144.0: документы на услуги — /l/41, /u/15 (три лицензии), /admin/l/40, /new#sheet-doc, /profile/settings#s-docs.
const DOC = {
  med: { id: 'med', title: 'Медицинские услуги', doc: 'Лицензия на медицинскую деятельность', law: 'ст. 12 закона № 99-ФЗ, приказ Минздрава № 866н', registry: 'реестр лицензий Росздравнадзора', url: 'https://roszdravnadzor.gov.ru/services/licenses', without: 'Без лицензии можно предлагать массаж для отдыха и уход за телом — без слов о лечении.' },
  edu: { id: 'edu', title: 'Обучение с выдачей документа', doc: 'Лицензия на образовательную деятельность', law: 'ст. 91 закона № 273-ФЗ', registry: 'реестр лицензий Рособрнадзора', url: 'https://islod.obrnadzor.gov.ru/rlic/', without: '' },
  pass: { id: 'pass', title: 'Перевозка пассажиров', doc: 'Разрешение на такси или лицензия на автобусные перевозки', law: 'закон № 580-ФЗ о такси', registry: 'региональный реестр легковых такси', url: '', without: '' },
  guide: { id: 'guide', title: 'Экскурсии и сопровождение туристов', doc: 'Аттестация экскурсовода, гида или инструктора-проводника', law: 'ст. 4.4 и 4.5 закона № 132-ФЗ', registry: 'единый федеральный реестр экскурсоводов, гидов и инструкторов-проводников', url: '', without: '', link: true },
  waste: { id: 'waste', title: 'Вывоз и утилизация отходов', doc: 'Лицензия на обращение с отходами I–IV классов опасности', law: 'п. 30 ст. 12 закона № 99-ФЗ', registry: 'реестр лицензий Росприроднадзора', url: '', without: '' }
};
const docsOf = { list: [['med', 'Л041-00000-00/00000000', 0], ['edu', 'Л035-00000-00/00000000', 44], ['pass', '78-000000', 87]].map(([k, number, d]) => ({ kind: k, title: DOC[k].title, doc: DOC[k].doc, number, holder: 'ИП Соколова М. А.', registry: DOC[k].registry, url: DOC[k].url, lic: true, at: now - d * 24 * H })), biz: 'ИП подтверждён', email: true };
// Кто продаёт (сайт 1.146.0): слова плашки присылает сервер.
const STAT = {
  ip: { kind: 'ip', title: 'ИП', sub: 'Есть в реестре ЕГРИП', ok: true, facts: [['ИП Соколова Марина Андреевна', 'ОГРНИП 300000000000000'], ['Данные сверил модератор', 'С реестром ЕГРИП, 28 декабря 2026']], tip: 'С предпринимателем можно заключить договор. Попросите чек после оплаты.', foot: 'Статус относится к продавцу. Как оформят покупку, уточните в чате.', url: 'https://egrul.nalog.ru/index.html' },
  priv: { kind: 'priv', title: 'Частное лицо', sub: 'Почта подтверждена', ok: false, facts: [['Почта подтверждена', 'Кодом из письма'], ['На Торгане с марта 2026', 'Продано: 6']], tip: 'Статус самозанятого, ИП или компании не указан. Проверьте товар или работу до оплаты: магазинные правила возврата на частных продавцов не действуют.', foot: 'Почту и телефон покупателям не показываем.', url: '' } };
const marina = { id: 15, name: 'Марина Соколова', avatar: null, activeCount: 2, rep: { deals: 18, complaints: 0, regulars: 4, reply: { time: 'hour' }, rating: { avg: 4.9, n: 23 }, tags: [] }, badges: { biz: { kind: 'ИП', name: 'ИП Соколова М. А.' } }, followers: 31, following: false, docs: docsOf, status: STAT.ip };
const svc = [[41, 'Лечебный массаж спины', 2500, '/demo/x3-1.jpg', true], [42, 'Уборка квартир', 3000, '/demo/x3-2.jpg', false]].map(([id, title, price, photo, docOk]) => ({ ...items[0], id, title, price, photo, photos: [photo], city: 'Санкт-Петербург', category: 'services', subcategory: '', docOk, boost: null, isFav: false, goodPrice: false }));
const fullNeed = (status) => ({ rule: DOC.med, words: ['лечебный массаж'], by: '', doc: status ? { id: 1, kind: 'med', number: 'Л041-00000-00/00000000', holder: 'ИП Соколова М. А.', status, note: '', decidedAt: null, files: [{ id: 1, name: 'licenziya.pdf', mime: 'application/pdf', size: 1200000 }] } : { kind: 'med', status: '', files: [] } });
function svcDemo(p, u, req, res, json) {
  if (p === '/api/listings' && u.searchParams.get('user') === '15') return json(res, { items: svc, total: 2, more: false }) || true;
  if (p === '/api/users/15') return json(res, { user: { ...marina, soldCount: 0, joinedAt: now - 60 * 24 * H, emailVerified: true, block: null, shop: null, demo: false }, sections: [], pinned: [] }) || true;
  const m = /^\/api\/listings\/(41|42)$/.exec(p);
  if (m) { const c = svc[Number(m[1]) - 41]; const l = listing(c); return json(res, { ...l, listing: { ...l.listing, description: c.docOk ? 'Делаю лечебный массаж спины и шеи. Опыт 10 лет, принимаю в своём кабинете у метро.' : 'Поддерживающая и генеральная уборка.', specs: [], doc: c.docOk ? { kind: 'med', warning: 'Имеются противопоказания. Необходима консультация специалиста.', entry: { text: 'Запись в реестре № 78-0001, Соколова Марина Андреевна', url: 'https://example.ru' } } : null }, seller: marina, similar: [] }) || true; }
  if (p === '/api/me/service-docs') return json(res, { rules: Object.values(DOC), docs: [fullNeed('verified').doc, { ...fullNeed('pending').doc, kind: 'edu', number: 'Л035-00000-00/00000000' }] }) || true;
  if (p === '/api/me/service-docs/check') { let b = ''; req.on('data', (d) => { b += d; }); req.on('end', () => { const t = JSON.parse(b || '{}').description || ''; json(res, { need: /лечебн/i.test(t) ? fullNeed('') : /экскурс/i.test(t) ? { ...fullNeed(''), rule: DOC.guide, words: ['экскурсии'] } : /мусор/i.test(t) ? { ...fullNeed(''), rule: DOC.waste, words: ['вывоз мусора'], soft: true } : null }); }); return true; }
  if (p === '/api/users/16') return json(res, { user: { ...marina, id: 16, name: 'Андрей Волков', docs: null, badges: {}, status: STAT.priv, followers: 8, soldCount: 6, sales: { total: 18, confirmed: 18, word: 'deal' }, joinedAt: now - 200 * 24 * H, emailVerified: true, block: null, shop: null, demo: false }, sections: [], pinned: [] }) || true;
  if (p === '/api/admin/reason-texts') return json(res, { fix: [['Документы и фото', 'Здравствуйте! Это поддержка Торганы.\n\nЧтобы объявление вышло в поиск, просим сделать две вещи.\n\n1. Нужен документ на услугу. Укажите его номер и на кого он выдан: мы сверим их с открытым реестром. Паспорт присылать не нужно.\n\n2. Нужны качественные фото. Сделайте свои снимки при хорошем свете: чёткие, без чужих логотипов, телефонов и QR-кодов.'], ['Документы на услугу', 'Нужен документ на услугу.'], ['Качественные фото', 'Нужны качественные фото.']].map(([label, text]) => ({ label, text })), docs: Object.values(DOC).map((d) => ({ id: d.id, title: d.title, doc: d.doc, text: `Нужен документ: ${d.doc}` })) }) || true;
  return false;
}
// Коллекция (сайт 1.140.0, lib/style.js): своё оформление, награды и как выглядят другие люди.
const annaStyle = { ava: 'fox', frame: 'sakura', cover: 'balloons', name: 'rainbow' };
const demoStyle = { picture: '/demo/x-shop.jpg', worn: { ava: 'cat', frame: 'dragon', cover: 'snow', name: 'gold', fx: 'salute', wall: 'clouds', msg: '' },
  own: ['ava:cat', 'ava:dog', 'ava:robot', 'frame:dragon', 'frame:start', 'frame:ribbon', 'frame:compass', 'cover:mount', 'cover:snow', 'cover:ship', 'name:gold', 'st:tag', 'st:cat', 'fx:confetti', 'fx:salute', 'wall:clouds', 'icon:cobalt'],
  awards: [['start', 1, 1, 55], ['ribbon', 1, 1, 45], ['mount', 5, 5, 7], ['compass', 3, 3, 1], ['stars', 4, 5], ['spark', 7, 10], ['leaves', 3, 5], ['hearts', 1, 3], ['sunset', 1, 3], ['laurel', 4, 10], ['space', 2, 12], ['crown', 4, 50]]
    .map(([id, n, of, d]) => ({ id, n, of, at: d ? now - d * 24 * H : null })), fresh: [], season: { until: now + 18 * 24 * H, open: true } };
const conv = (id, it, name, other, lastBody, unread, hoursAgo, role, lastMine, status = 'active') => ({ id, listingId: it.id, title: it.title, price: it.price, priceUnit: it.priceUnit,
  status, photo: it.photo, other: { id: other, name, avatar: null }, lastBody, unread, updatedAt: now - hoursAgo * H, role, blocked: false, lastMine });
const convs = [
  { ...conv(1, items[1], 'Анна Смирнова', 2, 'Да, могу показать завтра после 18:00', 2, 0.2, 'buyer', 0), other: { id: 2, name: 'Анна Смирнова', avatar: null, style: annaStyle } },
  conv(2, items[2], 'Олег', 3, 'Хорошо, завтра в 18:00 подойдёт', 0, 3, 'seller', 2),
  conv(3, items[2], 'Марина К.', 4, 'А доставка до Химок возможна?', 1, 26, 'seller', 0),
  conv(4, items[0], 'Дмитрий', 5, 'Предлагаю 42 000 ₽', 0, 50, 'seller', 1),
  conv(5, items[4], 'Сергей', 6, 'Спасибо, уже купил другую', 0, 120, 'buyer', 0, 'sold'),
  conv(6, items[6], 'Ирина', 7, 'Зарядка в комплекте?', 0, 150, 'buyer', 2)
];
const msgs = [
  { id: 1, mine: true, body: 'Здравствуйте! iPhone ещё продаётся?', photo: null, kind: '', offerId: null, reply: null, createdAt: now - 2 * H, read: true },
  { id: 2, mine: false, body: 'Здравствуйте! Да, продаётся. Аккумулятор 98%, полный комплект.', photo: null, kind: '', offerId: null, reply: null, createdAt: now - 1.8 * H, read: true },
  { id: 3, mine: true, body: 'Предлагаю 85 000 ₽ вместо 89 990 ₽', photo: null, kind: 'offer', offerId: 1, reply: null, createdAt: now - 1.5 * H, read: true },
  { id: 4, mine: false, body: 'Можно посмотреть вживую?', photo: null, kind: '', offerId: null, reply: { id: 1, mine: true, body: 'Здравствуйте! iPhone ещё продаётся?', photo: false, kind: '' }, createdAt: now - 0.4 * H, read: true },
  { id: 5, mine: false, body: 'Да, могу показать завтра после 18:00', photo: null, kind: '', offerId: null, reply: null, createdAt: now - 0.2 * H, read: true, editedAt: now - 0.15 * H },
  { id: 6, mine: true, body: 'Торг уместен?', sticker: 'haggle', photo: null, kind: '', createdAt: now - 0.14 * H, read: true },
  { id: 7, mine: false, body: 'По лапам!', sticker: 'c_deal', photo: null, kind: '', createdAt: now - 0.12 * H, read: true },
  { id: 8, mine: true, body: '', photo: null, file: { url: '/demo/x2-2.jpg', name: 'Чек и гарантийный талон.pdf', size: 245760 }, kind: '', offerId: null, reply: null, createdAt: now - 0.1 * H, read: false }
];
const notices = [
  { id: 3, kind: 'price', title: 'Подешевело в избранном', body: '«iPhone 15 Pro · 256 ГБ» — 89 990 ₽ вместо 95 000 ₽', url: '/l/2', icon: 'price', tone: '', at: now - 3 * H, read: false, photo: '' },
  { id: 2, kind: 'moderation', title: 'Объявление опубликовано', body: '«Горный велосипед Merida Big Nine · 27,5″»', url: '/l/1', icon: 'check', tone: 'ok', at: now - 26 * H, read: false, photo: '' },
  { id: 1, kind: 'moderation', title: 'Объявление одобрено', body: '«Пальто из шерсти, прямой крой» — уже в ленте', url: '/l/9', icon: 'check', tone: 'ok', at: now - 50 * H, read: true, photo: '' }
];

// 1.70.0: пальто с цветами и размерами — /l/9 (покупатель), /l/10 (то же, автор: «Нет в наличии»). В ленте — третьим.
const sz = (v, price = 12900, out = false, qty) => ({ v, label: v, price, out, ...(qty ? { qty } : {}) });
const coatVariants = { axis: { key: 'size', label: 'Размер', unit: '' }, base: 12900, priceFrom: true, items: [
  { color: 'Чёрный', photos: ['/demo/v0.jpg', '/demo/v1.jpg'], sizes: [sz('XS'), sz('S'), sz('M', 12900, true), sz('L'), sz('XL', 13900)] },
  { color: 'Бежевый', photos: ['/demo/v2.jpg'], sizes: [sz('S'), sz('M'), sz('L', 12900, true)] },
  { color: 'Красный', photos: ['/demo/v3.jpg'], sizes: [sz('M', 11900, false, 2)] }] };
const coat = { id: 9, title: 'Пальто из шерсти, прямой крой', price: 11900, priceUnit: '', priceWas: null, city: 'Москва', metro: '', category: 'personal', subcategory: 'women',
  summary: 'Демисезон', photo: '/demo/v0.jpg', createdAt: now - 2 * H, isFav: false, goodPrice: false, delivery: true, hasVideo: false, status: 'active', boost: null, seller,
  variants: { colors: ['Чёрный', 'Бежевый', 'Красный'], sizes: 'XS–XL', priceFrom: true } };
const coatListing = (owner) => { const d = listing(coat); Object.assign(d.listing, { id: owner ? 10 : 9, isOwner: owner, condition: 'new', photos: ['/demo/v0.jpg', '/demo/v1.jpg', '/demo/v2.jpg', '/demo/v3.jpg'],
  description: 'Новая коллекция. Шерсть 70%, подкладка — вискоза. Отправим в день заказа.', variants: coatVariants,
  specs: [{ label: 'Бренд', value: 'Другой' }, { label: 'Сезон', value: 'Демисезон' }] }); return d; };
items.splice(2, 0, coat);

const json = (res, data, status = 200) => { res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' }); res.end(JSON.stringify(data)); };
function safetyConv(id, after) {
  const t = now - 2 * H;
  const base = [{ id: 1, mine: true, body: 'Здравствуйте! Ещё продаёте?', createdAt: t, read: true },
    { id: 2, mine: false, body: 'Да, продаю. Оплатите доставку здесь, курьер привезёт завтра: sdek-oplata.ru/89990', links: ['sdek-oplata.ru/89990'], createdAt: t + 3 * 60000,
      risk: { k: 'link', text: 'Ссылка ведёт на другой сайт. Не вводите там данные карты и коды из СМС — так крадут деньги. Оплата «по ссылке» от продавца — частая уловка.' } }];
  const more = {
    3: [{ id: 3, mine: false, body: 'Нужна предоплата 50%, иначе не отправлю', createdAt: t + 4 * 60000, risk: { k: 'prepay', text: 'Просят деньги заранее? Безопаснее платить при встрече, когда увидите и проверите товар.' } }],
    4: [{ id: 3, mine: true, kind: 'sys', body: 'Вы позвали поддержку', note: 'Причина: похоже на обман', createdAt: t + 5 * 60000 },
      { id: 4, mine: true, body: 'Подождите, я позвал поддержку Торганы, пусть посмотрят', createdAt: t + 5 * 60000 + 9000, read: true },
      { id: 5, mine: false, kind: 'sys', support: true, body: 'Поддержка Торганы подключилась', createdAt: t + 10 * 60000 },
      { id: 6, mine: false, support: true, body: 'Здравствуйте! Это поддержка Торганы. Ссылка ведёт на поддельную страницу оплаты — не переходите по ней. Мы никогда не просим оплату по ссылке в чате.', createdAt: t + 11 * 60000 }],
    5: [{ id: 3, mine: false, support: true, body: 'Аккаунт продавца заблокирован. Если уже ввели данные карты — сразу позвоните в банк.', createdAt: t + 12 * 60000 },
      { id: 4, mine: false, kind: 'sys', support: true, body: 'Сергей заблокирован модератором. Писать в этот чат больше нельзя.', createdAt: t + 12 * 60000 + 5000 }]
  }[id];
  return { conversation: { id, role: 'buyer' }, deal: null, listing: { id: 2, title: items[1].title, price: items[1].price, priceUnit: '', status: 'active', bargain: true, photo: items[1].photo, city: 'Москва' },
    other: { id: 9, name: 'Сергей', avatar: null }, block: null, offers: [], readUpTo: 4, typing: false,
    safety: { help: id === 4 ? 'in' : null, closed: id === 5 ? 'Сергей заблокирован модератором. Писать в этот чат больше нельзя.' : null },
    messages: [...base, ...more].filter((x) => x.id > after) };
}

http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x');
  const p = u.pathname;
  if (!p.startsWith('/demo/')) console.log(new Date().toISOString().slice(11, 23), req.method, req.url);
  if (p.startsWith('/demo/')) { const f = path.join(DIR, path.basename(p)); if (fs.existsSync(f)) { res.writeHead(200, { 'Content-Type': 'image/jpeg' }); return fs.createReadStream(f).pipe(res); } }
  if (p === '/api/config') return json(res, config);
  // Видео в подаче («/new#sheet-trimmed»): принимаем как настоящий сервер, сам файл не храним.
  if (p === '/api/videos') return json(res, { file: 'clip.mov', chunk: 8388608 });
  if (p.startsWith('/api/videos/')) { let n = 0; req.on('data', (d) => { n += d.length; }); req.on('end', () => json(res, { received: n, ready: true, url: '/demo/long.mp4', duration: 32 })); return; }
  // Проверка входа и регистрации (AUTH_FLOW=1, UI-тест AuthFlowTests): как на сервере — без куки tg_sid никто не вошёл;
  // регистрация и вход неподтверждённой почтой просят код из письма (здесь он всегда 123456), код и вход паролем ставят куку.
  if (process.env.AUTH_FLOW) {
    const sid = (/(?:^|;\s*)tg_sid=([^;]+)/.exec(req.headers.cookie || '') || [])[1];
    const users = global.authUsers || (global.authUsers = { 'ivan@example.com': { id: 1, name: 'Иван Тестов', email: 'ivan@example.com', password: 'Password123', verified: true } });
    const read = (fn) => { let b = ''; req.on('data', (d) => { b += d; }); req.on('end', () => fn(JSON.parse(b || '{}'))); };
    const enter = (u) => { res.setHeader('Set-Cookie', `tg_sid=s-${u.id}; Path=/; HttpOnly; SameSite=Lax; Max-Age=2592000`); return json(res, { user: { ...me, id: u.id, name: u.name, email: u.email } }); };
    const who = sid && Object.values(users).find((u) => `s-${u.id}` === sid && u.verified);
    if (p === '/api/me' && who) console.log(`ВОШЁЛ ${who.email}`); // этого ждёт шаг «Вход и регистрация» (ios.yml)
    if (p === '/api/me') return json(res, { user: who ? { ...me, id: who.id, name: who.name, email: who.email } : null, unread: 0, notices: 0, fresh: { price: 0, follow: 0 } });
    if (p === '/api/auth/register') return read((b) => { if (users[b.email] && users[b.email].verified) { res.writeHead(409, { 'Content-Type': 'application/json' }); return res.end(JSON.stringify({ error: 'Этот email уже зарегистрирован' })); } users[b.email] = { id: 100 + Object.keys(users).length, name: b.name, email: b.email, password: b.password, verified: false }; json(res, { needCode: true, email: b.email }); });
    // Новый порядок (сайт 1.141.0): почта → код → ключ → имя и пароль.
    if (p === '/api/auth/start') return read((b) => json(res, users[b.email] && users[b.email].verified ? { exists: true, email: b.email } : { needCode: true, email: b.email, wait: 60 }));
    if (p === '/api/auth/start/code') return read((b) => { if (b.code !== '123456') { res.writeHead(400, { 'Content-Type': 'application/json' }); return res.end(JSON.stringify({ error: 'Неверный код — проверьте цифры' })); } json(res, { ticket: `t:${b.email}`, name: '' }); });
    if (p === '/api/auth/finish') return read((b) => { const email = String(b.ticket || '').slice(2); if (!email || !b.name || !b.consent) { res.writeHead(410, { 'Content-Type': 'application/json' }); return res.end(JSON.stringify({ error: 'Начните заново' })); } users[email] = { id: 100 + Object.keys(users).length, name: b.name, email, password: b.password, verified: true }; enter(users[email]); });
    if (p === '/api/auth/code') return read((b) => { const u = users[b.email]; if (!u || b.code !== '123456') { res.writeHead(400, { 'Content-Type': 'application/json' }); return res.end(JSON.stringify({ error: 'Неверный код — проверьте цифры' })); } u.verified = true; enter(u); });
    if (p === '/api/auth/login') return read((b) => { const u = users[b.email]; if (!u || u.password !== b.password) { res.writeHead(401, { 'Content-Type': 'application/json' }); return res.end(JSON.stringify({ error: 'Неверный email или пароль' })); } if (!u.verified) return json(res, { needCode: true, email: u.email }); enter(u); });
    if (p === '/api/auth/code/resend') return json(res, { ok: true, wait: 60 });
  }
  // Название из характеристик (сайт 1.71.0): у одежды — «Что именно · бренд · размер», «СРОЧНО» — вычищено; остальное — пример телефона.
  if (p === '/api/listings/title') {
    let b = ''; req.on('data', (d) => { b += d; });
    return req.on('end', () => {
      const a = (JSON.parse(b || '{}').attrs) || {};
      if (!a.what) return json(res, { title: 'iPhone 15 Pro\u00a0· 256 ГБ', removed: [] });
      if (a.furnType) return json(res, { title: `${a.furnType} ${a.what}${a.material ? `\u00a0· ${a.material.toLowerCase()}` : ''}`, removed: [] });
      const cut = /СРОЧНО/i.test(a.what) ? ['СРОЧНО'] : [];
      const what = a.what.replace(/СРОЧНО!*/i, '').trim();
      const parts = [what[0].toUpperCase() + what.slice(1), a.brand && a.brand !== 'Другой' ? a.brand : '', a.size || ''].filter(Boolean);
      json(res, { title: parts.join('\u00a0· '), removed: cut });
    });
  }
  // «Для бизнеса»: тариф «Магазин», витрина заполнена на 4 из 6, ИП ещё не проверен.
  // Снимки «без тарифа» (#noplan): CI кладёт /tmp/demo-noplan на время запуска.
  // 1.1 (тарифы 2.0): «Магазин Про» с автопродлением, бюджет на продвижение, сотрудники, приглашение в чужой магазин.
  if (p === '/api/my/business') return json(res, { plan: fs.existsSync('/tmp/demo-noplan') ? null : { id: 'pro', name: 'Магазин Про', until: now + 31 * 24 * H, trial: false }, biz: null,
    prices: { shop: { 1: 490, 3: 1290, 12: 4490 }, pro: { 1: 1490, 3: 3990, 12: 13990 }, proDiscount: 30, proBudget: 500, autoDiscount: 10 },
    auto: fs.existsSync('/tmp/demo-noplan') ? { on: false } : { on: true, plan: 'pro', months: 1, amount: 1341, method: 'Карта *4417', next: now + 31 * 24 * H },
    budget: fs.existsSync('/tmp/demo-noplan') ? null : { total: 500, spent: 198, left: 302, renews: now + 31 * 24 * H, items: [{ id: 'b1', title: 'Продвижение «Всё в одном» на 7 дней', amount: 129, at: now - 2 * 24 * H }, { id: 'b2', title: 'Продвижение объявления на 3 дн. на Торгане', amount: 69, at: now - 24 * H }] },
    tools: { staff: 1, invited: 1, staffMax: 3, autoReply: true },
    invites: fs.existsSync('/tmp/demo-noplan') ? [{ id: 7, status: 'invited', shop: { id: 4, name: 'Электроника у метро', avatar: null } }] : [],
    shop: { official: false, cover: '/demo/x-shop.jpg', about: 'Оригинальная техника Apple с гарантией. Доставка по России, самовывоз у метро.', hours: '10:00–21:00', address: 'Москва, Тверская, 12', site: '', delivery: '' },
    pinned: [], promotions: [{ id: 1, listingId: 2, title: 'iPhone 15 Pro · 256 ГБ', status: 'active', endsAt: now + 6 * 24 * H, shows: 3120, clicks: 94, note: '' }],
    payments: [{ id: '2c0f6a3e-000f-5000-9000-1b6d2f3a4c5e', title: 'Продвижение объявления на 7 дн. на Торгане', amount: 199, status: 'succeeded', method: 'Банковская карта', refunded: 0, createdAt: now - 24 * H },
      { id: '2c0f5b1d-000f-5000-8000-19e7c4a2b310', title: 'Тариф «Магазин» на Торгане, 1 мес. (30 дней)', amount: 490, status: 'succeeded', method: 'СБП', refunded: 0, createdAt: now - 13 * 24 * H }] });
  if (p === '/api/me/trademark') return json(res, { trademark: null, code: 'TG-4F2A9C', letter: 'Подтверждаю, что аккаунт ivan@example.com на сайте torgana.ru принадлежит ______ …\nКод заявки: TG-4F2A9C', docs: [], kinds: { cert: 'Свидетельство или выписка из реестра', letter: 'Письмо-подтверждение с кодом', power: 'Доверенность' } });
  if (p === '/api/my/staff') return json(res, { max: 3, items: [{ id: 1, status: 'active', lastAt: now - 0.1 * H, user: { id: 7, name: 'Анна Кравец', email: 'anna.kravets@mail.ru', avatar: null } }, { id: 2, status: 'invited', lastAt: null, user: { id: 8, name: 'Игорь Лебедев', email: 'igor.lebedev@yandex.ru', avatar: null } }] });
  if (p === '/api/my/autoreply') return json(res, { on: true, text: 'Здравствуйте! Мы ответим утром, с 9:00. Пока можно посмотреть все товары на витрине.', hours: [[540, 1200], [540, 1200], [540, 1200], [540, 1200], [540, 1200], [600, 1080], null], tz: 'Europe/Moscow',
    zones: { 'Europe/Kaliningrad': 'Калининград (МСК−1)', 'Europe/Moscow': 'Москва (МСК)', 'Europe/Samara': 'Самара (МСК+1)', 'Asia/Yekaterinburg': 'Екатеринбург (МСК+2)' }, allowed: true });
  if (p === '/api/my/replies') return json(res, { items: ['Да, товар в наличии. Можно забрать сегодня до 20:00.', 'Отправляем СДЭК и Почтой по всей России.', 'Мы на Тверской, 12. Работаем пн–пт с 9 до 20.', 'При самовывозе — скидка 5%.'], max: 30, custom: true });
  if (p === '/api/my/shop/stats') { const n = Number(u.searchParams.get('days') || 30); return json(res, { period: n, totals: { impressions: 18400, views: 1240, favs: 41 }, prev: { impressions: 15100, views: 1410, favs: 38 },
    funnel: { impressions: 48210, views: 6930, chats: 412, deals: 57 },
    daily: Array.from({ length: n }, (_, i) => ({ day: new Date(now - (n - 1 - i) * 24 * H).toISOString().slice(0, 10), impressions: 500, views: 20 + Math.round(30 * Math.abs(Math.sin(i / 3))), favs: i % 4 ? 0 : 1 })), active: 6, favNow: 87,
    sources: { search: 520, home: 310, category: 190, ad: 60, external: 110, other: 50 },
    listings: items.slice(0, 5).map((x, i) => ({ id: x.id, title: x.title, photo: x.photo, views: 412 - i * 60, favs: 31 - i * 4, impressions: 4000 })) }); }
  if (p === '/api/me') return json(res, { user: me, unread: 2, notices: 2, fresh: { price: 1, follow: 0 }, popup: { id: 5, title: 'С Новым годом!', image: '/demo/newyear.webp', button: 'Спасибо!',
    body: 'Пусть в 2027-м найдётся всё, что вы ищете, а лишнее быстро обретёт нового хозяина.\n\nСпасибо, что вы с Торганой.' } });
  // «Рядом» (сайт 1.128.0, lib/near.js): Казань и соседние города
  if (p === '/api/cities') return json(res, { cities: [...config.cities, 'Иннополис', 'Зеленодольск', 'Назрань', 'Магас'] });
  if (p === '/api/cities/center') return json(res, { at: { lat: 55.756, lng: 37.617 } });
  if (p === '/api/near/map') return json(res, { items: nearCards.map((c, i) => ({ id: c.id, ...nearSpots[i], title: c.title, price: c.price, priceUnit: '', photo: c.photo, place: c.metro ? `м. ${c.metro}` : c.city })), total: 8, shown: 8 });
  if (p === '/api/near') return json(res, nearPage);
  if (svcDemo(p, u, req, res, json)) return;
  if (p === '/api/listings') { const q = (u.searchParams.get('q') || '').toLowerCase(); const cat = u.searchParams.get('category'); const sb = u.searchParams.get('sub'); const list = items.filter((x) => (!sb || x.subcategory === sb) && (!u.searchParams.get('user') || x.seller.id === Number(u.searchParams.get('user')) || u.searchParams.get('user') === '4') && (!cat || x.category === cat) && (!q || q === 'а' || x.title.toLowerCase().includes(q))); return json(res, { items: list, total: list.length }); }
  // Числа на плитках подразделов (сайт 1.122.0)
  if (p === '/api/sections/tiles') { const c = u.searchParams.get('category'); const list = items.filter((x) => x.category === c);
    return json(res, { total: list.length, subs: ((config.subcategories || {})[c] || []).map((s) => ({ id: s.id, n: list.filter((x) => x.subcategory === s.id).length })) }); }
  let m = /^\/api\/listings\/(\d+)$/.exec(p);
  if (m && (m[1] === '9' || m[1] === '10')) return json(res, coatListing(m[1] === '10'));
  // Своё объявление с идущим продвижением и шторка «Почему снимаете?» (сайт 1.159.0): /l/43, /l/10 — с размерами.
  if (m && m[1] === '43') { const l = listing({ ...items[0], id: 43 }); return json(res, { listing: { ...l.listing, isOwner: true }, seller: { ...l.seller, id: 1 }, similar: [], promo: null, boost: [{ status: 'active', endsAt: now + 12 * 24 * H }] }); }
  m = /^\/api\/listings\/(\d+)\/(buyers|remove)$/.exec(p);
  if (m) return json(res, m[2] === 'buyers' ? { items: [{ conversationId: 1, id: 8, name: 'Олег', avatar: null, text: 'Отлично, буду через час', at: now - 2 * H, ready: true },
    { conversationId: 2, id: 9, name: 'Мария', avatar: null, text: 'Подскажите, ещё продаётся?', at: now - 26 * H, ready: false }, { conversationId: 3, id: 10, name: 'Тимур Ахметов', avatar: null, text: 'Торг возможен?', at: now - 50 * H, ready: false }] }
    : { ok: true, status: 'sold', sales: { total: 13, confirmed: 9 }, counted: m[1] !== '10', why: 'По объявлению никто не переписывался с вами в чате', asked: true });
  m = /^\/api\/listings\/(\d+)\/stock$/.exec(p);
  if (m && req.method === 'POST') {
    let b = ''; req.on('data', (d) => { b += d; });
    return req.on('end', () => { const q = JSON.parse(b || '{}'); const it = coatVariants.items.find((x) => x.color === q.color); const s = it && it.sizes.find((x) => x.v === q.size); if (s) s.out = !!q.out; json(res, { ok: true, price: 11900, variants: coatVariants }); });
  }
  m = /^\/api\/listings\/(\d+)$/.exec(p);
  if (m) { const c = items.find((x) => x.id === Number(m[1])) || items[0]; return json(res, listing(c)); }
  if (p === '/api/favorites') return json(res, { items: items.filter((x) => x.isFav) });
  if (p === '/api/my/style') { if (req.method === 'GET') return json(res, demoStyle); let b = ''; req.on('data', (d) => { b += d; }); return req.on('end', () => { Object.assign(demoStyle.worn, JSON.parse(b || '{}')); json(res, demoStyle); }); }
  if (p === '/api/conversations') return json(res, { items: convs, support: { lastBody: 'Здравствуйте, Анна! На втором фото виден номер телефона', updatedAt: now - 2 * H, lastMine: 0, unread: 1, state: 'answered' } });
  m = /^\/api\/conversations\/(\d+)$/.exec(p);
  if (m && m[1] === '2') { // 1.1: чат магазина — шаблоны над полем, автоответ и подпись сотрудника (видно только магазину)
    const after = Number(u.searchParams.get('after') || 0);
    const shopMsgs = [{ id: 1, mine: false, body: 'Здравствуйте! Есть в наличии?', createdAt: now - 3 * H, read: true },
      { id: 2, mine: true, auto: true, body: 'Здравствуйте! Мы ответим утром, с 9:00. Пока можно посмотреть все товары на витрине.', createdAt: now - 3 * H + 1000, read: true },
      { id: 3, mine: true, by: 'Анна Кравец', body: 'Да, товар в наличии. Можно забрать сегодня до 20:00 или заказать доставку.', createdAt: now - 1 * H, read: true },
      { id: 4, mine: false, body: 'А доставка в Казань сколько будет стоить?', createdAt: now - 0.5 * H, read: true }];
    return json(res, { conversation: { id: 2, role: 'seller' }, deal: null, listing: { id: 2, title: items[1].title, price: items[1].price, priceUnit: '', status: 'active', bargain: true, photo: items[1].photo, city: 'Москва' },
      other: { id: 6, name: 'Михаил', avatar: null }, block: null, offers: [], readUpTo: 3, typing: false, messages: shopMsgs.filter((x) => x.id > after) });
  }
  // 1.75.0: защита переписки — /messages/3 ссылка с предупреждением, /messages/4 поддержка в чате, /messages/5 чат закрыт
  if (m && ['3', '4', '5'].includes(m[1])) return json(res, safetyConv(Number(m[1]), Number(u.searchParams.get('after') || 0)));
  if (m) {
    const after = Number(u.searchParams.get('after') || 0);
    return json(res, { conversation: { id: 1, role: 'buyer' }, deal: { role: 'buyer', mine: 'yes', other: true, confirmed: true, ready: true, reasons: ['Товар не как на фото', 'Другое'], issue: null, canIssue: true, review: reviewState }, listing: { id: 2, title: items[1].title, price: items[1].price, priceUnit: '', status: 'active', bargain: true, photo: items[1].photo, city: 'Москва' },
      other: { id: 2, name: 'Анна Смирнова', avatar: null, rep: annaRep, style: annaStyle }, block: null, offers: [{ id: 1, price: 85000, listingPrice: 89990, status: 'pending', bySeller: false, parentId: null, createdAt: now - 1.5 * H }],
      readUpTo: 3, typing: true, messages: msgs.filter((x) => x.id > after) });
  }
  m = /^\/api\/users\/(\d+)\/reviews$/.exec(p);
  if (m) return json(res, { summary: reviewSummary, items: (u.searchParams.get('f') === 'low' ? reviewsList.filter((x) => x.stars <= 4) : reviewsList), more: false });
  if (p === '/api/my/reviews') return json(res, { summary: { avg: 4.9, n: 8, dist: [0, 0, 0, 1, 7], tags: [{ tag: 'Вежливый', n: 5 }, { tag: 'Всё как на фото', n: 4 }], withText: 5, low: 1 }, reset: null,
    items: reviewsList.slice(1, 3).map((x, i) => ({ ...x, reply: i === 0 ? x.reply : null, myReply: null, canReply: i !== 0 })) });
  if (p === '/api/my/review-ask') return json(res, { ask: { conversationId: 1, title: items[1].title, seller: { id: 2, name: 'Анна Смирнова', avatar: null } } });
  m = /^\/api\/users\/(\d+)$/.exec(p);
  if (m && m[1] === '3') return json(res, { user: { id: 3, name: 'Торгана', avatar: null, sales: { total: 148, confirmed: 97 }, activeCount: 0, emailVerified: true, rep: { deals: 0, tags: [], rating: { avg: null, n: 0 } }, badges: { official: true }, followers: 0, following: false, block: null,
    shop: { official: true, name: 'Торгана', cover: '/demo/cover-wide.jpg', about: 'Официальный аккаунт Торганы — площадки объявлений по всей России. Найдётся всё — и все.\n\nРазмещать объявления — бесплатно и без лимитов, для частных лиц и для компаний. Каждое объявление проверяет модератор, а после сделки покупатель оставляет отзыв о продавце.\n\nЕсть вопрос или что-то пошло не так — напишите в «Поддержку Торганы» в «Сообщениях»: отвечают люди, а не бот.' } }, sections: [], pinned: [] });
  // свой профиль (/u/1) — с именем демо-пользователя, остальные — продавец Анна
  // /u/4 — магазин с витриной: закреплённые, разделы, «О магазине»
  if (m && m[1] === '4') return json(res, { user: { id: 4, name: 'Электроника у метро', avatar: null, sales: { total: 148, confirmed: 97 }, activeCount: 8, emailVerified: true,
    rep: { deals: 41, complaints: 0, regulars: 12, reply: { time: 'hour' }, rating: { avg: 4.9, n: 37 }, tags: [{ tag: 'Всё как на фото', n: 18 }, { tag: 'Хорошо упаковал', n: 11 }] },
    badges: { shop: true }, followers: 120, following: true, block: null, demo: false,
    shop: { name: 'Электроника у метро', cover: '/demo/x-shop.jpg', about: 'Смартфоны, ноутбуки и аксессуары с гарантией 90 дней. Проверяем каждое устройство перед продажей.', hours: '10:00–21:00 без выходных', address: 'Москва, Тверская, 12', delivery: 'По Москве — в день заказа', site: 'https://example.com', official: false, plan: 'pro', pins: [2, 7] } },
    sections: [{ sub: 'phones', name: 'Телефоны', n: 5 }, { category: 'electronics', name: 'Электроника', n: 3 }], pinned: [items[1], items[6]].map((x) => ({ ...x, seller: null })) });
  if (m) return json(res, { user: { ...listing(items[0]).seller, id: Number(m[1]), ...(m[1] === '2' ? { style: annaStyle, awards: { got: ['start', 'ribbon', 'mount', 'laurel', 'stars', 'leaves', 'hearts'], of: 12 } } : {}), ...(m[1] === '1' ? { name: me.name, badges: me.badges } : {}), emailVerified: true, block: m[1] === '5' ? 'me' : null }, sections: [], pinned: [] });
  m = /^\/api\/pages\/([a-z]+)$/.exec(p);
  if (m) return json(res, { title: { rules: 'Правила площадки', terms: 'Пользовательское соглашение', privacy: 'Политика конфиденциальности', consent: 'Согласие на обработку данных', contacts: 'Реквизиты и контакты' }[m[1]] || 'Документ',
    lead: 'Продаём настоящие вещи, общаемся в чате Торганы, каждое объявление проверяет модератор.',
    brief: [['check', 'Одно объявление — одна вещь', 'Свои фото, честная цена в рублях и подходящая категория.'], ['ban', 'Без контактов в тексте', 'Телефоны и ссылки нельзя ни в тексте, ни на фото — для связи есть чат.'],
      ['shield', 'Проверка модератором', 'Обычно несколько часов. Если откажем — напишем почему.'], ['reply', 'Не согласны — апелляция', 'Её рассмотрит человек, а не автомат.']],
    html: `<p class="muted">Редакция от 27 ноября 2026 года.</p>
<p>Правила действуют для всех объявлений на Торгане. Подробнее об ответственности сторон — в <a href="/page/terms">Пользовательском соглашении</a>.</p>
<h2>1. Общие требования</h2>
<ul><li><strong>Одно объявление — одна вещь</strong> или услуга; фото — свои, без чужих водяных знаков.</li><li>Цена — в рублях, за то, что на фото.</li><li>Контакты — только в чате Торганы: телефоны и ссылки в тексте и на фото запрещены.</li></ul>
<h2>Запрещено размещать</h2>
<p>Нельзя размещать товары и услуги, оборот которых запрещён законодательством Российской Федерации. В частности:</p>
<ol class="rules-list"><li><strong>Оружие и боеприпасы:</strong> огнестрельное, холодное и пневматическое оружие, патроны.<br><span class="muted">Основание: ФЗ «Об оружии».</span></li><li><strong>Лекарства:</strong> рецептурные препараты и БАДы с медицинскими обещаниями.<br><span class="muted">Основание: ФЗ «Об обращении лекарственных средств».</span></li></ol>
<h2>Как работает проверка</h2>
<ul><li>Каждое новое объявление и каждая правка публикуются после проверки модератором.</li><li>Не согласны с решением — подайте апелляцию в личном кабинете. Её рассмотрит человек.</li></ul>
<h2>Реквизиты</h2>
<div class="req">
<span>Наименование</span><b>ИП Албаков</b>
<span>Email для обращений</span><b><a href="mailto:support@torgana.ru">support@torgana.ru</a></b>
</div>` });
  // Поддержка (сайт 1.152.0): у каждого вопроса свой чат и номер. /messages/support?t=1 — закрыт, 2 — есть ответ, 3 — открыт, ?new=1 — чистый лист, ?list=1 — архив.
  const sq = (id, state, text, extra = {}) => ({ id, no: 1000 + id, name: 'Вопрос', state, text, closesAt: null, closedAt: null, why: '', about: null, at: now, unread: 0, ...extra });
  const asks = [sq(3, 'waiting', 'Покупатель прислал странную ссылку на оплату'),
    sq(2, 'answered', 'Почему отклонили объявление?', { closesAt: now + 48 * H, unread: 1, about: { ref: 'l1', kind: 'listing', title: 'Горный велосипед, рама M', sub: '34 000 ₽', photo: '/demo/x2-1.jpg', url: '/l/1' } }),
    sq(1, 'closed', 'Не приходит письмо с кодом', { closedAt: now - 72 * H, why: 'quiet' })];
  if (p === '/api/support/questions') return json(res, { items: asks });
  if (p === '/api/support/hint') { const t = u.searchParams.get('q') || ''; return json(res, { faq: /отклон/.test(t) ? [['Почему отклонили объявление?', 'Причина видна в профиле, в разделе «На исправлении». Исправьте объявление или подайте апелляцию.']] : [], topic: /ссылк|обман/.test(t) ? 'fraud' : 'other', about: u.searchParams.get('about') ? asks[1].about : undefined }); }
  if (p === '/api/support') {
    const m = (id, mine, body, ago) => ({ id, mine, body, createdAt: now - ago * 60000, read: true, staff: !mine });
    const all = { 1: [m(1, true, 'Не приходит письмо с кодом', 8640), m(2, false, 'Письмо вернулось: в адресе опечатка. Поправьте почту в «Настройках», и код придёт.', 8600)],
      2: [m(3, true, 'Почему отклонили объявление?', 1300), m(4, false, 'Здравствуйте, Анна! На втором фото виден номер телефона. Замените это фото и отправьте объявление снова.', 1240)],
      3: [m(5, true, 'Покупатель прислал странную ссылку на оплату', 60)] };
    const t = Number(u.searchParams.get('t')) || 0; const after = Number(u.searchParams.get('after') || 0);
    return json(res, { messages: (all[t] || []).filter((x) => x.id > after), question: asks.find((x) => x.id === t) });
  }
  // Человек без аккаунта: код не пришёл — пишет в поддержку с экрана, где вводят код (сайт 1.141.0).
  if (p === '/api/guest/support') return json(res, { unread: 0, messages: [{ id: 1, mine: true, body: 'Не приходит код', createdAt: now - 9 * 60000, read: true },
    { id: 2, mine: false, staff: true, body: 'Здравствуйте, Анна! Отправили новый код. Посмотрите и в папке «Спам» — письмо от Торганы.', createdAt: now - 4 * 60000, read: true }] });
  // «Мои объявления»: все статусы — опубликованное (закреплено, с рекламой), запланированное, на проверке, отклонённое, проданное, снятое по сроку.
  if (p === '/api/my/listings') return json(res, { items: [
    { ...items[0], status: 'active', views: 1284, favCount: 31, createdAt: now - 9 * 24 * H, expiresAt: now + 21 * 24 * H, autoRenew: true, promo: { status: 'active', endsAt: now + 4 * 24 * H } },
    { ...items[1], status: 'active', views: 412, favCount: 9, createdAt: now - 3 * 24 * H, expiresAt: now + 27 * 24 * H, autoRenew: false },
    { ...items[2], status: 'scheduled', views: 0, favCount: 0, publishAt: now + 20 * H },
    { ...items[3], status: 'pending', views: 0, favCount: 0, flags: '', review: { median: 2 * H, place: 3, night: false } },
    { ...items[6], status: 'rejected', views: 0, favCount: 0, rejectReason: 'На фото — контакты продавца. Уберите телефон с фото и сохраните объявление', appealAt: null, appealReply: null },
    { ...items[4], status: 'archived', views: 31, favCount: 1, createdAt: now - 17 * 24 * H, renewAt: now - 10 * 24 * H, expiresAt: now + 13 * 24 * H, updatedAt: now - 24 * H },
    { ...items[5], status: 'sold', views: 96, favCount: 4, createdAt: now - 21 * 24 * H, renewAt: now - 14 * 24 * H, expiresAt: now + 9 * 24 * H, updatedAt: now - 12 * 24 * H },
    { ...items[7], status: 'archived', views: 57, favCount: 2, createdAt: now - 32 * 24 * H, renewAt: now - 25 * 24 * H, expiresAt: now - 2 * 24 * H, updatedAt: now - 2 * 24 * H }
  ] });
  // 2.3: «Черновики» — заполнен почти, наполовину и только раздел.
  if (p === '/api/my/drafts') return json(res, { items: [
    { id: 1, title: 'Диван Икеа Экторп, трёхместный', section: 'Мебель и интерьер', photo: '/demo/x3-1.jpg', price: null, priceUnit: '', negotiable: false, step: 3, filled: 3, steps: 5, left: ['цена и описание'], updatedAt: now - H, expiresAt: now + 30 * 24 * H - H },
    { id: 2, title: 'Смартфон Apple iPhone 15 Pro', section: 'Телефоны', photo: '/demo/x1-1.jpg', price: 89990, priceUnit: '', negotiable: false, step: 4, filled: 4, steps: 5, left: [], updatedAt: now - 26 * H, expiresAt: now + 29 * 24 * H },
    { id: 3, title: '', section: 'Велосипеды', photo: null, price: null, priceUnit: '', negotiable: false, step: 1, filled: 1, steps: 5, left: ['фото', 'характеристики', 'цена и описание'], updatedAt: now - 8 * 24 * H, expiresAt: now + 22 * 24 * H }
  ] });
  m = /^\/api\/my\/listings\/(\d+)\/stats$/.exec(p);
  if (m) { const n = Number(u.searchParams.get('days') || 30) || 45; const c = items.find((x) => x.id === Number(m[1])) || items[0];
    const day = (i) => new Date(now - (n - 1 - i) * 24 * H).toISOString().slice(0, 10);
    const daily = Array.from({ length: n }, (_, i) => ({ day: day(i), impressions: 180 + i * 4, views: 8 + Math.round(14 * Math.abs(Math.sin(i / 2.6))) + (i === n - 1 ? 6 : 0), favs: i % 6 === 2 ? 1 : 0 }));
    const sum = (k) => daily.reduce((a, d) => a + d[k], 0);
    return json(res, { listing: { id: c.id, title: c.title, price: c.price, priceUnit: c.priceUnit, status: 'active', createdAt: c.createdAt, photo: c.photo, viewsAll: 1284 },
      period: Number(u.searchParams.get('days') || 30), totals: { impressions: sum('impressions'), views: sum('views'), favs: sum('favs') },
      prev: u.searchParams.get('days') === '0' ? null : { impressions: Math.round(sum('impressions') * 0.82), views: Math.round(sum('views') * 1.1), favs: sum('favs') },
      today: daily[n - 1], daily, sources: { search: 210, home: 140, category: 64, external: 22, other: 9, ad: 0 }, favNow: 31,
      tip: 'Переходов из поиска больше всего — добавьте в название модель и размер: так объявление найдут точнее.' }); }
  if (p === '/api/my/following') return json(res, { sellers: [
    { id: 2, name: 'Анна Смирнова', avatar: null, active: 6, fresh: 2, since: now - 40 * 24 * H, shop: false },
    { id: 4, name: 'Электроника у метро', avatar: null, active: 48, fresh: 0, since: now - 10 * 24 * H, shop: true }
  ], items: items.slice(0, 4).map((x) => ({ ...x, fresh: x.id < 3 })) });
  // 1.77.0: «Мои сделки» — засчитана, повторная, новый покупатель, не засчитана, снята, на проверке
  if (p === '/api/my/deals') {
    const deal = (id, title, buyer, d, status, reason = '', extra = {}) => ({ id, conversationId: id, title, at: now - d * 24 * H, buyer: { id: 10 + id, name: buyer }, status, reason, repeat: false, newBuyer: false, ...extra });
    return json(res, { counts: { all: 7, counted: 3, off: 3, review: 1 }, items: [
      deal(1, 'Юбка плиссе', 'Мария К.', 0, 'counted'), deal(2, 'Брюки палаццо', 'Мария К.', 2, 'counted', '', { repeat: true }),
      deal(3, 'Свитер вязаный', 'Алина', 3, 'counted', '', { newBuyer: true }), deal(4, 'Рубашка льняная', 'Ольга', 6, 'off', 'Объявление висело меньше 48 часов до первого сообщения'),
      deal(5, 'Худи оверсайз', 'Денис', 8, 'review', 'Покупатель заходил из той же сети, что и вы — модератор проверит, обычно за день'),
      deal(6, 'Платье миди', 'Ирина', 10, 'removed', 'Аккаунт покупателя удалён — сделка снята из уровня'), deal(7, 'Плед', 'Пётр', 12, 'off', 'По этому объявлению уже засчитана сделка')] });
  }
  if (p === '/api/my/trades') return json(res, { rep: { deals: 6, total: 6, complaints: 0, regulars: 1, reply: { time: 'hours' }, rating: { avg: 4.9, n: 8 }, tags: [{ tag: 'Вежливый', n: 5 }] }, reset: null,
    against: [{ id: 3, title: 'Диван угловой, раскладной', reason: 'Не пришёл на встречу', status: 'open', reply: null, note: '', at: now - 30 * H, canReply: true }],
    mine: [{ id: 2, title: 'Куртка зимняя Columbia', reason: 'Товар не как на фото', status: 'dismissed', reply: null, note: 'Продавец показал фото товара до отправки', at: now - 9 * 24 * H, canReply: false }] });
  if (p === '/api/me/password/check') return json(res, { ok: true });
  if (p === '/api/me/erase') return json(res, { ok: true, deleteAt: Date.now() + 30 * 24 * H });
  if (p === '/api/auth/reset') return json(res, { valid: true });
  const news = [{ id: 2, title: 'Разделы с объёмными картинками', body: 'Выбирать раздел стало проще: у каждого своя картинка.', image: '/uploads/cover-wide.jpg', at: now - 3 * 24 * H },
    { id: 1, title: 'Отзывы о продавцах', body: 'После сделки покупатель может оценить продавца и написать, что понравилось.', image: '', at: now - 9 * 24 * H }];
  if (p === '/api/news') return json(res, { items: [{ id: 18, title: 'С Новым годом!', body: 'Пусть в 2027-м найдётся всё, что вы ищете, а лишнее быстро обретёт нового хозяина. Спасибо, что вы с Торганой.', image: '/demo/newyear.webp', at: now - 5 * 60000 }, ...news], fresh: 0 });
  if (p === '/api/admin/news') return json(res, { items: news });
  if (p === '/api/admin/stats') return json(res, { pending: 4, reports: 2, support: 1, appeals: 0, biz: 0, rep: 0, chats: 0, inbox: 7, nodocs: 0, declined: 2 });
  // Модерация в приложении (1.5): пульт «Ждут решения», «Люди», карточка пользователя — для снимков.
  {
    const who = (id, name) => ({ id, name, avatar: null });
    const ali = (id, title, extra = {}) => ({ id, title, price: 12000 + id * 1500, priceUnit: null, city: 'Москва', category: 'electronics', status: 'pending', photo: `/demo/x${(id % 6) + 1}-1.jpg`,
      user: { id: 2, name: 'Мария К.', email: 'maria@example.com', blocked: false }, updatedAt: now - id * H, checks: [], ...extra });
    if (p === '/api/admin/chats') return json(res, { cases: [{ id: 1, kind: 'help', status: 'open', at: now - 2 * H, listing: 'Диван угловой, раскладной', author: who(3, 'Анна'), target: who(4, 'Олег'), conversationId: 12 }] });
    if (p === '/api/admin/tiles') return json(res, { listings: { active: 1284, today: 46, week: [31, 38, 29, 44, 35, 52, 46] }, users: { total: 5210, today: 21 },
      mail: { on: true, week: [38, 44, 31, 52, 40, 57, 63], month: 1386, queued: 0, failed: 0 }, backup: { at: new Date(new Date().setHours(4, 0, 0, 0)).getTime(), fresh: true }, site: { version: '1.159.0', trouble: '' },
      news: { next: { title: 'С Новым годом!', at: new Date(new Date().setHours(24, 0, 0, 0)).getTime() }, last: null }, log: { today: 17, who: [] }, push: { iphone: 'paused', mine: 'hourly' }, money: { on: true, month: 18 },
      sales: salesDemo, seo: { yandex: true, metrika: true }, demo: 50, checks: [['mail', true], ['backup', true], ['apns', false, 'push на паузе'], ['payments', true], ['seo', true], ['site', true]].map(([key, ok, text]) => ({ key, ok, text: text || '' })) });
    if (p === '/api/admin/sales') return json(res, { ...salesDemo, weeks: [28, 21, 14, 7].map((d, i) => ({ n: [9, 14, 11, 18][i], from: now - d * 24 * H })), median: 6, off: { nobody: 7, young: 4, denied: 2 }, suspects: [],
      texts: [{ text: 'Сначала отремонтирую', title: 'Зеркало настенное', at: now - 20 * H }, { text: 'Уезжаю в отпуск', title: 'Велосипед городской', at: now - 3 * 24 * H }] });
    if (p === '/api/admin/search') return json(res, { threads: [], users: [{ id: 2, name: 'Велосипеды Казань', avatar: null, email: 'velo@example.com', blocked: false, active: 14 }],
      listings: [items[0], { ...items[0], id: 88, title: 'Велосипед детский', price: 7500 }].map((x) => ({ id: x.id, title: x.title, price: x.price, priceUnit: '', status: 'active', rejectFinal: false, seller: 'Анна', photo: x.photo })) });
    if (/^\/api\/admin\/sales\/\d+$/.test(p)) { global.salesDone = true; return json(res, { ok: true }); }
    if (p === '/api/admin/trades') return json(res, { sales: global.salesDone ? [] : [{ id: 1, at: now - 40 * 60000, why: 'denied', whyText: 'Покупатели отвечают, что сделки не было', seller: who(12, 'Виктор'), total: 11, confirmed: 1, month: 9 }], issues: [{ id: 2, at: now - 5 * H, reason: 'Не пришёл на встречу', author: who(5, 'Ирина'), target: who(6, 'Денис'), targetRole: 'seller', title: 'Велосипед горный', text: 'Договорились на 18:00, продавец не пришёл', reply: null, conversationId: 14 }],
      deals: [{ id: 3, at: now - 20 * H, title: 'Худи оверсайз', seller: who(7, 'Ольга'), buyer: who(8, 'Пётр'), conversationId: 15, flagText: 'Покупатель и продавец из одной сети' }],
      reviews: [{ id: 5, part: 'review', stars: 2, tags: ['Опоздал или не пришёл'], text: 'Опоздала на час и не предупредила. Позвоните 8 900 000-00-00 — расскажу подробнее.', reply: '', at: now - 3 * H, author: who(11, 'Марина'), seller: who(7, 'Ольга'), conversationId: 16 }] });
    const seenNow = { at: now, online: true, app: true };
    if (p === '/api/admin/support') return json(res, { counts: { waiting: 3, all: 4, closed: 0 }, work: 1, helped: { total: 4, yes: 3 }, oldest: now - 40 * 60000, items: [
      { id: 3, no: 1003, topic: 'Обман', hot: true, updatedAt: now - 90 * 60000, user: who(3, 'Мария'), lastBody: 'Покупатель прислал странную ссылку на оплату', waiting: true, waitSince: now - 90 * 60000, unread: 1, listings: 0, seen: seenNow },
      { id: 7, no: 1007, topic: 'Объявления', updatedAt: now - 3 * H, user: who(6, 'Денис'), lastBody: 'Разбираемся, скоро ответим', lastStaff: true, work: true, waitSince: now - 3 * H, listings: 1, seen: seenNow },
      { id: 4, no: 1004, topic: 'Тарифы и продвижение', updatedAt: now - 40 * 60000, user: who(9, 'Сергей'), pro: true, lastBody: 'Не могу добавить сотрудника в чаты', waiting: true, waitSince: now - 40 * 60000, unread: 1, listings: 6, seen: seenNow },
      { id: 5, no: 1005, topic: 'Объявления', updatedAt: now - 2 * H, user: who(2, 'Анна Смирнова'), lastBody: 'Анна, звонить не можем, но ответим здесь. Что ещё подсказать?', lastStaff: true, lastRead: true, closesAt: now + 70 * H, listings: 4, seen: seenNow },
      { id: 6, no: 1006, topic: 'Объявления', updatedAt: now - 5 * H, user: who(4, 'Олег Петров'), lastBody: 'Откройте объявление и нажмите «Изменить»', lastStaff: true, lastRead: false, closesAt: now + 66 * H, listings: 2, seen: { at: now - 26 * H, online: false, app: false } }] });
    // Обращение: удалённые модератором остаются у него с пометкой (28.12).
    if (/^\/api\/admin\/support\/\d+$/.test(p)) {
      const m = (id, staff, body, ago, extra = {}) => ({ id, mine: staff, staff, body, photo: null, createdAt: now - ago * 60000, read: true, ...extra });
      const all = [m(1, false, 'Здравствуйте! Почему отклонили диван?', 95), m(2, true, 'Здравствуйте! Такое объявление у вас уже есть, поэтому второе отклонили.', 90),
        m(3, false, 'Поняла. Мой номер 8 900 000-00-00, позвоните', 80, { removed: { at: now, readAt: null } }), m(4, true, 'Олег, ваш вопрос решён', 78, { read: false, removed: { at: now, readAt: null } }),
        m(5, true, 'Анна, звонить не можем, но ответим здесь. Вот правила о повторах', 76, { file: { url: '/demo/x2-2.jpg', name: 'Правила размещения.pdf', size: 245760 } }), m(6, false, '', 75, { photo: '/demo/x3-1.jpg' })];
      const after = Number(u.searchParams.get('after') || 0);
      return json(res, { thread: { id: 5, no: 1005, topic: 'Объявления', waiting: false, closed: false, waitSince: null, closesAt: now + 48 * H, about: { ref: 'l31', kind: 'listing', title: 'Диван трёхместный', sub: '27 500 ₽', photo: '/demo/x3-1.jpg', url: '/l/31', adminUrl: '/admin/l/31' }, seen: seenNow, reply: null }, gone: [3, 4], readUpTo: 5, messages: all.filter((x) => x.id > after),
        user: after ? undefined : { id: 2, name: 'Анна Смирнова', email: 'anna@mail.ru', emailVerified: true, phone: '', phoneVerified: false, avatar: '', since: now - 90 * 24 * H, city: 'Казань', blocked: false, rating: '★ 4,8 · 23 отзыва', deals: 34, plan: '', biz: '',
          listings: { total: 4, active: 1, pending: 0, rejected: 1, declined: 2, other: 0 }, last: [{ id: 31, title: 'Диван трёхместный', status: 'rejected', rejectFinal: true, reason: 'Повторное объявление', price: 27500, views: 0 }], complaints: 0, asks: 2, past: [{ id: 5, no: 1005, topic: 'Объявления', at: now, state: 'answered' }, { id: 2, no: 1002, topic: 'Обман', hot: true, at: now - 200 * H, state: 'closed' }] } });
    }
    if (p === '/api/admin/listings') {
      const st = u.searchParams.get('status');
      if (st === 'reports') return json(res, { items: [ali(21, 'iPhone 13, 128 ГБ', { reports: 2, status: 'active' })] });
      if (st === 'pending') return json(res, { items: [ali(23, 'Пневматический пистолет', { flags: 'оружие' }), ali(22, 'Кроссовки Nike Air Max', { checks: [{ kind: 'contacts', text: 'Телефон в тексте' }] })] });
      if (st === 'declined') return json(res, { items: [ali(31, 'Диван трёхместный', { status: 'rejected', rejectFinal: true, rejectReason: 'Повторное объявление' }), ali(32, 'Велосипед городской', { status: 'rejected', rejectFinal: true, rejectReason: 'Чужие фото или подделка' })] });
      return json(res, { items: [] });
    }
    // Проверка объявления «от и до» (/admin/l/:id): запрещённое, автопроверка, фото, поля, продавец, жалобы, история.
    const lm = p.match(/^\/api\/admin\/listings\/(\d+)$/);
    if (lm && +lm[1] === 40) return json(res, { listing: { id: 40, title: 'Лечебный массаж спины', description: 'Делаю лечебный массаж спины и шеи. Опыт 10 лет.', category: 'services', subcategory: null, price: 2500, priceUnit: 'час', city: 'Санкт-Петербург', metro: null, district: null, condition: '', delivery: false, status: 'pending', views: 0, createdAt: now - 2 * H, updatedAt: now - 2 * H, rejectReason: null, rejectFinal: false, appealText: null, appealAt: null, photos: [], favCount: 0, chats: 0, matches: [], checks: [], specs: [], variants: null, video: null, needDoc: fullNeed('pending') },
      seller: { id: 15, name: 'Марина Соколова', email: 'marina@example.com', phone: null, avatar: null, emailVerified: true, blocked: false, isAdmin: false, counts: { total: 2, active: 1, pending: 1, rejected: 0 }, reportsAgainst: 0 }, events: [], reports: [], next: null });
    if (lm) return json(res, {
      listing: { id: +lm[1], title: 'Пневматический пистолет', description: 'Продаю пневматический пистолет, почти не пользовался. Звоните 8 900 000-00-00.', category: 'hobby', subcategory: null,
        price: 9000, priceUnit: '', city: 'Казань', metro: null, district: null, condition: 'used', delivery: false, status: 'pending', views: 12, createdAt: now - 5 * H, updatedAt: now - 2 * H,
        rejectReason: null, rejectFinal: false, appealText: null, appealAt: null, photos: ['/demo/x3-1.jpg', '/demo/x3-2.jpg', '/demo/x3-3.jpg', '/demo/x4-1.jpg'], favCount: 1, chats: 0,
        matches: [{ title: 'Оружие и боеприпасы', words: ['пистолет'] }], checks: [{ kind: 'contacts', text: 'Телефон в описании', ref: null }], specs: [{ label: 'Состояние', value: 'Б/у' }], variants: null, video: null },
      seller: { id: 2, name: 'Мария Кузнецова', email: 'maria@example.com', phone: '+7 900 000-00-00', avatar: null, emailVerified: true, blocked: false, isAdmin: false,
        counts: { total: 14, active: 9, pending: 1, rejected: 2 }, reportsAgainst: 1 },
      events: [{ id: 1, kind: 'created', at: now - 5 * H, actor: { id: 2, name: 'Мария Кузнецова', isAdmin: false }, data: { flags: 'оружие' } },
        { id: 2, kind: 'edited', at: now - 2 * H, actor: { id: 2, name: 'Мария Кузнецова', isAdmin: false }, data: { changes: { price: [10000, 9000] } } }],
      reports: [{ id: 7, reason: 'Запрещённый товар', text: 'Похоже на оружие', at: now - 3 * H, user: { id: 5, name: 'Ирина', isAdmin: false }, resolvedAt: null, resolution: null }],
      next: 22 });
    // 1.6: остальная модерация — статистика, деньги, уведомления, журнал.
    if (p === '/api/admin/dashboard') return json(res, { speed: { median: 42 * 60000, avg: 75 * 60000, count: 38 }, totals: { active: 1284, users: 5210, blocked: 7 }, today: { listings: 46, approved: 39, users: 21 },
      days: Array.from({ length: 30 }, (_, i) => ({ day: new Date(now - (29 - i) * 24 * H).toISOString().slice(0, 10), listings: 20 + ((i * 7) % 23), users: 8 + ((i * 5) % 13), approved: 18 + ((i * 3) % 19), rejected: (i * 2) % 6 })),
      moderators: [{ id: 1, name: 'Иван Тестов', avatar: null, actions: 214, me: true }, { id: 5, name: 'Ирина', avatar: null, actions: 96 }] });
    if (p === '/api/admin/funnel') return json(res, { steps: [{ key: 'visit', name: 'Зашли на сайт', n: 12400 }, { key: 'signup', name: 'Зарегистрировались', n: 610 }, { key: 'listing', name: 'Подали объявление', n: 212 }, { key: 'deal', name: 'Провели сделку', n: 64 }] });
    if (p === '/api/admin/ads') return json(res, {
      promos: [{ id: 1, title: 'Пальто шерстяное', user: who(2, 'Мария Кузнецова'), endsAt: now + 4 * 24 * H, shows: 1830, clicks: 74, gift: false, listingId: 31 }],
      boosts: [{ id: 2, title: 'Кроссовки Nike Air Max', kinds: ['XL', 'рамка'], user: who(7, 'Ольга'), status: 'active', endsAt: now + 6 * 24 * H, gift: true, listingId: 22 }],
      plans: [{ user: who(2, 'Мария Кузнецова'), plan: { name: 'Магазин', trial: false, until: now + 20 * 24 * H } }] });
    if (p === '/api/admin/starter') return json(res, { on: true, used: 37, limit: 100, days: 30 });
    if (p === '/api/admin/billing') { const pr = { shop: { 1: 990, 3: 2690, 12: 8900 }, pro: { 1: 2490, 3: 6790, 12: 22900 }, boost: { xl: 199, frame: 149, tags: 99, all: 349 }, promo: { 3: 290, 7: 590, 30: 1990 }, proDiscount: 20, proBudget: 500, autoDiscount: 10 };
      return json(res, { prices: pr, defaults: pr, config: { shopId: '', mode: 'test' }, opts: {} }); }
    if (p === '/api/admin/me/notify') return json(res, { mode: 'hourly', kinds: ['pending', 'support'], push: ['pending', 'reports', 'support'] });
    if (p === '/api/admin/push/texts') {
      const it = (key, name, admin, group, title, body, vars = []) => ({ key, name, admin, group, title: '', body: '', defTitle: title, defBody: body, vars, sample: { title: title.replace('{title}', 'Пальто шерстяное'), body: body.replace('{title}', 'Пальто шерстяное') } });
      return json(res, { apple: true, devices: 1, samples: { title: 'Пальто шерстяное', name: 'Мария' },
        groups: [{ k: 'listings', name: 'Объявления', sub: 'Решения модерации' }, { k: 'chats', name: 'Сообщения', sub: '' }],
        kinds: [{ k: 'pending', name: 'Новое на проверку', sub: 'Объявления и правки' }, { k: 'reports', name: 'Жалобы', sub: '' }, { k: 'support', name: 'Поддержка', sub: 'Новые обращения' }],
        items: [it('approved', 'Объявление опубликовано', false, 'listings', 'Опубликовано', '«{title}» уже видят покупатели', ['title']), it('rejected', 'Нужно исправить', false, 'listings', 'Нужно исправить', '«{title}»: посмотрите, что поправить', ['title']),
          it('message', 'Новое сообщение', false, 'chats', '{name}', 'Новое сообщение по «{title}»', ['name', 'title']), it('a_pending', 'Новое на проверку', true, 'pending', 'На проверку', '«{title}» ждёт решения', ['title']),
          it('a_support', 'Обращение в поддержку', true, 'support', 'Поддержка', '{name} написал в поддержку', ['name'])] });
    }
    if (p === '/api/admin/log') return json(res, { admins: [who(1, 'Иван Тестов'), who(5, 'Ирина')], more: false, items: [
      { id: 1, at: now - 20 * 60000, action: 'approved', data: {}, admin: who(1, 'Иван Тестов'), listing: { id: 31, title: 'Пальто шерстяное' }, user: null },
      { id: 2, at: now - 2 * H, action: 'rejected', data: { reason: 'Телефон в описании — уберите, покупатели напишут в чат' }, admin: who(5, 'Ирина'), listing: { id: 22, title: 'Кроссовки Nike Air Max' }, user: null },
      { id: 3, at: now - 26 * H, action: 'user-blocked', data: { reason: 'Спам в сообщениях' }, admin: who(1, 'Иван Тестов'), listing: null, user: who(3, 'Олег Смирнов') }] });
    const people = [{ id: 2, name: 'Мария Кузнецова', avatar: null, email: 'maria@example.com', blocked: false, isAdmin: false, emailVerified: true, listings: 14, active: 9, pending: 2, createdAt: now - 3 * 24 * H, reports: 1, bizPending: true, tmPending: false, shopPending: true },
      { id: 3, name: 'Олег Смирнов', avatar: null, email: 'oleg@example.com', blocked: true, isAdmin: false, emailVerified: true, listings: 3, active: 0, reports: 0 },
      { id: 1, name: 'Иван Тестов', avatar: null, email: 'ivan@example.com', blocked: false, isAdmin: true, isOwner: true, emailVerified: true, listings: 6, active: 5, reports: 0 },
      { id: 11, name: 'Пётр Иванов', avatar: null, email: 'petr@example.com', blocked: false, isAdmin: false, emailVerified: true, listings: 2, active: 0, reports: 0, deactivatedAt: now - 20 * H, off: { by: 'moderator', reason: 'Подозрение на мошенничество', deleteAt: null } },
      { id: 12, name: 'Ольга Белова', avatar: null, email: 'olga.belova@example.com', blocked: false, isAdmin: false, emailVerified: true, listings: 1, active: 0, reports: 0, deactivatedAt: now - 2 * 24 * H, off: { by: 'self', reason: 'Мало покупателей', deleteAt: now + 28 * 24 * H } }];
    if (p === '/api/admin/signups') return json(res, { total: 3, items: [
      { id: 3, name: '', email: 'olga@example.com', startedAt: now - 20 * 60000, stage: 'code', remindedAt: null, expiresAt: now + 7 * 24 * H - 60000, letter: 'sent', letterError: '' },
      { id: 2, name: 'Тимур Ахметов', email: 'timur.akhmetov@example.com', startedAt: now - 30 * H, stage: 'password', remindedAt: now - 28 * H, expiresAt: now + 5.7 * 24 * H, letter: 'sent', letterError: '' },
      { id: 1, name: 'Марина', email: 'marina@exampel.com', startedAt: now - 60 * H, remindedAt: now - 58 * H, expiresAt: now + 4.4 * 24 * H, letter: 'failed', letterError: 'Адрес не найден' }] });
    if (p === '/api/admin/users') {
      const f = u.searchParams.get('f') || 'all';
      const gone = [{ id: 4, name: 'Удалённый пользователь', avatar: null, email: 'deleted-4@deleted.torgana', emailVerified: false, listings: 0, active: 0, pending: 0, reports: 0, createdAt: now - 40 * 24 * H, deletedAt: now - 2 * 24 * H, off: { by: 'self', reason: '', deleteAt: null } }];
      const items = f === 'biz' ? people.slice(0, 1) : f === 'blocked' ? people.slice(1, 2) : f === 'deleted' ? gone : f === 'modoff' ? people.slice(3, 4) : f === 'leaving' ? people.slice(4) : people;
      return json(res, { total: items.length, counts: { all: 5, new: 1, selling: 2, nomail: 0, signups: 3, reported: 1, biz: 1, blocked: 1, modoff: 1, leaving: 1, hidden: 0, admins: 1, deleted: 1, demo: 25 }, items });
    }
    // Решения по карточке пользователя запоминаются (UI-тест ModerationTests); бизнес — только со всеми пунктами, как на сервере.
    const did = global.modDid || (global.modDid = {});
    const ua = p.match(/^\/api\/admin\/users\/\d+\/(business|shop\/review|deactivate|restore)$/);
    if (ua && req.method === 'POST') {
      let b = ''; req.on('data', (d) => { b += d; });
      return req.on('end', () => {
        const q = JSON.parse(b || '{}'); const c = q.checks || {};
        if (ua[1] === 'business' && q.decision === 'approve' && !(c.egrul && c.name && c.ogrn)) { res.writeHead(400, { 'Content-Type': 'application/json' }); return res.end(JSON.stringify({ error: 'Отметьте все пункты проверки' })); }
        if (ua[1] === 'restore') delete did.deactivate; else did[ua[1]] = true;
        return json(res, { ok: true });
      });
    }
    const um = p.match(/^\/api\/admin\/users\/(\d+)$/);
    const one = um && people.find((x) => x.off && x.id === +um[1]); // удалённые: модератором и сам
    if (um) return json(res, { user: { ...people[0], ...(one || {}), phone: '+7 900 000-00-00', rep: { deals: 6, rating: { avg: 4.9, n: 8 } }, fraud: null, blockReason: null,
        deactivatedAt: one ? one.deactivatedAt : did.deactivate ? now : null, off: one ? one.off : did.deactivate ? { by: 'moderator', reason: '', deleteAt: null } : null, business: { status: did.business ? 'verified' : 'pending', kind: 'ip', name: 'ИП Кузнецова М. А.', inn: '772012345678', ogrn: '320774600123456', note: null, at: now - 26 * H, title: 'ИП', recheck: false }, trademark: null, tmReview: null,
        plan: { name: 'Магазин', until: now + 20 * 24 * H, trial: false }, shop: { about: 'Одежда и обувь из Европы', cover: null, site: null },
        bizChecks: { egrul: 'Нашёл ИНН в выписке ФНС (ЕГРЮЛ/ЕГРИП), статус — действующее', name: 'Название в заявке совпадает с выпиской', ogrn: 'ОГРН или ОГРНИП в выписке тот же, что в заявке' },
        shopReview: did['shop/review'] ? null : { status: 'pending', note: '', at: now - 3 * H, diff: [{ key: 'about', label: 'Описание', was: 'Одежда и обувь из Европы', now: 'Одежда и обувь из Европы, доставка по всей России' }, { key: 'hours', label: 'Часы работы', was: '', now: 'Пн–Сб 10:00–20:00' }] } },
      counts: { total: 3, active: 2, pending: 1 },
      listings: [{ id: 31, title: 'Пальто шерстяное', price: 18500, city: 'Москва', photo: null, status: 'active', reports: 1 }, { id: 32, title: 'Ботинки кожаные', price: 9900, city: 'Москва', photo: null, status: 'pending' }],
      reports: { against: [{ id: 5, reason: 'Подозрение на подделку', text: 'Бирка не та', at: now - 30 * H, resolvedAt: null, listing: { id: 31, title: 'Пальто шерстяное' }, from: who(5, 'Ирина') }], by: [] },
      support: { thread: 4, messages: 3, waiting: false }, services: { promos: [{ id: 1 }], boosts: [] },
      log: [{ id: 1, at: now - 3 * 24 * H, action: 'approved', data: {}, admin: who(1, 'Иван Тестов'), listing: { id: 31, title: 'Пальто шерстяное' }, user: null }] });
  }
  // «Вход и безопасность» (сайт 1.160.0): сеансы и смена почты двумя кодами; код 000000 — неверный.
  if (p.startsWith('/api/me/s') || p.startsWith('/api/me/email') || /^\/api\/admin\/users\/\d+\/email$/.test(p)) {
    const s = global.signIn || (global.signIn = { email: 'name@mail.ru', gone: [], next: '' });
    let b = ''; req.on('data', (d) => { b += d; });
    return req.on('end', () => {
      const q = JSON.parse(b || '{}'); const bad = q.code === '000000';
      if (p === '/api/me/security') return json(res, { email: s.email, emailVerified: true, emailFixed: false, mail: true, sessions: [
        { id: 'a', device: 'iPhone 15 Pro', app: true, phone: true, createdAt: now - 40 * 24 * H, seenAt: Date.now(), current: true },
        { id: 'b', device: 'Chrome, Windows', app: false, phone: false, createdAt: Date.now() - 9 * 60000, seenAt: Date.now() - 2 * 60000, current: false },
        { id: 'c', device: 'iPhone 12', app: true, phone: true, createdAt: now - 30 * 24 * H, seenAt: now - 4 * 24 * H, current: false }].filter((x) => !s.gone.includes(x.id)) });
      if (req.method === 'DELETE' && p.startsWith('/api/me/sessions/')) s.gone.push(p.split('/').pop());
      if (p === '/api/me/sessions/end-others') { const n = 2 - s.gone.length; s.gone = ['b', 'c']; return json(res, { ok: true, ended: n }); }
      if (bad) return json(res, { error: 'Неверный код — проверьте цифры' }, 400);
      if (p === '/api/me/email/new') { if (q.password === 'wrong') return json(res, { error: 'Неверный пароль' }, 400); s.next = q.email || s.next; return json(res, { email: s.next, wait: 60 }); }
      if (p === '/api/me/email/finish') { s.email = s.next; return json(res, { ok: true, email: s.next }); }
      return json(res, { ok: true, email: s.email, wait: 60 });
    });
  }
  if (p === '/api/blocks') return json(res, { items: [{ id: 9, name: 'Спам-аккаунт', avatar: null, at: now - 3 * 24 * H }] });
  if (p === '/api/notices') return json(res, { items: [{ id: 99, kind: 'news', title: 'С Новым годом!', body: 'Пусть в 2027-м найдётся всё, что вы ищете, а лишнее быстро обретёт нового хозяина. Спасибо, что вы с Торганой.', url: '/notices?news=18', icon: 'star', tone: 'ok', at: now - 5 * 60000, read: false, photo: '/demo/newyear-mini.webp' }, ...notices], unread: 3 });
  if (p.startsWith('/api/')) return json(res, { ok: true });
  res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
  res.end('<!doctype html><meta name="viewport" content="width=device-width"><body style="font:16px -apple-system;padding:40px;color:#545A70">Страница сайта (на демо-сервере её нет)</body>');
}).listen(Number(process.env.DEMO_PORT || 8787), '127.0.0.1', () => console.log(`demo server :${process.env.DEMO_PORT || 8787}`));
