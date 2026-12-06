// CafeQ shared code: database client, session, helpers.
// Data lives in Supabase (Postgres). Every write goes through a database function (RPC)
// that checks the session token, so the browser can never edit orders directly.
import { createClient } from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm';

const SUPABASE_URL = 'https://bopdegfehtpvmolmxstt.supabase.co';
// Public "anon" key: safe in the browser. It can only read the menu, settings and today's
// orders, and call the RPC functions. Passwords and sessions are not readable with it.
const SUPABASE_KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImJvcGRlZ2ZlaHRwdm1vbG14c3R0Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY1Mjc0ODcsImV4cCI6MjExMjEwMzQ4N30.4cK5-eUtEhDjGNkJNw-ldRE07MMaVU4eZkFv0pW3ufg';

export const sb = createClient(SUPABASE_URL, SUPABASE_KEY, { auth: { persistSession: false } });

const KEY = 'cafeq.session';
export const session = {
  get() { try { return JSON.parse(localStorage.getItem(KEY)); } catch { return null; } },
  set(s) { localStorage.setItem(KEY, JSON.stringify(s)); },
  clear() { localStorage.removeItem(KEY); },
};

export async function rpc(fn, args = {}) {
  const { data, error } = await sb.rpc(fn, args);
  if (error) throw new Error(error.message.replace(/^.*?ERROR:\s*/, ''));
  return data;
}

// Check the stored token with the server; send the user to the right page otherwise.
export async function requireRole(role) {
  const s = session.get();
  if (!s) { location.replace('index.html'); return null; }
  try {
    const me = await rpc('me', { p_token: s.token });
    if (!me) throw new Error('expired');
    const ok = Array.isArray(role) ? role.includes(me.role) : !role || me.role === role;
    if (!ok) { location.replace(me.role === 'staff' ? 'staff.html' : 'order.html'); return null; }
    return { ...s, ...me };
  } catch { session.clear(); location.replace('index.html'); return null; }
}

export async function logout() {
  const s = session.get();
  if (s) { try { await rpc('logout', { p_token: s.token }); } catch {} }
  session.clear();
  location.replace('index.html');
}

export const rs = (n) => 'Rs ' + Number(n).toLocaleString('en-PK');
export const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
export const minsFromNow = (iso) => (new Date(iso) - Date.now()) / 60000;
export const minsSince = (iso) => (Date.now() - new Date(iso)) / 60000;
export const clockTime = (iso) => new Date(iso).toLocaleTimeString('en-PK', { hour: 'numeric', minute: '2-digit' });

export function toast(msg, kind = '') {
  let t = document.getElementById('toast');
  if (!t) { t = document.createElement('div'); t.id = 'toast'; t.setAttribute('role', 'status'); document.body.append(t); }
  t.className = 'toast show ' + kind;
  t.textContent = msg;
  clearTimeout(t._h);
  t._h = setTimeout(() => t.classList.remove('show'), 3200);
}

// Short two-tone chime made with the Web Audio API (no sound files needed).
let actx;
export function chime(high = false) {
  try {
    actx ??= new AudioContext();
    const notes = high ? [880, 1320] : [660, 880];
    notes.forEach((f, i) => {
      const o = actx.createOscillator(), g = actx.createGain();
      o.frequency.value = f; o.type = 'sine';
      g.gain.setValueAtTime(0.0001, actx.currentTime + i * 0.18);
      g.gain.exponentialRampToValueAtTime(0.25, actx.currentTime + i * 0.18 + 0.02);
      g.gain.exponentialRampToValueAtTime(0.0001, actx.currentTime + i * 0.18 + 0.4);
      o.connect(g).connect(actx.destination);
      o.start(actx.currentTime + i * 0.18); o.stop(actx.currentTime + i * 0.18 + 0.45);
    });
  } catch {}
}

// Subscribe to live database changes on a set of tables; calls onChange(table) on any insert/update/delete.
export function live(tables, onChange) {
  const ch = sb.channel('cafeq-' + Math.random().toString(36).slice(2));
  tables.forEach((t) => ch.on('postgres_changes', { event: '*', schema: 'public', table: t }, () => onChange(t)));
  ch.subscribe((status) => {
    const dot = document.getElementById('livedot');
    if (dot) dot.dataset.on = status === 'SUBSCRIBED' ? '1' : '0';
  });
  // Safety net: also refresh every 4 s, so screens stay in sync even if campus Wi-Fi blocks the live socket.
  setInterval(() => { if (!document.hidden) onChange('*'); }, 4000);
  return ch;
}

export async function todaysOrders() {
  const since = new Date(); since.setHours(0, 0, 0, 0);
  const { data, error } = await sb.from('orders').select('*').gte('created_at', since.toISOString()).order('created_at');
  if (error) throw error;
  // a missed pickup is stored as cancelled + no_show; show it as its own state
  return data.map((o) => (o.no_show ? { ...o, status: 'no_show' } : o));
}

// Hand-drawn line icons for menu items, one per kind of food.
export const OUTLETS = ['Munchies', 'Sip and Spice', 'Slow Pour', 'Mugs and Muffins', 'AU Deli', 'Donuts'];
const P = 'fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"';
export const ICONS = {
  cup: `<svg viewBox="0 0 32 32" ${P}><path d="M6 12h17v7a7 7 0 0 1-7 7h-3a7 7 0 0 1-7-7z"/><path d="M23 14h2a3 3 0 0 1 0 6h-2"/><path d="M11 4c-1 2 1 3 0 5M16 4c-1 2 1 3 0 5"/></svg>`,
  glass: `<svg viewBox="0 0 32 32" ${P}><path d="M8 7h16l-2 21H10z"/><path d="M9 13h14"/><path d="M19 3l-2 10"/></svg>`,
  bottle: `<svg viewBox="0 0 32 32" ${P}><path d="M13 3h6v4l2 3v17a2 2 0 0 1-2 2h-6a2 2 0 0 1-2-2V10l2-3z"/><path d="M11 15h10M11 22h10"/></svg>`,
  samosa: `<svg viewBox="0 0 32 32" ${P}><path d="M16 5L4 26h24z"/><path d="M11 18l3 3M17 15l3 3M14 23l2 2"/></svg>`,
  fries: `<svg viewBox="0 0 32 32" ${P}><path d="M7 14h18l-2 14H9z"/><path d="M10 14l-1-9M14 14V4M18 14V5M22 14l1-8"/></svg>`,
  roll: `<svg viewBox="0 0 32 32" ${P}><path d="M5 22L22 5a4 4 0 0 1 5 5L10 27a4 4 0 0 1-5-5z"/><path d="M13 14l5 5M17 10l5 5"/></svg>`,
  burger: `<svg viewBox="0 0 32 32" ${P}><path d="M5 14a11 8 0 0 1 22 0z"/><path d="M4 18h24"/><path d="M5 22h22v1a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4z"/></svg>`,
  sandwich: `<svg viewBox="0 0 32 32" ${P}><path d="M4 22L16 6l12 16z"/><path d="M4 22v4h24v-4"/><path d="M9 18h14"/></svg>`,
  muffin: `<svg viewBox="0 0 32 32" ${P}><path d="M8 16h16l-2 11H10z"/><path d="M7 16a9 7 0 0 1 18 0"/><path d="M13 21v3M19 21v3"/></svg>`,
  donut: `<svg viewBox="0 0 32 32" ${P}><circle cx="16" cy="16" r="11"/><circle cx="16" cy="16" r="4"/><path d="M10 9l1 1M21 8l-1 2M24 15h-2M9 20l2-1"/></svg>`,
  bowl: `<svg viewBox="0 0 32 32" ${P}><path d="M4 15h24a12 10 0 0 1-24 0z"/><path d="M12 27h8"/><path d="M10 11c2-3 4-3 6 0s4 3 6 0"/></svg>`,
};

// Let entrance animations play once, then stop them so live refreshes don't flicker.
setTimeout(() => { const st = document.createElement('style'); st.textContent = '.card,.order,.slip,.kpi,.panel,.item,.order .ticket{animation:none!important}.slip{animation:none}'; st.id = 'cq-settled'; document.head.append(st); }, 1500);
