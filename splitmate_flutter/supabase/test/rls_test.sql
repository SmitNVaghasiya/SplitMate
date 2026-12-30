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

\echo 'someone removed from a group finds out, and comes back only when the group says yes'
select expect('C sees her own removal', $q$select count(*) from public.group_members where group_id = 'g2' and deleted_at is not null$q$, 1);
select expect('and nobody else in the group', $q$select count(*) from public.group_members where group_id = 'g2'$q$, 1);
select denied('C puts herself back', 'group_members',
  '{"group_id":"g2","person_id":"pcc","created_at":1,"client_updated_at":999999999999999}');
select public.join_group('EEEEFFFFGGGGHHHH', 'pcc') is null as asked \gset
select public.join_group('EEEEFFFFGGGGHHHH', 'pcc') \g /dev/null
-- A second person row of the same account changes nothing.
select allowed('C makes a new person of herself', 'people',
  '{"id":"pc2","user_id":"00000000-0000-0000-0000-00000000000c","display_name":"C2","avatar_color_hex":"#10B981","created_at":1,"client_updated_at":1}');
select public.join_group('EEEEFFFFGGGGHHHH', 'pc2') \g /dev/null
select expect('the old invite only asks', $q$select count(*) from public.groups where id = 'g2'$q$, 0);
select expect('one request, however often she tries', 'select count(*) from public.group_requests', 1);
select id as req from public.group_requests \gset
do $$ begin
  perform public.answer_request((select id from public.group_requests), true);
  raise exception 'FAIL: C must not answer her own request';
exception when raise_exception then
  if sqlerrm <> 'no such request' then raise; end if;
end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select expect('B, in another group, sees no request', 'select count(*) from public.group_requests', 0);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select expect('A lets her in', format($q$select (public.answer_request(%L, true) = 'added')::int$q$, :'req'), 1);
select expect('a later no changes nothing', format($q$select (public.answer_request(%L, false) = 'added')::int$q$, :'req'), 1);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select expect('C is back in', $q$select count(*) from public.groups where id = 'g2'$q$, 1);

\echo 'entries of a removed member wait for the group'
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select allowed('A adds an expense only she is in', 'expenses', :'exp'::jsonb || '{"id":"e5","group_id":"g2","client_updated_at":1}');
select allowed('A removes Bob', 'group_members',
  '{"group_id":"g1","person_id":"pbob","created_at":1,"client_updated_at":99999999999999,"deleted_at":99999999999999}');
select allowed('A adds an expense after that', 'expenses', :'exp'::jsonb || '{"id":"e6","description":"Secret"}');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select expect('Bob does not see it', $q$select count(*) from public.expenses where id = 'e6'$q$, 0);
select denied('Bob uploads his expense', 'expenses', :'exp'::jsonb || '{"id":"b1","payer_person_id":"pbob"}');
\set offer '{"id":"b1","group_id":"g1","payer_person_id":"pbob","description":"Tea","amount":300,"split_type":"EQUAL","category":"Food","date_millis":1,"created_at":1,"client_updated_at":5}'
\set shares '[{"id":"bx1","expense_id":"e1","person_id":"pbob","share_amount":150,"paid_amount":300,"created_at":1,"client_updated_at":5},{"id":"bx2","expense_id":"b1","person_id":"pa","share_amount":150,"paid_amount":0,"created_at":1,"client_updated_at":5}]'
select expect('his phone offers it, twice', format($q$select count(*) from (values (1),(2)) v, lateral (select public.offer_entry('g1', 'expense', %L, %L)->>'status' = 'pending' as ok) o where ok$q$, :'offer', :'shares'), 2);
select expect('and one with wrong shares', format($q$select (public.offer_entry('g1', 'expense', %L, '[]')->>'status' = 'pending')::int$q$, :'offer'::jsonb || '{"id":"b2"}'), 1);
select expect('and a payment', $q$select (public.offer_entry('g1', 'settlement', '{"id":"b3","from_person_id":"pbob","to_person_id":"pa","amount":50,"payment_method":"Cash","date_millis":1,"created_at":1,"client_updated_at":5}')->>'status' = 'pending')::int$q$, 1);
select expect('a change to an old expense gives the group''s version back', format($q$select (public.offer_entry('g1', 'expense', %L)->'entry'->>'amount')::int$q$, :'exp'::jsonb || '{"amount":1,"client_updated_at":999}'), 12000);
select expect('but not of one he may not know', format($q$select (public.offer_entry('g1', 'expense', %L)->'entry' is null)::int$q$, :'exp'::jsonb || '{"id":"e6","client_updated_at":999}'), 1);
select expect('an old copy he sends again is no change', format($q$select (public.offer_entry('g1', 'expense', %L)->>'status' = 'same')::int$q$, :'exp'), 1);
select expect('one he made and deleted himself is dropped', $q$select (public.offer_entry('g1', 'expense', '{"id":"b9","deleted_at":5}')->>'status' = 'gone')::int$q$, 1);
select expect('an entry of another group is not shown to him', $q$select (public.offer_entry('g1', 'expense', '{"id":"e5"}') = '{"status":"exists"}')::int$q$, 1);
do $$ begin
  insert into public.group_requests (id, group_id, owner_id, person_id, kind)
    values ('z', 'g1', '00000000-0000-0000-0000-00000000000b', 'pbob', 'join');
  raise exception 'FAIL: requests are written by the functions only';
exception when insufficient_privilege then null;
end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
do $$ begin
  perform public.offer_entry('g1', 'expense', '{"id":"c1"}');
  raise exception 'FAIL: a stranger must not offer anything';
exception when raise_exception then
  if sqlerrm <> 'not a removed member' then raise; end if;
end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
\echo 'someone removed cannot change what the group has'
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select expect('Bob is in the dinner', $q$select count(*) from public.expense_participants where expense_id = 'e1' and person_id = 'pbob'$q$, 1);
select denied('Bob deletes his share of it', 'expense_participants', (select to_jsonb(ep) - 'owner_id' - 'updated_at' || '{"client_updated_at":999999999999999,"deleted_at":5}' from public.expense_participants ep where expense_id = 'e1' and person_id = 'pbob'));
select denied('Bob comments on it', 'expense_comments', '{"id":"bc","expense_id":"e1","person_id":"pa","body":"x","created_at":1,"client_updated_at":1}');
select denied('Bob takes it out of the group', 'expenses', :'exp'::jsonb || '{"group_id":null,"client_updated_at":999999999999999}');
select expect('his phone gets the group''s version back', format($q$select (public.offer_entry('', 'expense', %L)->'entry'->>'group_id' = 'g1')::int$q$, :'exp'::jsonb || '{"group_id":null,"client_updated_at":998}'), 1);
select expect('he offers a payment by a stranger', $q$select (public.offer_entry('g1', 'settlement', '{"id":"b4","from_person_id":"pcc","to_person_id":"pbob","amount":777,"payment_method":"Cash","date_millis":1,"created_at":1,"client_updated_at":5}')->>'status' = 'pending')::int$q$, 1);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
do $$ begin
  perform public.answer_request('b4', true);
  raise exception 'FAIL: a debt for someone the group does not know';
exception when raise_exception then
  if sqlerrm <> 'bad entry' then raise; end if;
end $$;
select public.answer_request('b4', false) \g /dev/null
select expect('A sees three entries to decide', $q$select count(*) from public.group_requests where group_id = 'g1' and status = 'pending'$q$, 3);
select expect('A accepts the tea', $q$select (public.answer_request('b1', true) = 'added')::int$q$, 1);
select expect('and the payment', $q$select (public.answer_request('b3', true) = 'added')::int$q$, 1);
do $$ begin
  perform public.answer_request('b2', true);
  raise exception 'FAIL: shares that do not add up must be refused';
exception when raise_exception then
  if sqlerrm <> 'bad entry' then raise; end if;
end $$;
select expect('and says no to the broken one', $q$select (public.answer_request('b2', false) = 'refused')::int$q$, 1);
select expect('accepting twice adds it once', $q$select (public.answer_request('b1', true) = 'added')::int + (select count(*) from public.expenses where id = 'b1')::int$q$, 2);
select expect('with its shares, tied to this expense only', $q$select sum(share_amount) from public.expense_participants where expense_id = 'b1'$q$, 300);
select expect('the payment is there', $q$select amount from public.settlements where id = 'b3'$q$, 50);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select expect('Bob sees the accepted expense he is in', $q$select count(*) from public.expenses where id = 'b1'$q$, 1);
select expect('Bob sees what became of all seven', 'select count(*) from public.group_requests', 7);

\echo 'deleting a group reaches the members, not someone removed before'
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select allowed('A deletes the second group', 'groups', :'grp'::jsonb || '{"id":"g2","invite_code":"EEEEFFFFGGGGHHHH","client_updated_at":999999999999999,"deleted_at":999999999999999}');
select allowed('and its members', 'group_members',
  '{"group_id":"g2","person_id":"pcc","created_at":1,"client_updated_at":999999999999999,"deleted_at":999999999999999}');
select allowed('and its expense', 'expenses', :'exp'::jsonb || '{"id":"e5","group_id":"g2","client_updated_at":999999999999999,"deleted_at":999999999999999}');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select expect('C hears about the group', $q$select count(*) from public.groups where id = 'g2' and deleted_at is not null$q$, 1);
select expect('and about the expense', $q$select count(*) from public.expenses where id = 'e5' and deleted_at is not null$q$, 1);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select allowed('A deletes the first group', 'groups', :'grp'::jsonb || '{"client_updated_at":999999999999999,"deleted_at":999999999999999}');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select public.offer_entry('g1', 'expense', :'offer'::jsonb || '{"id":"b7"}', :'shares') \g /dev/null
select expect('nobody is left to answer: a no', $q$select count(*) from public.group_requests where id = 'b7' and status = 'refused'$q$, 1);

\echo 'a creator who was removed is out too'
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select allowed('B makes a group', 'groups', :'grp'::jsonb || '{"id":"g3","invite_code":"JJJJKKKKLLLLMMMM"}');
select allowed('B adds himself', 'group_members', '{"group_id":"g3","person_id":"pbob","created_at":1,"client_updated_at":1}');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select public.join_group('JJJJKKKKLLLLMMMM', 'pa') \g /dev/null
select allowed('A removes B', 'group_members', '{"group_id":"g3","person_id":"pbob","created_at":1,"client_updated_at":9,"deleted_at":9}');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select denied('B adds an expense to it', 'expenses', :'exp'::jsonb || '{"id":"e7","group_id":"g3"}');

\echo 'leaving by myself'
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select allowed('A leaves', 'group_members', '{"group_id":"g3","person_id":"pa","created_at":1,"client_updated_at":999999999999999,"deleted_at":999999999999999}');
select expect('and still sees that he did', $q$select count(*) from public.group_members where group_id = 'g3' and person_id = 'pa' and deleted_at is not null$q$, 1);
select denied('A adds an expense afterwards', 'expenses', :'exp'::jsonb || '{"id":"e8","group_id":"g3"}');
select public.join_group('JJJJKKKKLLLLMMMM', 'pa') is null as asked \gset
select expect('A has to ask to come back', format('select (%L)::boolean::int', :'asked'), 1);
\echo 'all database rule checks passed'
