{
'use strict';
const $ = s => document.querySelector(s);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const uid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
const DAY = 864e5;
const norm = s => String(s).trim().toLowerCase().replace(/^#/, '').replace(/\s+/g, '-').replace(/[^\p{L}\p{N}-]/gu, '');
const uniq = a => [...new Set(a.filter(Boolean))];

/* =========== storage =========== */
let db, dbReady;
function openDB() {
  return new Promise((res, rej) => {
    const r = indexedDB.open('murmur', 1);
    r.onupgradeneeded = () => {
      const d = r.result;
      d.createObjectStore('items', { keyPath: 'id' });
      d.createObjectStore('blobs', { keyPath: 'id' });
      d.createObjectStore('meta', { keyPath: 'key' });
    };
    r.onsuccess = () => res(r.result);
    r.onerror = () => rej(r.error);
  });
}
async function tx(store, mode, fn) {
  if (!db) db = await dbReady;
  return new Promise((res, rej) => {
    const t = db.transaction(store, mode), out = fn(t.objectStore(store));
    t.oncomplete = () => res(out && 'result' in out ? out.result : out);
    t.onerror = () => rej(t.error);
  });
}
const dbAll = s => tx(s, 'readonly', o => o.getAll());
const dbPut = (s, v) => tx(s, 'readwrite', o => o.put(v));
const dbDel = (s, k) => tx(s, 'readwrite', o => o.delete(k));
const dbGet = (s, k) => tx(s, 'readonly', o => o.get(k));

let items = [], spaces = [], settings = { previews: true, sr: true, aiKey: '' };
const saveSpaces = () => dbPut('meta', { key: 'spaces', value: spaces });
const saveSettings = () => dbPut('meta', { key: 'settings', value: settings });
const urls = new Map();
async function blobURL(id) {
  if (!id) return '';
  if (urls.has(id)) return urls.get(id);
  const b = await dbGet('blobs', id);
  if (!b) return '';
  const u = URL.createObjectURL(b.blob); urls.set(id, u); return u;
}
async function saveItem(it, quiet) {
  it.updated = Date.now();
  const i = items.findIndex(x => x.id === it.id);
  if (i < 0) items.unshift(it); else items[i] = it;
  await dbPut('items', it);
  if (!quiet) scheduleRender();
}
let rT; const scheduleRender = () => { clearTimeout(rT); rT = setTimeout(render, 30); };

/* =========== rich text =========== */
const OK_TAGS = new Set(['B', 'STRONG', 'I', 'EM', 'U', 'S', 'H3', 'P', 'DIV', 'BR', 'UL', 'OL', 'LI', 'A', 'BLOCKQUOTE', 'SPAN']);
function sanitize(html) {
  const t = document.createElement('template'); t.innerHTML = html || '';
  const walk = node => {
    [...node.childNodes].forEach(n => {
      if (n.nodeType === 3) return;
      if (n.nodeType !== 1 || !OK_TAGS.has(n.tagName)) {
        if (n.nodeType === 1 && !['SCRIPT', 'STYLE', 'IFRAME', 'OBJECT'].includes(n.tagName)) { walk(n); n.replaceWith(...n.childNodes); } else n.remove();
        return;
      }
      [...n.attributes].forEach(a => {
        const keep = (n.tagName === 'UL' && a.name === 'class' && a.value === 'checklist') || (n.tagName === 'LI' && a.name === 'data-done') || (n.tagName === 'A' && a.name === 'href' && /^https?:/i.test(a.value));
        if (!keep) n.removeAttribute(a.name);
      });
      walk(n);
    });
  };
  walk(t.content);
  return t.innerHTML;
}
function htmlToText(html) {
  const d = document.createElement('div'); d.innerHTML = sanitize(html);
  d.querySelectorAll('li').forEach(li => li.prepend(li.hasAttribute('data-done') ? '☑ ' : (li.closest('ul.checklist') ? '☐ ' : '• ')));
  d.querySelectorAll('br').forEach(b => b.replaceWith('\n'));
  d.querySelectorAll('p,div,li,h3').forEach(b => b.append('\n'));
  return d.textContent.replace(/\n{3,}/g, '\n\n').trim();
}
const textToHtml = t => esc(t).split('\n').map(l => `<div>${l || '<br>'}</div>`).join('');
function rtCommand(ed, cmd) {
  ed.focus();
  if (cmd === 'bold' || cmd === 'italic') document.execCommand(cmd);
  if (cmd === 'h3') document.execCommand('formatBlock', false, document.queryCommandValue('formatBlock') === 'h3' ? 'div' : 'h3');
  if (cmd === 'ul') document.execCommand('insertUnorderedList');
  if (cmd === 'check') {
    const sel = getSelection(), li = sel.anchorNode && (sel.anchorNode.nodeType === 1 ? sel.anchorNode : sel.anchorNode.parentElement).closest('li');
    if (li && li.parentElement.classList.contains('checklist')) { li.parentElement.classList.remove('checklist'); return; }
    if (li) { li.parentElement.classList.add('checklist'); return; }
    document.execCommand('insertUnorderedList');
    const n = getSelection().anchorNode, ul = n && (n.nodeType === 1 ? n : n.parentElement).closest('ul');
    if (ul) ul.classList.add('checklist');
  }
}
function wireEditor(ed, bar, onChange) {
  bar.onmousedown = e => e.preventDefault();
  bar.onclick = e => { const b = e.target.closest('[data-cmd]'); if (b) { rtCommand(ed, b.dataset.cmd); onChange?.(); } };
  ed.addEventListener('click', e => {
    const li = e.target.closest?.('ul.checklist > li');
    if (li && e.offsetX < 26) { li.toggleAttribute('data-done'); onChange?.(); }
  });
  ed.addEventListener('input', () => onChange?.());
  ed.addEventListener('paste', e => {
    const t = e.clipboardData?.getData('text/plain'); if (t == null) return;
    e.preventDefault(); document.execCommand('insertText', false, t);
  });
}

/* =========== on-device tagging + colors =========== */
const STOP = new Set('a about above after again against all also am an and any are as at be because been before being below between both but by can could did do does doing down during each few for from further get got had has have having he her here hers him his how i if in into is it its itself just let like me more most my myself need no nor not now of off on once only or other our ours out over own really same she should so some such than that the their them then there these they thing things this those through to too under until up very was we were what when where which while who whom why will with would you your yours yeah okay ok um uh going gonna want wanna today tomorrow make sure know think remember something maybe http https www com html'.split(' '));
const RULES = [
  ['todo', /\b(need to|have to|got to|must|remember to|don'?t forget|to ?do|buy|call|email|text|pick up|book|schedule|pay|send|finish|submit|follow up)\b/i],
  ['idea', /\b(idea|what if|could build|brainstorm|concept|imagine)\b/i],
  ['meeting', /\b(meeting|call with|sync|stand ?up|interview|presentation)\b/i],
  ['health', /\b(doctor|dentist|gym|workout|meds?|medicine|appointment|sleep|therapy|pharmacy)\b/i],
  ['money', /\$\s?\d|\b(pay|bill|rent|invoice|budget|bank|refund|salary|cost)\b/i],
  ['shopping', /\b(buy|grocer(y|ies)|store|order|amazon|costco)\b/i],
  ['work', /\b(work|boss|client|project|deadline|office|manager|team|report)\b/i],
  ['family', /\b(mom|dad|mother|father|sister|brother|kids?|son|daughter|wife|husband|grandma|grandpa|family)\b/i],
  ['time-sensitive', /\b(tomorrow|tonight|this (morning|afternoon|evening|week|weekend)|monday|tuesday|wednesday|thursday|friday|saturday|sunday|deadline|\d{1,2}(:\d\d)?\s?(am|pm))\b/i],
  ['recipe', /\b(recipe|ingredients|bake|cook|tbsp|tsp|oven)\b/i],
  ['travel', /\b(flight|hotel|trip|airport|passport|vacation|travel)\b/i],
  ['learn', /\b(read|book|article|podcast|learn|course|lecture)\b/i],
];
const IMPORTANT = /\b(important|urgent|asap|critical|crucial|don'?t forget|do not forget|priority)\b/i;
function localTags(it) {
  const text = [it.title, it.text, it.source, it.preview?.title, it.preview?.description].join(' ');
  const t = new Set();
  RULES.forEach(([tag, re]) => re.test(text) && t.add(tag));
  if (it.sub && !['note', 'other'].includes(it.sub)) t.add(it.sub);
  const freq = {};
  (text.toLowerCase().match(/\p{L}[\p{L}'-]{3,}/gu) || []).forEach(w => { if (!STOP.has(w)) freq[w] = (freq[w] || 0) + 1; });
  Object.entries(freq).sort((a, b) => b[1] - a[1] || b[0].length - a[0].length).slice(0, 2).forEach(([w]) => t.add(norm(w)));
  return [...t].slice(0, 6);
}
function retag(it) {
  const text = [it.title, it.text, it.source].join(' ');
  const ruleTags = RULES.filter(([, re]) => re.test(text)).map(([t]) => t);
  const auto = it.aiTags?.length ? uniq([...it.aiTags, ...ruleTags]) : localTags(it);
  it.autoTags = auto;
  it.tags = uniq([...(it.manualTags || []), ...auto.map(norm)]).filter(t => !(it.removedTags || []).includes(t));
}
const COLORS = { red: '#e0372b', orange: '#f08a24', yellow: '#f2c230', green: '#3d9b4f', teal: '#1f9e9a', blue: '#2f6fdc', purple: '#7d4bd1', pink: '#e8609c', brown: '#8a5a36', black: '#1a1a1a', gray: '#9a9a9a', white: '#f4f4f2' };
function colorName(r, g, b) {
  const max = Math.max(r, g, b) / 255, min = Math.min(r, g, b) / 255, l = (max + min) / 2, d = max - min;
  const s = d === 0 ? 0 : d / (1 - Math.abs(2 * l - 1));
  if (l < 0.14) return 'black';
  if (l > 0.9 && s < 0.4) return 'white';
  if (s < 0.16) return l > 0.75 ? 'white' : l < 0.25 ? 'black' : 'gray';
  let h = 0; const R = r / 255, G = g / 255, B = b / 255;
  if (max === R) h = 60 * (((G - B) / d) % 6); else if (max === G) h = 60 * ((B - R) / d + 2); else h = 60 * ((R - G) / d + 4);
  if (h < 0) h += 360;
  if (h < 14 || h >= 345) return l < 0.3 ? 'brown' : 'red';
  if (h < 40) return l < 0.42 ? 'brown' : 'orange';
  if (h < 66) return l < 0.35 ? 'brown' : 'yellow';
  if (h < 160) return 'green';
  if (h < 195) return 'teal';
  if (h < 255) return 'blue';
  if (h < 290) return 'purple';
  return 'pink';
}
async function extractColors(blob) {
  try {
    const bmp = await createImageBitmap(blob);
    const c = document.createElement('canvas'); c.width = c.height = 40;
    const g = c.getContext('2d', { willReadFrequently: true }); g.drawImage(bmp, 0, 0, 40, 40);
    const px = g.getImageData(0, 0, 40, 40).data, tally = {};
    for (let i = 0; i < px.length; i += 4) {
      const n = colorName(px[i], px[i + 1], px[i + 2]);
      (tally[n] ||= { n: 0, r: 0, g: 0, b: 0 }); const t = tally[n]; t.n++; t.r += px[i]; t.g += px[i + 1]; t.b += px[i + 2];
    }
    const hex = v => Math.round(v).toString(16).padStart(2, '0');
    return Object.entries(tally).filter(([, t]) => t.n >= 160).sort((a, b) => b[1].n - a[1].n).slice(0, 4)
      .map(([name, t]) => ({ name, hex: '#' + hex(t.r / t.n) + hex(t.g / t.n) + hex(t.b / t.n) }));
  } catch { return []; }
}
async function shrinkImage(file, max = 1600, q = .86) {
  try {
    const bmp = await createImageBitmap(file);
    const s = Math.min(1, max / Math.max(bmp.width, bmp.height));
    const c = document.createElement('canvas'); c.width = Math.round(bmp.width * s); c.height = Math.round(bmp.height * s);
    c.getContext('2d').drawImage(bmp, 0, 0, c.width, c.height);
    return await new Promise(r => c.toBlob(b => r(b || file), 'image/jpeg', q));
  } catch { return file; }
}
const b64of = blob => new Promise(r => { const f = new FileReader(); f.onload = () => r(f.result); f.readAsDataURL(blob); });

/* =========== links =========== */
const host = u => { try { return new URL(u).hostname.replace(/^www\./, ''); } catch { return ''; } };
function ytId(u) { const m = String(u).match(/(?:youtu\.be\/|youtube\.com\/(?:watch\?v=|shorts\/|embed\/))([\w-]{11})/); return m ? m[1] : ''; }
function guessSub(u) {
  const h = host(u);
  if (/youtube|youtu\.be|vimeo|tiktok|twitch|loom/.test(h)) return 'video';
  if (/amazon|etsy|ebay|shop|store|ikea|target|walmart|bestbuy|apple\.com\/shop/.test(h + new URL(u).pathname)) return 'product';
  if (/spotify|soundcloud|music\.apple|bandcamp/.test(h)) return 'music';
  if (/maps\.(google|apple)|goo\.gl\/maps/.test(h)) return 'place';
  return 'article';
}
async function fetchPreview(it) {
  const id = ytId(it.url);
  if (id) it.preview = { ...(it.preview || {}), image: `https://i.ytimg.com/vi/${id}/hqdefault.jpg`, site: 'YouTube' };
  if (!settings.previews || !navigator.onLine) return;
  try {
    const r = await fetch('https://api.microlink.io/?url=' + encodeURIComponent(it.url));
    const j = await r.json();
    if (j.status !== 'success') return;
    const d = j.data || {};
    it.preview = { title: d.title || '', description: d.description || '', image: d.image?.url || it.preview?.image || '', logo: d.logo?.url || '', site: d.publisher || host(it.url) };
    if (!it.title && d.title) it.title = d.title;
  } catch {}
}

/* =========== AI (optional, Claude) =========== */
let aiLoading;
function loadAI() {
  if (window.MurmurAI) return Promise.resolve(window.MurmurAI);
  return aiLoading ||= new Promise((res, rej) => {
    const s = document.createElement('script'); s.src = 'ai.js';
    s.onload = () => res(window.MurmurAI); s.onerror = () => { aiLoading = null; rej(new Error('AI module failed to load')); };
    document.head.appendChild(s);
  });
}
const aiQueue = new Set(); let aiBusy = false;
function queueAI(it) { if (!settings.aiKey) return; it.ai = 'pending'; aiQueue.add(it.id); runAI(); }
async function runAI() {
  if (aiBusy || !settings.aiKey || !navigator.onLine) return;
  aiBusy = true;
  try {
    const AI = await loadAI();
    for (const id of [...aiQueue]) {
      const it = items.find(i => i.id === id);
      aiQueue.delete(id);
      if (!it) continue;
      try {
        let image = null;
        if (it.kind === 'image' && it.blobId) {
          const b = (await dbGet('blobs', it.blobId))?.blob;
          if (b) { const small = await shrinkImage(b, 1024, .8); image = { mime: 'image/jpeg', b64: (await b64of(small)).split(',')[1] }; }
        }
        const r = await AI.enrich({ apiKey: settings.aiKey, item: { ...it, text: it.text }, image });
        const firstTime = !it.aiAt;
        if (!it.userTitle && r.title) it.title = r.title;
        it.summary = r.summary || '';
        it.aiTags = uniq((r.tags || []).map(norm)).slice(0, 7);
        if (r.category && r.category !== 'other' && it.kind !== 'voice' && it.kind !== 'quote') it.sub = r.category;
        if (r.price) it.price = r.price;
        if (r.image_text) it.ocr = r.image_text;
        if (r.image_description) it.desc = r.image_description;
        if (firstTime && r.important) it.starred = true;
        it.ai = 'done'; it.aiAt = Date.now();
        retag(it);
        await saveItem(it);
        if (current?.id === it.id) openDetail(it.id, true);
      } catch (e) {
        it.ai = e.kind === 'auth' || e.kind === 'refusal' ? 'error' : 'pending';
        it.aiErr = e.message;
        await saveItem(it, true);
        if (e.kind === 'auth') { toast(e.message + ' Check Settings.'); break; }
        if (e.kind === 'rate' || e.kind === 'offline') { aiQueue.add(id); break; }
      }
    }
  } catch (e) { toast(e.message); }
  aiBusy = false;
  scheduleRender();
}
addEventListener('online', () => { items.filter(i => i.ai === 'pending').forEach(i => aiQueue.add(i.id)); runAI(); });

/* =========== search =========== */
const TYPES = [['voice', 'Voice'], ['note', 'Notes'], ['image', 'Images'], ['link', 'Links'], ['article', 'Articles'], ['video', 'Videos'], ['product', 'Products'], ['quote', 'Quotes'], ['recipe', 'Recipes'], ['book', 'Books'], ['place', 'Places'], ['music', 'Music']];
function haystack(it) {
  return [it.kind, it.sub, it.title, it.text, it.summary, it.note, it.source, it.url, it.ocr, it.desc, it.price,
    it.preview?.title, it.preview?.description, it.preview?.site, ...(it.tags || []), ...(it.colors || []).map(c => c.name)].join(' ').toLowerCase();
}
function matches(it, q) {
  if (!q) return true;
  const sod = new Date(new Date().toDateString()).getTime();
  const hay = haystack(it);
  return (q.toLowerCase().match(/"[^"]+"|\S+/g) || []).every(raw => {
    const tok = raw.replace(/"/g, '');
    const [k, v] = tok.includes(':') ? [tok.slice(0, tok.indexOf(':')), tok.slice(tok.indexOf(':') + 1)] : ['', tok];
    if (k === 'is' || k === 'type') {
      if (v === 'important' || v === 'starred') return !!it.starred;
      if (v === 'done') return !!it.done;
      if (v === 'open') return !it.done;
      if (v === 'todo') return (it.tags || []).includes('todo') && !it.done;
      return it.kind === v || it.sub === v || (v === 'notes' && it.kind === 'note') || (v === 'images' && it.kind === 'image');
    }
    if (k === 'color') return (it.colors || []).some(c => c.name === v);
    if (k === 'site') return host(it.url).includes(v);
    if (k === 'space') { const s = spaces.find(x => norm(x.name) === v); return s ? inSpace(it, s) : false; }
    if (tok.startsWith('#')) return (it.tags || []).some(t => t.startsWith(tok.slice(1)));
    if (tok === 'today') return it.created >= sod;
    if (tok === 'yesterday') return it.created >= sod - DAY && it.created < sod;
    if (tok === 'week') return it.created >= sod - 6 * DAY;
    if (tok === 'month') return it.created >= sod - 30 * DAY;
    if (COLORS[tok] && (it.colors || []).some(c => c.name === tok)) return true;
    return hay.includes(tok);
  });
}
const inSpace = (it, s) => (it.spaces || []).includes(s.id) || (!!s.query && matches(it, s.query));

/* =========== rendering =========== */
const I = {
  star: '<svg viewBox="0 0 24 24"><path d="m12 3 2.7 5.6 6.1.8-4.5 4.2 1.1 6.1L12 16.8l-5.4 2.9 1.1-6.1-4.5-4.2 6.1-.8z"/></svg>',
  voice: '<svg viewBox="0 0 24 24"><rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21"/></svg>',
  note: '<svg viewBox="0 0 24 24"><path d="M6 3h9l4 4v14H6zM9 11h7M9 15h7"/></svg>',
  link: '<svg viewBox="0 0 24 24"><path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"/></svg>',
  image: '<svg viewBox="0 0 24 24"><rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="9" cy="10" r="1.6"/><path d="m21 16-5-5-9 8"/></svg>',
  quote: '<svg viewBox="0 0 24 24"><path d="M7 7h4v5c0 3-2 5-4 5M14 7h4v5c0 3-2 5-4 5"/></svg>',
};
const fmtDur = s => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;
function fmtDate(t) {
  const d = new Date(t), now = new Date();
  if (d.toDateString() === now.toDateString()) return 'Today, ' + d.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
  if (new Date(now - DAY).toDateString() === d.toDateString()) return 'Yesterday';
  return d.toLocaleDateString([], { month: 'short', day: 'numeric', year: d.getFullYear() === now.getFullYear() ? undefined : 'numeric' });
}
const bars = p => `<div class="bars">${(p || Array(40).fill(.2)).map(v => `<i style="height:${Math.max(10, Math.round(v * 100))}%"></i>`).join('')}</div>`;
const markHTML = it => it.starred ? `<span class="mark" title="Important">${I.star}</span>` : '';
function imgSrcAttr(it) {
  if (it.kind === 'image') return `data-blob="${esc(it.blobId)}"`;
  const p = it.preview?.image; return p && /^https:/i.test(p) ? `src="${esc(p)}"` : '';
}
function cardHTML(it) {
  const cls = `item${it.done ? ' done' : ''}`;
  const pend = it.ai === 'pending' ? '<i class="pending" title="Organizing…"></i>' : '';
  let card = '', cap = '';
  if (it.kind === 'voice') {
    card = `<div class="card voice">${markHTML(it)}<div class="pad">
      <div class="vhead"><span class="vplay"></span><span class="dur">${fmtDur(it.duration || 0)}</span></div>${bars((it.peaks || []).filter((_, i) => i % 5 !== 4))}
      ${it.userTitle || it.aiAt ? `<h3>${esc(it.title)}</h3>` : ''}
      <div class="tx">${esc(it.text || 'Voice note — tap to listen')}</div>
      ${it.summary ? `<div class="tldr">${esc(it.summary)}</div>` : ''}</div></div>`;
    cap = `${pend}<span>${esc(fmtDate(it.created))}</span>`;
  } else if (it.kind === 'image') {
    card = `<div class="card image">${markHTML(it)}<img class="cov" ${imgSrcAttr(it)} alt="${esc(it.desc || it.title || '')}" loading="lazy"></div>`;
    const dots = (it.colors || []).slice(0, 4).map(c => `<i style="background:${esc(c.hex)}"></i>`).join('');
    cap = `${pend}<span class="dots">${dots}</span><span>${esc(it.title || fmtDate(it.created))}</span>`;
  } else if (it.kind === 'link') {
    const src = imgSrcAttr(it), p = it.preview || {};
    card = `<div class="card link${src ? '' : ' bare'}">${markHTML(it)}
      ${src ? `<img class="cov" ${src} alt="" loading="lazy" onerror="this.remove()">` : ''}
      ${it.sub === 'video' && src ? '<div class="play"><i></i></div>' : ''}
      ${it.price ? `<span class="price">${esc(it.price)}</span>` : ''}
      <div class="pad"><div class="lt">${esc(it.title || p.title || it.url)}</div>
      ${(it.summary || p.description) && !src ? `<div class="ld">${esc(it.summary || p.description)}</div>` : ''}</div></div>`;
    cap = `${pend}<span>${esc(p.site || host(it.url))}</span>`;
  } else if (it.kind === 'quote') {
    card = `<div class="card quote">${markHTML(it)}<div class="pad"><span class="qm">“</span><blockquote>${esc(it.text)}</blockquote>${it.source ? `<div class="src">— ${esc(it.source)}</div>` : ''}</div></div>`;
  } else {
    const html = sanitize(it.html || textToHtml(it.text));
    card = `<div class="card note">${markHTML(it)}<div class="pad">${it.title ? `<h3>${esc(it.title)}</h3>` : ''}<div class="body${(it.text || '').length < 260 ? ' short' : ''}">${html}</div></div></div>`;
  }
  if (!cap && pend) cap = pend;
  return `<article class="${cls}" data-id="${esc(it.id)}">${card}${cap ? `<div class="cap">${cap}</div>` : ''}</article>`;
}
function hydrateImages(root) {
  root.querySelectorAll('img[data-blob]').forEach(async img => { img.src = await blobURL(img.dataset.blob); });
}

/* =========== views =========== */
let view = 'mind', spaceId = null, query = '';
function setView(v, sid = null) {
  view = v; spaceId = sid;
  document.querySelectorAll('.tab[data-view]').forEach(t => t.classList.toggle('on', t.dataset.view === (v === 'space' ? 'spaces' : v)));
  const h = v === 'mind' ? '' : v === 'space' ? 'space-' + sid : v === 'ser' ? 'serendipity' : v;
  if ((location.hash.slice(1) || '') !== h) history.replaceState(null, '', h ? '#' + h : location.pathname);
  scrollTo({ top: 0 });
  render();
}
function render() {
  const inGrid = view === 'mind' || view === 'space';
  $('#vMind').hidden = !inGrid; $('#vSpaces').hidden = view !== 'spaces'; $('#vSer').hidden = view !== 'ser';
  $('#searchwrap').hidden = !inGrid; if (!inGrid) $('#filters').hidden = true;
  $('#btnBack').hidden = view !== 'space';
  if (view === 'spaces') return renderSpaces();
  if (view === 'ser') return renderSer();
  const sp = view === 'space' ? spaces.find(s => s.id === spaceId) : null;
  if (view === 'space' && !sp) return setView('spaces');
  let list = sp ? items.filter(i => inSpace(i, sp)) : items;
  list = list.filter(i => matches(i, query)).sort((a, b) => b.created - a.created);
  $('#crumb').textContent = sp ? 'Spaces' : `${items.length} ${items.length === 1 ? 'thing' : 'things'} in your mind`;
  $('#spaceHead').hidden = !sp;
  if (sp) $('#spaceHead').innerHTML = `<h1>${esc(sp.name)}</h1><button class="ghost sm" id="spEdit">Edit</button><div class="q">${sp.query ? 'Fills itself with: ' + esc(sp.query) + ' · ' : ''}${list.length} ${list.length === 1 ? 'card' : 'cards'}</div>`;
  $('#grid').innerHTML = list.map(cardHTML).join('');
  hydrateImages($('#grid'));
  const em = $('#empty');
  em.hidden = list.length > 0;
  if (!list.length) em.innerHTML = !items.length
    ? `<h2>Your mind is empty, for now.</h2><p>Tap the ember button and say what’s on your mind. You can also save notes, links, quotes and pictures with Add.</p>`
    : sp && !query ? `<h2>Nothing here yet.</h2><p>Open any card and add it to “${esc(sp.name)}”, or edit this space’s search.</p>`
    : `<h2>Nothing matches.</h2><p>Try another word, a #tag, a colour, or type:link.</p>`;
}
function renderFilters() {
  const counts = {};
  items.forEach(i => (i.tags || []).forEach(t => counts[t] = (counts[t] || 0) + 1));
  const tags = Object.entries(counts).sort((a, b) => b[1] - a[1]).slice(0, 14).map(([t]) => t);
  const present = new Set(items.flatMap(i => [i.kind, i.sub]));
  const usedColors = new Set(items.flatMap(i => (i.colors || []).map(c => c.name)));
  const has = tok => query.split(/\s+/).includes(tok);
  const chip = (tok, label, icon = '') => `<button class="chip${has(tok) ? ' on' : ''}" data-tok="${esc(tok)}">${icon}${esc(label)}</button>`;
  $('#filters').innerHTML = `
    <div><h4>Quick</h4><div class="chiprow">${chip('is:important', 'Important', I.star)}${chip('is:todo', 'To-do')}${chip('today', 'Today')}${chip('week', 'This week')}${chip('month', 'This month')}</div></div>
    <div><h4>Types</h4><div class="chiprow">${TYPES.filter(([k]) => present.has(k)).map(([k, l]) => chip('type:' + k, l, I[k] || '')).join('') || '<span class="sub">Save a few things first.</span>'}</div></div>
    ${usedColors.size ? `<div><h4>Colours</h4><div class="chiprow">${Object.keys(COLORS).filter(c => usedColors.has(c)).map(c => `<button class="sw${has('color:' + c) ? ' on' : ''}" style="background:${COLORS[c]}" data-tok="color:${c}" aria-label="${c}"></button>`).join('')}</div></div>` : ''}
    ${tags.length ? `<div><h4>Tags</h4><div class="chiprow">${tags.map(t => chip('#' + t, '#' + t)).join('')}</div></div>` : ''}`;
}
function renderSpaces() {
  $('#crumb').textContent = '';
  const tiles = spaces.map(s => {
    const list = items.filter(i => inSpace(i, s)).sort((a, b) => b.created - a.created);
    const cells = list.slice(0, 4).map(it => {
      const src = imgSrcAttr(it);
      if (src) return `<img ${src} alt="">`;
      if (it.kind === 'voice') return `<div class="vb">${esc((it.title || it.text || '').slice(0, 60))}</div>`;
      return `<div>${esc((it.title || it.text || '').slice(0, 70))}</div>`;
    });
    while (cells.length < 4) cells.push('<div></div>');
    return `<button class="tile" data-space="${esc(s.id)}"><div class="col">${cells.join('')}</div><div class="nm">${esc(s.name)}</div><div class="ct">${list.length} ${list.length === 1 ? 'card' : 'cards'}${s.query ? ' · smart' : ''}</div></button>`;
  }).join('');
  $('#spaceGrid').innerHTML = tiles + `<button class="tile new" id="spNew"><div class="col"><svg viewBox="0 0 24 24"><path d="M12 5v14M5 12h14"/></svg></div><div class="nm">New space</div><div class="ct">Smart or hand-picked</div></button>`;
  hydrateImages($('#spaceGrid'));
}

/* serendipity */
let serDeck = [], serIdx = 0;
function buildDeck() {
  const now = Date.now();
  const pool = items.filter(i => !i.done && (!i.seenAt || now - i.seenAt > 7 * DAY));
  pool.sort((a, b) => (a.seenAt || a.created) - (b.seenAt || b.created));
  const older = pool.slice(0, 40);
  for (let i = older.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [older[i], older[j]] = [older[j], older[i]]; }
  serDeck = older.map(i => i.id); serIdx = 0;
}
function renderSer() {
  $('#crumb').textContent = '';
  if (!serDeck.length || serIdx >= serDeck.length) buildDeck();
  const it = items.find(i => i.id === serDeck[serIdx]);
  $('#serActs').hidden = !it;
  if (!it) {
    $('#serStage').innerHTML = `<div class="empty"><h2>You’re all caught up.</h2><p>${items.length ? 'You’ve looked at everything recently. Come back in a few days.' : 'Save a few things and they’ll resurface here.'}</p></div>`;
    return;
  }
  const days = Math.max(0, Math.round((Date.now() - it.created) / DAY));
  $('#serSub').textContent = `${serDeck.length - serIdx} left to revisit. Swipe right to keep, left to let go.`;
  $('#serStage').innerHTML = cardHTML(it).replace('<article class="item', '<article id="serCard" class="item') + `<div class="serdate">Saved ${days === 0 ? 'today' : days === 1 ? 'yesterday' : days + ' days ago'}</div>`;
  hydrateImages($('#serStage'));
}
async function serDecide(keep) {
  const id = serDeck[serIdx], it = items.find(i => i.id === id); if (!it) return;
  const el = $('#serCard');
  if (el) { el.style.transform = `translateX(${keep ? 120 : -120}%) rotate(${keep ? 12 : -12}deg)`; el.style.opacity = '0'; }
  await new Promise(r => setTimeout(r, 200));
  serIdx++;
  if (keep) { it.seenAt = Date.now(); await saveItem(it, true); renderSer(); }
  else { await deleteItem(it); renderSer(); }
}
$('#serKeep').onclick = () => serDecide(true);
$('#serLet').onclick = () => serDecide(false);
$('#serOpen').onclick = () => { const id = serDeck[serIdx]; if (id) openDetail(id); };
{
  let sx = 0, dx = 0, drag = false;
  const st = $('#serStage');
  st.addEventListener('pointerdown', e => { if (!$('#serCard')) return; drag = true; sx = e.clientX; dx = 0; $('#serCard').style.transition = 'none'; });
  st.addEventListener('pointermove', e => { if (!drag) return; dx = e.clientX - sx; const c = $('#serCard'); if (c) c.style.transform = `translateX(${dx}px) rotate(${dx / 20}deg)`; });
  const end = () => {
    if (!drag) return; drag = false;
    const c = $('#serCard'); if (!c) return; c.style.transition = '';
    if (Math.abs(dx) > 90) serDecide(dx > 0);
    else { c.style.transform = ''; if (Math.abs(dx) < 6) openDetail(serDeck[serIdx]); }
  };
  st.addEventListener('pointerup', end); st.addEventListener('pointercancel', end);
}

/* =========== sheets / toast =========== */
const openSheet = id => { $(id).hidden = false; };
const closeSheet = id => { $(id).hidden = true; };
document.querySelectorAll('.sheet').forEach(s => s.addEventListener('click', e => {
  if ((e.target === s && s.id !== 'recSheet') || e.target.closest('[data-close]')) closeSheet('#' + s.id);
}));
let toastTimer, undoFn;
function toast(msg, undo) {
  if (undoFn?.commit && undoFn !== undo) undoFn.commit();
  $('#toastText').textContent = msg; $('#toastUndo').hidden = !undo; undoFn = undo; $('#toast').hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { $('#toast').hidden = true; undoFn?.commit?.(); undoFn = null; }, 5000);
}
$('#toastUndo').onclick = () => { clearTimeout(toastTimer); $('#toast').hidden = true; const u = undoFn; undoFn = null; u?.(); };
async function deleteItem(it) {
  items = items.filter(i => i.id !== it.id);
  await dbDel('items', it.id);
  scheduleRender();
  const undo = async () => { await dbPut('items', it); items.push(it); render(); toast('Restored'); };
  undo.commit = () => it.blobId && dbDel('blobs', it.blobId).then(() => { const u = urls.get(it.blobId); if (u) { URL.revokeObjectURL(u); urls.delete(it.blobId); } });
  toast('Let go', undo);
}

/* =========== recorder =========== */
const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
const rec = { stream: null, mr: null, chunks: [], ctx: null, an: null, peaks: [], started: 0, acc: 0, paused: false, raf: 0, sr: null, finalText: '', sessionFinal: '', interim: '', active: false };
function pickMime() { return window.MediaRecorder ? ['audio/mp4', 'audio/webm;codecs=opus', 'audio/webm', 'audio/aac'].find(m => MediaRecorder.isTypeSupported?.(m)) || '' : ''; }
async function startRecording() {
  if (rec.active) return;
  if (!navigator.mediaDevices?.getUserMedia || !window.MediaRecorder) return toast('This browser can’t record audio. Use Safari on iOS 14.3 or later.');
  try { rec.stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true } }); }
  catch { return toast('Microphone blocked. Allow it in Settings › Safari › Microphone.'); }
  const mime = pickMime();
  rec.mr = new MediaRecorder(rec.stream, mime ? { mimeType: mime } : undefined);
  Object.assign(rec, { chunks: [], peaks: [], acc: 0, paused: false, finalText: '', sessionFinal: '', interim: '', active: true });
  rec.mr.ondataavailable = e => e.data.size && rec.chunks.push(e.data);
  rec.mr.start(1000);
  rec.started = performance.now();
  try {
    rec.ctx = new (window.AudioContext || window.webkitAudioContext)();
    const src = rec.ctx.createMediaStreamSource(rec.stream);
    rec.an = rec.ctx.createAnalyser(); rec.an.fftSize = 1024; src.connect(rec.an);
  } catch { rec.an = null; }
  $('#recStar').checked = false;
  $('#recSheet .rec-card').classList.remove('paused');
  $('#recPause').textContent = 'Pause';
  updateLive(); openSheet('#recSheet'); startSR(); loop();
  navigator.wakeLock?.request('screen').then(l => rec.lock = l).catch(() => {});
}
function startSR() {
  if (!SR || !settings.sr) return;
  try {
    const r = new SR();
    r.continuous = true; r.interimResults = true; r.lang = navigator.language || 'en-US';
    r.onresult = e => {
      let fin = '', interim = '';
      for (let i = 0; i < e.results.length; i++) { const t = e.results[i][0].transcript; if (e.results[i].isFinal) fin += t + ' '; else interim += t; }
      rec.sessionFinal = fin; rec.interim = interim; updateLive();
    };
    r.onend = () => {
      rec.finalText = (rec.finalText + ' ' + rec.sessionFinal + ' ' + rec.interim).replace(/\s+/g, ' ').trim();
      rec.sessionFinal = ''; rec.interim = '';
      if (rec.active && !rec.paused && rec.sr === r) setTimeout(() => rec.active && !rec.paused && startSR(), 150);
    };
    r.onerror = e => { if (/not-allowed|service-not-allowed/.test(e.error)) rec.sr = null; };
    rec.sr = r; r.start();
  } catch { rec.sr = null; }
}
function stopSR() { const r = rec.sr; rec.sr = null; try { r?.stop(); } catch {} }
const currentTranscript = () => (rec.finalText + ' ' + rec.sessionFinal + ' ' + rec.interim).replace(/\s+/g, ' ').trim();
function updateLive() {
  const fin = (rec.finalText + ' ' + rec.sessionFinal).trim();
  $('#live').innerHTML = fin || rec.interim ? `${esc(fin)} <span class="interim">${esc(rec.interim)}</span>`
    : `<span class="hint">${SR && settings.sr ? 'Listening… your words will appear here.' : 'Recording. You can type a transcript afterwards.'}</span>`;
  $('#live').scrollTop = 1e6;
}
const elapsed = () => rec.acc + (rec.paused ? 0 : (performance.now() - rec.started) / 1000);
let lastPeak = 0;
function loop() {
  const cv = $('#wave'), g = cv.getContext('2d');
  const W = cv.width = cv.clientWidth * devicePixelRatio, H = cv.height = cv.clientHeight * devicePixelRatio;
  const buf = new Uint8Array(1024);
  const tick = t => {
    if (!rec.active) return;
    $('#recTime').textContent = fmtDur(elapsed());
    if (rec.an && !rec.paused) {
      rec.an.getByteTimeDomainData(buf);
      let lv = 0; for (const v of buf) lv = Math.max(lv, Math.abs(v - 128) / 128);
      if (t - lastPeak > 100) { rec.peaks.push(lv); lastPeak = t; }
    }
    g.clearRect(0, 0, W, H); g.fillStyle = '#ff5b14';
    const show = rec.peaks.slice(-60), bw = W / 60;
    show.forEach((p, i) => { const h = Math.min(H, Math.max(4, p * H * 1.6)); g.fillRect(i * bw + bw * .2, (H - h) / 2, bw * .6, h); });
    rec.raf = requestAnimationFrame(tick);
  };
  rec.raf = requestAnimationFrame(tick);
}
function cleanupRec() {
  rec.active = false; cancelAnimationFrame(rec.raf); stopSR();
  rec.stream?.getTracks().forEach(t => t.stop());
  rec.ctx?.close?.().catch(() => {}); rec.lock?.release?.().catch(() => {});
  closeSheet('#recSheet');
}
function downsample(peaks, n = 40) {
  if (!peaks.length) return Array(n).fill(.15);
  const out = [], step = peaks.length / n, max = Math.max(...peaks, .05);
  for (let i = 0; i < n; i++) {
    const a = Math.floor(i * step), seg = peaks.slice(a, Math.max(Math.floor((i + 1) * step), a + 1));
    out.push(Math.round(Math.max(...seg) / max * 100) / 100);
  }
  return out;
}
async function stopRecording(save) {
  if (!rec.mr) return;
  const dur = elapsed(), mr = rec.mr; rec.mr = null;
  const done = new Promise(r => mr.onstop = r);
  try { if (mr.state !== 'inactive') mr.stop(); } catch {}
  stopSR();
  await Promise.race([done, new Promise(r => setTimeout(r, 1500))]);
  await new Promise(r => setTimeout(r, 300));
  const text = currentTranscript(), starred = $('#recStar').checked, peaks = downsample(rec.peaks);
  cleanupRec();
  if (!save) return toast('Recording discarded');
  const blob = new Blob(rec.chunks, { type: mr.mimeType || rec.chunks[0]?.type || 'audio/mp4' });
  const blobId = uid();
  await dbPut('blobs', { id: blobId, blob });
  const words = text.split(/\s+/).filter(Boolean);
  const it = { id: uid(), kind: 'voice', title: words.length ? words.slice(0, 7).join(' ') + (words.length > 7 ? '…' : '') : 'Voice note', text, blobId, mime: blob.type, duration: dur, peaks, created: Date.now(), starred: starred || IMPORTANT.test(text), done: false, spaces: currentSpace(), manualTags: [] };
  retag(it);
  await saveItem(it);
  queueAI(it);
  toast(text ? 'Saved to your mind' : 'Saved. Open it to add a transcript');
}
const currentSpace = () => view === 'space' && spaceId ? [spaceId] : [];
$('#btnRec').onclick = startRecording;
$('#recStop').onclick = () => stopRecording(true);
$('#recCancel').onclick = () => stopRecording(false);
$('#recPause').onclick = () => {
  if (!rec.mr) return;
  if (!rec.paused) { rec.acc = elapsed(); rec.paused = true; try { rec.mr.pause(); } catch {} stopSR(); $('#recPause').textContent = 'Resume'; }
  else { rec.paused = false; rec.started = performance.now(); try { rec.mr.resume(); } catch {} startSR(); $('#recPause').textContent = 'Pause'; }
  $('#recSheet .rec-card').classList.toggle('paused', rec.paused);
};
document.addEventListener('visibilitychange', () => { if (document.hidden && rec.active) stopRecording(true); });

/* =========== add =========== */
let addKind = 'note', addImage = null;
function setAddKind(k) {
  addKind = k;
  $('#addKind').querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.k === k));
  $('#addUrl').hidden = k !== 'link';
  $('#addDrop').hidden = k !== 'image';
  $('#addEditor').hidden = $('#addBar').hidden = k !== 'note';
  $('#addText').hidden = k !== 'quote';
  $('#addSource').hidden = k !== 'quote';
  $('#addTitle').hidden = k === 'quote';
  $('#addTitle').placeholder = k === 'note' ? 'Title' : k === 'link' ? 'Title (optional — filled in for you)' : 'Caption (optional)';
}
function openAdd(kind = 'note') {
  $('#addForm').reset(); $('#addEditor').innerHTML = ''; addImage = null; $('#addDrop').classList.remove('has');
  setAddKind(kind); openSheet('#addSheet');
}
$('#addKind').onclick = e => { const b = e.target.closest('button'); if (b) setAddKind(b.dataset.k); };
$('#btnAdd').onclick = () => openAdd();
wireEditor($('#addEditor'), $('#addBar'));
async function setAddImage(file) {
  addImage = await shrinkImage(file);
  $('#addPreview').src = URL.createObjectURL(addImage); $('#addDrop').classList.add('has');
}
$('#addFile').onchange = e => { const f = e.target.files[0]; if (f) setAddImage(f); };
$('#btnPaste').onclick = async () => {
  try {
    if (navigator.clipboard.read) {
      for (const ci of await navigator.clipboard.read()) {
        const type = ci.types.find(t => t.startsWith('image/'));
        if (type) { setAddKind('image'); return setAddImage(await ci.getType(type)); }
      }
    }
    const t = (await navigator.clipboard.readText()).trim();
    if (!t) return toast('Clipboard is empty');
    if (/^https?:\/\/\S+$/i.test(t)) { setAddKind('link'); $('#addUrl').value = t; }
    else if (addKind === 'quote') $('#addText').value = t;
    else { setAddKind('note'); $('#addEditor').innerHTML = textToHtml(t); }
  } catch { toast('Couldn’t read the clipboard. Long-press a field and tap Paste.'); }
};
$('#addForm').onsubmit = async e => {
  e.preventDefault();
  const title = $('#addTitle').value.trim();
  const it = { id: uid(), kind: addKind, title, userTitle: !!title, created: Date.now(), starred: $('#addStar').checked, done: false, spaces: currentSpace(), manualTags: uniq($('#addTags').value.split(',').map(norm)) };
  if (addKind === 'note') {
    it.html = sanitize($('#addEditor').innerHTML); it.text = htmlToText(it.html);
    if (!it.text && !title) return toast('Write something first');
  }
  if (addKind === 'quote') { it.text = $('#addText').value.trim(); it.source = $('#addSource').value.trim(); if (!it.text) return toast('Add the quote first'); }
  if (addKind === 'link') {
    let url = $('#addUrl').value.trim();
    if (!url) return toast('Paste a link first');
    if (!/^https?:\/\//i.test(url)) url = 'https://' + url;
    try { new URL(url); } catch { return toast('That doesn’t look like a link'); }
    it.url = url; it.sub = guessSub(url);
  }
  if (addKind === 'image') {
    if (!addImage) return toast('Choose a photo first');
    it.blobId = uid(); await dbPut('blobs', { id: it.blobId, blob: addImage });
    it.colors = await extractColors(addImage);
  }
  if (IMPORTANT.test((it.title || '') + ' ' + (it.text || ''))) it.starred = true;
  retag(it);
  closeSheet('#addSheet');
  await saveItem(it);
  toast('Saved to your mind');
  if (it.kind === 'link') { await fetchPreview(it); retag(it); await saveItem(it); }
  queueAI(it);
};
// paste anywhere (not in a field) → save image or link straight away
document.addEventListener('paste', async e => {
  if (e.target.closest?.('input,textarea,[contenteditable]') || !$('#addSheet').hidden) return;
  const file = [...(e.clipboardData?.files || [])].find(f => f.type.startsWith('image/'));
  const text = e.clipboardData?.getData('text/plain')?.trim();
  if (!file && !text) return;
  e.preventDefault();
  if (file) { openAdd('image'); await setAddImage(file); }
  else if (/^https?:\/\/\S+$/i.test(text)) { openAdd('link'); $('#addUrl').value = text; }
  else { openAdd('note'); $('#addEditor').innerHTML = textToHtml(text); }
});

/* =========== detail =========== */
let current = null;
async function openDetail(id, keepScroll) {
  const it = items.find(i => i.id === id); if (!it) return;
  current = it;
  const wrap = $('#detailWrap'), sc = wrap.scrollTop;
  const media = it.blobId ? await blobURL(it.blobId) : '';
  const p = it.preview || {};
  const aiTagSet = new Set((it.aiTags || []).map(norm));
  const tagsHTML = (it.tags || []).map(t => `<span class="tg${aiTagSet.has(t) && !(it.manualTags || []).includes(t) ? ' ai' : ''}">#${esc(t)}<button data-untag="${esc(t)}" aria-label="Remove tag ${esc(t)}">×</button></span>`).join('');
  const spaceChips = spaces.map(s => {
    const smart = !!s.query && matches(it, s.query), on = (it.spaces || []).includes(s.id);
    return `<button class="chip${on || smart ? ' on' : ''}" data-tspace="${esc(s.id)}" ${smart && !on ? 'title="In this space by its search"' : ''}>${esc(s.name)}</button>`;
  }).join('');
  let body = '';
  if (it.kind === 'note') body = `<div class="rt-bar" id="dBar"><button data-cmd="bold" aria-label="Bold"><b>B</b></button><button data-cmd="italic" aria-label="Italic"><i>I</i></button><button data-cmd="h3" aria-label="Heading">H</button><button data-cmd="ul" aria-label="List">•</button><button data-cmd="check" aria-label="Checklist">☐</button></div><div class="rt" id="dRT" contenteditable="true" data-ph="Write…">${sanitize(it.html || textToHtml(it.text))}</div>`;
  if (it.kind === 'voice') body = `<audio controls preload="metadata" src="${esc(media)}"></audio><div class="block"><h4>Transcript</h4><textarea id="dText" rows="6" placeholder="Type or dictate what you said">${esc(it.text)}</textarea></div>`;
  if (it.kind === 'quote') body = `<textarea id="dText" class="qtext" rows="4">${esc(it.text)}</textarea><input id="dSource" placeholder="Source" value="${esc(it.source)}">`;
  $('#detail').innerHTML = `
    ${it.kind === 'image' ? `<div class="media"><img src="${esc(media)}" alt="${esc(it.desc || '')}"></div>` : ''}
    ${it.kind === 'link' && p.image && /^https:/.test(p.image) ? `<div class="media"><img src="${esc(p.image)}" alt="" onerror="this.parentNode.remove()">${it.sub === 'video' ? '<div class="play"><i></i></div>' : ''}</div>` : ''}
    ${it.kind !== 'quote' ? `<input id="dTitle" class="dtitle" placeholder="Untitled" value="${esc(it.title)}">` : ''}
    ${it.kind === 'link' ? `<a class="open" href="${esc(it.url)}" target="_blank" rel="noopener">${esc(p.site || host(it.url))} ↗</a>${p.description && !it.summary ? `<p class="sub">${esc(p.description)}</p>` : ''}` : ''}
    ${it.summary || settings.aiKey ? `<div class="block tldrb"><h4>TL;DR ${settings.aiKey ? `<button data-act="ai">${it.ai === 'pending' ? 'Organizing…' : it.summary ? 'Redo' : 'Summarize'}</button>` : ''}</h4><p>${esc(it.summary || (it.ai === 'error' ? it.aiErr || 'Couldn’t organize this one.' : 'Not summarized yet.'))}</p></div>` : ''}
    ${body}
    ${it.ocr ? `<div class="block"><h4>Text in image</h4><p class="ocr">${esc(it.ocr)}</p></div>` : ''}
    <div class="block"><h4>Tags</h4><div class="tagedit">${tagsHTML}<input id="dTagIn" placeholder="Add tag" enterkeyhint="done" autocapitalize="off"></div></div>
    ${it.colors?.length ? `<div class="block"><h4>Colours</h4><div class="swrow">${it.colors.map(c => `<button style="background:${esc(c.hex)}" data-color="${esc(c.name)}" aria-label="Find more ${esc(c.name)}"></button>`).join('')}</div></div>` : ''}
    <div class="block"><h4>Mind notes</h4><textarea id="dNote" rows="3" placeholder="Add a note to yourself…">${esc(it.note)}</textarea></div>
    <div class="block"><h4>Spaces <button data-act="newspace">New space</button></h4><div class="chiprow">${spaceChips || '<span class="sub">No spaces yet.</span>'}</div></div>
    <div class="meta"><span>Saved ${esc(new Date(it.created).toLocaleString([], { dateStyle: 'medium', timeStyle: 'short' }))}${it.kind === 'voice' ? ' · ' + fmtDur(it.duration || 0) : ''}</span>${it.url ? `<span style="overflow-wrap:anywhere">${esc(it.url)}</span>` : ''}${it.desc ? `<span>${esc(it.desc)}</span>` : ''}</div>`;
  $('#dStarBtn').classList.toggle('on', !!it.starred);
  $('#dDoneBtn').classList.toggle('on', !!it.done);
  wrap.hidden = false;
  if (keepScroll) wrap.scrollTop = sc; else wrap.scrollTop = 0;
  if (it.kind === 'note') wireEditor($('#dRT'), $('#dBar'), () => { clearTimeout(commitDetail.t); commitDetail.t = setTimeout(commitDetail, 400); });
}
async function commitDetail() {
  const it = current; if (!it || $('#detailWrap').hidden) return;
  if ($('#dTitle')) { const t = $('#dTitle').value.trim(); if (t !== it.title) { it.title = t; it.userTitle = true; } }
  if ($('#dRT')) { it.html = sanitize($('#dRT').innerHTML); it.text = htmlToText(it.html); }
  if ($('#dText')) it.text = $('#dText').value.trim();
  if ($('#dSource')) it.source = $('#dSource').value.trim();
  it.note = $('#dNote').value.trim();
  await saveItem(it, true);
}
async function closeDetail() { await commitDetail(); $('#detailWrap').hidden = true; current = null; render(); }
$('#detail').addEventListener('input', e => { if (e.target.id === 'dTagIn') return; clearTimeout(commitDetail.t); commitDetail.t = setTimeout(commitDetail, 400); });
$('#detail').addEventListener('keydown', async e => {
  if (e.target.id !== 'dTagIn' || !(e.key === 'Enter' || e.key === ',')) return;
  e.preventDefault();
  const t = norm(e.target.value); if (!t) return;
  current.manualTags = uniq([...(current.manualTags || []), t]);
  current.removedTags = (current.removedTags || []).filter(x => x !== t);
  retag(current); await commitDetail(); await saveItem(current, true);
  await openDetail(current.id, true); $('#dTagIn')?.focus();
});
$('#detail').addEventListener('click', async e => {
  const it = current; if (!it) return;
  const un = e.target.closest('[data-untag]')?.dataset.untag;
  if (un) {
    it.manualTags = (it.manualTags || []).filter(t => t !== un);
    it.removedTags = uniq([...(it.removedTags || []), un]);
    retag(it); await commitDetail(); await saveItem(it, true); return openDetail(it.id, true);
  }
  const sp = e.target.closest('[data-tspace]')?.dataset.tspace;
  if (sp) {
    const s = new Set(it.spaces || []); s.has(sp) ? s.delete(sp) : s.add(sp); it.spaces = [...s];
    await commitDetail(); await saveItem(it, true); return openDetail(it.id, true);
  }
  const col = e.target.closest('[data-color]')?.dataset.color;
  if (col) { await closeDetail(); setView('mind'); setQuery('color:' + col); return; }
  const act = e.target.closest('[data-act]')?.dataset.act;
  if (act === 'ai') { await commitDetail(); queueAI(it); openDetail(it.id, true); }
  if (act === 'newspace') { await commitDetail(); openSpaceEditor(null, it.id); }
});
$('#detailWrap').querySelector('.dbar').addEventListener('click', async e => {
  const act = e.target.closest('[data-act]')?.dataset.act, it = current; if (!act || !it) return;
  if (act === 'close') return closeDetail();
  await commitDetail();
  if (act === 'star') { it.starred = !it.starred; await saveItem(it, true); $('#dStarBtn').classList.toggle('on', it.starred); }
  if (act === 'done') { it.done = !it.done; await saveItem(it, true); $('#dDoneBtn').classList.toggle('on', it.done); toast(it.done ? 'Marked done' : 'Marked open'); }
  if (act === 'share') {
    const text = [it.title, it.kind === 'quote' ? `“${it.text}”${it.source ? ' — ' + it.source : ''}` : it.text, it.summary].filter(Boolean).join('\n\n');
    try {
      if (it.kind === 'image' && it.blobId && navigator.canShare) {
        const b = (await dbGet('blobs', it.blobId)).blob, f = new File([b], 'image.jpg', { type: b.type });
        if (navigator.canShare({ files: [f] })) return await navigator.share({ files: [f], title: it.title || 'Image' });
      }
      if (navigator.share) return await navigator.share({ title: it.title || undefined, text: text || undefined, url: it.url || undefined });
      await navigator.clipboard.writeText([text, it.url].filter(Boolean).join('\n')); toast('Copied');
    } catch (err) { if (err.name !== 'AbortError') toast('Couldn’t share'); }
  }
  if (act === 'delete') { $('#detailWrap').hidden = true; current = null; await deleteItem(it); }
});

/* =========== search + filters wiring =========== */
function setQuery(q) { query = q.trim(); $('#q').value = query ? query + ' ' : ''; $('#qClear').hidden = !query; if (!$('#filters').hidden) renderFilters(); render(); }
$('#q').addEventListener('input', e => { query = e.target.value.trim(); $('#qClear').hidden = !query; renderFilters(); scheduleRender(); });
$('#q').addEventListener('focus', () => { renderFilters(); $('#filters').hidden = false; });
$('#q').addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === 'Escape') { e.target.blur(); $('#filters').hidden = true; } });
$('#qClear').onclick = () => { setQuery(''); $('#filters').hidden = true; };
$('#filters').addEventListener('mousedown', e => e.preventDefault());
$('#filters').addEventListener('click', e => {
  const tok = e.target.closest('[data-tok]')?.dataset.tok; if (!tok) return;
  const parts = query.split(/\s+/).filter(Boolean);
  setQuery(parts.includes(tok) ? parts.filter(p => p !== tok).join(' ') : [...parts, tok].join(' '));
});
document.addEventListener('click', e => { if (!e.target.closest('.top')) $('#filters').hidden = true; });
$('#grid').addEventListener('click', e => { const c = e.target.closest('.item'); if (c) openDetail(c.dataset.id); });
document.querySelectorAll('.tab[data-view]').forEach(t => t.onclick = () => setView(t.dataset.view));
$('#btnBack').onclick = () => setView('spaces');

/* =========== spaces =========== */
let editingSpace = null, spaceFor = null;
const IDEAS = [['To-do', 'is:todo'], ['Important', 'is:important'], ['Voice notes', 'type:voice'], ['Reading list', 'type:article'], ['Watch later', 'type:video'], ['Wishlist', 'type:product'], ['Recipes', '#recipe'], ['Ideas', '#idea'], ['Work', '#work'], ['Inspiration', 'type:image']];
function openSpaceEditor(id, forItem = null) {
  editingSpace = id ? spaces.find(s => s.id === id) : null; spaceFor = forItem;
  $('#spaceFormTitle').textContent = editingSpace ? 'Edit space' : 'New space';
  $('#spaceName').value = editingSpace?.name || ''; $('#spaceQuery').value = editingSpace?.query || '';
  $('#spaceDelete').hidden = !editingSpace;
  $('#spaceIdeas').innerHTML = editingSpace ? '' : IDEAS.filter(([n]) => !spaces.some(s => s.name === n)).map(([n, q]) => `<button type="button" class="chip" data-idea="${esc(n)}" data-q="${esc(q)}">${esc(n)}</button>`).join('');
  updateSpaceCount(); openSheet('#spaceSheet');
}
function updateSpaceCount() {
  const q = $('#spaceQuery').value.trim();
  $('#spaceCount').textContent = q ? `${items.filter(i => matches(i, q)).length} cards match right now, and new ones will join automatically.` : 'Leave the search empty to add cards by hand.';
}
$('#spaceQuery').oninput = updateSpaceCount;
$('#spaceIdeas').onclick = e => { const b = e.target.closest('[data-idea]'); if (!b) return; $('#spaceName').value = b.dataset.idea; $('#spaceQuery').value = b.dataset.q; updateSpaceCount(); };
$('#spaceForm').onsubmit = async e => {
  e.preventDefault();
  const name = $('#spaceName').value.trim(); if (!name) return toast('Give it a name');
  const q = $('#spaceQuery').value.trim();
  let s = editingSpace;
  if (s) Object.assign(s, { name, query: q }); else { s = { id: uid(), name, query: q, created: Date.now() }; spaces.push(s); }
  await saveSpaces();
  if (spaceFor) { const it = items.find(i => i.id === spaceFor); if (it && !matches(it, q || '\u0000')) { it.spaces = uniq([...(it.spaces || []), s.id]); await saveItem(it, true); } }
  closeSheet('#spaceSheet');
  if (spaceFor && current) openDetail(current.id, true); else setView('space', s.id);
};
$('#spaceDelete').onclick = async () => {
  if (!editingSpace) return;
  const s = editingSpace; spaces = spaces.filter(x => x.id !== s.id); await saveSpaces();
  closeSheet('#spaceSheet'); setView('spaces');
  const undo = async () => { spaces.push(s); await saveSpaces(); render(); };
  toast(`Deleted “${s.name}”. Its cards are still in your mind.`, undo);
};
$('#spaceGrid').addEventListener('click', e => {
  if (e.target.closest('#spNew')) return openSpaceEditor(null);
  const t = e.target.closest('[data-space]'); if (t) setView('space', t.dataset.space);
});
$('#spaceHead').addEventListener('click', e => { if (e.target.id === 'spEdit') openSpaceEditor(spaceId); });

/* =========== settings =========== */
function renderAIStatus() {
  const has = !!settings.aiKey;
  $('#aiKey').value = has ? settings.aiKey.slice(0, 10) + '••••••••' : '';
  $('#aiRemove').hidden = !has; $('#aiAll').hidden = !has;
  const n = items.filter(i => !i.aiAt).length;
  $('#aiStatus').textContent = has ? `On, using Claude. ${n ? n + ' cards not organized yet.' : 'Everything is organized.'}` : 'Off. Murmur tags things on your phone instead.';
}
$('#btnSettings').onclick = async () => {
  renderAIStatus();
  $('#optPreview').checked = settings.previews; $('#optSR').checked = settings.sr;
  try {
    const est = await navigator.storage?.estimate?.(), persisted = await navigator.storage?.persisted?.();
    $('#storageInfo').textContent = `${items.length} cards` + (est ? ` · ${(est.usage / 1048576).toFixed(1)} MB used` : '') + (persisted ? ' · storage protected' : '');
  } catch { $('#storageInfo').textContent = `${items.length} cards`; }
  openSheet('#setSheet');
};
$('#aiSave').onclick = async () => {
  const k = $('#aiKey').value.trim();
  if (!k || k.includes('••')) return toast('Paste your API key first');
  if (!/^sk-ant-/.test(k)) return toast('That doesn’t look like an Anthropic API key');
  settings.aiKey = k; await saveSettings(); renderAIStatus();
  toast('Key saved. New saves will be organized.');
  loadAI().catch(e => toast(e.message));
};
$('#aiRemove').onclick = async () => { settings.aiKey = ''; await saveSettings(); renderAIStatus(); toast('Key removed'); };
$('#aiAll').onclick = () => { items.filter(i => !i.aiAt).forEach(i => { i.ai = 'pending'; aiQueue.add(i.id); }); runAI(); render(); toast('Organizing in the background…'); renderAIStatus(); };
$('#optPreview').onchange = e => { settings.previews = e.target.checked; saveSettings(); };
$('#optSR').onchange = e => { settings.sr = e.target.checked; saveSettings(); };
$('#btnExport').onclick = async () => {
  const blobs = await dbAll('blobs');
  const data = { app: 'murmur', version: 2, exported: Date.now(), items, spaces, blobs: await Promise.all(blobs.map(async b => ({ id: b.id, data: await b64of(b.blob) }))) };
  const d = new Date(), name = `murmur-backup-${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}.json`;
  const file = new File([JSON.stringify(data)], name, { type: 'application/json' });
  if (navigator.canShare?.({ files: [file] })) { try { await navigator.share({ files: [file], title: 'Murmur backup' }); return; } catch (err) { if (err.name === 'AbortError') return; } }
  const a = document.createElement('a'); a.href = URL.createObjectURL(file); a.download = name; a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
};
$('#importFile').onchange = async e => {
  const f = e.target.files[0]; if (!f) return;
  try {
    const data = JSON.parse(await f.text());
    if (data.app !== 'murmur') throw 0;
    for (const b of data.blobs || []) await dbPut('blobs', { id: b.id, blob: await (await fetch(b.data)).blob() });
    let n = 0;
    for (const it of data.items || []) if (!items.some(i => i.id === it.id)) { await dbPut('items', it); items.push(it); n++; }
    for (const s of data.spaces || []) if (!spaces.some(x => x.id === s.id)) spaces.push(s);
    await saveSpaces(); render(); toast(`Imported ${n} new cards`);
  } catch { toast('That file isn’t a Murmur backup'); }
  e.target.value = '';
};

/* =========== boot =========== */
function routeFromHash() {
  const h = location.hash.slice(1);
  if (h === 'record') { history.replaceState(null, '', location.pathname); setTimeout(startRecording, 300); return setView('mind'); }
  if (h === 'spaces') return setView('spaces');
  if (h === 'serendipity') return setView('ser');
  if (h.startsWith('space-')) return setView('space', h.slice(6));
  setView('mind');
}
async function boot() {
  try {
    dbReady = openDB(); db = await dbReady;
    items = await dbAll('items');
    spaces = (await dbGet('meta', 'spaces'))?.value || [];
    settings = { ...settings, ...((await dbGet('meta', 'settings'))?.value || {}) };
    // migrate v1 cards (auto-tag fields)
    for (const it of items) if (!it.autoTags || it.kind === 'link' && !it.sub) { if (it.kind === 'link' && !it.sub) it.sub = guessSub(it.url); retag(it); dbPut('items', it); }
  } catch { toast('Storage unavailable — notes won’t be kept. Turn off Private Browsing.'); }
  routeFromHash();
  addEventListener('hashchange', routeFromHash);
  navigator.storage?.persist?.().catch(() => {});
  if ('serviceWorker' in navigator && location.protocol === 'https:') navigator.serviceWorker.register('sw.js').catch(() => {});
  if (settings.aiKey) { items.filter(i => i.ai === 'pending').forEach(i => aiQueue.add(i.id)); runAI(); }
}
boot();
}
