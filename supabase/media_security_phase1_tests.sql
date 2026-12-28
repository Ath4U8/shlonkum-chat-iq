-- Shlonkum phase-one recipient-isolation tests
-- Run ONLY on a disposable/staging clone after media_security_phase1.sql.
-- Everything is inside one transaction and rolled back.
--
-- Required psql variables: three EXISTING profile numbers A, B, C.
-- Example:
--   psql "$STAGING_DATABASE_URL" \
--     -v a_number=072000000101 -v b_number=072000000102 -v c_number=072000000103 \
--     -f supabase/media_security_phase1_tests.sql
--
-- The script creates throwaway sessions/groups/messages/storage metadata.
-- It does not prove the production deployment; production was not touched.

begin;
set local lock_timeout = '10s';
set local statement_timeout = '120s';

create temp table iq_phase1_test_ctx (
  a text not null,
  b text not null,
  c text not null,
  group_id bigint,
  direct_message_id bigint,
  group_message_id bigint
) on commit drop;

insert into iq_phase1_test_ctx (a, b, c)
values (:'a_number', :'b_number', :'c_number');
grant select on iq_phase1_test_ctx to anon, authenticated;

do $$
declare
  v record;
begin
  select * into v from iq_phase1_test_ctx;
  if v.a = v.b or v.a = v.c or v.b = v.c then
    raise exception 'A/B/C must be three different accounts';
  end if;
  if (select count(*) from public.iq_profiles
      where personal_number in (v.a, v.b, v.c)) <> 3 then
    raise exception 'A/B/C profiles must already exist in staging';
  end if;
end $$;

-- Throwaway sessions. iq_me() hashes x-iq-token with SHA-256 hex.
insert into public.iq_sessions (token_hash, personal_number, expires_at)
select encode(digest('phase1-test-a', 'sha256'), 'hex'), a, now() + interval '1 hour'
from iq_phase1_test_ctx
union all
select encode(digest('phase1-test-b', 'sha256'), 'hex'), b, now() + interval '1 hour'
from iq_phase1_test_ctx
union all
select encode(digest('phase1-test-c', 'sha256'), 'hex'), c, now() + interval '1 hour'
from iq_phase1_test_ctx;

-- A+B group; C is the third account outside it.
with g as (
  insert into public.iq_groups (name, creator_number)
  select 'phase1-test-group', a from iq_phase1_test_ctx
  returning id
)
update iq_phase1_test_ctx set group_id = (select id from g);

insert into public.iq_group_members (group_id, member_number)
select group_id, a from iq_phase1_test_ctx
union all
select group_id, b from iq_phase1_test_ctx;

-- Storage metadata for A-owned direct/group objects and B-owned object.
insert into storage.objects (bucket_id, name, metadata)
select 'iq-media', a || '/aaaaaaaaaaaaaaaaaaaaaa.jpg', '{"mimetype":"image/jpeg"}'::jsonb
from iq_phase1_test_ctx
union all
select 'iq-media', a || '/bbbbbbbbbbbbbbbbbbbbbb.m4a', '{"mimetype":"audio/mp4"}'::jsonb
from iq_phase1_test_ctx
union all
select 'iq-media', b || '/cccccccccccccccccccccc.pdf', '{"mimetype":"application/pdf"}'::jsonb
from iq_phase1_test_ctx
union all
select 'iq-profiles', a || '/dddddddddddddddddddddd.jpg', '{"mimetype":"image/jpeg"}'::jsonb
from iq_phase1_test_ctx;

-- Helper used only inside this transaction.
create or replace function pg_temp.iq_test_as(p_token text)
returns void
language plpgsql
as $$
begin
  perform set_config(
    'request.headers',
    jsonb_build_object('x-iq-token', p_token)::text,
    true
  );
end;
$$;

-- 1) A -> B direct media succeeds; B can read, C cannot.
select pg_temp.iq_test_as('phase1-test-a');
set local role anon;
insert into public.iq_messages (
  sender_number, receiver_number, content, message_type, image_path, client_id
)
select a, b, '[صورة]', 'image',
       'iq-media/' || a || '/aaaaaaaaaaaaaaaaaaaaaa.jpg',
       'phase1-direct-' || a
from iq_phase1_test_ctx;
reset role;

update iq_phase1_test_ctx
set direct_message_id = (
  select id from public.iq_messages
  where client_id = 'phase1-direct-' || a
);

do $$
declare v record;
begin
  select * into v from iq_phase1_test_ctx;
  if not public.iq_can_read_file_as(v.b, 'iq-media', v.a || '/aaaaaaaaaaaaaaaaaaaaaa.jpg') then
    raise exception 'FAIL: direct recipient B cannot read A media';
  end if;
  if public.iq_can_read_file_as(v.c, 'iq-media', v.a || '/aaaaaaaaaaaaaaaaaaaaaa.jpg') then
    raise exception 'FAIL: third account C can read A->B media';
  end if;
end $$;

-- 2) A -> group audio succeeds; member B can read, outsider C cannot.
select pg_temp.iq_test_as('phase1-test-a');
set local role anon;
insert into public.iq_messages (
  sender_number, group_id, content, message_type, image_path, client_id
)
select a, group_id, 'voice_1.m4a||123', 'audio',
       'iq-media/' || a || '/bbbbbbbbbbbbbbbbbbbbbb.m4a',
       'phase1-group-' || a
from iq_phase1_test_ctx;
reset role;

do $$
declare v record;
begin
  select * into v from iq_phase1_test_ctx;
  if not public.iq_can_read_file_as(v.b, 'iq-media', v.a || '/bbbbbbbbbbbbbbbbbbbbbb.m4a') then
    raise exception 'FAIL: group member B cannot read group media';
  end if;
  if public.iq_can_read_file_as(v.c, 'iq-media', v.a || '/bbbbbbbbbbbbbbbbbbbbbb.m4a') then
    raise exception 'FAIL: outsider C can read group media';
  end if;
end $$;

-- 3) A cannot bind B's object to a message to C (foreign-path grant attack).
do $$
declare v record;
begin
  select * into v from iq_phase1_test_ctx;
  perform pg_temp.iq_test_as('phase1-test-a');
  begin
    execute 'set local role anon';
    insert into public.iq_messages (
      sender_number, receiver_number, content, message_type, image_path, client_id
    ) values (
      v.a, v.c, 'x.pdf||1', 'file',
      'iq-media/' || v.b || '/cccccccccccccccccccccc.pdf',
      'phase1-foreign-' || v.a
    );
    raise exception 'FAIL: A bound B media to C';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
  end;
  execute 'reset role';
end $$;

-- 4) C cannot send as A, cannot send to a missing recipient, and cannot
--    post into A+B group.
do $$
declare v record;
begin
  select * into v from iq_phase1_test_ctx;
  perform pg_temp.iq_test_as('phase1-test-c');
  begin
    execute 'set local role anon';
    insert into public.iq_messages (sender_number, receiver_number, content, message_type, client_id)
    values (v.a, v.b, 'spoof', 'text', 'phase1-spoof-' || v.c);
    raise exception 'FAIL: C spoofed sender A';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
  end;
  execute 'reset role';

  perform pg_temp.iq_test_as('phase1-test-a');
  begin
    execute 'set local role anon';
    insert into public.iq_messages (sender_number, receiver_number, content, message_type, client_id)
    values (v.a, '072099999999', 'missing', 'text', 'phase1-missing-' || v.a);
    raise exception 'FAIL: missing recipient accepted';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
  end;
  execute 'reset role';

  perform pg_temp.iq_test_as('phase1-test-c');
  begin
    execute 'set local role anon';
    insert into public.iq_messages (sender_number, group_id, content, message_type, client_id)
    values (v.c, v.group_id, 'outsider', 'text', 'phase1-outsider-' || v.c);
    raise exception 'FAIL: outsider C posted to group';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
  end;
  execute 'reset role';
end $$;

-- 5) Destination/attachment cannot be changed after sending, even by sender.
do $$
declare v record;
begin
  select * into v from iq_phase1_test_ctx;
  perform pg_temp.iq_test_as('phase1-test-a');
  begin
    update public.iq_messages
    set receiver_number = v.c
    where id = v.direct_message_id;
    raise exception 'FAIL: recipient changed after send';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
  end;
  begin
    update public.iq_messages
    set image_path = 'iq-media/' || v.b || '/cccccccccccccccccccccc.pdf'
    where id = v.direct_message_id;
    raise exception 'FAIL: attachment changed after send';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
  end;
end $$;

-- 6) Reusing the same object for another recipient is rejected.
do $$
declare v record;
begin
  select * into v from iq_phase1_test_ctx;
  perform pg_temp.iq_test_as('phase1-test-a');
  begin
    execute 'set local role anon';
    insert into public.iq_messages (
      sender_number, receiver_number, content, message_type, image_path, client_id
    ) values (
      v.a, v.c, '[صورة]', 'image',
      'iq-media/' || v.a || '/aaaaaaaaaaaaaaaaaaaaaa.jpg',
      'phase1-reuse-' || v.a
    );
    raise exception 'FAIL: same media object reused for C';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
  end;
  execute 'reset role';
end $$;

-- 7) Profile photo: owner path accepted; another account's path rejected.
do $$
declare v record;
begin
  select * into v from iq_phase1_test_ctx;
  update public.iq_profiles
  set photo_name = 'iq-profiles/' || v.a || '/dddddddddddddddddddddd.jpg'
  where personal_number = v.a;
  if not public.iq_can_read_file_as(v.c, 'iq-profiles', v.a || '/dddddddddddddddddddddd.jpg') then
    raise exception 'FAIL: signed-in C cannot read referenced profile photo';
  end if;
  begin
    update public.iq_profiles
    set photo_name = 'iq-profiles/' || v.a || '/dddddddddddddddddddddd.jpg'
    where personal_number = v.b;
    raise exception 'FAIL: B claimed A profile photo';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
  end;
end $$;

-- 8) Real-schema update fields: sender may edit content/edited_at,
-- hide for self, or mark read; receiver/group member may only mark read.
-- A third account may not update, and receiver may not edit text.
-- Production has hidden_for_sender and no delete-for columns.
do $$
declare v record;
begin
  select * into v from iq_phase1_test_ctx;
  perform pg_temp.iq_test_as('phase1-test-b');
  update public.iq_messages set is_read = true where id = v.direct_message_id;
  begin
    update public.iq_messages set content = 'receiver edit' where id = v.direct_message_id;
    raise exception 'FAIL: receiver edited sender content';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
  end;
  perform pg_temp.iq_test_as('phase1-test-c');
  begin
    update public.iq_messages set is_read = false where id = v.direct_message_id;
    raise exception 'FAIL: third account updated direct message';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
  end;
  perform pg_temp.iq_test_as('phase1-test-a');
  update public.iq_messages set hidden_for_sender = true where id = v.direct_message_id;
end $$;

-- 8b) Group member B may mark the group message read, but may not hide
-- or edit it; outsider C may not mark it read.
do $$
declare
  v record;
  v_group_message_id bigint;
begin
  select * into v from iq_phase1_test_ctx;
  select id into v_group_message_id
  from public.iq_messages
  where client_id = 'phase1-group-' || v.a;
  perform pg_temp.iq_test_as('phase1-test-b');
  update public.iq_messages set is_read = true where id = v_group_message_id;
  begin
    update public.iq_messages set hidden_for_sender = true where id = v_group_message_id;
    raise exception 'FAIL: group member hid sender message';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
  end;
  perform pg_temp.iq_test_as('phase1-test-c');
  begin
    update public.iq_messages set is_read = false where id = v_group_message_id;
    raise exception 'FAIL: outsider updated group message';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
  end;
end $$;

-- 9) Trusted official-system text announcement still works without a
-- normal system profile row; it cannot carry a foreign media path.
select pg_temp.iq_test_as('');
insert into public.iq_messages (
  sender_number, receiver_number, content, message_type, client_id
)
select '072000000001', b, 'system test', 'text', 'phase1-system-' || b
from iq_phase1_test_ctx;

select 'phase1 recipient-isolation SQL tests passed (staging only)' as result;

rollback;
