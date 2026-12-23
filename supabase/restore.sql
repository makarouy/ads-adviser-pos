-- ស្តារទិន្នន័យពី file Backup ទៅ database ថ្មី (សម្រាប់អ្នកបច្ចេកទេស)
-- 1. បង្កើត project ថ្មី ហើយដំណើរការ schema.sql   2. gunzip ads-pos-….json.gz
-- 3. psql "$DB_URL" -v ON_ERROR_STOP=1 -v file=/full/path/ads-pos-….json -f restore.sql
-- មិនដំណើរការទេ បើ database នោះមានការងាររួចហើយ។ អ្នកប្រើត្រូវបង្កើតឡើងវិញក្នុង Authentication ដោយប្រើ id ដដែលពីតារាង profiles។
begin;
create temp table bk(d jsonb) on commit drop;
\set content `cat :'file'`
insert into bk values(:'content'::jsonb);
do $$declare t text; c text; q text; v bigint; n bigint; begin
  if exists(select 1 from public.jobs) or exists(select 1 from public.customers) then raise exception 'database នេះមានទិន្នន័យរួចហើយ'; end if;
  set local session_replication_role=replica;
  for t in select jsonb_object_keys(d->'tables') from bk loop
    if to_regclass('public.'||quote_ident(t)) is null then raise exception 'គ្មានតារាង %',t; end if;
    execute format('delete from public.%I',t);
    select string_agg(quote_ident(a.attname),',') into c from pg_attribute a where a.attrelid=('public.'||quote_ident(t))::regclass and a.attnum>0 and not a.attisdropped and a.attgenerated=''
      and exists(select 1 from bk,jsonb_array_elements(d->'tables'->t) r where r ? a.attname);
    if c is null then continue; end if;
    execute format('insert into public.%1$I(%2$s) overriding system value select %2$s from jsonb_populate_recordset(null::public.%1$I,(select d->''tables''->%1$L from bk))',t,c);
    for q in select a.attname from pg_attribute a where a.attrelid=('public.'||quote_ident(t))::regclass and a.attidentity<>'' loop
      execute format('select setval(pg_get_serial_sequence(%L,%L),greatest(max(%I),1)) from public.%I','public.'||t,q,q,t);
    end loop;
  end loop;
  for q,v in select key,value::bigint from bk,jsonb_each_text(d->'seq') where value is not null loop perform setval(('app.'||quote_ident(q))::regclass,v); end loop;
  select sum(jsonb_array_length(value)) into n from bk,jsonb_each(d->'tables');
  if n<>(select (d->>'rows')::bigint from bk) then raise exception 'ចំនួនមិនត្រូវ'; end if;
  raise notice 'ស្តារបាន % ជួរ',n;
end$$;
commit;
