-- SplitMate Supabase schema. Paste into Supabase Dashboard > SQL Editor > Run (safe to re-run).
-- Plan: docs/engineering/plans/2026-10-25-supabase-sync.md
-- Mirrors the local drift tables (snake_case). Money = bigint paise. Ids are text (local UUIDs).
-- Every synced table has: owner_id, created_at (ms), client_updated_at (ms, = local updatedAt, drives
-- last-write-wins), deleted_at (ms tombstone), updated_at (server time, set by trigger, pull cursor).
-- No hard deletes: there is no DELETE policy, clients soft-delete via deleted_at.

create extension if not exists pgcrypto;

-- ---------- profiles (one per auth user) ----------
create table if not exists public.profiles (
  id           uuid primary key references auth.users(id) on delete cascade,
  email        text,
  display_name text,
  person_id    text,                       -- this user's own row in public.people
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email) values (new.id, new.email) on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- synced tables ----------
create table if not exists public.people (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  user_id uuid,                             -- set when a real user claims this contact (RPC only)
  display_name text not null,
  avatar_color_hex text not null default '#10B981',
  phone text,
  created_at bigint not null, client_updated_at bigint not null, deleted_at bigint,
  updated_at timestamptz not null default now()
  -- is_current_user is NOT synced: it is per device, derived locally from user_id = my uid.
);
create table if not exists public.groups (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  name text not null,
  type text not null default 'Trip',
  icon_name text not null default 'beach',
  invite_code text not null unique
    default upper(translate(encode(gen_random_bytes(8), 'hex'), '01', 'GH')),
  simplify_debts boolean not null default false,
  created_at bigint not null, client_updated_at bigint not null, deleted_at bigint,
  updated_at timestamptz not null default now()
);
create table if not exists public.group_members (
  group_id text not null,
  person_id text not null,
  owner_id uuid not null default auth.uid(),
  created_at bigint not null, client_updated_at bigint not null, deleted_at bigint,
  updated_at timestamptz not null default now(),
  primary key (group_id, person_id)
);
create table if not exists public.expenses (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  group_id text,                            -- null = non-group expense
  payer_person_id text not null,
  description text not null,
  amount bigint not null,                   -- paise
  split_type text not null default 'EQUAL',
  category text not null default 'Food',
  date_millis bigint not null,
  note text,
  created_at bigint not null, client_updated_at bigint not null, deleted_at bigint,
  updated_at timestamptz not null default now()
);
create table if not exists public.expense_participants (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  expense_id text not null,
  person_id text not null,
  share_amount bigint not null,             -- paise
  percentage double precision,
  paid_amount bigint not null default 0,    -- paise
  split_input double precision,
  created_at bigint not null, client_updated_at bigint not null, deleted_at bigint,
  updated_at timestamptz not null default now()
);
create table if not exists public.settlements (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  group_id text,
  from_person_id text not null,
  to_person_id text not null,
  amount bigint not null,                   -- paise
  payment_method text not null default 'Cash',
  note text,
  date_millis bigint not null,
  created_at bigint not null, client_updated_at bigint not null, deleted_at bigint,
  updated_at timestamptz not null default now()
);
create table if not exists public.expense_comments (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  expense_id text not null,
  person_id text not null,
  body text not null,
  created_at bigint not null, client_updated_at bigint not null, deleted_at bigint,
  updated_at timestamptz not null default now()
);
create table if not exists public.expense_history (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  expense_id text not null,
  person_id text not null,
  action text not null,
  summary text not null,
  created_at bigint not null, client_updated_at bigint not null, deleted_at bigint,
  updated_at timestamptz not null default now()
);

-- What someone removed from a group asks of it (SM-51): to join again, or to add an entry they made
-- before their phone knew. Written only by the functions below, there is no insert or update policy.
create table if not exists public.group_requests (
  id text primary key,                      -- for an entry: the id of the expense or payment
  group_id text not null,
  owner_id uuid not null,                   -- the removed account
  person_id text not null,
  kind text not null check (kind in ('join', 'expense', 'settlement', 'change')),
  entry jsonb,                              -- the row as the phone would have uploaded it
  parts jsonb,                              -- the shares of an expense
  status text not null default 'pending' check (status in ('pending', 'added', 'refused')),
  answered_by uuid,
  created_at timestamptz not null default clock_timestamp()
);
create unique index if not exists idx_req_one_join on public.group_requests (group_id, owner_id)
  where kind = 'join' and status = 'pending';
create index if not exists idx_req_group on public.group_requests (group_id);
create index if not exists idx_req_owner on public.group_requests (owner_id);

-- Indexes: pull cursor (updated_at, id) per table + lookup columns used by RLS helpers.
create index if not exists idx_people_upd    on public.people (updated_at, id);
create index if not exists idx_people_user   on public.people (user_id) where user_id is not null;
create index if not exists idx_groups_upd    on public.groups (updated_at, id);
create index if not exists idx_gm_upd        on public.group_members (updated_at, group_id, person_id);
create index if not exists idx_gm_person     on public.group_members (person_id);
create index if not exists idx_exp_upd       on public.expenses (updated_at, id);
create index if not exists idx_exp_group     on public.expenses (group_id);
create index if not exists idx_part_upd      on public.expense_participants (updated_at, id);
create index if not exists idx_part_expense  on public.expense_participants (expense_id);
create index if not exists idx_part_person   on public.expense_participants (person_id);
create index if not exists idx_set_upd       on public.settlements (updated_at, id);
create index if not exists idx_set_group     on public.settlements (group_id);
create index if not exists idx_cmt_upd       on public.expense_comments (updated_at, id);
create index if not exists idx_cmt_expense   on public.expense_comments (expense_id);
create index if not exists idx_hist_upd      on public.expense_history (updated_at, id);
create index if not exists idx_hist_expense  on public.expense_history (expense_id);

-- ---------- triggers ----------
-- Last-write-wins on client_updated_at. A stale or identical write (offline edit older than the server
-- copy, or an echo of a pulled row) is silently skipped, so it does not bump updated_at.
-- clock_timestamp() (not now()) so updated_at is the real write time; clients also re-pull with a
-- small overlap because commit order can differ slightly from timestamp order.
create or replace function public.sync_touch() returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' then
    if new.client_updated_at <= old.client_updated_at then return null; end if;
    new.owner_id   := old.owner_id;
    new.created_at := old.created_at;
  end if;
  new.updated_at := clock_timestamp();
  return new;
end $$;

-- A client may only claim itself (insert) and may never change user_id later; the join_group RPC
-- (security definer, so current_user is not 'authenticated') is the only path that links a contact.
-- Nobody can delete another account's own person: that would lock the account out of its groups.
create or replace function public.people_guard() returns trigger language plpgsql as $$
begin
  if current_user in ('authenticated', 'anon') then
    if tg_op = 'INSERT' then
      if new.user_id is not null and new.user_id <> auth.uid() then
        raise exception 'cannot link another user';
      end if;
    else
      new.user_id := old.user_id;
      if old.user_id is not null and old.user_id <> auth.uid() then
        new.deleted_at := old.deleted_at;
      end if;
    end if;
  end if;
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['people','groups','group_members','expenses','expense_participants',
                           'settlements','expense_comments','expense_history'] loop
    execute format('drop trigger if exists trg_touch on public.%I', t);
    execute format('create trigger trg_touch before insert or update on public.%I
                    for each row execute function public.sync_touch()', t);
  end loop;
end $$;
drop trigger if exists trg_people_guard on public.people;
create trigger trg_people_guard before insert or update on public.people
  for each row execute function public.people_guard();

create or replace function public.profile_touch() returns trigger language plpgsql as $$
begin
  new.id := old.id; new.email := old.email; new.updated_at := now(); return new;
end $$;
drop trigger if exists trg_profile_touch on public.profiles;
create trigger trg_profile_touch before update on public.profiles
  for each row execute function public.profile_touch();

-- ---------- RLS helpers (security definer = they bypass RLS, which avoids policy recursion) ----------
create or replace function public.my_person_ids() returns setof text
language sql stable security definer set search_path = public as $$
  select id from public.people where user_id = auth.uid() and deleted_at is null
$$;

-- Deleting a group also ends every membership in it. Those members keep access, so the delete itself
-- reaches their phones; someone removed before that does not.
create or replace function public.is_group_member(gid text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.group_members gm
                 join public.people p on p.id = gm.person_id
                 left join public.groups g on g.id = gm.group_id
                 where gm.group_id = gid and (gm.deleted_at is null or gm.deleted_at >= g.deleted_at)
                   and p.user_id = auth.uid() and p.deleted_at is null)
$$;

-- My membership was ended and I am not back in.
create or replace function public.was_removed(gid text) returns boolean
language sql stable security definer set search_path = public as $$
  select not public.is_group_member(gid)
     and exists (select 1 from public.group_members gm
                 join public.people p on p.id = gm.person_id
                 where gm.group_id = gid and p.user_id = auth.uid()) -- also when that person row was deleted
$$;

-- The creator needs access before the first member row is uploaded, but not after being removed.
create or replace function public.can_access_group(gid text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_group_member(gid)
      or (exists (select 1 from public.groups g where g.id = gid and g.owner_id = auth.uid())
          and not public.was_removed(gid))
$$;

-- Group expense: group members. Non-group expense: creator, payer, or any participant.
create or replace function public.can_access_expense(eid text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.expenses e
    where e.id = eid and (
      e.owner_id = auth.uid()
      or (e.group_id is not null and public.can_access_group(e.group_id))
      or e.payer_person_id in (select public.my_person_ids())
      or exists (select 1 from public.expense_participants ep
                 where ep.expense_id = e.id and ep.person_id in (select public.my_person_ids()))))
$$;

-- Changing one: inside a group only its members, so not someone removed who still sees the expense.
create or replace function public.can_write_expense(eid text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.can_access_expense(eid) and exists (
    select 1 from public.expenses e where e.id = eid and (e.group_id is null or public.can_access_group(e.group_id)))
$$;

create or replace function public.can_access_settlement(sid text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.settlements s
    where s.id = sid and (
      s.owner_id = auth.uid()
      or (s.group_id is not null and public.can_access_group(s.group_id))
      or s.from_person_id in (select public.my_person_ids())
      or s.to_person_id in (select public.my_person_ids())))
$$;

create or replace function public.can_see_person(pid text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.people p where p.id = pid and (p.owner_id = auth.uid() or p.user_id = auth.uid()))
      or exists (select 1 from public.group_members gm
                 where gm.person_id = pid and public.can_access_group(gm.group_id))
      or exists (select 1 from public.expense_participants ep
                 where ep.person_id = pid and public.can_access_expense(ep.expense_id))
      or exists (select 1 from public.expenses e
                 where e.payer_person_id = pid and public.can_access_expense(e.id))
      or exists (select 1 from public.settlements s
                 where (s.from_person_id = pid or s.to_person_id = pid) and public.can_access_settlement(s.id))
$$;

create or replace function public.shares_group_with(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.group_members a
    join public.people pa on pa.id = a.person_id and pa.user_id = uid
    join public.group_members b on b.group_id = a.group_id and b.deleted_at is null
    join public.people pb on pb.id = b.person_id and pb.user_id = auth.uid()
    where a.deleted_at is null)
$$;

-- ---------- RLS ----------
-- The app upserts (INSERT ... ON CONFLICT DO UPDATE), so Postgres also checks each SELECT policy
-- against the row being inserted. The helpers above read the table and cannot see that row yet, so
-- every SELECT policy first tests the row's own columns; without that no new row can be pushed.
do $$
declare t text;
begin
  foreach t in array array['profiles','people','groups','group_members','expenses','expense_participants',
                           'settlements','expense_comments','expense_history','group_requests'] loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.shares_group_with(id));
drop policy if exists profiles_update on public.profiles;
create policy profiles_update on public.profiles for update to authenticated
  using (id = auth.uid())
  with check (id = auth.uid() and (person_id is null or person_id in (select public.my_person_ids())));

-- people
drop policy if exists people_select on public.people;
create policy people_select on public.people for select to authenticated
  using (owner_id = auth.uid() or user_id = auth.uid() or public.can_see_person(id));
drop policy if exists people_insert on public.people;
create policy people_insert on public.people for insert to authenticated with check (owner_id = auth.uid());
drop policy if exists people_update on public.people;
create policy people_update on public.people for update to authenticated
  using (public.can_see_person(id)) with check (public.can_see_person(id));

-- groups
drop policy if exists groups_select on public.groups;
create policy groups_select on public.groups for select to authenticated
  using (owner_id = auth.uid() or public.can_access_group(id));
drop policy if exists groups_insert on public.groups;
create policy groups_insert on public.groups for insert to authenticated with check (owner_id = auth.uid());
drop policy if exists groups_update on public.groups;
create policy groups_update on public.groups for update to authenticated
  using (public.can_access_group(id)) with check (public.can_access_group(id));

-- group_members. Everyone sees their own rows, also after being removed: that is how their phone finds out.
drop policy if exists gm_select on public.group_members;
create policy gm_select on public.group_members for select to authenticated
  using (person_id in (select public.my_person_ids()) or public.can_access_group(group_id));
drop policy if exists gm_insert on public.group_members;
create policy gm_insert on public.group_members for insert to authenticated with check (public.can_access_group(group_id));
drop policy if exists gm_update on public.group_members;
create policy gm_update on public.group_members for update to authenticated
  using (public.can_access_group(group_id)) with check (public.can_access_group(group_id));

-- expenses
drop policy if exists exp_select on public.expenses;
create policy exp_select on public.expenses for select to authenticated
  using (owner_id = auth.uid() or public.can_access_expense(id));
drop policy if exists exp_insert on public.expenses;
create policy exp_insert on public.expenses for insert to authenticated
  with check (owner_id = auth.uid() and (group_id is null or public.can_access_group(group_id)));
drop policy if exists exp_update on public.expenses;
create policy exp_update on public.expenses for update to authenticated
  using (public.can_write_expense(id))
  with check (group_id is null or public.can_access_group(group_id));

-- expense_participants, expense_comments, expense_history: follow the parent expense
do $$
declare t text;
begin
  foreach t in array array['expense_participants','expense_comments','expense_history'] loop
    execute format('drop policy if exists %1$s_select on public.%1$I', t);
    execute format('create policy %1$s_select on public.%1$I for select to authenticated
                    using (public.can_access_expense(expense_id))', t);
    execute format('drop policy if exists %1$s_insert on public.%1$I', t);
    execute format('create policy %1$s_insert on public.%1$I for insert to authenticated
                    with check (public.can_write_expense(expense_id))', t);
    execute format('drop policy if exists %1$s_update on public.%1$I', t);
    execute format('create policy %1$s_update on public.%1$I for update to authenticated
                    using (public.can_write_expense(expense_id))
                    with check (public.can_write_expense(expense_id))', t);
  end loop;
end $$;

-- settlements
drop policy if exists set_select on public.settlements;
create policy set_select on public.settlements for select to authenticated
  using (owner_id = auth.uid() or public.can_access_settlement(id));
drop policy if exists set_insert on public.settlements;
create policy set_insert on public.settlements for insert to authenticated
  with check (owner_id = auth.uid() and (group_id is null or public.can_access_group(group_id)));
drop policy if exists set_update on public.settlements;
create policy set_update on public.settlements for update to authenticated
  using (public.can_access_settlement(id) and (group_id is null or public.can_access_group(group_id)))
  with check (group_id is null or public.can_access_group(group_id));

-- group_requests: read only, for the person who asked and for the group.
drop policy if exists req_select on public.group_requests;
create policy req_select on public.group_requests for select to authenticated
  using (owner_id = auth.uid() or public.can_access_group(group_id));

-- ---------- invite RPCs ----------
-- preview_group: lets a fresh user see the group name and the unclaimed contacts ("which one are you?")
-- before joining. Knowing the (unguessable, 16 hex chars) invite code is the credential.
create or replace function public.preview_group(p_code text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare g public.groups;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select * into g from public.groups where invite_code = upper(trim(p_code)) and deleted_at is null;
  if not found then raise exception 'invalid invite code'; end if;
  return jsonb_build_object(
    'group_id', g.id, 'name', g.name,
    'unclaimed', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'display_name', p.display_name)
                           order by p.display_name)
                           from public.group_members gm join public.people p on p.id = gm.person_id
                           where gm.group_id = g.id and gm.deleted_at is null
                             and p.deleted_at is null and p.user_id is null), '[]'::jsonb));
end $$;

-- join_group: adds the caller to the group. p_person_id is either an unclaimed contact of that group
-- (claim: "I am Bob") or the caller's own local person id (new row is created). Returns the group id, or
-- null when the caller was removed from the group before: then a request waits for the members.
create or replace function public.join_group(p_code text, p_person_id text, p_display_name text default null)
returns text language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  g public.groups;
  p public.people;
  nowms bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
begin
  if uid is null then raise exception 'not signed in'; end if;
  select * into g from public.groups where invite_code = upper(trim(p_code)) and deleted_at is null;
  if not found then raise exception 'invalid invite code'; end if;

  -- Removed people are not added back by the old invite: the group is asked first.
  if public.was_removed(g.id) then
    insert into public.group_requests (id, group_id, owner_id, person_id, kind)
    select gen_random_uuid()::text, g.id, uid, gm.person_id, 'join' from public.group_members gm
      join public.people mine on mine.id = gm.person_id
      where gm.group_id = g.id and mine.user_id = uid limit 1
    on conflict do nothing;
    return null;
  end if;

  select * into p from public.people where id = p_person_id;
  if found then
    if p.user_id is not null and p.user_id <> uid then raise exception 'person already claimed'; end if;
    if p.user_id is null and not exists (select 1 from public.group_members gm
         where gm.group_id = g.id and gm.person_id = p.id and gm.deleted_at is null) then
      raise exception 'person is not in this group';
    end if;
    -- greatest(): sync_touch skips a write that is not newer, and the row may carry a phone's fast clock.
    update public.people set user_id = uid, client_updated_at = greatest(nowms, client_updated_at + 1)
      where id = p.id and user_id is null;
  else
    insert into public.people (id, owner_id, user_id, display_name, created_at, client_updated_at)
    values (p_person_id, uid, uid,
            coalesce(nullif(trim(p_display_name), ''), (select email from public.profiles where id = uid), 'Member'),
            nowms, nowms);
  end if;

  insert into public.group_members (group_id, person_id, owner_id, created_at, client_updated_at)
  values (g.id, p_person_id, uid, nowms, nowms)
  on conflict (group_id, person_id) do update set deleted_at = null,
    client_updated_at = greatest(excluded.client_updated_at, group_members.client_updated_at + 1);

  update public.profiles set person_id = p_person_id where id = uid and person_id is null;
  return g.id;
end $$;

-- ---------- removed members ----------
-- offer_entry: a removed member's phone hands over an expense or payment it could not upload. A new one
-- waits for the group ('pending'). A change to one the group already has is not taken over; it is noted
-- as refused, and the group's version comes back (when the caller may know it) to replace the local one.
-- p_group is where the caller's phone has it; for an entry the group has, its real group counts.
-- 'same': the group's version is not older. 'gone': made and deleted before the group ever saw it.
create or replace function public.offer_entry(p_group text, p_kind text, p_entry jsonb, p_parts jsonb default '[]')
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_id text := p_entry->>'id';
  v_person text;
  v_removed_at timestamptz;
  v_row jsonb;
  v_group text;
  v_known boolean;
begin
  if v_id is null or p_kind not in ('expense', 'settlement') then raise exception 'bad entry'; end if;
  if p_kind = 'expense' then
    select e.group_id into v_group from public.expenses e where e.id = v_id;
  else
    select s.group_id into v_group from public.settlements s where s.id = v_id;
  end if;
  if found and (v_group is null or not public.was_removed(v_group)) then
    if not public.was_removed(p_group) then raise exception 'bad entry'; end if;
    -- His phone has it in a group he is out of, but it lives somewhere else: only the way back.
    if p_kind = 'expense' and public.can_access_expense(v_id) then
      return (select jsonb_build_object('status', 'exists', 'entry', to_jsonb(e), 'parts',
                coalesce((select jsonb_agg(to_jsonb(ep)) from public.expense_participants ep where ep.expense_id = v_id), '[]'::jsonb))
              from public.expenses e where e.id = v_id);
    elsif p_kind = 'settlement' and public.can_access_settlement(v_id) then
      return (select jsonb_build_object('status', 'exists', 'entry', to_jsonb(s), 'parts', '[]'::jsonb)
              from public.settlements s where s.id = v_id);
    end if;
    return jsonb_build_object('status', 'exists');
  end if;
  v_group := coalesce(v_group, p_group);
  if auth.uid() is null or not public.was_removed(v_group) then raise exception 'not a removed member'; end if;
  select gm.person_id, gm.updated_at into v_person, v_removed_at from public.group_members gm
    join public.people p on p.id = gm.person_id
    where gm.group_id = v_group and p.user_id = auth.uid() limit 1;

  if p_kind = 'expense' then
    select to_jsonb(e), public.can_access_expense(e.id) or e.updated_at <= v_removed_at
      into v_row, v_known from public.expenses e where e.id = v_id;
  else
    select to_jsonb(s), public.can_access_settlement(s.id) or s.updated_at <= v_removed_at
      into v_row, v_known from public.settlements s where s.id = v_id;
  end if;

  if v_row is null and p_entry->>'deleted_at' is not null then return jsonb_build_object('status', 'gone'); end if;
  if v_row is null then
    -- A deleted group cannot answer any more, so that is a no.
    insert into public.group_requests (id, group_id, owner_id, person_id, kind, entry, parts, status)
    values (v_id, v_group, auth.uid(), v_person, p_kind, p_entry, p_parts,
            case when exists (select 1 from public.groups g where g.id = v_group and g.deleted_at is null)
                 then 'pending' else 'refused' end) on conflict (id) do nothing;
    return jsonb_build_object('status', 'pending');
  end if;
  if (p_entry->>'client_updated_at')::bigint <= (v_row->>'client_updated_at')::bigint then
    return jsonb_build_object('status', 'same');
  end if;
  -- An entry the group accepted a moment ago is not a change.
  if not exists (select 1 from public.group_requests where id = v_id and owner_id = auth.uid()) then
    insert into public.group_requests (id, group_id, owner_id, person_id, kind, entry, status)
    values (v_id || ':' || (p_entry->>'client_updated_at'), v_group, auth.uid(), v_person, 'change', p_entry, 'refused')
    on conflict (id) do nothing;
  end if;
  if not v_known then return jsonb_build_object('status', 'exists'); end if;
  return jsonb_build_object('status', 'exists', 'entry', v_row,
    'parts', coalesce((select jsonb_agg(to_jsonb(ep)) from public.expense_participants ep
                       where p_kind = 'expense' and ep.expense_id = v_id), '[]'::jsonb));
end $$;

-- answer_request: any member says yes or no; the first answer counts. Returns the status it now has.
create or replace function public.answer_request(p_id text, p_accept boolean)
returns text language plpgsql security definer set search_path = public as $$
declare
  r public.group_requests;
  e public.expenses;
  s public.settlements;
  nowms bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_shares bigint; v_paid bigint; v_low bigint;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select * into r from public.group_requests where id = p_id for update;
  if not found or not public.can_access_group(r.group_id)
     or exists (select 1 from public.groups g where g.id = r.group_id and g.deleted_at is not null) then raise exception 'no such request'; end if;
  if r.status <> 'pending' then return r.status; end if;
  -- Only people the group knows, or a contact the sender made: nobody else can be given a debt.
  if p_accept and r.kind <> 'join' and exists (
    select 1 from (
      select r.entry->>k as id from unnest(array['payer_person_id', 'from_person_id', 'to_person_id']) k
      union select x->>'person_id' from jsonb_array_elements(coalesce(r.parts, '[]'::jsonb)) x) who
    where who.id is not null
      and not exists (select 1 from public.group_members gm where gm.group_id = r.group_id and gm.person_id = who.id)
      and not exists (select 1 from public.people p where p.id = who.id and p.owner_id = r.owner_id)
      and not exists (select 1 from public.expense_participants ep join public.expenses e2 on e2.id = ep.expense_id
                      where e2.group_id = r.group_id and ep.person_id = who.id)) then
    raise exception 'bad entry';
  end if;

  if p_accept and r.kind = 'join' then
    update public.group_members set deleted_at = null, client_updated_at = greatest(nowms, client_updated_at + 1)
      where group_id = r.group_id and person_id = r.person_id;

  elsif p_accept and r.kind = 'expense' then
    e := jsonb_populate_record(null::public.expenses, r.entry);
    select sum(x.share_amount), sum(coalesce(x.paid_amount, 0)), min(least(x.share_amount, coalesce(x.paid_amount, 0)))
      into v_shares, v_paid, v_low from jsonb_populate_recordset(null::public.expense_participants, r.parts) x;
    if e.amount is null or e.amount <= 0 or v_shares is distinct from e.amount
       or v_low < 0 or v_paid not in (0, e.amount) then
      raise exception 'bad entry';
    end if;
    insert into public.expenses (id, owner_id, group_id, payer_person_id, description, amount, split_type, category,
                                 date_millis, note, created_at, client_updated_at)
    values (r.id, auth.uid(), r.group_id, e.payer_person_id, e.description, e.amount, e.split_type, e.category,
            e.date_millis, e.note, e.created_at, greatest(nowms, e.client_updated_at + 1));
    insert into public.expense_participants (id, owner_id, expense_id, person_id, share_amount, percentage, paid_amount,
                                             split_input, created_at, client_updated_at)
    select x.id, auth.uid(), r.id, x.person_id, x.share_amount, x.percentage, coalesce(x.paid_amount, 0),
           x.split_input, nowms, greatest(nowms, x.client_updated_at + 1)
      from jsonb_populate_recordset(null::public.expense_participants, r.parts) x;
    insert into public.expense_history (id, owner_id, expense_id, person_id, action, summary, created_at, client_updated_at)
    select gen_random_uuid()::text, auth.uid(), r.id, me.id, 'accepted', 'Added by ' || p.display_name, nowms, nowms
      from public.people p, (select id from public.people where id in (select public.my_person_ids()) limit 1) me
      where p.id = r.person_id;

  elsif p_accept and r.kind = 'settlement' then
    s := jsonb_populate_record(null::public.settlements, r.entry);
    if s.amount is null or s.amount <= 0 or s.from_person_id = s.to_person_id then raise exception 'bad entry'; end if;
    insert into public.settlements (id, owner_id, group_id, from_person_id, to_person_id, amount, payment_method, note,
                                    date_millis, created_at, client_updated_at)
    values (r.id, auth.uid(), r.group_id, s.from_person_id, s.to_person_id, s.amount, s.payment_method, s.note,
            s.date_millis, s.created_at, greatest(nowms, s.client_updated_at + 1));
  end if;

  update public.group_requests set status = case when p_accept then 'added' else 'refused' end, answered_by = auth.uid()
    where id = p_id;
  return case when p_accept then 'added' else 'refused' end;
end $$;

revoke all on function public.preview_group(text), public.join_group(text, text, text),
  public.offer_entry(text, text, jsonb, jsonb), public.answer_request(text, boolean) from public, anon;
grant execute on function public.preview_group(text), public.join_group(text, text, text),
  public.offer_entry(text, text, jsonb, jsonb), public.answer_request(text, boolean) to authenticated;
