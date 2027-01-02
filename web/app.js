// Destroza Grinding website. The numbers come from the addon's own Lua files
// (client.lua stands in for the game, api.lua answers the page).
import { Lua } from './vendor/lua.js';

const $ = s => document.querySelector(s);
const el = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
const esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const V = '37';

// ------------------------------------------------------------------ settings
const DEFAULT = { lo: 30, hi: 30, range: false, side: 'H', class: 'WARRIOR', filters: {}, bonus: {}, layers: 0, aoe: null, min: 70, sort: 'p', favs: [],
  route: '', dungeon: 0, skip: [], unskip: [], stats: null, prep: { role: null, hours: 2, deaths: 0, buffLimit: '2g', enchLimit: '5g', setup: 'Alt: one-hander + shield', scrolls: true, gourmand: 0, on: {}, pick: {}, ench: {}, enchPick: {} } };
let S = structuredClone(DEFAULT);
try { const o = JSON.parse(localStorage.getItem('dgrind') || '{}'); S = { ...S, ...o, prep: { ...S.prep, ...(o.prep || {}) } }; } catch { /* first visit or storage off */ }
const save = () => { try { localStorage.setItem('dgrind', JSON.stringify(S)); } catch { /* not kept */ } };
const hash = new URLSearchParams(location.hash.slice(1));
if (/^\d+(-\d+)?$/.test(hash.get('l') || '')) {
  [S.lo, S.hi = S.lo] = hash.get('l').split('-').map(n => Math.min(59, Math.max(5, +n)));
  S.range = S.hi > S.lo;
}
if (!S.range || S.hi < S.lo) S.hi = S.lo;
if (/^[AH]$/.test(hash.get('f') || '')) S.side = hash.get('f');

const CLASSES = { WARRIOR: 'Warrior', PALADIN: 'Paladin', HUNTER: 'Hunter', ROGUE: 'Rogue', PRIEST: 'Priest', SHAMAN: 'Shaman', MAGE: 'Mage', WARLOCK: 'Warlock', DRUID: 'Druid' };
const ROLE = { WARRIOR: 'str', PALADIN: 'str', SHAMAN: 'str', DRUID: 'agi', ROGUE: 'agi', HUNTER: 'ranged', MAGE: 'caster', WARLOCK: 'caster', PRIEST: 'caster' };
const KIND = { Stealth: ['Stealth', 'ability_stealth', 'Mobs sind unsichtbar, bis du nah dran bist'], Ranged: ['Ranged', 'spell_fire_flamebolt', 'Mobs greifen aus der Ferne an'], Heal: ['Heals', 'spell_holy_heal', 'Mobs heilen sich'], cc: ['Crowd control', 'spell_frost_stun', 'Stuns, Roots, Disarm und Ähnliches'],
  Curse: ['Curses', 'spell_shadow_curseoftounges', 'Curses, die deine Klasse spürt'], Disease: ['Diseases', 'spell_nature_nullifydisease', 'Diseases, die deine Klasse spürt'], Poison: ['Poisons', 'spell_nature_corrosivebreath', 'Poisons, die deine Klasse spürt'] };
const has = (s, t) => s.tags.includes(t);
const FILTERS = {
  skin: ['Skinning', 'Nur Mobs, die man skinnen kann. Mit Mining oder Cave zusammen reicht eins davon.', s => has(s, 'skin')],
  mine: ['Mining', 'Nur Camps mit Ore Veins: mindestens 4 Stellen im Gebiet, an denen eine stehen kann', s => s.ore],
  cave: ['Cave', 'Nur Höhlen, Minen und Bauten', s => s.cave],
  fav: ['Favoriten', 'Nur deine Favoriten', s => S.favs.includes(s.id)],
};
const ALSO = { high: ['+ 3 Level drüber', 'Zeigt auch Spots mit Mobs 3 oder mehr Level über dir. Normal fehlen sie in der Liste und in Routen-Vorschlägen.'] };
const BONUS = { melee: ['Melee +25%', 'Niemand greift aus der Ferne an: +25% Kills pro Stunde'], calls: ['Calls +25%', 'Mobs rufen Hilfe: bis +25%'], cave: ['Cave +25%', 'Höhlen: +25% Kills pro Stunde, weil man Mobs dort gut zusammenzieht. Nie mehr, als das Camp hergibt.'], dense: ['Dense +15%', 'Viele Mobs auf kleinem Raum, kurze Wege: bis +15%'], squishy: ['Squishy +25%', 'Wenig Health und Armor: bis +25%'] };
const MALUS = { ranged: ['Ranged −50%', 'Ranged Mobs: minus die Hälfte ihres Anteils, höchstens −50%'], heals: ['Heals −25%', 'Mobs mit Heals: bis −25%'], wide: ['Scattered −15%', 'Mobs weit verstreut, lange Wege: bis −15%'], tough: ['Tanky −25%', 'Viel Health und Armor: bis −25%'] };
const TAG = { hyper: ['Hyperspawn', 'o'], fast: ['Fast respawn', 'y'], slowed: ['Slowed', 'n'], cloth: ['Cloth', 'n'], skin: ['Skinning', 'n'], tip: ['Player tip', 'r'], group: ['Elites', 'r'], approx: ['Position ungefähr', 'n'] };

// ------------------------------------------------------------------ the addon
const SKIP = ['Widgets', 'UI', 'PrepUI', 'RouteUI', 'Tracker', 'Minimap', 'MapView', 'DestrozaProfiles', 'Area', 'Atlas', 'SpotsUI', 'DungeonsUI'];
let MEASURED = '', loaded = null, TESTED = {}, AREAS = {}, PACE = {}, SHOWN = [], BY_ZONE = {}, call, DATA, SPOTS = [], BY = {}, spawns;
async function start() {
  const text = u => fetch(u).then(r => { if (!r.ok) throw Error(u); return r.text(); });
  const toc = await text(`Destroza_Grinding/Destroza_Grinding.toc?v=${Date.now() / 36e5 | 0}`);
  const ver = toc.match(/^## Version: *(\S+)/m)[1];
  const files = toc.split(/\r?\n/).filter(l => /\.lua$/.test(l) && !SKIP.includes(l.replace('.lua', '')));
  const [lua, data, client, api, ...src] = await Promise.all([
    Lua.create({ customWasmUri: new URL('vendor/liblua5.1.wasm', import.meta.url).href }), fetch(`web/data.json?v=${V}`).then(r => r.json()),
    text(`web/client.lua?v=${V}`), text(`web/api.lua?v=${V}`), ...files.map(f => text(`Destroza_Grinding/${f}?v=${ver}`))]);
  DATA = data;
  lua.doStringSync(client);
  data.zones[1415] = { name: 'Blackrock Mountain', c: 0, l: 16000, t: 7466.6, w: 35199.9, h: 23466.6 };      // places given on the map of the continent
  const z = Object.entries(data.zones).map(([m, o]) => `[${m}]={name=${JSON.stringify(o.name)},c=${o.c},l=${o.l},t=${o.t},w=${o.w},h=${o.h}}`);
  lua.doStringSync(`WEB.zones={${z.join(',')}} WEB.prices={${Object.entries(data.prices).map(([i, p]) => `[${i}]=${p}`).join(',')}} WEB.zones[2652]={name="Shen'dralas"}`);
  const run = (fn, ...a) => { a.forEach((v, i) => { lua.ctx['ARG' + i] = v; }); return lua.doStringSync(`return ${fn}(${a.map((_, i) => 'ARG' + i).join(',')})`); };
  AREAS = Object.fromEntries([...src[files.indexOf('AreaData.lua')].matchAll(/\["([\w-]+)"\]="([-\d,]+)"/g)].map(m => [m[1], m[2]]));
  files.forEach((f, i) => run('WEB.run', f, src[i]));
  lua.doStringSync('WEB.start()');
  lua.doStringSync(api);
  call = (name, o = {}) => {
    const r = JSON.parse(run('WEB.call', name, JSON.stringify(o)));
    if (r.error) throw Error(`${name}: ${r.error}`);
    return r.ok;
  };
  MEASURED = await text(`web/measured.lua?v=${V}`);
  setup();
  return ver;
}
const setup = () => {
  // your own file, else what d3stroza measured with his Warrior
  const want = S.stats || (S.class === 'WARRIOR' ? MEASURED : '');
  if (want !== loaded) {
    TESTED = Object.fromEntries(call('measure', { text: want || undefined }).spots.filter(x => x.counts).map(x => [x.id, x]));
    loaded = want;
  }
  const r = call('setup', { level: S.lo, class: S.class, side: S.side, bonus: S.bonus, layers: S.layers, high: !!S.filters.high, aoe: S.aoe ?? undefined });
  PACE = r; SPOTS = call('spots');
  BY = Object.fromEntries(SPOTS.map(s => [s.id, s]));
  BY_ZONE = Object.fromEntries(SPOTS.map(s => [s.map, s.zone]));
  return r;
};

// ------------------------------------------------------------------ helpers
const tier = p => p >= 90 ? 't1' : p >= 75 ? 't2' : p >= 60 ? 't3' : 't4';
const k = n => n >= 1000 ? Math.round(n / 1000) + 'K' : Math.round(n);
const num = (n, d = 0) => n.toLocaleString('de-DE', { maximumFractionDigits: d });
const gold = c => { c = Math.round(c); const g = c / 10000 | 0, s = (c / 100 | 0) % 100, x = c % 100; return (g ? `${num(g)}<i class="g">g</i> ` : '') + (s && g < 100 ? `${s}<i class="s">s</i> ` : '') + (!g && (x || !s) ? `${x}<i class="c">c</i>` : ''); };
const dur = s => s >= 3600 ? `${s / 3600 | 0} Std. ${Math.round(s % 3600 / 60)} Min.` : `${Math.round(s / 60)} Min.`;
const range = (a, b) => a === b ? `${a}` : `${a}–${b}`;
const WH = 'https://www.wowhead.com/forever/';
const icon = (name, size = 'medium') => `https://wow.zamimg.com/images/wow/icons/${size}/${name}.jpg`;
const face = id => DATA.mobs[id] ? `https://wow.zamimg.com/modelviewer/classic/webthumbs/npc/${DATA.mobs[id] % 256}/${DATA.mobs[id]}.webp` : null;
let icons = {};
try { icons = JSON.parse(localStorage.getItem('dgrind-icons') || '{}'); } catch { /* loaded again */ }
const waiting = {};
function info(kind, id) {       // icon and quality from Wowhead, kept in the browser
  const key = kind[0] + id;
  if (icons[key]) return Promise.resolve(icons[key]);
  return waiting[key] ??= fetch(`https://nether.wowhead.com/forever/tooltip/${kind}/${id}`).then(r => r.ok ? r.json() : {}).catch(() => ({})).then(o => {
    if (!o.icon) return {};
    icons[key] = { i: o.icon.toLowerCase(), q: o.quality ?? 1 };
    try { localStorage.setItem('dgrind-icons', JSON.stringify(icons)); } catch { /* full */ }
    return icons[key];
  });
}
const item = (id, name, kind = 'item') => `<a class="it" data-i="${kind}:${id}" href="${WH}${kind}=${id}" target="_blank" rel="noopener"><img alt="" src="${icon('inv_misc_questionmark')}"><span>${esc(name)}</span></a>`;
function paintItems(root) {
  root.querySelectorAll('a.it[data-i]').forEach(a => {
    const [kind, id] = a.dataset.i.split(':');
    info(kind, id).then(o => { if (o.i) { a.querySelector('img').src = icon(o.i); if (kind === 'item') a.classList.add('q' + o.q); } });
  });
}
async function copy(text, btn, done = 'Kopiert') {
  try { await navigator.clipboard.writeText(text); } catch { const t = el('textarea'); t.value = text; document.body.append(t); t.select(); document.execCommand('copy'); t.remove(); }
  const old = btn.textContent; btn.textContent = done; setTimeout(() => { btn.textContent = old; }, 1600);
}

// ------------------------------------------------------------------ the map
// One plane for both continents, in 100 yards: x to the east, y to the north
const CONT = {
  1: { dx: 0, dy: 0, l: 17066.6, t: 12799.9, w: 36799.8, h: 24533.2, img: '-6' },
  0: { dx: 15500, dy: 3200, l: 18171.97, t: 11176.34, w: 40741.18, h: 27149.69, img: '-3' },
};
const zone = m => DATA.zones[m];
const at = (m, x, y) => { const z = zone(m), c = CONT[z.c]; return [(z.t - y / 100 * z.h + c.dy) / 100, (c.dx - z.l + x / 100 * z.w) / 100]; };
const box = m => [at(m, 0, 100), at(m, 100, 0)];
let names = {}, map, pins, areaLayer, routeLayer, dunLayer, art = {}, selected = null;
const DETAIL = 2.5;             // from this zoom on the zone maps take over
function buildMap() {
  map = L.map('map', { crs: L.CRS.Simple, zoomSnap: 0.25, zoomDelta: 0.75, wheelPxPerZoomLevel: 90, minZoom: 0.5, maxZoom: 6.25, zoomControl: false, attributionControl: false, maxBoundsViscosity: 0.8 });
  L.control.zoom({ position: 'bottomright' }).addTo(map);
  map.createPane('cont').style.zIndex = 200;
  for (const c of Object.values(CONT)) {
    L.imageOverlay(`https://wow.zamimg.com/images/wow/classic/maps/enus/original/${c.img}.jpg`, [[(c.t - c.h + c.dy) / 100, (c.dx - c.l) / 100], [(c.t + c.dy) / 100, (c.dx - c.l + c.w) / 100]], { className: `cont cont${c.img}`, pane: 'cont' }).addTo(map);
  }
  map.createPane('zones').style.zIndex = 250;
  map.createPane('area').style.zIndex = 420;
  map.createPane('names').style.zIndex = 430;
  map.getPane('names').style.pointerEvents = 'none';
  pins = L.layerGroup().addTo(map); areaLayer = L.layerGroup().addTo(map); routeLayer = L.layerGroup().addTo(map); dunLayer = L.layerGroup().addTo(map);
  const used = new Set(SPOTS.map(s => s.map));
  for (const m of used) {
    if (!zone(m)) continue;
    const mid = SPOTS.filter(s => s.map === m), top = Math.min(...mid.map(s => s.y));
    const x = mid.reduce((a, s) => a + s.x, 0) / mid.length;
    names[m] = L.marker(at(m, x, Math.max(4, top - 7)), { pane: 'names', interactive: false, icon: L.divIcon({ className: 'zname', html: `<b>${esc(mid[0].zone)}</b><small>${range(Math.min(...mid.map(s => s.lo)), Math.max(...mid.map(s => s.hi)))}</small>`, iconSize: [180, 34] }) }).addTo(map);
  }
  const b = L.latLngBounds([at(1446, 20, 90), at(1438, 20, 10), at(1423, 90, 10), at(1434, 50, 100)]);
  map.setMaxBounds(b.pad(0.35));
  map.fitBounds(b, { animate: false, padding: [14, 14] });
  map.on('zoomend moveend', artwork);
  map.on('click', () => { if (TAB !== 'dungeons') select(null); });
  artwork();
}
function artwork() {
  const z = map.getZoom(), view = map.getBounds().pad(0.1);
  $('#map').classList.toggle('near', z >= DETAIL);
  $('#map').classList.toggle('mid', z >= 1.2);
  $('#map').classList.toggle('closeup', z >= 4);
  // zone names: the ones with visible spots first, none on top of another
  const busy = new Set(SHOWN.filter(e => e.p >= S.min).map(e => e.s.map)), put = [];
  for (const m of Object.keys(names).sort((a, b) => busy.has(+b) - busy.has(+a))) {
    const q = map.latLngToContainerPoint(names[m].getLatLng()), w = BY_ZONE[m].length * (z >= DETAIL ? 4.6 : 3.7) + 6;
    const free = put.every(o => Math.abs(o.x - q.x) > o.w + w || Math.abs(o.y - q.y) > 30);
    names[m].getElement()?.classList.toggle('hide', !free);
    if (free) put.push({ x: q.x, y: q.y, w });
  }
  if (z < DETAIL - 0.5) return;
  for (const [m, o] of Object.entries(DATA.zones)) {
    if (art[m] || !o.area || +m >= 1453 && +m < 1460 && TAB !== 'dungeons' || !view.intersects(box(+m))) continue;
    art[m] = L.imageOverlay(+m === 2548 ? `web/2548.jpg?v=${V}` : `https://wow.zamimg.com/images/wow/classic/maps/enus/original/${o.area}.jpg`, box(+m), { className: +m >= 1453 && +m < 1460 ? 'zart city' : 'zart', pane: 'zones', zIndex: +m >= 1453 && +m < 1460 ? 5 : 1 }).addTo(map);
    const e = art[m].getElement();
    e.style.maskImage = e.style.webkitMaskImage = `url(web/masks/${m}.png?v=${V})`;
  }
}

// ------------------------------------------------------------------ spots
let POINTS = new Map();
function compute() {
  POINTS = new Map(call('points', { lo: S.lo, hi: S.hi }).map(([id, p, x]) => {
    const i = p.indexOf(Math.max(...p));
    return [id, { p: p[i], xp: x[i], lv: S.lo + i, all: p, xps: x }];
  }));
}
const words = s => s.toLowerCase().split(/[^\p{L}\p{N}]+/u).filter(Boolean);
function refresh() {
  const q = words($('#q').value), on = Object.keys({ ...FILTERS, ...ALSO }).filter(f => S.filters[f]);
  SHOWN = SPOTS.filter(s => {
    if (s.side !== 'B' && s.side !== S.side) return false;
    if (q.length) { const h = words(`${s.name} ${s.zone} ${s.mobs.map(m => m.name).join(' ')}`); return q.every(w => h.some(x => x.startsWith(w))); }
    return POINTS.has(s.id) && !has(s, 'group') && (S.filters.fav ? S.favs.includes(s.id) : true) && (!(S.filters.skin || S.filters.mine || S.filters.cave) || S.filters.skin && has(s, 'skin') || S.filters.mine && s.ore || S.filters.cave && s.cave);
  }).map(s => ({ s, ...(POINTS.get(s.id) || { p: 0, xp: 0, lv: null }) }));
  if (S.sort === 'g') SHOWN.forEach(e => { e.g ??= (e.s.gold ??= call('detail', { id: e.s.id, level: S.lo }).gold?.gold ?? 0); });
  const by = { p: (a, b) => b.p - a.p || b.xp - a.xp, g: (a, b) => b.g - a.g, l: (a, b) => a.s.avg - b.s.avg }[S.sort];
  SHOWN.sort((a, b) => by(a, b) || a.s.id.localeCompare(b.s.id));
  const inList = q.length ? SHOWN : SHOWN.filter(e => e.p >= 45);
  $('#count').textContent = inList.length === 1 ? '1 Spot' : `${inList.length} Spots`;
  $('#list').replaceChildren(...inList.slice(0, 80).map(row));
  if (!inList.length) $('#list').innerHTML = `<li class="none">${q.length ? 'Kein Spot, Mob und keine Zone mit diesem Namen.' : 'Kein Spot passt zu diesen Filtern.'}</li>`;
  const n = on.length + Object.keys({ ...BONUS, ...MALUS }).filter(k => S.bonus[k] === false).length + (S.layers ? 1 : 0);
  $('#fcount').textContent = n ? `${n} geändert` : '';
  drawPins(q.length > 0);
}
function row(e) {
  const s = e.s, li = el('li', selected === s.id ? 'sel' : '');
  li.innerHTML = `<button><b class="pt ${tier(e.p)}">${e.p || '–'}</b><span class="nm">${S.favs.includes(s.id) ? '<i class="star">★</i> ' : ''}${esc(s.name)}<small>${esc(s.zone)}</small></span>
    <span class="bad">${s.bad.map(b => `<img src="${icon(KIND[b][1], 'small')}" title="${KIND[b][2]}" alt="${KIND[b][0]}">`).join('')}</span>
    <span class="lv">${range(s.lo, s.hi)}<small>${S.sort === 'g' ? gold(e.g) : e.xp ? `${TESTED[s.id] ? '<i class="own" title="Im Spiel gemessen">✓</i>' : '~'}${k(e.xp)} XP/h` : ''}</small></span></button>`;
  li.onclick = () => select(s.id, true);
  li.onmouseenter = () => pinOf[s.id]?.getElement()?.classList.add('hot');
  li.onmouseleave = () => pinOf[s.id]?.getElement()?.classList.remove('hot');
  return li;
}
let pinOf = {}, tops = {};        // tops: where the pin stands while its area is shown, above the mobs
function drawPins(all) {
  pins.clearLayers(); pinOf = {};
  const list = TAB === 'route' || TAB === 'dungeons' ? [] : SHOWN.filter(e => all || e.p >= S.min || e.s.id === selected);
  if (selected && !list.some(e => e.s.id === selected) && BY[selected]) list.push({ s: BY[selected], p: POINTS.get(selected)?.p ?? 0 });
  for (const e of list.reverse()) {
    if (!zone(e.s.map)) continue;
    const m = L.marker(e.s.id === selected && tops[e.s.id] || at(e.s.map, e.s.x, e.s.y), { icon: L.divIcon({ className: `pin ${tier(e.p)}${e.s.id === selected ? ' sel' : ''}`, html: `<span>${e.p || ''}</span>`, iconSize: [26, 26] }), zIndexOffset: e.p * 10 + (e.s.id === selected ? 5000 : 0), riseOnHover: true });
    m.bindTooltip(`<b>${esc(e.s.name)}</b><br>Mobs ${range(e.s.lo, e.s.hi)} · ${e.p ? `${e.p} Punkte${e.lv && S.lo !== S.hi ? ` auf ${e.lv}` : ''}` : 'zu hoch oder zu niedrig'}${e.xp ? `<br>${TESTED[e.s.id] ? '' : '~'}${k(e.xp)} XP/h${TESTED[e.s.id] ? ' gemessen' : ''}` : ''}`, { direction: 'top', offset: [0, -12], className: 'tip' });
    m.on('click', () => select(e.s.id));
    m.addTo(pins); pinOf[e.s.id] = m;
  }
  artwork();
}

// ------------------------------------------------------------------ one spot
const COLORS = ['#ffb454', '#59c2ff', '#d2a6ff', '#7fd962', '#f07178', '#95e6cb', '#ffd173', '#e6b9c6'];
// The mobs of a spot: everything inside its outline, the same one the addon draws (AreaData.lua,
// yards east and south of the spot). pts: [x yd, y yd, mob]
function inArea(id, pts, x, y) {
  const o = (AREAS[id] || '').split(',').map(Number), n = o.length / 2;
  return n < 3 ? [] : pts.filter(p => {
    const a = p[0] - x, b = p[1] - y;
    let on = false;
    for (let i = 0, j = n - 1; i < n; j = i++) {
      const xi = o[2 * i], yi = o[2 * i + 1], xj = o[2 * j], yj = o[2 * j + 1];
      if (yi > b !== yj > b && a < (xj - xi) * (b - yi) / (yj - yi) + xi) on = !on;
    }
    return on;
  });
}
async function drawArea(s, fly) {
  areaLayer.clearLayers();
  if (!zone(s.map)) return;
  spawns ??= fetch(`web/spawns.json?v=${V}`).then(r => r.json());
  const all = (await spawns)[s.map] || {};
  if (selected !== s.id) return;
  const z = zone(s.map), pts = [];
  s.mobs.forEach((m, i) => { const a = all[m.id] || []; for (let j = 0; j < a.length; j += 2) pts.push([a[j] / 1000 * z.w, a[j + 1] / 1000 * z.h, i]); });
  const core = inArea(s.id, pts, s.x / 100 * z.w, s.y / 100 * z.h), inside = new Set(core);
  if (pts.length) {
    const r = 46, svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('viewBox', `0 0 ${z.w} ${z.h}`);
    const c = (p, rad, fill) => `<circle cx="${p[0].toFixed(0)}" cy="${p[1].toFixed(0)}" r="${rad}" fill="${fill}"/>`;
    svg.innerHTML = `<defs><filter id="goo" x="-5%" y="-5%" width="110%" height="110%"><feGaussianBlur stdDeviation="20"/><feColorMatrix values="1 0 0 0 0 0 1 0 0 0 0 0 1 0 0 0 0 0 26 -9" result="b"/>
      <feMorphology in="b" operator="erode" radius="6" result="i"/><feComposite in="b" in2="i" operator="out" result="ring"/><feComponentTransfer in="i" result="f"><feFuncA type="linear" slope=".3"/></feComponentTransfer><feMerge><feMergeNode in="f"/><feMergeNode in="ring"/></feMerge></filter></defs>
      <g filter="url(#goo)">${core.map(p => c(p, r, '#ffcf5c')).join('')}</g><g class="dots rest">${pts.filter(p => !inside.has(p)).map(p => c(p, 9, COLORS[p[2] % 8])).join('')}</g><g class="dots">${core.map(p => c(p, 11, COLORS[p[2] % 8])).join('')}</g>`;
    L.svgOverlay(svg, box(s.map), { pane: 'area', className: 'area' }).addTo(areaLayer);
  }
  if (core.length) {
    tops[s.id] = at(s.map, core.reduce((n, p) => n + p[0], 0) / core.length / z.w * 100, Math.min(...core.map(p => p[1])) / z.h * 100);
    pinOf[s.id]?.setLatLng(tops[s.id]);
  }
  const span = i => Math.max(20, Math.round((Math.max(...core.map(p => p[i])) - Math.min(...core.map(p => p[i]))) / 10) * 10);
  $('#spawncount')?.replaceChildren(core.length ? `Markiert ist das ganze zusammenhängende Gebiet: ${core.length} Spawnpunkte auf etwa ${span(0)} × ${span(1)} yd.${s.parts ? ` Der Spot besteht aus ${s.parts} Camps nebeneinander.` : ''}${pts.length > core.length ? ` Blasse Punkte: ${pts.length - core.length} weitere in ${s.zone}.` : ''}` : `${pts.length} Spawnpunkte in ${s.zone}`);
  if (fly) {
    const src = core.length ? core : [[s.x / 100 * z.w, s.y / 100 * z.h]];
    const b = L.latLngBounds(src.map(p => at(s.map, p[0] / z.w * 100, p[1] / z.h * 100))).extend(at(s.map, s.x, s.y)).pad(0.9);
    const wide = innerWidth > 900;
    map.flyToBounds(b, { maxZoom: 5.5, duration: 0.9, paddingTopLeft: [20, 20], paddingBottomRight: wide ? [420, 20] : [20, innerHeight * 0.5] });
  }
}
function select(id, fly) {
  selected = id;
  document.querySelectorAll('#list li').forEach((li, i) => li.classList.toggle('sel', false));
  const d = $('#detail');
  if (!id) { d.hidden = true; areaLayer.clearLayers(); drawPins($('#q').value.trim() !== ''); link(); return; }
  const s = BY[id];
  if (innerWidth <= 900) document.body.classList.remove('list');
  detail(s, POINTS.get(id)?.lv ?? Math.min(59, Math.max(S.lo, Math.round(s.avg) - 1)));
  refresh(); link();
  drawArea(s, fly !== false);
}
const pct = f => `${f >= 1 ? '+' : '−'}${Math.abs(Math.round((f - 1) * 100))}%`;
function detail(s, level) {
  const d = $('#detail'), r = call('detail', { id: s.id, level }), p = r.parts, pts = POINTS.get(s.id);
  const tags = [];
  if (s.melee) tags.push(['Full melee', 'g']);
  if (s.calls) tags.push(['Calls help', 'g']);
  if (s.cave) tags.push(['Cave', 'o']);
  if (s.ore) tags.push([`Ore: ${s.ore}`, 'b']);
  if (s.rich) tags.push(['Gold', 'y']);
  for (const t of s.tags) if (TAG[t]) tags.push(TAG[t]);
  if (r.tough && Math.abs(r.tough - 1) >= 0.1) tags.push([r.tough < 1 ? 'Squishy' : 'Tanky', r.tough < 1 ? 'g' : 'o']);
  const fav = S.favs.includes(s.id);
  const line = (a, b, sub) => `<tr class="${sub ? 'sub' : ''}"><td>${a}</td><td>${b}</td></tr>`;
  let calc = '';
  if (p) {
    calc = line('XP pro Kill auf deinem Level', Math.round(p.xp));
    if (p.own) calc += line(`${S.stats ? 'Von dir' : 'Von Destroza'} gemessen (${dur(p.own.time)})`, `${Math.round(p.own.kills)} Kills/h`);
    if (!p.own || p.own.share < 1) {
      calc += line('Kills pro Stunde', Math.round(p.kills)) + line(p.aoe ? 'dein Tempo an AoE-Spots' : 'dein Tempo', Math.round(p.pace), 1);
      if (p.clear < 0.995) calc += line(p.above + p.high > 0.005 ? `langsamer und mehr Pausen: ${Math.round((p.above + p.high) * 100)}% der Mobs sind 2+ Level über dir` : 'langsamer, weil Mobs über dir sind', pct(p.clear), 1);
      if (p.clear > 1.005) calc += line('schneller, weil Mobs unter dir sind', pct(p.clear), 1);
      if (Math.abs(p.rangedF - 1) >= 0.005) calc += line(p.melee ? 'full melee' : `${p.rangedF > 1 ? 'fast nur Melee, Ranged' : 'Ranged Mobs'} (${Math.round(p.ranged * 100)}%)`, pct(p.rangedF), 1);
      if (p.healF < 0.995) calc += line('Mobs mit Heals', pct(p.healF), 1);
      if (Math.abs(p.toughF - 1) >= 0.005) calc += line(p.toughF > 1 ? 'wenig Health und Armor' : 'viel Health und Armor', pct(p.toughF), 1);
      if (p.callF > 1.005) calc += line('Mobs rufen Hilfe', pct(p.callF), 1);
      if (p.cave > 1.005) calc += line('Cave: Mobs lassen sich gut zusammenziehen', pct(p.cave), 1);
      if (p.way && Math.abs(p.wayF - 1) >= 0.005) calc += line(`${p.wayF > 1 ? 'dicht' : 'verstreut'}: ${p.way} yd bis zum nächsten Mob`, pct(p.wayF), 1);
      calc += line('so viele gibt das Camp höchstens her', p.full ? '250+' : Math.round(p.supply), 1);
      if (p.layered >= 1) calc += line('davon durch Layer-Wechsel', `+${Math.round(p.layered)}`, 1);
    }
    calc += line(p.own ? 'XP pro Stunde' : 'XP pro Stunde (geschätzt)', num(p.xph));
    if (p.own?.share < 1) calc += line('deine Messung zählt bisher zu', `${Math.round(p.own.share * 100)}%`, 1);
  }
  const bad = r.kinds.map(x => `<li><img src="${icon(KIND[x.kind][1], 'small')}" alt=""><div><b>${KIND[x.kind][0]}</b> <em>${Math.max(1, Math.round(x.share * 100))}% der Mobs</em><small>${esc(x.text)}</small></div></li>`).join('')
    + [r.minor && ['Für deine Klasse kaum wichtig', r.minor], r.root && ['Hier harmlos, alle sind melee', r.root]].filter(Boolean).map(x => `<li class="dim"><div><b>${x[0]}</b><small>${esc(x[1])}</small></div></li>`).join('');
  d.innerHTML = `<button class="x" aria-label="Schließen">×</button>
    <div class="dh"><div class="big ${tier(r.points)}">${p ? r.points : '–'}<small>Punkte</small></div><div><h2>${esc(s.name)}</h2><p>${esc(s.zone)} · ${s.x.toFixed(1)}, ${s.y.toFixed(1)} · Mobs ${range(s.lo, s.hi)}</p></div></div>
    <div class="tags">${tags.map(t => `<span class="${t[1]}">${t[0]}</span>`).join('')}</div>
    <div class="facts"><div><b>${p ? `${p.own?.share >= 1 ? '' : '~'}${k(p.xph)}` : '–'}</b>${p?.own?.share >= 1 ? 'XP/h gemessen' : 'XP/h'}</div><div><b>${r.gold ? gold(r.gold.gold) : '–'}</b>pro Stunde</div><div><b>${s.n || '–'}</b>Mobs</div><div><b>${s.resp ? `${num(s.resp / 60, 1)} Min.` : '–'}</b>Respawn</div></div>
    ${!p ? '<p class="warn">Auf diesem Level geben die Mobs keine XP oder sind zu hoch.</p>' : r.fit === 'hard' ? '<p class="warn">Schwer: hier stehen Mobs, die 3 oder mehr Level über dir sind.</p>' : r.fit === 'breaks' ? '<p class="warn">Mit Pausen: Mobs 2 Level über dir.</p>' : ''}
    ${pts && pts.all.length > 1 ? `<div class="bars" title="Punkte pro Level">${pts.all.map((v, i) => `<button class="${tier(v)}${S.lo + i === level ? ' on' : ''}" data-l="${S.lo + i}"><i style="height:${Math.max(4, v * 0.44)}px"></i><span>${pts.all.length <= 16 || i % 5 === 0 ? S.lo + i : ''}</span></button>`).join('')}</div>` : ''}
    <div class="acts"><button class="pri" id="addroute">Zur Route ab ${level}</button><button id="fav">${fav ? '★ Favorit' : '☆ Favorit'}</button><button id="share">Link</button></div>
    ${s.note ? `<p class="note">${esc(s.note)}</p>` : ''}
    <h3>Mobs</h3><div class="mobs">${s.mobs.map((m, i) => `<a href="${m.id ? `${WH}npc=${m.id}` : '#'}" target="_blank" rel="noopener"><span class="face">${face(m.id) ? `<img loading="lazy" src="${face(m.id)}" alt="" onerror="this.remove()">` : ''}</span><b><i style="background:${COLORS[i % 8]}"></i>${esc(m.name)}</b>${m.share ? `<small>${Math.round(m.share * 100)}%</small>` : ''}</a>`).join('')}</div><p class="dimtext" id="spawncount"></p>
    ${bad ? `<h3>Wie sie kämpfen</h3><ul class="kinds">${bad}</ul>` : ''}
    ${r.gold ? `<h3>Loot <small>bei ${Math.round(r.gold.kills)} Kills/h, AH-Preise vom 30.12.2026</small></h3><table class="loot">${r.gold.top.map(x => `<tr><td>${item(x.id, x.name)}</td><td>${x.rate >= 0.1 ? Math.round(x.rate * 100) : num(x.rate * 100, 1)}%</td><td>${gold(x.each)}<small>${x.auction ? 'AH' : 'Vendor'}</small></td></tr>`).join('')}</table>` : ''}
    ${r.quests.length ? `<h3>Quests zu diesen Mobs <small>${r.quests.length}</small></h3><ul class="quests">${r.quests.map(q => `<li><i class="qm${q.first ? ' later' : ''}" title="${q.first ? 'Erst eine andere Quest nötig' : 'Kann angenommen werden'}">!</i><a href="${WH}quest=${q.id}" target="_blank" rel="noopener">${esc(q.name)}</a> <em>Level ${q.level}${q.elite ? ' Elite' : ''}</em><small>${q.giver ? `${esc(q.giver)}${q.zone ? `, ${esc(q.zone)}${q.x ? ` ${q.x.toFixed(1)}, ${q.y.toFixed(1)}` : ''}` : ''}` : ''}${q.xp ? ` · ${num(q.xp)} XP` : ''}${q.first ? ` · erst: ${esc(q.first)}` : ''}</small></li>`).join('')}</ul>` : ''}
    ${calc ? `<details class="calc"><summary>So entstehen die Punkte (Level ${level})</summary><table>${calc}</table><p class="dimtext">Die Punkte sind die XP pro Stunde im Vergleich: Der beste Spot auf diesem Level hat 100.</p></details>` : ''}
    ${r.flight ? `<p class="dimtext">Nächster Flight master: ${esc(r.flight.name)} ${r.flight.x}, ${r.flight.y}${r.flight.yards ? ` (${num(r.flight.yards)} yd)` : ''}</p>` : ''}`;
  d.hidden = false; d.scrollTop = 0;
  d.querySelector('.x').onclick = () => select(null);
  d.querySelectorAll('.bars button').forEach(b => { b.onclick = () => detail(s, +b.dataset.l); });
  d.querySelector('#fav').onclick = () => { S.favs = fav ? S.favs.filter(i => i !== s.id) : [...S.favs, s.id]; save(); detail(s, level); refresh(); drawArea(s, false); };
  d.querySelector('#share').onclick = e => copy(location.href, e.target);
  d.querySelector('#addroute').onclick = e => { route({ do: 'add', id: s.id, from: level }); tab('route'); };
  paintItems(d);
}
const link = () => history.replaceState(null, '', `#l=${S.lo}${S.range && S.hi > S.lo ? `-${S.hi}` : ''}&f=${S.side}${selected ? `&spot=${selected}` : ''}`);

// ------------------------------------------------------------------ route
let ROUTE = null, open = null;
function route(o = {}) {
  ROUTE = call('route', { start: S.lo, load: ROUTE ? undefined : S.route, favs: S.favs, ...o });
  S.route = ROUTE.text.split(';')[3] || ''; save();
  drawRoute();
}
function drawRoute() {
  const box = $('#p-route'), P = ROUTE.pieces, any = P.some(p => p.id);
  routeLayer.clearLayers();
  box.innerHTML = `<div class="rbtn"><button class="pri" id="rs">${any ? 'Lücken füllen' : 'Route vorschlagen'}</button><button id="rc" ${any ? '' : 'disabled'}>Leeren</button></div>
    <p class="dimtext">Ab Level ${S.lo} bis 60. Der Vorschlag nimmt für jedes Level den besten Spot, bevorzugt Favoriten und bleibt möglichst auf dem Kontinent.</p>
    <div class="lbar">${P.map((p, i) => `<button style="flex:${p.to - p.from + 1}" class="${p.good ? 'rt' + i % 6 : 'gap'}" title="${p.good ? esc(BY[p.id].name) : 'Offen'}" data-i="${i}">${range(p.from, p.to)}</button>`).join('')}</div>
    <ol class="stops">${P.map((p, i) => { const s = BY[p.id]; return `<li class="${p.good ? 'rt' + i % 6 : 'gap'}" data-i="${i}"><div class="sh"><b>${range(p.from, p.to)}</b><button class="sn">${p.good ? `${esc(s.name)}<small>${esc(s.zone)} · Mobs ${range(s.lo, s.hi)}</small>` : `Noch offen<small>${s ? `${esc(s.name)} gibt hier zu wenig XP` : 'Spot auswählen'}</small>`}</button>
      ${p.good ? `<span class="st"><button data-a="-" title="Ein Level früher">−</button><button data-a="+" title="Ein Level später">+</button><button data-a="x" title="Entfernen">×</button></span>` : ''}</div>${open === p.from ? '<div class="alt"></div>' : ''}</li>`; }).join('')}</ol>
    ${any ? `<div class="exp"><h4>Ins Addon übernehmen</h4><textarea readonly rows="3">${esc(ROUTE.text)}</textarea><button class="pri" id="rx">Text kopieren</button><p class="dimtext">Im Spiel: Destroza Grinding → Route → Import, einfügen, fertig.</p></div>` : ''}`;
  box.querySelector('#rs').onclick = () => { open = null; select(null); route({ do: 'suggest' }); fitRoute(); };
  box.querySelector('#rc').onclick = () => { open = null; route({ do: 'clear' }); };
  box.querySelector('#rx')?.addEventListener('click', e => copy(ROUTE.text, e.target));
  box.querySelectorAll('.lbar button').forEach(b => { b.onclick = () => { const p = P[b.dataset.i]; open = p.from; drawRoute(); box.querySelector(`.stops li[data-i="${b.dataset.i}"]`).scrollIntoView({ block: 'nearest', behavior: 'smooth' }); }; });
  box.querySelectorAll('.stops li').forEach(li => {
    const p = P[li.dataset.i], s = BY[p.id];
    li.querySelector('.sn').onclick = () => { open = open === p.from ? null : p.from; drawRoute(); if (p.good) select(p.id, true); };
    li.querySelectorAll('.st button').forEach(b => { b.onclick = () => b.dataset.a === 'x' ? route({ do: 'remove', id: s.id }) : route({ do: 'from', id: s.id, from: p.from + (b.dataset.a === '+' ? 1 : -1) }); });
    const alt = li.querySelector('.alt');
    if (alt) {
      alt.append(...call('choices', { from: p.from }).slice(0, 12).map(c => {
        const o = BY[c.id], b = el('button', c.id === p.id && p.good ? 'on' : '', `<b class="${tier(c.points)}">${c.points}</b><span>${esc(o.name)}<small>${esc(o.zone)} · ${range(o.lo, o.hi)}</small></span>`);
        b.onclick = () => { open = null; route({ do: 'use', id: c.id, from: p.from }); };
        return b;
      }));
    }
  });
  if (TAB !== 'route') return;
  const line = P.filter(p => p.good && zone(BY[p.id].map)).map(p => [p, at(BY[p.id].map, BY[p.id].x, BY[p.id].y)]);
  if (line.length > 1) L.polyline(line.map(x => x[1]), { color: '#0cd29f', weight: 2.5, opacity: 0.75, dashArray: '2 8', lineCap: 'round', interactive: false }).addTo(routeLayer);
  for (const [p, ll] of line) L.marker(ll, { zIndexOffset: 9000, icon: L.divIcon({ className: `stop rt${P.indexOf(p) % 6}`, html: `<span>${range(p.from, p.to)}</span>`, iconSize: [60, 24] }) }).on('click', () => select(p.id, true)).addTo(routeLayer);
}
function fitRoute() {
  const ll = ROUTE.pieces.filter(p => p.good && zone(BY[p.id].map)).map(p => at(BY[p.id].map, BY[p.id].x, BY[p.id].y));
  if (ll.length) map.flyToBounds(L.latLngBounds(ll).pad(0.2), { duration: 0.8 });
}

// ------------------------------------------------------------------ dungeons: quest XP of a boosted run
let DUNS = [], keep = null;       // keep: the quest that was clicked
const SIGN = { open: ['!', 'Kann angenommen werden'], later: ['!', 'Erst eine andere Quest nötig'], low: ['!', 'Dein Level ist zu niedrig'] };
const sign = s => `<i class="qs ${s}" title="${SIGN[s][1]}">${SIGN[s][0]}</i>`;
const where = p => !p ? 'nicht bekannt' : `${esc(p.name)}${p.map ? ` – ${esc(p.zone)} ${p.x.toFixed(1)}, ${p.y.toFixed(1)}` : p.inside ? ' – im Dungeon' : ''}`;
function dungeons() {
  DUNS = call('dungeons', { level: S.lo, side: S.side, skip: S.skip, keep: S.unskip });
  if (!DUNS.some(d => d.id === S.dungeon)) S.dungeon = DUNS.reduce((a, d) => d.sum.now > a.sum.now ? d : a).id;
  const best = DUNS.map(d => d.sum.now).sort((a, b) => b - a)[2] || 1;
  $('#p-dungeons').innerHTML = `<p class="dimtext dhint">Quest-XP pro Run auf Level ${S.lo}. Beim Boosten zählt nur die, Mobs geben dir keine.</p><ol class="duns">${DUNS.map(d => `<li data-id="${d.id}" class="${d.id === S.dungeon ? 'sel' : ''}${{ all: '', some: ' some', none: ' noq' }[d.sum.ready]}" title="${d.sum.ready === 'all' ? 'Alle Quests gehen auf deinem Level' : d.sum.nLow ? `${d.sum.nLow} Quest${d.sum.nLow === 1 ? '' : 's'} noch zu hoch, alle ab Level ${d.sum.from}` : 'Keine Quests für dich'}"><button><small>${range(d.lo, d.hi)}</small><span>${esc(d.name)}</span><b>${d.sum.now ? num(d.sum.now) : '–'}</b><em class="${d.sum.now >= best ? 'top' : ''}">${d.sum.now ? Math.round(d.sum.now / d.sum.max * 100) + '%' : ''}</em></button></li>`).join('')}</ol>`;
  $('#p-dungeons').querySelectorAll('li').forEach(li => { li.onclick = () => { S.dungeon = +li.dataset.id; keep = null; save(); dungeons(); if (innerWidth <= 900) document.body.classList.remove('list'); }; });
  dungeon(true);
}
function dungeon(fly) {
  const d = DUNS.find(x => x.id === S.dungeon), s = d.sum, box = $('#detail');
  const p = n => Math.round(n / s.max * 100) + '%';
  const PART = [['now', 'nNow', 'Run jetzt', 'Dungeon-Quests, die du sofort annehmen kannst'], ['pre', 'nPre', 'Quests davor', 'Draußen. Nötig für weitere Quests im Dungeon, oder sie schicken dich hin'], ['more', 'nMore', 'Dadurch frei', 'Dungeon-Quests, die es erst nach einer anderen Quest gibt'], ['after', 'nAfter', 'Folgequests', 'Draußen, nach dem Abgeben der Dungeon-Quests']];
  const line = q => { const child = ['pre', 'lead', 'next'].includes(q.kind);
    const tag = q.hint ? '<u class="h" title="Vorschlag: lohnt sich meistens nicht">Vorschlag</u>' : q.others ? `<u class="o" title="Braucht auch: ${esc(q.others.join(', '))}">${q.kind === 'run' ? 'mehrere Dungeons' : 'anderer Dungeon'}</u>` : q.again ? '<u class="o" title="Die Quest davor gibst du draußen ab">2. Run</u>' : q.share ? '<u title="Kann geteilt werden">share</u>' : '';
    return `<li data-id="${q.id}" class="${child ? 'child' : ''} ${q.state === 'low' ? 'islow' : ''} ${q.skip ? 'skip' : ''}"><i class="xx" role="button" tabindex="0" title="${q.skip ? 'Doch machen: zählt wieder mit' : 'Mache ich nicht: durchstreichen und aus der Summe nehmen'}">${q.skip ? '↺' : '✕'}</i><button>${sign(q.state)}<span>${child ? `<small>${{ pre: 'erst', lead: 'schickt dich hin', next: 'danach' }[q.kind]}</small> ` : ''}${esc(q.name)} <small>${q.state === 'low' ? `ab ${q.req}` : q.level}</small></span>${tag}<b>${q.est ? '~' : ''}${num(q.xp)}</b><em>${p(q.xp)}</em></button><div class="qi"></div></li>`; };
  const group = (t, l) => l.length ? `<h3>${t}</h3><ul class="dq">${l.map(line).join('')}</ul>` : '';
  let sect = 'run'; const g = { run: [], low: [], near: [], skip: [] };
  for (const q of d.quests) { if (q.kind === 'near') sect = 'near'; else if (q.kind === 'run') sect = q.skip ? 'skip' : q.state === 'low' ? 'low' : 'run'; g[sect].push(q); }
  box.innerHTML = `<h2>${esc(d.name)}</h2><p class="dimtext">Mobs ${range(d.lo, d.hi)}${d.zone ? ` · Eingang in ${esc(d.zone)} ${d.x.toFixed(1)}, ${d.y.toFixed(1)}` : ''}</p>
    <div class="dsum"><b>${s.est ? '~' : ''}${num(s.total)} XP</b><span>${p(s.total)} von Level ${S.lo}</span></div>
    <div class="dbar">${PART.map(x => `<i class="${x[0]}" style="width:${Math.min(100, s[x[0]] / s.max * 100)}%"></i>`).join('')}</div>
    <table class="dparts">${PART.map(x => `<tr title="${x[3]}"><td><i class="${x[0]}"></i>${x[2]}</td><td><small>${s[x[1]]} Quest${s[x[1]] === 1 ? '' : 's'}</small></td><td>${s[x[1]] ? num(s[x[0]]) + ' XP' : '–'}</td><td>${s[x[1]] ? p(s[x[0]]) : ''}</td></tr>`).join('')}</table>
    ${group('Dungeon-Quests', g.run)}${group('Erst ab höherem Level', g.low)}${group('Rund um den Dungeon, ohne Run <small>nicht in der Summe</small>', g.near)}
    ${group('Durchgestrichen <small>nicht in der Summe</small>', g.skip)}
    ${S.skip.length + S.unskip.length ? `<div class="skout"><span>${S.skip.length} durchgestrichen, alle Dungeons</span><button id="skcopy">Auswahl kopieren</button><button id="skall">Zurücksetzen</button></div>` : ''}
    <p class="dimtext">${sign('open')} kannst du annehmen ${sign('later')} erst eine andere Quest ${sign('low')} Level zu niedrig. Nur Quests, mit denen Spieler in WoW Forever gesehen wurden. ~ heißt: XP geschätzt. Ab 6 Level über der Quest gibt sie weniger, das ist schon abgezogen. Deine erledigten Quests kennt nur das Addon.</p>`;
  box.hidden = false; box.scrollTop = 0;
  box.querySelector('#skcopy')?.addEventListener('click', e => copy(`destroza-skip:${[...S.skip, ...S.unskip.map(i => -i)].join(',')}`, e.target));
  box.querySelector('#skall')?.addEventListener('click', () => { S.skip = []; S.unskip = []; save(); dungeons(); });
  const show = (q, pan) => {
    dunLayer.clearLayers();
    const mark = (pl, cls, html, text, size, z) => { if (!pl?.map || !zone(pl.map)) return null; const ll = at(pl.map, pl.x, pl.y); const m = L.marker(ll, { zIndexOffset: z, icon: L.divIcon({ className: `dm ${cls}`, html, iconSize: [size, size] }) }).addTo(dunLayer); if (text) m.bindTooltip(text, { permanent: true, direction: 'top', offset: [0, -size / 2], className: 'tip' }); return ll; };
    const door = mark(d, 'door', '', q ? '' : esc(d.name), 18, 100), to = [];
    for (const o of d.quests) if (o !== q) mark(o.from, `qs ${o.state}`, '!', '', 18, 200);
    if (q) {
      if (q.to?.map && (q.to.name !== q.from?.name)) to.push(mark(q.to, 'qs done', '?', `Abgeben: ${esc(q.to.name)}`, 28, 900));
      to.push(mark(q.from, `qs big ${q.state}`, '!', `${esc(q.from?.name)}`, 34, 1000));
    }
    const l = to.filter(Boolean); if (!l.length && door) l.push(door);
    if (pan && l.length) map.flyToBounds(L.latLngBounds(l), { duration: 0.5, maxZoom: [q?.from, q?.to].some(x => x?.map >= 1453 && x.map < 1460) ? 5.5 : l.length > 1 ? 4.5 : 4, paddingTopLeft: [60, 60], paddingBottomRight: [innerWidth > 900 ? 460 : 60, 60] });
  };
  const text = q => `<p>${esc(q.text || `Sprich mit ${q.to?.name || 'dem Nächsten'}.`)}</p><small>Von: ${q.item ? `startet mit Item ${esc(q.item)}` : where(q.from)}<br>Abgeben: ${where(q.to)}<br>Level ${q.level}, ab ${q.req} · ${q.share === true ? 'kann geteilt werden' : q.share === false ? 'kann nicht geteilt werden' : 'Teilen nicht bekannt'}${q.first ? `<br>Erst: ${esc(q.first)}` : ''}${q.others ? `<br>Braucht auch: ${esc(q.others.join(', '))}` : ''}</small> <a href="${WH}quest=${q.id}" target="_blank" rel="noopener">Wowhead</a>`;
  let t;
  box.querySelectorAll('.dq li').forEach(li => {
    const q = d.quests.find(x => x.id === +li.dataset.id);
    const openIt = () => { box.querySelectorAll('.dq li.on').forEach(x => { x.classList.remove('on'); x.querySelector('.qi').innerHTML = ''; }); li.classList.add('on'); li.querySelector('.qi').innerHTML = text(q); };
    li.querySelector('button').onclick = () => { const same = keep === q.id; keep = same ? null : q.id; if (same) { li.classList.remove('on'); li.querySelector('.qi').innerHTML = ''; show(null, true); } else { openIt(); show(q, true); } };
    const x = li.querySelector('.xx');
    x.onclick = () => { clearTimeout(t); const ids = [q.id, ...(q.skip && q.why || [])]; S.skip = S.skip.filter(i => !ids.includes(i)); S.unskip = S.unskip.filter(i => !ids.includes(i)); if (q.skip) S.unskip.push(...ids); else S.skip.push(q.id); const top = box.scrollTop; save(); dungeons(); box.scrollTop = top; };
    x.onkeydown = e => { if (e.key === 'Enter') x.onclick(); };
    li.querySelector('button').title = q.text || '';
    li.onmouseenter = () => { clearTimeout(t); t = setTimeout(() => show(q, true), 180); };
    li.onmouseleave = () => { clearTimeout(t); t = setTimeout(() => show(d.quests.find(x => x.id === keep), true), 250); };
    if (keep === q.id) openIt();
  });
  show(d.quests.find(x => x.id === keep), fly);
}

// ------------------------------------------------------------------ consumables, enchants
let PREP;
const prepArgs = () => ({ ...S.prep, role: S.prep.role || ROLE[S.class], level: S.lo });
function controls(kind) {
  const p = S.prep, opt = (list, v, t = x => x) => list.map(x => `<option value="${esc(x)}" ${String(x) === String(v) ? 'selected' : ''}>${esc(t(x))}</option>`).join('');
  const f = (label, key, html) => `<label>${label}<select data-k="${key}">${html}</select></label>`;
  return `<div class="ctl">${f('Rolle', 'role', PREP.roles.map(r => `<option value="${r.key}" ${r.key === (p.role || ROLE[S.class]) ? 'selected' : ''}>${r.name}</option>`).join(''))}
    ${kind === 'c' ? f('Spielzeit', 'hours', opt(PREP.hours, p.hours, h => `${h} Std.`)) + f('Tode einplanen', 'deaths', opt(PREP.deaths, p.deaths)) + f('Höchstens pro Buff', 'buffLimit', opt(PREP.limits, p.buffLimit, l => l === 'No limit' ? 'egal' : l))
      + f('Gourmand', 'gourmand', opt([0, 1, 2, 3], p.gourmand, g => `${g}/3`)) + `<label class="chk"><input type="checkbox" data-k="scrolls" ${p.scrolls ? 'checked' : ''}> Scrolls</label>`
    : f('Waffen', 'setup', opt(PREP.setups, p.setup, x => x.replace('Alt: ', ''))) + f('Höchstens pro Enchant', 'enchLimit', opt(PREP.limits, p.enchLimit, l => l === 'No limit' ? 'egal' : l))}</div>`;
}
function prepPage(kind) {
  PREP ??= call('prepinfo');
  const page = $('#page'), cons = kind === 'consumables', r = call(kind, prepArgs()), on = cons ? S.prep.on : S.prep.ench, pick = cons ? S.prep.pick : S.prep.enchPick;
  let sum = 0, unknown = false; const buy = {};
  const rows = r.rows.map(x => {
    const o = cons ? { id: x.id, name: x.item, cost: x.cost, kind: 'item' } : (() => { const p = x.options.find(q => q.picked); return { ...p, kind: p.item ? 'item' : 'spell' }; })();
    const noPrice = cons ? o.cost == null : o.unknown;
    if (x.active) {
      if (noPrice) unknown = true; sum += o.cost || 0;
      if (cons) buy[o.id] = { n: (buy[o.id]?.n || 0) + x.need, name: o.name };
    }
    const why = x.covered ? `deckt schon ${esc(x.covered)} ab` : x.tooDear ? 'teurer als dein Limit' : !x.on ? 'aus' : '';
    return `<tr class="${x.active ? '' : 'off'}"><td><input type="checkbox" data-on="${esc(x.key)}" ${x.on ? 'checked' : ''} aria-label="${esc(x.name)}"></td><td class="ln">${esc(x.name)}</td>
      <td>${item(o.id, o.name, o.kind)}${!cons && o.text ? `<small class="ef">${esc(o.text)}</small>` : ''}${why ? `<small class="ef">${why}</small>` : ''}</td>
      <td><select data-pick="${esc(x.key)}" aria-label="Anderes wählen">${x.options.map(q => `<option value="${q.id}" ${q.id === o.id ? 'selected' : ''}>${esc(q.name)}${q.text ? ` (${esc(q.text)})` : ''}</option>`).join('')}</select></td>
      ${cons ? `<td class="n">${x.need}×</td>` : ''}<td class="n">${noPrice && !o.cost ? '–' : gold(o.cost)}${!cons && noPrice && o.cost ? '+' : ''}</td></tr>`;
  }).join('');
  page.innerHTML = `<div class="inner"><h2>${cons ? 'Consumables' : 'Enchants'} für Level ${S.lo}</h2>
    <p class="dimtext">${cons ? 'Was du für eine Session brauchst: ein Item pro Buff, das stärkste unter deinem Preislimit. Die Werte stehen im Tooltip.' : 'Was sich auf Level-Gear lohnt, sortiert nach Nutzen für deine Rolle.'} Preise vom 30.12.2026 (Naowh, EU).</p>
    ${controls(cons ? 'c' : 'e')}
    <div class="tw"><table class="prep"><thead><tr><th></th><th>${cons ? 'Buff' : 'Slot'}</th><th>${cons ? 'Item' : 'Enchant'}</th><th>Alternative</th>${cons ? '<th class="n">Anzahl</th>' : ''}<th class="n">Preis</th></tr></thead><tbody>${rows}</tbody></table></div>
    <div class="sum"><span>Zusammen</span><b>${gold(sum)}</b>${unknown ? '<small>ohne Items, zu denen ein Preis fehlt</small>' : ''}${cons ? '<button class="pri" id="cl">Einkaufsliste kopieren</button>' : ''}</div></div>`;
  page.querySelectorAll('.ctl [data-k]').forEach(c => { c.onchange = () => { const key = c.dataset.k; S.prep[key] = c.type === 'checkbox' ? c.checked : ['hours', 'deaths', 'gourmand'].includes(key) ? +c.value : c.value; save(); prepPage(kind); }; });
  page.querySelectorAll('[data-on]').forEach(c => { c.onchange = () => { on[c.dataset.on] = c.checked; save(); prepPage(kind); }; });
  page.querySelectorAll('[data-pick]').forEach(c => { c.onchange = () => { pick[c.dataset.pick] = +c.value; save(); prepPage(kind); }; });
  page.querySelector('#cl')?.addEventListener('click', e => copy(Object.values(buy).map(b => `${b.n}x ${b.name}`).join('\n'), e.target));
  paintItems(page);
}

// ------------------------------------------------------------------ own measurements
function measureDialog(msg) {
  const d = $('#dlg'), r = loaded ? call('measure', { text: loaded }) : null;
  d.innerHTML = `<form method="dialog"><button class="x" aria-label="Schließen">×</button></form><h2>Eigene Messwerte</h2>
    <p>Das Addon misst im Spiel, wie schnell du wirklich bist. Mit dieser Datei rechnet die Seite mit deinem Tempo statt mit Durchschnittswerten. Sie bleibt in deinem Browser und wird nirgends hochgeladen.</p>
    <p class="path">_forever_ \\ WTF \\ Account \\ <i>Account</i> \\ <i>Realm</i> \\ <i>Charakter</i> \\ SavedVariables \\ <b>Destroza_Grinding.lua</b></p>
    <label class="drop"><input type="file" accept=".lua" hidden><b>Datei auswählen</b> oder hierher ziehen</label>${msg ? `<p class="warn">${msg}</p>` : ''}
    ${r ? `<h3>${r.spots.length} gemessene Spots <small>${S.stats ? 'aus deiner Datei' : 'von Destroza, Warrior. Damit rechnet die Seite, solange du keine eigene Datei lädst'}</small></h3><table class="ms">${r.spots.sort((a, b) => b.time - a.time).map(x => `<tr><td>${esc(BY[x.id].name)}<small>auf Level ${x.level || '?'}${x.counts ? '' : ', zählt noch nicht'}</small></td><td>${dur(x.time)}</td><td>${Math.round(x.kills / x.time * 3600)} Kills/h</td><td>${k(x.xp / x.time * 3600)} XP/h</td></tr>`).join('')}</table>${S.stats ? '<button id="mdel">Messwerte entfernen</button>' : ''}` : ''}
    <p class="dimtext">Ein Spot zählt ab 30 Minuten Messung zur Hälfte, ab 1 Stunde voll. Mit gleichmäßigem Tempo zählt er schon nach 10 Minuten zu einem Drittel und nach 30 Minuten voll. Das Spiel schreibt die Datei beim Ausloggen und bei /reload.</p>`;
  const take = async f => {
    if (!f) return;
    const text = await f.text(), o = call('measure', { text });
    if (o.error) { call('measure', { text: loaded || undefined }); return measureDialog(o.error === 'account' ? 'Das ist die Datei für den ganzen Account. Nimm die aus dem Ordner deines Charakters.' : 'Das ist keine gespeicherte Datei von Destroza Grinding.'); }
    S.stats = text;
    S.aoe = o.aoe ?? null;
    if (o.level) { S.lo = Math.min(59, o.level); S.hi = S.range ? Math.min(59, S.lo + 2) : S.lo; }
    if (!S.route && o.route) { S.route = o.route; ROUTE = null; }
    save(); all(); measureDialog();
  };
  d.querySelector('input').onchange = e => take(e.target.files[0]);
  const drop = d.querySelector('.drop');
  drop.ondragover = e => { e.preventDefault(); drop.classList.add('on'); };
  drop.ondragleave = () => drop.classList.remove('on');
  drop.ondrop = e => { e.preventDefault(); take(e.dataTransfer.files[0]); };
  d.querySelector('#mdel')?.addEventListener('click', () => { S.stats = null; save(); all(); measureDialog(); });
  if (!d.open) d.showModal();
}

// ------------------------------------------------------------------ the page
let TAB = 'spots';
function tab(t) {
  TAB = t;
  document.querySelectorAll('#tabs button').forEach(b => b.classList.toggle('on', b.dataset.tab === t));
  const page = t === 'consumables' || t === 'enchants';
  $('#page').hidden = !page;
  $('#p-spots').hidden = t === 'route' || t === 'dungeons'; $('#p-route').hidden = t !== 'route'; $('#p-dungeons').hidden = t !== 'dungeons';
  document.body.classList.toggle('dun', t === 'dungeons');
  if (t === 'dungeons') { selected = null; areaLayer.clearLayers(); link(); } else if (dunLayer) { dunLayer.clearLayers(); if (!selected) $('#detail').hidden = true; }
  document.body.classList.toggle('paged', page);
  document.body.classList.toggle('list', (t === 'route' || t === 'dungeons') && innerWidth <= 900);
  routeLayer.clearLayers();
  if (!page) { drawPins($('#q').value.trim() !== ''); map.invalidateSize(); }
  if (innerWidth <= 900 && t !== 'spots' && selected) select(null);
  if (page) prepPage(t); else if (t === 'route') route(); else if (t === 'dungeons') dungeons();
}
function form() {
  $('#lo').value = S.lo; $('#hi').value = S.hi;
  $('#lvtext').textContent = range(S.lo, S.hi);
  const f = v => (v - 5) / 54 * 100;
  $('#dual i').style.cssText = S.range ? `left:${f(S.lo)}%;right:${100 - f(S.hi)}%` : `left:0;right:${100 - f(S.lo)}%`;
  $('#hi').hidden = !S.range; $('#plan').classList.toggle('on', S.range); $('#plan').setAttribute('aria-pressed', S.range);
  $('#lvhint').hidden = !S.range;
  $('#lvm').disabled = S.lo <= 5; $('#lvp').disabled = S.lo >= 59;
  document.querySelectorAll('#faction button').forEach(b => b.classList.toggle('on', b.dataset.v === S.side));
  $('#class').value = S.class; $('#sort').value = S.sort; $('#min').value = S.min; $('#minout').textContent = S.min;
  document.querySelectorAll('#filters button, #also button').forEach(b => b.classList.toggle('on', !!S.filters[b.dataset.k]));
  document.querySelectorAll('#bonus button, #malus button, #style button').forEach(b => b.classList.toggle('on', b.dataset.k === 'layers' ? S.layers > 0 : b.dataset.k === 'aoe' ? PACE.aoe : S.bonus[b.dataset.k] !== false));
  $('#measure').classList.toggle('has', !!S.stats);
}
function all() {
  save(); setup(); form(); SPOTS.forEach(s => { delete s.gold; }); compute(); refresh(); link();
  if (selected) { detail(BY[selected], POINTS.get(selected)?.lv ?? S.lo); drawArea(BY[selected], false); }
  if (TAB === 'route') route(); else if (TAB === 'dungeons') dungeons(); else if (TAB !== 'spots') prepPage(TAB);
}
function wire() {
  $('#class').innerHTML = Object.entries(CLASSES).map(([v, n]) => `<option value="${v}">${n}</option>`).join('');
  const chips = (id, list, click) => $(id).append(...Object.entries(list).map(([key, f]) => { const b = el('button', '', f[0]); b.dataset.k = key; b.title = f[1]; b.onclick = () => click(key); return b; }));
  const filter = key => { S.filters[key] = !S.filters[key]; save(); form(); key === 'high' ? all() : refresh(); };
  const count = key => { if (S.bonus[key] === false) delete S.bonus[key]; else S.bonus[key] = false; all(); };
  chips('#filters', FILTERS, filter); chips('#also', ALSO, filter); chips('#bonus', BONUS, count); chips('#malus', MALUS, count);
  chips('#style', { layers: ['Layer-Wechsel', '10 Layer-Wechsel pro Stunde einplanen: jeder ist ein volles Camp, also zählt vor allem, wie viele Mobs dort stehen. Der Rest der Stunde rechnet mit dem Respawn.'], aoe: ['AoE-Pulls', 'An: dichte Camps rechnen mit deinem AoE-Tempo, alle anderen mit deinem Einzel-Tempo. Aus: überall dasselbe Tempo.'] },
    key => { if (key === 'layers') S.layers = S.layers ? 0 : 10; else S.aoe = !PACE.aoe; all(); });
  let t; const later = () => { clearTimeout(t); t = setTimeout(all, 90); };
  const level = v => { S.lo = Math.min(59, Math.max(5, v)); if (!S.range || S.hi < S.lo) S.hi = S.lo; form(); later(); };
  $('#lo').oninput = e => level(+e.target.value);
  const step = d => { if (S.range) S.hi = Math.min(59, S.hi + d); level(S.lo + d); };     // the range moves along
  $('#lvm').onclick = () => step(-1);
  $('#lvp').onclick = () => step(1);
  $('#plan').onclick = () => { S.range = !S.range; S.hi = S.range ? Math.min(59, S.lo + 3) : S.lo; all(); };
  $('#hi').oninput = e => { S.hi = +e.target.value; if (S.lo > S.hi) S.lo = S.hi; form(); later(); };
  document.querySelectorAll('#faction button').forEach(b => { b.onclick = () => { S.side = b.dataset.v; ROUTE = null; all(); }; });
  $('#class').onchange = e => { S.class = e.target.value; S.prep.role = null; all(); };
  $('#sort').onchange = e => { S.sort = e.target.value; save(); refresh(); };
  $('#min').oninput = e => { S.min = +e.target.value; $('#minout').textContent = S.min; save(); drawPins($('#q').value.trim() !== ''); };
  $('#q').oninput = refresh;
  document.querySelectorAll('#tabs button').forEach(b => { b.onclick = () => tab(b.dataset.tab); });
  $('#measure').onclick = () => measureDialog();
  $('#about').onclick = () => {
    $('#dlg').innerHTML = `<form method="dialog"><button class="x" aria-label="Schließen">×</button></form><h2>Über diese Seite</h2>
      <p>Fanprojekt von d3stroza, 100% vibecoded, aber ständig gepflegt. Die Seite rechnet mit denselben Dateien wie das Addon <a href="https://github.com/d3stroza/Destroza_Grinding" target="_blank" rel="noopener">Destroza Grinding</a>, die Punkte sind also gleich.</p>
      <p>Spawns, Loot, Health und Fähigkeiten stammen aus Classic-Daten (<a href="https://github.com/cmangos/classic-db" target="_blank" rel="noopener">cmangos</a>, Questie). In Forever kann einzelnes anders sein. Spots mit ✓ hat d3stroza mit seinem Warrior selbst gemessen, der Rest sind Schätzungen mit seinem Tempo. Mit einer eigenen Datei rechnet die Seite mit deinem.</p>
      <p>Karten- und Mob-Bilder: © Blizzard Entertainment, geladen von Wowhead. Zonen-Umrisse: <a href="https://github.com/openmap-world/openmap" target="_blank" rel="noopener">OpenMap</a> (MIT). Preise: Naowh Forever. Diese Seite gehört nicht zu Blizzard oder Wowhead.</p>`;
    $('#dlg').showModal();
  };
  $('#sidebtn').onclick = () => document.body.classList.toggle('list');
  $('#dlg').onclick = e => { if (e.target === e.currentTarget) e.currentTarget.close(); };
  addEventListener('keydown', e => { if (e.key === 'Escape' && !$('#dlg').open && selected) select(null); });
}

start().then(() => {
  wire(); buildMap(); form(); compute(); refresh();
  $('#load').remove();
  const want = hash.get('spot');
  if (BY[want]) select(want, true); else link();
}).catch(e => { console.error(e); $('#load').innerHTML = '<p>Die Seite konnte nicht geladen werden. Lade sie mit Strg + F5 neu.</p>'; });
