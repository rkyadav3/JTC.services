-- Part 22 (v0.19, Rules R35): other platforms send data into the inventory over HTTP.
-- A business adds a platform (its website, shop app, accounting software) and gets a key for it. With that key the platform sends
-- items, stock changes, sales and purchases to /api/v1/..., which calls inv_api() below. Everything goes through the same functions
-- the Inventory page uses, as the business that owns the key, so the same rules hold and no other business can be reached.
-- Adds only: nothing that is already in the inventory changes.

-- ───────────────────────────── Tables ─────────────────────────────
-- The key itself is never stored, only its SHA-256. It is 244 random bits, so the hash can't be turned back.
create table if not exists public.inv_api_sources (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  key_hash text not null unique,
  key_hint text not null,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  key_made_at timestamptz not null default now(),
  last_used_at timestamptz,
  win_start timestamptz not null default now(),
  win_count int not null default 0
);
create unique index if not exists inv_api_sources_owner_name_idx on public.inv_api_sources (owner_id, lower(name));

-- The sender's own number for each sale, purchase or stock change, so the same one sent twice is saved once
create table if not exists public.inv_api_refs (
  source_id uuid not null references public.inv_api_sources (id) on delete cascade,
  kind text not null check (kind in ('stock', 'sales', 'purchases')),
  reference text not null,
  body_hash text not null,
  doc_id uuid references public.inv_docs (id) on delete set null,
  result jsonb not null,
  created_at timestamptz not null default now(),
  primary key (source_id, kind, reference)
);
create index if not exists inv_api_refs_doc_idx on public.inv_api_refs (doc_id) where doc_id is not null;

-- What arrived and whether it was saved, shown to the business. What was sent is not kept here, only the reference.
create table if not exists public.inv_api_log (
  id bigserial primary key,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  source_id uuid not null references public.inv_api_sources (id) on delete cascade,
  kind text not null,
  reference text not null default '',
  ok boolean not null,
  message text not null default '',
  doc_id uuid references public.inv_docs (id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists inv_api_log_owner_idx on public.inv_api_log (owner_id, id desc);
create index if not exists inv_api_log_source_idx on public.inv_api_log (source_id, id desc);
create index if not exists inv_api_log_doc_idx on public.inv_api_log (doc_id) where doc_id is not null;

-- No browser reads or writes these directly; the functions below are the only way in
do $$
declare t text;
begin
  foreach t in array array['inv_api_sources', 'inv_api_refs', 'inv_api_log'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
  end loop;
end $$;
revoke all on sequence public.inv_api_log_id_seq from public, anon, authenticated;

-- ───────────────────────────── The business's side: platforms and keys ─────────────────────────────
create or replace function public.inv_api_new_secret() returns text
language sql volatile set search_path = public as $$
  select 'jtc_' || replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
$$;
create or replace function public.inv_api_hash(p text) returns text
language sql immutable set search_path = public as $$ select encode(sha256(convert_to(p, 'UTF8')), 'hex') $$;

create or replace function public.inv_api_list() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  return jsonb_build_object(
    'platforms', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'hint', s.key_hint, 'active', s.active, 'lastUsedAt', s.last_used_at) order by s.active desc, lower(s.name))
                           from public.inv_api_sources s where s.owner_id = me.id), '[]'::jsonb),
    'log', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'platform', s.name, 'kind', l.kind, 'reference', l.reference, 'ok', l.ok, 'message', l.message, 'docId', l.doc_id, 'at', l.created_at) order by l.id desc)
                     from (select * from public.inv_api_log where owner_id = me.id order by id desc limit 50) l join public.inv_api_sources s on s.id = l.source_id), '[]'::jsonb));
end $$;

-- The answer is the only time the key is shown
create or replace function public.inv_api_add(p_name text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v_name text := left(trim(coalesce(p_name, '')), 60); v_key text := public.inv_api_new_secret(); v_id uuid;
begin
  if v_name = '' then raise exception 'Enter the platform''s name.' using errcode = '22023'; end if;
  if (select count(*) from public.inv_api_sources where owner_id = me.id) >= 20 then raise exception 'Up to 20 platforms.' using errcode = '22023'; end if;
  insert into public.inv_api_sources (owner_id, name, key_hash, key_hint) values (me.id, v_name, public.inv_api_hash(v_key), right(v_key, 4)) returning id into v_id;
  return jsonb_build_object('id', v_id, 'name', v_name, 'key', v_key);
exception when unique_violation then raise exception 'You already have a platform with that name.' using errcode = '23505';
end $$;

-- A new key for the same platform. The old key stops at once; what it already sent still counts as sent.
create or replace function public.inv_api_new_key(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v_key text := public.inv_api_new_secret(); v_name text;
begin
  update public.inv_api_sources set key_hash = public.inv_api_hash(v_key), key_hint = right(v_key, 4), key_made_at = now(), active = true
  where id = p_id and owner_id = me.id returning name into v_name;
  if v_name is null then raise exception 'That platform is not in your account.' using errcode = 'P0002'; end if;
  return jsonb_build_object('id', p_id, 'name', v_name, 'key', v_key);
end $$;

create or replace function public.inv_api_stop(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v uuid;
begin
  update public.inv_api_sources set active = false where id = p_id and owner_id = me.id returning id into v;
  if v is null then raise exception 'That platform is not in your account.' using errcode = 'P0002'; end if;
  return jsonb_build_object('id', v);
end $$;

-- ───────────────────────────── Reading what was sent ─────────────────────────────
-- A misspelt or unknown field is refused by name, so nothing is lost without anyone noticing
create or replace function public.inv_api_check(p jsonb, p_where text, p_plain text[], p_nested text[] default '{}') returns void
language plpgsql immutable set search_path = public as $$
declare k text; v jsonb;
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception '% must be a JSON object, like {"sku": "A1"}.', p_where using errcode = '22023'; end if;
  for k, v in select * from jsonb_each(p) loop
    if k = any (p_nested) then continue; end if;
    if not k = any (p_plain) then raise exception '% has an unknown field "%". It can have: %.', p_where, left(k, 40), array_to_string(p_plain || p_nested, ', ') using errcode = '22023'; end if;
    if jsonb_typeof(v) in ('object', 'array') then raise exception '%: "%" must be plain text or a number.', p_where, k using errcode = '22023'; end if;
  end loop;
end $$;

-- A date, or a date with a time such as 2027-01-02T20:30:00Z, as the day in India
create or replace function public.inv_api_day(p jsonb, p_key text) returns text
language plpgsql stable set search_path = public as $$
declare v text := trim(coalesce(p ->> p_key, ''));
begin
  if v ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}[T ][0-9]{2}:[0-9]{2}' then
    if v ~ '(Z|[+-][0-9]{2}:?[0-9]{2})$' then return ((v::timestamptz) at time zone 'Asia/Kolkata')::date::text; end if;
    return left(v, 10);
  end if;
  if v <> '' and v !~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2}$' then raise exception '"%" must be a date like 2027-01-31.', p_key using errcode = '22023'; end if;
  return v;
exception when datetime_field_overflow or invalid_datetime_format then raise exception '"%" must be a date like 2027-01-31.', p_key using errcode = '22023';
end $$;

create or replace function public.inv_api_item(p_owner uuid, p_line jsonb, p_where text) returns public.inv_items
language plpgsql stable security definer set search_path = public as $$
declare v_sku text := trim(coalesce(p_line ->> 'sku', '')); i public.inv_items;
begin
  if v_sku = '' then raise exception '%: "sku" is missing.', p_where using errcode = '22023'; end if;
  select * into i from public.inv_items where owner_id = p_owner and lower(sku) = lower(v_sku) and sku <> '';
  if i.id is null then raise exception '%: no item has the SKU "%". Send it to /items first.', p_where, left(v_sku, 60) using errcode = 'P0002'; end if;
  return i;
end $$;

-- A state by its GST code (08), name (Rajasthan) or short form (RJ)
create or replace function public.inv_api_state(p text) returns text
language plpgsql immutable set search_path = public as $$
declare v text := lower(regexp_replace(trim(replace(coalesce(p, ''), '&', 'and')), '\s+', ' ', 'g')); v_code text;
        m constant jsonb := '{"jammu and kashmir": "01", "jk": "01", "himachal pradesh": "02", "hp": "02", "punjab": "03", "pb": "03", "chandigarh": "04", "ch": "04", "uttarakhand": "05", "uk": "05", "ut": "05", "haryana": "06", "hr": "06", "delhi": "07", "dl": "07", "rajasthan": "08", "rj": "08", "uttar pradesh": "09", "up": "09", "bihar": "10", "br": "10", "sikkim": "11", "sk": "11", "arunachal pradesh": "12", "ar": "12", "nagaland": "13", "nl": "13", "manipur": "14", "mn": "14", "mizoram": "15", "mz": "15", "tripura": "16", "tr": "16", "meghalaya": "17", "ml": "17", "assam": "18", "as": "18", "west bengal": "19", "wb": "19", "jharkhand": "20", "jh": "20", "odisha": "21", "od": "21", "or": "21", "orissa": "21", "chhattisgarh": "22", "cg": "22", "ct": "22", "madhya pradesh": "23", "mp": "23", "gujarat": "24", "gj": "24", "dadra and nagar haveli and daman and diu": "26", "dn": "26", "dd": "26", "dh": "26", "maharashtra": "27", "mh": "27", "karnataka": "29", "ka": "29", "goa": "30", "ga": "30", "lakshadweep": "31", "ld": "31", "kerala": "32", "kl": "32", "tamil nadu": "33", "tn": "33", "puducherry": "34", "py": "34", "pondicherry": "34", "andaman and nicobar islands": "35", "an": "35", "telangana": "36", "ts": "36", "tg": "36", "andhra pradesh": "37", "ap": "37", "ladakh": "38", "la": "38", "other territory": "97"}';
begin
  if v = '' then return ''; end if;
  v_code := case when v ~ '^[0-9]{1,2}$' then lpad(v, 2, '0') else m ->> v end;
  if v_code is null or not exists (select 1 from jsonb_each_text(m) where value = v_code) then
    raise exception '"state" is not an Indian state: "%". Send its name, or its GST code such as 08.', left(p, 40) using errcode = '22023'; end if;
  return v_code;
end $$;

-- The customer or supplier that was named: the one already in the list, or a new one.
-- The same GSTIN is the same party; otherwise the same name, as long as the phone numbers don't differ.
create or replace function public.inv_api_party(p_owner uuid, p_kind text, p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid; v_gst text; v_name text := public.b2b_text(p, 'name', 160); v_phone text := right(regexp_replace(coalesce(p ->> 'phone', ''), '[^0-9]', '', 'g'), 10);
begin
  perform public.inv_api_check(p, '"' || p_kind || '"', array['name', 'phone', 'email', 'gstin', 'state', 'address']);
  v_gst := public.inv_gstin(p);
  if v_gst <> '' then
    select id into v from public.inv_parties where owner_id = p_owner and kind = p_kind and gstin = v_gst order by archived, created_at limit 1;
    if v is not null then return v; end if;
  end if;
  if v_name = '' then raise exception '"%" needs a name.', p_kind using errcode = '22023'; end if;
  select id into v from public.inv_parties
  where owner_id = p_owner and kind = p_kind and lower(name) = lower(v_name) and (v_gst = '' or gstin = '')
    and (v_phone = '' or phone = '' or right(regexp_replace(phone, '[^0-9]', '', 'g'), 10) = v_phone)
  order by archived, (v_phone <> '' and right(regexp_replace(phone, '[^0-9]', '', 'g'), 10) = v_phone) desc, created_at limit 1;
  if v is not null and v_gst = '' then return v; end if;
  return (public.inv_save_party(p || jsonb_build_object('kind', p_kind, 'state', public.inv_api_state(p ->> 'state'))) ->> 'id')::uuid;
end $$;

-- ───────────────────────────── What a platform can send ─────────────────────────────
-- Items: new ones are added; one whose SKU is already there gets the details that were sent and keeps its stock
create or replace function public.inv_api_items(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_rows jsonb; r jsonb; x jsonb; n int := 0; v_added int := 0; v_updated int := 0; v_err jsonb := '[]'::jsonb;
begin
  if jsonb_typeof(p) = 'object' and p ? 'items' then perform public.inv_api_check(p, 'The message', '{}', array['items']); v_rows := p -> 'items'; else v_rows := p; end if;
  if jsonb_typeof(v_rows) = 'object' then v_rows := jsonb_build_array(v_rows); end if;
  if jsonb_typeof(v_rows) is distinct from 'array' or jsonb_array_length(v_rows) = 0 then raise exception 'Send one item, or "items" with a list.' using errcode = '22023'; end if;
  if jsonb_array_length(v_rows) > 500 then raise exception 'Up to 500 items at a time.' using errcode = '22023'; end if;
  for r in select e from jsonb_array_elements(v_rows) e loop
    n := n + 1;
    begin
      perform public.inv_api_check(r, 'Item ' || n, array['sku', 'name', 'category', 'unit', 'qty', 'warn_at', 'cost', 'price', 'gst', 'hsn', 'place']);
      if trim(coalesce(r ->> 'sku', '')) = '' then raise exception '"sku" is missing.' using errcode = '22023'; end if;
      x := public.inv_import_items(jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('sku', r ->> 'sku', 'name', r ->> 'name', 'category', r ->> 'category', 'unit', r ->> 'unit', 'qty', r ->> 'qty',
        'reorderLevel', r ->> 'warn_at', 'costRupees', r ->> 'cost', 'priceRupees', r ->> 'price', 'gstPct', r ->> 'gst', 'hsn', r ->> 'hsn', 'location', r ->> 'place'))));
      if jsonb_array_length(x -> 'errors') > 0 then raise exception '%', x #>> '{errors,0,error}' using errcode = '22023'; end if;
      v_added := v_added + (x ->> 'added')::int; v_updated := v_updated + (x ->> 'updated')::int;
    exception when sqlstate '22023' or sqlstate 'P0002' or sqlstate '23505' then
      v_err := v_err || jsonb_build_object('row', n, 'sku', left(coalesce(case when jsonb_typeof(r) = 'object' then r ->> 'sku' end, ''), 60), 'message', sqlerrm);
    end;
  end loop;
  return jsonb_build_object('ok', v_added + v_updated > 0, 'added', v_added, 'updated', v_updated, 'refused', v_err);
end $$;

-- Stock in, out, or a count that replaces the number. One change, or "lines" with several that go in together or not at all.
create or replace function public.inv_api_stock(p_owner uuid, p jsonb, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_lines jsonb; l jsonb; i public.inv_items; n int := 0; v_type text; v_qty numeric; r jsonb; v_out jsonb := '[]'::jsonb; w text;
begin
  perform public.inv_api_check(p, 'The message', array['reference', 'note', 'sku', 'type', 'qty'], array['lines']);
  v_lines := case when p ? 'lines' then p -> 'lines' else jsonb_build_array(jsonb_build_object('sku', p -> 'sku', 'type', p -> 'type', 'qty', p -> 'qty')) end;
  if jsonb_typeof(v_lines) is distinct from 'array' or jsonb_array_length(v_lines) = 0 then raise exception '"lines" must be a list.' using errcode = '22023'; end if;
  if jsonb_array_length(v_lines) > 200 then raise exception 'Up to 200 lines at a time.' using errcode = '22023'; end if;
  for l in select e from jsonb_array_elements(v_lines) e loop
    n := n + 1; w := 'Line ' || n;
    perform public.inv_api_check(l, w, array['sku', 'type', 'qty']);
    i := public.inv_api_item(p_owner, l, w);
    v_type := lower(trim(coalesce(l ->> 'type', '')));
    if v_type not in ('in', 'out', 'count') then raise exception '%: "type" must be in, out or count.', w using errcode = '22023'; end if;
    v_qty := round(public.inv_num(l, 'qty', w || ': qty', 9999999999), 3);
    if v_qty is null then raise exception '%: "qty" is missing.', w using errcode = '22023'; end if;
    begin r := public.inv_move(i.id, case v_type when 'count' then 'adjust' else v_type end, v_qty, p_note);
    exception when sqlstate '22023' then raise exception '% (%): %', w, i.sku, sqlerrm using errcode = '22023'; end;
    v_out := v_out || jsonb_build_object('sku', i.sku, 'in_stock', trim_scale((r ->> 'qty')::numeric));
  end loop;
  return jsonb_build_object('ok', true, 'lines', v_out);
end $$;

-- A sale makes a bill and a purchase brings stock in, exactly as on the page
create or replace function public.inv_api_doc(p_owner uuid, p_kind text, p jsonb, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_party_key text := case p_kind when 'sale' then 'customer' else 'supplier' end; v_lines jsonb := '[]'::jsonb; l jsonb; i public.inv_items; n int := 0; v_price text; w text;
        v_doc jsonb; v_id uuid; d public.inv_docs; v_paid numeric; v_incl text := lower(trim(coalesce(p ->> 'prices_include_gst', '')));
begin
  perform public.inv_api_check(p, 'The message', array['reference', 'date', 'due_date', 'prices_include_gst', 'paid', 'method', 'note'] || case p_kind when 'sale' then '{}'::text[] else array['status', 'bill_number'] end, array[v_party_key, 'lines']);
  if jsonb_typeof(p -> 'lines') is distinct from 'array' or jsonb_array_length(p -> 'lines') = 0 then raise exception '"lines" must be a list with at least one item.' using errcode = '22023'; end if;
  if jsonb_array_length(p -> 'lines') > 200 then raise exception 'Up to 200 lines at a time.' using errcode = '22023'; end if;
  if v_incl not in ('', 'true', 'false') then raise exception '"prices_include_gst" must be true or false.' using errcode = '22023'; end if;
  for l in select e from jsonb_array_elements(p -> 'lines') e loop
    n := n + 1; w := 'Line ' || n;
    perform public.inv_api_check(l, w, array['sku', 'qty', 'price', 'discount', 'gst']);
    i := public.inv_api_item(p_owner, l, w);
    v_price := nullif(trim(coalesce(l ->> 'price', '')), '');
    if v_price is null and p_kind = 'sale' then v_price := i.price_rupees::text; end if;
    if v_price is null then raise exception '% (%): "price" is missing.', w, i.sku using errcode = '22023'; end if;
    v_lines := v_lines || jsonb_strip_nulls(jsonb_build_object('itemId', i.id, 'qty', l ->> 'qty', 'rate', v_price, 'discountPct', l ->> 'discount', 'gstPct', l ->> 'gst'));
  end loop;
  v_paid := round(public.inv_num(p, 'paid', '"paid"', 9999999999999, 0), 2);
  v_doc := jsonb_build_object('kind', p_kind, 'lines', v_lines, 'date', public.inv_api_day(p, 'date'), 'dueOn', public.inv_api_day(p, 'due_date'), 'note', p_note);
  if v_incl <> '' then v_doc := v_doc || jsonb_build_object('taxInclusive', v_incl::boolean); end if;
  if p_kind = 'purchase' then v_doc := v_doc || jsonb_build_object('status', lower(trim(coalesce(p ->> 'status', 'received'))), 'supplierBillNo', p ->> 'bill_number'); end if;
  if jsonb_typeof(coalesce(p -> v_party_key, 'null'::jsonb)) <> 'null' then
    v_doc := v_doc || jsonb_build_object('partyId', public.inv_api_party(p_owner, v_party_key, p -> v_party_key));
  elsif p_kind = 'purchase' then raise exception '"supplier" is missing.' using errcode = '22023'; end if;
  v_id := (public.inv_save_doc(v_doc) ->> 'id')::uuid;
  select * into d from public.inv_docs where id = v_id;
  if v_paid > 0 then
    -- Totals are rounded to the rupee, so an amount within a rupee of the total is the whole total
    if abs(v_paid - d.total) < 1 then v_paid := d.total; end if;
    if v_paid > d.total then raise exception '"paid" is ₹% but the items come to ₹%. Leave delivery and other charges out.', trim_scale(v_paid), trim_scale(d.total) using errcode = '22023'; end if;
    perform public.inv_add_payment(jsonb_build_object('docId', d.id, 'amount', v_paid::text, 'method', coalesce(nullif(lower(trim(coalesce(p ->> 'method', ''))), ''), 'other'), 'paidOn', d.doc_date));
  end if;
  return jsonb_build_object('docId', d.id);
end $$;

create or replace function public.inv_api_doc_answer(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('ok', true, 'number', ref, 'status', case when kind = 'sale' and status = 'final' then 'saved' else status end, 'total', total, 'paid', paid,
                            'due', case when status in ('final', 'received') then total - paid else 0 end) from public.inv_docs where id = p_id
$$;

-- ───────────────────────────── The one way in ─────────────────────────────
-- Called by api/inventory.js with the key the platform sent. Always answers {status, body}; a refusal is an answer too, so it can be
-- noted for the business to see. Anyone may call it, and without a working key it does nothing.
create or replace function public.inv_api(p_key text, p_what text, p_body jsonb default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.inv_api_sources; v_ref text := ''; v_res jsonb; v_doc uuid; v_hash text; old public.inv_api_refs; v_msg text; v_code int; v_err text; v_note text;
        c1 text := current_setting('request.jwt.claims', true); c2 text := current_setting('request.jwt.claim.sub', true); v_log bigint;
begin
  if coalesce(p_key, '') !~ '^jtc_[0-9a-f]{64}$' then return jsonb_build_object('status', 401, 'body', jsonb_build_object('ok', false, 'error', 'bad_key', 'message', 'This key does not work. Check it, or make a new one in Inventory, Connect.')); end if;
  update public.inv_api_sources set last_used_at = now(), win_count = case when win_start < now() - interval '1 minute' then 1 else win_count + 1 end,
    win_start = case when win_start < now() - interval '1 minute' then now() else win_start end
  where key_hash = public.inv_api_hash(p_key) and active returning * into s;
  if s.id is null then return jsonb_build_object('status', 401, 'body', jsonb_build_object('ok', false, 'error', 'bad_key', 'message', 'This key does not work. Check it, or make a new one in Inventory, Connect.')); end if;
  if s.win_count > 120 then return jsonb_build_object('status', 429, 'body', jsonb_build_object('ok', false, 'error', 'too_many', 'message', 'Up to 120 messages a minute. Wait a minute and send it again.')); end if;

  if coalesce(p_what, '') not in ('check', 'items', 'stock', 'sales', 'purchases') then
    return jsonb_build_object('status', 404, 'body', jsonb_build_object('ok', false, 'error', 'not_found', 'message', 'Send to /items, /stock, /sales or /purchases.')); end if;

  -- From here on, act as the business that owns the key
  perform set_config('request.jwt.claim.sub', s.owner_id::text, true);
  perform set_config('request.jwt.claims', jsonb_build_object('sub', s.owner_id, 'role', 'authenticated')::text, true);
  begin
    perform public.tools_me();
    if p_what = 'check' then
      v_res := jsonb_build_object('ok', true, 'business', (public.inv_settings_of(s.owner_id)).bill_name, 'platform', s.name);
    elsif p_what = 'items' then
      perform pg_advisory_xact_lock(hashtextextended('inv:' || s.owner_id::text, 0));
      v_res := public.inv_api_items(p_body);
      v_msg := (v_res ->> 'added') || ' added, ' || (v_res ->> 'updated') || ' updated' || case when jsonb_array_length(v_res -> 'refused') > 0
        then ', ' || jsonb_array_length(v_res -> 'refused') || ' refused. Item ' || (v_res #>> '{refused,0,row}') || ': ' || (v_res #>> '{refused,0,message}') else '' end;
    else
      if jsonb_typeof(p_body) is distinct from 'object' then raise exception 'The message must be a JSON object.' using errcode = '22023'; end if;
      v_ref := trim(coalesce(case when jsonb_typeof(p_body -> 'reference') in ('string', 'number') then p_body ->> 'reference' end, ''));
      if v_ref = '' then raise exception '"reference" is missing. Send your own number for this, such as the order number, so it is never saved twice.' using errcode = '22023'; end if;
      if char_length(v_ref) > 80 then v_ref := left(v_ref, 80); raise exception '"reference" can be up to 80 characters.' using errcode = '22023'; end if;
      v_hash := public.inv_api_hash(p_body::text);
      perform pg_advisory_xact_lock(hashtextextended('inv:' || s.owner_id::text, 0));
      select * into old from public.inv_api_refs where source_id = s.id and kind = p_what and reference = v_ref;
      if old.source_id is not null then
        if old.body_hash <> v_hash then
          perform set_config('request.jwt.claims', coalesce(c1, ''), true); perform set_config('request.jwt.claim.sub', coalesce(c2, ''), true);
          insert into public.inv_api_log (owner_id, source_id, kind, reference, ok, message, doc_id) values (s.owner_id, s.id, p_what, v_ref, false, 'This reference was already saved with other details, so nothing changed.', old.doc_id);
          return jsonb_build_object('status', 409, 'body', jsonb_build_object('ok', false, 'error', 'already_saved', 'message', 'This reference was already saved with other details, so nothing changed. Use a new reference for a new one.', 'reference', v_ref));
        end if;
        v_res := case when old.doc_id is null then old.result else public.inv_api_doc_answer(old.doc_id) end || jsonb_build_object('reference', v_ref, 'repeated', true);
        perform set_config('request.jwt.claims', coalesce(c1, ''), true); perform set_config('request.jwt.claim.sub', coalesce(c2, ''), true);
        return jsonb_build_object('status', 200, 'body', v_res);
      end if;
      v_note := left(s.name || ' ' || v_ref || case when public.b2b_text(p_body, 'note', 500) <> '' then '. ' || public.b2b_text(p_body, 'note', 500) else '' end, 600);
      if p_what = 'stock' then
        v_res := public.inv_api_stock(s.owner_id, p_body, v_note);
        v_msg := (select string_agg(x ->> 'sku' || ': ' || (x ->> 'in_stock') || ' in stock', ', ') from (select x from jsonb_array_elements(v_res -> 'lines') x limit 3) t)
          || case when jsonb_array_length(v_res -> 'lines') > 3 then ' and ' || (jsonb_array_length(v_res -> 'lines') - 3) || ' more' else '' end;
      else
        v_doc := (public.inv_api_doc(s.owner_id, case p_what when 'sales' then 'sale' else 'purchase' end, p_body, v_note) ->> 'docId')::uuid;
        v_res := public.inv_api_doc_answer(v_doc);
        v_msg := (v_res ->> 'number') || ', ₹' || trim_scale((v_res ->> 'total')::numeric);
      end if;
      v_res := v_res || jsonb_build_object('reference', v_ref, 'repeated', false);
      insert into public.inv_api_refs (source_id, kind, reference, body_hash, doc_id, result) values (s.id, p_what, v_ref, v_hash, v_doc, v_res);
    end if;
    v_code := case when (v_res ->> 'ok')::boolean then 200 else 422 end;
    if v_code = 422 then v_res := v_res || jsonb_build_object('error', 'not_saved', 'message', v_res #>> '{refused,0,message}'); end if;
  exception
    when sqlstate '22023' or sqlstate 'P0002' or sqlstate '23505' then v_code := 422; v_err := 'not_saved'; v_msg := sqlerrm; v_doc := null;
    when sqlstate '40001' or sqlstate '40P01' or sqlstate '55P03' then v_code := 503; v_err := 'busy'; v_msg := 'Busy just now. Send it again in a minute.'; v_doc := null;
    when sqlstate '42501' or sqlstate '28000' then v_code := 403; v_err := 'not_allowed'; v_msg := 'This business''s account is not active.'; v_doc := null;
    when others then raise warning 'inv_api %: % %', p_what, sqlstate, sqlerrm; v_code := 500; v_err := 'server_error'; v_msg := 'Something went wrong on our side. Nothing was saved.'; v_doc := null;
  end;
  perform set_config('request.jwt.claims', coalesce(c1, ''), true); perform set_config('request.jwt.claim.sub', coalesce(c2, ''), true);
  if v_err is not null then v_res := jsonb_build_object('ok', false, 'error', v_err, 'message', v_msg) || case when v_ref <> '' then jsonb_build_object('reference', v_ref) else '{}'::jsonb end; end if;
  if p_what <> 'check' then
    insert into public.inv_api_log (owner_id, source_id, kind, reference, ok, message, doc_id) values (s.owner_id, s.id, p_what, v_ref, v_code = 200, left(coalesce(v_msg, ''), 400), v_doc) returning id into v_log;
    -- The newest 1,000 notes of each platform are enough
    if v_log % 50 = 0 then delete from public.inv_api_log where source_id = s.id and id < (select id from public.inv_api_log where source_id = s.id order by id desc offset 999 limit 1); end if;
  end if;
  return jsonb_build_object('status', v_code, 'body', v_res);
end $$;

-- ───────────────────────────── Grants ─────────────────────────────
do $$
declare f text;
begin
  foreach f in array array['inv_api_list()', 'inv_api_add(text)', 'inv_api_new_key(uuid)', 'inv_api_stop(uuid)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  foreach f in array array['inv_api_new_secret()', 'inv_api_hash(text)', 'inv_api_check(jsonb,text,text[],text[])', 'inv_api_day(jsonb,text)', 'inv_api_state(text)', 'inv_api_item(uuid,jsonb,text)', 'inv_api_party(uuid,text,jsonb)',
    'inv_api_items(jsonb)', 'inv_api_stock(uuid,jsonb,text)', 'inv_api_doc(uuid,text,jsonb,text)', 'inv_api_doc_answer(uuid)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
  -- The platforms come in without a login; their key is checked inside
  revoke execute on function public.inv_api(text, text, jsonb) from public, authenticated;
  grant execute on function public.inv_api(text, text, jsonb) to anon;
end $$;
