# Testing the portal with 1 lakh users

This explains how to check that the portal holds up with 1 lakh (100,000) users, what was already tested, and what the Supabase, Vercel, Daily and Resend plans mean at that size.

## What "1 lakh users" means

1 lakh **registered** users is not 1 lakh people clicking at the same second. A rough guide for a business portal:

| | Share | Users | Requests to the database |
|---|---|---|---|
| Registered | 100% | 1,00,000 | none when idle |
| Use it on a given day | 5 to 10% | 5,000 to 10,000 | |
| Online at the busiest moment | 1 to 2% | 1,000 to 2,000 | about 150 to 400 a second |

So the test that matters is: **1 lakh users' worth of data in the database, and 500 to 2,000 people using it at once.** That is what the steps below do.

## What was already tested (no accounts needed)

On a 4-core test machine with PostgreSQL and Supabase's roles stubbed in, `scripts/loadtest/seed_1lakh.sql` created:

1,00,000 customers, 500 providers, 50 bank officers, 20 team members, 2 lakh enquiries, 50,000 loans, 1 lakh marketplace orders, 20,000 projects with 80,000 milestones, 10,000 deliveries, 30,000 services, 50,000 tickets, 1 lakh chats with 5 lakh messages, and 20,000 meetings. The database was **555 MB** and took 34 seconds to fill.

Every dashboard call was then timed as a customer, a provider, a bank officer and a team member. The first run found team screens that loaded every row in the database. These were fixed:

| Call | Before | After |
|---|---|---|
| Team: marketplace orders | 5.8 s, 98 MB | 0.08 s, 0.3 MB |
| Team: projects | 2.4 s, 25 MB | 0.04 s |
| Team: services | 1.9 s, 22 MB | 0.03 s |
| Team: support tickets | 1.4 s, 22 MB | 0.05 s |
| Team: deliveries | 0.8 s, 7 MB | 0.03 s |
| Team: tracking (every provider and bank) | 2.9 s | 0.23 s |
| Team: tracking, busiest 200 customers (loads only when you open Customers) | in the above | 0.4 s |
| Any direct table read by the team, e.g. the Users tab (read rules checked once per query, not once per row) | 0.83 s | 0.01 s |
| Customer: my chats | 37 ms | 2 ms |
| Bank officer: loans | 2.5 MB | 1.4 MB (waiting loans plus 300 latest decisions) |

Missing indexes on the links between tables were added too. Without them, removing load-test data took over 10 minutes; now `scripts/loadtest/remove_loadtest_data.sql` removes all 1 lakh users in about 2.5 minutes.

With all of that, every call the Superadmin dashboard makes answers in under 0.25 s at 1 lakh users (Supabase stops any call after 8 s).

Customer screens (dashboard, My Requests, meetings, enquiry detail) answer in 0 to 3 ms each with 1 lakh users.

**v0.6 (B2B) at 1 lakh users**, with 20,000 problems, 6,700 deals, 25,000 business profiles and 35,000 free-tool rows added by the seed: team Problems, Sourcing, Deals and Engineers tabs 0.03 to 0.07 s; Businesses tab 0.2 to 0.3 s; Needs attention 0.1 to 0.3 s; business screens (my problems, deals, quotes, free tools, profile) 0 to 11 ms; group directory 0.05 s; the landing page's public totals 0.04 s.

Team lists now show the 300 that need attention first. Anything older is found with the Find box, which searches references, companies and titles (`admin_find_work`, 0.1 to 0.2 s).

**Many users at once:** 20 connections acting as random customers (dashboard, My Requests, chats, meetings, plus chat messages sent), with one team member working alongside, for 20 seconds each run:

| Connections | Calls a second | Typical answer | 95% under | Errors |
|---|---|---|---|---|
| 20 | 175 | 8 ms | 28 ms | 0 |
| 60 | 205 | 40 ms | 116 ms | 0 |

These numbers come from inside the database, with no network in between. On Supabase, add the time to reach it: about 20 to 60 ms from India to the Mumbai region, plus Supabase's own API layer. The test below measures that.

The app also asks the server less often now. Chats check every 30 seconds once live updates connect (5 seconds before that), and hidden browser tabs don't check at all.

## Testing it on Supabase yourself

**Never run this on the live site.** It adds 1 lakh fake logins and lakhs of rows.

1. **Make a separate staging project** in Supabase, in the Mumbai region. The test data is about 550 MB, so a Free project (500 MB) is too small: use Pro for the test, or set `n_customers` to 50000 at the top of `scripts/loadtest/seed_1lakh.sql`.
2. **Load the schema:** SQL Editor → paste `jaipur-portal-supabase-schema.sql` → Run. Then paste `jaipur-portal-full-demo-seed.sql` → Run (the load test needs its banks).
3. **Load 1 lakh users.** psql is best, because the SQL Editor can time out on long scripts. Copy the connection string from Project Settings → Database (Session pooler), then:
   ```
   psql "postgresql://postgres.xxxx:PASSWORD@aws-0-ap-south-1.pooler.supabase.com:5432/postgres" -v ON_ERROR_STOP=1 -f scripts/loadtest/seed_1lakh.sql
   ```
   The SQL Editor also works: paste the file and Run. If it says it can't reach the server, the script may still be running, so wait a few minutes before running anything else. If it times out, set `n_customers` to 20000 and run it again.
   Every load-test login is `lt-customer-000001@loadtest.example` (and so on) with password `Demo@1234`. Nothing is emailed to them.
4. **Allow more sign-ins for the test.** k6 signs in 100 test customers first. Supabase allows 150 sign-ins per 5 minutes per IP address by default, so the script waits 2.1 seconds between sign-ins, about 4 minutes in all. To go faster, raise the limit in Authentication → Rate Limits on the **staging** project only.
5. **Install k6** (free, from Grafana: [k6 installation guide](https://grafana.com/docs/k6/latest/set-up/install-k6/)), then run:
   ```
   k6 run -e SUPABASE_URL=https://YOUR-STAGING.supabase.co -e ANON_KEY=YOUR_STAGING_ANON_KEY \
          -e PEAK=500 -e WRITE=1 scripts/loadtest/k6-portal.js
   ```
   It climbs to 100 virtual users, then 500, and holds for 5 minutes (about 15 minutes in all). Each virtual user behaves like a customer: opens the dashboard, My Requests and Messages, and sometimes sends a chat message, with pauses between steps like a real person. Try `-e PEAK=1000` and `-e PEAK=2000` next.
   - One laptop can usually drive 1,000 to 2,000 virtual users. For more, use Grafana Cloud k6 (paid) or run k6 on two or three machines at once.
   - Supabase sign-in tokens last 1 hour, so keep each run under an hour.
6. **Read the results.** At the end k6 prints `rpc_ms` (how long calls took) and `failed_calls`. The test passes when 95% of calls answer within 0.8 s and fewer than 1% fail. While it runs, watch Supabase → Reports → Database (CPU and memory) and Query Performance.
7. **If it struggles,** the usual fix is a bigger database: Project Settings → Compute. Small gives 400 pooled connections, Medium 600 and Large 800. Run the test again after each change.
8. **Delete the staging project** when you're done.

### If the load-test data ended up on your live project

1. **See whether it's still running.** SQL Editor → Run:
   ```sql
   select pid, now() - query_start as running_for, left(query, 60) as query
   from pg_stat_activity where state = 'active' and pid <> pg_backend_pid() order by query_start;
   ```
   Anything running for minutes that starts with `do $$` or `delete` is the seed. Stop it with `select pg_cancel_backend(PID);`, using the number from the `pid` column.
2. **Count it:** `select count(*) from profiles where email like 'lt-%@loadtest.example';`
3. **Remove it:** paste `scripts/loadtest/remove_loadtest_data.sql` and Run. Each run works for about 20 seconds; Run again until it shows 0. It removes only `@loadtest.example` accounts and what they own.
4. **Give the space back:** Run `vacuum full analyze;` on its own. It takes a minute or two and briefly locks tables, so do it when nobody is using the site.

Don't point k6 at your Vercel site in a loop. Vercel's fair use rules forbid load testing without their permission, and the site is static files on their CDN anyway; the load lands on Supabase. Supabase asks Team and Enterprise customers to tell support 2 weeks before heavy load testing; Free and Pro projects don't need to.

## What the plans mean at 1 lakh users

Prices are in USD, from the providers' pages on 22 Dec 2026, and may change.

**Supabase** ([pricing](https://supabase.com/pricing))

| | Free | Pro ($25 a month) |
|---|---|---|
| Monthly active users (people who sign in that month) | 50,000 | 1,00,000 included, then $0.00325 each |
| Database size | 500 MB | 8 GB, then $0.125 per GB |
| Data sent out | 5 GB | 250 GB, then $0.09 per GB |
| Live chat connections at once | 200 | 500, then $10 per 1,000 |
| Paused when unused | after 1 week | never |

With 1 lakh users you need **Pro**. The included Micro database will probably be too small at peak; expect Small ($15 a month) or Medium ($60 a month) compute. The k6 test tells you which. Only people with a chat open use a live connection; the rest of the app doesn't.

**Vercel** ([Hobby plan](https://vercel.com/docs/plans/hobby), [terms](https://vercel.com/legal/terms))

- The Hobby plan is for personal or non-commercial use only. A business portal needs **Pro** ($20 a month per developer seat).
- The site itself is static files, so Vercel's limits mainly affect the three server functions: Add User, the email sender and the meeting join. Hobby includes 1 million function calls a month, and Pro charges $0.60 per extra million.
- With Pro, the email and health jobs in `vercel.json` can run every few minutes instead of once a day.

**Daily, for the Meeting Room** ([pricing](https://www.daily.co/pricing/video-sdk/))

- 10,000 free participant minutes a month, then $0.004 per participant minute.
- For example, 300 meetings a month × 3 people × 30 minutes = 27,000 minutes. That is 17,000 over the free amount, about $68 a month.

**Resend, for emails** ([pricing](https://resend.com/pricing))

- Free: 3,000 emails a month and at most 100 a day. That is too few for 1 lakh users.
- Pro ($20 a month) includes 50,000 a month.
- Each person can turn off chat or update emails in Profile, and the team sees every email in Operations → Email.
