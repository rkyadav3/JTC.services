// The inventory (v0.18, Rules R34): items, stock, customers and suppliers, bills, purchases, payments and reports.
// Every row is private to the business. The database works out all totals; the sums here are only the live preview.
import { rpc } from './db.js';

export const invOverview = () => rpc('inv_overview');
export const invList = (archived = false) => rpc('inv_list', { p_q: '', p_archived: archived });
export const invSaveItem = (p) => rpc('inv_save_item', { p });
export const invArchiveItem = (id, on) => rpc('inv_archive_item', { p_id: id, p_on: on });
export const invImportItems = (rows) => rpc('inv_import_items', { p: rows });
export const invMove = (id, kind, qty, note) => rpc('inv_move', { p_item: id, p_kind: kind, p_qty: qty, p_note: note || '' });
export const invMoves = (id = null) => rpc('inv_moves_list', { p_item: id });
export const invSettings = () => rpc('inv_settings_get');
export const invSaveSettings = (p) => rpc('inv_save_settings', { p });
export const invParties = (archived = false) => rpc('inv_parties_list', { p_archived: archived });
export const invSaveParty = (p) => rpc('inv_save_party', { p });
export const invDocs = (p = {}) => rpc('inv_docs_list', { p });
export const invDoc = (id) => rpc('inv_doc', { p_id: id });
export const invSaveDoc = (p) => rpc('inv_save_doc', { p });
export const invCancelDoc = (id, reason) => rpc('inv_cancel_doc', { p_id: id, p_reason: reason || '' });
export const invAddPayment = (p) => rpc('inv_add_payment', { p });
export const invRemovePayment = (id) => rpc('inv_remove_payment', { p_id: id });
export const invReport = (from, to) => rpc('inv_report', { p_from: from, p_to: to });

// What a member bought that opens its own working page instead of the plain "what you have" page (R34.1)
export const TOOL_PAGES = { inventory: '/inventory', billing: '/inventory?tab=bills' };

export const today = () => new Date(Date.now() + 5.5 * 3600e3).toISOString().slice(0, 10);
export const METHODS = [['cash', 'Cash'], ['upi', 'UPI'], ['bank', 'Bank transfer'], ['card', 'Card'], ['cheque', 'Cheque'], ['other', 'Other']];
export const methodLabel = (m) => METHODS.find(([k]) => k === m)?.[1] || m;
export const GST_RATES = [0, 3, 5, 12, 18, 28, 40];
export const UNITS = ['pcs', 'box', 'kg', 'g', 'm', 'ft', 'l', 'set', 'pair', 'roll', 'bag', 'dozen'];
export const STATES = [['01', 'Jammu and Kashmir'], ['02', 'Himachal Pradesh'], ['03', 'Punjab'], ['04', 'Chandigarh'], ['05', 'Uttarakhand'], ['06', 'Haryana'], ['07', 'Delhi'],
  ['08', 'Rajasthan'], ['09', 'Uttar Pradesh'], ['10', 'Bihar'], ['11', 'Sikkim'], ['12', 'Arunachal Pradesh'], ['13', 'Nagaland'], ['14', 'Manipur'], ['15', 'Mizoram'], ['16', 'Tripura'],
  ['17', 'Meghalaya'], ['18', 'Assam'], ['19', 'West Bengal'], ['20', 'Jharkhand'], ['21', 'Odisha'], ['22', 'Chhattisgarh'], ['23', 'Madhya Pradesh'], ['24', 'Gujarat'],
  ['26', 'Dadra and Nagar Haveli and Daman and Diu'], ['27', 'Maharashtra'], ['29', 'Karnataka'], ['30', 'Goa'], ['31', 'Lakshadweep'], ['32', 'Kerala'], ['33', 'Tamil Nadu'],
  ['34', 'Puducherry'], ['35', 'Andaman and Nicobar Islands'], ['36', 'Telangana'], ['37', 'Andhra Pradesh'], ['38', 'Ladakh'], ['97', 'Other territory']];
export const stateName = (c) => STATES.find(([k]) => k === c)?.[1] || '';

// ₹1,23,456.50, with paise only when there are some
export function money(n, always = false) {
  if (n === null || n === undefined || n === '') return '—';
  const v = Number(n);
  return (v < 0 ? '−₹' : '₹') + Math.abs(v).toLocaleString('en-IN', always || Math.round(v * 100) % 100 ? { minimumFractionDigits: 2, maximumFractionDigits: 2 } : { maximumFractionDigits: 0 });
}
export const num = (n) => Number(n).toLocaleString('en-IN', { maximumFractionDigits: 3 });

// ── The live preview. The same steps and rounding as inv_line_tax() in the database, in whole paise so nothing drifts.
const div = (a, b) => (a * 2n + b) / (2n * b); // half up
function scaled(v, places) {
  const m = /^(\d*)(?:\.(\d*))?$/.exec(String(v ?? '').trim());
  if (!m || (!m[1] && !m[2])) return null;
  const frac = (m[2] || '').padEnd(places + 1, '0');
  return BigInt((m[1] || '0') + frac.slice(0, places)) + (Number(frac[places]) >= 5 ? 1n : 0n);
}
export function lineSum(l, inclusive, inter) {
  const qty = scaled(l.qty, 3) ?? 0n; const rate = scaled(l.rate, 2) ?? 0n; const disc = scaled(l.discountPct || 0, 2) ?? 0n; const gst = scaled(l.gstPct || 0, 2) ?? 0n;
  let net = div(qty * rate, 1000n); net -= div(net * disc, 10000n);
  let tax; let taxable;
  if (inclusive) { tax = net - div(net * 10000n, 10000n + gst); if (!inter) tax = 2n * div(tax, 2n); taxable = net - tax; } else { taxable = net; tax = inter ? div(net * gst, 10000n) : 2n * div(net * gst, 20000n); }
  return { taxable: Number(taxable) / 100, tax: Number(tax) / 100, paise: taxable + tax };
}
export function docSum(lines, inclusive, inter) {
  let all = 0n; let tax = 0;
  for (const l of lines) { const s = lineSum(l, inclusive, inter); all += s.paise; tax += Math.round(s.tax * 100); }
  return { tax: tax / 100, beforeTax: (Number(all) - tax) / 100, total: Number(div(all, 100n)) };
}

// Twelve thousand three hundred and forty rupees only
const ONES = ['', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen'];
const TENS = ['', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety'];
const two = (n) => (n < 20 ? ONES[n] : `${TENS[Math.floor(n / 10)]}${n % 10 ? `-${ONES[n % 10]}` : ''}`);
function words(n) {
  const out = [];
  if (n >= 1e7) { out.push(`${words(Math.floor(n / 1e7))} crore`); n %= 1e7; }
  if (n >= 1e5) { out.push(`${two(Math.floor(n / 1e5))} lakh`); n %= 1e5; }
  if (n >= 1000) { out.push(`${two(Math.floor(n / 1000))} thousand`); n %= 1000; }
  if (n >= 100) { out.push(`${ONES[Math.floor(n / 100)]} hundred`); n %= 100; }
  if (n) out.push(`${out.length ? 'and ' : ''}${two(n)}`);
  return out.join(' ');
}
export function inWords(total) {
  const n = Math.round(Number(total)); const w = n ? words(n) : 'zero';
  return `${w[0].toUpperCase()}${w.slice(1)} rupee${n === 1 ? '' : 's'} only`;
}

// ── Sheets: read a CSV (or cells pasted from Excel or Google Sheets) and save one
export function parseSheet(text) {
  const src = String(text).replace(/^\uFEFF/, ''); const first = src.split(/\r?\n/, 1)[0];
  const sep = first.includes('\t') ? '\t' : (first.split(';').length > first.split(',').length ? ';' : ',');
  const rows = []; let row = []; let cell = ''; let q = false;
  for (let i = 0; i < src.length; i += 1) {
    const c = src[i];
    if (q) { if (c === '"') { if (src[i + 1] === '"') { cell += '"'; i += 1; } else q = false; } else cell += c; } else if (c === '"' && !cell.trim()) { q = true; cell = ''; } else if (c === sep) { row.push(cell); cell = ''; } else if (c === '\n') { row.push(cell.replace(/\r$/, '')); rows.push(row); row = []; cell = ''; } else cell += c;
  }
  if (cell || row.length) { row.push(cell.replace(/\r$/, '')); rows.push(row); }
  return rows.filter((r) => r.some((x) => x.trim()));
}
const COLUMNS = { name: ['name', 'item', 'itemname', 'product', 'productname', 'description'], sku: ['sku', 'code', 'itemcode', 'barcode', 'partno', 'partnumber'], category: ['category', 'group', 'type'],
  unit: ['unit', 'uom', 'units'], qty: ['qty', 'quantity', 'stock', 'openingstock', 'instock', 'openingqty'], reorderLevel: ['reorderat', 'reorderlevel', 'reorder', 'minstock', 'minimumstock', 'minqty'],
  costRupees: ['cost', 'costprice', 'purchaseprice', 'purchaserate', 'buyingprice'], priceRupees: ['price', 'sellingprice', 'saleprice', 'salesprice', 'rate', 'mrp', 'salerate'],
  location: ['location', 'whereitskept', 'rack', 'where', 'place', 'godown'], hsn: ['hsn', 'hsncode', 'hsnsac'], gstPct: ['gst', 'gstrate', 'gstpct', 'tax', 'taxrate'] };
const NUMERIC = ['qty', 'reorderLevel', 'costRupees', 'priceRupees', 'gstPct'];
export const SHEET_HEAD = ['Name', 'SKU', 'Category', 'Unit', 'Opening stock', 'Reorder at', 'Cost', 'Selling price', 'GST %', 'HSN', 'Where kept'];
// Rows ready for inv_import_items(), and the sheet's columns that were not recognised
export function sheetToItems(text) {
  const rows = parseSheet(text); if (!rows.length) return { items: [], unknown: [], error: 'The sheet is empty.' };
  const keyOf = (h) => { const k = h.toLowerCase().replace(/\(.*?\)/g, '').replace(/[^a-z]/g, ''); return Object.keys(COLUMNS).find((c) => COLUMNS[c].includes(k)) || (k === 'wherekept' ? 'location' : null); };
  const keys = rows[0].map(keyOf);
  if (!keys.includes('name')) return { items: [], unknown: [], error: 'The first row needs column names, and one of them must be Name.' };
  const items = rows.slice(1).map((r) => {
    const o = {};
    keys.forEach((k, i) => { if (k && !(k in o)) { const v = (r[i] || '').trim(); o[k] = NUMERIC.includes(k) ? v.replace(/^(₹|Rs\.?|INR)\s*/i, '').replace(/[,%\s]/g, '') : v; } });
    return o;
  });
  return { items, unknown: rows[0].filter((h, i) => !keys[i] && h.trim()), error: items.length ? '' : 'The sheet has column names but no items under them.' };
}
// A cell that starts like a formula is kept as text when the sheet is opened in Excel
const csvCell = (v) => { let s = v === null || v === undefined ? '' : String(v); if (typeof v !== 'number' && /^[=+\-@\t\r]/.test(s)) s = `'${s}`; return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s; };
export function saveSheet(name, rows) {
  const url = URL.createObjectURL(new Blob(['\uFEFF' + rows.map((r) => r.map(csvCell).join(',')).join('\r\n')], { type: 'text/csv;charset=utf-8' }));
  const a = document.createElement('a'); a.href = url; a.download = name; document.body.appendChild(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(url), 5000);
}
