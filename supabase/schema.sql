-- =====================================================================
-- Ads Adviser POS: database សម្រាប់ Supabase
-- បិទភ្ជាប់ទាំងអស់ក្នុង Supabase > SQL Editor ហើយចុច Run។ Run ម្តងទៀតបាន ដោយមិនបាត់ទិន្នន័យ។
-- តួនាទី៖ owner = ម្ចាស់, manager = អ្នកគ្រប់គ្រង, staff = បុគ្គលិក
-- =====================================================================
create extension if not exists pg_net;
create extension if not exists pg_cron;

create schema if not exists app;
revoke all on schema app from public;
grant usage on schema app to authenticated;

-- ---------- តារាង ----------
create table if not exists public.profiles(
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null, email text,
  role text not null default 'staff' check (role in ('owner','manager','staff')),
  active boolean not null default false,
  created_at timestamptz not null default now());

create table if not exists public.settings(
  id int primary key default 1 check (id=1),
  shop_name text not null default 'Ads Adviser', phone text not null default '',
  footer text not null default 'សូមអរគុណ!',
  rate numeric(10,2) not null default 4000 check (rate>0),
  khqr text check (khqr is null or (khqr like 'data:image/%' and length(khqr)<700000)),
  khqr_name text not null default '');
alter table public.settings add column if not exists address text not null default '', add column if not exists email text not null default '',
  add column if not exists tax_id text not null default '', add column if not exists terms text not null default '';
alter table public.settings add column if not exists goal numeric(12,2) not null default 0 check(goal>=0);
alter table public.settings add column if not exists theme jsonb not null default '{}', add column if not exists logo text, add column if not exists logo_light boolean not null default false;
do $$begin
  alter table public.settings add constraint settings_look check (jsonb_typeof(theme)='object' and length(theme::text)<500 and (logo is null or (logo ~ '^data:image/(png|jpeg|webp);base64,' and length(logo)<400000)));
exception when duplicate_object then null; end$$;
insert into public.settings(id) values(1) on conflict do nothing;

create table if not exists public.lists(
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('service','platform','source','expense')),
  name text not null check (btrim(name)<>''), price numeric(12,2) not null default 0 check (price>=0),
  active boolean not null default true, unique(kind,name));

create table if not exists public.customers(
  id uuid primary key default gen_random_uuid(),
  name text not null check (btrim(name)<>''), contact text not null default '',
  source text not null default '', note text not null default '',
  created_at timestamptz not null default now());

create sequence if not exists app.stock_no;
create sequence if not exists app.job_no;
create sequence if not exists app.invoice_no;

create table if not exists public.stock(
  id uuid primary key default gen_random_uuid(),
  code text not null unique, name text not null check (btrim(name)<>''),
  platform text not null default '', niche text not null default '',
  followers int not null default 0 check (followers>=0),
  price numeric(12,2) not null default 0 check (price>=0),
  link text not null default '', bought_on date,
  created_at timestamptz not null default now());
-- ថ្លៃដើមនៅតារាងដាច់ដោយឡែក ដើម្បីកុំឱ្យបុគ្គលិកអានបាន
create table if not exists public.stock_costs(
  stock_id uuid primary key references public.stock(id) on delete cascade,
  cost numeric(12,2) not null default 0 check (cost>=0));

create table if not exists public.invoices(
  id uuid primary key default gen_random_uuid(),
  no text not null unique, client_key uuid unique,
  customer_id uuid not null references public.customers(id),
  date date not null, rate numeric(10,2) not null,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now());

create table if not exists public.jobs(
  id uuid primary key default gen_random_uuid(),
  no text not null unique,
  invoice_id uuid not null references public.invoices(id),
  customer_id uuid not null references public.customers(id),
  date date not null, source text not null, service text not null,
  platform text not null default '', link text not null default '', issue text not null default '',
  stock_id uuid references public.stock(id),
  price numeric(12,2) not null check (price>=0),
  due date, status text not null default 'new' check (status in ('new','doing','wait','done','cancel')),
  staff_id uuid references public.profiles(id) on delete set null,
  note text not null default '',
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create index if not exists jobs_date on public.jobs(date);
create index if not exists jobs_customer on public.jobs(customer_id);
create index if not exists jobs_invoice on public.jobs(invoice_id);
-- ផេកមួយលក់បានតែម្តង ទោះបុគ្គលិកពីរនាក់ចុចព្រមគ្នា
create unique index if not exists jobs_one_sale on public.jobs(stock_id) where status<>'cancel';
create table if not exists public.job_costs(
  job_id uuid primary key references public.jobs(id) on delete cascade,
  cost numeric(12,2) not null default 0 check (cost>=0));

create table if not exists public.payments(
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id) on delete cascade,
  amount numeric(12,2) not null check (amount>0),
  currency text not null check (currency in ('USD','KHR')),
  original numeric(14,2) not null, rate numeric(10,2) not null,
  method text not null default 'cash' check (method in ('cash','khqr','bank')),
  date date not null,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now());
create index if not exists payments_job on public.payments(job_id);

create table if not exists public.expenses(
  id uuid primary key default gen_random_uuid(),
  date date not null, category text not null, descr text not null default '',
  amount numeric(12,2) not null check (amount>0),
  created_by uuid default auth.uid() references public.profiles(id) on delete set null,
  created_at timestamptz not null default now());
create index if not exists expenses_date on public.expenses(date);

create table if not exists public.audit_log(
  id bigint generated always as identity primary key,
  at timestamptz not null default now(), who uuid, tbl text not null, op text not null,
  before jsonb, after jsonb);
create table if not exists app.telegram(id int primary key default 1 check (id=1), token text, chat text);

insert into public.lists(kind,name,price)
select v.* from (values
 ('service','ដោះស្រាយបញ្ហាផេក',60),('service','ដោះស្រាយបញ្ហាអាខោន',50),('service','សេវា Social Media ផ្សេងៗ',100),
 ('platform','Facebook',0),('platform','Instagram',0),('platform','TikTok',0),('platform','YouTube',0),('platform','Telegram',0),
 ('source','អាខោន Facebook',0),('source','Facebook Page',0),('source','Telegram',0),('source','TikTok',0),
 ('expense','ផ្សាយពាណិជ្ជកម្ម',0),('expense','ប្រាក់ខែ',0),('expense','អ៊ីនធឺណិត និងទូរស័ព្ទ',0),('expense','កម្មវិធី និងឧបករណ៍',0),('expense','ផ្សេងៗ',0)
) v(kind,name,price) where not exists(select 1 from public.lists);

-- ---------- កំណែ 6៖ ក្រុមសេវា ព័ត៌មានលម្អិត ធានា ឯកសារ សេវាប្រចាំខែ សម្រង់តម្លៃ បិទបញ្ជី ----------
alter table public.lists add column if not exists name_en text not null default '', add column if not exists grp text not null default '', add column if not exists monthly boolean not null default false;
alter table public.jobs add column if not exists grp text not null default '', add column if not exists details jsonb not null default '{}', add column if not exists checklist jsonb not null default '[]', add column if not exists warranty_until date;
do $$begin
  alter table public.jobs add constraint jobs_extra check (jsonb_typeof(details)='object' and length(details::text)<6000 and jsonb_typeof(checklist)='array' and length(checklist::text)<6000);
exception when duplicate_object then null; end$$;
-- បន្ថែមសេវា និង platform តែម្តងគត់ ដើម្បីកុំឱ្យសេវាដែលអ្នកប្តូរឈ្មោះត្រឡប់មកវិញ
do $$begin
  if not exists(select 1 from public.lists where kind='service' and grp<>'') then
    update public.lists l set grp=v.g,name_en=v.e from (values
      ('ដោះស្រាយបញ្ហាផេក','fix','Fix page problem'),('ដោះស្រាយបញ្ហាអាខោន','fix','Fix account problem'),('សេវា Social Media ផ្សេងៗ','other','Other social media service')) v(n,g,e)
      where l.kind='service' and l.name=v.n;
    insert into public.lists(kind,name,name_en,grp,monthly) values
      ('service','យកអាខោនមកវិញ','Recover account','fix',false),('service','ដោះការផ្អាក ឬដាក់កម្រិត','Appeal suspension or restriction','fix',false),
      ('service','ប្តូរឈ្មោះផេក','Change page name','fix',false),('service','ដាក់សំណើ Verified','Apply for verification','fix',false),
      ('service','កាន់ផេកប្រចាំខែ','Monthly page management','manage',true),('service','ឆ្លើយសារ និង Comment','Reply to messages and comments','manage',true),
      ('service','បូសផេក','Boost page','boost',false),('service','បូស Post','Boost post','boost',false),('service','រៀបចំយុទ្ធនាការផ្សាយ','Ad campaign setup','boost',false),
      ('service','ថត និងកាត់តវីដេអូ','Video shoot and edit','video',false),('service','កាត់តវីដេអូ','Video editing','video',false),('service','វីដេអូខ្លី Reels ឬ TikTok','Short video, Reels or TikTok','video',false),
      ('service','Design Post','Post design','design',false),('service','Design Logo','Logo design','design',false),('service','Design Profile និង Cover','Profile and cover design','design',false),('service','Design បដា ឬ Poster','Banner or poster design','design',false),
      ('service','បង្កើតផេក ឬអាខោនថ្មី','Set up new page or account','other',false),
      ('platform','X (Twitter)','','',false),('platform','Threads','','',false),('platform','WhatsApp','','',false),('platform','LinkedIn','','',false),('platform','Google Business','','',false)
    on conflict(kind,name) do nothing;
    update public.lists set grp='other' where kind='service' and grp='';
  end if;
end$$;
-- ---------- កំណែ 7.1៖ VAT និងតំណតាមដានការងារ ----------
-- vat_auto = សេវាណាដែលប្រព័ន្ធដាក់ VAT ឱ្យស្រាប់ពេលលក់។ vat_rate=0 បិទ VAT ទាំងស្រុង។
alter table public.settings add column if not exists vat_rate numeric(5,2) not null default 10 check(vat_rate between 0 and 100),
  add column if not exists vat_auto text not null default 'boost' check(vat_auto in('none','boost','all')),
  add column if not exists site_url text not null default '' check(site_url='' or (site_url ~ '^https://[^[:space:]]+$' and length(site_url)<200));
-- price មិនរួម VAT ដូច្នេះចំណូល ចំណេញ និងកម្រៃជើងសារមិនរាប់ VAT ទេ។ វិក្កយបត្រចាស់នៅ 0% ដដែល។
alter table public.jobs add column if not exists vat_rate numeric(5,2) not null default 0 check(vat_rate between 0 and 100);
alter table public.jobs add column if not exists vat numeric(12,2) generated always as (round(price*vat_rate/100,2)) stored;
-- លេខសម្ងាត់ក្នុងតំណតាមដាន។ ទទេ = គ្មានតំណ។
alter table public.invoices add column if not exists track text unique check(track ~ '^[0-9a-f]{32}$');
create or replace function app.job_grp() returns trigger language plpgsql security definer set search_path='' as $$
begin
  new.grp:=case when new.stock_id is not null then 'page' else coalesce((select nullif(grp,'') from public.lists where kind='service' and name=new.service),'other') end;
  return new;
end$$;
drop trigger if exists grp on public.jobs;
create trigger grp before insert on public.jobs for each row execute function app.job_grp();
alter table public.jobs disable trigger user;
update public.jobs j set grp=case when j.stock_id is not null then 'page' else coalesce((select nullif(grp,'') from public.lists where kind='service' and name=j.service),'other') end where j.grp='';
alter table public.jobs enable trigger user;

create table if not exists public.job_files(
  id uuid primary key default gen_random_uuid(), job_id uuid not null references public.jobs(id) on delete cascade,
  name text not null default '' check(length(name)<200),
  data text not null check (data ~ '^data:image/(png|jpeg|webp);base64,' and length(data)<700000),
  created_by uuid default auth.uid(), created_at timestamptz not null default now());
create index if not exists job_files_job on public.job_files(job_id);
create table if not exists public.subs(
  id uuid primary key default gen_random_uuid(), customer_id uuid not null references public.customers(id),
  service text not null check(btrim(service)<>''), platform text not null default '', source text not null default '',
  price numeric(12,2) not null check(price>0), next_on date not null, anchor int not null default 1 check(anchor between 1 and 31),
  staff_id uuid references public.profiles(id) on delete set null, active boolean not null default true, note text not null default '',
  created_by uuid default auth.uid(), created_at timestamptz not null default now());
create sequence if not exists app.quote_no;
create table if not exists public.quotes(
  id uuid primary key default gen_random_uuid(), no text not null unique, date date not null, valid_until date,
  customer_id uuid references public.customers(id), name text not null check(btrim(name)<>''), contact text not null default '', source text not null default '',
  items jsonb not null check(jsonb_typeof(items)='array' and jsonb_array_length(items) between 1 and 50 and length(items::text)<40000),
  total numeric(12,2) not null check(total>=0), note text not null default '',
  status text not null default 'open' check(status in('open','accepted','rejected')), invoice_id uuid references public.invoices(id) on delete set null,
  created_by uuid default auth.uid(), created_at timestamptz not null default now());
create table if not exists public.closes(
  day date primary key, open_usd numeric(12,2) not null default 0, open_khr numeric(14,0) not null default 0,
  in_usd numeric(12,2) not null, in_khr numeric(14,0) not null, out_usd numeric(12,2) not null default 0, out_khr numeric(14,0) not null default 0,
  count_usd numeric(12,2) not null, count_khr numeric(14,0) not null, note text not null default '',
  created_by uuid references public.profiles(id) on delete set null, created_at timestamptz not null default now());
create table if not exists public.staff_rates(
  profile_id uuid primary key references public.profiles(id) on delete cascade, pct numeric(5,2) not null default 0 check(pct between 0 and 100));

-- ---------- ពិនិត្យសិទ្ធិ ----------
create or replace function app.today() returns date language sql stable set search_path='' as
$$select (now() at time zone 'Asia/Phnom_Penh')::date$$;
create or replace function app.role() returns text language sql stable security definer set search_path='' as
$$select role from public.profiles where id=auth.uid() and active$$;
create or replace function app.member() returns boolean language sql stable set search_path='' as
$$select app.role() is not null$$;
create or replace function app.mgr() returns boolean language sql stable set search_path='' as
$$select coalesce(app.role() in ('owner','manager'),false)$$;
create or replace function app.owner() returns boolean language sql stable set search_path='' as
$$select coalesce(app.role()='owner',false)$$;

-- អ្នកចុះឈ្មោះដំបូង = ម្ចាស់។ អ្នកបន្ទាប់ត្រូវរង់ចាំម្ចាស់អនុញ្ញាត។
create or replace function app.new_user() returns trigger language plpgsql security definer set search_path='' as $$
declare first boolean;
begin
  perform pg_advisory_xact_lock(727001);
  select not exists(select 1 from public.profiles) into first;
  insert into public.profiles(id,name,email,role,active)
  values(new.id,left(coalesce(nullif(btrim(new.raw_user_meta_data->>'name'),''),split_part(new.email,'@',1),'User'),80),new.email,
    case when first then 'owner' else 'staff' end,first);
  return new;
end$$;
drop trigger if exists ads_new_user on auth.users;
create trigger ads_new_user after insert on auth.users for each row execute function app.new_user();

create or replace function app.guard_profile() returns trigger language plpgsql security definer set search_path='' as $$
begin
  if old.role='owner' and old.active and (new.role<>'owner' or not new.active) then
    perform pg_advisory_xact_lock(727001);
    if not exists(select 1 from public.profiles where role='owner' and active and id<>old.id) then
      raise exception 'ត្រូវមានម្ចាស់យ៉ាងតិចម្នាក់';
    end if;
  end if;
  return new;
end$$;
drop trigger if exists guard on public.profiles;
create trigger guard before update on public.profiles for each row execute function app.guard_profile();

create or replace function app.guard_job() returns trigger language plpgsql security definer set search_path='' as $$
declare paid numeric;
begin
  if (new.id,new.no,new.invoice_id,new.created_by,new.created_at) is distinct from (old.id,old.no,old.invoice_id,old.created_by,old.created_at)
     and new.created_by is not null then raise exception 'មិនអាចប្តូរលេខវិក្កយបត្រទេ'; end if;
  if auth.uid() is not null and not app.mgr() then
    if (new.price,new.stock_id,new.customer_id,new.date,new.source,new.service,new.grp,new.warranty_until,new.vat_rate) is distinct from (old.price,old.stock_id,old.customer_id,old.date,old.source,old.service,old.grp,old.warranty_until,old.vat_rate)
      then raise exception 'មានតែអ្នកគ្រប់គ្រងទេ ដែលអាចកែតម្លៃ ឬសេវា'; end if;
    if new.status<>old.status and 'cancel' in (new.status,old.status) then raise exception 'មានតែអ្នកគ្រប់គ្រងទេ ដែលអាចបោះបង់ការងារ'; end if;
  end if;
  if (new.price,new.vat_rate) is distinct from (old.price,old.vat_rate) and new.status<>'cancel' then
    select coalesce(sum(amount),0) into paid from public.payments where job_id=new.id;
    if paid>new.price+round(new.price*new.vat_rate/100,2) then raise exception 'ប្រាក់ដែលបានបង់លើសពីតម្លៃថ្មី'; end if;
  end if;
  new.updated_at=now(); return new;
end$$;
drop trigger if exists guard on public.jobs;
create trigger guard before update on public.jobs for each row execute function app.guard_job();

create or replace function app.audit() returns trigger language plpgsql security definer set search_path='' as $$
begin
  if tg_op='UPDATE' and to_jsonb(old)-'updated_at'=to_jsonb(new)-'updated_at' then return null; end if;
  insert into public.audit_log(who,tbl,op,before,after)
  values(auth.uid(),tg_table_name,tg_op,to_jsonb(old),case when tg_op='UPDATE' then to_jsonb(new) end);
  return null;
end$$;
do $$declare t text; begin
  foreach t in array array['jobs','job_costs','payments','expenses','stock','stock_costs','profiles','customers','subs','quotes','closes','staff_rates'] loop
    execute format('drop trigger if exists audit on public.%I',t);
    execute format('create trigger audit after update or delete on public.%I for each row execute function app.audit()',t);
  end loop; end$$;

-- ---------- Row Level Security ----------
do $$declare t text; p record; begin
  foreach t in array array['profiles','settings','lists','customers','stock','stock_costs','invoices','jobs','job_costs','payments','expenses','audit_log','job_files','subs','quotes','closes','staff_rates'] loop
    execute format('alter table public.%I enable row level security',t);
    execute format('revoke all on public.%I from anon,authenticated',t);
    for p in select policyname from pg_policies where schemaname='public' and tablename=t loop
      execute format('drop policy %I on public.%I',p.policyname,t); end loop;
  end loop; end$$;
alter table app.telegram enable row level security;

grant select on public.profiles,public.settings,public.lists,public.customers,public.stock,public.stock_costs,public.invoices,public.jobs,public.job_costs,public.payments,public.expenses,public.audit_log to authenticated;
grant update(name,role,active) on public.profiles to authenticated;
grant update on public.settings,public.jobs to authenticated;
grant insert,update,delete on public.lists,public.expenses,public.stock,public.stock_costs,public.job_costs to authenticated;
grant insert,update on public.customers to authenticated;
grant delete on public.payments,public.jobs to authenticated;

create policy r on public.profiles for select to authenticated using (id=auth.uid() or app.member());
create policy u on public.profiles for update to authenticated using (app.owner()) with check (app.owner());
create policy r on public.settings for select to authenticated using (app.member());
create policy u on public.settings for update to authenticated using (app.mgr()) with check (app.mgr());
create policy r on public.lists for select to authenticated using (app.member());
create policy w on public.lists for all to authenticated using (app.mgr()) with check (app.mgr());
create policy r on public.customers for select to authenticated using (app.member());
create policy i on public.customers for insert to authenticated with check (app.member());
create policy u on public.customers for update to authenticated using (app.member()) with check (app.member());
create policy r on public.stock for select to authenticated using (app.member());
create policy w on public.stock for all to authenticated using (app.mgr()) with check (app.mgr());
create policy w on public.stock_costs for all to authenticated using (app.mgr()) with check (app.mgr());
create policy r on public.invoices for select to authenticated using (app.member());
create policy r on public.jobs for select to authenticated using (app.member());
create policy u on public.jobs for update to authenticated using (app.member()) with check (app.member());
create policy d on public.jobs for delete to authenticated using (app.owner());
create policy w on public.job_costs for all to authenticated using (app.mgr()) with check (app.mgr());
create policy r on public.payments for select to authenticated using (app.member());
create policy d on public.payments for delete to authenticated using (app.mgr());
create policy w on public.expenses for all to authenticated using (app.mgr()) with check (app.mgr());
create policy r on public.audit_log for select to authenticated using (app.owner());

grant select on public.job_files,public.subs,public.quotes,public.closes,public.staff_rates to authenticated;
grant insert(job_id,name,data),delete on public.job_files to authenticated;
grant insert(customer_id,service,platform,source,price,next_on,anchor,staff_id,note),update(customer_id,service,platform,source,price,next_on,anchor,staff_id,note,active),delete on public.subs to authenticated;
grant insert(customer_id,name,contact,source,items,total,note,valid_until),update(status,note,valid_until),delete on public.quotes to authenticated;
grant insert,update on public.staff_rates to authenticated;
create policy r on public.job_files for select to authenticated using (app.member());
create policy d on public.job_files for delete to authenticated using (app.mgr());
create policy r on public.subs for select to authenticated using (app.member());
create policy i on public.subs for insert to authenticated with check (app.mgr());
create policy u on public.subs for update to authenticated using (app.mgr()) with check (app.mgr());
create policy d on public.subs for delete to authenticated using (app.mgr());
create policy r on public.quotes for select to authenticated using (app.member());
create policy i on public.quotes for insert to authenticated with check (app.member());
create policy u on public.quotes for update to authenticated using (app.member() and status<>'accepted') with check (app.member() and status<>'accepted');
create policy d on public.quotes for delete to authenticated using (app.mgr());
create policy r on public.closes for select to authenticated using (app.member());
create policy r on public.staff_rates for select to authenticated using (app.mgr());
create policy i on public.staff_rates for insert to authenticated with check (app.owner());
create policy u on public.staff_rates for update to authenticated using (app.owner()) with check (app.owner());
create or replace function app.quote_no() returns trigger language plpgsql security definer set search_path='' as $$
begin new.no:='Q-'||to_char(app.today(),'YYYY')||'-'||lpad(nextval('app.quote_no')::text,4,'0'); new.date:=app.today(); new.created_by:=auth.uid(); return new; end$$;
drop trigger if exists quote_no on public.quotes;
create trigger quote_no before insert on public.quotes for each row execute function app.quote_no();
-- policy លើ job_files មិនត្រូវរាប់ខ្លួនឯងតាម RLS ទេ
create or replace function app.file_count(p uuid) returns bigint language sql stable security definer set search_path='' as $$select count(*) from public.job_files where job_id=p$$;
create policy i on public.job_files for insert to authenticated with check (app.member() and app.file_count(job_id)<20);

-- ---------- Views (គោរពសិទ្ធិអ្នកមើល) ----------
drop view if exists public.customers_v; drop view if exists public.jobs_v; drop view if exists public.stock_v;
create view public.jobs_v with (security_invoker=true) as
select j.id,j.no,j.invoice_id,j.customer_id,j.date,j.source,j.service,j.platform,j.link,j.issue,j.stock_id,j.price,j.due,j.status,j.staff_id,j.note,j.created_at,j.grp,j.details,j.checklist,j.warranty_until,j.vat_rate,j.vat,
  i.no invoice_no,c.name customer,c.contact,p.name staff,s.code stock_code,jc.cost job_cost,sc.cost stock_cost,
  x.paid, case when j.status='cancel' then 0 else j.price+j.vat-x.paid end balance,
  case when j.status='cancel' then null
       when j.status<>'done' and j.due<app.today() then 'late'
       when j.status<>'done' and j.due=app.today() then 'today'
       when j.price+j.vat>x.paid then 'owe' end why,
  lower(concat_ws(' ',j.no,i.no,c.name,c.contact,j.service,l.name_en,j.platform,j.issue,s.code,j.source,p.name)) search
from public.jobs j join public.invoices i on i.id=j.invoice_id join public.customers c on c.id=j.customer_id
left join public.profiles p on p.id=j.staff_id left join public.stock s on s.id=j.stock_id
left join public.job_costs jc on jc.job_id=j.id left join public.stock_costs sc on sc.stock_id=j.stock_id
left join public.lists l on l.kind='service' and l.name=j.service
cross join lateral (select coalesce(sum(amount),0) paid from public.payments y where y.job_id=j.id) x;

create view public.customers_v with (security_invoker=true) as
select c.*,x.n,x.total,x.owe,x.last,lower(concat_ws(' ',c.name,c.contact,c.note)) search
from public.customers c cross join lateral (
  select count(*) filter(where status<>'cancel') n,coalesce(sum(price+vat) filter(where status<>'cancel'),0) total,coalesce(sum(balance),0) owe,max(date) last
  from public.jobs_v j where j.customer_id=c.id) x;

create view public.stock_v with (security_invoker=true) as
select s.*,sc.cost,j.no job_no,c.name buyer,(j.id is not null) sold
from public.stock s left join public.stock_costs sc on sc.stock_id=s.id
left join public.jobs j on j.stock_id=s.id and j.status<>'cancel' left join public.customers c on c.id=j.customer_id;
revoke all on public.jobs_v,public.customers_v,public.stock_v from anon,authenticated;
grant select on public.jobs_v,public.customers_v,public.stock_v to authenticated;

-- ---------- Telegram ----------
create or replace function app.tg(msg text) returns void language plpgsql security definer set search_path='' as $$
declare t app.telegram;
begin
  select * into t from app.telegram where id=1;
  if t.token is null or t.chat is null then return; end if;
  perform net.http_post(url:='https://api.telegram.org/bot'||t.token||'/sendMessage',
    body:=jsonb_build_object('chat_id',t.chat,'text',left(msg,3900)),headers:='{"Content-Type":"application/json"}'::jsonb);
exception when others then raise warning 'telegram: %',sqlerrm; -- ការលក់មិនត្រូវបរាជ័យ ដោយសារ Telegram
end$$;
create or replace function app.usd(n numeric) returns text language sql immutable set search_path='' as $$select '$'||to_char(n,'FM999,999,990.00')$$;

create or replace function app.daily() returns void language plpgsql security definer set search_path='' as $$
declare m text; k int; m2 text; k2 int;
begin
  select count(*),string_agg(line,E'\n') into k,m from (
    select format('%s %s: %s, %s%s',case when j.due<app.today() then '🔴 ហួសកំណត់' else '🟡 ថ្ងៃនេះ' end,j.no,c.name,j.service,coalesce(' ('||p.name||')','')) line
    from public.jobs j join public.customers c on c.id=j.customer_id left join public.profiles p on p.id=j.staff_id
    where j.status in ('new','doing','wait') and j.due<=app.today() order by j.due limit 30) z;
  if k>0 then perform app.tg('📋 ការងារត្រូវតាមដាន '||to_char(app.today(),'DD/MM/YYYY')||E'\n'||m); end if;
  select count(*),string_agg(format('%s: %s, %s (%s)',to_char(s.next_on,'DD/MM'),c.name,s.service,app.usd(s.price)),E'\n' order by s.next_on) into k2,m2
    from public.subs s join public.customers c on c.id=s.customer_id where s.active and s.next_on<=app.today()+3;
  if k2>0 then perform app.tg(E'🔁 សេវាប្រចាំខែដល់ថ្ងៃ\n'||m2); end if;
end$$;

-- ---------- Functions ដែល website ហៅ ----------
create or replace function app.pay(p_job uuid,p_amount numeric,p_cur text,p_method text,p_rate numeric) returns numeric
language plpgsql security definer set search_path='' as $$
declare j public.jobs; b numeric; a numeric;
begin
  select * into j from public.jobs where id=p_job for update;
  if not found or j.status='cancel' then raise exception 'ការងារនេះមិនអាចទទួលប្រាក់បានទេ'; end if;
  if p_amount is null or p_amount<=0 or p_amount>=1e11 then raise exception 'ចំនួនប្រាក់មិនត្រឹមត្រូវ'; end if;
  select j.price+j.vat-coalesce(sum(amount),0) into b from public.payments where job_id=p_job;
  a:=case p_cur when 'KHR' then round(p_amount/p_rate,2) else round(p_amount,2) end;
  -- រៀលបង្គត់ខ្ទង់ 100 ដូច្នេះខុសបន្តិចបន្តួចគិតថាបង់គ្រប់
  if p_cur='KHR' and abs(a-b)<=0.03 then a:=b; end if;
  if a>b then raise exception 'ប្រាក់លើសពីចំនួនដែលនៅខ្វះ'; end if;
  if a<=0 then raise exception 'ចំនួនប្រាក់មិនត្រឹមត្រូវ'; end if;
  insert into public.payments(job_id,amount,currency,original,rate,method,date,created_by)
  values(p_job,a,p_cur,p_amount,p_rate,p_method,app.today(),auth.uid());
  return a;
end$$;

create or replace function public.add_payment(p_job uuid,p_amount numeric,p_currency text,p_method text) returns void
language plpgsql security definer set search_path='' as $$
declare a numeric; r record;
begin
  if not app.member() then raise exception 'គ្មានសិទ្ធិ'; end if;
  a:=app.pay(p_job,p_amount,p_currency,p_method,(select rate from public.settings));
  select j.no,c.name,j.price+j.vat-(select sum(amount) from public.payments where job_id=j.id) b into r
    from public.jobs j join public.customers c on c.id=j.customer_id where j.id=p_job;
  perform app.tg(format(E'💵 ទទួលប្រាក់ %s\n%s, %s\nនៅខ្វះ %s\nដោយ %s',app.usd(a),r.no,r.name,app.usd(r.b),(select name from public.profiles where id=auth.uid())));
end$$;

-- p = {key,customer_id|name,contact,source,due,staff_id,usd,khr,method,items:[{stock_id}|{service,platform,issue},price,vat:true|false]}។ អត្រា VAT យកពី settings មិនមែនពី website ទេ
create or replace function public.checkout(p jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare inv uuid; cid uuid; it jsonb; jid uuid; st public.stock; rt numeric; vr numeric; vt numeric; total numeric:=0; pr numeric; ids uuid[]:='{}';
  u numeric:=round(coalesce((p->>'usd')::numeric,0),2); k numeric:=round(coalesce((p->>'khr')::numeric,0),0); b numeric; x numeric; kk numeric;
  m text:=coalesce(nullif(p->>'method',''),'cash'); lines text:=''; ino text; ky uuid:=(p->>'key')::uuid;
begin
  if not app.member() then raise exception 'គ្មានសិទ្ធិ'; end if;
  if ky is null then raise exception 'key missing'; end if;
  perform pg_advisory_xact_lock(hashtextextended(ky::text,0));
  select id into inv from public.invoices where client_key=ky; -- អ៊ីនធឺណិតដាច់ ហើយចុចម្តងទៀត មិនបង្កើតស្ទួនទេ
  if found then return inv; end if;
  if jsonb_typeof(p->'items') is distinct from 'array' or jsonb_array_length(p->'items') not between 1 and 50 then raise exception 'មិនទាន់មានទំនិញ'; end if;
  if u<0 or k<0 then raise exception 'ចំនួនប្រាក់មិនត្រឹមត្រូវ'; end if;
  if coalesce(btrim(p->>'source'),'')='' then raise exception 'សូមជ្រើសប្រភពអតិថិជន'; end if;
  select rate,vat_rate into rt,vr from public.settings;
  cid:=nullif(p->>'customer_id','')::uuid;
  if cid is null then
    if coalesce(btrim(p->>'name'),'')='' then raise exception 'សូមបំពេញឈ្មោះអតិថិជន'; end if;
    insert into public.customers(name,contact,source) values(btrim(p->>'name'),btrim(coalesce(p->>'contact','')),p->>'source') returning id into cid;
  end if;
  ino:=app.next_invoice();
  insert into public.invoices(no,client_key,customer_id,date,rate,created_by) values(ino,ky,cid,app.today(),rt,auth.uid()) returning id into inv;
  for it in select * from jsonb_array_elements(p->'items') loop
    pr:=round((it->>'price')::numeric,2);
    if pr is null or pr<0 then raise exception 'តម្លៃមិនត្រឹមត្រូវ'; end if;
    vt:=case when it->>'vat'='true' then vr else 0 end; total:=total+pr+round(pr*vt/100,2); st:=null;
    if nullif(it->>'stock_id','') is not null then
      select * into st from public.stock where id=(it->>'stock_id')::uuid for update;
      if not found then raise exception 'រកផេកមិនឃើញ'; end if;
      if exists(select 1 from public.jobs where stock_id=st.id and status<>'cancel') then raise exception 'ផេក % លក់រួចហើយ',st.code; end if;
    elsif coalesce(btrim(it->>'service'),'')='' then raise exception 'សេវាមិនត្រឹមត្រូវ'; end if;
    insert into public.jobs(no,invoice_id,customer_id,date,source,service,platform,link,issue,stock_id,price,due,status,staff_id,created_by,details,vat_rate,warranty_until)
    values('J'||lpad(nextval('app.job_no')::text,4,'0'),inv,cid,app.today(),p->>'source',
      case when st.id is null then it->>'service' else 'លក់ផេក' end,coalesce(st.platform,it->>'platform',''),coalesce(st.link,''),coalesce(st.name,it->>'issue',''),
      st.id,pr,case when st.id is null then nullif(p->>'due','')::date end,case when st.id is null then 'new' else 'done' end,
      nullif(p->>'staff_id','')::uuid,auth.uid(),coalesce(case when jsonb_typeof(it->'details')='object' then it->'details' end,'{}'),vt,
      case when it->>'warranty' ~ '^[0-9]{1,3}$' and (it->>'warranty')::int>0 then app.today()+(it->>'warranty')::int end) returning id into jid;
    -- ថវិកាផ្សាយដែលបង់ឱ្យ Platform រាប់ជាចំណាយលើការងារ
    if it->'details'->>'budget' ~ '^[0-9]{1,8}(\.[0-9]{1,2})?$' and (it->'details'->>'budget')::numeric>0 then
      if (it->'details'->>'budget')::numeric>pr then raise exception 'ថវិកាផ្សាយលើសពីតម្លៃ'; end if;
      insert into public.job_costs(job_id,cost) values(jid,(it->'details'->>'budget')::numeric) on conflict(job_id) do update set cost=public.job_costs.cost+excluded.cost;
    end if;
    ids:=ids||jid; lines:=lines||E'\n• '||case when st.id is null then it->>'service' else 'លក់ផេក '||st.code end||' '||app.usd(pr)||case when vt>0 then ' + VAT '||app.usd(round(pr*vt/100,2)) else '' end;
  end loop;
  -- បែងចែកប្រាក់ទទួលទៅតាមការងារនីមួយៗ៖ ដុល្លារមុន រៀលបន្ទាប់
  kk:=k;
  if u+round(k/rt,2)>total+0.03 then raise exception 'ប្រាក់ទទួលលើសពីសរុប'; end if;
  foreach jid in array ids loop
    select price+vat into b from public.jobs where id=jid;
    if u>0 and b>0 then x:=least(u,b); perform app.pay(jid,x,'USD',m,rt); u:=u-x; b:=b-x; end if;
    if kk>0 and b>0 then
      x:=case when jid=ids[array_upper(ids,1)] then kk else least(kk,round(b*rt,0)) end;
      if round(x/rt,2)>0 then perform app.pay(jid,x,'KHR',m,rt); end if; kk:=kk-x;
    end if;
  end loop;
  select coalesce(sum(y.amount),0) into b from public.payments y join public.jobs j on j.id=y.job_id where j.invoice_id=inv;
  perform app.tg(format(E'🛒 លក់ថ្មី %s\nអតិថិជន %s (%s)%s\nសរុប %s, បានបង់ %s, នៅខ្វះ %s\nដោយ %s',ino,(select name from public.customers where id=cid),p->>'source',lines,
    app.usd(total),app.usd(b),app.usd(total-b),(select name from public.profiles where id=auth.uid())));
  if nullif(p->>'quote_id','') is not null then update public.quotes set status='accepted',invoice_id=inv where id=(p->>'quote_id')::uuid and status<>'accepted'; end if;
  return inv;
end$$;

-- ចេញវិក្កយបត្រសម្រាប់សេវាប្រចាំខែ។ ចុចពីរដងក្នុងខែតែមួយ មិនចេញស្ទួនទេ។
create or replace function public.bill_sub(p_id uuid,p_on date) returns uuid language plpgsql security definer set search_path='' as $$
declare s public.subs; inv uuid; n date; z date; src text;
begin
  if not app.member() then raise exception 'គ្មានសិទ្ធិ'; end if;
  select * into s from public.subs where id=p_id for update;
  if not found or not s.active then raise exception 'សេវានេះបានឈប់ហើយ'; end if;
  if s.next_on is distinct from p_on then raise exception 'វិក្កយបត្រខែនេះចេញរួចហើយ'; end if;
  if s.next_on>app.today()+7 then raise exception 'មិនទាន់ដល់ថ្ងៃចេញវិក្កយបត្រ'; end if;
  n:=(date_trunc('month',s.next_on)+interval '1 month')::date; z:=(date_trunc('month',n)+interval '1 month')::date-1;
  n:=n+least(s.anchor,extract(day from z)::int)-1;
  select coalesce(nullif(s.source,''),nullif(source,''),'-') into src from public.customers where id=s.customer_id;
  inv:=public.checkout(jsonb_build_object('key',md5(s.id::text||s.next_on::text),'customer_id',s.customer_id,'source',src,'due',n-1,'staff_id',coalesce(s.staff_id::text,''),'usd',0,'khr',0,
    'items',jsonb_build_array(jsonb_build_object('service',s.service,'platform',s.platform,'issue',s.note,'price',s.price,
      'vat',(select vat_auto='all' or (vat_auto='boost' and exists(select 1 from public.lists where kind='service' and name=s.service and grp='boost')) from public.settings),'details',jsonb_build_object('from',s.next_on,'to',n-1)))));
  update public.subs set next_on=n where id=s.id;
  return inv;
end$$;

create or replace function public.close_day(p jsonb) returns void language plpgsql security definer set search_path='' as $$
declare d date:=coalesce(nullif(p->>'day','')::date,app.today()); u numeric; k numeric;
begin
  if not app.member() then raise exception 'គ្មានសិទ្ធិ'; end if;
  if d>app.today() then raise exception 'កាលបរិច្ឆេទមិនត្រឹមត្រូវ'; end if;
  if not app.mgr() and (d<>app.today() or exists(select 1 from public.closes where day=d)) then raise exception 'មានតែអ្នកគ្រប់គ្រងទេ ដែលអាចកែបញ្ជីដែលបិទហើយ'; end if;
  if least((p->>'open_usd')::numeric,(p->>'open_khr')::numeric,(p->>'out_usd')::numeric,(p->>'out_khr')::numeric,(p->>'count_usd')::numeric,(p->>'count_khr')::numeric)<0 then raise exception 'ចំនួនប្រាក់មិនត្រឹមត្រូវ'; end if;
  select coalesce(sum(original) filter(where currency='USD'),0),coalesce(sum(original) filter(where currency='KHR'),0) into u,k from public.payments where date=d and method='cash';
  insert into public.closes(day,open_usd,open_khr,in_usd,in_khr,out_usd,out_khr,count_usd,count_khr,note,created_by)
  values(d,coalesce((p->>'open_usd')::numeric,0),coalesce((p->>'open_khr')::numeric,0),u,k,coalesce((p->>'out_usd')::numeric,0),coalesce((p->>'out_khr')::numeric,0),(p->>'count_usd')::numeric,(p->>'count_khr')::numeric,left(coalesce(p->>'note',''),300),auth.uid())
  on conflict(day) do update set open_usd=excluded.open_usd,open_khr=excluded.open_khr,in_usd=excluded.in_usd,in_khr=excluded.in_khr,out_usd=excluded.out_usd,out_khr=excluded.out_khr,count_usd=excluded.count_usd,count_khr=excluded.count_khr,note=excluded.note,created_by=excluded.created_by,created_at=now();
end$$;

create or replace function public.save_stock(p jsonb) returns uuid language plpgsql security invoker set search_path='' as $$
declare i uuid:=nullif(p->>'id','')::uuid; c text:=nullif(btrim(p->>'code'),'');
begin
  if not app.mgr() then raise exception 'គ្មានសិទ្ធិ'; end if;
  if i is null then
    insert into public.stock(code,name,platform,niche,followers,price,link,bought_on)
    values(coalesce(c,app.next_stock()),btrim(p->>'name'),coalesce(p->>'platform',''),coalesce(p->>'niche',''),coalesce((p->>'followers')::int,0),coalesce((p->>'price')::numeric,0),coalesce(p->>'link',''),nullif(p->>'bought_on','')::date) returning id into i;
  else
    update public.stock set code=coalesce(c,code),name=btrim(p->>'name'),platform=coalesce(p->>'platform',''),niche=coalesce(p->>'niche',''),followers=coalesce((p->>'followers')::int,0),
      price=coalesce((p->>'price')::numeric,0),link=coalesce(p->>'link',''),bought_on=nullif(p->>'bought_on','')::date where id=i;
  end if;
  insert into public.stock_costs(stock_id,cost) values(i,coalesce((p->>'cost')::numeric,0)) on conflict(stock_id) do update set cost=excluded.cost;
  return i;
end$$;
create or replace function app.next_stock() returns text language plpgsql security definer set search_path='' as $$
declare c text; begin loop c:='P'||lpad(nextval('app.stock_no')::text,3,'0'); exit when not exists(select 1 from public.stock where code=c); end loop; return c; end$$;

create or replace function public.report(p_month date) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare a date:=date_trunc('month',p_month)::date; z date:=(date_trunc('month',p_month)+interval '1 month')::date; pa date:=(date_trunc('month',p_month)-interval '1 month')::date; pz date; y date:=date_trunc('year',p_month)::date;
begin
  if not app.mgr() then raise exception 'គ្មានសិទ្ធិ'; end if;
  -- ខែបច្ចុប្បន្នធៀបនឹងចំនួនថ្ងៃស្មើគ្នានៃខែមុន
  pz:=case when app.today()>=a and app.today()<z then least(pa+(app.today()-a)+1,a) else a end;
  return (with f as(
      select j.date,j.source,j.service,j.platform,p.name staff,j.status<>'cancel' ok,case when j.status<>'cancel' then j.price else 0 end rev,
        case when j.status<>'cancel' then j.price-coalesce(sc.cost,0) else 0 end-coalesce(jc.cost,0) gp
      from public.jobs j left join public.profiles p on p.id=j.staff_id left join public.job_costs jc on jc.job_id=j.id left join public.stock_costs sc on sc.stock_id=j.stock_id
      where j.date>=least(y,pa) and j.date<(y+interval '1 year')),
    e as(select date,category,amount from public.expenses where date>=least(y,pa) and date<(y+interval '1 year')),
    mo as(select g::int m,(select coalesce(sum(rev),0) from f where date>=d and date<d+interval '1 month') rev,(select coalesce(sum(gp),0) from f where date>=d and date<d+interval '1 month') gp,
        (select coalesce(sum(amount),0) from e where date>=d and date<d+interval '1 month') ex
      from generate_series(1,12) g cross join lateral(select (y+make_interval(months=>g::int-1))::date d) q),
    cur as(select * from f where date>=a and date<z and ok)
  select jsonb_build_object(
    'months',(select jsonb_agg(jsonb_build_object('rev',rev,'gp',gp,'ex',ex,'net',gp-ex) order by m) from mo),
    'prev',(select jsonb_build_object('rev',q.r,'gp',q.g,'ex',w.x,'net',q.g-w.x) from (select coalesce(sum(rev),0) r,coalesce(sum(gp),0) g from f where date>=pa and date<pz) q,(select coalesce(sum(amount),0) x from e where date>=pa and date<pz) w),
    'received',(select coalesce(sum(amount),0) from public.payments where date>=a and date<z),
    'source',(select coalesce(jsonb_agg(jsonb_build_array(k,v) order by v desc),'[]') from (select source k,sum(rev) v from cur group by 1) q),
    'service',(select coalesce(jsonb_agg(jsonb_build_array(k,v) order by v desc),'[]') from (select service k,sum(rev) v from cur group by 1) q),
    'staff',(select coalesce(jsonb_agg(jsonb_build_array(k,v) order by v desc),'[]') from (select coalesce(staff,'មិនទាន់កំណត់') k,sum(rev) v from cur group by 1) q),
    'expense',(select coalesce(jsonb_agg(jsonb_build_array(k,v) order by v desc),'[]') from (select category k,sum(amount) v from e where date>=a and date<z group by 1) q)));
end$$;

create or replace function public.period_report(p_from date,p_to date) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  if not app.mgr() then raise exception 'គ្មានសិទ្ធិ'; end if;
  if p_from is null or p_to is null or p_to<p_from then raise exception 'កាលបរិច្ឆេទមិនត្រឹមត្រូវ'; end if;
  return (with f as(
      select j.*,p.name staff,j.status<>'cancel' ok,coalesce(jc.cost,0) jcost,case when j.status<>'cancel' then coalesce(sc.cost,0) else 0 end scost
      from public.jobs j left join public.profiles p on p.id=j.staff_id left join public.job_costs jc on jc.job_id=j.id left join public.stock_costs sc on sc.stock_id=j.stock_id
      where j.date between p_from and p_to),
    e as(select category k,sum(amount) v from public.expenses where date between p_from and p_to group by 1),
    t as(select coalesce(sum(price) filter(where ok),0) rev,coalesce(sum(scost),0) sc,coalesce(sum(jcost),0) jc,coalesce(sum(vat) filter(where ok),0) vat,count(*) filter(where ok) n,count(*) filter(where not ok) c from f),
    pm as(select method m,currency c,sum(original) o,sum(amount) u from public.payments where date between p_from and p_to group by 1,2),
    ar as(select j.price+j.vat-coalesce((select sum(amount) from public.payments y where y.job_id=j.id),0) b,app.today()-j.date d from public.jobs j where j.status<>'cancel')
  select jsonb_build_object('n',t.n,'cancelled',t.c,'rev',t.rev,'vat',t.vat,'stock_cost',t.sc,'job_cost',t.jc,'gp',t.rev-t.sc-t.jc,
    'ex',(select coalesce(sum(v),0) from e),'net',t.rev-t.sc-t.jc-(select coalesce(sum(v),0) from e),
    'expense',(select coalesce(jsonb_agg(jsonb_build_array(k,v) order by v desc),'[]') from e),
    'methods',(select coalesce(jsonb_agg(jsonb_build_array(m,c,o,u) order by m,c desc),'[]') from pm),'received',(select coalesce(sum(u),0) from pm),
    'aging',(select jsonb_build_array(coalesce(sum(b) filter(where d<=30),0),coalesce(sum(b) filter(where d between 31 and 60),0),coalesce(sum(b) filter(where d>60),0)) from ar where b>0),
    'service',(select coalesce(jsonb_agg(jsonb_build_array(k,v,n) order by v desc),'[]') from (select service k,sum(price) v,count(*) n from f where ok group by 1) q),
    'source',(select coalesce(jsonb_agg(jsonb_build_array(k,v,n) order by v desc),'[]') from (select source k,sum(price) v,count(*) n from f where ok group by 1) q),
    'staff',(select coalesce(jsonb_agg(jsonb_build_array(k,v,n) order by v desc),'[]') from (select coalesce(staff,'មិនទាន់កំណត់') k,sum(price) v,count(*) n from f where ok group by 1) q)) from t);
end$$;

create or replace function public.counts() returns jsonb language plpgsql stable security invoker set search_path='' as $$
begin
  return (select jsonb_build_object('open',count(*) filter(where status not in('done','cancel')),'late',count(*) filter(where why='late'),'owe',coalesce(sum(balance),0),'follow',count(why),'today',count(*) filter(where why='today'),
    'sales_today',coalesce(sum(price) filter(where date=app.today() and status<>'cancel'),0),'inv_today',count(distinct invoice_id) filter(where date=app.today() and status<>'cancel'),
    'received_today',(select coalesce(sum(amount),0) from public.payments where date=app.today()),
    'status',jsonb_build_object('new',count(*) filter(where status='new'),'doing',count(*) filter(where status='doing'),'wait',count(*) filter(where status='wait')),
    'subs_due',(select count(*) from public.subs where active and next_on<=app.today()+3),
    'stock',(select count(*) from public.stock_v where not sold)) from public.jobs_v);
end$$;

create or replace function public.set_telegram(p_token text,p_chat text) returns void language plpgsql security definer set search_path='' as $$
begin
  if not app.owner() then raise exception 'គ្មានសិទ្ធិ'; end if;
  if nullif(btrim(p_chat),'') is null then delete from app.telegram; return; end if;
  if btrim(p_chat)!~'^(-?\d+|@\w+)$' then raise exception 'Chat ID មិនត្រឹមត្រូវ'; end if;
  if nullif(btrim(p_token),'') is not null and btrim(p_token)!~'^\d+:[\w-]+$' then raise exception 'Bot token មិនត្រឹមត្រូវ'; end if;
  insert into app.telegram(id,token,chat) values(1,nullif(btrim(p_token),''),btrim(p_chat))
  on conflict(id) do update set token=coalesce(excluded.token,app.telegram.token),chat=excluded.chat;
  perform app.tg('✅ Ads Adviser POS ភ្ជាប់ Telegram រួចហើយ');
end$$;
create or replace function public.telegram_status() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  if not app.owner() then raise exception 'គ្មានសិទ្ធិ'; end if;
  return coalesce((select jsonb_build_object('on',token is not null,'chat',chat) from app.telegram),'{"on":false}'::jsonb);
end$$;

-- ---------- តំណតាមដានការងារសម្រាប់អតិថិជន ----------
-- p_op: get = យកតំណ (បង្កើតបើមិនទាន់មាន), off = បិទ។ បើកឡើងវិញបានលេខថ្មី តំណចាស់ប្រើលែងបាន។
create or replace function public.track_link(p_invoice uuid,p_op text default 'get') returns text language plpgsql security definer set search_path='' as $$
declare k text;
begin
  if not app.member() then raise exception 'គ្មានសិទ្ធិ'; end if;
  if p_op='off' then
    if not app.mgr() then raise exception 'មានតែអ្នកគ្រប់គ្រងទេ ដែលអាចបិទតំណ'; end if;
    update public.invoices set track=null where id=p_invoice; return null;
  end if;
  update public.invoices set track=coalesce(track,replace(gen_random_uuid()::text,'-','')) where id=p_invoice returning track into k;
  if k is null then raise exception 'រកវិក្កយបត្រមិនឃើញ'; end if;
  return k;
end$$;
-- អ្នកណាមានតំណក៏ហៅបាន ដោយមិនចាំបាច់ចូលគណនី។ កុំបន្ថែមតម្លៃ ថ្លៃដើម ថវិកា កំណត់ចំណាំ បញ្ហា ទំនាក់ទំនង ឬឈ្មោះបុគ្គលិកនៅទីនេះ។
create or replace function public.track(p_token text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare i public.invoices; js jsonb;
begin
  if p_token is null or p_token !~ '^[0-9a-f]{32}$' then return null; end if;
  select * into i from public.invoices where track=p_token;
  if not found then return null; end if;
  select jsonb_agg(jsonb_build_object('no',j.no,'service',j.service,'name_en',coalesce(l.name_en,''),'grp',j.grp,'platform',j.platform,'status',j.status,
      'due',case when j.status not in('done','cancel') then j.due end,'warranty_until',case when j.status='done' then j.warranty_until end,
      'done',(select count(*) from jsonb_array_elements(j.checklist) c where c->>'d'='true'),'steps',jsonb_array_length(j.checklist)) order by j.no) into js
    from public.jobs j left join public.lists l on l.kind='service' and l.name=j.service where j.invoice_id=i.id;
  if js is null then return null; end if;
  return (select jsonb_build_object('no',i.no,'date',i.date,'jobs',js,'shop',jsonb_build_object('shop_name',s.shop_name,'phone',s.phone,'theme',s.theme,'logo',s.logo,'logo_light',s.logo_light)) from public.settings s);
end$$;

-- ---------- សិទ្ធិហៅ functions ----------
revoke all on all functions in schema app from public,anon,authenticated;
revoke all on all tables in schema app from public,anon,authenticated;
grant execute on function app.today(),app.role(),app.member(),app.mgr(),app.owner(),app.next_stock(),app.file_count(uuid) to authenticated;
do $$declare f text; begin
  foreach f in array array['add_payment(uuid,numeric,text,text)','checkout(jsonb)','bill_sub(uuid,date)','close_day(jsonb)','save_stock(jsonb)','report(date)','period_report(date,date)','counts()','set_telegram(text,text)','telegram_status()','track_link(uuid,text)','track(text)'] loop
    execute 'revoke all on function public.'||f||' from public,anon'; execute 'grant execute on function public.'||f||' to authenticated'; end loop; end$$;
-- track គឺជា function តែមួយគត់ដែលអ្នកមិនបានចូលគណនីហៅបាន
grant execute on function public.track(text) to anon;

-- រំលឹករៀងរាល់ថ្ងៃម៉ោង 8 ព្រឹក ម៉ោងភ្នំពេញ (01:00 UTC)
select cron.schedule('ads-adviser-daily','0 1 * * *','select app.daily()');
-- ---------- កំណែ 8៖ របាយការណ៍បូសផេក និងកំណត់ពាក្យសម្ងាត់បុគ្គលិក ----------
create extension if not exists pgcrypto with schema extensions;
create table if not exists public.boost_reports(
  id uuid primary key default gen_random_uuid(), no text not null unique, date date not null,
  name text not null check(btrim(name)<>'' and length(name)<=200), campaign text not null default '', invoice_no text not null default '',
  from_on date not null, to_on date not null, as_of date not null,
  invoice_amount numeric(12,2) not null check(invoice_amount>=0), daily numeric(12,2) not null default 0 check(daily>=0), tax_pct numeric(5,2) not null default 10 check(tax_pct between 0 and 100),
  messages int not null check(messages>=0), spend numeric(12,2) not null check(spend>=0), reach int not null check(reach>=0), impressions int not null,
  created_by uuid references public.profiles(id) on delete set null, created_at timestamptz not null default now(),
  check(to_on>=from_on), check(impressions>=reach));
create or replace function app.boost_no() returns trigger language plpgsql security definer set search_path='' as $$
declare b text:='RPT-'||to_char(app.today(),'YYYY-MMDD'); k int;
begin
  perform pg_advisory_xact_lock(727002);
  select max(case when no=b then 1 else substr(no,length(b)+2)::int end) into k from public.boost_reports where no ~ ('^'||b||'(-[0-9]{1,6})?$');
  new.no:=b||case when k is null then '' else '-'||lpad((k+1)::text,2,'0') end; new.date:=app.today(); new.created_by:=auth.uid(); new.created_at:=now(); return new;
end$$;
drop trigger if exists boost_no on public.boost_reports;
create trigger boost_no before insert on public.boost_reports for each row execute function app.boost_no();
-- ភ្ជាប់របាយការណ៍ទៅអតិថិជន ដើម្បីបូកសរុបប្រចាំខែ។ បើមិនបានជ្រើស រកតាមលេខវិក្កយបត្រ
alter table public.boost_reports add column if not exists customer_id uuid references public.customers(id),add column if not exists job_id uuid references public.jobs(id) on delete set null;
alter table public.customers add column if not exists boost_pay text not null default 'pre';
do $$begin alter table public.customers add constraint customers_boost_pay check(boost_pay in('pre','post')); exception when duplicate_object then null; end$$;
create index if not exists boost_reports_customer on public.boost_reports(customer_id,to_on);
create or replace function app.boost_customer() returns trigger language plpgsql security definer set search_path='' as $$
begin
  -- ភ្ជាប់នឹងការងារបូស បើវិក្កយបត្រនោះមានបូសតែមួយ
  if new.job_id is null and btrim(new.invoice_no)<>'' and (tg_op='INSERT' or new.invoice_no is distinct from old.invoice_no) then
    select min(j.id::text)::uuid into new.job_id from public.jobs j join public.invoices i on i.id=j.invoice_id where i.no=ltrim(btrim(new.invoice_no),'#') and j.grp='boost' and j.status<>'cancel' having count(*)=1;
  end if;
  if new.job_id is not null then select customer_id into new.customer_id from public.jobs where id=new.job_id;
  elsif new.customer_id is null then select customer_id into new.customer_id from public.invoices where no=ltrim(btrim(new.invoice_no),'#'); end if;
  return new;
end$$;
revoke all on function app.boost_customer() from public,anon,authenticated;
drop trigger if exists boost_customer on public.boost_reports;
create trigger boost_customer before insert or update on public.boost_reports for each row execute function app.boost_customer();
drop trigger if exists audit on public.boost_reports;
update public.boost_reports r set customer_id=i.customer_id,job_id=(select min(j.id::text)::uuid from public.jobs j where j.invoice_id=i.id and j.grp='boost' and j.status<>'cancel' having count(*)=1) from public.invoices i where r.customer_id is null and i.no=ltrim(btrim(r.invoice_no),'#');
create trigger audit after update or delete on public.boost_reports for each row execute function app.audit();
-- មានតែម្ចាស់ និងអ្នកគ្រប់គ្រង ព្រោះមានចំណាយផ្សាយ និងប្រាក់នៅសល់
alter table public.boost_reports enable row level security;
revoke all on public.boost_reports from anon,authenticated;
drop policy if exists w on public.boost_reports;
create policy w on public.boost_reports for all to authenticated using (app.mgr()) with check (app.mgr());
grant select,delete on public.boost_reports to authenticated;
grant insert(customer_id,job_id,name,campaign,invoice_no,from_on,to_on,as_of,invoice_amount,daily,tax_pct,messages,spend,reach,impressions),
  update(customer_id,job_id,name,campaign,invoice_no,from_on,to_on,as_of,invoice_amount,daily,tax_pct,messages,spend,reach,impressions) on public.boost_reports to authenticated;

-- ម្ចាស់កំណត់ពាក្យសម្ងាត់បណ្តោះអាសន្នឱ្យបុគ្គលិក។ ឧបករណ៍ចាស់ៗរបស់គាត់ត្រូវចូលម្តងទៀត។
create or replace function public.set_staff_password(p_id uuid,p_pw text) returns void language plpgsql security definer set search_path='' as $$
declare n text;
begin
  if not app.owner() then raise exception 'គ្មានសិទ្ធិ'; end if;
  select name into n from public.profiles where id=p_id and role<>'owner';
  if n is null then raise exception 'កំណត់បានតែគណនីបុគ្គលិក ឬអ្នកគ្រប់គ្រង'; end if;
  if p_pw is null or length(p_pw)<8 or octet_length(p_pw)>72 then raise exception 'ពាក្យសម្ងាត់ត្រូវមានយ៉ាងតិច 8 តួ និងមិនវែងពេក'; end if;
  update auth.users set encrypted_password=extensions.crypt(p_pw,extensions.gen_salt('bf',10)),updated_at=now() where id=p_id;
  delete from auth.sessions where user_id=p_id;
  insert into public.audit_log(who,tbl,op,before,after) values(auth.uid(),'profiles','UPDATE',jsonb_build_object('name',n),jsonb_build_object('name',n,'password','***'));
end$$;
revoke all on function public.set_staff_password(uuid,text) from public,anon;
grant execute on function public.set_staff_password(uuid,text) to authenticated;
revoke all on function app.boost_no() from public,anon,authenticated;

-- ពាក្យស្លោក និងហត្ថលេខាលើវិក្កយបត្រ
alter table public.settings add column if not exists tagline text not null default 'RECOVER / SECURE / GROW', add column if not exists signature text, add column if not exists issuer text not null default '';
do $$begin
  alter table public.settings add constraint settings_sig check (length(tagline)<=100 and length(issuer)<=100 and (signature is null or (signature ~ '^data:image/(png|jpeg|webp);base64,' and length(signature)<400000)));
exception when duplicate_object then null; end$$;
-- លេខវិក្កយបត្រតាមថ្ងៃ៖ INV-2026-1221 បន្ទាប់ INV-2026-1221-02។ មិនប្រើលេខដដែលទេ។
create or replace function app.next_invoice() returns text language plpgsql security definer set search_path='' as $$
declare b text:='INV-'||to_char(app.today(),'YYYY-MMDD'); k int;
begin
  perform pg_advisory_xact_lock(727003);
  select max(case when no=b then 1 else substr(no,length(b)+2)::int end) into k from public.invoices where no ~ ('^'||b||'(-[0-9]{1,6})?$');
  return b||case when k is null then '' when k<99 then '-'||lpad((k+1)::text,2,'0') else '-'||(k+1) end;
end$$;
revoke all on function app.next_invoice() from public,anon,authenticated;
-- ថ្លៃសេវាបូស គិតប្រចាំខែ
insert into public.lists(kind,name,name_en,grp,monthly) select 'service','សេវាបូសប្រចាំខែ','Monthly boost service','manage',true
where not exists(select 1 from public.lists where kind='service' and name='សេវាបូសប្រចាំខែ');

-- ---------- កំណែ 9.3៖ ការកំណត់សេវា (ថ្ងៃធ្វើ ធានា ជំហាន ចំណាំ) និងការកំណត់ហាង (សារ ថ្ងៃលំនាំដើម) ----------
-- បុគ្គលិកអានបាន ដូច្នេះកុំដាក់ថ្លៃដើម ឬចំណេញក្នុងនេះ
alter table public.lists add column if not exists opts jsonb not null default '{}';
alter table public.settings add column if not exists prefs jsonb not null default '{}';
do $$begin alter table public.lists add constraint lists_opts check(jsonb_typeof(opts)='object' and length(opts::text)<8000); exception when duplicate_object then null; end$$;
do $$begin alter table public.settings add constraint settings_prefs check(jsonb_typeof(prefs)='object' and length(prefs::text)<20000); exception when duplicate_object then null; end$$;

-- ---------- កំណែ 9.6៖ ចំណាយថេររាល់ខែ (ជួល ទឹក ភ្លើង ប្រាក់ខែ)។ បុគ្គលិកមើលមិនឃើញ ----------
create table if not exists public.bills(
  id uuid primary key default gen_random_uuid(), name text not null check(btrim(name)<>'' and length(name)<=80),
  category text not null check(length(category)<=120), amount numeric(12,2) not null default 0 check(amount>=0), due_day int not null check(due_day between 1 and 31),
  start_on date not null default date_trunc('month',now())::date, active boolean not null default true, note text not null default '' check(length(note)<=300),
  created_by uuid default auth.uid() references public.profiles(id) on delete set null, created_at timestamptz not null default now());
insert into public.lists(kind,name) select 'expense',x from unnest(array['ថ្លៃជួល Office','ថ្លៃភ្លើង','ថ្លៃទឹក']) x where not exists(select 1 from public.bills) on conflict(kind,name) do nothing;
alter table public.expenses add column if not exists bill_id uuid references public.bills(id) on delete restrict, add column if not exists bill_month date;
do $$begin alter table public.expenses add constraint expenses_bill check((bill_id is null)=(bill_month is null) and (bill_month is null or extract(day from bill_month)=1)); exception when duplicate_object then null; end$$;
create unique index if not exists expenses_bill_once on public.expenses(bill_id,bill_month) where bill_id is not null;
alter table public.bills enable row level security;
revoke all on public.bills from anon,authenticated;
drop policy if exists w on public.bills;
create policy w on public.bills for all to authenticated using (app.mgr()) with check (app.mgr());
grant select,insert,update on public.bills to authenticated;
drop trigger if exists audit on public.bills;
create trigger audit after update or delete on public.bills for each row execute function app.audit();

-- 9.6៖ សារស្រាប់ដែលអ្នកគ្រប់គ្រងកែ ឬបន្ថែម រក្សាក្នុង lists (kind = reply)
alter table public.lists drop constraint if exists lists_kind_check;
alter table public.lists add constraint lists_kind_check check (kind in ('service','platform','source','expense','reply'));

-- 9.6៖ ព័ត៌មានលម្អិតអតិថិជន៖ មកពីផេកណា តំណទំនាក់ទំនង ផេករបស់ភ្ញៀវ
alter table public.customers add column if not exists info jsonb not null default '{}';
do $$begin alter table public.customers add constraint customers_info check(jsonb_typeof(info)='object' and length(info::text)<4000); exception when duplicate_object then null; end$$;
drop view if exists public.customers_v;
create view public.customers_v with (security_invoker=true) as
select c.*,x.n,x.total,x.owe,x.last,lower(concat_ws(' ',c.name,c.contact,c.note,(select string_agg(e.value,' ') from jsonb_each_text(c.info) e))) search
from public.customers c cross join lateral (
  select count(*) filter(where status<>'cancel') n,coalesce(sum(price+vat) filter(where status<>'cancel'),0) total,coalesce(sum(balance),0) owe,max(date) last
  from public.jobs_v j where j.customer_id=c.id) x;
revoke all on public.customers_v from anon,authenticated;
grant select on public.customers_v to authenticated;

-- ---------- កំណែ 10.0៖ Profile បុគ្គលិក និងប្រាក់ខែ។ បុគ្គលិកមើលបានតែរបស់ខ្លួន ----------
create table if not exists public.staff_info(
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  position text not null default '' check(length(position)<=80), phone text not null default '' check(length(phone)<=40), start_on date,
  salary numeric(12,2) not null default 0 check(salary>=0), pay_day int not null default 28 check(pay_day between 1 and 28),
  address text not null default '' check(length(address)<=200), emergency text not null default '' check(length(emergency)<=120), note text not null default '' check(length(note)<=500));
create table if not exists public.staff_pay(
  id uuid primary key default gen_random_uuid(), profile_id uuid not null references public.profiles(id) on delete restrict,
  month date not null check(extract(day from month)=1), kind text not null check(kind in('base','comm','bonus','deduct','pay')),
  amount numeric(12,2) not null check(amount>0), on_date date not null default app.today(), method text not null default '' check(method in('','cash','khqr','bank')),
  note text not null default '' check(length(note)<=200), expense_id uuid references public.expenses(id) on delete cascade,
  created_by uuid references public.profiles(id) on delete set null, created_at timestamptz not null default now());
create unique index if not exists staff_pay_base on public.staff_pay(profile_id,month) where kind='base';
create index if not exists staff_pay_month on public.staff_pay(month);
-- ម្ចាស់កត់បានគ្រប់គ្នា។ អ្នកគ្រប់គ្រងកត់បានតែបុគ្គលិកធម្មតា មិនមែនខ្លួនឯង
create or replace function app.can_pay(t uuid) returns boolean language sql stable security definer set search_path='' as
$$select app.owner() or (app.mgr() and exists(select 1 from public.profiles where id=t and role='staff'))$$;
-- កត់លើកដំបូងក្នុងខែ៖ ចាប់ទុកប្រាក់គោលខែនោះ។ បើកប្រាក់៖ កត់ចូលចំណាយក្នុងពេលតែមួយ
create or replace function app.staff_pay_in() returns trigger language plpgsql security definer set search_path='' as $$
declare i record; n text;
begin
  new.created_by:=auth.uid(); new.created_at:=now(); new.expense_id:=null;
  if new.kind<>'pay' then new.method:=''; end if;
  if new.kind<>'base' then
    select salary,start_on into i from public.staff_info where profile_id=new.profile_id;
    if found and i.salary>0 and (i.start_on is null or date_trunc('month',i.start_on)::date<=new.month) then
      insert into public.staff_pay(profile_id,month,kind,amount,on_date) values(new.profile_id,new.month,'base',i.salary,new.on_date) on conflict do nothing;
    end if;
  end if;
  if new.kind='pay' then
    select name into n from public.profiles where id=new.profile_id;
    insert into public.expenses(date,category,descr,amount,created_by) values(new.on_date,'ប្រាក់ខែ','ប្រាក់ខែ '||n||' '||to_char(new.month,'MM/YYYY'),new.amount,auth.uid()) returning id into new.expense_id;
  end if;
  return new;
end$$;
drop trigger if exists pay_in on public.staff_pay;
create trigger pay_in before insert on public.staff_pay for each row execute function app.staff_pay_in();
create or replace function app.staff_pay_out() returns trigger language plpgsql security definer set search_path='' as $$
begin if old.expense_id is not null then delete from public.expenses where id=old.expense_id; end if; return null; end$$;
drop trigger if exists pay_out on public.staff_pay;
create trigger pay_out after delete on public.staff_pay for each row execute function app.staff_pay_out();
-- កែចំណាយប្រាក់ខែនៅទំព័រចំណាយ៖ Profile ប្តូរតាម
create or replace function app.staff_pay_sync() returns trigger language plpgsql security definer set search_path='' as $$
begin update public.staff_pay set amount=new.amount,on_date=new.date where expense_id=new.id; return null; end$$;
drop trigger if exists pay_sync on public.expenses;
create trigger pay_sync after update of amount,date on public.expenses for each row execute function app.staff_pay_sync();
alter table public.customers add column if not exists created_by uuid references public.profiles(id) on delete set null;
create or replace function app.customer_by() returns trigger language plpgsql security definer set search_path='' as $$
begin if auth.uid() is not null then new.created_by:=(select id from public.profiles where id=auth.uid()); end if; return new; end$$;
drop trigger if exists by_who on public.customers;
create trigger by_who before insert on public.customers for each row execute function app.customer_by();
do $$declare t text; p record; begin
  foreach t in array array['staff_info','staff_pay'] loop
    execute format('alter table public.%I enable row level security',t);
    execute format('revoke all on public.%I from anon,authenticated',t);
    for p in select policyname from pg_policies where schemaname='public' and tablename=t loop execute format('drop policy %I on public.%I',p.policyname,t); end loop;
    execute format('create policy r on public.%I for select to authenticated using (app.mgr() or (app.member() and profile_id=auth.uid()))',t);
    execute format('create policy i on public.%I for insert to authenticated with check (app.can_pay(profile_id))',t);
    execute format('drop trigger if exists audit on public.%I',t);
    execute format('create trigger audit after update or delete on public.%I for each row execute function app.audit()',t);
  end loop; end$$;
create policy u on public.staff_info for update to authenticated using (app.can_pay(profile_id)) with check (app.can_pay(profile_id));
create policy d on public.staff_pay for delete to authenticated using (app.can_pay(profile_id));
grant select,insert,update on public.staff_info to authenticated;
grant select,insert(profile_id,month,kind,amount,on_date,method,note),delete on public.staff_pay to authenticated;
drop policy if exists r on public.staff_rates;
create policy r on public.staff_rates for select to authenticated using (app.mgr() or (app.member() and profile_id=auth.uid()));
create index if not exists audit_who on public.audit_log(who,at);
create index if not exists audit_customer on public.audit_log((before->>'customer_id'));

-- 10.0៖ កម្រៃបុគ្គលិកតាមសេវា
alter table public.staff_rates add column if not exists rule jsonb not null default '{}';
do $$begin alter table public.staff_rates add constraint staff_rates_rule check(jsonb_typeof(rule)='object' and length(rule::text)<2000); exception when duplicate_object then null; end$$;
-- 10.0៖ អ្នកណែនាំ។ បុគ្គលិកឃើញតែឈ្មោះ ដើម្បីជ្រើស។ កម្រៃ និងការបើកប្រាក់ ឃើញតែអ្នកគ្រប់គ្រង
create table if not exists public.referrers(
  id uuid primary key default gen_random_uuid(), name text not null check(btrim(name)<>'' and length(name)<=80), contact text not null default '' check(length(contact)<=120),
  active boolean not null default true, created_at timestamptz not null default now());
create unique index if not exists referrers_name on public.referrers(lower(name));
create table if not exists public.ref_terms(
  ref_id uuid primary key references public.referrers(id) on delete cascade, rule jsonb not null default '{}' check(jsonb_typeof(rule)='object' and length(rule::text)<2000), note text not null default '' check(length(note)<=300));
create table if not exists public.ref_pay(
  id uuid primary key default gen_random_uuid(), ref_id uuid not null references public.referrers(id) on delete restrict,
  amount numeric(12,2) not null check(amount>0), on_date date not null, method text not null default 'cash' check(method in('cash','khqr','bank')), note text not null default '' check(length(note)<=200),
  expense_id uuid references public.expenses(id) on delete cascade, created_by uuid references public.profiles(id) on delete set null, created_at timestamptz not null default now());
create table if not exists public.ref_items(
  job_id uuid primary key references public.jobs(id) on delete cascade, pay_id uuid not null references public.ref_pay(id) on delete cascade, amount numeric(12,2) not null check(amount>0));
create index if not exists ref_items_pay on public.ref_items(pay_id);
alter table public.customers add column if not exists ref_id uuid references public.referrers(id) on delete set null;
create index if not exists customers_ref on public.customers(ref_id) where ref_id is not null;
insert into public.lists(kind,name) values('expense','កម្រៃអ្នកណែនាំ') on conflict(kind,name) do nothing;
-- បុគ្គលិកជ្រើសអ្នកណែនាំបានតែពេលបង្កើត។ ប្តូរក្រោយ ត្រូវអ្នកគ្រប់គ្រង
create or replace function app.customer_ref() returns trigger language plpgsql security definer set search_path='' as $$
begin if new.ref_id is distinct from old.ref_id and auth.uid() is not null and not app.mgr() then raise exception 'មានតែអ្នកគ្រប់គ្រងទេ ដែលអាចប្តូរអ្នកណែនាំ'; end if; new.created_by:=coalesce(old.created_by,new.created_by); return new; end$$;
drop trigger if exists ref_guard on public.customers;
create trigger ref_guard before update of ref_id,created_by on public.customers for each row execute function app.customer_ref();
create or replace function public.pay_referrer(p jsonb) returns uuid language plpgsql security definer set search_path='' as $$
declare rid uuid:=(p->>'ref_id')::uuid; it jsonb; j record; pid uuid; eid uuid; tot numeric:=0; n text; a numeric; d date:=coalesce(nullif(p->>'on_date','')::date,app.today());
begin
  if not app.mgr() then raise exception 'គ្មានសិទ្ធិ'; end if;
  select name into n from public.referrers where id=rid for update;
  if n is null then raise exception 'រកមិនឃើញអ្នកណែនាំ'; end if;
  if jsonb_typeof(p->'items') is distinct from 'array' or jsonb_array_length(p->'items') not between 1 and 500 then raise exception 'សូមជ្រើសការងារយ៉ាងតិចមួយ'; end if;
  select coalesce(sum(round((x->>'amount')::numeric,2)),0) into tot from jsonb_array_elements(p->'items') x;
  if tot<=0 then raise exception 'ចំនួនមិនត្រឹមត្រូវ'; end if;
  insert into public.expenses(date,category,descr,amount,created_by) values(d,'កម្រៃអ្នកណែនាំ','កម្រៃអ្នកណែនាំ '||n,tot,auth.uid()) returning id into eid;
  insert into public.ref_pay(ref_id,amount,on_date,method,note,expense_id,created_by) values(rid,tot,d,coalesce(nullif(p->>'method',''),'cash'),left(coalesce(p->>'note',''),200),eid,auth.uid()) returning id into pid;
  for it in select * from jsonb_array_elements(p->'items') loop
    a:=round((it->>'amount')::numeric,2);
    select x.id,x.status,x.price+x.vat-coalesce((select sum(amount) from public.payments y where y.job_id=x.id),0) bal,c.ref_id into j from public.jobs x join public.customers c on c.id=x.customer_id where x.id=(it->>'job_id')::uuid;
    if not found or j.ref_id is distinct from rid or j.status='cancel' or j.bal>0 or a<=0 then raise exception 'ការងារនេះមិនអាចបើកកម្រៃបានទេ'; end if;
    if exists(select 1 from public.ref_items where job_id=j.id) then raise exception 'ការងារនេះបានបើកកម្រៃរួចហើយ'; end if;
    insert into public.ref_items(job_id,pay_id,amount) values(j.id,pid,a);
  end loop;
  return pid;
end$$;
revoke all on function public.pay_referrer(jsonb) from public,anon;
grant execute on function public.pay_referrer(jsonb) to authenticated;
create or replace function app.ref_pay_out() returns trigger language plpgsql security definer set search_path='' as $$
begin if old.expense_id is not null then delete from public.expenses where id=old.expense_id; end if; return null; end$$;
drop trigger if exists pay_out on public.ref_pay;
create trigger pay_out after delete on public.ref_pay for each row execute function app.ref_pay_out();
create or replace function app.staff_pay_sync() returns trigger language plpgsql security definer set search_path='' as $$
begin update public.staff_pay set amount=new.amount,on_date=new.date where expense_id=new.id; update public.ref_pay set amount=new.amount,on_date=new.date where expense_id=new.id; return null; end$$;
do $$declare t text; p record; begin
  foreach t in array array['referrers','ref_terms','ref_pay','ref_items'] loop
    execute format('alter table public.%I enable row level security',t);
    execute format('revoke all on public.%I from anon,authenticated',t);
    for p in select policyname from pg_policies where schemaname='public' and tablename=t loop execute format('drop policy %I on public.%I',p.policyname,t); end loop;
    execute format('create policy w on public.%I for all to authenticated using (app.mgr()) with check (app.mgr())',t);
    execute format('drop trigger if exists audit on public.%I',t);
    execute format('create trigger audit after update or delete on public.%I for each row execute function app.audit()',t);
    execute format('grant select on public.%I to authenticated',t);
  end loop; end$$;
create policy r on public.referrers for select to authenticated using (app.member());
grant insert(name,contact,active),update(name,contact,active) on public.referrers to authenticated;
grant insert,update on public.ref_terms to authenticated;
grant delete on public.ref_pay to authenticated;
drop view if exists public.customers_v;
create view public.customers_v with (security_invoker=true) as
select c.*,x.n,x.total,x.owe,x.last,lower(concat_ws(' ',c.name,c.contact,c.note,(select string_agg(e.value,' ') from jsonb_each_text(c.info) e))) search
from public.customers c cross join lateral (
  select count(*) filter(where status<>'cancel') n,coalesce(sum(price+vat) filter(where status<>'cancel'),0) total,coalesce(sum(balance),0) owe,max(date) last
  from public.jobs_v j where j.customer_id=c.id) x;
revoke all on public.customers_v from anon,authenticated;
grant select on public.customers_v to authenticated;

grant execute on function app.can_pay(uuid) to authenticated;
-- 10.0៖ Partner ឬ Agency និងថ្លៃដើមតាមសេវា (ឃើញតែអ្នកគ្រប់គ្រង)
create table if not exists public.partners(
  id uuid primary key default gen_random_uuid(), name text not null check(btrim(name)<>'' and length(name)<=80), contact text not null default '' check(length(contact)<=120),
  note text not null default '' check(length(note)<=300), active boolean not null default true, created_at timestamptz not null default now());
create unique index if not exists partners_name on public.partners(lower(name));
create table if not exists public.svc_costs(
  service_id bigint primary key references public.lists(id) on delete cascade, partner_id uuid references public.partners(id) on delete restrict,
  cost numeric(12,2) not null default 0 check(cost>=0), unit text not null default '$' check(unit in('$','%')), check(unit='$' or cost<=100));
create table if not exists public.partner_pay(
  id uuid primary key default gen_random_uuid(), partner_id uuid not null references public.partners(id) on delete restrict, amount numeric(12,2) not null check(amount>0),
  on_date date not null, method text not null default 'cash' check(method in('cash','khqr','bank')), note text not null default '' check(length(note)<=200),
  created_by uuid references public.profiles(id) on delete set null, created_at timestamptz not null default now());
alter table public.job_costs add column if not exists partner_id uuid references public.partners(id) on delete restrict;
alter table public.job_costs add column if not exists partner_cost numeric(12,2) not null default 0;
alter table public.job_costs add column if not exists pay_id uuid references public.partner_pay(id) on delete set null;
do $$begin alter table public.job_costs add constraint job_costs_partner check(partner_cost>=0 and partner_cost<=cost and (partner_id is not null or partner_cost=0)); exception when duplicate_object then null; end$$;
create index if not exists job_costs_partner_i on public.job_costs(partner_id) where partner_id is not null;
create index if not exists job_costs_pay_i on public.job_costs(pay_id) where pay_id is not null;
-- ថ្លៃដើមដែលបានបង់ Partner រួច មិនអាចកែបានទេ លុះត្រាលុបការបង់ប្រាក់នោះសិន
create or replace function app.job_cost_guard() returns trigger language plpgsql set search_path='' as $$
begin
  if current_user in('authenticated','anon') then
    if tg_op='INSERT' then new.pay_id:=null; else
      if new.pay_id is distinct from old.pay_id then raise exception 'គ្មានសិទ្ធិ'; end if;
      if old.pay_id is not null and (new.partner_id is distinct from old.partner_id or new.partner_cost<>old.partner_cost) then raise exception 'បានបង់ Partner រួច។ សូមលុបការបង់ប្រាក់នោះសិន'; end if;
    end if;
  end if; return new; end$$;
drop trigger if exists cost_guard on public.job_costs;
create trigger cost_guard before insert or update on public.job_costs for each row execute function app.job_cost_guard();
-- ការងារថ្មីយកថ្លៃដើមពីសេវាស្វ័យប្រវត្តិ ទោះបុគ្គលិកជាអ្នកលក់ក៏ដោយ
create or replace function app.job_svc_cost() returns trigger language plpgsql security definer set search_path='' as $$
declare c record; b numeric; a numeric; begin
  if new.stock_id is not null or new.date<>app.today() or new.issue='ទូទាត់ចំណាយបូស' then return null; end if;
  select s.*,l.grp into c from public.svc_costs s join public.lists l on l.id=s.service_id where l.kind='service' and l.name=new.service;
  if not found or c.cost<=0 then return null; end if;
  b:=new.price; if c.grp='boost' and new.details->>'budget' ~ '^[0-9]{1,8}(\.[0-9]{1,2})?$' then b:=greatest(0,b-(new.details->>'budget')::numeric); end if;
  a:=case when c.unit='%' then round(b*c.cost/100,2) else c.cost end;
  if a>0 then insert into public.job_costs(job_id,cost,partner_id,partner_cost) values(new.id,a,c.partner_id,case when c.partner_id is null then 0 else a end) on conflict(job_id) do nothing; end if;
  return null; end$$;
drop trigger if exists svc_cost on public.jobs;
create trigger svc_cost after insert on public.jobs for each row execute function app.job_svc_cost();
create or replace function public.pay_partner(p jsonb) returns uuid language plpgsql security definer set search_path='' as $$
declare rid uuid:=(p->>'partner_id')::uuid; ids uuid[]; pid uuid; tot numeric; n int; begin
  if not app.mgr() then raise exception 'គ្មានសិទ្ធិ'; end if;
  if jsonb_typeof(p->'jobs') is distinct from 'array' then raise exception 'សូមជ្រើសការងារយ៉ាងតិចមួយ'; end if;
  select array_agg(distinct x::uuid) into ids from jsonb_array_elements_text(p->'jobs') x;
  if ids is null then raise exception 'សូមជ្រើសការងារយ៉ាងតិចមួយ'; end if;
  perform 1 from public.job_costs where job_id=any(ids) order by job_id for update;
  select count(*),coalesce(sum(partner_cost),0) into n,tot from public.job_costs where job_id=any(ids) and partner_id=rid and pay_id is null and partner_cost>0;
  if n<>array_length(ids,1) then raise exception 'ការងារខ្លះបានបង់ Partner រួចហើយ។ សូមបើកឡើងវិញ'; end if;
  if round((p->>'amount')::numeric,2) is distinct from tot then raise exception 'ចំនួនបានប្តូរ។ សូមបើកឡើងវិញ'; end if;
  insert into public.partner_pay(partner_id,amount,on_date,method,note,created_by) values(rid,tot,coalesce(nullif(p->>'on_date','')::date,app.today()),coalesce(nullif(p->>'method',''),'cash'),left(coalesce(p->>'note',''),200),auth.uid()) returning id into pid;
  update public.job_costs set pay_id=pid where job_id=any(ids);
  return pid; end$$;
revoke all on function public.pay_partner(jsonb) from public,anon;
grant execute on function public.pay_partner(jsonb) to authenticated;
do $$declare t text; p record; begin
  foreach t in array array['partners','svc_costs','partner_pay'] loop
    execute format('alter table public.%I enable row level security',t);
    execute format('revoke all on public.%I from anon,authenticated',t);
    for p in select policyname from pg_policies where schemaname='public' and tablename=t loop execute format('drop policy %I on public.%I',p.policyname,t); end loop;
    execute format('create policy w on public.%I for all to authenticated using (app.mgr()) with check (app.mgr())',t);
    execute format('drop trigger if exists audit on public.%I',t);
    execute format('create trigger audit after update or delete on public.%I for each row execute function app.audit()',t);
    execute format('grant select on public.%I to authenticated',t);
  end loop; end$$;
grant insert(name,contact,note,active),update(name,contact,note,active) on public.partners to authenticated;
grant insert,update on public.svc_costs to authenticated;
grant delete on public.partner_pay to authenticated;

-- ---------- 10.2 សងប្រាក់វិញ ----------
-- ការសងវិញ = ជួរ payments ដែលមានចំនួនដក។ ដូច្នេះប្រាក់ទទួលបាន និងការបិទបញ្ជីថយនៅថ្ងៃសង មិនមែនថ្ងៃលក់
alter table public.payments add column if not exists note text not null default '';
alter table public.payments drop constraint if exists payments_amount_check;
alter table public.payments add constraint payments_amount_check check(amount<>0);
create or replace function public.refund_payment(p_job uuid,p_amount numeric,p_currency text,p_method text,p_note text) returns void
language plpgsql security definer set search_path='' as $$
declare j public.jobs; pd numeric; a numeric; t numeric; np numeric; r numeric:=(select rate from public.settings); c text;
begin
  if not app.mgr() then raise exception 'មានតែអ្នកគ្រប់គ្រងទេ ដែលអាចសងប្រាក់វិញ'; end if;
  select * into j from public.jobs where id=p_job for update;
  if not found then raise exception 'រកមិនឃើញការងារ'; end if;
  if p_amount is null or p_amount<=0 or p_amount>=1e11 then raise exception 'ចំនួនប្រាក់មិនត្រឹមត្រូវ'; end if;
  select coalesce(sum(amount),0) into pd from public.payments where job_id=p_job;
  a:=case p_currency when 'KHR' then round(p_amount/r,2) else round(p_amount,2) end;
  if p_currency='KHR' and abs(a-pd)<=0.03 then a:=pd; end if;
  if a<=0 then raise exception 'ចំនួនប្រាក់មិនត្រឹមត្រូវ'; end if;
  if a>pd then raise exception 'ចំនួនសងលើសពីប្រាក់ដែលបានបង់'; end if;
  if j.status<>'cancel' then
    t:=j.price+j.vat-a;
    if t<=0 then raise exception 'បើសងវិញទាំងអស់ សូមប្តូរស្ថានភាពការងារទៅ បោះបង់ ជាមុន'; end if;
    -- តម្លៃថ្មីដែលបូក VAT ហើយស្មើនឹងសរុបថ្មីពិតប្រាកដ
    select x into np from (select round(t/(1+j.vat_rate/100),2)+g*0.01 x from generate_series(-1,1) g) q where x>=0 and x+round(x*j.vat_rate/100,2)=t limit 1;
    if np is null then raise exception 'VAT បង្គត់មិនត្រូវ។ សូមបន្ថែម ឬបន្ថយចំនួនសង 0.01'; end if;
  end if;
  insert into public.payments(job_id,amount,currency,original,rate,method,date,created_by,note)
  values(p_job,-a,p_currency,-p_amount,r,p_method,app.today(),auth.uid(),left(btrim(coalesce(p_note,'')),200));
  if np is not null then update public.jobs set price=np where id=p_job; end if;
  select name into c from public.customers where id=j.customer_id;
  perform app.tg(format(E'↩️ សងប្រាក់វិញ %s\n%s, %s\nដោយ %s',app.usd(a),j.no,c,(select name from public.profiles where id=auth.uid())));
end$$;
revoke all on function public.refund_payment(uuid,numeric,text,text,text) from public,anon;
grant execute on function public.refund_payment(uuid,numeric,text,text,text) to authenticated;
-- លុបការបង់ប្រាក់មិនត្រូវធ្វើឱ្យសរុបខុស
create or replace function app.pay_del() returns trigger language plpgsql security definer set search_path='' as $$
declare s numeric; j public.jobs;
begin
  select * into j from public.jobs where id=old.job_id;
  if not found then return null; end if;
  select coalesce(sum(amount),0) into s from public.payments where job_id=old.job_id;
  if s<0 then raise exception 'សូមលុបការសងប្រាក់វិញជាមុន'; end if;
  if old.amount<0 and j.status<>'cancel' and s>j.price+j.vat then raise exception 'សូមដាក់តម្លៃការងារឡើងវិញជាមុន រួចលុប'; end if;
  return null;
end$$;
drop trigger if exists pay_del on public.payments;
create trigger pay_del after delete on public.payments for each row execute function app.pay_del();

-- ---------- 10.3 កម្រៃជើងសារតាមសេវា ----------
-- skey = lists.id របស់សេវា ឬ page សម្រាប់លក់ផេក។ ម្ចាស់កំណត់ បុគ្គលិកមើលឃើញ (ដើម្បីឃើញរបៀបគណនារបស់ខ្លួន)
create table if not exists public.comm_rates(skey text primary key check(skey='page' or skey ~ '^[0-9]{1,18}$'),pct numeric(5,2) not null check(pct between 0 and 100));
alter table public.comm_rates enable row level security;
revoke all on public.comm_rates from anon,authenticated;
drop policy if exists r on public.comm_rates; create policy r on public.comm_rates for select to authenticated using (app.member());
drop policy if exists i on public.comm_rates; create policy i on public.comm_rates for insert to authenticated with check (app.owner());
drop policy if exists u on public.comm_rates; create policy u on public.comm_rates for update to authenticated using (app.owner()) with check (app.owner());
grant select,insert,update on public.comm_rates to authenticated;
drop trigger if exists audit on public.comm_rates; create trigger audit after update or delete on public.comm_rates for each row execute function app.audit();
alter table public.staff_rates drop constraint if exists staff_rates_rule;
alter table public.staff_rates add constraint staff_rates_rule check(jsonb_typeof(rule)='object' and length(rule::text)<8000);
alter table public.ref_terms drop constraint if exists ref_terms_rule_check;
alter table public.ref_terms add constraint ref_terms_rule_check check(jsonb_typeof(rule)='object' and length(rule::text)<8000);

-- ---------- 10.5 ABA PayWay (QR តាមចំនួនពិត) ----------
-- Merchant ID និង API key មិននៅក្នុង database ទេ។ វានៅក្នុង Edge Functions > Secrets។
-- payway៖ off = បិទ, test = PayWay សាកល្បង (ម្ចាស់ប្រើបានតែម្នាក់), live = ប្រើពិត
alter table public.settings add column if not exists payway text not null default 'off';
alter table public.settings drop constraint if exists settings_payway_check;
alter table public.settings add constraint settings_payway_check check(payway in('off','test','live'));
create table if not exists public.payway_tx(
  tran_id text primary key check(tran_id ~ '^P[0-9A-F]{19}$'),
  invoice_id uuid not null references public.invoices(id) on delete cascade, job_id uuid references public.jobs(id) on delete cascade,
  amount numeric(12,2) not null check(amount>0), status text not null default 'new' check(status in('new','pending','paid','over','review','closed','failed','expired')),
  test boolean not null default false, received numeric(12,2), extra numeric(12,2) not null default 0, apv text not null default '', note text not null default '',
  created_by uuid references public.profiles(id) on delete set null, created_at timestamptz not null default now(), paid_at timestamptz);
create index if not exists payway_tx_inv on public.payway_tx(invoice_id);
create index if not exists payway_tx_open on public.payway_tx(created_at) where status in('new','pending');
alter table public.payway_tx enable row level security;
revoke all on public.payway_tx from anon,authenticated;
drop policy if exists r on public.payway_tx; create policy r on public.payway_tx for select to authenticated using (app.member());
grant select on public.payway_tx to authenticated;
grant select on public.payway_tx to service_role;

create or replace function public.payway_owner() returns boolean language sql stable security definer set search_path='' as $$select app.owner()$$;

-- អ្នកគ្រប់គ្រងបានដោះស្រាយប្រាក់លើស ឬចំនួនមិនត្រូវគ្នារួច
create or replace function public.payway_done(p_tran text) returns void language plpgsql security definer set search_path='' as $$
begin
  if not app.mgr() then raise exception 'គ្មានសិទ្ធិ'; end if;
  update public.payway_tx set status='paid',note=left(btrim(note||' checked by '||coalesce((select name from public.profiles where id=auth.uid()),'')),300) where tran_id=p_tran and status in('over','review');
end$$;
revoke all on function public.payway_owner(),public.payway_done(text) from public,anon,authenticated;
grant execute on function public.payway_owner(),public.payway_done(text) to authenticated;

-- ---------- 10.6 PayWay ពេញលេញ៖ រៀល បង់តាមតំណ និងសងប្រាក់វិញ ----------
alter table public.settings add column if not exists pay_link boolean not null default false;
create or replace function app.payway_guard() returns trigger language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is not null and not app.owner() then raise exception 'មានតែម្ចាស់ទេ ដែលអាចធ្វើបាន'; end if;
  return new;
end$$;
drop trigger if exists payway_guard on public.settings;
create trigger payway_guard before update on public.settings for each row when ((new.payway,new.pay_link) is distinct from (old.payway,old.pay_link)) execute function app.payway_guard();

-- original, refunded, paid_org គិតជារូបិយប័ណ្ណរបស់ QR។ amount ជាដុល្លារជានិច្ច
alter table public.payway_tx add column if not exists currency text not null default 'USD' check(currency in('USD','KHR')),
  add column if not exists original numeric(14,2), add column if not exists rate numeric(10,2), add column if not exists paid_org numeric(14,2),
  add column if not exists refunded numeric(14,2) not null default 0, add column if not exists src text not null default 'staff' check(src in('staff','link'));
update public.payway_tx set original=amount where original is null;
update public.payway_tx set paid_org=amount where paid_org is null and received is not null and status in('paid','over');

drop function if exists public.payway_new(uuid,uuid,numeric,boolean);
create or replace function app.payway_make(p_inv uuid,p_job uuid,p_amount numeric,p_currency text,p_test boolean,p_src text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare b numeric; a numeric; o numeric; t text; r numeric;
begin
  if p_currency is null or p_currency not in('USD','KHR') then raise exception 'រូបិយប័ណ្ណមិនត្រឹមត្រូវ'; end if;
  select coalesce(sum(j.price+j.vat-coalesce((select sum(y.amount) from public.payments y where y.job_id=j.id),0)),0) into b
    from public.jobs j where j.invoice_id=p_inv and j.status<>'cancel' and (p_job is null or j.id=p_job);
  a:=round(coalesce(p_amount,b),2);
  if b<=0 then raise exception 'វិក្កយបត្រនេះបង់គ្រប់ហើយ'; end if;
  if a<=0 then raise exception 'ចំនួនប្រាក់មិនត្រឹមត្រូវ'; end if;
  if a>b then raise exception 'ប្រាក់លើសពីចំនួនដែលនៅខ្វះ'; end if;
  select rate into r from public.settings where id=1;
  o:=case p_currency when 'KHR' then greatest(100,round(a*r/100)*100) else a end;
  t:='P'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,19));
  insert into public.payway_tx(tran_id,invoice_id,job_id,amount,currency,original,rate,test,src,created_by) values(t,p_inv,p_job,a,p_currency,o,r,p_test,p_src,auth.uid());
  return jsonb_build_object('tran_id',t,'amount',a,'original',o,'currency',p_currency);
end$$;
revoke all on function app.payway_make(uuid,uuid,numeric,text,boolean,text) from public,anon,authenticated;
create or replace function public.payway_new(p_invoice uuid,p_job uuid,p_amount numeric,p_test boolean,p_currency text default 'USD') returns jsonb
language plpgsql security definer set search_path='' as $$
declare inv uuid:=p_invoice; m text;
begin
  if not app.member() then raise exception 'គ្មានសិទ្ធិ'; end if;
  select payway into m from public.settings where id=1;
  if m='off' then raise exception 'ABA PayWay មិនទាន់បើកទេ'; end if;
  if p_test is distinct from (m='test') then raise exception 'ការកំណត់ PayWay មិនត្រូវគ្នា។ សូមឱ្យម្ចាស់ចុច សាកភ្ជាប់ ម្តងទៀត'; end if;
  if m='test' and not app.owner() then raise exception 'PayWay នៅរបៀបសាកល្បង។ មានតែម្ចាស់ទេដែលប្រើបាន'; end if;
  if p_job is not null then select invoice_id into inv from public.jobs where id=p_job; end if;
  if inv is null then raise exception 'រកវិក្កយបត្រមិនឃើញ'; end if;
  return app.payway_make(inv,p_job,p_amount,p_currency,p_test,'staff');
end$$;

-- អតិថិជនបង់តាមតំណតាមដាន។ ហៅបានតែពី Edge Function។ បង់បានតែចំនួនដែលនៅខ្វះទាំងអស់
create or replace function public.payway_link(p_token text,p_currency text,p_test boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare i uuid; s record;
begin
  select payway,pay_link into s from public.settings where id=1;
  if s.payway<>'live' or not s.pay_link or p_test is distinct from false then raise exception 'ការបង់តាមតំណ មិនទាន់បើកទេ'; end if;
  if p_token is null or p_token !~ '^[0-9a-f]{32}$' then raise exception 'រកវិក្កយបត្រមិនឃើញ'; end if;
  select id into i from public.invoices where track=p_token for update;
  if i is null then raise exception 'រកវិក្កយបត្រមិនឃើញ'; end if;
  if (select count(*) from public.payway_tx where invoice_id=i and src='link' and created_at>now()-interval '1 hour')>=8 then raise exception 'សាកញឹកពេក។ សូមរង់ចាំបន្តិច'; end if;
  return app.payway_make(i,null,null,p_currency,false,'link');
end$$;
create or replace function public.payway_link_tx(p_token text,p_tran text) returns setof public.payway_tx language sql stable security definer set search_path='' as $$
  select t.* from public.payway_tx t join public.invoices i on i.id=t.invoice_id where t.tran_id=p_tran and t.src='link' and i.track=p_token and p_token ~ '^[0-9a-f]{32}$'$$;

create or replace function public.track(p_token text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare i public.invoices; js jsonb; b numeric; q jsonb;
begin
  if p_token is null or p_token !~ '^[0-9a-f]{32}$' then return null; end if;
  select * into i from public.invoices where track=p_token;
  if not found then return null; end if;
  select jsonb_agg(jsonb_build_object('no',j.no,'service',j.service,'name_en',coalesce(l.name_en,''),'grp',j.grp,'platform',j.platform,'status',j.status,
      'due',case when j.status not in('done','cancel') then j.due end,'warranty_until',case when j.status='done' then j.warranty_until end,
      'done',(select count(*) from jsonb_array_elements(j.checklist) c where c->>'d'='true'),'steps',jsonb_array_length(j.checklist)) order by j.no) into js
    from public.jobs j left join public.lists l on l.kind='service' and l.name=j.service where j.invoice_id=i.id;
  if js is null then return null; end if;
  -- ចំនួននៅខ្វះ បង្ហាញតែពេលម្ចាស់បើក បង់តាមតំណ
  if (select payway='live' and pay_link from public.settings where id=1) then
    select coalesce(sum(j.price+j.vat-coalesce((select sum(y.amount) from public.payments y where y.job_id=j.id),0)),0) into b from public.jobs j where j.invoice_id=i.id and j.status<>'cancel';
    select jsonb_build_object('due',greatest(b,0),'khr',greatest(100,round(b*s.rate/100)*100)) into q from public.settings s where id=1;
  end if;
  return (select jsonb_build_object('no',i.no,'date',i.date,'jobs',js,'pay',q,'shop',jsonb_build_object('shop_name',s.shop_name,'phone',s.phone,'theme',s.theme,'logo',s.logo,'logo_light',s.logo_light)) from public.settings s);
end$$;

-- ហៅបានតែពី Edge Function (service_role) ក្រោយពី ABA បញ្ជាក់។ ហៅពីរដងក៏កត់ប្រាក់តែម្តង
create or replace function public.payway_settle(p_tran text,p_status text,p_original numeric,p_paid numeric,p_currency text,p_apv text,p_test boolean) returns text
language plpgsql security definer set search_path='' as $$
declare t public.payway_tx; j record; a numeric; l numeric; x numeric; po numeric; lo numeric; xo numeric; s text; nt text;
begin
  select * into t from public.payway_tx where tran_id=p_tran for update;
  if not found then return 'missing'; end if;
  if t.status in('paid','over','review') then return t.status; end if;
  if p_status<>'approved' then
    if p_status not in('pending','closed','failed','expired') then raise exception 'status'; end if;
    update public.payway_tx set status=p_status where tran_id=p_tran; return p_status;
  end if;
  -- បើបង់ជារូបិយប័ណ្ណផ្សេង ABA ប្តូរឱ្យ ដូច្នេះយកចំនួនដើម
  po:=case when p_currency=t.currency then round(p_paid,2) else t.original end;
  a:=case when po=t.original then t.amount else round(t.amount*po/t.original,2) end;
  if p_test is distinct from t.test or p_original is distinct from t.original or a is null or a<=0 or po>t.original then
    update public.payway_tx set status='review',received=a,apv=left(coalesce(p_apv,''),40),paid_at=now(),note=left(format('original %s, paid %s %s',p_original,p_paid,p_currency),200) where tran_id=p_tran;
    perform app.tg(format(E'⚠️ PayWay ត្រូវពិនិត្យ\n%s\nចំនួនមិនត្រូវគ្នា',p_tran)); return 'review';
  end if;
  l:=a; lo:=po; nt:=case when t.test then 'PayWay TEST ' else 'PayWay ' end||p_tran;
  for j in select id,price+vat tot from public.jobs where invoice_id=t.invoice_id and status<>'cancel' and (t.job_id is null or id=t.job_id) order by no for update loop
    x:=least(l,j.tot-(select coalesce(sum(amount),0) from public.payments where job_id=j.id));
    if x>0 then
      xo:=case when x=l then lo when t.currency='KHR' then least(lo,round(po*x/a)) else x end;
      insert into public.payments(job_id,amount,currency,original,rate,method,date,created_by,note) values(j.id,x,t.currency,xo,coalesce(t.rate,(select rate from public.settings where id=1)),'khqr',app.today(),t.created_by,nt); l:=l-x; lo:=lo-xo;
    end if;
  end loop;
  s:=case when l>0 then 'over' else 'paid' end;
  update public.payway_tx set status=s,received=a,paid_org=po,extra=l,apv=left(coalesce(p_apv,''),40),paid_at=now() where tran_id=p_tran;
  perform app.tg(format(E'💵 PayWay %s\n%s, %s%s%s',app.usd(a),i.no,c.name,case when t.src='link' then E'\nបង់តាមតំណ' else '' end,case when l>0 then E'\n⚠️ បង់លើស '||app.usd(l) else '' end)) from public.invoices i join public.customers c on c.id=i.customer_id where i.id=t.invoice_id;
  return s;
end$$;

-- សងប្រាក់វិញតាម PayWay (ម្ចាស់ប៉ុណ្ណោះ)។ job_id ទទេ = សងប្រាក់ដែលបង់លើស
create table if not exists public.payway_refunds(
  id uuid primary key default gen_random_uuid(), tran_id text not null references public.payway_tx(tran_id) on delete cascade, job_id uuid references public.jobs(id) on delete cascade,
  amount numeric(12,2) not null check(amount>0), original numeric(14,2) not null check(original>0), before numeric(14,2) not null default 0,
  status text not null default 'new' check(status in('new','unknown','done','failed')), note text not null default '',
  created_by uuid references public.profiles(id) on delete set null, created_at timestamptz not null default now(), done_at timestamptz);
-- សងម្តងមួយៗ៖ បើមួយមិនទាន់ច្បាស់ មិនឱ្យសងទៀតទេ
create unique index if not exists payway_refunds_open on public.payway_refunds(tran_id) where status in('new','unknown');
alter table public.payway_refunds enable row level security;
revoke all on public.payway_refunds from anon,authenticated;
drop policy if exists r on public.payway_refunds; create policy r on public.payway_refunds for select to authenticated using (app.mgr());
grant select on public.payway_refunds to authenticated; grant select on public.payway_refunds to service_role;

-- ចំនួនដែលអាចសងបាន តាមប្រតិបត្តិការ PayWay នីមួយៗរបស់ការងារ
create or replace function public.payway_refundable(p_job uuid) returns table(tran_id text,currency text,max_usd numeric,paid_at timestamptz) language sql stable security definer set search_path='' as $$
  select t.tran_id,t.currency,least(p.a,(select sum(y.amount) from public.payments y where y.job_id=p_job)),t.paid_at from public.payway_tx t
  cross join lateral (select coalesce(sum(y.amount),0) a from public.payments y where y.job_id=p_job and y.note like 'PayWay %' and y.note ~ ('(^| )'||t.tran_id||'( |$)')) p
  where app.owner() and t.invoice_id=(select invoice_id from public.jobs where id=p_job) and t.status in('paid','over') and p.a>0
    and t.paid_at>now()-interval '30 days' and t.test=(select payway='test' from public.settings where id=1) order by t.paid_at desc$$;
create or replace function public.payway_refund_new(p_tran text,p_job uuid,p_amount numeric,p_note text,p_test boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare t public.payway_tx; a numeric:=round(p_amount,2); m numeric; o numeric; rem numeric; k uuid; ok boolean:=false;
begin
  if not app.owner() then raise exception 'មានតែម្ចាស់ទេ ដែលអាចធ្វើបាន'; end if;
  select * into t from public.payway_tx where tran_id=p_tran for update;
  if not found or t.status not in('paid','over') or t.test is distinct from p_test or t.paid_org is null then raise exception 'សងតាម PayWay មិនបានសម្រាប់ការបង់នេះ'; end if;
  if t.paid_at<now()-interval '30 days' then raise exception 'PayWay អនុញ្ញាតឱ្យសងតែក្នុង 30 ថ្ងៃ។ សូមសងដោយវិធីផ្សេង'; end if;
  if exists(select 1 from public.payway_refunds where tran_id=p_tran and status in('new','unknown')) then raise exception 'មានការសងមួយមិនទាន់ច្បាស់។ សូមពិនិត្យវាជាមុន'; end if;
  if a is null or a<=0 then raise exception 'ចំនួនប្រាក់មិនត្រឹមត្រូវ'; end if;
  if p_job is null then m:=case when t.status='over' then t.extra end; else select max_usd into m from public.payway_refundable(p_job) x where x.tran_id=p_tran; end if;
  if m is null or a>m then raise exception 'ចំនួនសងលើសពីប្រាក់ដែលបានបង់'; end if;
  if p_job is not null then
    -- សាកកត់ត្រាជាមុន រួចត្រឡប់វិញ៖ បើ POS មិនអាចកត់បាន មិនត្រូវសងប្រាក់ទេ
    begin
      perform public.refund_payment(p_job,a,'USD','khqr','');
      ok:=true; raise exception 'dry';
    exception when others then if not ok then raise; end if; end;
  end if;
  rem:=t.paid_org-t.refunded;
  o:=case t.currency when 'USD' then a else case when a>=t.received-round(t.refunded/t.paid_org*t.received,2) then rem else least(rem,greatest(100,round(a/t.received*t.paid_org/100)*100)) end end;
  if o<=0 or o>rem then raise exception 'ចំនួនសងលើសពីប្រាក់ដែលបានបង់'; end if;
  insert into public.payway_refunds(tran_id,job_id,amount,original,before,note,created_by) values(p_tran,p_job,a,o,t.refunded,left(btrim(coalesce(p_note,'')),150),auth.uid()) returning id into k;
  return jsonb_build_object('id',k,'original',o,'currency',t.currency);
end$$;
-- ហៅបានតែពី Edge Function ឬ payway_refund_mark។ ហៅពីរដងក៏កត់តែម្តង
create or replace function public.payway_refund_end(p_id uuid,p_status text) returns text language plpgsql security definer set search_path='' as $$
declare r public.payway_refunds; t public.payway_tx;
begin
  select * into r from public.payway_refunds where id=p_id;
  if not found then return 'missing'; end if;
  select * into t from public.payway_tx where tran_id=r.tran_id for update;
  select * into r from public.payway_refunds where id=p_id for update;
  if r.status in('done','failed') then return r.status; end if;
  if p_status in('failed','unknown') then update public.payway_refunds set status=p_status,done_at=case p_status when 'failed' then now() end where id=p_id; return p_status; end if;
  if p_status<>'done' then raise exception 'status'; end if;
  update public.payway_refunds set status='done',done_at=now() where id=p_id;
  update public.payway_tx set refunded=refunded+r.original where tran_id=t.tran_id;
  if r.job_id is null then
    update public.payway_tx set extra=greatest(0,extra-r.amount),status=case when extra-r.amount<=0 then 'paid' else status end where tran_id=t.tran_id;
    perform app.tg(format(E'↩️ PayWay សងប្រាក់លើសវិញ %s\n%s',app.usd(r.amount),t.tran_id));
  else
    -- កត់ក្នុងនាមម្ចាស់ដែលបានចុចសង
    perform set_config('request.jwt.claim.sub',r.created_by::text,true),set_config('request.jwt.claims',jsonb_build_object('sub',r.created_by,'role','authenticated')::text,true);
    perform public.refund_payment(r.job_id,r.amount,'USD','khqr',btrim(case when t.test then 'PayWay TEST ' else 'PayWay ' end||t.tran_id||' '||r.note));
  end if;
  return 'done';
end$$;
-- បើ ABA ពិនិត្យលែងបាន (ហួស 7 ថ្ងៃ) ម្ចាស់មើលក្នុង PayWay រួចប្រាប់លទ្ធផលដោយខ្លួនឯង
create or replace function public.payway_refund_mark(p_id uuid,p_ok boolean) returns text language plpgsql security definer set search_path='' as $$
begin
  if not app.owner() then raise exception 'មានតែម្ចាស់ទេ ដែលអាចធ្វើបាន'; end if;
  if exists(select 1 from public.payway_refunds where id=p_id and status='new' and created_at>now()-interval '2 minutes') then raise exception 'កំពុងសង។ សូមរង់ចាំបន្តិច'; end if;
  return public.payway_refund_end(p_id,case when p_ok then 'done' else 'failed' end);
end$$;
revoke all on function public.payway_new(uuid,uuid,numeric,boolean,text),public.payway_link(text,text,boolean),public.payway_link_tx(text,text),public.payway_refundable(uuid),public.payway_refund_new(text,uuid,numeric,text,boolean),public.payway_refund_end(uuid,text),public.payway_refund_mark(uuid,boolean) from public,anon,authenticated;
grant execute on function public.payway_new(uuid,uuid,numeric,boolean,text),public.payway_refundable(uuid),public.payway_refund_new(text,uuid,numeric,text,boolean),public.payway_refund_mark(uuid,boolean) to authenticated;
grant execute on function public.payway_link(text,text,boolean),public.payway_link_tx(text,text),public.payway_refund_end(uuid,text) to service_role;
revoke all on function public.payway_settle(text,text,numeric,numeric,text,text,boolean) from public,anon,authenticated;
grant execute on function public.payway_settle(text,text,numeric,numeric,text,text,boolean) to service_role;

-- ---------- 10.8 ផេកទិញពី Partner ----------
-- page_rate = តម្លៃក្នុង 1,000 អ្នកតាមដាន។ stock_costs.partner_id = ទិញពីអ្នកណា, pay_id = បានបង់គាត់ហើយ
alter table public.partners add column if not exists page_rate numeric(12,2) not null default 0;
do $$begin alter table public.partners add constraint partners_rate check(page_rate>=0); exception when duplicate_object then null; end$$;
grant insert(page_rate),update(page_rate) on public.partners to authenticated;
alter table public.stock_costs add column if not exists partner_id uuid references public.partners(id) on delete restrict;
alter table public.stock_costs add column if not exists pay_id uuid references public.partner_pay(id) on delete set null;
create index if not exists stock_costs_partner_i on public.stock_costs(partner_id) where partner_id is not null;
create index if not exists stock_costs_pay_i on public.stock_costs(pay_id) where pay_id is not null;
create or replace function app.stock_cost_guard() returns trigger language plpgsql set search_path='' as $$
begin
  if tg_op='DELETE' then
    if old.pay_id is not null then raise exception 'បានបង់ Partner រួច។ សូមលុបការបង់ប្រាក់នោះសិន'; end if;
    return old;
  end if;
  if current_user in('authenticated','anon') then
    if tg_op='INSERT' then new.pay_id:=null; else
      if new.pay_id is distinct from old.pay_id then raise exception 'គ្មានសិទ្ធិ'; end if;
      if old.pay_id is not null and (new.partner_id is distinct from old.partner_id or new.cost<>old.cost) then raise exception 'បានបង់ Partner រួច។ សូមលុបការបង់ប្រាក់នោះសិន'; end if;
    end if;
  end if;
  if new.partner_id is not null and new.cost<=0 then raise exception 'សូមបំពេញថ្លៃដើមរបស់ Partner'; end if;
  return new; end$$;
drop trigger if exists cost_guard on public.stock_costs;
create trigger cost_guard before insert or update or delete on public.stock_costs for each row execute function app.stock_cost_guard();
create or replace view public.stock_v with (security_invoker=true) as
select s.*,sc.cost,j.no job_no,c.name buyer,(j.id is not null) sold,sc.partner_id,sc.pay_id
from public.stock s left join public.stock_costs sc on sc.stock_id=s.id
left join public.jobs j on j.stock_id=s.id and j.status<>'cancel' left join public.customers c on c.id=j.customer_id;
create or replace function public.save_stock(p jsonb) returns uuid language plpgsql security invoker set search_path='' as $$
declare i uuid:=nullif(p->>'id','')::uuid; c text:=nullif(btrim(p->>'code'),''); k numeric:=coalesce((p->>'cost')::numeric,0);
begin
  if not app.mgr() then raise exception 'គ្មានសិទ្ធិ'; end if;
  if i is null then
    insert into public.stock(code,name,platform,niche,followers,price,link,bought_on)
    values(coalesce(c,app.next_stock()),btrim(p->>'name'),coalesce(p->>'platform',''),coalesce(p->>'niche',''),coalesce((p->>'followers')::int,0),coalesce((p->>'price')::numeric,0),coalesce(p->>'link',''),nullif(p->>'bought_on','')::date) returning id into i;
  else
    update public.stock set code=coalesce(c,code),name=btrim(p->>'name'),platform=coalesce(p->>'platform',''),niche=coalesce(p->>'niche',''),followers=coalesce((p->>'followers')::int,0),
      price=coalesce((p->>'price')::numeric,0),link=coalesce(p->>'link',''),bought_on=nullif(p->>'bought_on','')::date where id=i;
  end if;
  -- កម្មវិធីចាស់មិនផ្ញើ partner_id ដូច្នេះទុក Partner ដដែល
  if p ? 'partner_id' then
    insert into public.stock_costs(stock_id,cost,partner_id) values(i,k,nullif(p->>'partner_id','')::uuid) on conflict(stock_id) do update set cost=excluded.cost,partner_id=excluded.partner_id;
  else
    insert into public.stock_costs(stock_id,cost) values(i,k) on conflict(stock_id) do update set cost=excluded.cost;
  end if;
  return i;
end$$;
create or replace function public.pay_partner(p jsonb) returns uuid language plpgsql security definer set search_path='' as $$
declare rid uuid:=(p->>'partner_id')::uuid; ids uuid[]; pgs uuid[]; pid uuid; tot numeric; n int; t2 numeric; n2 int; begin
  if not app.mgr() then raise exception 'គ្មានសិទ្ធិ'; end if;
  if jsonb_typeof(p->'jobs')='array' then select array_agg(distinct x::uuid) into ids from jsonb_array_elements_text(p->'jobs') x; end if;
  if jsonb_typeof(p->'pages')='array' then select array_agg(distinct x::uuid) into pgs from jsonb_array_elements_text(p->'pages') x; end if;
  ids:=coalesce(ids,'{}'); pgs:=coalesce(pgs,'{}');
  if cardinality(ids)+cardinality(pgs)=0 then raise exception 'សូមជ្រើសការងារយ៉ាងតិចមួយ'; end if;
  perform 1 from public.job_costs where job_id=any(ids) order by job_id for update;
  perform 1 from public.stock_costs where stock_id=any(pgs) order by stock_id for update;
  select count(*),coalesce(sum(partner_cost),0) into n,tot from public.job_costs where job_id=any(ids) and partner_id=rid and pay_id is null and partner_cost>0;
  select count(*),coalesce(sum(cost),0) into n2,t2 from public.stock_costs where stock_id=any(pgs) and partner_id=rid and pay_id is null and cost>0;
  if n<>cardinality(ids) or n2<>cardinality(pgs) then raise exception 'ការងារខ្លះបានបង់ Partner រួចហើយ។ សូមបើកឡើងវិញ'; end if;
  tot:=tot+t2;
  if round((p->>'amount')::numeric,2) is distinct from tot then raise exception 'ចំនួនបានប្តូរ។ សូមបើកឡើងវិញ'; end if;
  insert into public.partner_pay(partner_id,amount,on_date,method,note,created_by) values(rid,tot,coalesce(nullif(p->>'on_date','')::date,app.today()),coalesce(nullif(p->>'method',''),'cash'),left(coalesce(p->>'note',''),200),auth.uid()) returning id into pid;
  update public.job_costs set pay_id=pid where job_id=any(ids);
  update public.stock_costs set pay_id=pid where stock_id=any(pgs);
  return pid; end$$;

-- ---------- 10.9 ពេលលក់ ជ្រើសតែឈ្មោះ Agency ----------
alter table public.customers drop constraint if exists customers_info;
alter table public.customers add constraint customers_info check(jsonb_typeof(info)='object' and length(info::text)<16000);
-- partner_id មាន តែថ្លៃ = 0 មានន័យថា រង់ចាំថ្លៃដើម។ អ្នកគ្រប់គ្រងបំពេញតាមក្រោយ
create or replace function app.stock_cost_guard() returns trigger language plpgsql set search_path='' as $$
begin
  if tg_op='DELETE' then
    if old.pay_id is not null then raise exception 'បានបង់ Partner រួច។ សូមលុបការបង់ប្រាក់នោះសិន'; end if;
    return old;
  end if;
  if current_user in('authenticated','anon') then
    if tg_op='INSERT' then new.pay_id:=null; else
      if new.pay_id is distinct from old.pay_id then raise exception 'គ្មានសិទ្ធិ'; end if;
      if old.pay_id is not null and (new.partner_id is distinct from old.partner_id or new.cost<>old.cost) then raise exception 'បានបង់ Partner រួច។ សូមលុបការបង់ប្រាក់នោះសិន'; end if;
    end if;
  end if;
  return new; end$$;
-- សេវាអាចមាន Agency ប្រចាំ ដោយមិនទាន់មានថ្លៃ
create or replace function app.job_svc_cost() returns trigger language plpgsql security definer set search_path='' as $$
declare c record; b numeric; a numeric; begin
  if new.stock_id is not null or new.date<>app.today() or new.issue='ទូទាត់ចំណាយបូស' then return null; end if;
  select s.*,l.grp into c from public.svc_costs s join public.lists l on l.id=s.service_id where l.kind='service' and l.name=new.service;
  if not found or (c.cost<=0 and c.partner_id is null) then return null; end if;
  b:=new.price; if c.grp='boost' and new.details->>'budget' ~ '^[0-9]{1,8}(\.[0-9]{1,2})?$' then b:=greatest(0,b-(new.details->>'budget')::numeric); end if;
  a:=case when c.unit='%' then round(b*c.cost/100,2) else c.cost end;
  if a>0 or c.partner_id is not null then insert into public.job_costs(job_id,cost,partner_id,partner_cost) values(new.id,a,c.partner_id,case when c.partner_id is null then 0 else a end) on conflict(job_id) do nothing; end if;
  return null; end$$;
-- លក់ = checkout ដដែល + ឈ្មោះ Agency តាមមុខនីមួយៗ (អ្នកគ្រប់គ្រងប៉ុណ្ណោះ)
create or replace function public.sell(p jsonb) returns uuid language plpgsql security invoker set search_path='' as $$
declare inv uuid; ky uuid:=(p->>'key')::uuid; r record; pid uuid; begin
  if ky is null then return public.checkout(p); end if;
  perform pg_advisory_xact_lock(hashtextextended(ky::text,0));
  if exists(select 1 from public.invoices where client_key=ky) then return public.checkout(p); end if;
  inv:=public.checkout(p);
  if jsonb_typeof(p->'terms')='array' then perform public.set_invoice_terms(inv,p->'terms'); end if;
  if not app.mgr() then return inv; end if;
  for r in select i.it,j.id,j.stock_id from (select x.it,x.n from jsonb_array_elements(p->'items') with ordinality x(it,n)) i
    join (select id,stock_id,row_number() over(order by length(no),no) n from public.jobs where invoice_id=inv) j on j.n=i.n where i.it ? 'partner_id' loop
    pid:=nullif(r.it->>'partner_id','')::uuid;
    if r.stock_id is null then
      update public.job_costs set cost=cost-partner_cost,partner_cost=0,partner_id=pid where job_id=r.id and partner_id is distinct from pid;
      if pid is not null then insert into public.job_costs(job_id,cost,partner_id) values(r.id,0,pid) on conflict(job_id) do nothing; end if;
    else
      update public.stock_costs set cost=case when partner_id is not null and pid is not null then 0 else cost end,partner_id=pid where stock_id=r.stock_id and pay_id is null and partner_id is distinct from pid;
      if pid is not null then insert into public.stock_costs(stock_id,cost,partner_id) values(r.stock_id,0,pid) on conflict(stock_id) do nothing; end if;
    end if;
  end loop;
  return inv; end$$;
create or replace function public.set_partner_costs(p jsonb) returns int language plpgsql security invoker set search_path='' as $$
declare it jsonb; c numeric; n int:=0; begin
  if not app.mgr() then raise exception 'គ្មានសិទ្ធិ'; end if;
  if jsonb_typeof(p->'items') is distinct from 'array' or jsonb_array_length(p->'items') not between 1 and 1000 then raise exception 'សូមបំពេញថ្លៃយ៉ាងតិចមួយមុខ'; end if;
  for it in select * from jsonb_array_elements(p->'items') loop
    c:=round((it->>'cost')::numeric,2);
    if c is null or c<=0 then raise exception 'ថ្លៃដើមត្រូវធំជាង 0'; end if;
    if it ? 'page' then update public.stock_costs set cost=c where stock_id=(it->>'page')::uuid and partner_id is not null and pay_id is null;
    else update public.job_costs set cost=cost-partner_cost+c,partner_cost=c where job_id=(it->>'job')::uuid and partner_id is not null and pay_id is null; end if;
    if not found then raise exception 'បញ្ជីបានប្តូរ។ សូមបើកឡើងវិញ'; end if;
    n:=n+1;
  end loop;
  return n; end$$;
create or replace function public.pending_costs(p_from date default null,p_to date default null) returns int language sql stable security invoker set search_path='' as $$
  select count(*)::int from public.jobs j left join public.job_costs jc on jc.job_id=j.id left join public.stock_costs sc on sc.stock_id=j.stock_id
  where app.mgr() and j.status<>'cancel' and (p_from is null or j.date>=p_from) and (p_to is null or j.date<=p_to)
    and ((jc.partner_id is not null and jc.partner_cost=0) or (sc.partner_id is not null and sc.cost=0))$$;
do $$declare f text; begin foreach f in array array['sell(jsonb)','set_partner_costs(jsonb)','pending_costs(date,date)'] loop
  execute 'revoke all on function public.'||f||' from public,anon'; execute 'grant execute on function public.'||f||' to authenticated'; end loop; end$$;

-- 10.9៖ លក្ខខណ្ឌលើវិក្កយបត្រ និងសម្រង់តម្លៃ (ចម្លងទុក ពេលចេញឯកសារ)
alter table public.settings drop constraint if exists settings_prefs;
alter table public.settings add constraint settings_prefs check(jsonb_typeof(prefs)='object' and length(prefs::text)<80000);
alter table public.invoices add column if not exists terms jsonb;
alter table public.invoices drop constraint if exists invoices_terms;
alter table public.invoices add constraint invoices_terms check(terms is null or (jsonb_typeof(terms)='array' and jsonb_array_length(terms)<=10 and length(terms::text)<40000));
alter table public.quotes add column if not exists terms jsonb;
alter table public.quotes drop constraint if exists quotes_terms;
alter table public.quotes add constraint quotes_terms check(terms is null or (jsonb_typeof(terms)='array' and jsonb_array_length(terms)<=10 and length(terms::text)<40000));
grant insert(terms),update(terms) on public.quotes to authenticated;
create or replace function public.set_invoice_terms(p_invoice uuid,p_terms jsonb) returns void language plpgsql security definer set search_path='' as $$
begin
  if not app.member() then raise exception 'គ្មានសិទ្ធិ'; end if;
  update public.invoices set terms=case when jsonb_typeof(p_terms)='array' then p_terms end where id=p_invoice and (app.mgr() or (created_by=auth.uid() and terms is null));
  if not found then raise exception 'គ្មានសិទ្ធិ'; end if; end$$;
revoke all on function public.set_invoice_terms(uuid,jsonb) from public,anon;
grant execute on function public.set_invoice_terms(uuid,jsonb) to authenticated;

-- 10.9៖ សេវា និង Platform ដែលមានលើ adsadviser.com តែមិនទាន់មានក្នុង POS
insert into public.lists(kind,name,name_en,grp,monthly) values
 ('service','កាន់ផេក និងវីដេអូ','Growth Plus: management and video','manage',true),
 ('service','រកអតិថិជនថ្មី','Lead generation','boost',false),
 ('service','ការពារអាខោន (2FA)','Account security (2FA)','other',false),
 ('service','ពិនិត្យ Ads ដែលខាតលុយ','Ad account audit','other',false),
 ('service','រៀបចំ Meta Business Suite','Meta Business Suite setup','other',false)
on conflict(kind,name) do nothing;
insert into public.lists(kind,name) values('platform','Messenger'),('platform','Google Ads'),('platform','Meta Business Suite') on conflict(kind,name) do nothing;

-- 10.9៖ លេខការងារ ADS0001 (ជំនួស J0001)។ ហាងដែលមិនទាន់មានការងារ ចាប់ផ្តើមពី ADS0001
create or replace function app.job_code() returns text language sql volatile set search_path='' as $$select 'ADS'||lpad(n::text,greatest(4,length(n::text)),'0') from (select nextval('app.job_no') n) x$$;
revoke all on function app.job_code() from public,anon,authenticated;
create or replace function public.checkout(p jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare inv uuid; cid uuid; it jsonb; jid uuid; st public.stock; rt numeric; vr numeric; vt numeric; total numeric:=0; pr numeric; ids uuid[]:='{}';
  u numeric:=round(coalesce((p->>'usd')::numeric,0),2); k numeric:=round(coalesce((p->>'khr')::numeric,0),0); b numeric; x numeric; kk numeric;
  m text:=coalesce(nullif(p->>'method',''),'cash'); lines text:=''; ino text; ky uuid:=(p->>'key')::uuid;
begin
  if not app.member() then raise exception 'គ្មានសិទ្ធិ'; end if;
  if ky is null then raise exception 'key missing'; end if;
  perform pg_advisory_xact_lock(hashtextextended(ky::text,0));
  select id into inv from public.invoices where client_key=ky; -- អ៊ីនធឺណិតដាច់ ហើយចុចម្តងទៀត មិនបង្កើតស្ទួនទេ
  if found then return inv; end if;
  if jsonb_typeof(p->'items') is distinct from 'array' or jsonb_array_length(p->'items') not between 1 and 50 then raise exception 'មិនទាន់មានទំនិញ'; end if;
  if u<0 or k<0 then raise exception 'ចំនួនប្រាក់មិនត្រឹមត្រូវ'; end if;
  if coalesce(btrim(p->>'source'),'')='' then raise exception 'សូមជ្រើសប្រភពអតិថិជន'; end if;
  select rate,vat_rate into rt,vr from public.settings;
  cid:=nullif(p->>'customer_id','')::uuid;
  if cid is null then
    if coalesce(btrim(p->>'name'),'')='' then raise exception 'សូមបំពេញឈ្មោះអតិថិជន'; end if;
    insert into public.customers(name,contact,source) values(btrim(p->>'name'),btrim(coalesce(p->>'contact','')),p->>'source') returning id into cid;
  end if;
  ino:=app.next_invoice();
  insert into public.invoices(no,client_key,customer_id,date,rate,created_by) values(ino,ky,cid,app.today(),rt,auth.uid()) returning id into inv;
  for it in select * from jsonb_array_elements(p->'items') loop
    pr:=round((it->>'price')::numeric,2);
    if pr is null or pr<0 then raise exception 'តម្លៃមិនត្រឹមត្រូវ'; end if;
    vt:=case when it->>'vat'='true' then vr else 0 end; total:=total+pr+round(pr*vt/100,2); st:=null;
    if nullif(it->>'stock_id','') is not null then
      select * into st from public.stock where id=(it->>'stock_id')::uuid for update;
      if not found then raise exception 'រកផេកមិនឃើញ'; end if;
      if exists(select 1 from public.jobs where stock_id=st.id and status<>'cancel') then raise exception 'ផេក % លក់រួចហើយ',st.code; end if;
    elsif coalesce(btrim(it->>'service'),'')='' then raise exception 'សេវាមិនត្រឹមត្រូវ'; end if;
    insert into public.jobs(no,invoice_id,customer_id,date,source,service,platform,link,issue,stock_id,price,due,status,staff_id,created_by,details,vat_rate,warranty_until)
    values(app.job_code(),inv,cid,app.today(),p->>'source',
      case when st.id is null then it->>'service' else 'លក់ផេក' end,coalesce(st.platform,it->>'platform',''),coalesce(st.link,''),coalesce(st.name,it->>'issue',''),
      st.id,pr,case when st.id is null then nullif(p->>'due','')::date end,case when st.id is null then 'new' else 'done' end,
      nullif(p->>'staff_id','')::uuid,auth.uid(),coalesce(case when jsonb_typeof(it->'details')='object' then it->'details' end,'{}'),vt,
      case when it->>'warranty' ~ '^[0-9]{1,3}$' and (it->>'warranty')::int>0 then app.today()+(it->>'warranty')::int end) returning id into jid;
    -- ថវិកាផ្សាយដែលបង់ឱ្យ Platform រាប់ជាចំណាយលើការងារ
    if it->'details'->>'budget' ~ '^[0-9]{1,8}(\.[0-9]{1,2})?$' and (it->'details'->>'budget')::numeric>0 then
      if (it->'details'->>'budget')::numeric>pr then raise exception 'ថវិកាផ្សាយលើសពីតម្លៃ'; end if;
      insert into public.job_costs(job_id,cost) values(jid,(it->'details'->>'budget')::numeric) on conflict(job_id) do update set cost=public.job_costs.cost+excluded.cost;
    end if;
    ids:=ids||jid; lines:=lines||E'\n• '||case when st.id is null then it->>'service' else 'លក់ផេក '||st.code end||' '||app.usd(pr)||case when vt>0 then ' + VAT '||app.usd(round(pr*vt/100,2)) else '' end;
  end loop;
  -- បែងចែកប្រាក់ទទួលទៅតាមការងារនីមួយៗ៖ ដុល្លារមុន រៀលបន្ទាប់
  kk:=k;
  if u+round(k/rt,2)>total+0.03 then raise exception 'ប្រាក់ទទួលលើសពីសរុប'; end if;
  foreach jid in array ids loop
    select price+vat into b from public.jobs where id=jid;
    if u>0 and b>0 then x:=least(u,b); perform app.pay(jid,x,'USD',m,rt); u:=u-x; b:=b-x; end if;
    if kk>0 and b>0 then
      x:=case when jid=ids[array_upper(ids,1)] then kk else least(kk,round(b*rt,0)) end;
      if round(x/rt,2)>0 then perform app.pay(jid,x,'KHR',m,rt); end if; kk:=kk-x;
    end if;
  end loop;
  select coalesce(sum(y.amount),0) into b from public.payments y join public.jobs j on j.id=y.job_id where j.invoice_id=inv;
  perform app.tg(format(E'🛒 លក់ថ្មី %s\nអតិថិជន %s (%s)%s\nសរុប %s, បានបង់ %s, នៅខ្វះ %s\nដោយ %s',ino,(select name from public.customers where id=cid),p->>'source',lines,
    app.usd(total),app.usd(b),app.usd(total-b),(select name from public.profiles where id=auth.uid())));
  if nullif(p->>'quote_id','') is not null then update public.quotes set status='accepted',invoice_id=inv where id=(p->>'quote_id')::uuid and status<>'accepted'; end if;
  return inv;
end$$;
do $$begin if not exists(select 1 from public.jobs) then perform setval('app.job_no',1,false); end if; end$$;

-- ---------- កំណែ 11.1៖ រូប Profile អតិថិជន និងបុគ្គលិក ----------
-- រូបតូច (400px) រក្សាក្នុង database។ មើលបានតែអ្នកមានគណនី។ សរសេរបានតែតាម set_photo
create table if not exists public.photos(
  id uuid primary key default gen_random_uuid(),
  customer_id uuid unique references public.customers(id) on delete cascade,
  profile_id uuid unique references public.profiles(id) on delete cascade,
  img text not null check(length(img)<=200000 and img ~ '^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$'),
  created_by uuid references public.profiles(id) on delete set null, updated_at timestamptz not null default now(),
  check(num_nonnulls(customer_id,profile_id)=1));
create index if not exists photos_by on public.photos(created_by);
alter table public.photos enable row level security;
revoke all on public.photos from anon,authenticated;
drop policy if exists r on public.photos;
create policy r on public.photos for select to authenticated using (app.member());
grant select on public.photos to authenticated;
-- អតិថិជន៖ គ្រប់អ្នកប្រើ។ បុគ្គលិក៖ រូបខ្លួនឯង ឬអ្នកដែលមានសិទ្ធិកែ Profile នោះ។ p_img ទទេ = ដករូប
create or replace function public.set_photo(p_kind text,p_id uuid,p_img text) returns void language plpgsql security definer set search_path='' as $$
begin
  if not coalesce(app.member(),false) or p_kind is null or p_kind not in('customer','staff') then raise exception 'គ្មានសិទ្ធិ'; end if;
  if p_kind='staff' and p_id is distinct from auth.uid() and not coalesce(app.can_pay(p_id),false) then raise exception 'គ្មានសិទ្ធិ'; end if;
  if p_img is null then
    if p_kind='customer' then delete from public.photos where customer_id=p_id; else delete from public.photos where profile_id=p_id; end if;
  elsif p_kind='customer' then
    insert into public.photos(customer_id,img,created_by) values(p_id,p_img,auth.uid()) on conflict(customer_id) do update set img=excluded.img,created_by=excluded.created_by,updated_at=now();
  else
    insert into public.photos(profile_id,img,created_by) values(p_id,p_img,auth.uid()) on conflict(profile_id) do update set img=excluded.img,created_by=excluded.created_by,updated_at=now();
  end if;
end$$;
revoke all on function public.set_photo(text,uuid,text) from public,anon;
grant execute on function public.set_photo(text,uuid,text) to authenticated;

-- ---------- កំណែ 11.2៖ Backup ស្វ័យប្រវត្តិ ----------
-- រៀងរាល់យប់ database បង្កើតសំបុត្រប្រើម្តង (10 នាទី) ផ្ញើទៅ backup.php លើ Hosting។ backup.php យកសំបុត្រនោះមកទាញទិន្នន័យ ហើយរក្សាទុកក្រៅ website។
-- គ្មានពាក្យសម្ងាត់ ឬ key ណាត្រូវរក្សាទុកទេ។ database រក្សាតែ hash នៃសំបុត្រ។
create table if not exists public.backup_log(
  id uuid primary key default gen_random_uuid(), at timestamptz not null default now(), done_at timestamptz,
  ok boolean, file text not null default '', bytes bigint not null default 0, rows int not null default 0, err text not null default '',
  by_who uuid references public.profiles(id) on delete set null);
create index if not exists backup_log_at on public.backup_log(at desc);
create index if not exists backup_log_by on public.backup_log(by_who);
alter table public.backup_log enable row level security;
revoke all on public.backup_log from anon,authenticated;
drop policy if exists r on public.backup_log;
create policy r on public.backup_log for select to authenticated using (app.owner());
grant select on public.backup_log to authenticated;
create table if not exists app.backup_ticket(hash text primary key, log_id uuid not null references public.backup_log(id) on delete cascade, expires timestamptz not null);
revoke all on app.backup_ticket from public,anon,authenticated;
create or replace function app.backup_start(p_by uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare k text; l uuid;
begin
  perform pg_advisory_xact_lock(727112);
  update public.backup_log set ok=false,done_at=now(),err='Hosting មិនឆ្លើយតប' where ok is null and at<now()-interval '10 minutes';
  delete from app.backup_ticket where expires<now();
  delete from public.backup_log where at<now()-interval '400 days';
  select id into l from public.backup_log where ok is null order by at desc limit 1;
  if l is not null then return l; end if;
  k:=encode(extensions.gen_random_bytes(32),'hex');
  insert into public.backup_log(by_who) values(p_by) returning id into l;
  insert into app.backup_ticket values(encode(extensions.digest(k,'sha256'),'hex'),l,now()+interval '10 minutes');
  perform net.http_post(url:='https://pos.adsadviser.com/backup.php',body:=jsonb_build_object('ticket',k),headers:='{"Content-Type":"application/json"}'::jsonb,timeout_milliseconds:=120000);
  return l;
end$$;
revoke all on function app.backup_start(uuid) from public,anon,authenticated;
create or replace function public.backup_now() returns uuid language plpgsql security definer set search_path='' as $$
begin
  if not coalesce(app.owner(),false) then raise exception 'គ្មានសិទ្ធិ'; end if;
  return app.backup_start(auth.uid());
end$$;
create or replace function app.backup_ok(p_ticket text) returns uuid language sql stable security definer set search_path='' as
$$select log_id from app.backup_ticket where hash=encode(extensions.digest(coalesce(p_ticket,''),'sha256'),'hex') and expires>now()$$;
revoke all on function app.backup_ok(text) from public,anon,authenticated;
-- តារាងទាំងអស់ក្នុង public ចូលដោយស្វ័យប្រវត្តិ។ Telegram token និងតំណសម្ងាត់ track មិនចូលទេ
create or replace function public.backup_part(p_ticket text,p_table text default null,p_from int default 0) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare r jsonb; k text; n int;
begin
  if app.backup_ok(p_ticket) is null then raise exception 'no'; end if;
  if p_table is null then
    select jsonb_build_object('tables',(select jsonb_agg(c.relname order by c.relname) from pg_catalog.pg_class c where c.relnamespace='public'::regnamespace and c.relkind='r' and c.relname<>'backup_log'),
      'seq',(select jsonb_object_agg(s.sequencename,s.last_value) from pg_catalog.pg_sequences s where s.schemaname='app')) into r;
    return r;
  end if;
  select a.attname into k from pg_catalog.pg_class c join pg_catalog.pg_index i on i.indrelid=c.oid and i.indisprimary join pg_catalog.pg_attribute a on a.attrelid=c.oid and a.attnum=i.indkey[0]
    where c.relnamespace='public'::regnamespace and c.relkind='r' and c.relname=p_table and p_table<>'backup_log';
  if k is null then raise exception 'no'; end if;
  n:=case when p_table in('job_files','photos') then 8 else 500 end;
  execute format('select jsonb_build_object(''size'',$2,''rows'',coalesce(jsonb_agg(to_jsonb(x)-''track'' order by x.%1$I),''[]'')) from (select * from public.%2$I order by %1$I offset $1 limit $2) x',k,p_table) into r using greatest(coalesce(p_from,0),0),n;
  return r;
end$$;
create or replace function public.backup_done(p_ticket text,p_ok boolean,p_file text,p_bytes bigint,p_rows int,p_err text) returns void language plpgsql security definer set search_path='' as $$
declare l uuid:=app.backup_ok(p_ticket);
begin
  if l is null then raise exception 'no'; end if;
  update public.backup_log set ok=coalesce(p_ok,false),done_at=now(),file=left(coalesce(p_file,''),80),bytes=greatest(coalesce(p_bytes,0),0),rows=greatest(coalesce(p_rows,0),0),err=left(coalesce(p_err,''),200) where id=l;
  delete from app.backup_ticket where log_id=l;
end$$;
revoke all on function public.backup_now(),public.backup_part(text,text,int),public.backup_done(text,boolean,text,bigint,int,text) from public,anon,authenticated;
grant execute on function public.backup_now() to authenticated;
grant execute on function public.backup_part(text,text,int),public.backup_done(text,boolean,text,bigint,int,text) to anon;
-- 2 ព្រឹក ម៉ោងភ្នំពេញ (19:00 UTC)
select cron.schedule('ads-adviser-backup','0 19 * * *','select app.backup_start(null)');

-- ---------- កំណែ 11.3៖ ភ្ញៀវសួរតម្លៃ ----------
-- អ្នកដែលសួរ តែមិនទាន់ទិញ។ next_on = ថ្ងៃត្រូវឆាតទៅវិញ។ គ្មានថ្លៃដើម ឬចំណេញនៅទីនេះទេ
create table if not exists public.leads(
  id uuid primary key default gen_random_uuid(), date date not null default app.today(),
  name text not null check(btrim(name)<>'' and length(name)<=120), contact text not null default '' check(length(contact)<=120),
  link text not null default '' check(link='' or (length(link)<=300 and link ~* '^https?://[^\s"''<>]+$')),
  source text not null default '' check(length(source)<=120), service text not null default '' check(length(service)<=300),
  price numeric(12,2) check(price>=0), note text not null default '' check(length(note)<=1000),
  status text not null default 'open' check(status in('open','won','lost')), why text not null default '' check(length(why)<=200),
  next_on date, chats int not null default 0 check(chats between 0 and 9999), last_on date, done_on date,
  customer_id uuid references public.customers(id) on delete set null, quote_id uuid references public.quotes(id) on delete set null,
  invoice_id uuid references public.invoices(id) on delete set null, staff_id uuid references public.profiles(id) on delete set null,
  created_by uuid default auth.uid() references public.profiles(id) on delete set null, created_at timestamptz not null default now(),
  check((status='open')=(next_on is not null)));
create index if not exists leads_due on public.leads(next_on) where status='open';
create index if not exists leads_done on public.leads(done_on);
create index if not exists leads_customer on public.leads(customer_id);
create index if not exists leads_quote on public.leads(quote_id);
create index if not exists leads_invoice on public.leads(invoice_id);
create index if not exists leads_staff on public.leads(staff_id);
create index if not exists leads_by on public.leads(created_by);
alter table public.leads enable row level security;
revoke all on public.leads from anon,authenticated;
grant select,delete on public.leads to authenticated;
grant insert(name,contact,link,source,service,price,note,next_on,staff_id,customer_id),
  update(name,contact,link,source,service,price,note,next_on,staff_id,status,why,chats,last_on,invoice_id) on public.leads to authenticated;
drop policy if exists r on public.leads; create policy r on public.leads for select to authenticated using (app.member());
drop policy if exists i on public.leads; create policy i on public.leads for insert to authenticated with check (app.member());
drop policy if exists u on public.leads; create policy u on public.leads for update to authenticated using (app.member()) with check (app.member());
drop policy if exists d on public.leads; create policy d on public.leads for delete to authenticated using (app.mgr());
drop trigger if exists audit on public.leads;
create trigger audit after update or delete on public.leads for each row execute function app.audit();

-- លេខទូរស័ព្ទ ឬ Telegram ដដែល ទោះសរសេរមានចន្លោះ
create or replace function app.ckey(t text) returns text language sql immutable set search_path='' as
$$select case when length(k)>5 then k end from (select lower(regexp_replace(coalesce(t,''),'[\s().-]','','g')) k) z$$;
create or replace function app.lead_fix() returns trigger language plpgsql security definer set search_path='' as $$
begin
  if new.status='open' then new.done_on:=null; new.why:=''; new.invoice_id:=null; new.next_on:=coalesce(new.next_on,app.today()+3);
  else
    new.next_on:=null;
    if tg_op='INSERT' or old.status is distinct from new.status then new.done_on:=app.today(); end if;
  end if;
  if new.invoice_id is not null and new.customer_id is null then select customer_id into new.customer_id from public.invoices where id=new.invoice_id; end if;
  if new.customer_id is null and app.ckey(new.contact) is not null then
    select id into new.customer_id from public.customers where app.ckey(contact)=app.ckey(new.contact) order by created_at limit 1; end if;
  return new;
end$$;
drop trigger if exists lead_fix on public.leads;
create trigger lead_fix before insert or update on public.leads for each row execute function app.lead_fix();
-- មិនទិញ = សម្រង់តម្លៃដែលនៅចាំ ត្រូវបិទដែរ
create or replace function app.lead_lost() returns trigger language plpgsql security definer set search_path='' as $$
begin
  if new.status='lost' and old.status='open' and new.quote_id is not null then update public.quotes set status='rejected' where id=new.quote_id and status='open'; end if;
  return null;
end$$;
drop trigger if exists lead_lost on public.leads;
create trigger lead_lost after update of status on public.leads for each row execute function app.lead_lost();
-- សម្រង់តម្លៃថ្មី = ភ្ញៀវត្រូវតាមដាន (ភ្ជាប់ទៅភ្ញៀវដែលមានស្រាប់ បើជាមនុស្សតែមួយ)
create or replace function app.lead_quote() returns trigger language plpgsql security definer set search_path='' as $$
declare l uuid; s text;
begin
  if tg_op='UPDATE' then
    if new.status is distinct from old.status and new.status<>'open' then
      update public.leads set status=case new.status when 'accepted' then 'won' else 'lost' end,why=case new.status when 'accepted' then '' else 'បដិសេធសម្រង់តម្លៃ' end,invoice_id=new.invoice_id
        where quote_id=new.id and status='open'; end if;
    return null;
  end if;
  if new.status<>'open' then return null; end if;
  select left(string_agg(distinct coalesce(nullif(i->>'service',''),i->>'name'),', '),300) into s from jsonb_array_elements(new.items) i;
  select id into l from public.leads where status='open' and (customer_id=new.customer_id or app.ckey(contact)=app.ckey(new.contact)
    or (contact='' and lower(btrim(name))=lower(btrim(new.name)))) order by created_at desc limit 1;
  if l is not null then update public.leads set quote_id=new.id,service=coalesce(s,service),price=new.total where id=l;
  else insert into public.leads(name,contact,source,service,price,next_on,customer_id,quote_id,staff_id,created_by)
    values(left(new.name,120),left(new.contact,120),left(new.source,120),coalesce(s,''),new.total,app.today()+3,new.customer_id,new.id,
      (select id from public.profiles where id=new.created_by),(select id from public.profiles where id=new.created_by)); end if;
  return null;
end$$;
drop trigger if exists lead_quote on public.quotes;
create trigger lead_quote after insert or update on public.quotes for each row execute function app.lead_quote();
-- លក់សេវាដែលភ្ញៀវធ្លាប់សួរ = ទិញហើយ
create or replace function app.lead_sold() returns trigger language plpgsql security definer set search_path='' as $$
begin
  update public.leads l set status='won',invoice_id=new.invoice_id,customer_id=new.customer_id
    where l.status='open' and (l.service='' or l.service=new.service)
      and (l.customer_id=new.customer_id or app.ckey(l.contact)=(select app.ckey(c.contact) from public.customers c where c.id=new.customer_id));
  return null;
end$$;
drop trigger if exists lead_sold on public.jobs;
create trigger lead_sold after insert on public.jobs for each row execute function app.lead_sold();
revoke all on function app.lead_fix(),app.lead_lost(),app.lead_quote(),app.lead_sold() from public,anon,authenticated;

create or replace function public.counts() returns jsonb language plpgsql stable security invoker set search_path='' as $$
begin
  return (select jsonb_build_object('open',count(*) filter(where status not in('done','cancel')),'late',count(*) filter(where why='late'),'owe',coalesce(sum(balance),0),'follow',count(why),'today',count(*) filter(where why='today'),
    'sales_today',coalesce(sum(price) filter(where date=app.today() and status<>'cancel'),0),'inv_today',count(distinct invoice_id) filter(where date=app.today() and status<>'cancel'),
    'received_today',(select coalesce(sum(amount),0) from public.payments where date=app.today()),
    'status',jsonb_build_object('new',count(*) filter(where status='new'),'doing',count(*) filter(where status='doing'),'wait',count(*) filter(where status='wait')),
    'subs_due',(select count(*) from public.subs where active and next_on<=app.today()+3),
    'leads',(select count(*) from public.leads where status='open' and next_on<=app.today()),
    'stock',(select count(*) from public.stock_v where not sold)) from public.jobs_v);
end$$;
create or replace function app.daily() returns void language plpgsql security definer set search_path='' as $$
declare m text; k int; m2 text; k2 int; m3 text; k3 int;
begin
  select count(*),string_agg(line,E'\n') into k,m from (
    select format('%s %s: %s, %s%s',case when j.due<app.today() then '🔴 ហួសកំណត់' else '🟡 ថ្ងៃនេះ' end,j.no,c.name,j.service,coalesce(' ('||p.name||')','')) line
    from public.jobs j join public.customers c on c.id=j.customer_id left join public.profiles p on p.id=j.staff_id
    where j.status in ('new','doing','wait') and j.due<=app.today() order by j.due limit 30) z;
  if k>0 then perform app.tg('📋 ការងារត្រូវតាមដាន '||to_char(app.today(),'DD/MM/YYYY')||E'\n'||m); end if;
  select count(*),string_agg(format('%s: %s, %s (%s)',to_char(s.next_on,'DD/MM'),c.name,s.service,app.usd(s.price)),E'\n' order by s.next_on) into k2,m2
    from public.subs s join public.customers c on c.id=s.customer_id where s.active and s.next_on<=app.today()+3;
  if k2>0 then perform app.tg(E'🔁 សេវាប្រចាំខែដល់ថ្ងៃ\n'||m2); end if;
  select count(*),string_agg(line,E'\n') into k3,m3 from (
    select concat_ws(', ',l.name,nullif(l.contact,''),nullif(l.service,''),app.usd(l.price))||coalesce(' ('||p.name||')','') line
    from public.leads l left join public.profiles p on p.id=l.staff_id where l.status='open' and l.next_on<=app.today() order by l.next_on limit 30) z;
  if k3>0 then perform app.tg(E'💬 ភ្ញៀវសួរតម្លៃ ត្រូវឆាតទៅវិញថ្ងៃនេះ\n'||m3); end if;
end$$;
notify pgrst,'reload schema';

-- ---------- កំណែ 11.5៖ រូបផេករបស់អតិថិជន ----------
create table if not exists public.page_photos(
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete cascade,
  page text not null check(btrim(page)<>'' and length(page)<=120),
  img text not null check(length(img)<=200000 and img ~ '^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$'),
  created_by uuid references public.profiles(id) on delete set null, updated_at timestamptz not null default now(),
  unique(customer_id,page));
create index if not exists page_photos_by on public.page_photos(created_by);
alter table public.page_photos enable row level security;
revoke all on public.page_photos from anon,authenticated;
drop policy if exists r on public.page_photos;
create policy r on public.page_photos for select to authenticated using (app.member());
grant select on public.page_photos to authenticated;
-- p_pages = ផេកទាំងអស់របស់អតិថិជន [{n:ឈ្មោះ, o:ឈ្មោះចាស់, img:រូបថ្មី ឬ null}]។ គ្មាន img = រក្សារូបចាស់។ ផេកដែលគ្មានក្នុងបញ្ជី រូបត្រូវលុប
create or replace function public.set_page_photos(p_customer uuid,p_pages jsonb) returns void language plpgsql security definer set search_path='' as $$
declare old jsonb;
begin
  if not coalesce(app.member(),false) then raise exception 'គ្មានសិទ្ធិ'; end if;
  if p_pages is null or jsonb_typeof(p_pages)<>'array' or jsonb_array_length(p_pages)>25 then raise exception 'ទិន្នន័យមិនត្រឹមត្រូវ'; end if;
  perform 1 from public.customers where id=p_customer for update;
  if not found then raise exception 'រកអតិថិជនមិនឃើញ'; end if;
  select coalesce(jsonb_object_agg(page,img),'{}') into old from public.page_photos where customer_id=p_customer;
  delete from public.page_photos where customer_id=p_customer;
  insert into public.page_photos(customer_id,page,img,created_by)
    select p_customer,z.n,z.img,auth.uid() from (select btrim(x->>'n') n,case when x ? 'img' then x->>'img' else old->>(x->>'o') end img from jsonb_array_elements(p_pages) x) z where z.img is not null;
end$$;
revoke all on function public.set_page_photos(uuid,jsonb) from public,anon;
grant execute on function public.set_page_photos(uuid,jsonb) to authenticated;
-- រូបធំ៖ Backup យកម្តង 8
create or replace function public.backup_part(p_ticket text,p_table text default null,p_from int default 0) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare r jsonb; k text; n int;
begin
  if app.backup_ok(p_ticket) is null then raise exception 'no'; end if;
  if p_table is null then
    select jsonb_build_object('tables',(select jsonb_agg(c.relname order by c.relname) from pg_catalog.pg_class c where c.relnamespace='public'::regnamespace and c.relkind='r' and c.relname<>'backup_log'),
      'seq',(select jsonb_object_agg(s.sequencename,s.last_value) from pg_catalog.pg_sequences s where s.schemaname='app')) into r;
    return r;
  end if;
  select a.attname into k from pg_catalog.pg_class c join pg_catalog.pg_index i on i.indrelid=c.oid and i.indisprimary join pg_catalog.pg_attribute a on a.attrelid=c.oid and a.attnum=i.indkey[0]
    where c.relnamespace='public'::regnamespace and c.relkind='r' and c.relname=p_table and p_table<>'backup_log';
  if k is null then raise exception 'no'; end if;
  n:=case when p_table in('job_files','photos','page_photos') then 8 else 500 end;
  execute format('select jsonb_build_object(''size'',$2,''rows'',coalesce(jsonb_agg(to_jsonb(x)-''track'' order by x.%1$I),''[]'')) from (select * from public.%2$I order by %1$I offset $1 limit $2) x',k,p_table) into r using greatest(coalesce(p_from,0),0),n;
  return r;
end$$;
notify pgrst,'reload schema';

-- រូបអ្នកណែនាំ៖ នៅក្នុង photos ដដែល។ មើលបានអ្នកមានគណនី ដាក់បានតែអ្នកគ្រប់គ្រង
alter table public.photos add column if not exists ref_id uuid references public.referrers(id) on delete cascade;
create unique index if not exists photos_ref on public.photos(ref_id);
alter table public.photos drop constraint if exists photos_check;
alter table public.photos drop constraint if exists photos_one;
alter table public.photos add constraint photos_one check(num_nonnulls(customer_id,profile_id,ref_id)=1);
create or replace function public.set_photo(p_kind text,p_id uuid,p_img text) returns void language plpgsql security definer set search_path='' as $$
begin
  if not coalesce(app.member(),false) or p_kind is null or p_kind not in('customer','staff','ref') then raise exception 'គ្មានសិទ្ធិ'; end if;
  if p_kind='staff' and p_id is distinct from auth.uid() and not coalesce(app.can_pay(p_id),false) then raise exception 'គ្មានសិទ្ធិ'; end if;
  if p_kind='ref' and not coalesce(app.mgr(),false) then raise exception 'គ្មានសិទ្ធិ'; end if;
  if p_img is null then
    delete from public.photos where case p_kind when 'customer' then customer_id when 'ref' then ref_id else profile_id end=p_id;
  elsif p_kind='customer' then
    insert into public.photos(customer_id,img,created_by) values(p_id,p_img,auth.uid()) on conflict(customer_id) do update set img=excluded.img,created_by=excluded.created_by,updated_at=now();
  elsif p_kind='ref' then
    insert into public.photos(ref_id,img,created_by) values(p_id,p_img,auth.uid()) on conflict(ref_id) do update set img=excluded.img,created_by=excluded.created_by,updated_at=now();
  else
    insert into public.photos(profile_id,img,created_by) values(p_id,p_img,auth.uid()) on conflict(profile_id) do update set img=excluded.img,created_by=excluded.created_by,updated_at=now();
  end if;
end$$;
revoke all on function public.set_photo(text,uuid,text) from public,anon;
grant execute on function public.set_photo(text,uuid,text) to authenticated;
notify pgrst,'reload schema';
notify pgrst,'reload schema';
