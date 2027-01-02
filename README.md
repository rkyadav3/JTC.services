# Jaipur Technology Portal (v0.19: other platforms send data into the inventory)

## What's new in v0.19

- **Other platforms can send data into the inventory over HTTP.** In Inventory, Connect, a business adds a platform, gets its key and can copy the full guide for a developer. The platform then sends items, stock changes, sales and purchases to `/api/v1/items`, `/stock`, `/sales` and `/purchases`. What arrived, and why anything was refused, shows on the same page. See Rules R35.
- **Supabase:** run `supabase/migrations/20270102120000_inventory_api.sql` (Part 22) once, after Part 21. It only adds.
- **Vercel:** no new settings. `api/inventory.js` uses the Supabase address and public key that are already there.

## What was new in v0.18

- **Inventory works end to end.** Inventory and Billing under "What you have" open `/inventory`: items, stock in and out with history, customers and suppliers, bills that take stock out, purchases and orders that bring it in, payments and dues, GST, reports, and items from a sheet. See Rules R34.
- **Private.** Only the business's own login can read any of it.
- **Supabase:** run `supabase/migrations/20270102090000_inventory_complete.sql` (Part 21) once. It only adds; existing items and stock movements stay as they are.

## What's new in v0.17

- **Starter apps.** In Operations → Offerings the Superadmin can tick Starter app on an offering. Every new member of the kinds that see it gets it free as soon as their account is approved, so their dashboard isn't empty. Members who joined before are not changed.
- **Pictures and a working video.** The Superadmin uploads up to 8 pictures (JPG, PNG or WebP, 5 MB each) and one short video (MP4 or WebM, up to 50 MB) with each offering. They show in View details. Files are kept in the Supabase Storage bucket `offering-media`; the free Supabase plan holds 1 GB of files in all.
- **Prices by users and data.** Each plan can have a price per extra user and per extra GB of data, each with an allowance included. Members set the number of users and the data in the Buy window and the cart, and the price, order summary and cart follow. All rates are empty until the Superadmin enters them.

## What's new in v0.16

- A cart. Members add offerings they can buy or rent (the cart button on a card, Add to Cart in the details popup or in the Buy window), change the plan, quantity and rental period in the cart, and confirm them together.
- Each item becomes its own order with its own order summary, and the cart gets one cart order number (CRT-) with a combined summary to print or save as PDF. Buying is free for now: ₹0 today.
- Enquiry-only items have no cart button. Items already on the account can't be added. An item that stops being sold while in a cart stays there, marked, and is left out of the order.

## What's new in v0.15

- Tallyforge is an offering in Run. After buying it, a member presses **Connect to Forge**, signs in to their own Tallyforge company account and approves. Their machines, alerts and live reports then show on the portal; setup stays on Tallyforge.
- My Dashboard shows a one-line summary of the member's machines. The team sees who is connected under Operations → Tallyforge (read only).
- Until the Tallyforge settings below are added, the page says that connecting opens soon.

## What's new in v0.14.3

- Open the Portal and signing in always take members to My Dashboard.
- The member menu has one Services entry with Grow Service, Run Service, Visibility Service and Finance Service.

## What's new in v0.14.2

- Buy and Rent open a confirm window first: what's included, plan, quantity, rental period, price, GST, total and ₹0 charged today. Only Confirm makes the order.
- One active copy per item; a double tap makes one order.
- Each order has an order summary to open again, print or save as PDF. The team sees the same one.
- Database: run the v0.14.2 update (Part 17) once, or the whole schema file.

## What's new in v0.14.1

- Cards have no tags: View details on the left, a full Buy (or Rent) button on the right, or Send an Enquiry when the Superadmin keeps it as an enquiry.
- Buy adds the offering to the member's account at once, free for now, with Undo. The details popup shows both Buy and Send an Enquiry and no longer cuts off its last lines.
- A demo video link per offering (Superadmin, Offerings, Edit). Members are not shown who supplies an offering.
- Shorter member menu with the four sections and My Requests; the dashboard shows only what the member has once they have something.
- Database: run the v0.14.1 update (Part 16) once, or the whole schema file.

## What's new in v0.14

- The dashboard shows what a member has, then Grow, Run, Visibility and Finance with their offering cards. Everything else there is hidden for now.
- Section pages open with a small heading and the offerings; details open in a popup with Enquiry, Buy or Rent, as the Superadmin sets it.
- Buying and renting are free for now; what a member gets shows on their dashboard with its own page. Plant Monitoring under Run is the first example.
- Database: run the v0.14 update (Part 15) once, or the whole schema file. Before it runs, every offering stays an enquiry.


## What's new in v0.13

- Register is a form of three or four pages: role, basic details, questions for that role, then past work where it fits.
- Every kind of member registers themselves, banks, insurers, integrators and OEMs included. No database update is needed.


The Jaipur Technology business portal, built from the Stitch designs, on Supabase and Vercel.

**Read `Rules.md` first.** It is the rulebook for the platform: who each profile type is, what they see, who can send what to whom, every status, and which database function enforces each rule.

- **Front end:** React 18 + Vite + Tailwind (the Stitch design system).
- **Back end:** Supabase. Auth for logins and password emails, Postgres for the data, Row Level Security on every table, and every change made through a checked database function.
- **Hosting:** Vercel. A static build plus four serverless functions: Add User, the email sender, the service uptime checker and the meeting join.
- **Video meetings:** Daily (daily.co), shown inside the Meeting Room page.

## The three profile types

| Type | Who | Their dashboard |
|---|---|---|
| **Type 1: Partners** | Freelancers and organizations (providers) who build software, supply hardware and deliver services; banks and NBFCs (bank officers) who give finance. A provider can also take on support duties for Jaipur Technology (hardware, software, service, delivery, visibility). | Providers: `/dashboard` with Overview (their clients, their profile), Orders, Projects, Deliveries, Services, Support, Catalogue, Payouts. Banks: `/partner` with loans routed to their bank, offers, and chat with the applicant and Jaipur Technology. |
| **Type 2: Customers** | Businesses that buy and enquire on Grow, run services on Run, grow their brand on Visibility, and get finance. | `/dashboard` with Overview, Projects & Goals, Orders & Deliveries, Services (health), Applications (loans and enquiries), Support. |
| **Type 3: Jaipur Technology** | The Superadmin and the Jaipur Technology team (staff). | `/admin` Operations Center: Requests, Tracking (every provider, bank and customer and where their work stands), Orders, Projects, Deliveries, Services, Support, Email, Settings, and Users (Superadmin only). |

**Everything goes through Jaipur Technology.** A customer's order goes to Jaipur Technology first; the team checks it and forwards it to a provider. Customers pay Jaipur Technology, and Jaipur Technology pays providers. Questions about a listing go to Jaipur Technology. Email addresses and phone numbers are hidden in chats between outside parties. Support always goes to Jaipur Technology, which can hand a ticket to a provider with the right support duty. The Superadmin manages it all as Jaipur Technology, not as a provider.

## What's new in v0.12: typed roles, past work, short menus

- Register: type your role and pick from the search; questions follow the role (past work with company and machines for engineers, agencies, repair partners and providers; none for agents; known companies skip it). Integrators, banks, insurers, big providers and OEMs leave their details for the team.
- Operations Center → Members & Joining: onboard a member yourself, search past work by machine or company, and keep the known-company list.
- Short side menu for everyone but the Superadmin; the dashboard has Explore (sections and price list) and shortcuts.
- Main page shows what members get and how they grow; Learner and Industrial Startups are hidden.
- Database: run the v0.12 update file (Part 13 and Part 14 together) once on a v0.10 database, or the whole schema file. The site works before it runs.

## What's new in v0.11: tech infrastructure provider

- New main page: Jaipur Technology as the technology infrastructure provider for all, with tabs What we provide, Who we work with, Learner, Industrial Startups and Contact Us / Enquiry.
- Register page with twelve kinds of member in five groups. Each kind registers directly, registers and waits for the team's approval, or sends a request; the Superadmin sets which.
- Operations Center → Members & Joining: approve members, answer joining requests, enquiries, learners and startups, and set how each kind joins.
- Profiles add what a member serves and their years of experience. Marketplace is now Partner Solutions.
- Database: run `supabase/migrations/20261226100000_member_types.sql` once on a v0.10 database (or the whole schema file). The site works before it runs; joining rules, approvals and the contact forms start after it.

## What's new in v0.10: member profiles and registration type

- Sign-up asks what you are registering as (Company, SI, Vendor, Dealer or Distributor, Engineer, Client), a description and an address. "Primary Service Interest" is removed.
- Every member's profile page shows what they offer and the work they have done. The full address stays with the member and the team.
- Menus are grouped and fit each kind of user. All Offerings is shown as cards.
- Database: run `supabase/migrations/20261225190000_member_profiles.sql` once on a v0.9 database (or the whole schema file). The site works before it runs; the address and work-done parts start after it.

## What's new in v0.9: price list (MRP)

- **Prices per kind of business**: in Operations Center → Offerings, each offering has a Prices button. The Superadmin adds plans for clients, engineers, SIs, companies and vendors or dealers, with price, billing, GST rate, GST included or not, setup fee and minimum term.
- **Price List page** (`/pricing`): a business sees its own prices section by section; the team sees every kind side by side. Each offering's page shows its Plans & Prices.
- **Who provides it**: every offering and every price says Jaipur Technology or the vendor's name. The same offering can have a Jaipur Technology price and a vendor's price.
- **Dealers & distributors**: a sixth kind of business with its own prices; they get whatever vendors had.
- **All Offerings page** (`/offerings-list`): one line per offering with its provider; the team sees a column per kind.
- **Navigation**: sections open their full page directly; the four-section home shows until a section is picked once, then tabs switch sections; Back opens the previous page. The "Explore all" catalog block is gone from the section pages.
- **Edit pen**: the Superadmin edits the text of the main, home and section pages, with live preview, cancel, earlier versions and original wording.
- **Advanced (invite only)**: Server Infrastructure, AI Infrastructure, In-built Application, Hardware Prototyping and Industrial Technical Stack, sold alone or as bundles, shown only to the profiles the Superadmin invites, each with its own price and note.
- **Database update on its own**: `supabase/migrations/20261225150000_offering_prices.sql` can be run alone on a v0.8 database. The full schema file includes it too. Rules.md section 19 has the rules.

## What was new in v0.8: who sees what

- **Five kinds of business** instead of three: clients, engineers and freelancers, system houses and SIs, companies, and vendors. Every offering, section, finance offer and listing can be shown to any of them. Anything that system houses saw before stays visible to companies and vendors too until it is changed.
- **Who sees it on listings**: the Pines and Vendor Consoles and the reseller form now have a Section choice (Grow, Run, Visibility or Finance) and Who sees it tick boxes. The Finance page shows its listings too.
- **Section inside the Add Offering form** in Operations Center → Offerings.
- The database hides a listing everywhere for a business that is not ticked: marketplace, section pages, direct links, orders, enquiries and chat. Rules.md section 18 has the rules.

## What was new in v0.7: offerings by kind of business

- **Company profile at first login** (`/welcome`): each business says what kind of business it is. That decides which offerings it sees: clients, system houses and companies, or engineers and freelancers. It can be changed any time in Profile & Settings. Existing accounts see it once after signing in and can choose "Do this later".
- **A full page for every offering** (`/run/offerings/company-website` and so on), opened straight from each section, with how it helps, how it runs, what the business gets and an enquiry form.
- **Operations Center → Offerings** (Superadmin): add, edit, delete and switch off offerings in Grow, Run, Visibility and Finance, write their full pages, and pick which kinds of business see each offering and each section.
- **New offerings** from Vikram Sir's list: Company Website, Ecommerce Website, GPS & Camera Attendance, Employee Management, To-Do & Sticky Notes, Scrap Management, Deadstock Clearance, Hire Service Resources, Exhibition Support, Specific Presentation, AI Visibility Search, Visual Defect Detection and five AI chat offerings.
- **Finance for every kind of bank and insurer**: each institution has a kind and each offer a category, with filters for banks, NBFCs and insurance on the Finance page.
- **Free tools for every business**: billing and inventory, employees and a private to-do list; the client CRM stays with Type 1.
- Rules.md section 17 has the rules.

## What was new in v0.6: the Jaipur Technology group

The portal is now a business-to-business group. Every deal runs through Jaipur Technology (see `Rules.md` sections 11 to 16).

- **New public landing page** (`/`) with an animated picture of the group, live totals, how a requirement becomes a result, quality checks and the growth loop. Grow, Run, Visibility, Finance and the marketplace now need sign-in; the old four-section page is `/home`.
- **Problems** (`/problems`): any business writes the problem it faces. Only Jaipur Technology sees it.
- **Sourcing** (Operations Center → Sourcing): the team asks businesses in the group to quote, compares quotes against the market price and picks the best.
- **Deals** (`/deals`): one offer to the client; when accepted, each side gets its own MOU with Jaipur Technology to sign. Commission is taken from both sides (5% and 5% by default, set by the Superadmin in Operations → Businesses). Each side sees only its own figure.
- **Quality checks and engineers**: a Jaipur Technology engineer must pass every check before hand-over; businesses can ask for an engineer visit (`/engineers`).
- **Type 1 also buys**: providers can buy, enquire, borrow, report problems and receive deals with their own login.
- **Free business tools for Type 1** (`/tools`): inventory, CRM (clients) and HRM (team, attendance, leave). Private to the business.
- **Resell** (`/resell`): Type 1 providers order Jaipur Technology's in-house products at partner prices and resell them to their own clients.
- **Business profiles** (`/business`, `/businesses`): each business shows its relationship and growth with the group, with an invite link.
- Operations Center has new tabs: Problems, Sourcing, Deals, Engineers, Partner Catalog and Businesses, and the Find box finds PRB, RFQ, JTD, ENG and RSL references.

## What was new in v0.5

- **From enquiry to project** (Grow, Run and Visibility). The team asks scoping questions in the enquiry's own chat, the enquiry shows "Gathering Details", and the customer or the team fills in a brief: goal, scope, budget, timeline and file links. The team then sends a proposal with scope, price and milestones. When the customer accepts it in My Requests, the project starts with those milestones already in it. They can also decline it with a reason, and the team sends a revised one. Run enquiries use the same flow in place of the old Send Quote.
- **Meeting Room** (`/meetings`). Video meetings held on the platform. Jaipur Technology schedules them, from an enquiry or the Meetings tab, and invites customers, providers or bank officers. Anyone can ask for one. People join from the page up to 15 minutes before the start, and the team writes notes afterwards that everyone gets. See "Video meetings (Daily)" below.
- **Ready for 1 lakh users.** Tested with 1,00,000 customers and lakhs of requests; the team lists that loaded everything now show the 300 that need attention first, plus a Find box for anything older. See `LOADTEST.md` for the results and how to test on your own Supabase project.
- **v0.5.1:** every list longer than 10 items shows the first 10 with **Show more** (10 more each press) and **Show less**. The Superadmin dashboard answers in under 0.25 s per call at 1 lakh users: read rules are now checked once per query instead of once per row, the links between tables have indexes, and the Tracking tab loads its customer list only when you open Customers. The 1 lakh seed runs in the SQL Editor, and `scripts/loadtest/remove_loadtest_data.sql` removes load-test data again.

## What was new in v0.4

- **Providers are their own logins.** They sell and deliver; they don't buy. Approved v0.3 sellers become providers automatically when you run the new schema.
- **Chat:** one inbox (`/messages`) for direct, listing, order, project, loan and ticket chats, with unread counts, live updates (Supabase Realtime, with a 5-second refresh as a fallback), hidden contact details, a limit of 30 messages a minute, and the team able to see and join every chat.
- **Email:** every important change (order forwarded, project milestone, delivery dispatched, ticket reply, loan decision, and more) is queued in the database and sent through Resend. Each person can choose which emails they get in Profile → Email Preferences. The team can see the outbox, retry failed emails ("Send Again") and queue a test email from Operations → Email.
- **Tracking:** projects with milestones, updates and goals (for Visibility work); deliveries with forward-only steps and customer confirmation; running services with health, history and automatic uptime checks; support tickets with reply-time targets (urgent 2 h, high 8 h, normal 24 h, low 72 h).
- **Superadmin tracking:** how many orders, projects, applications, deliveries, services and tickets each individual, company and bank has, and what stage each is at, plus a "Needs attention" strip.

## Folder layout

```
Rules.md                        The platform rules (read this first)
api/admin/create-user.js        Superadmin "Add User"
api/email/flush.js              Sends queued emails through Resend
api/health/check.js             Checks running services' health addresses
api/meetings/join.js            Checks who may join, then makes a private Daily video room and pass
scripts/seed.mjs                Creates the demo accounts and demo data
scripts/build-schema.mjs        Rebuilds jaipur-portal-supabase-schema.sql from the migrations
supabase/migrations/            The whole database, in order:
  20261221090000_jaipur_portal.sql        Profiles, enquiries, banks, loans
  20261221090100_demo_seed_function.sql
  20261221110000_marketplace.sql          Providers, listings, orders
  20261222090000_platform.sql             Chat, email, projects, deliveries, services, support, tracking
  20261222090100_platform_demo_seed.sql
  20261223090000_enquiry_flow_meetings.sql  Enquiry flow, meetings, speed fixes for many users
jaipur-portal-supabase-schema.sql  All six files above in one, for the SQL Editor
LOADTEST.md                     1 lakh user test: results, how to run it, plan limits
scripts/loadtest/               seed_1lakh.sql (staging data) and k6-portal.js (load test)
supabase/seed_full_demo.sql     Optional: fills every screen with demo data
src/                            React app
vercel.json                     Build settings, page routing and the two daily jobs
.env.example                    Every setting the app needs
```

---

## 1. Set up Supabase

1. Create a project at [supabase.com](https://supabase.com) (the free plan is fine). Pick the Mumbai (ap-south-1) region if most users are in India.
2. Create the database. Either way works:
   - **SQL Editor (easiest):** open SQL Editor → New query, paste the whole of `jaipur-portal-supabase-schema.sql`, press Run. It holds the six files in `supabase/migrations/` in the right order.
   - **Already ran v0.2, v0.3 or v0.4?** Run the new `jaipur-portal-supabase-schema.sql` over it. It is safe to run again and keeps your data. Approved sellers become providers, and existing marketplace chats move into the new chat system.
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

6. **Optional: fill every screen with demo data.** After the schema, open SQL Editor → New query, paste the whole of `supabase/seed_full_demo.sql` (also shipped as `jaipur-portal-full-demo-seed.sql`) and press Run. It makes 63 confirmed demo logins (password `Demo@1234`), 8 banks with 15 offers, 124 pillar enquiries, 38 loans, 14 providers with 57 listings, 62 orders and enquiries, 28 projects, 9 deliveries, 34 services, 32 support tickets and 67 chats. It sends no emails. It **replaces** all requests, loans, banks, marketplace, project, delivery, service, ticket and chat data, so don't run it on a live site with real customers. Your own accounts, such as your superadmin, are kept. Bulk demo addresses end in `.example`, and all UPI, bank and GSTIN values are fake. It is safe to run again. The logins are written straight into Supabase's auth tables; if one ever won't sign in, use `npm run seed` or Authentication → Add user for that address instead.

7. **Turn on live chat updates (optional).** The schema adds chat messages to Supabase Realtime when it can. If chats only refresh every 5 seconds, open Database → Publications → `supabase_realtime` and make sure `chat_messages` is ticked.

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
| `RESEND_API_KEY`, `EMAIL_FROM`, `CRON_SECRET` | See "Emails from the platform" below. Optional for local testing. | **No.** Server only. |
| `DAILY_API_KEY` | See "Video meetings (Daily)" below. Optional for local testing. | **No.** Server only. |

Then:

```
npm install
npm run seed      # creates the demo accounts and demo requests
npm run dev       # http://localhost:5173
```

`npm run dev` also runs the `/api` functions locally, so "Add User", email sending and Check Now work without the Vercel CLI.

`npm run seed` can be run again at any time. It resets the demo accounts' passwords and replaces all requests, offers and banks with the demo set. **Don't run it on a live site with real data.**

### Demo accounts (password `Demo@1234`)

| Type | Role | Email | Where to log in |
|---|---|---|---|
| 3 | Superadmin | arjun.sharma@jaipurtech.in | User Login → Operations Center |
| 3 | Jaipur Technology team (staff) | pooja.rathi@jaipurtech.in | User Login → Operations Center |
| 2 | Customer | vikram@aravalliprecision.in | User Login → Dashboard |
| 2 | Customers | meera@sitapuraauto.in, rohan@kukasforgings.in, ananya@bhiwadisteel.in | User Login → Dashboard |
| 1 | Provider (organization, hardware and delivery duties) | sales@apexcontrols.in | User Login → Dashboard |
| 1 | Provider (organization, service duty) | services@jaipurmechatronics.in | User Login → Dashboard |
| 1 | Provider applicant (waiting for approval) | projects@rajputanasi.in | User Login → Marketplace |
| 1 | Bank officer (HDFC) | credit.desk@hdfcbank-partner.in | Partner Login → HDFC Bank Industrial Desk |
| 1 | Bank officers (SIDBI, ICICI, SBI) | machinery@sidbi-partner.in, corporate@icici-partner.in, sme@sbi-partner.in | Partner Login → their bank |

The full demo seed adds about 50 more logins; it prints them at the end.

Before going live, change these passwords or remove these accounts (Authentication → Users), and make your real Superadmin through the dashboard's "Add User".

### Making your first real Superadmin

Everyone who signs up on the site becomes a customer; nobody can make themselves an admin. To promote someone without the demo admin, run this once in the SQL Editor:

```sql
update public.profiles set role = 'superadmin' where email = 'you@yourcompany.in';
```

## Emails from the platform (Resend)

Supabase still sends the login emails (confirm address, reset password). Everything else, like "your order was forwarded" or "new reply on SUP-5004", is queued in the `email_outbox` table and sent by `api/email/flush.js` through [Resend](https://resend.com). Until you set this up, emails simply wait in the queue; nothing breaks.

1. Make a Resend account and verify your sending domain (Resend → Domains; it gives you DNS records to add where your domain is managed).
2. Create an API key in Resend.
3. In Vercel → Project Settings → Environment Variables add:
   - `RESEND_API_KEY`: the key from step 2.
   - `EMAIL_FROM`: like `Jaipur Technology <noreply@your-domain.in>`, on the domain you verified.
   - `CRON_SECRET`: any long random string. Vercel uses it to run the daily jobs.
4. Redeploy.
5. Sign in as Superadmin → Operations Center → Settings and fill in the **site address** (your Vercel address, used for links in emails), the **support email**, and **Jaipur Technology's payment details** (what customers see when they pay for an accepted order). Then Operations → Email → "Queue Test Email".

When someone makes a change in the app, the browser asks the server to send the queued emails a few seconds later, so emails normally go out within a minute. The daily Vercel job is a backstop. Failed emails are retried up to 5 times; the team can retry from Operations → Email. Demo addresses (`.example`, `.test`, `example.com` and the demo company domains) are never emailed.

You can use another provider instead of Resend, but then `api/email/flush.js` needs changing.

## Video meetings (Daily)

Scheduling, invites, requests and notes work without any setup. The video itself runs on [Daily](https://www.daily.co), inside the Meeting Room page, so nobody leaves the platform. Until you add a key, the room says that video isn't set up yet.

1. Make a Daily account and copy your API key (Daily dashboard → Developers).
2. In Vercel → Project Settings → Environment Variables add `DAILY_API_KEY`, then redeploy.

Each meeting gets a private room. `api/meetings/join.js` first asks the database whether the person may join: they must be invited, or on the Jaipur Technology team, and it must be between 15 minutes before the start and an hour after the end. Only then does it make a pass for that one person, which stops working when the meeting's time is over. Team members join as hosts. Daily's free plan includes 10,000 participant minutes a month; after that it's $0.004 per participant minute (Daily's pricing page, December 2026).

## Tallyforge reports

The connection follows the written contract in the Tallyforge task (`jtc-connect-contract.md`, version 1). Only `api/services/forge.js` talks to Tallyforge, from the server. Tokens are sealed (AES-256-GCM, key derived from the shared secret) before they go into the database, and only the signed-in member's own active purchase can use them.

On Tallyforge's Vercel project: `JTC_CLIENT_SECRET` (a long random secret you create), `JTC_REDIRECT_URIS=https://jtc-services.vercel.app/services/connected` and, if you like, `JTC_NAME`.

On this project's Vercel project, then redeploy:

| Setting | Value | Shown in the browser? |
|---|---|---|
| `TALLYFORGE_URL` | Tallyforge's address, e.g. `https://tallyforge.vercel.app` | No. Server only. |
| `TALLYFORGE_CLIENT_ID` | `jtc` | No. Server only. |
| `TALLYFORGE_CLIENT_SECRET` | the same secret as `JTC_CLIENT_SECRET`, 16 characters or more | **No.** Server only. Never a `VITE_` setting. |
| `TALLYFORGE_REDIRECT_URI` | `https://jtc-services.vercel.app/services/connected` | No. Server only. |

## Service health checks

For each running service the team can add a public `https` health address. `api/health/check.js` calls each one; two failures in a row mark the service as down and email the customer and the team. Private and local addresses are refused. On Vercel's free Hobby plan the automatic check runs once a day (03:30 UTC); the team can press **Check Now** in Operations → Services at any time. For checks every few minutes you need Vercel Pro (change the schedule in `vercel.json`) or an outside cron service calling `/api/health/check` with the header `Authorization: Bearer YOUR_CRON_SECRET`.

## 3. Deploy to Vercel

**From GitHub (recommended):**

1. Put this folder in a GitHub repository (the `.gitignore` already keeps `.env.local` and `node_modules` out).
2. In Vercel: Add New → Project → import the repository. Vercel detects Vite; leave the build settings as they are.
3. Under Environment Variables add `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, for emails `RESEND_API_KEY`, `EMAIL_FROM` and `CRON_SECRET`, and for video meetings `DAILY_API_KEY`.
4. Press Deploy.
5. Copy the address Vercel gives you (like `https://jaipur-portal.vercel.app`) into Supabase → Authentication → URL Configuration: set it as Site URL and add `https://jaipur-portal.vercel.app/**` to Redirect URLs. If you add your own domain later, add that too.

**From the command line instead:**

```
npm i -g vercel
vercel                    # first time: links the folder to a Vercel project
vercel env add VITE_SUPABASE_URL
vercel env add VITE_SUPABASE_ANON_KEY
vercel env add SUPABASE_SERVICE_ROLE_KEY
vercel env add RESEND_API_KEY
vercel env add EMAIL_FROM
vercel env add CRON_SECRET
vercel env add DAILY_API_KEY
vercel --prod
```

The `VITE_` values are baked into the site at build time, so redeploy after changing them.

`vercel.json` sends every page address (like `/finance/offerings`) to the React app so refreshing a page works, keeps `/api/...` for the functions, runs the email backstop (03:00 UTC) and health checks (03:30 UTC) once a day, and adds basic security headers.

---

## How the data is protected

- Row Level Security is on for every table, and browsers can only read. Every change goes through a database function that checks who is calling, their role, that their account is active, and the allowed status changes.
- Each person sees only their own work: customers their own orders, projects, deliveries, services, loans and tickets; providers only what Jaipur Technology forwarded or assigned to them; bank officers only loans routed to their bank. The Jaipur Technology team sees everything.
- Customers never see a provider's payout details, and providers never see a customer's email or phone. Contact details typed into chats between outside parties are replaced with "[email hidden]" or "[phone hidden]".
- Internal project notes are visible only to Jaipur Technology and the provider on the project, never to the customer.
- New sign-ups are always customers. Only the Superadmin can approve a provider, change roles, set provider support duties or change platform settings. Staff can run day-to-day work.
- The service role key is used only in the server functions and `scripts/seed.mjs`. The email and health jobs accept only the cron secret or a signed-in Jaipur Technology team member.
- The health checker refuses private, local and non-https addresses.
- The database won't let you remove or demote the last active Superadmin.
- Deactivating an account blocks every action at once. To cut off the Supabase login completely, also ban or delete the user in Supabase → Authentication → Users.

## Notes

- Figures in the demos (scores, limits, rates, offer terms, prices) are sample content, not real terms. All UPI, bank and GSTIN values in the demo data are fake.
- Prices and quotes are free text; amounts like `₹1.2 Cr` or `50 Lakh` are also read into a number for sorting.
- Money does not move through the portal. It shows customers how to pay Jaipur Technology and tracks payout status to providers; the payments themselves happen outside.

## What was tested

**v0.5.1**
- **Database:** all 29 groups of rule checks pass again with the faster read rules, so nobody sees more than before. Every Superadmin dashboard call was timed with 1 lakh users: all under 0.25 s. The cleanup script removed 1 lakh load-test users in 8 runs of about 20 seconds each and left the demo data as it was.
- **Browser:** Show more and Show less checked on the Superadmin's Users, Requests, Orders, Projects, Support, Deliveries, Services, Email, Meetings, Tracking and Messages, and on customer pages, at desktop and phone size, with no sideways scrolling and no errors. The v0.4 and v0.5 walkthroughs still pass.

**v0.5**
- **Database:** the new schema applies twice on a fresh database and over a v0.4 database full of demo data, keeping every row. 11 new groups of rule checks pass for the enquiry flow and meetings: who can ask, brief, propose, accept, decline and withdraw, who can see, schedule, join and end a meeting, the email each step sends, and that nobody can write to the tables directly. The 18 v0.4 groups still pass.
- **1 lakh users:** the database was filled with 1,00,000 customers and their data, and every dashboard call was timed as each kind of user. The slow team screens were fixed. With 20 people at once, the typical answer was 8 ms and 95% were under 28 ms, with no errors. Details are in `LOADTEST.md`.
- **Browser:** clicked through in headless Chrome against a local stand-in for Supabase. A customer filled in the brief, chatted, asked for a meeting and accepted a proposal, which started the project. The team saw "Briefs ready", sent a proposal, scheduled meetings and confirmed a request. A second customer declined a proposal, and a provider and a bank officer saw only their own meetings. Phone-size screens fit. The v0.4 walkthroughs still pass. No errors.
- **Meeting join:** checked against a stand-in for Daily's API. Invited people got a private room and their own pass, the team joined as host, someone not invited was refused, and the room said so when no key was set.
- **Not tested:** real video calls (needs your Daily key), the k6 script against a real Supabase project (needs a staging project), and everything listed under v0.4 below.

**v0.4**

- The database files were applied twice to a fresh PostgreSQL database (with Supabase's roles and `auth` schema stubbed in), and once over a v0.3 database full of data, which kept every row and moved sellers and chats over correctly. 18 groups of rule checks passed (every rule in `Rules.md`, including chat hiding, forwarding, payment details, projects, deliveries, services, tickets, email queue and preferences, tracking, and blocked direct writes), plus the 16 older portal checks. The full demo seed ran twice; every dashboard function was then called as each of its logins (299 calls, none failed, slowest 20 ms).
- The app was clicked through in a headless Chrome against a local stand-in for Supabase as: a customer (dashboard, project update, masked order chat, new ticket, buying hardware with an address, asking Jaipur Technology about a listing, inbox, paying Jaipur Technology), staff (forwarding an order, tracking, creating a project with a provider, adding a service and being refused a local address, managing and answering a ticket, email outbox, settings locked), a provider (accepting the order, updating a delivery, answering an assigned ticket, payouts, being stopped from buying), a customer accepting finished work and confirming a delivery, a bank officer (loan chat, no customer emails shown), and the Superadmin (payment settings, approving a provider who then gets a provider dashboard, setting support duties). Phone-size screens were checked for sideways scrolling. No errors.
- **Not tested:** a real Supabase project, a real Vercel deployment, Supabase Realtime live updates (the 5-second refresh was tested), real emails through Resend, the daily Vercel jobs, and health checks against real websites. Those need your accounts.
