# Jaipur Technology Platform Rules

These are the rules of the platform. Each rule says where the code enforces it, so a rule is never only a promise on paper. Database rules live in `supabase/migrations/` (all combined in `jaipur-portal-supabase-schema.sql`); the app only shows what those rules allow.

The one idea behind every rule: **everything goes through Jaipur Technology.** Customers and partners never deal with each other directly. Jaipur Technology receives every request, hands work to partners, takes payment, runs support and can see and track everything.

---

## 1. The three profile types

| Type | Who | Role in the database | Dashboard |
|---|---|---|---|
| **Type 1: Partners** | Freelancers and organizations who build custom software, supply hardware or deliver services; banks and NBFCs who give finance | `provider` (freelancer or organization), `partner` (bank or NBFC officer) | `/dashboard` (providers), `/partner` (banks) |
| **Type 2: Customers** | Businesses who buy and enquire in Grow, use services in Run, grow their brand in Visibility and apply for money in Finance | `customer` | `/dashboard` |
| **Type 3: Jaipur Technology** | The Superadmin and the Jaipur Technology team | `superadmin`, `staff` | `/admin` (Operations Center) |

**R1.1 One profile, one type.** Every login has exactly one role. A provider who also wants to buy uses a separate customer login. *Enforced:* `profiles.role` check constraint; every function starts with `require_role(...)`.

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
