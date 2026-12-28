// Демо-данные портфолио «Работы» (сайт 1.147.0) — /u/17, /u/17/works, /l/43, /w/1…5, /profile/works, /admin?status=works, /messages/6.
module.exports = ({ now, H, listing, item, priv, marina, msgs }) => {
  const pic = (k) => `/demo/w-${k}.jpg`;
  const W = [
    { id: 1, title: 'Ванная 4 м² под ключ', kind: 'Плитка', ph: ['bath0', 'bath1', 'tile0', 'shower0'], ba: true, deal: true, days: '18 дней', price: 240000, text: 'Убрали старую плитку, выровняли стены, переложили трубы. Стены и пол в керамике, инсталляция и тёплый пол.' },
    { id: 2, title: 'Кухня: фартук и столешница', kind: 'Плитка', ph: ['kitchen0', 'kitchen1', 'tile0'], ba: true, days: '6 дней', price: 68000, text: 'Фартук из мелкой плитки, новая столешница.' },
    { id: 3, title: 'Прихожая, пол ёлочкой', kind: 'Отделка', ph: ['hall0', 'tile0'], days: '4 дня', price: 52000, text: '' },
    { id: 4, title: 'Душевая из стекла', kind: 'Плитка', ph: ['shower0', 'tile0'], days: '9 дней', price: 115000, text: '' },
    { id: 5, title: 'Балкон с отделкой', kind: 'Отделка', ph: ['balcony0'], days: '7 дней', price: 74000, text: 'Утеплили пол и стены.' }
  ];
  const card = (w) => ({ id: w.id, title: w.title, kind: w.kind, photo: pic(w.ph[w.ba ? 1 : 0]), ...(w.ba ? { before: pic(w.ph[0]) } : {}), photos: w.ph.length, ba: !!w.ba, deal: !!w.deal, video: false, pinned: false, days: w.days, price: w.price });
  const full = (w) => ({ ...card(w), text: w.text, sub: 'repair', service: w.kind, done: '2026-10', photos: w.ph.map(pic), video: '', review: w.deal ? { name: 'Анна', stars: 5, text: 'Сделали в срок, швы ровные, убрали за собой.' } : null });
  const oleg = { ...marina, id: 17, name: 'Олег Петров', docs: null, badges: {}, status: priv, followers: 8, soldCount: 14, activeCount: 2 };
  const shelf = { total: 5, items: W.map(card), sections: [] };
  const mine = { can: true, kinds: [{ sub: 'repair', service: 'Плитка', label: 'Плитка' }, { sub: 'repair', service: 'Отделка', label: 'Отделка' }], limits: { works: 10, photos: 5, video: true, pins: 3 }, plan: '',
    items: [{ ...card(W[2]), id: 6, title: 'Коридор', status: 'rejected', statusText: 'Исправить', note: 'Нечёткое фото: снимите при дневном свете' }, { ...card(W[3]), status: 'pending', statusText: 'На проверке' },
      ...[W[0], W[1], W[4]].map((w, i) => ({ ...card(w), pinned: !i, status: 'active', statusText: 'Показывается' }))], stats: { views: 1240, asks: 318, deals: 57 }, deals: [{ id: 3, title: 'Укладка плитки', name: 'Ольга' }] };
  return (p, u, req, res, json) => {
    const send = (d) => { json(res, d); return true; };
    if (p === '/api/users/17') return send({ user: { ...oleg, joinedAt: now - 200 * 24 * H, emailVerified: true, block: null, shop: null, demo: false, works: shelf }, sections: [], pinned: [] });
    if (p === '/api/users/17/works') return send({ name: oleg.name, items: W.map(card) });
    if (p === '/api/listings/43') { const l = listing({ ...item, id: 43, title: 'Ремонт ванной под ключ', price: 9000, priceUnit: 'м²', photo: pic('bath1'), photos: [pic('bath1')], city: 'Казань', category: 'services', subcategory: 'repair', boost: null, isFav: false, goodPrice: false }); const t = W.filter((w) => w.kind === 'Плитка');
      return send({ ...l, listing: { ...l.listing, description: 'Делаю ванные и санузлы целиком: демонтаж, трубы, плитка, сантехника.', specs: [], photos: [pic('bath1')] }, seller: { ...oleg, works: { total: 5, count: t.length, items: t.map(card) } }, similar: [] }); }
    const m = /^\/api\/works\/(\d+)$/.exec(p); if (m) { const w = W[Number(m[1]) - 1] || W[0]; return send({ work: { ...full(w), own: false, status: 'active', note: '', ...(w.id === 2 ? { askMe: true } : {}) }, seller: { id: 17, name: oleg.name, avatar: null, status: priv, total: 5 }, canAsk: true }); }
    if (p === '/api/me/works') return send(mine);
    if (/^\/api\/me\/works\/\d+$/.test(p)) return send({ work: { ...full(W[0]), files: W[0].ph.map((k) => ({ file: `${k}.jpg`, url: pic(k) })), videoFile: '', dealId: null, status: 'rejected', note: 'Нечёткое фото: снимите при дневном свете' }, deals: mine.deals });
    if (p === '/api/admin/works') return send({ items: [{ ...full(W[0]), status: 'pending', at: now - 2 * H, checks: [{ kind: 'contacts', text: 'Контакты в тексте: телефон «8 900 000-00-00»' }], user: { id: 17, name: oleg.name }, dealAsked: true, reports: [], reported: 0 }] });
    if (p === '/api/conversations/6') return send({ conversation: { id: 6, role: 'buyer' }, deal: null, listing: { id: 43, title: 'Ремонт ванной под ключ', price: 9000, priceUnit: 'м²', status: 'active', bargain: false, photo: pic('bath1') }, other: { id: 17, name: oleg.name, avatar: null }, block: null, offers: [], readUpTo: 1, typing: false,
      messages: [{ ...msgs[0], id: 1, mine: true, body: 'Здравствуйте! Хочу так же. Сколько это будет стоить и когда можете начать?', work: { id: 2, title: W[1].title, photo: pic('kitchen1'), gone: false }, createdAt: now - 0.4 * H, read: true, reply: null, photo: null }, { ...msgs[0], id: 2, mine: false, body: 'Здравствуйте! Пришлите размеры кухни, посчитаю.', createdAt: now - 0.2 * H, read: true, reply: null, photo: null }].filter((x) => x.id > Number(u.searchParams.get('after') || 0)) });
    return false;
  };
};
