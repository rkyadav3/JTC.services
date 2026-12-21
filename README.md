# Jaipur Technology Portal (v0.3: Marketplace on Supabase + Vercel)

The Jaipur Technology business portal, built from the updated Stitch designs.

- **Front end:** React 18 + Vite + Tailwind (the Stitch design system, colours and fonts kept as exported).
- **Back end:** Supabase. Supabase Auth handles sign-up, login and password reset emails. Postgres holds the data, with Row Level Security on every table.
- **Hosting:** Vercel. The site is a static build, plus one serverless function (`api/admin/create-user.js`) for the Superadmin "Add User" button.

There is no Express server and no MongoDB any more. Version 0.1 (MERN) is still in its own folder if you need it.

## What's in the app

| Area | Who | What they can do |
|---|---|---|
| Landing page | Everyone | Four pillars (Grow, Run, Visibility, Finance) with modules. Superadmin can edit the cards in "Superadmin Mode". |
| Grow / Run / Visibility pages | Everyone (forms need login) | Hero, 4-step interactive demo, enquiry form, link to the offerings catalogue. |
| Offerings pages | Everyone (enquiry needs login) | `/grow/offerings` (19), `/run/offerings` (20), `/visibility/offerings` (19), `/finance/offerings` (21), with filters and an enquiry pop-up. |
| Finance page | Everyone (forms need login) | Partner bank listings, "Capital & Bank Enquiry" (pick a core offering or a bank offer). |
| My Requests | Customer | Track every enquiry and loan request, see the timeline, withdraw. |
| Profile | Any signed-in user | Edit details, change email or password, deactivate the account. |
| Partner portal | Partner bank officer | See loans routed to their bank, issue term sheet / approve / decline, post and pause loan offers. |
| Superadmin dashboard | Superadmin | All users and requests, send quotes, assign, route loans to banks, change roles, deactivate users, add users, manage bank offers. Approve or reject sellers, hide listings, see every marketplace order, chat with anyone. |
| Marketplace (`/marketplace`) | Everyone browses; customers buy | Every approved provider's software, hardware and services. Buy (places a purchase order), Enquire, Chat with the provider. System houses, SIs and engineers can request reseller access and list their own projects. |
| Vendor Console (`/vendor`) | Signed-in customers | Request selling access; once approved, publish, edit and pause software and hardware products, and accept, decline or fulfil orders. |
| Pines Console (`/pines`) | Signed-in customers | The same for engineering, automation and AMC services. |
| Pillar pages | Everyone | Grow, Run and Visibility show up to 6 approved products and services for that pillar, with "Open Full Marketplace →". |
| Profile | Customers and Superadmin | "My Listed Projects & Offerings" and "Company Payment & Settlement Details" (beneficiary, UPI ID, account number, IFSC, GSTIN). |

Request references look like `#GRW-109`, `#RUN-210`, `#VIS-305`, `#FCO-501` (finance core offering), `#FIN-414` (bank loan), `#ORD-1002` (marketplace purchase order) and `#MKT-602` (marketplace enquiry).

### How buying works

"Buy" sends a **purchase order request** to the provider; no money moves through the portal. The provider accepts or declines it in their console. Once they accept an order, the buyer sees the provider's payment details (UPI or bank account) in My Requests and pays them directly. Buyers and providers can chat on the platform about any listing or order, and the Superadmin can see and join every chat. Chat refreshes every 5 seconds while it's open.

## Folder layout

```
api/admin/create-user.js        Vercel serverless function (uses the service role key)
scripts/seed.mjs                Creates the demo accounts and demo data
supabase/migrations/            The whole database: tables, security rules, functions
  20261221090000_jaipur_portal.sql
  20261221090100_demo_seed_function.sql
  20261221110000_marketplace.sql   Listings, selling access, orders, chat, payment details
jaipur-portal-supabase-schema.sql  All three files above in one, for the SQL Editor
src/                            React app (pages, components, lib/db.js talks to Supabase)
vercel.json                     Vercel build settings and page routing
.env.example                    The three settings you need
```

---

## 1. Set up Supabase

1. Create a project at [supabase.com](https://supabase.com) (the free plan is fine). Pick the Mumbai (ap-south-1) region if most users are in India.
2. Create the database. Either way works:
   - **SQL Editor (easiest):** open SQL Editor → New query, paste the whole of `jaipur-portal-supabase-schema.sql`, press Run. It holds the three files in `supabase/migrations/` in the right order.
   - **Already ran the v0.2 schema?** Run the new `jaipur-portal-supabase-schema.sql` (or just `20261221110000_marketplace.sql`). It is safe to run again and keeps your data.
   - It works on a new project and on one that already has a `profiles` table, for example from Supabase's "User Management Starter". It adds the portal's columns to that table, keeps your existing users as customers, and replaces that table's old access rules with the portal's own.
   - **Supabase CLI:**
     ```
     npx supabase login
     npx supabase link --project-ref YOUR_PROJECT_REF
     npx supabase db push
     ```
3. Set the web addresses Supabase may send people back to. Go to Authentication → URL Configuration:
   - **Site URL:** `http://localhost:5173` while you build. Change it to your Vercel address once deployed.
   - **Redirect URLs:** add `http://localhost:5173/**` and, later, `https://YOUR-APP.vercel.app/**`.
   The password reset link goes to `/reset-password`, so it must be allowed here.
4. Email confirmation is **on** by default, so new sign-ups must click a link before they can log in. The app handles this and tells them to check their inbox. For quick testing you can turn it off under Authentication → Sign In / Providers → Email → "Confirm email".
5. Supabase's built-in email service only sends a few emails per hour and is meant for testing. Before real users arrive, add your own SMTP (Authentication → Emails → SMTP Settings), for example Resend, Brevo, Amazon SES or Zoho.

## 2. Run it on your computer

Needs Node.js 20.19 or newer.

```
cp .env.example .env.local
```

Fill in `.env.local` from Supabase → Project Settings → API Keys:

| Name | Where it comes from | Safe in the browser? |
|---|---|---|
| `VITE_SUPABASE_URL` | Project URL, like `https://abcd.supabase.co` | Yes |
| `VITE_SUPABASE_ANON_KEY` | The `anon` public key (or the new "publishable" key) | Yes, Row Level Security protects the data |
| `SUPABASE_SERVICE_ROLE_KEY` | The `service_role` key (or the new "secret" key) | **No.** Server only. Never add `VITE_` to this name. |

Then:

```
npm install
npm run seed      # creates the demo accounts and demo requests
npm run dev       # http://localhost:5173
```

`npm run dev` also runs the `/api` function locally, so "Add User" works without the Vercel CLI.

`npm run seed` can be run again at any time. It resets the demo accounts' passwords and replaces all requests, offers and banks with the demo set. **Don't run it on a live site with real data.**

### Demo accounts (password `Demo@1234`)

| Role | Email | Where to log in |
|---|---|---|
| Superadmin | arjun.sharma@jaipurtech.in | User Login |
| Customer | vikram@aravalliprecision.in | User Login |
| Customers | meera@sitapuraauto.in, rohan@kukasforgings.in, ananya@bhiwadisteel.in | User Login |
| Partner (HDFC) | credit.desk@hdfcbank-partner.in | Partner Login → HDFC Bank Industrial Desk |
| Partner (SIDBI) | machinery@sidbi-partner.in | Partner Login → SIDBI Machinery Finance |
| Partner (ICICI) | corporate@icici-partner.in | Partner Login → ICICI Corporate Credit |
| Partner (SBI) | sme@sbi-partner.in | Partner Login → State Bank of India SME |
| Vendor (approved) | sales@apexcontrols.in | User Login → Vendor Console |
| Pines provider (approved) | services@jaipurmechatronics.in | User Login → Pines Console |
| Reseller / SI (waiting for approval) | projects@rajputanasi.in | User Login → Marketplace |

Before going live, change these passwords or remove these accounts (Authentication → Users), and make your real Superadmin through the dashboard's "Add User".

### Making your first real Superadmin

Everyone who signs up on the site becomes a customer; nobody can make themselves an admin. To promote someone without the demo admin, run this once in the SQL Editor:

```sql
update public.profiles set role = 'superadmin' where email = 'you@yourcompany.in';
```

## 3. Deploy to Vercel

**From GitHub (recommended):**

1. Put this folder in a GitHub repository (the `.gitignore` already keeps `.env.local` and `node_modules` out).
2. In Vercel: Add New → Project → import the repository. Vercel detects Vite; leave the build settings as they are.
3. Under Environment Variables add all three: `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`.
4. Press Deploy.
5. Copy the address Vercel gives you (like `https://jaipur-portal.vercel.app`) into Supabase → Authentication → URL Configuration: set it as Site URL and add `https://jaipur-portal.vercel.app/**` to Redirect URLs. If you add your own domain later, add that too.

**From the command line instead:**

```
npm i -g vercel
vercel                    # first time: links the folder to a Vercel project
vercel env add VITE_SUPABASE_URL
vercel env add VITE_SUPABASE_ANON_KEY
vercel env add SUPABASE_SERVICE_ROLE_KEY
vercel --prod
```

The `VITE_` values are baked into the site at build time, so redeploy after changing them.

`vercel.json` sends every page address (like `/finance/offerings`) to the React app so refreshing a page works, keeps `/api/...` for the function, and adds basic security headers.

---

## How the data is protected

- Row Level Security is on for every table. The browser can only **read**: public catalogue, active banks and offers, the landing layout, and the user's own profile. A Superadmin can read everything.
- Every change goes through a database function (`submit_enquiry`, `partner_decide`, `admin_route_loan` and so on). Each one checks who is calling, their role, that their account is active, and the allowed status changes. There are no direct insert, update or delete permissions for browsers.
- Partner officers only see loans routed to their own bank, with the customer's contact details limited to what the bank needs.
- New sign-ups are always customers, whatever the sign-up form sends.
- The service role key is used only in `api/admin/create-user.js` (which first checks that the caller is an active Superadmin) and in `scripts/seed.mjs`.
- The database won't let you remove or demote the last active Superadmin.
- Marketplace listings are public only while the seller's access is approved, the seller's account is active, the listing is live and the Superadmin hasn't hidden it. Revoking a seller hides all their listings at once.
- Orders, enquiries and chats are visible only to the buyer, the seller and the Superadmin. Payment details are visible to their owner and the Superadmin, and to a buyer only for an order that seller accepted.
- Deactivating an account blocks every action in the portal at once and signs the person out of the app. Their Supabase login itself stays valid until it expires; to cut it off completely, also ban or delete the user in Supabase → Authentication → Users.

## Notes

- Figures in the demos (scores, limits, rates, offer terms) are sample content from the Stitch designs, not real bank terms.
- The bank offers and the 4 partner banks come from the demo seed. Add real ones from the Superadmin dashboard.
- The marketplace providers (Apex Controls India, Jaipur Mechatronics, Rajputana System Integrators), their listings and the sample payment details are demo data. `npm run seed` replaces **all** marketplace data with the demo set, so don't run it on a live site.
- There is no Pines Dashboard screen in the Stitch export; `/pines` mirrors the Vendor Dashboard for services.
- Prices and quotes are free text (for example `₹4.2 L for 3 licences`); amounts like `₹1.2 Cr` or `50 Lakh` are also read into a number for sorting.

## What was tested

- The SQL files were applied (twice, to check they re-run cleanly) to a real PostgreSQL database with Supabase's roles and `auth` schema stubbed in. 16 groups of checks passed for the portal (security rules, role checks, the full loan journey, withdrawals, offers, layout editing, profile changes, amount parsing) and 10 for the marketplace (selling access, listings, orders and enquiries, payment-detail privacy and validation, moderation, chat privacy).
- The app was clicked through in a headless Chrome against a local stand-in for Supabase's login and data API: sign-up, all four pillar forms, offerings pages and filters, bank loan and capital offering enquiries, My Requests and withdraw, Superadmin routing / quotes / Add User / layout editing, partner term sheet and approval, password reset by link, profile, and the role guards. A second walkthrough covered the marketplace: browsing as a visitor, buy and enquire and chat as a buyer, accept and chat and publish and edit as a vendor, payment details shown to the buyer, Superadmin approving a reseller who then lists a project, profile payment details, partners blocked from buying, and the mobile layout. No errors.
- Not tested: a real Supabase project and a real Vercel deployment. Those need your accounts.
