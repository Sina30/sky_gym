const isFiveM = typeof GetParentResourceName === 'function';
const resource = isFiveM ? GetParentResourceName() : 'sky_gym';
const $ = (id) => document.getElementById(id);
const RING = 263.9;

const ICONS = {
    dumbbell: 'M2 10h2V8h2v8H4v-2H2v-4zm4-3h2v10H6V7zm10 0h2v10h-2V7zm2 1h2v2h2v4h-2v2h-2V8zM8 11h8v2H8v-2z',
    heart: 'M12 21s-7.5-4.6-9.6-9.2C1 8.6 3 5 6.4 5c2 0 3.6 1.2 4.6 2.6C12 6.2 13.6 5 15.6 5 19 5 21 8.6 19.6 11.8 17.5 16.4 12 21 12 21z',
    trophy: 'M7 3h10v2h3v3a4 4 0 0 1-4 4h-.3A5 5 0 0 1 13 14.9V18h3v3H8v-3h3v-3.1A5 5 0 0 1 8.3 12H8a4 4 0 0 1-4-4V5h3V3zm0 4H6v1a2 2 0 0 0 1 1.7V7zm10 0v2.7A2 2 0 0 0 18 8V7h-1z',
    'id-card': 'M3 5h18v14H3V5zm2 2v10h14V7H5zm2 2h4v4H7V9zm6 0h4v2h-4V9zm0 3h3v2h-3v-2z',
    info: 'M11 7h2v2h-2V7zm0 4h2v6h-2v-6zm1-9a10 10 0 1 0 0 20 10 10 0 0 0 0-20z',
};

const state = { data: null, skills: { max: 100, labels: { strength: 'Kraft', stamina: 'Ausdauer' } }, membership: null };
const timers = {};

// ------------------------------------------------------------
// Kommunikation mit Lua
// ------------------------------------------------------------
async function post(name, body = {}) {
    if (!isFiveM) return { ok: true, data: state.data };
    try {
        const res = await fetch(`https://${resource}/${name}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(body),
        });
        return await res.json();
    } catch (e) {
        return null;
    }
}

// ------------------------------------------------------------
// Hilfsfunktionen
// ------------------------------------------------------------
const show = (el, on = true) => el.classList.toggle('show', on);
const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const withKeys = (text) => esc(text).replace(/\[([^\]]+)\]/g, '<span class="k">$1</span>');
const fmt1 = (v) => (Number(v) || 0).toFixed(1).replace('.', ',');
const pct = (v, max) => `${Math.max(0, Math.min(100, ((Number(v) || 0) / max) * 100))}%`;
const svg = (name) => `<svg viewBox="0 0 24 24"><path d="${ICONS[name] || ICONS.info}"/></svg>`;

function later(key, ms, fn) {
    clearTimeout(timers[key]);
    timers[key] = setTimeout(fn, ms);
}

function toast(title, text, type = 'info', icon) {
    const el = document.createElement('div');
    el.className = `toast ${type}`;
    el.innerHTML = `<span class="toast-icon">${svg(icon || (type === 'warning' ? 'heart' : type === 'success' ? 'trophy' : 'info'))}</span>
        <div><div class="toast-title"></div><div class="toast-text"></div></div>`;
    el.querySelector('.toast-title').textContent = title || '';
    el.querySelector('.toast-text').textContent = text || '';
    $('toasts').appendChild(el);
    setTimeout(() => {
        el.classList.add('out');
        setTimeout(() => el.remove(), 300);
    }, 4500);
}

// ------------------------------------------------------------
// HUD
// ------------------------------------------------------------
function setEnergy(value, max) {
    $('energy-fill').style.width = pct(value, max);
    $('energy').classList.toggle('low', value / max < 0.2);
    show($('energy'));
}

function renderPanel(rows, prompts) {
    const rowsEl = $('panel-rows');
    const before = [...rowsEl.querySelectorAll('.row-value')].map((v) => v.textContent);
    rowsEl.innerHTML = rows.map((r) => `<div class="row"><span class="row-label">${esc(r.label)}</span><span class="row-value">${esc(r.value)}</span></div>`).join('');
    rowsEl.querySelectorAll('.row-value').forEach((v, i) => {
        if (before[i] !== undefined && before[i] !== v.textContent && i === 0) v.classList.add('bump');
    });
    $('panel-prompts').innerHTML = prompts.map((p) => `<div class="prompt">${esc(p.label)} <span class="k">${esc(p.key)}</span></div>`).join('');
    show($('panel'));
}

function rep(msg) {
    $('rep-text').textContent = '+1 Wdh.';
    $('rep-gain').textContent = msg.gained ? `+${(msg.gained).toFixed(2).replace('.', ',')} ${msg.skill || ''}` : '';
    show($('rep'));
    later('rep', 1400, () => show($('rep'), false));
}

function hint(text) {
    $('hint').innerHTML = withKeys(text);
    show($('hint'));
    later('hint', 7000, () => show($('hint'), false));
}

function beat(msg) {
    const ring = $('ring');
    ring.classList.remove('good', 'bad');
    const win = Math.max(0.05, Math.min(0.9, msg.window || 0.3));
    const w = $('ring-window');
    w.style.strokeDasharray = `${win * RING} ${RING}`;
    w.style.strokeDashoffset = `${-(1 - win) * RING}`;
    const fill = $('ring-fill');
    fill.style.transition = 'none';
    fill.style.strokeDashoffset = RING;
    void fill.getBoundingClientRect();
    fill.style.transition = `stroke-dashoffset ${msg.duration}s linear`;
    fill.style.strokeDashoffset = 0;
    show(ring);
}

function beatResult(msg) {
    const ring = $('ring');
    ring.classList.add(msg.good ? 'good' : 'bad');
    later('ring', 280, () => show(ring, false));
}

function trainingStart() {
    clearTimeout(timers.hide);
}

function trainingStop() {
    show($('panel'), false);
    show($('ring'), false);
    show($('hint'), false);
    later('hide', 4000, () => show($('energy'), false));
}

// ------------------------------------------------------------
// Statistik & Mitgliedschaft
// ------------------------------------------------------------
function membershipLeft(d) {
    if (!d || !d.membershipActive) return null;
    const secs = d.membershipUntil - d.now;
    const days = Math.floor(secs / 86400);
    const hours = Math.floor((secs % 86400) / 3600);
    return days > 0 ? `${days} T ${hours} Std` : `${hours} Std`;
}

function renderStats() {
    const d = state.data || {};
    const max = state.skills.max || 100;
    $('st-strength-label').textContent = state.skills.labels?.strength || 'Kraft';
    $('st-stamina-label').textContent = state.skills.labels?.stamina || 'Ausdauer';
    $('st-strength').textContent = fmt1(d.strength);
    $('st-stamina').textContent = fmt1(d.stamina);
    $('st-strength-bar').style.width = pct(d.strength, max);
    $('st-stamina-bar').style.width = pct(d.stamina, max);
    $('st-reps').textContent = d.totalReps || 0;
    $('st-energy').textContent = Math.floor(d.energy ?? 100);
    const left = membershipLeft(d);
    $('st-member').textContent = left || 'Inaktiv';
    $('st-member').classList.toggle('active', !!left);
    $('st-buy').textContent = left ? 'Verlängern' : 'Mitglied werden';
}

function openStats(msg) {
    if (msg.data) state.data = msg.data;
    if (msg.skills) state.skills = msg.skills;
    state.membership = msg.membership;
    $('st-buy').classList.toggle('hidden', msg.membership && msg.membership.enabled === false);
    renderStats();
    $('stats').classList.remove('hidden');
}

function openMembership(msg) {
    if (msg.data) state.data = msg.data;
    $('ms-price').textContent = `$${Number(msg.price).toLocaleString('de-DE')}`;
    $('ms-days').textContent = `${msg.days} Tage`;
    const left = membershipLeft(state.data);
    $('ms-until').textContent = left ? `Noch aktiv: ${left} – wird verlängert` : '';
    const wrap = $('ms-accounts');
    wrap.innerHTML = '';
    Object.entries(msg.accounts || {}).forEach(([key, label]) => {
        const btn = document.createElement('button');
        btn.className = 'btn';
        btn.textContent = label;
        btn.addEventListener('click', () => buy(key, wrap));
        wrap.appendChild(btn);
    });
    $('stats').classList.add('hidden');
    $('membership').classList.remove('hidden');
}

async function buy(account, wrap) {
    wrap.querySelectorAll('button').forEach((b) => (b.disabled = true));
    const res = await post('buyMembership', { account });
    wrap.querySelectorAll('button').forEach((b) => (b.disabled = false));
    if (res && res.ok) {
        if (res.data) state.data = res.data;
        closeAll();
    }
}

function closeAll() {
    $('stats').classList.add('hidden');
    $('membership').classList.add('hidden');
    post('close');
}

document.querySelectorAll('[data-close]').forEach((b) => b.addEventListener('click', closeAll));
$('st-buy').addEventListener('click', () => {
    const m = state.membership || {};
    openMembership({ price: m.price ?? 500, days: m.days ?? 7, accounts: m.accounts || { money: 'Bargeld', bank: 'Bank' }, data: state.data });
});
document.addEventListener('keyup', (e) => { if (e.key === 'Escape') closeAll(); });

// ------------------------------------------------------------
// Nachrichten aus Lua
// ------------------------------------------------------------
window.addEventListener('message', (e) => {
    const msg = e.data || {};
    switch (msg.action) {
        case 'training:start': trainingStart(msg); break;
        case 'training:stop': trainingStop(); break;
        case 'panel': renderPanel(msg.rows || [], msg.prompts || []); break;
        case 'energy': setEnergy(msg.value, msg.max); break;
        case 'rep': rep(msg); break;
        case 'hint': hint(msg.text); break;
        case 'beat': beat(msg); break;
        case 'beat:result': beatResult(msg); break;
        case 'stats:open': openStats(msg); break;
        case 'membership:open': openMembership(msg); break;
        case 'toast': toast(msg.title, msg.text, msg.type, msg.icon); break;
    }
});

// ------------------------------------------------------------
// Vorschau im Browser (außerhalb von FiveM): ?demo=hold | cardio | stats | membership
// ------------------------------------------------------------
if (!isFiveM) {
    document.body.style.background = "#3b4b52 url('') center/cover";
    document.body.style.backgroundImage = 'linear-gradient(160deg, #6c8a8f 0%, #3c5258 45%, #2a3438 100%)';
    const send = (m) => window.postMessage(m, '*');
    const now = Math.floor(Date.now() / 1000);
    const demo = { strength: 34.6, stamina: 21.3, totalReps: 412, energy: 64, membershipActive: true, membershipUntil: now + 4 * 86400 + 7200, now };
    const mode = new URLSearchParams(location.search).get('demo') || 'hold';
    if (mode === 'hold') {
        send({ action: 'training:start', mode: 'hold' });
        send({ action: 'energy', value: 64, max: 100 });
        send({ action: 'hint', text: 'Halte [LMB], um die Bewegung auszuführen. Loslassen pausiert, erneut halten für die Rückbewegung.' });
        let reps = 7;
        send({ action: 'panel', rows: [{ label: 'Wdh.', value: `${reps} / 12` }], prompts: [{ label: 'Ziehen', key: 'LMB' }, { label: 'Aufstehen', key: 'X' }] });
        setTimeout(() => {
            reps += 1;
            send({ action: 'rep', gained: 0.12, skill: 'Kraft' });
            send({ action: 'energy', value: 60, max: 100 });
            send({ action: 'panel', rows: [{ label: 'Wdh.', value: `${reps} / 12` }], prompts: [{ label: 'Zurück', key: 'LMB' }, { label: 'Aufstehen', key: 'X' }] });
        }, 800);
        setTimeout(() => send({ action: 'toast', title: 'Krafttraining', text: 'Du brauchst Zeit, um dich zu erholen', type: 'warning', icon: 'heart' }), 1000);
    } else if (mode === 'cardio') {
        send({ action: 'training:start', mode: 'cardio' });
        send({ action: 'energy', value: 82, max: 100 });
        send({ action: 'panel', rows: [{ label: 'Score', value: '5 / 30' }, { label: 'Programm', value: '37%' }], prompts: [{ label: 'Takt', key: 'SPACE' }, { label: 'Aufstehen', key: 'X' }] });
        send({ action: 'beat', duration: 1.4, window: 0.3 });
    } else if (mode === 'stats') {
        send({ action: 'stats:open', data: demo, skills: { max: 100, labels: { strength: 'Kraft', stamina: 'Ausdauer' } }, membership: { enabled: true } });
    } else if (mode === 'membership') {
        send({ action: 'membership:open', price: 500, days: 7, accounts: { money: 'Bargeld', bank: 'Bank' }, data: { ...demo, membershipActive: false } });
    }
}
