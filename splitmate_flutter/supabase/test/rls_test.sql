-- Who can read and change what, run against schema.sql. Any failed check stops the run.
-- A = group creator, B = friend who joins later, C = a stranger. All data invented.
\set ON_ERROR_STOP on
\set QUIET on

-- The statement PostgREST builds for supabase-flutter's upsert(rows, onConflict: key).
create function public.push(tbl text, r jsonb) returns void language plpgsql as $$
declare
  keys text := case tbl when 'group_members' then 'group_id,person_id' else 'id' end;
  cols text; sets text;
begin
  select string_agg(quote_ident(k), ','), string_agg(format('%I = excluded.%I', k, k), ',')
    into cols, sets from jsonb_object_keys(r) k;
  execute format('insert into public.%I (%s) select %s from jsonb_populate_record(null::public.%I, $1)
                  on conflict (%s) do update set %s', tbl, cols, cols, tbl, keys, sets) using r;
end $$;

create function public.allowed(what text, tbl text, r jsonb) returns void language plpgsql as $$
begin
  perform public.push(tbl, r);
exception when others then raise exception 'FAIL: % should be allowed (%)', what, sqlerrm;
end $$;

create function public.denied(what text, tbl text, r jsonb) returns void language plpgsql as $$
declare ok boolean := false;
begin
  begin
    perform public.push(tbl, r);
  exception when insufficient_privilege or raise_exception then ok := true;
  end;
  if not ok then raise exception 'FAIL: % should be refused', what; end if;
end $$;

create function public.expect(what text, q text, want bigint) returns void language plpgsql as $$
declare got bigint;
begin
  execute q into got;
  if got is distinct from want then raise exception 'FAIL: %: got %, want %', what, got, want; end if;
end $$;

insert into auth.users values
  ('00000000-0000-0000-0000-00000000000a', 'a@example.test'),
  ('00000000-0000-0000-0000-00000000000b', 'b@example.test'),
  ('00000000-0000-0000-0000-00000000000c', 'c@example.test');
set role authenticated;

\echo 'first sync of a new account'
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
\set me  '{"id":"pa","user_id":"00000000-0000-0000-0000-00000000000a","display_name":"Asha","avatar_color_hex":"#10B981","created_at":1,"client_updated_at":1}'
\set bob '{"id":"pbob","display_name":"Bob","avatar_color_hex":"#10B981","created_at":1,"client_updated_at":1}'
\set grp '{"id":"g1","name":"Goa","type":"Trip","icon_name":"beach","invite_code":"AAAABBBBCCCCDDDD","simplify_debts":false,"created_at":1,"client_updated_at":1}'
\set exp '{"id":"e1","group_id":"g1","payer_person_id":"pa","description":"Lunch","amount":10000,"split_type":"EQUAL","category":"Food","date_millis":1,"created_at":1,"client_updated_at":1}'
\set solo '{"id":"e2","payer_person_id":"pa","description":"Cab","amount":500,"split_type":"EQUAL","category":"Food","date_millis":1,"created_at":1,"client_updated_at":1}'
\set part '{"id":"x1","expense_id":"e1","person_id":"pbob","share_amount":5000,"paid_amount":0,"created_at":1,"client_updated_at":1}'
\set stl '{"id":"s1","group_id":"g1","from_person_id":"pbob","to_person_id":"pa","amount":100,"payment_method":"Cash","date_millis":1,"created_at":1,"client_updated_at":1}'
\set cmt '{"id":"c1","expense_id":"e1","person_id":"pa","body":"hi","created_at":1,"client_updated_at":1}'
\set hist '{"id":"h1","expense_id":"e1","person_id":"pa","action":"created","summary":"added","created_at":1,"client_updated_at":1}'
select allowed('A pushes herself', 'people', :'me');
select allowed('A pushes a contact', 'people', :'bob');
select allowed('A pushes a new group', 'groups', :'grp');
select allowed('A adds herself to it', 'group_members', '{"group_id":"g1","person_id":"pa","created_at":1,"client_updated_at":1}');
select allowed('A adds the contact', 'group_members', '{"group_id":"g1","person_id":"pbob","created_at":1,"client_updated_at":1}');
select allowed('A pushes a group expense', 'expenses', :'exp');
select allowed('A pushes a non-group expense', 'expenses', :'solo');
select allowed('A pushes a share', 'expense_participants', :'part');
select allowed('A pushes a payment', 'settlements', :'stl');
select allowed('A pushes a comment', 'expense_comments', :'cmt');
select allowed('A pushes history', 'expense_history', :'hist');

\echo 'a stranger sees and changes nothing'
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select expect('stranger reads ' || t, format('select count(*) from public.%I', t), 0)
  from unnest(array['people','groups','group_members','expenses','expense_participants',
                    'settlements','expense_comments','expense_history']) t;
select denied('C overwrites the group', 'groups', :'grp'::jsonb || '{"name":"Mine","client_updated_at":9}');
select denied('C overwrites the expense', 'expenses', :'exp'::jsonb || '{"amount":1,"client_updated_at":9}');
select denied('C overwrites a share', 'expense_participants', :'part'::jsonb || '{"share_amount":1,"client_updated_at":9}');
select denied('C overwrites a payment', 'settlements', :'stl'::jsonb || '{"amount":1,"client_updated_at":9}');
select denied('C renames a person', 'people', :'bob'::jsonb || '{"display_name":"X","client_updated_at":9}');
select denied('C joins the group by writing a row', 'group_members', '{"group_id":"g1","person_id":"pc","created_at":1,"client_updated_at":1}');
select denied('C adds an expense to the group', 'expenses', :'exp'::jsonb || '{"id":"e9"}');
select denied('C adds a share to the expense', 'expense_participants', :'part'::jsonb || '{"id":"x9"}');
select denied('C links herself as A', 'people', :'me'::jsonb || '{"id":"pfake"}');
do $$ begin
  perform public.preview_group('0000000000000000');
  raise exception 'FAIL: a wrong invite code should be refused';
exception when raise_exception then
  if sqlerrm <> 'invalid invite code' then raise; end if;
end $$;

\echo 'a friend joins with the code and syncs'
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select public.join_group('AAAABBBBCCCCDDDD', 'pbob') \g /dev/null
select expect('B reads the group', 'select count(*) from public.groups', 1);
select expect('B reads only the group expense', 'select count(*) from public.expenses', 1);
-- The app pushes rows it pulled back to the server; that must not be refused.
select allowed('B echoes the group', 'groups', :'grp');
select allowed('B echoes A''s person', 'people', :'me'::jsonb - 'user_id');
select allowed('B echoes the expense', 'expenses', :'exp');
select allowed('B echoes the share', 'expense_participants', :'part');
select allowed('B echoes the payment', 'settlements', :'stl');
select allowed('B edits with a newer time', 'expenses', :'exp'::jsonb || '{"amount":12000,"client_updated_at":5}');
select allowed('an older edit is accepted and ignored', 'expenses', :'exp'::jsonb || '{"amount":1,"client_updated_at":3}');
select expect('newest edit wins', $q$select amount from public.expenses where id = 'e1'$q$, 12000);

\echo 'nobody can delete another account''s own person, or hard-delete anything'
select allowed('B deletes "friend" Asha', 'people', :'me'::jsonb - 'user_id' || '{"deleted_at":7,"client_updated_at":7}');
select expect('Asha is still there', $q$select count(*) from public.people where id = 'pa' and deleted_at is null$q$, 1);
delete from public.expenses;
delete from public.groups;
select expect('no hard delete', 'select count(*) from public.expenses', 1);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select expect('A still reads her group', 'select count(*) from public.groups', 1);
select allowed('A deletes her own unclaimed contact', 'people',
  '{"id":"pz","display_name":"Zed","avatar_color_hex":"#10B981","created_at":1,"client_updated_at":1}');
select allowed('A tombstones it', 'people',
  '{"id":"pz","display_name":"Zed","avatar_color_hex":"#10B981","created_at":1,"client_updated_at":2,"deleted_at":2}');
select expect('contact is deleted', $q$select count(*) from public.people where id = 'pz' and deleted_at = 2$q$, 1);
\echo 'joining works when the creator''s phone clock runs fast'
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select allowed('A pushes a second group', 'groups', :'grp'::jsonb || '{"id":"g2","invite_code":"EEEEFFFFGGGGHHHH"}');
select allowed('A adds a contact stamped in the future', 'people',
  '{"id":"pcc","display_name":"Chitra","avatar_color_hex":"#10B981","created_at":1,"client_updated_at":9999999999999}');
select allowed('A puts her in the group', 'group_members',
  '{"group_id":"g2","person_id":"pcc","created_at":1,"client_updated_at":9999999999999}');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select public.join_group('EEEEFFFFGGGGHHHH', 'pcc') \g /dev/null
select expect('C reads the group she joined', $q$select count(*) from public.groups where id = 'g2'$q$, 1);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select allowed('A removes C', 'group_members',
  '{"group_id":"g2","person_id":"pcc","created_at":1,"client_updated_at":99999999999999,"deleted_at":99999999999999}');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select expect('C no longer reads the group', $q$select count(*) from public.groups where id = 'g2'$q$, 0);
select public.join_group('EEEEFFFFGGGGHHHH', 'pcc') \g /dev/null
select expect('C is back in after joining again', $q$select count(*) from public.groups where id = 'g2'$q$, 1);
\echo 'all database rule checks passed'
