-- Removes the load-test data that seed_1lakh.sql created, and nothing else.
-- It only removes accounts whose email ends in @loadtest.example (lt-customer-…,
-- lt-provider-…, lt-bank-…, lt-staff-…) and the rows they own, plus the "LT …"
-- meetings and chats the seed made. Real accounts and their data stay.
--
-- Paste it into the Supabase SQL Editor and press Run. Each run works for about
-- 20 seconds, so it stays under the editor's time limit, then shows how many
-- load-test accounts are left. Press Run again until it shows 0.
-- With psql it is the same: run it until it shows 0.

set jt.mute_email = 'on';

do $$
declare
  t0 timestamptz := clock_timestamp();
  ids uuid[];
begin
  -- The seed's meetings and chats first, while their load-test owners still exist.
  loop
    delete from public.meetings m where m.id in (
      select x.id from public.meetings x join public.profiles p on p.id = x.host_id
      where x.title like 'LT %' and p.email like 'lt-%@loadtest.example' limit 2000);
    exit when not found or clock_timestamp() - t0 > interval '20 seconds';
  end loop;
  loop
    delete from public.chat_threads c where c.id in (
      select x.id from public.chat_threads x join public.profiles p on p.id = x.starter_id
      where x.title like 'LT %' and p.email like 'lt-%@loadtest.example' limit 2000);
    exit when not found or clock_timestamp() - t0 > interval '20 seconds';
  end loop;
  loop
    delete from public.sourcing_requests r where r.id in (select x.id from public.sourcing_requests x where x.ref like 'LT-RFQ%' limit 2000);
    exit when not found or clock_timestamp() - t0 > interval '20 seconds';
  end loop;
  -- Then the accounts, in batches. Deleting an account removes what it owns.
  while clock_timestamp() - t0 < interval '20 seconds' loop
    select array_agg(id) into ids from (
      select id from public.profiles where email like 'lt-%@loadtest.example' limit 1000) s;
    exit when ids is null;
    delete from auth.users where id = any(ids);
    delete from public.profiles where id = any(ids);
  end loop;
end $$;

select count(*) as load_test_accounts_left
from public.profiles where email like 'lt-%@loadtest.example';
