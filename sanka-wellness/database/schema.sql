-- Sanka Wellness: dedicated Supabase project only. Apply once in SQL editor.
begin;
create table public.sanka_admins (
 user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.sanka_admins enable row level security;
revoke all on public.sanka_admins from anon, authenticated;
grant select on public.sanka_admins to authenticated;
create policy sanka_admin_self on public.sanka_admins for select to authenticated using (user_id = (select auth.uid()));

create table public.sanka_treatments (
 id text primary key,
 category text not null check (category in ('body','ritual','focus')),
 en text not null, ru text not null, si text not null, ta text not null
);
create table public.sanka_rates (
 treatment_id text references public.sanka_treatments(id) on delete restrict,
 tariff smallint not null check (tariff in (0,1)),
 minutes integer not null check (minutes between 15 and 300),
 price_lkr integer not null check (price_lkr between 1 and 10000000),
 primary key(treatment_id,tariff,minutes)
);
create table public.sanka_products (
 id uuid primary key default gen_random_uuid(),
 en text not null check (length(en) between 1 and 100),
 ru text not null check (length(ru) between 1 and 100),
 si text not null default '', ta text not null default '',
 price_lkr integer check (price_lkr between 1 and 10000000),
 stock integer check (stock >= 0),
 state text not null default 'proposal' check (state in ('proposal','active','hidden')),
 check (state <> 'active' or (price_lkr is not null and stock is not null))
);
create table public.sanka_requests (
 id uuid primary key default gen_random_uuid(),
 created_at timestamptz not null default now(),
 kind text not null check (kind in ('service','product')),
 treatment_id text,
 tariff smallint,
 minutes integer,
 product_id uuid references public.sanka_products(id) on delete restrict,
 requested_date date not null,
 requested_time time,
 quantity integer not null default 1 check (quantity between 1 and 99),
 customer_name text not null check (length(customer_name) between 1 and 80),
 contact text not null check (length(contact) between 5 and 120),
 language text not null check (language in ('en','ru','si','ta')),
 status text not null default 'new' check (status in ('new','confirmed','completed','cancelled')),
 item_name text not null default '',
 unit_lkr integer not null default 0 check (unit_lkr >= 0),
 total_lkr bigint generated always as (quantity::bigint * unit_lkr) stored,
 foreign key(treatment_id,tariff,minutes) references public.sanka_rates(treatment_id,tariff,minutes),
 check ((kind='service' and treatment_id is not null and tariff is not null and minutes is not null and requested_time is not null and product_id is null and quantity=1)
 or (kind='product' and product_id is not null and treatment_id is null and tariff is null and minutes is null and requested_time is null))
);
create index sanka_requests_created_idx on public.sanka_requests(created_at desc);
create index sanka_requests_date_idx on public.sanka_requests(requested_date);
create index sanka_requests_product_idx on public.sanka_requests(product_id);
create index sanka_requests_rate_idx on public.sanka_requests(treatment_id,tariff,minutes);

create function public.sanka_quote_request() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if new.requested_date < (now() at time zone 'Asia/Colombo')::date or new.requested_date > (now() at time zone 'Asia/Colombo')::date + 180 then raise exception 'Invalid request date'; end if;
 if new.kind='service' then
  select r.price_lkr,t.en into new.unit_lkr,new.item_name from public.sanka_rates r join public.sanka_treatments t on t.id=r.treatment_id where r.treatment_id=new.treatment_id and r.tariff=new.tariff and r.minutes=new.minutes;
 else
  select p.price_lkr,p.en into new.unit_lkr,new.item_name from public.sanka_products p where p.id=new.product_id and p.state='active' and p.stock>=new.quantity;
 end if;
 if new.unit_lkr is null or new.item_name is null then raise exception 'Unavailable item'; end if;
 new.status='new';
 return new;
end $$;
revoke execute on function public.sanka_quote_request() from public, anon, authenticated;
create trigger sanka_quote_before_insert before insert on public.sanka_requests for each row execute function public.sanka_quote_request();

alter table public.sanka_treatments enable row level security;
alter table public.sanka_rates enable row level security;
alter table public.sanka_products enable row level security;
alter table public.sanka_requests enable row level security;
revoke all on public.sanka_treatments,public.sanka_rates,public.sanka_products,public.sanka_requests from anon,authenticated;
grant select on public.sanka_treatments,public.sanka_rates,public.sanka_products to anon,authenticated;
grant update(price_lkr) on public.sanka_rates to authenticated;
grant insert,update,delete on public.sanka_products to authenticated;
grant insert(kind,treatment_id,tariff,minutes,product_id,requested_date,requested_time,quantity,customer_name,contact,language) on public.sanka_requests to anon,authenticated;
grant select on public.sanka_requests to authenticated;
grant update(status) on public.sanka_requests to authenticated;
create policy sanka_treatments_read on public.sanka_treatments for select to anon,authenticated using(true);
create policy sanka_rates_read on public.sanka_rates for select to anon,authenticated using(true);
create policy sanka_rates_edit on public.sanka_rates for update to authenticated using(exists(select 1 from public.sanka_admins where user_id=(select auth.uid()))) with check(exists(select 1 from public.sanka_admins where user_id=(select auth.uid())));
create policy sanka_products_read on public.sanka_products for select to anon,authenticated using(state in ('proposal','active'));
create policy sanka_products_admin_read on public.sanka_products for select to authenticated using(exists(select 1 from public.sanka_admins where user_id=(select auth.uid())));
create policy sanka_products_admin_insert on public.sanka_products for insert to authenticated with check(exists(select 1 from public.sanka_admins where user_id=(select auth.uid())));
create policy sanka_products_admin_update on public.sanka_products for update to authenticated using(exists(select 1 from public.sanka_admins where user_id=(select auth.uid()))) with check(exists(select 1 from public.sanka_admins where user_id=(select auth.uid())));
create policy sanka_products_admin_delete on public.sanka_products for delete to authenticated using(exists(select 1 from public.sanka_admins where user_id=(select auth.uid())));
create policy sanka_requests_submit on public.sanka_requests for insert to anon,authenticated with check(status='new');
create policy sanka_requests_admin_read on public.sanka_requests for select to authenticated using(exists(select 1 from public.sanka_admins where user_id=(select auth.uid())));
create policy sanka_requests_admin_status on public.sanka_requests for update to authenticated using(exists(select 1 from public.sanka_admins where user_id=(select auth.uid()))) with check(exists(select 1 from public.sanka_admins where user_id=(select auth.uid())));

insert into public.sanka_treatments(id,category,en,ru,si,ta) values
('relax','body','Relaxing full body massage','Расслабляющий массаж всего тела','සම්පූර්ණ ශරීර සැහැල්ලු සම්බාහනය','முழு உடல் தளர்வு மசாஜ்'),
('deep','body','Deep tissue massage','Массаж глубоких тканей','ගැඹුරු පටක සම්බාහනය','ஆழமான திசு மசாஜ்'),
('aroma','body','Aroma full body massage','Аромамассаж всего тела','සුවඳ තෙල් සමඟ ශරීර සම්බාහනය','நறுமண எண்ணெய் முழு உடல் மசாஜ்'),
('hot','body','Hot oil massage','Массаж горячим маслом','උණුසුම් තෙල් සම්බාහනය','சூடான எண்ணெய் மசாஜ்'),
('scrub','ritual','Full body scrub','Скраб всего тела','සම්පූර්ණ ශරීර ස්ක්‍රබ්','முழு உடல் ஸ்க்ரப்'),
('combo','ritual','Full body scrub & massage','Скраб и массаж всего тела','ශරීර ස්ක්‍රබ් සහ සම්බාහනය','முழு உடல் ஸ்க்ரப் மற்றும் மசாஜ்'),
('aloe','ritual','Full body scrub & aloe vera massage','Скраб и массаж с алоэ вера','ශරීර ස්ක්‍රබ් සහ කෝමාරිකා සම්බාහනය','முழு உடல் ஸ்க்ரப் மற்றும் கற்றாழை மசாஜ்'),
('back','focus','Neck, shoulder & back massage','Массаж шеи, плеч и спины','බෙල්ල, උරහිස් සහ පිට සම්බාහනය','கழுத்து, தோள்பட்டை மற்றும் முதுகு மசாஜ்'),
('foot','focus','Leg & foot massage','Массаж ног и стоп','කකුල් සහ පාද සම්බාහනය','கால் மற்றும் பாத மசாஜ்'),
('foot-scrub','focus','Foot scrub & massage','Скраб и массаж ног','පාද ස්ක්‍රබ් සහ සම්බාහනය','பாத ஸ்க்ரப் மற்றும் மசாஜ்'),
('head','focus','Head massage','Массаж головы','හිස සම්බාහනය','தலை மசாஜ்'),
('face','focus','Face massage','Массаж лица','මුහුණ සම්බාහනය','முக மசாஜ்');
insert into public.sanka_rates(treatment_id,tariff,minutes,price_lkr) values
('relax',0,60,4000),
('relax',0,90,5500),
('relax',0,120,7000),
('relax',1,60,4900),
('relax',1,90,5900),
('relax',1,120,8500),
('deep',0,60,4500),
('deep',0,90,6000),
('deep',0,120,8000),
('deep',1,60,5500),
('deep',1,90,7000),
('deep',1,120,9000),
('aroma',1,60,3900),
('aroma',1,90,5900),
('aroma',1,120,6900),
('hot',1,60,6900),
('hot',1,90,7900),
('hot',1,120,9900),
('scrub',0,90,6000),
('scrub',1,60,6000),
('combo',0,120,10000),
('combo',1,120,12900),
('aloe',0,120,10000),
('back',0,45,3500),
('back',1,30,2900),
('back',1,45,3900),
('back',1,60,4400),
('foot',0,30,2500),
('foot',0,60,3500),
('foot',1,30,3400),
('foot',1,45,3900),
('foot',1,60,4400),
('foot-scrub',0,60,5000),
('head',0,30,2500),
('head',1,30,2500),
('head',1,45,3500),
('face',0,30,2500),
('face',1,30,2500),
('face',1,45,3500);
insert into public.sanka_products(en,ru,si,ta,state) values
('Massage oil','Массажное масло','සම්බාහන තෙල්','மசாஜ் எண்ணெய்','proposal'),
('Aroma oil','Аромамасло','සුවඳ තෙල්','நறுமண எண்ணெய்','proposal'),
('Aloe vera care','Средства с алоэ вера','කෝමාරිකා සත්කාර','கற்றாழை பராமரிப்பு','proposal'),
('Body scrub','Скраб для тела','ශරීර ස්ක්‍රබ්','உடல் ஸ்க்ரப்','proposal'),
('Foot scrub','Скраб для ног','පාද ස්ක්‍රබ්','பாத ஸ்க்ரப்','proposal'),
('Gift voucher','Подарочный сертификат','තෑගි වවුචරය','பரிசு வவுச்சர்','proposal');
commit;
-- In Supabase Authentication, invite the actual owner. Then grant access explicitly:
-- insert into public.sanka_admins(user_id) select id from auth.users where email = 'OWNER_EMAIL';
-- Do not enable public sign-up for an owner-only workspace.
