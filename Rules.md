# Jaipur Technology Platform Rules

These are the rules of the platform. Each rule says where the code enforces it, so a rule is never only a promise on paper. Database rules live in `supabase/migrations/` (all combined in `jaipur-portal-supabase-schema.sql`); the app only shows what those rules allow.

The one idea behind every rule: **everything goes through Jaipur Technology.** It is a business-to-business group: every deal, quote, MOU and payment runs between a business and Jaipur Technology, never straight between two businesses. Businesses may still chat and meet each other (R11.6). Jaipur Technology receives every request, sources it from the group, checks quality with its own engineers, takes payment, runs support and can see and track everything.

---

## 1. The three profile types

| Type | Who | Role in the database | Dashboard |
|---|---|---|---|
| **Type 1: Partners** | Freelancers and organizations who build custom software, supply hardware or deliver services; banks and NBFCs who give finance | `provider` (freelancer or organization), `partner` (bank or NBFC officer) | `/dashboard` (providers), `/partner` (banks) |
| **Type 2: Customers** | Businesses who buy and enquire in Grow, use services in Run, grow their brand in Visibility and apply for money in Finance | `customer` | `/dashboard` |
| **Type 3: Jaipur Technology** | The Superadmin and the Jaipur Technology team, including its engineers | `superadmin`, `staff` | `/admin` (Operations Center) |
| **Type 4: a provider's own clients** | People a Type 1 provider sells to. They are not on the platform; only that provider knows them, in its private CRM | none | none |

**R1.1 One profile, one type; every business also buys.** Every login has exactly one role. Since v0.6 a Type 1 provider is a business like any other: it can also buy in the marketplace, send enquiries, apply for loans, report problems and receive deals, with the same login. *Enforced:* `profiles.role` check constraint; buyer functions use `require_role(array['customer', 'provider'])`.

**R1.2 Everyone signs up as a customer.** Nobody can pick their own role. *Enforced:* `handle_new_user()` always creates a `customer` profile; there are no insert or update policies on `profiles`.

**R1.3 Only the Superadmin changes roles.** Only a Superadmin can make someone staff, a bank officer, a provider or another Superadmin, or deactivate a login. At least one active Superadmin must always remain. *Enforced:* `admin_set_user()` requires `superadmin`.

**R1.4 Becoming a provider (Type 1).** A customer applies from the Marketplace or `/dashboard` as a freelancer or an organization, for one or more lines: Vendor (software and hardware), Pines (services) or Reseller (system integration). The Superadmin approves or rejects. Approval turns the login into a `provider`. *Enforced:* `request_seller_access()`, `admin_decide_seller_access()`.

**R1.5 Bank and NBFC officers** are added by the Superadmin and belong to exactly one bank or NBFC. *Enforced:* `partner_needs_bank` constraint, `admin_set_user()`.

**R1.6 Partial Jaipur Technology duties.** The Superadmin can give a provider support duties for chosen areas (hardware, software, service, delivery, visibility). That provider then handles only the support tickets and deliveries Jaipur Technology assigns to them, and still cannot see anything else. *Enforced:* `provider_profiles.support_scopes`, `admin_set_provider_profile()`, `team_update_ticket()`, `team_create_delivery()`.

**R1.7 Team members (staff)** run day-to-day operations: requests, orders, projects, deliveries, services, support, chat and email. Only the Superadmin manages people and roles, banks and bank offers, provider approvals and duties, payment details, email settings and the landing page. *Enforced:* `is_team()` in read rules; `require_role(array['staff','superadmin'])` versus `require_role(array['superadmin'])` in each function.

---

## 2. Jaipur Technology in the middle

**R2.1 Requests go to Jaipur Technology first.** Every enquiry, loan application, marketplace order and support ticket is received by Jaipur Technology. A partner only sees it after Jaipur Technology forwards it. *Enforced:* banks only see loans with status `routed` or later (`partner_overview()`); providers only see orders with `forwarded_at` set (`market_requests` read rule, `seller_requests()`).

**R2.2 Customers pay Jaipur Technology, never a partner.** Once a provider accepts an order, the customer sees Jaipur Technology's payment details. Partners' payout details are visible only to that partner and Jaipur Technology, who pays the partner. *Enforced:* `order_payment_details()` returns the company details from `platform_settings`; `payout_details` read rule; payout status per order and project (`team_set_payout()`).

**R2.3 No contact details are exchanged.** Customers, providers and banks see each other's names and companies, never email addresses or phone numbers. Email addresses and phone numbers typed into a chat between them are hidden automatically. *Enforced:* JSON shapes (`market_json`, `loan_json`, `project_json`) leave out emails for the other side; `mask_contacts()` in `send_chat()`.

**R2.4 Jaipur Technology can see every conversation.** Every chat thread is readable by the team. Customers and partners cannot start a private chat with each other; they talk inside the project, order, loan or support ticket that Jaipur Technology set up. *Enforced:* `chat_threads` and `chat_messages` read rules; only team members can call `team_open_direct_chat()`; `open_listing_chat()` connects a customer with Jaipur Technology, not the provider.

**R2.5 Jaipur Technology's own catalogue.** The team can publish Run services, software and hardware under the name Jaipur Technology, without a provider. *Enforced:* `save_listing()` lets team members publish with `by_platform = true`.

---

## 3. What each profile can see

| Data | Customer | Provider | Bank/NBFC | Team | Superadmin |
|---|---|---|---|---|---|
| Their own profile | ✓ | ✓ | ✓ | all | all |
| Live listings | ✓ | ✓ | ✓ | all | all |
| Their enquiries, loans, orders | own | orders forwarded to them | loans routed to their bank | all | all |
| Projects | own | projects they are on | | all | all |
| Project internal notes | | ✓ (their projects) | | ✓ | ✓ |
| Deliveries | own | ones they ship | | all | all |
| Services and health | own | ones they run | | all | all |
| Support tickets | ones they opened | ones they opened or are assigned | ones they opened | all | all |
| Chat threads | ones they are in | ones they are in | ones they are in | all | all |
| Email log | | | | ✓ | ✓ |
| Payout details | | own | | ✓ | ✓ |
| Tracking of every profile | | | | ✓ | ✓ |

*Enforced:* Row Level Security is on for every table. There are only read rules; every change goes through a function that checks who is calling.

---

## 4. Tracking

Every tracked item has a reference number, a status and a dated history of who changed it.

| Item | Reference | Statuses | Who moves it |
|---|---|---|---|
| Pillar enquiry | GRW-, RUN-, VIS-, FCO- | submitted → in review → quote sent → closed (or withdrawn) | Team; customer may withdraw before a quote |
| Loan application | FIN- | submitted → routed → term sheet issued → approved or declined (or withdrawn) | Team routes; bank decides; customer may withdraw until the bank responds |
| Marketplace order or enquiry | ORD-, MKT- | placed → forwarded → accepted → fulfilled (or declined, cancelled) | Team forwards or declines; provider accepts, declines, fulfils; customer may cancel before fulfilment |
| Project (Grow, Visibility goals, Run setup) | PRJ- | planning → in progress → on hold → review → completed (or cancelled) | Team; provider members update milestones and progress; customer accepts at review |
| Hardware delivery | DLV- | preparing → dispatched → in transit → out for delivery → delivered (or failed, returned) | Team or the assigned shipper; customer confirms receipt |
| Service and its health | SRV- | active, paused, ended; health operational, degraded, down, maintenance | Team or the provider running it; the uptime monitor |
| Support ticket | SUP- | open → in progress → waiting on you → resolved → closed | Team or the assigned provider; opener replies, closes or reopens |
| Provider application | | pending → approved or rejected; approved → revoked | Superadmin |

**R4.1 Status changes only move forward along the arrows above.** *Enforced:* each update function checks the current status before changing it.

**R4.2 Every change is recorded** with who made it, their side and a note, and shown on the timeline. *Enforced:* `history_entry()` on enquiries, loans, orders and deliveries; `project_updates`, `service_events` and ticket history.

**R4.3 Project progress** is the share of milestones marked done, unless the team sets it by hand. Visibility projects also track a goal (for example "Leads per month: 40 of 60"). *Enforced:* `project_json()`, `update_project_goal()`.

**R4.4 Service health.** A service can have an https address that the uptime monitor checks. Going down or coming back is recorded and emailed to the customer. Only https addresses on public host names are accepted. *Enforced:* `team_save_service()`, `record_monitor_result()`, `api/health/check.js`.

**R4.5 Superadmin tracking.** The Operations Center shows, for every provider, bank and customer, how many enquiries, applications, orders, projects, deliveries, services and tickets they have and where each one stands, as Jaipur Technology and not as a partner. *Enforced:* `admin_tracking()`, `admin_profile_activity()`.

---

## 5. Support

**R5.1 Everyone gets support from Jaipur Technology.** Customers, providers and banks open tickets with Jaipur Technology. *Enforced:* `open_ticket()`.

**R5.2 Response time targets** from when a ticket is opened: urgent 2 hours, high 8 hours, normal 24 hours, low 72 hours. A ticket past its target with no reply is flagged in the Operations Center. *Enforced:* `support_tickets.first_response_due`, `admin_tickets()`.

**R5.3 Assignment.** The team can assign a ticket to a team member, or to a provider whose support duties cover that area (R1.6). *Enforced:* `team_update_ticket()`.

**R5.4 Limits.** Up to 10 open tickets per person. The opener can close a ticket at any time and reopen a resolved ticket within 7 days. *Enforced:* `open_ticket()`, `ticket_opener_action()`.

---

## 6. Chat

**R6.1 Chat happens on the platform only,** inside a support ticket, order, project, loan, listing question or a direct thread started by the team. *Enforced:* see R2.4.

**R6.2 Message limits:** 1 to 4,000 characters, up to 30 messages a minute per person. *Enforced:* `send_chat()`.

**R6.3 Unread messages** are counted per person and thread. New messages arrive live when Supabase Realtime is on, and every 5 seconds otherwise. *Enforced:* `chat_participants.last_read_at`, `mark_chat_read()`, `my_chats()`.

**R6.4 Chat emails.** If someone has not read a thread, they get at most one email about it every 30 minutes, unless they turned chat emails off. *Enforced:* `notify_chat()`.

---

## 7. Email

**R7.1 Every email is queued first** in `email_outbox`, then sent by `api/email/flush.js` through the email provider. Nothing is lost if the provider is down; failed emails are retried up to 5 times with growing gaps. *Enforced:* `enqueue_email()`, `email_claim_batch()`, `email_mark_result()`.

**R7.2 Who gets which email.**

| Event | Email goes to |
|---|---|
| Enquiry, loan, order, project, delivery, ticket status changes | The customer (or ticket opener) |
| Order forwarded to a provider; project or ticket assigned | That provider |
| Loan routed to a bank | That bank's officers |
| New request, order, ticket or reply for the team | The support inbox set by the Superadmin |
| Service goes down or recovers | The customer |
| Unread chat message | The other people in the thread (R6.4) |
| Provider application decided | The applicant |

**R7.3 Preferences.** People can turn off chat emails and update emails in their profile. Account and security emails, and ticket replies, always go. *Enforced:* `email_preferences`, `enqueue_email()`.

**R7.4 No email addresses leave the platform in emails** to the other side: emails never include the other party's contact details, only a link back to the platform. *Enforced:* email bodies are built in `enqueue_email()` callers from names and references only.

**R7.5 Enquiry and meeting emails** (v0.5): the customer is emailed when the team has questions and when a proposal or a revised proposal arrives; the team inbox is told when a brief is added or changed, a proposal is accepted or declined, or someone asks for a meeting. Everyone invited to a meeting is emailed when it's scheduled, moved or cancelled, and gets the notes afterwards. *Enforced:* `team_start_discovery()` (via `trg_enquiry_email()`), `save_enquiry_brief()`, `team_send_proposal()`, `decide_proposal()`, `request_meeting()`, `team_schedule_meeting()`, `team_cancel_meeting()`, `team_end_meeting()`.

---

## 8. Data and security rules

**R8.1** Row Level Security is on for every table, with read rules only. *Enforced:* every migration.

**R8.2** The service role key is only used on the server (`api/` on Vercel), never in the browser. *Enforced:* only `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` reach the browser.

**R8.3** Payout and payment details are checked for format: UPI `name@bank`, account 9 to 18 digits, IFSC like `HDFC0001245`, GSTIN 15 characters. *Enforced:* `save_payout_details()`, `admin_save_settings()`.

**R8.4** Server jobs (`api/email/flush.js`, `api/health/check.js`) only run for a signed-in user or with the `CRON_SECRET`. *Enforced:* both files check the request first.

**R8.5** Deactivated logins can do nothing. *Enforced:* `require_role()` stops them; `my_role()` returns nothing for them.

**R8.6 Lists stay fast with lakhs of rows.** The team's lists show the 300 that need attention first, and any older item is found by reference, company or title. People's own lists start from their own rows. *Enforced:* `admin_market_requests()`, `admin_projects()`, `admin_tickets()`, `admin_deliveries()`, `admin_services()`, `admin_requests()`, `admin_find_work()`, `my_chats()`. Measured in `LOADTEST.md`.

---

## 9. From enquiry to project (Grow, Run and Visibility enquiries)

| Stage | Status | Who acts |
|---|---|---|
| Enquiry received | Submitted / In Review | Jaipur Technology |
| Gathering details | Gathering Details | The team asks questions; the customer answers and fills in the brief |
| Proposal | Proposal Sent | The customer accepts or declines |
| Accepted | Accepted | Jaipur Technology adds providers to the project it started |
| Declined | Proposal Declined | The team asks more or sends a revised proposal |

**R9.1 Finance enquiries are not in this flow.** They go to a bank as before. *Enforced:* `team_start_discovery()`, `save_enquiry_brief()`, `team_send_proposal()` refuse finance.

**R9.2 Questions happen in the enquiry chat**, between the customer and Jaipur Technology only. Starting it moves the enquiry to Gathering Details and emails the customer. *Enforced:* `team_start_discovery()`, `open_enquiry_chat()`, chat kind `enquiry`.

**R9.3 The brief** (goal, scope, budget, timeline, up to 10 file links) can be filled in by the customer or the team until the customer accepts. File links must be `https://`; files themselves stay where the customer keeps them (Google Drive, Dropbox, OneDrive). Only the customer and the team can read it, and the team is told when the customer changes it. *Enforced:* `save_enquiry_brief()`, read rule on `enquiry_briefs`.

**R9.4 Only Jaipur Technology sends proposals**, with scope, price, milestones (1 to 20), optional timeline, validity date and terms. A new proposal replaces the one still waiting. The team can take back a proposal the customer hasn't answered. *Enforced:* `team_send_proposal()`, `team_withdraw_proposal()`.

**R9.5 Accepting starts the project.** When the customer accepts a proposal that hasn't expired, the project is created for them with the proposal's milestones, price and dates, and the enquiry is locked. Declining needs a reason, which goes to the team. *Enforced:* `decide_proposal()`.

**R9.6 Withdrawing** is allowed until the customer accepts; a waiting proposal is withdrawn with it. *Enforced:* `withdraw_request()`.

---

## 10. Meetings

**R10.1 Jaipur Technology schedules every meeting** and hosts it. The team picks the time (IST), length (15 minutes to 4 hours) and people (up to 20), and can link it to an enquiry, project, ticket, order or loan. Everyone invited is emailed, and a note goes into the linked chat. *Enforced:* `team_schedule_meeting()`.

**R10.2 Anyone else asks for a meeting** about their own work, with times that suit them. Up to 5 requests can wait at once. The team confirms it with a time, moves it or cancels it with a reason; each change is emailed. *Enforced:* `request_meeting()`, `team_schedule_meeting()`, `team_cancel_meeting()`.

**R10.3 Only the people invited, and the Jaipur Technology team, can join**, from 15 minutes before the start until an hour after the planned end. The database checks each person before the server makes a video pass that works for that one person and that meeting's time only. Someone who declined must accept first. *Enforced:* `meeting_join()`, `api/meetings/join.js` (private Daily room, personal meeting token).

**R10.4 Only participants and the team can see a meeting.** *Enforced:* read rules on `meetings` and `meeting_participants`, `meeting_detail()`, `list_meetings()`.

**R10.5 The team closes the meeting** and writes the notes, which are emailed to everyone who didn't decline and posted in the linked chat. *Enforced:* `team_end_meeting()`.

**R10.6 Bank officers** can be in meetings about loans routed to their bank, and nothing else of the customer's. *Enforced:* `meeting_link_allowed()`.

---

## 11. Businesses, sign-in and the group (v0.6)

**R11.1 Sign in first.** Grow, Run, Visibility, Finance, their offerings and the marketplace open only to signed-in users. Visitors see the public landing page only. *Enforced:* `RequireRole` around those routes in `src/App.jsx`; the read rules on `listings`, `catalog_items` and `loan_offers` require `auth.uid()`.

**R11.2 Every business has a profile** showing its relationship with Jaipur Technology: when it joined, its tier (member, growth partner, strategic partner), the quality-verified mark, deals done, quality checks passed, problems solved and its growth since joining (monthly revenue, team and clients it records itself). The business chooses whether to be listed in the group directory and whether to show growth. Tier and verified mark are set by the team only. *Enforced:* `business_profiles`, `business_growth`, `save_my_business()`, `save_growth()`, `team_set_business()`, `business_view()`, `business_directory()`.

**R11.3 Invite link.** A business can share its sign-up link; the new business is recorded as brought in by it, once, within 14 days of joining. *Enforced:* `claim_referral()`.

**R11.4 Public numbers only.** The landing page shows only totals (businesses, providers, deals delivered, checks passed, average saving, engineer visits, problems solved), never a name or a price. *Enforced:* `public_ecosystem_stats()`, the only function anonymous visitors can call.

**R11.5 Type 1 and Type 2 see each other's business name in a deal, never each other's price** (R14.3).

**R11.6 Chat and meetings are allowed between businesses.** A Type 2 business and a Type 1 provider may chat or meet. Deals, quotations and MOUs still only go through Jaipur Technology. As before, email addresses and phone numbers typed into chats are hidden (R2.3).

## 12. Problems

**R12.1 Any business can tell Jaipur Technology a problem** it faces: hardware or software, operational or not, people, finance, marketing or compliance. *Enforced:* `submit_problem()`.

**R12.2 Only the business and Jaipur Technology see a problem.** No other business, Type 1 included, can read it. *Enforced:* read rule on `business_problems` (team only); `my_problems()` returns only the caller's.

**R12.3 Jaipur Technology answers with one offer**, a deal (R14), after sourcing it from the group (R13). The business accepts or declines it. *Enforced:* `team_update_problem()`, `team_award_quote()`, `decide_deal()`.

## 13. Sourcing from the group

**R13.1 Jaipur Technology asks for quotes.** For a problem or any requirement, the team writes a request for quotes and invites up to 60 businesses, usually Type 1 providers and sometimes a Type 2 business that makes the item. The business that needs it is never invited. *Enforced:* `team_create_rfq()`, `team_invite_suppliers()`, `team_suggest_suppliers()`.

**R13.2 Each quote goes only to Jaipur Technology.** A supplier sees the requirement, never the buyer's name, the market price or other quotes. *Enforced:* `my_quote_requests()`, `submit_quote()`, team-only read rules on `sourcing_*`.

**R13.3 The team picks the best quote** and it becomes a draft deal. *Enforced:* `team_award_quote()`.

## 14. Deals, MOUs and quality

**R14.1 Every deal has two sides, both with Jaipur Technology**: the client with Jaipur Technology, and Jaipur Technology with the supplier. There is no agreement between the two businesses. *Enforced:* `deals` (one buyer, one supplier, Jaipur Technology in the middle).

**R14.2 Commission from both sides.** The client pays the supplier's price plus the client commission; the supplier gets its price minus the supplier commission. Defaults are 5% and 5%, set by the Superadmin; the team can change them per deal before it is offered. *Enforced:* generated columns `buyer_price_rupees`, `provider_payout_rupees`; `b2b_settings()`, `admin_save_b2b_settings()`.

**R14.3 Each side sees only its own figure.** The client sees what it pays. The supplier sees its quote, the commission and its payout. Only the team sees both and the margin. *Enforced:* `deal_detail()` and `deal_json()` shape the deal per side.

**R14.4 Papers.** When the client accepts, each side gets its own MOU with Jaipur Technology (a printable template), signs it and adds a link to the signed copy. Work starts only when both MOUs are signed. The team adds purchase orders, invoices and reports for one side at a time. *Enforced:* `decide_deal()`, `record_signed_copy()`, `team_deal_status()`, `team_add_deal_document()`. The MOU template should be checked by a lawyer before real use.

**R14.5 Quality check before hand-over.** A Jaipur Technology engineer is assigned, every check must pass before hand-over, a failed check sends the work back, and the deal can be completed 7 days after delivery (or when the client confirms). *Enforced:* `team_set_checks()`, `team_check_result()`, `team_deal_status()`, `confirm_deal()`.

**R14.6 Engineers on request.** Any business can ask for a qualified Jaipur Technology engineer to inspect, install, repair, maintain, consult, check quality or train. The team books a team member as the engineer and records the visit report. *Enforced:* `request_engineer()`, `team_update_engineer_request()` (engineer must be staff or Superadmin).

## 15. Reselling Jaipur Technology products

**R15.1 Only Type 1 providers see the partner catalog** of Jaipur Technology's in-house products and services, with partner prices. *Enforced:* read rule on `partner_catalog`; `place_resale_order()` requires `provider`.

**R15.2 The provider sells at its own price and pays Jaipur Technology the partner price.** Who it sells to (its Type 4 clients) stays in its private CRM; the order to Jaipur Technology has no client name. *Enforced:* `resale_orders` has no client column; `crm_deals.resale_order_id` links it only in the provider's own CRM.

## 16. Free business tools

**R16.1 Free business tools.** Inventory (billing and stock), employees (HRM) and private to-do notes are free for every business; the client CRM is for Type 1 providers. The Superadmin can set a small monthly maintenance fee (0 by default). *Enforced:* `tools_me()` (customer or provider), `tools_me_crm()` (provider only), `platform_settings.tools_fee_rupees`.

**R16.2 A business's tool data is private to its login.** The Jaipur Technology team sees only whether each tool is in use, never what is inside. *Enforced:* "owner only" read rules on `inv_*`, `crm_*`, `hr_*`, `todo_notes`; `admin_businesses()` returns only yes or no per tool.

## 17. Offerings by kind of business (v0.7)

**R17.1 The company profile decides what a business sees.** At first login a business fills in its company profile. The kind of business it picks puts it in one of five groups:

| Group | Kinds of business |
|---|---|
| Clients | Manufacturer, trader, service company, startup, something else |
| Engineers & freelancers | Engineer, freelancer |
| System houses & SIs | System house or system integrator |
| Companies | Solution company |
| Vendors | Vendor or supplier |
| Dealers & distributors | Dealer or distributor (v0.9; gets whatever vendors had, once) |

Until the profile is filled in, a customer login counts as a client and a provider login as a system house (or as an engineer if it applied as one). A business can change its profile any time in Profile & Settings, and its offerings change at once. Before v0.8, system houses, companies and vendors were one group; everything that group could see stays visible to all three until the Superadmin changes it. *Enforced:* `my_audience()`, `audience_of_type()`, `save_my_business()`, `business_profiles.profile_completed_at`, the one-time mark "v0.8 split system houses" in `schema_marks`.

**R17.2 First login.** A business that has not filled in its profile is taken to the company profile page after it signs in. It can choose "Do this later" and is never locked out; the dashboard and each section remind it until it is done. *Enforced:* `my_access().profileComplete`, `homeFor()` and `/welcome` in the app.

**R17.3 Offerings and their full pages are managed by the Superadmin.** In Operations Center → Offerings the Superadmin adds, edits, switches off and deletes the offerings of Grow, Run, Visibility and Finance (the section is picked in the form and stays fixed once the offering exists), picks which groups see each one, and writes each offering's full page (how it helps, how it runs, what the business gets). Staff can look but not change. Deleting an offering keeps every enquiry already sent about it. *Enforced:* `admin_save_catalog_item()`, `admin_set_catalog_active()`, `admin_delete_catalog_item()` (Superadmin only); enquiries keep the offering's name, not a link to it.

**R17.4 Sections are shown only to the groups picked for them.** The Superadmin picks which groups can open each of Grow, Run, Visibility and Finance. Bank and insurer officers see Finance only; the team sees everything. *Enforced:* `pillar_access`, `my_pillars()`, `admin_save_pillar_access()`.

**R17.5 The database holds these rules, not only the screens.** A business can read only the offerings, sections and finance offers meant for its group, and can send an enquiry or a loan or insurance application only for those. *Enforced:* read rules "catalog is public" and "offers visible"; triggers `enquiries_access_check` and `loan_requests_access_check`.

**R17.6 Banks, NBFCs and insurers by category.** Each institution has a kind (public sector bank, private bank, co-operative bank, small finance bank, development bank, NBFC or insurance company), and each offer a category (loans such as term loan, working capital or machinery loan; insurance such as machinery and fire, marine or staff health cover). The Superadmin adds institutions and picks which groups see each offer; officers list their own offers by category. *Enforced:* `banks.kind`, `loan_offers.category`, `loan_offers.audiences`, `admin_save_bank()`, `admin_save_offer()`, `partner_save_offer()`.

## 18. Who sees each listed service, software and hardware (v0.8)

**R18.1 Every listing has a section and a "Who sees it" choice.** Whoever lists a service, software, hardware or product (a provider in the Pines or Vendor Console, a reseller, or the Jaipur Technology team) picks the section page it also appears on (Grow, Run, Visibility, Finance, or the marketplace only) and ticks which of the five groups can see it. Listings made before v0.8 stay visible to every group. *Enforced:* `listings.pillar`, `listings.audiences`, `save_listing()` (at least one group).

**R18.2 A hidden listing is hidden everywhere.** A business that is not ticked on a listing cannot see it in the marketplace, on a section page or through a direct link, and cannot order it, enquire about it or ask about it in chat. A section the business cannot open shows no listings. The seller and the Jaipur Technology team always see it; bank and insurer officers see what they saw before. *Enforced:* read rule "live listings are public", `market_listings()`, triggers `market_requests_access_check` and `chat_threads_listing_access_check`.

## 19. Price list (MRP) for offerings (v0.9)

**R19.1 The Superadmin sets each kind of business's price.** For every offering, the Superadmin adds one or more plans for each of the six kinds of business, each saying who provides it (Jaipur Technology or a named vendor), so the same offering can have a Jaipur Technology price and a vendor's price: plan name, price in rupees, billing (one time, monthly, quarterly, half-yearly or yearly), GST rate (0, 3, 5, 12, 18, 28 or 40%), whether the price already includes GST, an optional one-time setup fee, an optional minimum term, what the plan includes and a note. Staff can look but not change. Nothing is priced until the Superadmin enters it. *Enforced:* `offering_plans`, `admin_save_offering_plan()`, `admin_delete_offering_plan()` (Superadmin only; nobody writes the table directly).

**R19.2 A business reads only its own kind's prices.** A business sees the active plans for its own kind of business, and only for offerings and sections it can open. It cannot read another kind's price through any screen or through the API. A vendor named as the provider of an offering is no exception: it sees only its own kind's prices. Bank and insurer officers and visitors read no prices. The team reads every price and sees all kinds side by side on the Price List page. *Enforced:* read rule "own kind or team" on `offering_plans`.

**R19.3 GST is always spelled out.** Every price says whether GST is included. A price that includes GST shows the GST in it and the amount before GST; a price that does not shows the GST and the total with GST. The amounts are worked out by the database so every screen shows the same figures. An offering with no price yet says "Price not set yet" and invites an enquiry. *Enforced:* generated columns `base_rupees`, `gst_rupees`, `total_rupees`.

**R19.4 Every offering says who provides it.** Each offering shows "by Jaipur Technology" or "by" the vendor's name, set by the Superadmin; the All Offerings page lists every offering a business can see, one line each, with its provider. *Enforced:* `catalog_items.provider_name`, `offering_plans.provider_name`, `admin_set_offering_provider()`.

## 20. Page text and navigation (v0.9)

**R20.1 The Superadmin edits page text with the pen.** On the main page, the home page and the four section pages (never on dashboards), the Superadmin's pen opens the page's text. Changes show on the page as they are typed; Cancel throws them away; Save keeps them and stores the earlier version (the last 30 are kept); Earlier versions brings one back; Original wording clears every change. Text is stored and shown as plain text, so nothing typed can run as code. Only the Superadmin can save. *Enforced:* `page_content`, `page_content_history`, `admin_save_page_content()`.

**R20.2 Sections open directly.** A business picks a section on the home page once; after that the home page opens its last section, and tabs on every section page switch between the sections it can open. The Back button opens the page the person came from, or their own start page when there is none.

## 21. Advanced offerings, invite only (v0.9)

**R21.1 Advanced offerings are for invited profiles only.** The Superadmin keeps invite-only offerings (Server Infrastructure, AI Infrastructure, In-built Application, Hardware Prototyping, Industrial Technical Stack, and any added later) in Operations Center → Offerings → Advanced, and can sell several as one bundle with its own name, price and provider. The Superadmin invites single profiles by their account email, each with an optional price and note just for them, and can take an invite back. Nothing is emailed. *Enforced:* `advanced_offerings`, `advanced_bundle_items`, `advanced_invites`, `admin_save_advanced()`, `admin_invite_advanced()`, `admin_revoke_advanced()` (Superadmin only).

**R21.2 Nobody else can tell they exist.** An invited profile gets an Advanced section showing only what it was invited to; it appears with the first invite and goes with the last. Any other business, of the same kind or not, and any visitor, sees no section, no tab, no menu item, nothing in lists, counts or prices, and a plain "Page not found" on a direct link; asking about one gets "Not found". *Enforced:* read rules "invited or team" and "own invite or team", `my_advanced_ids()`, `advanced_request()`, `my_access().advanced`.

**R21.3 Bundles follow their parts.** A switched-off offering drops out of every bundle; a bundle with nothing switched on left is hidden; a deleted offering leaves its bundles, and requests about it are kept with its name.


## 22. Member profiles, registration and menus (v0.10)

**R22.1 Registration says what kind of member you are.** The sign-up page asks: Company, System Integrator (SI), Vendor, Dealer or Distributor, Engineer, or Client (buyer), plus a description and an address. "Primary Service Interest" is gone. These map to business types company, system_house, vendor, dealer, engineer and manufacturer, and the type decides which offerings and prices the member sees (R17, R18). Every new account is still a client account until the Superadmin approves it as a seller; picking Vendor or SI does not make anyone a seller. *Enforced:* `handle_new_user()` fills the business profile from the sign-up; a bad type never stops a sign-up.

**R22.2 Every member has a profile page.** /business/:slug shows who they are, what they offer (their live listings, only those ticked for the viewer's kind; the team sees all), the work they have done (projects they add themselves) and the deals, quality checks and problems solved through Jaipur Technology. Any signed-in member can open a listed profile; a member can hide theirs from the directory. The full address is seen only by the member and the team; others see the city. *Enforced:* `business_view()`, `business_offerings_json()`, `business_work` read rule "own work or team", `save_my_work()`, `delete_my_work()`.

**R22.3 Menus follow the kind of user.** Clients and sellers see grouped menus (Work, Buy and sell or Selling, Your profile, Talk). Engineers are not offered "Request an Engineer"; the "start selling" link goes to services for Engineers, SIs and Companies and to products for Vendors and Dealers. Bank partners and the team keep their own short menus. Every menu link opens a page that user may see.

**R22.4 Offerings are cards.** All Offerings shows each offering as a card with who provides it and, for members, the lowest price set for their own kind. The team picks a kind and sees that kind's cards, without prices.

## 23. Tech infrastructure provider: twelve kinds of member (v0.11)

**R23.1 Jaipur Technology is a provider, not a marketplace.** Public pages and menus describe Jaipur Technology as the technology infrastructure provider that plans, delivers and supports, with its own engineers and verified partners. The old Marketplace is called Partner Solutions; "by Jaipur Technology" or "by <vendor>" labels stay (R19).

**R23.2 Twelve kinds of member.** Engineers and agencies: 1 Solo Engineer (`engineer`), 2 Engineering Services Agency (`company`). Vendors and partners: 3 Repair Service Partner (`repair`), 4 Insurance Agent (`insurance_agent`), 5 Finance Provider (`finance_agent`), 6 Industrial Hardware or Solution Provider (`vendor`). 7 System Integrator or System House (`system_house`). 8 Company or Client (`manufacturer`). Organization partners: 9 Finance Organization (`org_finance`), 10 Insurance Company (`org_insurance`), 11 Big Industrial Solution Provider (`org_solution`), 12 OEM Provider (`oem`). Older kinds stay valid: freelancer (with 1), dealer (with 6), trader, service company, startup and other (with 8). Until offerings are set per kind, offerings follow six audiences: 3, 4 and 5 see Vendor offerings; 9 to 12 see Company offerings. Every member's profile holds what they serve, their experience, their projects (R22.2) and a description.

**R23.3 How each kind joins is a Superadmin setting.** Direct: the account opens at once (default for 1 and 2). Approval: the account opens, the member can sign in and finish the profile, but is not shown to others and sees no sections, offerings or prices until the team approves (default for 3 to 6 and 9 to 12). Request: the person sends a request with no password; the sales team checks their work, approves the request, and the account they then create with that email opens approved (default for 7 and 8). A member who changes to a kind that needs approval waits again; the team's decline is never undone by the member. *Enforced:* `member_type_settings`, `handle_new_user()`, `save_my_business()`, `my_audience()` (none while waiting), `business_view()`, `business_directory()`.

**R23.4 The team decides.** Staff and the Superadmin approve or decline members and requests in Operations Center → Members & Joining; only the Superadmin changes how a kind joins. *Enforced:* `admin_member_queue()`, `admin_set_member_status()`, `admin_set_contact_request()`, `admin_set_member_onboarding()`.

**R23.5 Public tabs.** The main page has tabs What we provide, Who we work with, Learner, Industrial Startups and Contact Us / Enquiry. Contact, learner and startup forms reach only the team; at most five a day from one email. The Superadmin edits the wording of all three pages with the pen. *Enforced:* `submit_contact_request()`, `contact_requests` read rule "team only".

## 24. Roles, past work and short menus (v0.12)

**R24.1 Register asks for a role, not a list of kinds.** People type their role; the search shows matching roles as they type ("eng" or "ing" shows every kind of engineer; small typos are forgiven), or they keep their own words and pick the closest kind. The role decides the kind of member and the questions. *Enforced:* `business_profiles.role_title`, `handle_new_user()`.

**R24.2 Past work is asked where it matters.** Engineers, agencies, repair partners and hardware or solution providers list their past work: the job, the company and the machines (at least one). Insurance and finance agents are not asked. Companies and clients say what they do; a company whose email domain is on the known-company list is not asked to prove anything. The team searches past work by machine, company or job to find the member who has done it before. *Enforced:* `business_work.machines`, `admin_search_experience()`, `known_company_domains`, `known_company()`.

**R24.3 Who registers by themselves.** Engineers, agencies, companies and clients register directly; repair, supply and agent partners register and wait for approval; system integrators, banks, NBFCs, insurers, big solution providers and OEMs are approached and onboarded by the Jaipur Technology team (they can leave their details). These remain Superadmin settings (R23.3).

**R24.4 The team onboards.** Staff and the Superadmin create an account for a member from Members & Joining; it opens approved, marked as onboarded by that team member, and the team hands over the email and temporary password. *Enforced:* `api/admin/onboard-member` (server only, service role key).

**R24.5 Short menus.** Only the Superadmin keeps the full menu. Clients and partners see Dashboard, Requests, My Profile Page, Messages, Support and Settings (sellers add Quote Requests); the team sees Operations Center, Members & Joining, Messages, Meetings and Settings; bank partners see Partner Portal, Messages, Support and Settings. The dashboard carries "Explore" (Grow, Run, Visibility, Finance, Price List) and the other shortcuts. All Offerings is no longer linked for members.

**R24.6 The main page shows, it does not tell.** It does not call Jaipur Technology a technology infrastructure provider. It shows what members get, how members grow (live numbers, including growth only from members who share it and only when at least three do) and who it works with. Learner and Industrial Startups are hidden from the tabs; their pages still exist.

## 25. Everyone registers, in pages (v0.13)

**R25.1 Every kind of member registers themselves.** No kind is sent to "leave your details" any more; engineers, agencies, repair partners, providers, agents, companies, system integrators, banks, NBFCs, insurers, OEMs and large solution providers all open an account on Register. The Superadmin's setting per kind (R23.3) still decides whether the account is shown at once or after the team checks it; "Request only" now reads "Register, sales team verifies" and works like approval. *Enforced:* `src/pages/Signup.jsx`, `handle_new_user()`.

**R25.2 Register is three or four pages, each built from the one before.** 1 About you (name, email, phone); 2 Your work (occupation or role and company, typed in their own words; suggestions appear as they type, and no tiles or lists of kinds are shown); 3 About the business, with questions for that kind (skills, services, what they repair, products, what they arrange, what the company does, team size for agencies, integrators and OEMs); 4 Past work (job, company, machines) where it fits: required for engineers, agencies, repair partners, providers and integrators, optional for companies and OEMs, left out for agents, banks, NBFCs, insurers and companies whose email shows a known brand. The password is asked on the last page. Each page is checked before the next opens, and Back keeps what was typed.

**R25.3 The kind of member comes from the words typed.** The occupation is kept as typed. The kind behind it is the best match for all the words, else for any one word, else a company or client (`inferRole`). The team can change the kind later.

## 26. Buy, rent or enquire, and a dashboard of what members have (v0.14)

**R26.1 The dashboard shows what the member has, then the four sections.** A new member sees Grow, Run, Visibility and Finance in one row and the chosen section's offering cards under it. Once they have bought or rented something, "What you have" comes first and the sections follow as "Get more". Everything else on the old dashboards (free tools, deals, quote requests, consoles, orders, payouts, clients, provider profile, stats, projects, support) is hidden for now, not removed (`SHOW_MORE` and `SHOW_SUPPLY` in `Dashboard.jsx`). *Enforced:* `src/pages/Dashboard.jsx`.

**R26.2 Section pages are the offerings.** Grow, Run, Visibility and Finance each open with a small heading, then the section's offerings, then the verified partners' products and services. The playbook walkthrough, the division enquiry form and the "Open Partner Solutions" link are gone from these pages. Finance also lists the offers of banks, NBFCs and insurers.

**R26.3 Details open in a popup.** "View details" opens the offering on the same page. Its button follows the Superadmin's setting: Enquiry closes the details and opens an enquiry already about that offering; Buy or Rent opens the purchase window straight away. Old links to an offering's page open the same popup.

**R26.4 The Superadmin decides Buy, Rent or Enquiry.** Each offering is Enquiry (the default), Buy, Rent, or Buy or Rent. *Enforced:* `catalog_items.buy_mode`, `admin_set_offering_mode()` (Superadmin only).

**R26.5 Buying and renting are free for now.** Nothing is charged and no payment is taken. The request reaches the Superadmin like an enquiry (BUY- or RNT- reference, with plan and quantity), and the offering is added to the member's dashboard at once, with its own page. Only the member and the team see what a member has. *Enforced:* `submit_offering_order()`, `member_offerings`, `my_offerings()`, `my_offering()`.

**R26.6 Plant Monitoring is the worked example.** It sits under Run, set to Buy. Its page shows what is running, alerts and what is required, as sample data marked "Sample data" until Jaipur Technology connects the member's machines. Health and reports come later.

### v0.14.1 changes

**R26.7 Short member menu.** Members see Dashboard, Grow, Run, Visibility, Finance, My Requests, Messages, Support and Profile & Settings (and Advanced when invited). Quote Requests and My Profile Page are hidden, not removed (`SHOW_MORE_MENU` in `src/lib/menu.js`); their pages still open by address. Log Out is in the same menu. This replaces R26.1's "Get more": once a member has something, the dashboard shows only what they have, and the sections are in the menu. A member with nothing still sees the four sections and their offerings.

**R26.8 Cards and buttons.** Offering cards carry no labels or tags. Each card has View details on the left and one full button on the right: Buy or Rent when the Superadmin set it so, otherwise Send an Enquiry, which opens the enquiry form at once. Buy adds the offering to the member's account straight away, free for now, with Undo and Open It. Undo ends it and withdraws its request (`end_my_offering()`). View details shows what it is, why it helps, how it works and what they get, written only from the offering's own data, with both Buy and Send an Enquiry when it can be bought. The popup's buttons sit in a fixed bar below the scrolling text, so nothing is cut off. Finance offerings (loans, insurance) stay Enquiry.

**R26.9 Members are not shown who supplies an offering.** No "by Jaipur Technology", "by" a vendor, "Verified partners" or "delivered by" wording where members look: cards, details, enquiry and buy windows, search, price list, their own item pages, projects and partner listings. The supplier stays stored and the team sees it. Members' requests no longer receive it: `getCatalog`, `allPlans`, `my_offerings()` and `market_listings()` leave it out for members. *Not yet closed:* a member who queries `catalog_items.provider_name` or `offering_plans.provider_name` directly can still read it, because the team's screens read the same tables; closing it needs the team's reads moved to their own functions.

**R26.10 Demo video and quick sections.** The Superadmin can add a demo video link per offering (YouTube, Vimeo or an MP4 file, https only); it plays at the top of View details and nothing shows when it is empty. All four sections' offerings load together and are kept for the visit, so moving between Grow, Run, Visibility and Finance shows them at once.

## 27. Confirm before buying, and an order summary (v0.14.2)

**R27.1 Buy and Rent ask first.** Buy or Rent, on a card or in View details, opens a confirm window and orders nothing. It shows the offering, what's included, the plan (when there is more than one for the member's kind of business), quantity, the rental period for Rent (never shorter than the plan's minimum), and the price breakdown. Only Confirm Purchase or Confirm Rent makes the order. Cancel leaves nothing behind. This replaces the one-tap Buy with Undo of R26.8. *Enforced:* `offering_quote()`, `submit_offering_order()`.

**R27.2 Prices come from the stored plans.** The breakdown uses the member's own plan for their kind of business: price × quantity (× rental periods), one-time setup, GST at the plan's rate, and the total. Where no price is set, it says "Not set yet" and invents none. Buying is free for now, so every order shows "Free for now" and "You pay today ₹0". *Enforced:* `order_breakdown()`.

**R27.3 One order per item.** A member can hold one active copy of an offering. A second tap, or ordering an item already on the account, makes no second order; the window says it is already on the account. *Enforced:* unique index `member_offerings_one_active`, check in `submit_offering_order()`.

**R27.4 Order summary.** Every confirmed order keeps a summary: order number, date, buyer, item, plan, quantity, rental period, what's included and the breakdown. The member opens it from the item, the success window or My Requests, and can print it or save it as PDF. The team sees the same summary on the request. It is an order summary, not a tax invoice, and it names no supplier. *Enforced:* `member_offerings.order_summary`, `/my/:id/order`.

## 28. One way in, one Services menu (v0.14.3)

**R28.1 Members always open My Dashboard.** Open the Portal on the public pages, and signing in, take a business member to My Dashboard. A member whose company profile is not filled in sees the card that asks for it there. The "Default Landing Pillar" choice in Profile & Settings is hidden, since it no longer changes anything. The Superadmin and the team open the Operations Center, and bank officers their Partner Portal. *Enforced:* `homeFor()` in `src/lib/auth.jsx`.

**R28.2 Services in the menu.** The member menu has one Services entry holding Grow Service, Run Service, Visibility Service and Finance Service (only the ones the member can open). It opens and closes with a tap, starts open on a section page, and marks the page you are on. The Superadmin's and the team's menus never had these entries and are unchanged. *Enforced:* `menuFor()` in `src/lib/menu.js`, `MenuGroup` in `PortalHeader.jsx`.

## 29. Tallyforge reports inside Run (v0.15)

**R29.1 Tallyforge is a Run offering.** It is named Tallyforge, sold with Buy like other Run items, and its details show a sample report marked as sample. Plant Monitoring is unchanged for the accounts that own it. *Enforced:* Part 18 catalog row, `catalog_items.service_reports`.

**R29.2 The member connects their own account.** After buying, the member presses Connect to Forge, signs in to Tallyforge or makes a company account there, and approves. The team never links accounts for members. Machines, limits and alerts are set up on Tallyforge only; the portal links there. *Enforced:* `api/services/forge.js`, `ForgeService.jsx`.

**R29.3 Secrets stay on the server.** The shared secret lives only in server settings. Tokens are sealed before they are stored, the table is closed to members and the team alike, and no page ever receives a token. *Enforced:* `api/_lib/forge.js`, `service_connections` grants.

**R29.4 A member sees only their own company.** Every read goes through the signed-in member's own active purchase; another member's purchase id is refused, and Tallyforge's own token only reads the company that approved. An approval works once, within 30 minutes, for the member who started it. *Enforced:* `service_connection_step()`.

**R29.5 Clear states.** The page says when connecting opens soon, when it waits for approval, when the approval was cancelled, when the connection or purchase ended, when there are no machines and when Tallyforge can't be reached. Ending the purchase ends the connection and deletes its tokens. My Dashboard shows a one-line summary. *Enforced:* `ForgeService.jsx`, trigger `end_service_connection_with_purchase`.

**R29.6 The team sees who is connected, read only.** Operations → Tallyforge lists each purchase and where its connection stands, never a token. *Enforced:* `admin_service_connections()`.

## 30. A cart (v0.16)

**R30.1 What goes in the cart.** Only offerings the member can buy or rent, offered to their kind of business, and not already on their account. Enquiry-only items have no cart button. A member waiting for approval and the team have no cart. At most 30 items. *Enforced:* `cart_set()`, `useCart()`.

**R30.2 Changing a line.** In the cart the member picks the plan, quantity, rental period (never under the plan's minimum) and, where both are offered, Buy or Rent. The price of each line and the totals follow. *Enforced:* `cart_set()`, `cart_line_json()`.

**R30.3 Confirming.** Review Order shows every item, the totals and ₹0 today; Confirm Purchase orders them all in one go. Each item becomes its own order (BUY- or RNT-) with its own summary, through the same checks as a single Buy. If any item fails, nothing is ordered. If the cart changed after the member looked, they are asked to check it again. Items that can no longer be ordered stay in the cart with a note. *Enforced:* `cart_checkout()`.

**R30.4 One cart order number.** The cart gets one CRT- number. Every order and the team's request name it, and the member can open, print or save a combined summary. *Enforced:* `my_cart_order()`, `CartOrderSummary`.

## 31. Starter apps (v0.17)

**R31.1 Who sets them.** Only the Superadmin marks an offering as a starter app, in Operations → Offerings. *Enforced:* `admin_set_offering_starter()`.

**R31.2 Who gets them.** A business member gets every active starter app offered to their kind of business, free, the moment their account is approved: at registration for kinds that join directly, or when the team approves them. They are added once; members who joined before, or who already have the item, are not changed. The item says Added and Starter app instead of Bought, and its summary says Jaipur Technology added it. *Enforced:* trigger `business_profiles_starter_apps`, `grant_starter_apps()`.

## 32. Pictures and a working video (v0.17)

**R32.1 Uploads.** Only the Superadmin uploads, replaces or removes an offering's files: up to 8 pictures (JPG, PNG, WebP, 5 MB each) and one video (MP4, WebM, 50 MB). Files are public to view, since they show on the offering. Files taken off an offering are deleted when it is saved; files uploaded in a form that is closed without saving are deleted too. *Enforced:* bucket `offering-media` and its policies, `clean_details()`, `src/lib/media.js`.

**R32.2 Showing them.** View details plays the uploaded video (before any video link) and shows the pictures in a row, each opening large. *Enforced:* `Details` in `OfferingDialogs.jsx`.

## 33. Prices by users and data (v0.17)

**R33.1 Rates.** A plan may have a price per extra user and per extra GB of data, each per billing period, with GST as the plan has it, and an allowance of users and GB included. Empty rates mean the plan is priced as before. No rates are entered by default. *Enforced:* `admin_set_plan_usage()`, `order_breakdown()`.

**R33.2 Ordering.** Members choose the number of users and the data in the Buy window and in the cart; the price, order summary, cart order and the team's request all carry them. Buying stays free: ₹0 today. *Enforced:* `offering_quote()`, `submit_offering_order()`, `cart_set()`, `cart_checkout()`.

## 34. The whole inventory (v0.18)

**R34.1 Where it opens.** Inventory and Billing, once a member has them, open `/inventory` from My Dashboard, and their cards say what is running low or what customers still owe. The old Inventory tab under Business Tools leads to the same page. Every business can still use it free (R16.1). *Enforced:* `TOOL_PAGES`, `tools_me()`.

**R34.2 Private.** Items, movements, customers, suppliers, bills, purchases, payments and bill details can be read only by the business's own login, not by other members or the Jaipur Technology team. *Enforced:* "owner only" read rules on `inv_*`; every change goes through a function that checks the owner.

**R34.3 Stock follows the papers.** A saved bill takes its items out of stock and a received purchase brings them in, in the same step; if one line can't go through, nothing is saved. A bill is refused when there is not enough stock. An order that has not arrived changes nothing until Goods Arrived. Stock can still be added, taken out or counted by hand, with a reason. Every change is in the item's history. *Enforced:* `inv_save_doc()`, `inv_move()`.

**R34.4 Bills are not edited.** A saved bill or received purchase can't be changed. Cancelling it puts the stock back, keeps the document marked cancelled and never reuses its number. A purchase can't be cancelled once its stock is used. Only an order that has not arrived can be changed. *Enforced:* `inv_cancel_doc()`, `inv_save_doc()`.

**R34.5 Bill numbers.** Numbers run without gaps for each financial year (April to March), such as INV/26-27/0001, with a start the business chooses. A double tap saves one bill. *Enforced:* `inv_next_ref()`, `inv_docs_request_key_idx`.

**R34.6 GST.** Each line carries its own rate. Within a state the tax splits into CGST and SGST; between states it is IGST. A business with no GSTIN charges no GST, and the GST it pays on purchases counts as cost. Totals are rounded to the rupee, with the rounding shown. The database works out every total. *Enforced:* `inv_line_tax()`, `inv_save_doc()`.

**R34.7 Cost and profit.** An item's cost is the average of what was in stock and what arrived. Profit is the sale before GST less that cost at the time of sale; sales of items with no cost are left out and counted. *Enforced:* `inv_save_doc()`, `inv_report()`.

**R34.8 Payments.** The member records money received and paid, in full or part; it never goes above what is due, and no money moves through the portal. *Enforced:* `inv_add_payment()`.

**R34.9 Items from a sheet.** Items can be added from a CSV file or pasted cells, up to 5,000 in all. A row whose code is already in the list updates that item and leaves its stock alone; a row with a mistake is reported and skipped. *Enforced:* `inv_import_items()`.

## 35. Data from other platforms (v0.19)

**R35.1 One way in.** Another platform sends items, stock changes, sales and purchases over HTTPS to `/api/v1/items`, `/stock`, `/sales` and `/purchases`. They go through the same functions as the Inventory page, so every rule in section 34 holds. Nothing can be read out except the business's name, its totals for what was sent and the stock count after a stock change. *Enforced:* `api/inventory.js`, `inv_api()`.

**R35.2 A key for each platform.** The business makes a key in Inventory, Connect, gives the platform a name, and can replace or stop the key there; a replaced or stopped key fails at once. A key is shown once and only its hash is stored. It reaches only the business that made it. A deactivated business's keys stop working. *Enforced:* `inv_api_add()`, `inv_api_new_key()`, `inv_api_stop()`, `tools_me()`.

**R35.3 Saved once.** Every sale, purchase and stock change carries the sender's own reference. The same message sent again is not saved again, also after a new key; the same reference with other details is refused. Two platforms can use the same numbers. *Enforced:* `inv_api_refs`.

**R35.4 Whole or not at all.** A sale, purchase or stock message with one wrong line saves nothing. In a list of items each item stands alone. A misspelt field is refused by name. An outside platform can't change or cancel a saved bill. *Enforced:* `inv_api_check()`, `inv_api()`.

**R35.5 The business sees it.** Inventory, Connect lists what arrived and why anything was refused. It keeps the reference and the result, not the message. *Enforced:* `inv_api_log`.

**R35.6 Limits.** 120 messages a minute for each key, 500 items or 200 lines a message, 20 platforms. Keys are for servers: web pages on other sites are not let in. *Enforced:* `inv_api()`, no CORS headers.
