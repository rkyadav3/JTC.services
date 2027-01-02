// Builds jaipur-portal-supabase-schema.sql from the files in supabase/migrations,
// so the SQL Editor gets everything in the right order in one paste.
import fs from 'node:fs';
import path from 'node:path';

const dir = path.resolve('supabase/migrations');
const parts = [
  ['20261221090000_jaipur_portal.sql', 'Part 1: portal tables, security rules, functions and the offerings catalogue'],
  ['20261221110000_marketplace.sql', 'Part 2: marketplace (providers, listings, orders through Jaipur Technology, payout details)'],
  ['20261222090000_platform.sql', 'Part 3: platform (projects, deliveries, services, support, chat, email, tracking)'],
  ['20261223090000_enquiry_flow_meetings.sql', 'Part 4: enquiry flow (gathering details, brief, proposal, accept) and the Meeting Room'],
  ['20261221090100_demo_seed_function.sql', 'Part 5: seed_demo_data(), used only by npm run seed'],
  ['20261222090100_platform_demo_seed.sql', 'Part 6: seed_platform_demo(), used only by npm run seed'],
  ['20261224090000_b2b_ecosystem.sql', 'Part 7: B2B ecosystem (business profiles, problems, quotes, deals with MOU and quality checks, engineers, partner catalog, free tools)'],
  ['20261224090100_b2b_demo_seed.sql', 'Part 8: seed_b2b_demo(), used only by the demo seeds'],
  ['20261225090000_offerings_by_type.sql', 'Part 9: offerings by profile type (who sees each section and offering, the Offerings screen, bank and insurer categories, to-do notes)'],
  ['20261225120000_listing_audiences.sql', 'Part 10: five kinds of business (clients, engineers, SIs, companies, vendors) and who sees each listed service, software and hardware'],
  ['20261225150000_offering_prices.sql', 'Part 11: price list (MRP) for offerings per kind of business: plans, subscriptions and GST; dealers'],
  ['20261225190000_member_profiles.sql', 'Part 12: member profile pages (what they offer, work done), registration type, description and address'],
  ['20261226100000_member_types.sql', 'Part 13: twelve kinds of member, how each joins, team approval, contact, learner and startup requests'],
  ['20261227200000_roles_onboarding.sql', 'Part 14: typed roles, past work with companies and machines, known companies, team onboarding'],
  ['20261228110000_buy_rent_enquiry.sql', 'Part 15: Buy, Rent or Enquiry per offering, and purchase and rent requests'],
  ['20261228130000_offering_video_undo.sql', 'Part 16: a demo video link per offering, Undo for a free purchase, and suppliers kept from members'],
  ['20261228150000_order_confirm.sql', 'Part 17: confirm before buying, a price breakdown and an order summary per order'],
  ['20261229090000_service_reports.sql', 'Part 18: Tallyforge under Run: the member connects their own account and sees its reports'],
  ['20261229120000_cart.sql', 'Part 19: a cart: add offerings and confirm them together'],
  ['20261230090000_starter_media_usage.sql', 'Part 20: starter apps, pictures and video for offerings, prices by users and data'],
  ['20270102090000_inventory_complete.sql', 'Part 21: the whole inventory: suppliers, customers, purchases, bills with GST, payments, reports'],
  ['20270102120000_inventory_api.sql', 'Part 22: other platforms send items, stock, sales and purchases into the inventory over HTTP'],
];
let out = `-- Jaipur Technology portal: Supabase schema (v0.19: the whole inventory, and other platforms sending data into it over HTTP)
-- Paste the whole file into Supabase -> SQL Editor -> New query -> Run.
-- Safe to run again; it updates functions and keeps existing data.
-- Works on a new project, on one with a starter "profiles" table, and on a v0.2 to v0.13 database (whether or not v0.6 to v0.13 was run).
-- The rules it enforces are written out in Rules.md.
${parts.map(([, t]) => `-- ${t}.`).join('\n')}
`;
for (const [file, title] of parts) {
  out += `\n-- ════════════ ${title} ════════════\n\n` + fs.readFileSync(path.join(dir, file), 'utf8');
}
fs.writeFileSync('jaipur-portal-supabase-schema.sql', out);
console.log('Wrote jaipur-portal-supabase-schema.sql', out.split('\n').length, 'lines');
