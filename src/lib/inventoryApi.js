// Inventory, Connect (v0.19, Rules R35): a business's platforms and their keys, and the guide for whoever connects them.
// The sending itself is api/inventory.js and inv_api() in the database.
import { rpc } from './db.js';

export const apiList = () => rpc('inv_api_list');
export const apiAdd = (name) => rpc('inv_api_add', { p_name: name });
export const apiNewKey = (id) => rpc('inv_api_new_key', { p_id: id });
export const apiStop = (id) => rpc('inv_api_stop', { p_id: id });
export const apiBase = () => `${window.location.origin}/api/v1`;

// Calls the real address with a key, the way another platform would
export async function apiTest(key) {
  let r; let body = null;
  try { r = await fetch(`${apiBase()}/check`, { headers: { Authorization: `Bearer ${key}` }, credentials: 'omit', cache: 'no-store' }); } catch { throw new Error('Could not reach the address. Check your internet connection.'); }
  try { body = await r.json(); } catch { /* not our answer */ }
  if (!body) throw new Error('The address is not answering yet. Try again in a minute.');
  if (!body.ok) throw new Error(body.message);
  return body;
}

const day = () => new Date(Date.now() + 5.5 * 3600e3).toISOString().slice(0, 10);
export const API_KINDS = [['items', 'Items'], ['stock', 'Stock'], ['sales', 'Bills'], ['purchases', 'Purchases']];
export const API_ABOUT = {
  items: 'Adds an item, or updates the one with the same SKU. Its stock is set only when it is new.',
  stock: 'Adds stock (in), takes it out (out), or sets what you counted (count).',
  sales: 'Makes a bill and takes its items out of stock.',
  purchases: 'Brings goods into stock. Send "status": "ordered" if they have not arrived.',
};
export const apiExample = (kind) => ({
  items: { sku: 'TS-1', name: 'Temperature sensor', unit: 'pcs', qty: 10, price: 150, cost: 100, gst: 18 },
  stock: { reference: 'MOVE-1', sku: 'TS-1', type: 'in', qty: 5 },
  sales: { reference: 'ORDER-1001', date: day(), customer: { name: 'Gupta Mills', phone: '9829000000', state: 'Rajasthan' }, lines: [{ sku: 'TS-1', qty: 2, price: 150 }], paid: 300, method: 'upi' },
  purchases: { reference: 'PO-501', date: day(), supplier: { name: 'Raj Traders', state: 'Rajasthan' }, bill_number: 'RT/55', lines: [{ sku: 'TS-1', qty: 20, price: 100 }] },
}[kind]);

export const curlFor = (kind, base, key = 'YOUR_KEY') => `curl -X POST ${base}/${kind} \\
  -H "Authorization: Bearer ${key}" \\
  -H "Content-Type: application/json" \\
  -d '${JSON.stringify(apiExample(kind))}'`;
export const powershellFor = (kind, base, key = 'YOUR_KEY') => `Invoke-RestMethod -Method Post -Uri "${base}/${kind}" -Headers @{ Authorization = "Bearer ${key}" } -ContentType "application/json; charset=utf-8" -Body '${JSON.stringify(apiExample(kind))}'`;

// Everything a developer needs, as one text to hand over
export function apiGuide(base) {
  const show = (k) => JSON.stringify(apiExample(k), null, 2);
  return `# Send data into the JTC inventory

Every message is an HTTPS POST with a JSON body to ${base}/...
Each platform has its own key, made by the business in Inventory, Connect. Send it with every message:

    Authorization: Bearer YOUR_KEY
    Content-Type: application/json

Keep the key on a server. Never put it in a web page, an app or an address. Call from a server: browsers are not let in.

Try the key first: GET ${base}/check answers with the business's name.

## Rules for all messages

- "reference" is your own number for a sale, purchase or stock change, such as the order number. The same message sent twice is saved once, and the second answer says "repeated": true. So after a timeout or a 503, send the same message again.
- The same reference with different details is refused (409). Nothing changes.
- A message is saved whole or not at all. The exception is a list of items, where each item is saved on its own.
- "sku" is the item's code in the inventory. Capital and small letters count as the same.
- A misspelt field is refused by name, so nothing is lost quietly.
- Money is in rupees and has no commas or signs: 1250.50
- Dates are 2027-01-31. A time such as 2027-01-31T20:30:00Z also works and is read as the day in India. No date means today.
- Up to 120 messages a minute for each key.

## Items: POST ${base}/items

${show('items')}

One item, or up to 500: {"items": [{...}, {...}]}

- sku and name are needed for a new item. For one that is already there, send the sku and only what changes.
- qty: the opening stock of a new item. It is ignored for an item that is already there; use /stock.
- price: selling price. cost: what you pay. gst: percent, such as 18. hsn: 4, 6 or 8 digits.
- warn_at: say it is low at this count. unit, category, place: text.

Answer: {"ok": true, "added": 1, "updated": 0, "refused": []}
Each refused item has its row, sku and message.

## Stock: POST ${base}/stock

${show('stock')}

- type: in, out, or count. count replaces the number in stock with qty.
- Several at once: {"reference": "MOVE-2", "lines": [{"sku": "TS-1", "type": "out", "qty": 1}, ...]}
- note: optional, kept in the item's history.

Answer: {"ok": true, "lines": [{"sku": "TS-1", "in_stock": 15}], "reference": "MOVE-1", "repeated": false}

Do not send a stock change for goods you also send as a sale or a purchase. Those already move the stock.

## Bills: POST ${base}/sales

${show('sales')}

- lines: sku and qty are needed. price: the item's own price if left out. discount: percent. gst: percent, the item's own if left out.
- prices_include_gst: true or false. If left out, the business's own setting is used. A business with no GSTIN charges no GST.
- customer: optional. name, phone, email, gstin, state, address. A new customer is added to the list.
- paid: what has been received. method: cash, upi, bank, card, cheque or other. Leave delivery and other charges out of paid and lines.
- due_date, note: optional. The note prints on the bill after your platform's name and reference.

Answer: {"ok": true, "number": "INV/26-27/0001", "status": "saved", "total": 300, "paid": 300, "due": 0, "reference": "ORDER-1001", "repeated": false}

A sale is refused when there is not enough stock. Correct the stock, then send it again with the same reference.
A saved bill is not changed from outside. The business cancels it on the page.

## Purchases: POST ${base}/purchases

${show('purchases')}

- supplier, and a price for each line, are needed. bill_number is the supplier's own.
- status: received (the usual) brings the stock in. ordered only notes the order.
- prices_include_gst, paid, method, due_date and note work as they do for bills.

Answer: the same as for bills, with a number such as PUR/26-27/0001.

## When something is refused

{"ok": false, "error": "not_saved", "message": "Line 1: no item has the SKU \\"TS-9\\". Send it to /items first.", "reference": "ORDER-1001"}

| Status | error | What to do |
| --- | --- | --- |
| 400 | bad_json | The body is not JSON. Correct it. |
| 401 | no_key, bad_key | The key is missing, wrong, replaced or stopped. Ask the business for a new one. |
| 403 | not_allowed | The business's account is not active. |
| 404, 405 | not_found, wrong_method | Check the address, and use POST. |
| 409 | already_saved | That reference was saved before with other details. |
| 422 | not_saved | The message says what to correct. Nothing was saved. |
| 429 | too_many | Wait a minute, then send it again. |
| 500 | server_error | Nothing was saved. Tell the business. |
| 503 | busy | Send the same message again in a minute. |

The business sees every message that arrived, and why one was refused, in Inventory, Connect.
`;
}
