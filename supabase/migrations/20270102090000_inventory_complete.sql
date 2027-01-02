-- Part 21 (v0.18, Rules R34): the whole inventory. Until now it held items, stock in and out, and low-stock levels.
-- This adds suppliers and customers, purchases that bring stock in, bills that take stock out, payments and dues,
-- GST, reports, and adding items from a sheet. Every row is private to the business, as before (R16.2).
-- Adds only: items and stock movements that are already there keep their counts, prices and history.

-- ───────────────────────────── Tables ─────────────────────────────
alter table public.inv_items add column if not exists hsn text not null default '';
alter table public.inv_items drop constraint if exists inv_items_hsn_check;
alter table public.inv_items add constraint inv_items_hsn_check check (hsn ~ '^[0-9]{0,8}$');
alter table public.inv_items add column if not exists gst_pct numeric(5, 2) not null default 0;
alter table public.inv_items drop constraint if exists inv_items_gst_pct_check;
alter table public.inv_items add constraint inv_items_gst_pct_check check (gst_pct between 0 and 50);

-- What prints at the top of a bill, and how the business prices
create table if not exists public.inv_settings (
  owner_id uuid primary key references public.profiles (id) on delete cascade,
  bill_name text not null default '' check (char_length(bill_name) <= 160),
  address text not null default '' check (char_length(address) <= 300),
  phone text not null default '' check (char_length(phone) <= 40),
  email text not null default '' check (char_length(email) <= 200),
  gstin text not null default '' check (gstin = '' or gstin ~ '^[0-9]{2}[A-Z0-9]{13}$'),
  state text not null default '' check (state ~ '^([0-9]{2})?$'),
  prefix text not null default 'INV' check (prefix ~ '^[A-Z0-9]{1,5}$'),
  tax_inclusive boolean not null default false,
  terms text not null default '' check (char_length(terms) <= 600),
  updated_at timestamptz not null default now()
);

create table if not exists public.inv_parties (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('customer', 'supplier')),
  name text not null check (char_length(name) between 1 and 160),
  phone text not null default '' check (char_length(phone) <= 40),
  email text not null default '' check (char_length(email) <= 200),
  gstin text not null default '' check (gstin = '' or gstin ~ '^[0-9]{2}[A-Z0-9]{13}$'),
  state text not null default '' check (state ~ '^([0-9]{2})?$'),
  address text not null default '' check (char_length(address) <= 300),
  archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists inv_parties_owner_idx on public.inv_parties (owner_id, kind, name);

-- A bill (sale) or a purchase. Totals are worked out here, never taken from the browser.
create table if not exists public.inv_docs (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('sale', 'purchase')),
  ref text not null,
  status text not null check (status in ('ordered', 'received', 'final', 'cancelled')),
  party_id uuid references public.inv_parties (id) on delete set null,
  party jsonb not null default '{}'::jsonb,
  seller jsonb not null default '{}'::jsonb,
  doc_date date not null,
  due_on date,
  supplier_bill_no text not null default '' check (char_length(supplier_bill_no) <= 60),
  tax_inclusive boolean not null default false,
  inter_state boolean not null default false,
  taxable numeric(16, 2) not null default 0,
  tax numeric(16, 2) not null default 0,
  round_off numeric(6, 2) not null default 0,
  total numeric(16, 2) not null default 0 check (total >= 0),
  paid numeric(16, 2) not null default 0 check (paid >= 0),
  note text not null default '' check (char_length(note) <= 600),
  cancel_reason text not null default '' check (char_length(cancel_reason) <= 300),
  cancelled_at timestamptz,
  request_key uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((kind = 'sale' and status in ('final', 'cancelled')) or (kind = 'purchase' and status in ('ordered', 'received', 'cancelled')))
);
create unique index if not exists inv_docs_owner_ref_idx on public.inv_docs (owner_id, kind, ref);
create unique index if not exists inv_docs_request_key_idx on public.inv_docs (owner_id, request_key) where request_key is not null;
create index if not exists inv_docs_owner_date_idx on public.inv_docs (owner_id, kind, doc_date desc, created_at desc);
create index if not exists inv_docs_party_idx on public.inv_docs (party_id);

create table if not exists public.inv_doc_lines (
  id bigserial primary key,
  doc_id uuid not null references public.inv_docs (id) on delete cascade,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  line_no int not null,
  item_id uuid references public.inv_items (id) on delete set null,
  name text not null,
  sku text not null default '',
  hsn text not null default '',
  unit text not null default 'pcs',
  qty numeric(14, 3) not null check (qty > 0),
  rate numeric(14, 2) not null check (rate >= 0),
  discount_pct numeric(5, 2) not null default 0 check (discount_pct between 0 and 100),
  gst_pct numeric(5, 2) not null default 0 check (gst_pct between 0 and 50),
  taxable numeric(16, 2) not null,
  tax numeric(16, 2) not null,
  unit_cost numeric(14, 2)
);
create index if not exists inv_doc_lines_doc_idx on public.inv_doc_lines (doc_id, line_no);
create index if not exists inv_doc_lines_owner_idx on public.inv_doc_lines (owner_id);
create index if not exists inv_doc_lines_item_idx on public.inv_doc_lines (item_id);

create table if not exists public.inv_payments (
  id bigserial primary key,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  doc_id uuid not null references public.inv_docs (id) on delete cascade,
  amount numeric(16, 2) not null check (amount > 0),
  method text not null default 'cash' check (method in ('cash', 'upi', 'bank', 'card', 'cheque', 'other')),
  paid_on date not null,
  note text not null default '' check (char_length(note) <= 200),
  created_at timestamptz not null default now()
);
create index if not exists inv_payments_doc_idx on public.inv_payments (doc_id);
create index if not exists inv_payments_owner_idx on public.inv_payments (owner_id, paid_on desc);

-- The next number in each series, such as INV/26-27/
create table if not exists public.inv_counters (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  series text not null,
  last_value int not null default 0,
  primary key (owner_id, series)
);

-- A stock movement made by a bill or a purchase points back to it
alter table public.inv_moves add column if not exists doc_id uuid references public.inv_docs (id) on delete set null;
create index if not exists inv_moves_doc_idx on public.inv_moves (doc_id) where doc_id is not null;

-- The owner only. No team rule on purpose (R16.2). Every change goes through a function below.
do $$
declare t text;
begin
  foreach t in array array['inv_settings', 'inv_parties', 'inv_docs', 'inv_doc_lines', 'inv_payments', 'inv_counters'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "owner only" on public.%I', t);
    execute format('create policy "owner only" on public.%I for select using (owner_id = (select auth.uid()))', t);
    execute format('revoke insert, update, delete, truncate on public.%I from anon, authenticated', t);
    execute format('revoke all on public.%I from anon', t);
  end loop;
end $$;

-- ───────────────────────────── Helpers ─────────────────────────────
create or replace function public.inv_today() returns date
language sql stable set search_path = public as $$ select (now() at time zone 'Asia/Kolkata')::date $$;

-- A number typed by the member; empty gives the default, and nonsense gives a readable message
create or replace function public.inv_num(p jsonb, p_key text, p_label text, p_max numeric, p_default numeric default null) returns numeric
language plpgsql immutable set search_path = public as $$
declare v text := trim(coalesce(p ->> p_key, '')); n numeric;
begin
  if v = '' then return p_default; end if;
  if v !~ '^[0-9]{1,12}([.][0-9]+)?$' then raise exception '% must be a number, zero or more.', p_label using errcode = '22023'; end if;
  n := v::numeric;
  if n > p_max then raise exception '% is too large.', p_label using errcode = '22023'; end if;
  return n;
end $$;

create or replace function public.inv_date(p jsonb, p_key text, p_label text, p_default date) returns date
language plpgsql immutable set search_path = public as $$
begin
  if trim(coalesce(p ->> p_key, '')) = '' then return p_default; end if;
  if (p ->> p_key) !~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2}$' then raise exception 'Check the %.', p_label using errcode = '22023'; end if;
  return (p ->> p_key)::date;
exception when datetime_field_overflow or invalid_datetime_format then raise exception 'Check the %.', p_label using errcode = '22023';
end $$;

create or replace function public.inv_gstin(p jsonb) returns text
language plpgsql immutable set search_path = public as $$
declare v text := upper(regexp_replace(coalesce(p ->> 'gstin', ''), '\s', '', 'g'));
begin
  if v <> '' and v !~ '^[0-9]{2}[A-Z0-9]{13}$' then
    raise exception 'GSTIN is 15 characters, like 08AABCJ1234F1Z5.' using errcode = '22023';
  end if;
  return v;
end $$;

-- The member's bill details: what they saved, or what their profile already says until they save
create or replace function public.inv_settings_of(p_user uuid) returns public.inv_settings
language plpgsql stable security definer set search_path = public as $$
declare s public.inv_settings; pr public.profiles; b public.business_profiles; v_gst text;
begin
  select * into s from public.inv_settings where owner_id = p_user;
  if s.owner_id is not null then return s; end if;
  select * into pr from public.profiles where id = p_user;
  select * into b from public.business_profiles where user_id = p_user;
  select gstin into v_gst from public.payout_details where user_id = p_user;
  s.owner_id := p_user;
  s.bill_name := left(coalesce(nullif(pr.company, ''), nullif(b.display_name, ''), pr.full_name, ''), 160);
  s.address := left(coalesce(b.address, ''), 300);
  s.phone := coalesce(pr.phone, ''); s.email := left(coalesce(pr.email, ''), 200);
  s.gstin := case when coalesce(v_gst, '') ~ '^[0-9]{2}[A-Z0-9]{13}$' then v_gst else '' end;
  s.state := left(s.gstin, 2);
  s.prefix := 'INV'; s.tax_inclusive := false; s.terms := ''; s.updated_at := null;
  return s;
end $$;

create or replace function public.inv_settings_json(s public.inv_settings) returns jsonb
language sql immutable set search_path = public as $$
  select jsonb_build_object('billName', s.bill_name, 'address', s.address, 'phone', s.phone, 'email', s.email, 'gstin', s.gstin, 'state', s.state,
                            'prefix', s.prefix, 'taxInclusive', s.tax_inclusive, 'terms', s.terms, 'saved', s.updated_at is not null)
$$;

-- INV/26-27/0001: one run of numbers for each financial year (April to March), 16 characters at most
create or replace function public.inv_next_ref(p_user uuid, p_prefix text, p_on date) returns text
language plpgsql security definer set search_path = public as $$
declare y int := extract(year from p_on)::int - case when extract(month from p_on) < 4 then 1 else 0 end; v_series text; n int;
begin
  v_series := p_prefix || '/' || lpad((y % 100)::text, 2, '0') || '-' || lpad(((y + 1) % 100)::text, 2, '0') || '/';
  insert into public.inv_counters (owner_id, series, last_value) values (p_user, v_series, 1)
  on conflict (owner_id, series) do update set last_value = public.inv_counters.last_value + 1 returning last_value into n;
  return v_series || lpad(n::text, greatest(4, length(n::text)), '0');
end $$;

-- One line's taxable amount and tax. Within a state the tax is two equal halves (CGST and SGST).
create or replace function public.inv_line_tax(p_qty numeric, p_rate numeric, p_disc numeric, p_gst numeric, p_inclusive boolean, p_inter boolean,
                                               out o_taxable numeric, out o_tax numeric)
language plpgsql immutable set search_path = public as $$
declare v_net numeric;
begin
  v_net := round(p_qty * p_rate, 2);
  v_net := v_net - round(v_net * p_disc / 100, 2);
  if p_inclusive then
    o_tax := v_net - round(v_net * 100 / (100 + p_gst), 2);
    if not p_inter then o_tax := 2 * round(o_tax / 2, 2); end if;
    o_taxable := v_net - o_tax;
  else
    o_taxable := v_net;
    o_tax := case when p_inter then round(v_net * p_gst / 100, 2) else 2 * round(v_net * p_gst / 200, 2) end;
  end if;
end $$;

create or replace function public.inv_doc_row(d public.inv_docs) returns jsonb
language sql stable set search_path = public as $$
  select jsonb_build_object('id', d.id, 'kind', d.kind, 'ref', d.ref, 'status', d.status, 'partyId', d.party_id, 'party', coalesce(d.party ->> 'name', ''),
    'date', d.doc_date, 'dueOn', d.due_on, 'supplierBillNo', d.supplier_bill_no, 'total', d.total, 'paid', d.paid,
    'due', case when d.status in ('final', 'received') then d.total - d.paid else 0 end,
    'overdue', d.status in ('final', 'received') and d.total > d.paid and d.due_on < public.inv_today())
$$;

-- ───────────────────────────── Items ─────────────────────────────
-- All items show now (the list stopped at 2,000 while 5,000 could be added), with HSN and GST
create or replace function public.inv_list(p_q text default '', p_archived boolean default false) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v_q text := lower(trim(coalesce(p_q, '')));
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'sku', i.sku, 'name', i.name, 'category', i.category, 'unit', i.unit, 'qty', i.qty,
                                                       'reorderLevel', i.reorder_level, 'costRupees', i.cost_rupees, 'priceRupees', i.price_rupees,
                                                       'location', i.location, 'archived', i.archived, 'low', i.reorder_level > 0 and i.qty <= i.reorder_level,
                                                       'hsn', i.hsn, 'gstPct', i.gst_pct, 'updatedAt', i.updated_at) order by lower(i.name), i.id)
                   from public.inv_items i where owner_id = me.id and archived = p_archived
                     and (v_q = '' or strpos(lower(name), v_q) > 0 or strpos(lower(sku), v_q) > 0 or strpos(lower(category), v_q) > 0)), '[]'::jsonb);
end $$;

-- p keys: id, sku, name, category, unit, qty (new items only), reorderLevel, costRupees, priceRupees, location, hsn, gstPct, archived
-- hsn and gstPct keep their value when the key is not sent
create or replace function public.inv_save_item(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); i public.inv_items; v_qty numeric := round(public.inv_num(p, 'qty', 'Opening stock', 9999999999, 0), 3);
        v_hsn text := regexp_replace(coalesce(p ->> 'hsn', ''), '\s', '', 'g'); v_gst numeric; v_re numeric; v_cost numeric; v_price numeric;
begin
  if char_length(public.b2b_text(p, 'name', 160)) < 1 then raise exception 'Enter the item name.' using errcode = '22023'; end if;
  if v_hsn !~ '^([0-9]{4}|[0-9]{6}|[0-9]{8})?$' then raise exception 'HSN code is 4, 6 or 8 digits.' using errcode = '22023'; end if;
  v_gst := public.inv_num(p, 'gstPct', 'GST', 50, 0);
  v_re := round(public.inv_num(p, 'reorderLevel', 'Reorder level', 9999999999), 3);
  v_cost := round(public.inv_num(p, 'costRupees', 'Cost', 99999999999), 2);
  v_price := round(public.inv_num(p, 'priceRupees', 'Selling price', 99999999999), 2);
  if nullif(p ->> 'id', '') is null then
    if (select count(*) from public.inv_items where owner_id = me.id) >= 5000 then raise exception 'Up to 5,000 items.' using errcode = '22023'; end if;
    insert into public.inv_items (owner_id, sku, name, category, unit, qty, reorder_level, cost_rupees, price_rupees, location, hsn, gst_pct)
    values (me.id, public.b2b_text(p, 'sku', 60), public.b2b_text(p, 'name', 160), public.b2b_text(p, 'category', 80),
            coalesce(nullif(public.b2b_text(p, 'unit', 20), ''), 'pcs'), v_qty, coalesce(v_re, 0), v_cost, v_price, public.b2b_text(p, 'location', 80), v_hsn, v_gst)
    returning * into i;
    if v_qty <> 0 then
      insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note) values (me.id, i.id, 'in', v_qty, v_qty, 'Opening stock');
    end if;
  else
    update public.inv_items set sku = public.b2b_text(p, 'sku', 60), name = public.b2b_text(p, 'name', 160), category = public.b2b_text(p, 'category', 80),
      unit = coalesce(nullif(public.b2b_text(p, 'unit', 20), ''), unit), reorder_level = coalesce(v_re, case when p ? 'reorderLevel' then 0 else reorder_level end),
      cost_rupees = v_cost, price_rupees = v_price, location = public.b2b_text(p, 'location', 80),
      hsn = case when p ? 'hsn' then v_hsn else hsn end, gst_pct = case when p ? 'gstPct' then v_gst else gst_pct end,
      archived = coalesce((p ->> 'archived')::boolean, archived), updated_at = now()
    where id = (p ->> 'id')::uuid and owner_id = me.id returning * into i;
    if i.id is null then raise exception 'Item not found.' using errcode = 'P0002'; end if;
  end if;
  return jsonb_build_object('id', i.id);
exception when unique_violation then
  raise exception 'Another item already uses that SKU.' using errcode = '23505';
end $$;

-- Hide an item that is no longer used, or bring it back. Its history stays.
create or replace function public.inv_archive_item(p_id uuid, p_on boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v uuid;
begin
  update public.inv_items set archived = coalesce(p_on, true), updated_at = now() where id = p_id and owner_id = me.id returning id into v;
  if v is null then raise exception 'Item not found.' using errcode = 'P0002'; end if;
  return jsonb_build_object('id', v);
end $$;

-- Add many items from a sheet, up to 1,000 rows a time. A row whose SKU is already there updates that item's details and
-- leaves its stock alone. Rows with a mistake are reported and skipped; the rest go in.
create or replace function public.inv_import_items(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); r jsonb; n int := 0; v_added int := 0; v_updated int := 0; v_err jsonb := '[]'::jsonb; i public.inv_items;
begin
  if jsonb_typeof(p) <> 'array' or jsonb_array_length(p) = 0 then raise exception 'The sheet has no rows.' using errcode = '22023'; end if;
  if jsonb_array_length(p) > 1000 then raise exception 'Up to 1,000 rows at a time.' using errcode = '22023'; end if;
  for r in select x from jsonb_array_elements(p) x loop
    n := n + 1; i := null;
    begin
      if trim(coalesce(r ->> 'sku', '')) <> '' then
        select * into i from public.inv_items where owner_id = me.id and lower(sku) = lower(public.b2b_text(r, 'sku', 60));
      end if;
      if i.id is null then
        perform public.inv_save_item(r - 'id' - 'archived'); v_added := v_added + 1;
      else -- a column left empty in the sheet keeps what the item has
        perform public.inv_save_item(jsonb_build_object('id', i.id, 'sku', i.sku, 'name', i.name, 'category', i.category, 'unit', i.unit, 'reorderLevel', i.reorder_level::text,
          'costRupees', i.cost_rupees::text, 'priceRupees', i.price_rupees::text, 'location', i.location, 'hsn', i.hsn, 'gstPct', i.gst_pct::text)
          || coalesce((select jsonb_object_agg(k, v) from jsonb_each_text(r - 'id' - 'qty' - 'sku' - 'archived') e(k, v) where trim(v) <> ''), '{}'::jsonb));
        v_updated := v_updated + 1;
      end if;
    exception when others then v_err := v_err || jsonb_build_object('row', n, 'name', left(coalesce(r ->> 'name', ''), 80), 'error', sqlerrm); end;
  end loop;
  return jsonb_build_object('added', v_added, 'updated', v_updated, 'errors', v_err);
end $$;

create or replace function public.inv_moves_list(p_item uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'itemId', m.item_id, 'item', i.name, 'unit', i.unit, 'kind', m.kind, 'qty', m.qty,
                                                       'balanceAfter', m.balance_after, 'note', m.note, 'docId', m.doc_id, 'at', m.created_at) order by m.id desc)
                   from (select * from public.inv_moves where owner_id = me.id and (p_item is null or item_id = p_item) order by id desc limit 200) m
                   join public.inv_items i on i.id = m.item_id), '[]'::jsonb);
end $$;

-- ───────────────────────────── Bill details, customers and suppliers ─────────────────────────────
create or replace function public.inv_settings_get() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin return public.inv_settings_json(public.inv_settings_of(me.id)); end $$;

create or replace function public.inv_save_settings(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); s public.inv_settings; v_gst text := public.inv_gstin(p); v_prefix text := upper(trim(coalesce(p ->> 'prefix', '')));
        v_state text := trim(coalesce(p ->> 'state', ''));
begin
  if public.b2b_text(p, 'billName', 160) = '' then raise exception 'Enter the business name to print on bills.' using errcode = '22023'; end if;
  if v_prefix = '' then v_prefix := 'INV'; end if;
  if v_prefix !~ '^[A-Z0-9]{1,5}$' then raise exception 'The bill number starts with 1 to 5 letters or digits, like INV.' using errcode = '22023'; end if;
  if v_gst <> '' then v_state := left(v_gst, 2); end if;
  if v_state !~ '^([0-9]{2})?$' then raise exception 'Pick your state.' using errcode = '22023'; end if;
  insert into public.inv_settings (owner_id, bill_name, address, phone, email, gstin, state, prefix, tax_inclusive, terms, updated_at)
  values (me.id, public.b2b_text(p, 'billName', 160), public.b2b_text(p, 'address', 300), public.b2b_text(p, 'phone', 40), public.b2b_text(p, 'email', 200),
          v_gst, v_state, v_prefix, coalesce((p ->> 'taxInclusive')::boolean, false), public.b2b_text(p, 'terms', 600), now())
  on conflict (owner_id) do update set bill_name = excluded.bill_name, address = excluded.address, phone = excluded.phone, email = excluded.email,
    gstin = excluded.gstin, state = excluded.state, prefix = excluded.prefix, tax_inclusive = excluded.tax_inclusive, terms = excluded.terms, updated_at = now()
  returning * into s;
  return public.inv_settings_json(s);
end $$;

-- due: what a customer still owes, or what is still owed to a supplier
create or replace function public.inv_parties_list(p_archived boolean default false) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'kind', t.kind, 'name', t.name, 'phone', t.phone, 'email', t.email, 'gstin', t.gstin,
                                                       'state', t.state, 'address', t.address, 'archived', t.archived, 'due', coalesce(d.due, 0), 'docs', coalesce(d.n, 0),
                                                       'lastOn', d.last_on) order by lower(t.name), t.id)
                   from public.inv_parties t
                   left join (select party_id, sum(total - paid) as due, count(*) as n, max(doc_date) as last_on from public.inv_docs
                              where owner_id = me.id and status in ('final', 'received') and party_id is not null group by party_id) d on d.party_id = t.id
                   where t.owner_id = me.id and t.archived = p_archived), '[]'::jsonb);
end $$;

create or replace function public.inv_save_party(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); t public.inv_parties; v_gst text := public.inv_gstin(p); v_state text := trim(coalesce(p ->> 'state', ''));
begin
  if public.b2b_text(p, 'name', 160) = '' then raise exception 'Enter the name.' using errcode = '22023'; end if;
  if v_gst <> '' then v_state := left(v_gst, 2); end if;
  if v_state !~ '^([0-9]{2})?$' then raise exception 'Pick the state.' using errcode = '22023'; end if;
  if nullif(p ->> 'id', '') is null then
    if coalesce(p ->> 'kind', '') not in ('customer', 'supplier') then raise exception 'Choose customer or supplier.' using errcode = '22023'; end if;
    if (select count(*) from public.inv_parties where owner_id = me.id) >= 10000 then raise exception 'Up to 10,000 customers and suppliers.' using errcode = '22023'; end if;
    insert into public.inv_parties (owner_id, kind, name, phone, email, gstin, state, address)
    values (me.id, p ->> 'kind', public.b2b_text(p, 'name', 160), public.b2b_text(p, 'phone', 40), public.b2b_text(p, 'email', 200), v_gst, v_state, public.b2b_text(p, 'address', 300))
    returning * into t;
  else
    update public.inv_parties set name = public.b2b_text(p, 'name', 160), phone = public.b2b_text(p, 'phone', 40), email = public.b2b_text(p, 'email', 200),
      gstin = v_gst, state = v_state, address = public.b2b_text(p, 'address', 300), archived = coalesce((p ->> 'archived')::boolean, archived), updated_at = now()
    where id = (p ->> 'id')::uuid and owner_id = me.id returning * into t;
    if t.id is null then raise exception 'That customer or supplier is not in your list.' using errcode = 'P0002'; end if;
  end if;
  return jsonb_build_object('id', t.id, 'kind', t.kind, 'name', t.name, 'phone', t.phone, 'email', t.email, 'gstin', t.gstin, 'state', t.state, 'address', t.address, 'due', 0);
end $$;

-- ───────────────────────────── Bills and purchases ─────────────────────────────
-- p keys: kind (sale | purchase), status (purchase only: ordered | received), id (an ordered purchase being changed or received),
--   partyId, partyName (a name typed for a one-time customer), date, dueOn, supplierBillNo, taxInclusive, note, requestKey,
--   lines [{itemId, qty, rate, discountPct, gstPct}], paid, method
-- A bill takes its stock out and a received purchase brings its stock in, in the same step as the document. If one line
-- cannot go through, nothing is saved.
create or replace function public.inv_save_doc(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); s public.inv_settings; d public.inv_docs; t public.inv_parties; i public.inv_items; l jsonb;
        v_kind text := coalesce(p ->> 'kind', ''); v_status text; v_key uuid; v_date date; v_due date; v_incl boolean; v_inter boolean; v_party jsonb; v_id uuid;
        v_qty numeric; v_rate numeric; v_disc numeric; v_gst numeric; v_tx record; v_taxable numeric := 0; v_tax numeric := 0; v_total numeric; v_paid numeric; v_cost numeric; n int := 0;
begin
  if v_kind not in ('sale', 'purchase') then raise exception 'Choose a bill or a purchase.' using errcode = '22023'; end if;
  v_status := case when v_kind = 'sale' then 'final' else coalesce(nullif(p ->> 'status', ''), 'received') end;
  if v_kind = 'purchase' and v_status not in ('ordered', 'received') then raise exception 'A purchase is ordered or received.' using errcode = '22023'; end if;
  v_key := nullif(p ->> 'requestKey', '')::uuid;
  -- One document at a time for a business, so a double tap or two open windows cannot save twice or mix up the count
  perform pg_advisory_xact_lock(hashtextextended('inv:' || me.id::text, 0));
  if v_key is not null then
    select * into d from public.inv_docs where owner_id = me.id and request_key = v_key;
    if d.id is not null then return public.inv_doc_row(d) || jsonb_build_object('repeated', true); end if;
  end if;
  if jsonb_typeof(p -> 'lines') is distinct from 'array' or jsonb_array_length(p -> 'lines') = 0 then raise exception 'Add at least one item.' using errcode = '22023'; end if;
  if jsonb_array_length(p -> 'lines') > 200 then raise exception 'Up to 200 items on one document.' using errcode = '22023'; end if;
  s := public.inv_settings_of(me.id);
  v_date := public.inv_date(p, 'date', 'date', public.inv_today());
  if v_date > public.inv_today() then raise exception 'The date cannot be in the future.' using errcode = '22023'; end if;
  v_due := public.inv_date(p, 'dueOn', 'payment due date', null);
  if v_due < v_date then raise exception 'The payment due date is before the bill date.' using errcode = '22023'; end if;
  v_incl := coalesce((p ->> 'taxInclusive')::boolean, s.tax_inclusive);

  if nullif(p ->> 'partyId', '') is not null then
    select * into t from public.inv_parties where id = (p ->> 'partyId')::uuid and owner_id = me.id;
    if t.id is null or t.kind <> (case v_kind when 'sale' then 'customer' else 'supplier' end) then
      raise exception 'That % is not in your list.', case v_kind when 'sale' then 'customer' else 'supplier' end using errcode = 'P0002'; end if;
    v_party := jsonb_build_object('name', t.name, 'phone', t.phone, 'email', t.email, 'gstin', t.gstin, 'state', t.state, 'address', t.address);
  else
    if v_kind = 'purchase' then raise exception 'Choose the supplier.' using errcode = '22023'; end if;
    v_party := jsonb_build_object('name', coalesce(nullif(public.b2b_text(p, 'partyName', 160), ''), 'Cash customer'));
  end if;
  v_inter := s.state <> '' and coalesce(v_party ->> 'state', '') <> '' and s.state <> v_party ->> 'state';

  if nullif(p ->> 'id', '') is not null then
    select * into d from public.inv_docs where id = (p ->> 'id')::uuid and owner_id = me.id for update;
    if d.id is null then raise exception 'That purchase is not in your account.' using errcode = 'P0002'; end if;
    if d.kind <> 'purchase' or v_kind <> 'purchase' or d.status <> 'ordered' then
      raise exception 'Only an order that has not arrived can be changed. Cancel this one and make a new one instead.' using errcode = '22023'; end if;
    delete from public.inv_doc_lines where doc_id = d.id;
    v_id := d.id;
  else
    insert into public.inv_docs (owner_id, kind, ref, status, doc_date) values (me.id, v_kind,
      public.inv_next_ref(me.id, case v_kind when 'sale' then s.prefix else 'PUR' end, v_date), v_status, v_date) returning id into v_id;
  end if;

  -- Lock the items in one order, then go through the lines
  perform 1 from public.inv_items where owner_id = me.id and id in (select nullif(x ->> 'itemId', '')::uuid from jsonb_array_elements(p -> 'lines') x) order by id for update;
  for l in select x from jsonb_array_elements(p -> 'lines') x loop
    n := n + 1;
    select * into i from public.inv_items where id = nullif(l ->> 'itemId', '')::uuid and owner_id = me.id;
    if i.id is null then raise exception 'Line %: pick an item from your list.', n using errcode = 'P0002'; end if;
    if i.archived then raise exception '% is hidden. Bring it back first.', i.name using errcode = '22023'; end if;
    v_qty := round(public.inv_num(l, 'qty', i.name || ': quantity', 9999999999, 0), 3);
    if v_qty <= 0 then raise exception '%: enter a quantity above zero.', i.name using errcode = '22023'; end if;
    v_rate := round(public.inv_num(l, 'rate', i.name || ': rate', 99999999999), 2);
    if v_rate is null then raise exception '%: enter the rate.', i.name using errcode = '22023'; end if;
    v_disc := round(public.inv_num(l, 'discountPct', i.name || ': discount', 100, 0), 2);
    v_gst := round(public.inv_num(l, 'gstPct', i.name || ': GST', 50, i.gst_pct), 2);
    -- A business with no GSTIN does not charge GST, so its bills carry none
    if v_kind = 'sale' and s.gstin = '' then v_gst := 0; end if;
    select * into v_tx from public.inv_line_tax(v_qty, v_rate, v_disc, v_gst, v_incl, v_inter);
    v_taxable := v_taxable + v_tx.o_taxable; v_tax := v_tax + v_tx.o_tax;
    v_cost := i.cost_rupees;
    if v_kind = 'purchase' then
      -- With a GSTIN the GST paid comes back as credit, so the cost is before GST; without one it is part of the cost
      v_cost := round((v_tx.o_taxable + case when s.gstin = '' then v_tx.o_tax else 0 end) / v_qty, 2);
    end if;
    insert into public.inv_doc_lines (doc_id, owner_id, line_no, item_id, name, sku, hsn, unit, qty, rate, discount_pct, gst_pct, taxable, tax, unit_cost)
    values (v_id, me.id, n, i.id, i.name, i.sku, i.hsn, i.unit, v_qty, v_rate, v_disc, v_gst, v_tx.o_taxable, v_tx.o_tax, v_cost);
    if v_kind = 'sale' then
      if i.qty < v_qty then raise exception '%: only % % in stock.', i.name, trim_scale(greatest(i.qty, 0)), i.unit using errcode = '22023'; end if;
      update public.inv_items set qty = qty - v_qty, updated_at = now() where id = i.id returning * into i;
      insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note, doc_id)
      select me.id, i.id, 'out', v_qty, i.qty, 'Bill ' || ref, v_id from public.inv_docs where id = v_id;
    elsif v_status = 'received' then
      -- The item's cost becomes the average of what was in stock and what arrived
      update public.inv_items set cost_rupees = case when cost_rupees is null or qty <= 0 then v_cost else round((qty * cost_rupees + v_qty * v_cost) / (qty + v_qty), 2) end,
        qty = qty + v_qty, updated_at = now() where id = i.id returning * into i;
      insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note, doc_id)
      select me.id, i.id, 'in', v_qty, i.qty, 'Purchase ' || ref, v_id from public.inv_docs where id = v_id;
    end if;
  end loop;

  v_total := round(v_taxable + v_tax, 0);
  if v_total > 9999999999999 then raise exception 'The total is too large.' using errcode = '22023'; end if;
  update public.inv_docs set status = v_status, party_id = t.id, party = v_party, seller = public.inv_settings_json(s) - 'saved' - 'taxInclusive' - 'prefix', doc_date = v_date, due_on = v_due,
    supplier_bill_no = case v_kind when 'purchase' then public.b2b_text(p, 'supplierBillNo', 60) else '' end, tax_inclusive = v_incl, inter_state = v_inter,
    taxable = v_taxable, tax = v_tax, round_off = v_total - v_taxable - v_tax, total = v_total, note = public.b2b_text(p, 'note', 600), request_key = v_key, updated_at = now()
  where id = v_id returning * into d;
  v_paid := round(public.inv_num(p, 'paid', 'Amount paid', 9999999999999, 0), 2);
  if v_status = 'ordered' and v_paid > 0 then raise exception 'Add the payment when the goods arrive.' using errcode = '22023'; end if;
  if v_paid > 0 then
    perform public.inv_add_payment(jsonb_build_object('docId', d.id, 'amount', v_paid::text, 'method', coalesce(p ->> 'method', 'cash'), 'paidOn', v_date));
    select * into d from public.inv_docs where id = v_id;
  end if;
  return public.inv_doc_row(d);
end $$;

-- Cancel a bill (its stock comes back) or a purchase (its stock goes out again). The document stays, marked cancelled.
create or replace function public.inv_cancel_doc(p_id uuid, p_reason text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); d public.inv_docs; l public.inv_doc_lines; i public.inv_items; v_old numeric;
begin
  perform pg_advisory_xact_lock(hashtextextended('inv:' || me.id::text, 0));
  select * into d from public.inv_docs where id = p_id and owner_id = me.id for update;
  if d.id is null then raise exception 'That document is not in your account.' using errcode = 'P0002'; end if;
  if d.status = 'cancelled' then return public.inv_doc_row(d); end if;
  if d.status in ('final', 'received') then
    perform 1 from public.inv_items where owner_id = me.id and id in (select item_id from public.inv_doc_lines where doc_id = d.id) order by id for update;
    for l in select * from public.inv_doc_lines where doc_id = d.id and item_id is not null order by line_no desc loop
      select * into i from public.inv_items where id = l.item_id;
      if d.kind = 'sale' then
        update public.inv_items set qty = qty + l.qty, updated_at = now() where id = i.id returning * into i;
        insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note, doc_id) values (me.id, i.id, 'in', l.qty, i.qty, 'Cancelled bill ' || d.ref, d.id);
      else
        if i.qty < l.qty then raise exception '%: only % % left, so this purchase cannot be taken back. Some of it was already used or sold.', i.name, trim_scale(greatest(i.qty, 0)), i.unit using errcode = '22023'; end if;
        -- Take this purchase back out of the average cost where the sums allow it
        v_old := case when i.qty > l.qty and i.cost_rupees is not null and l.unit_cost is not null then round((i.qty * i.cost_rupees - l.qty * l.unit_cost) / (i.qty - l.qty), 2) end;
        update public.inv_items set qty = qty - l.qty, cost_rupees = case when v_old > 0 then v_old else cost_rupees end, updated_at = now() where id = i.id returning * into i;
        insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note, doc_id) values (me.id, i.id, 'out', l.qty, i.qty, 'Cancelled purchase ' || d.ref, d.id);
      end if;
    end loop;
  end if;
  update public.inv_docs set status = 'cancelled', cancelled_at = now(), cancel_reason = left(trim(coalesce(p_reason, '')), 300), updated_at = now() where id = d.id returning * into d;
  return public.inv_doc_row(d);
end $$;

create or replace function public.inv_add_payment(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); d public.inv_docs; v numeric := round(public.inv_num(p, 'amount', 'Amount', 9999999999999, 0), 2); v_on date;
begin
  select * into d from public.inv_docs where id = nullif(p ->> 'docId', '')::uuid and owner_id = me.id for update;
  if d.id is null then raise exception 'That document is not in your account.' using errcode = 'P0002'; end if;
  if d.status not in ('final', 'received') then raise exception 'Payments go on a bill or a received purchase.' using errcode = '22023'; end if;
  if v <= 0 then raise exception 'Enter an amount above zero.' using errcode = '22023'; end if;
  if v > d.total - d.paid then raise exception 'Only ₹% is left to pay.', trim_scale(d.total - d.paid) using errcode = '22023'; end if;
  if coalesce(p ->> 'method', '') not in ('cash', 'upi', 'bank', 'card', 'cheque', 'other') then raise exception 'Choose how it was paid.' using errcode = '22023'; end if;
  v_on := public.inv_date(p, 'paidOn', 'payment date', public.inv_today());
  if v_on > public.inv_today() then raise exception 'The payment date cannot be in the future.' using errcode = '22023'; end if;
  insert into public.inv_payments (owner_id, doc_id, amount, method, paid_on, note) values (me.id, d.id, v, p ->> 'method', v_on, public.b2b_text(p, 'note', 200));
  update public.inv_docs set paid = paid + v, updated_at = now() where id = d.id returning * into d;
  return public.inv_doc_row(d);
end $$;

-- Take off a payment entered by mistake
create or replace function public.inv_remove_payment(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); d public.inv_docs; v_doc uuid; v numeric;
begin
  select doc_id into v_doc from public.inv_payments where id = p_id and owner_id = me.id;
  if v_doc is null then raise exception 'That payment is not there any more.' using errcode = 'P0002'; end if;
  select * into d from public.inv_docs where id = v_doc for update;
  if d.status = 'cancelled' then raise exception 'This one is cancelled, so its payments stay as they were.' using errcode = '22023'; end if;
  delete from public.inv_payments where id = p_id returning amount into v;
  if v is null then raise exception 'That payment is not there any more.' using errcode = 'P0002'; end if;
  update public.inv_docs set paid = paid - v, updated_at = now() where id = d.id returning * into d;
  return public.inv_doc_row(d);
end $$;

-- p keys: kind, q, show (all | due | ordered | cancelled), partyId. The newest 300 that fit, and how many fit in all.
create or replace function public.inv_docs_list(p jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v_q text := lower(trim(coalesce(p ->> 'q', ''))); v_show text := coalesce(nullif(p ->> 'show', ''), 'all');
begin
  return (with f as (
    select d.* from public.inv_docs d where d.owner_id = me.id and (coalesce(p ->> 'kind', '') = '' or d.kind = p ->> 'kind')
      and (nullif(p ->> 'partyId', '') is null or d.party_id = (p ->> 'partyId')::uuid)
      and case v_show when 'due' then d.status in ('final', 'received') and d.total > d.paid when 'ordered' then d.status = 'ordered'
                      when 'cancelled' then d.status = 'cancelled' else true end
      and (v_q = '' or strpos(lower(d.ref), v_q) > 0 or strpos(lower(coalesce(d.party ->> 'name', '')), v_q) > 0 or strpos(lower(d.supplier_bill_no), v_q) > 0))
    select jsonb_build_object('total', (select count(*) from f),
      'rows', coalesce((select jsonb_agg(public.inv_doc_row(x::public.inv_docs) order by x.doc_date desc, x.created_at desc) from (select * from f order by doc_date desc, created_at desc limit 300) x), '[]'::jsonb)));
end $$;

create or replace function public.inv_doc(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); d public.inv_docs;
begin
  select * into d from public.inv_docs where id = p_id and owner_id = me.id;
  if d.id is null then raise exception 'This is not in your account.' using errcode = 'P0002'; end if;
  return public.inv_doc_row(d) || jsonb_build_object('partyFull', d.party, 'seller', d.seller, 'taxInclusive', d.tax_inclusive, 'interState', d.inter_state,
    'taxable', d.taxable, 'tax', d.tax, 'roundOff', d.round_off, 'note', d.note, 'cancelReason', d.cancel_reason, 'cancelledAt', d.cancelled_at, 'createdAt', d.created_at,
    'lines', coalesce((select jsonb_agg(jsonb_build_object('itemId', l.item_id, 'name', l.name, 'sku', l.sku, 'hsn', l.hsn, 'unit', l.unit, 'qty', l.qty, 'rate', l.rate,
                         'discountPct', l.discount_pct, 'gstPct', l.gst_pct, 'taxable', l.taxable, 'tax', l.tax) order by l.line_no) from public.inv_doc_lines l where l.doc_id = d.id), '[]'::jsonb),
    'payments', coalesce((select jsonb_agg(jsonb_build_object('id', y.id, 'amount', y.amount, 'method', y.method, 'paidOn', y.paid_on, 'note', y.note) order by y.paid_on, y.id)
                          from public.inv_payments y where y.doc_id = d.id), '[]'::jsonb));
end $$;

-- ───────────────────────────── Overview and reports ─────────────────────────────
create or replace function public.inv_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v_from date := date_trunc('month', public.inv_today())::date;
begin
  return jsonb_build_object(
    'items', (select count(*) from public.inv_items where owner_id = me.id and not archived),
    'low', (select count(*) from public.inv_items where owner_id = me.id and not archived and reorder_level > 0 and qty <= reorder_level),
    'out', (select count(*) from public.inv_items where owner_id = me.id and not archived and qty <= 0),
    'stockValue', (select coalesce(round(sum(qty * coalesce(cost_rupees, 0)), 2), 0) from public.inv_items where owner_id = me.id and not archived),
    'noCost', (select count(*) from public.inv_items where owner_id = me.id and not archived and qty > 0 and cost_rupees is null),
    'salesMonth', (select coalesce(sum(total), 0) from public.inv_docs where owner_id = me.id and kind = 'sale' and status = 'final' and doc_date >= v_from),
    'billsMonth', (select count(*) from public.inv_docs where owner_id = me.id and kind = 'sale' and status = 'final' and doc_date >= v_from),
    'receivable', (select coalesce(sum(total - paid), 0) from public.inv_docs where owner_id = me.id and kind = 'sale' and status = 'final'),
    'payable', (select coalesce(sum(total - paid), 0) from public.inv_docs where owner_id = me.id and kind = 'purchase' and status = 'received'),
    'overdue', (select count(*) from public.inv_docs where owner_id = me.id and status in ('final', 'received') and total > paid and due_on < public.inv_today()),
    'onOrder', (select count(*) from public.inv_docs where owner_id = me.id and status = 'ordered'),
    -- Low items, with what is already on order and a quantity that brings them to twice the reorder level
    'lowItems', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'unit', x.unit, 'qty', x.qty, 'reorderLevel', x.reorder_level, 'onOrder', x.coming,
                            'suggest', greatest(ceil(x.reorder_level * 2 - greatest(x.qty, 0) - x.coming), 0)) order by x.qty / x.reorder_level, x.name)
                          from (select i.id, i.name, i.unit, i.qty, i.reorder_level,
                                  coalesce((select sum(l.qty) from public.inv_doc_lines l join public.inv_docs d on d.id = l.doc_id where l.item_id = i.id and d.status = 'ordered'), 0) as coming
                                from public.inv_items i where i.owner_id = me.id and not i.archived and i.reorder_level > 0 and i.qty <= i.reorder_level
                                order by i.qty / i.reorder_level, i.name limit 100) x), '[]'::jsonb),
    'recent', coalesce((select jsonb_agg(public.inv_doc_row(r::public.inv_docs) order by r.created_at desc) from (select * from public.inv_docs where owner_id = me.id order by created_at desc limit 6) r), '[]'::jsonb));
end $$;

-- Sales, profit, purchases and GST between two dates. Cancelled documents and orders that have not arrived are left out.
create or replace function public.inv_report(p_from date, p_to date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  if p_from is null or p_to is null or p_to < p_from then raise exception 'Check the dates.' using errcode = '22023'; end if;
  if p_to - p_from > 1100 then raise exception 'Choose up to three years.' using errcode = '22023'; end if;
  return (with d as (select * from public.inv_docs where owner_id = me.id and status in ('final', 'received') and doc_date between p_from and p_to),
       l as (select l.*, d.kind, d.inter_state from public.inv_doc_lines l join d on d.id = l.doc_id)
    select jsonb_build_object(
      'from', p_from, 'to', p_to,
      'sales', (select coalesce(sum(total), 0) from d where kind = 'sale'), 'bills', (select count(*) from d where kind = 'sale'),
      'salesBeforeTax', (select coalesce(sum(taxable), 0) from d where kind = 'sale'),
      'purchases', (select coalesce(sum(total), 0) from d where kind = 'purchase'), 'purchaseCount', (select count(*) from d where kind = 'purchase'),
      'received', (select coalesce(sum(paid), 0) from d where kind = 'sale'),
      -- Profit counts only lines whose cost was known when they were sold
      'profit', (select coalesce(sum(taxable - round(qty * unit_cost, 2)), 0) from l where kind = 'sale' and unit_cost is not null),
      'linesNoCost', (select count(*) from l where kind = 'sale' and unit_cost is null),
      'gst', coalesce((select jsonb_agg(jsonb_build_object('kind', g.kind, 'gstPct', g.gst_pct, 'taxable', g.taxable, 'cgst', g.half, 'sgst', g.half, 'igst', g.igst) order by g.kind desc, g.gst_pct)
                       from (select kind, gst_pct, sum(taxable) as taxable, coalesce(sum(tax) filter (where not inter_state), 0) / 2 as half, coalesce(sum(tax) filter (where inter_state), 0) as igst
                             from l where gst_pct > 0 group by kind, gst_pct) g), '[]'::jsonb),
      'top', coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'unit', x.unit, 'qty', x.qty, 'sales', x.sales, 'profit', x.profit) order by x.sales desc, x.name)
                       from (select coalesce(i.name, min(l.name)) as name, min(l.unit) as unit, sum(l.qty) as qty, sum(l.taxable) as sales,
                                    case when bool_and(l.unit_cost is not null) then sum(l.taxable - round(l.qty * l.unit_cost, 2)) end as profit
                             from l left join public.inv_items i on i.id = l.item_id where l.kind = 'sale' group by l.item_id, i.name order by sum(l.taxable) desc limit 50) x), '[]'::jsonb),
      -- In stock but not sold in these dates
      'notMoving', coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'unit', x.unit, 'qty', x.qty, 'value', x.value) order by x.value desc nulls last, x.name)
                             from (select i.name, i.unit, i.qty, round(i.qty * i.cost_rupees, 2) as value from public.inv_items i
                                   where i.owner_id = me.id and not i.archived and i.qty > 0 and i.id not in (select l.item_id from l where l.kind = 'sale' and l.item_id is not null)
                                   order by i.qty * coalesce(i.cost_rupees, 0) desc limit 50) x), '[]'::jsonb),
      'byMonth', coalesce((select jsonb_agg(jsonb_build_object('month', m.month, 'sales', m.sales, 'purchases', m.purchases) order by m.month)
                           from (select to_char(doc_date, 'YYYY-MM') as month, coalesce(sum(total) filter (where kind = 'sale'), 0) as sales, coalesce(sum(total) filter (where kind = 'purchase'), 0) as purchases
                                 from d group by 1) m), '[]'::jsonb)));
end $$;

-- ───────────────────────────── What View details says ─────────────────────────────
-- Filled only while it is still empty; the Superadmin can change it in Operations → Offerings
update public.catalog_items set details = jsonb_build_object(
    'intro', 'Know what you have, what is running low, who owes you and what you earned. Inventory opens straight from My Dashboard, on a phone or a computer.',
    'steps', jsonb_build_array('Add your items, one by one or from a sheet', 'Record purchases and the stock goes up', 'Make a bill and the stock comes down', 'See what is low, what is due and your profit'),
    'benefits', jsonb_build_array('Stock counts that follow every bill and purchase', 'Bills with GST that you can print or save as PDF', 'Money due from customers and to suppliers', 'Only your login can see it'))
where pillar = 'run' and key = 'inventory' and details = '{}'::jsonb;

-- ───────────────────────────── Grants ─────────────────────────────
do $$
declare f text;
begin
  foreach f in array array['inv_list(text,boolean)', 'inv_save_item(jsonb)', 'inv_archive_item(uuid,boolean)', 'inv_import_items(jsonb)', 'inv_moves_list(uuid)', 'inv_settings_get()',
    'inv_save_settings(jsonb)', 'inv_parties_list(boolean)', 'inv_save_party(jsonb)', 'inv_save_doc(jsonb)', 'inv_cancel_doc(uuid,text)', 'inv_add_payment(jsonb)',
    'inv_remove_payment(bigint)', 'inv_docs_list(jsonb)', 'inv_doc(uuid)', 'inv_overview()', 'inv_report(date,date)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  -- Helpers are only for the functions above
  foreach f in array array['inv_settings_of(uuid)', 'inv_next_ref(uuid,text,date)', 'inv_settings_json(public.inv_settings)', 'inv_doc_row(public.inv_docs)', 'inv_today()',
    'inv_num(jsonb,text,text,numeric,numeric)', 'inv_date(jsonb,text,text,date)', 'inv_gstin(jsonb)', 'inv_line_tax(numeric,numeric,numeric,numeric,boolean,boolean)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;
