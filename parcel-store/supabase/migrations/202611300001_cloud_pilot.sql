-- Initial cloud pilot. No migration of demo data. Apply only to a new dedicated database.
begin;
create schema sam_private;
revoke all on schema sam_private from public, anon, authenticated;
grant usage on schema sam_private to authenticated;
create table sam_private.staff (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null check(role in ('admin','procurement'))
);
alter table sam_private.staff enable row level security;
revoke all on sam_private.staff from public, anon, authenticated;
create function sam_private.is_admin() returns boolean
language sql stable security definer set search_path = ''
as $$ select exists(select 1 from sam_private.staff where user_id=(select auth.uid()) and role='admin') $$;
revoke all on function sam_private.is_admin() from public, anon, authenticated;
grant execute on function sam_private.is_admin() to authenticated;
create table public.sam_profiles (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  display_name text not null default '' check(char_length(display_name)<=100),
  city text not null default '' check(char_length(city)<=100),
  contact text not null default '' check(char_length(contact)<=120),
  created_at timestamptz not null default now()
);
create table public.sam_products (
  sku text primary key check(sku ~ '^[a-z0-9_-]{1,40}$'),
  name text not null check(char_length(name) between 1 and 160),
  category text not null check(char_length(category) between 1 and 80),
  size_label text not null default '',
  visible boolean not null default false,
  verified boolean not null default false,
  gross_grams integer check(gross_grams between 1 and 30000),
  price_kopecks bigint check(price_kopecks between 1 and 100000000),
  cold_chain_required boolean not null default false,
  check(not verified or (gross_grams is not null and price_kopecks is not null))
);
create table public.sam_parcels (
  id uuid primary key default gen_random_uuid(),
  label text not null check(char_length(label) between 1 and 100),
  status text not null default 'planning' check(status in ('planning','collecting','purchased','sent','arrived','closed')),
  capacity_grams integer not null check(capacity_grams>0),
  track_number text,
  eta_from date,
  eta_to date,
  check(eta_from is null or eta_to is null or eta_from<=eta_to)
);
create table public.sam_orders (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete restrict,
  request_id uuid not null,
  parcel_id uuid references public.sam_parcels(id),
  status text not null default 'requested' check(status in ('requested','quoted','confirmed','paid','cancelled','fulfilled')),
  note text not null default '' check(char_length(note)<=1000),
  quote_kopecks bigint check(quote_kopecks between 0 and 10000000000),
  created_at timestamptz not null default now(),
  unique(owner_id,request_id)
);
create table public.sam_order_items (
  order_id uuid not null references public.sam_orders(id) on delete cascade,
  sku text not null references public.sam_products(sku),
  quantity integer not null check(quantity between 1 and 99),
  name_snapshot text not null,
  price_snapshot_kopecks bigint check(price_snapshot_kopecks>0),
  weight_snapshot_grams integer check(weight_snapshot_grams>0),
  primary key(order_id,sku)
);
create index sam_orders_owner on public.sam_orders(owner_id,created_at desc);
create index sam_orders_parcel on public.sam_orders(parcel_id);
create table public.sam_communities (
  id text primary key,
  name text not null,
  url text not null check(url ~ '^https://t[.]me/[A-Za-z0-9_]+$'),
  review_status text not null default 'unverified' check(review_status in ('unverified','declined','approved','expired')),
  free_confirmed boolean not null default false,
  approval_expires_at timestamptz,
  check(review_status<>'approved' or (free_confirmed and approval_expires_at is not null))
);
create table public.sam_publication_log (
  id uuid primary key default gen_random_uuid(),
  community_id text not null references public.sam_communities(id),
  campaign text not null,
  state text not null check(state in ('queued','attempted','sent','needs_review','cancelled')),
  scheduled_at timestamptz not null,
  sent_at timestamptz,
  message_id bigint,
  unique(community_id,campaign,scheduled_at)
);
-- Explicit grants: no client writes to orders, items or publication log.
alter table public.sam_profiles enable row level security;
alter table public.sam_products enable row level security;
alter table public.sam_parcels enable row level security;
alter table public.sam_orders enable row level security;
alter table public.sam_order_items enable row level security;
alter table public.sam_communities enable row level security;
alter table public.sam_publication_log enable row level security;
revoke all on public.sam_profiles,public.sam_products,public.sam_parcels,public.sam_orders,public.sam_order_items,public.sam_communities,public.sam_publication_log from public,anon,authenticated;
grant select on public.sam_products to anon,authenticated;
grant select on public.sam_profiles,public.sam_parcels,public.sam_orders,public.sam_order_items,public.sam_communities,public.sam_publication_log to authenticated;
grant insert(display_name,city,contact),update(display_name,city,contact) on public.sam_profiles to authenticated;
grant insert,update on public.sam_products,public.sam_parcels,public.sam_communities to authenticated;
create policy profile_read on public.sam_profiles for select to authenticated using(user_id=(select auth.uid()) or (select sam_private.is_admin()));
create policy profile_create on public.sam_profiles for insert to authenticated with check(user_id=(select auth.uid()));
create policy profile_update on public.sam_profiles for update to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
create policy product_public on public.sam_products for select to anon,authenticated using(visible);
create policy product_admin_read on public.sam_products for select to authenticated using((select sam_private.is_admin()));
create policy product_admin_insert on public.sam_products for insert to authenticated with check((select sam_private.is_admin()));
create policy product_admin_update on public.sam_products for update to authenticated using((select sam_private.is_admin())) with check((select sam_private.is_admin()));
create policy order_read on public.sam_orders for select to authenticated using(owner_id=(select auth.uid()) or (select sam_private.is_admin()));
create policy item_read on public.sam_order_items for select to authenticated using(exists(select 1 from public.sam_orders o where o.id=order_id));
create policy parcel_read on public.sam_parcels for select to authenticated using((select sam_private.is_admin()) or exists(select 1 from public.sam_orders o where o.parcel_id=sam_parcels.id and o.owner_id=(select auth.uid())));
create policy parcel_admin_insert on public.sam_parcels for insert to authenticated with check((select sam_private.is_admin()));
create policy parcel_admin_update on public.sam_parcels for update to authenticated using((select sam_private.is_admin())) with check((select sam_private.is_admin()));
create policy community_admin_read on public.sam_communities for select to authenticated using((select sam_private.is_admin()));
create policy community_admin_insert on public.sam_communities for insert to authenticated with check((select sam_private.is_admin()));
create policy community_admin_update on public.sam_communities for update to authenticated using((select sam_private.is_admin())) with check((select sam_private.is_admin()));
create policy publication_admin_read on public.sam_publication_log for select to authenticated using((select sam_private.is_admin()));
-- Role is assigned by a trusted operator using SQL, never by user metadata.
create function public.sam_my_role() returns text language sql stable security invoker set search_path=''
as $$ select case when sam_private.is_admin() then 'admin' else 'customer' end $$;
revoke all on function public.sam_my_role() from public,anon,authenticated;
grant execute on function public.sam_my_role() to authenticated;
-- All request prices/weights are read server-side. A request is not a confirmed reservation or payment.
-- Client retry uses the same request UUID. Duplicate requests are rejected if the key is reused.
create function public.sam_submit_request(p_request_id uuid,p_items jsonb,p_note text default '') returns uuid
language plpgsql security definer set search_path='' as $$
declare uid uuid := auth.uid(); oid uuid; entry record; product public.sam_products%rowtype;
begin
 if uid is null or p_request_id is null then raise exception 'Authentication required'; end if;
 if p_note is null or char_length(p_note)>1000 then raise exception 'Invalid note'; end if;
 if p_items is null or jsonb_typeof(p_items)<>'object' then raise exception 'Invalid items'; end if;
 if (select count(*) from jsonb_object_keys(p_items)) not between 1 and 30 then raise exception 'Invalid items'; end if;
 -- serialize per buyer to bound request creation and avoid a race on rate limits
 perform pg_advisory_xact_lock(hashtextextended(uid::text,0));
 select id into oid from public.sam_orders where owner_id=uid and request_id=p_request_id;
 if found then
   if not exists(select 1 from public.sam_orders o where o.id=oid and o.note=p_note)
     or (select jsonb_object_agg(i.sku,i.quantity) from public.sam_order_items i where i.order_id=oid) is distinct from p_items
   then raise exception 'Request key conflict'; end if;
   return oid;
 end if;
 if (select count(*) from public.sam_orders where owner_id=uid and created_at>now()-interval '1 hour')>=10 then raise exception 'Request limit exceeded'; end if;
 insert into public.sam_orders(owner_id,request_id,note) values(uid,p_request_id,p_note) returning id into oid;
 for entry in select key,value from jsonb_each(p_items) loop
   if jsonb_typeof(entry.value)<>'number' or (entry.value::text)!~'^[1-9][0-9]?$' then raise exception 'Invalid quantity'; end if;
   select * into product from public.sam_products where sku=entry.key and visible;
   if not found then raise exception 'Product unavailable'; end if;
   insert into public.sam_order_items(order_id,sku,quantity,name_snapshot,price_snapshot_kopecks,weight_snapshot_grams)
    values(oid,product.sku,entry.value::text::integer,product.name,
    case when product.verified then product.price_kopecks end,
    case when product.verified then product.gross_grams end);
 end loop;
 return oid;
end $$;
revoke all on function public.sam_submit_request(uuid,jsonb,text) from public,anon,authenticated;
grant execute on function public.sam_submit_request(uuid,jsonb,text) to authenticated;
-- Catalog and requests deliberately remain disabled until compliance and prices are reviewed.
create table sam_private.settings(singleton boolean primary key default true check(singleton),accept_requests boolean not null default false);
insert into sam_private.settings(singleton) values(true);
alter table sam_private.settings enable row level security;
revoke all on sam_private.settings from public,anon,authenticated;
-- enforce the deployment gate at the database boundary, not in the browser.
create function sam_private.check_request_gate() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from sam_private.settings where singleton and accept_requests) then raise exception 'Requests disabled'; end if;
 return new;
end $$;
revoke all on function sam_private.check_request_gate() from public,anon,authenticated;
create trigger sam_request_gate before insert on public.sam_orders for each row execute function sam_private.check_request_gate();
commit;
