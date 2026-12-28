-- The IngUn account, for every IngUn app, and the register of device numbers.
-- Run once in a Supabase project of its own; running it again does no harm.
-- Apps reach the tables only through the functions at the end.

create schema if not exists ingun;
revoke all on schema ingun from public, anon, authenticated;

-- What a person's apps remember: app 'desk', kind 'device', key '2256574536'.
-- A new app needs no table of its own, only a name of its own.
create table if not exists ingun.items (
  person uuid not null references auth.users (id) on delete cascade,
  app text not null,
  kind text not null,
  key text not null,
  value jsonb not null,
  changed bigint not null, -- when, by the device's clock, in milliseconds
  gone boolean not null default false,
  primary key (person, app, kind, key)
);

-- One number for one machine, for good.
create table if not exists ingun.desks (
  id bigint primary key check (id between 1000000000 and 9999999999),
  proof text not null unique check (proof ~ '^[0-9a-f]{64}$'),
  since timestamptz not null default now()
);

-- How many new numbers, or accounts, one address took in an hour.
create table if not exists ingun.claims (
  who text not null,
  hour timestamptz not null,
  n int not null default 1,
  primary key (who, hour)
);

alter table ingun.items enable row level security;
alter table ingun.desks enable row level security;
alter table ingun.claims enable row level security;
revoke all on all tables in schema ingun from public, anon, authenticated;

-- Takes what changed on one device and gives back all there is. For each
-- item the newer change stays.
create or replace function public.sync(p_app text, p_items jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  latest bigint := (extract(epoch from now()) * 1000)::bigint;
begin
  if me is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if p_app !~ '^[a-z][a-z0-9-]{0,30}$' or jsonb_typeof(p_items) <> 'array'
    or jsonb_array_length(p_items) > 1000 then
    raise exception 'not a list of items' using errcode = '22023';
  end if;
  -- One at a time for one person, so that the limit below holds.
  perform pg_advisory_xact_lock(hashtextextended(me::text, 0));
  insert into ingun.items as old (person, app, kind, key, value, changed, gone)
  select distinct on (i.kind, i.key) me, p_app, i.kind, i.key,
    case when coalesce(i.gone, false) then '{}' else i.value end,
    -- A clock that runs ahead must not win for ever.
    least(i.changed, latest), coalesce(i.gone, false)
  from jsonb_to_recordset(p_items) as i (kind text, key text, value jsonb, changed bigint, gone boolean)
  where i.kind ~ '^[a-z][a-z0-9-]{0,30}$' and length(i.key) between 1 and 200
    and i.changed > 0
    and (i.gone or pg_column_size(i.value) <= 4000)
  order by i.kind, i.key, i.changed desc
  on conflict (person, app, kind, key) do update
    set value = excluded.value, changed = excluded.changed, gone = excluded.gone
    where excluded.changed > old.changed;
  -- What was removed long ago is known everywhere by now.
  delete from ingun.items where person = me and gone and changed < latest - 180 * 86400000::bigint;
  if (select count(*) from ingun.items where person = me) > 5000 then
    raise exception 'too many items' using errcode = '54000';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('kind', kind, 'key', key, 'value', value, 'changed', changed, 'gone', gone))
    from ingun.items where person = me and app = p_app), '[]');
end $$;

-- The number of the machine that can show p_proof: the one it has, or the one
-- it wants if nobody has that, or a free one.
create or replace function public.desk_claim(p_proof text, p_want bigint)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  mine bigint;
  try bigint := p_want;
  heads json := nullif(current_setting('request.headers', true), '')::json;
  caller text := md5(coalesce(heads ->> 'cf-connecting-ip', heads ->> 'x-forwarded-for', ''));
  taken int;
begin
  if p_proof is null or p_proof !~ '^[0-9a-f]{64}$' or p_want is null
    or p_want not between 1000000000 and 9999999999 then
    raise exception 'not a device' using errcode = '22023';
  end if;
  select id into mine from ingun.desks where proof = p_proof;
  if found then return mine; end if;
  -- An office may set up many devices at once; nobody may use up the numbers.
  delete from ingun.claims where hour < now() - interval '1 day';
  insert into ingun.claims as c (who, hour) values (caller, date_trunc('hour', now()))
    on conflict (who, hour) do update set n = c.n + 1 returning n into taken;
  if taken > 200 then raise exception 'too many new devices' using errcode = '54000'; end if;
  for i in 1..20 loop
    insert into ingun.desks (id, proof) values (try, p_proof) on conflict do nothing returning id into mine;
    if found then return mine; end if;
    select id into mine from ingun.desks where proof = p_proof;
    if found then return mine; end if;
    try := 1000000000 + floor(random() * 9000000000)::bigint;
  end loop;
  raise exception 'no free number' using errcode = '54000';
end $$;

-- Removes the person who asks, with all that their apps remember.
create or replace function public.delete_account()
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  delete from auth.users where id = auth.uid();
end $$;

-- Whether the address p_who may create one more account now; for the function
-- in server/functions/signup alone.
create or replace function public.may_sign_up(p_who text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  taken int;
begin
  delete from ingun.claims where hour < now() - interval '1 day';
  insert into ingun.claims as c (who, hour) values ('signup:' || md5(coalesce(p_who, '')), date_trunc('hour', now()))
    on conflict (who, hour) do update set n = c.n + 1 returning n into taken;
  return taken <= 20;
end $$;

revoke all on function public.sync(text, jsonb), public.desk_claim(text, bigint), public.delete_account(), public.may_sign_up(text) from public, anon, authenticated;
grant execute on function public.sync(text, jsonb), public.delete_account() to authenticated;
grant execute on function public.desk_claim(text, bigint) to anon, authenticated;
grant execute on function public.may_sign_up(text) to service_role;
