-- Shlonkum Chat-IQ — Phase 1 private media + recipient isolation
-- STATUS: APPLIED to production on 2026-12-28 in four controlled
-- transactions after أثير approval, then schema-verified.
--
-- The separately approved test-media reset completed on 2026-12-28:
-- 49 iq-files and 14 iq-images objects were emptied through Storage UI;
-- 80 attachment messages were deleted and 4 profile-photo references were
-- cleared, leaving 1,135 text messages, 7 accounts, and 2 groups. The
-- first phase-one SQL attempt was then withheld before application because
-- it referenced nonexistent delete-for columns, which do not
-- exist in production. Do not rerun the reset.
--
-- Reapplying requires a separately approved production step. It intentionally
-- breaks legacy public-bucket media/profile paths: chat media must be
-- iq-media/<sender>/<random.ext> and profile photos must be
-- iq-profiles/<owner>/<random.ext>. Production has no group-photo column
-- or client feature, so none is invented here. This is access control,
-- not E2EE.
--
-- Schema correction (2026-12-28): production iq_groups uses
-- creator_number (no created_by/photo_name); iq_group_members has
-- id/group_id/member_number/created_at; iq_messages has
-- content/message_type/hidden_for_sender/image_path/is_read/edited_at/
-- client_id and no delete-for columns. At the second
-- production check iq-voice and iq-profiles buckets did not exist, while
-- iq-files/iq-images/iq-media/iq-profiles are private and empty after a
-- partial earlier attempt; iq_messages also has a destination column,
-- iq_messages_set_destination trigger and destination_nonempty constraint.
--
-- Rollback is not "make the old buckets public again" by default. Restore
-- the previous policy/function definitions from a pre-change dump and keep
-- buckets private unless أثير explicitly accepts reopening public links.

begin;
set local lock_timeout = '10s';
set local statement_timeout = '120s';

-- ---------------------------------------------------------------------------
-- Preflight: fail closed instead of silently validating bad legacy rows.
-- ---------------------------------------------------------------------------
do $$
declare
  v_count bigint;
begin
  select count(*) into v_count
  from public.iq_messages
  where (receiver_number is null) = (group_id is null);
  if v_count > 0 then
    raise exception 'phase1 preflight: % messages do not have exactly one destination', v_count;
  end if;

  select count(*) into v_count
  from public.iq_messages
  where image_path is not null
    and image_path !~ ('^iq-media/' || sender_number || '/[A-Za-z0-9_-]{22}\.[a-z0-9]{2,8}$');
  if v_count > 0 then
    raise exception 'phase1 preflight: % legacy/non-owner media paths remain; run the separately approved test reset first', v_count;
  end if;

  select count(*) into v_count
  from public.iq_profiles
  where photo_name is not null and btrim(photo_name) <> ''
    and photo_name !~ ('^iq-profiles/' || personal_number || '/[A-Za-z0-9_-]{22}\.[a-z0-9]{2,8}$');
  if v_count > 0 then
    raise exception 'phase1 preflight: % legacy/non-owner profile photo paths remain', v_count;
  end if;


  select count(*) into v_count
  from (
    select image_path
    from public.iq_messages
    where image_path is not null
    group by image_path
    having count(*) > 1
  ) d;
  if v_count > 0 then
    raise exception 'phase1 preflight: % media objects bound to multiple messages', v_count;
  end if;

  select count(*) into v_count
  from (
    select group_id, member_number
    from public.iq_group_members
    group by group_id, member_number
    having count(*) > 1
  ) d;
  if v_count > 0 then
    raise exception 'phase1 preflight: % duplicate group memberships', v_count;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Buckets: chat media and profile photos are separate and private.
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'iq-media',
  'iq-media',
  false,
  52428800,
  array[
    'image/jpeg','image/png','image/webp','image/gif',
    'audio/mpeg','audio/mp4','audio/aac','audio/wav','audio/ogg',
    'audio/opus','audio/amr',
    'video/mp4','video/quicktime','video/x-matroska','video/3gpp','video/webm',
    'application/pdf','application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.ms-powerpoint',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'text/plain','text/csv','application/zip'
  ]
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'iq-profiles',
  'iq-profiles',
  false,
  10485760,
  array['image/jpeg','image/png','image/webp']
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- Legacy buckets are closed, not deleted, by this migration. The reset
-- already emptied iq-images/iq-files. iq-voice did not exist at the second
-- production check; including it here is only a safe no-op if absent and
-- closes it if a legacy row is later found.
update storage.buckets
set public = false
where id in ('iq-images', 'iq-files', 'iq-voice');

-- ---------------------------------------------------------------------------
-- Storage identity helpers. Owner is the first folder and must be iq_me().
-- ---------------------------------------------------------------------------
create or replace function public.iq_storage_owner(p_name text)
returns text
language sql
immutable
set search_path = public, pg_temp
as $$
  select nullif(split_part(coalesce(p_name, ''), '/', 1), '')
$$;

create or replace function public.iq_is_private_object_name(p_name text)
returns boolean
language sql
immutable
set search_path = public, pg_temp
as $$
  select coalesce(p_name, '') ~ '^(0720[0-9]{8}|[0-9]{9})/[A-Za-z0-9_-]{22}\.[a-z0-9]{2,8}$'
$$;

-- A fake message alone is not enough: for chat media the path owner must
-- equal the message sender, and the reader must be sender, direct recipient,
-- or a current group member. The uploader may read their own unlinked object
-- for preview/retry. There is no admin/third-account exception here.
create or replace function public.iq_can_read_file_as(
  p_me text,
  p_bucket text,
  p_name text
)
returns boolean
language sql
stable
security definer
set search_path = public, storage, pg_temp
as $$
  select
    p_me is not null
    and btrim(p_me) <> ''
    and p_bucket in ('iq-media', 'iq-profiles')
    and public.iq_is_private_object_name(p_name)
    and exists (
      select 1
      from storage.objects o
      where o.bucket_id = p_bucket
        and o.name = p_name
    )
    and (
      -- Own freshly uploaded object, before it is linked to a row.
      public.iq_storage_owner(p_name) = p_me
      or (
        p_bucket = 'iq-media'
        and exists (
          select 1
          from public.iq_messages m
          where m.image_path = p_bucket || '/' || p_name
            and public.iq_storage_owner(p_name) = m.sender_number
            and (
              m.sender_number = p_me
              or m.receiver_number = p_me
              or (
                m.group_id is not null
                and (
                  exists (
                    select 1
                    from public.iq_group_members gm
                    where gm.group_id = m.group_id
                      and gm.member_number = p_me
                  )
                  or exists (
                    select 1
                    from public.iq_groups g
                    where g.id = m.group_id
                      and g.creator_number = p_me
                  )
                )
              )
            )
        )
      )
      or (
        p_bucket = 'iq-profiles'
        and (
          exists (
            select 1
            from public.iq_profiles pr
            where pr.photo_name = p_bucket || '/' || p_name
              and pr.personal_number = public.iq_storage_owner(p_name)
          )
        )
      )
    )
$$;

create or replace function public.iq_can_read_file(
  p_bucket text,
  p_name text
)
returns boolean
language sql
stable
security definer
set search_path = public, storage, pg_temp
as $$
  select public.iq_can_read_file_as(public.iq_me(), p_bucket, p_name)
$$;

-- Ownership is proved by the owner folder + existing object, never by a
-- message/profile row that merely references somebody else's path.
create or replace function public.iq_owns_file(
  p_bucket text,
  p_name text
)
returns boolean
language sql
stable
security definer
set search_path = public, storage, pg_temp
as $$
  select
    public.iq_me() is not null
    and p_bucket in ('iq-media', 'iq-profiles')
    and public.iq_is_private_object_name(p_name)
    and public.iq_storage_owner(p_name) = public.iq_me()
    and exists (
      select 1
      from storage.objects o
      where o.bucket_id = p_bucket
        and o.name = p_name
    )
$$;

-- Function grants: custom iq sessions arrive as anon/authenticated with
-- x-iq-token, so policy helpers need execute there. The *_as helper accepts
-- an identity parameter and must never be client-callable.
-- Pure path helpers are referenced directly by Storage RLS policies, so the
-- API roles need execute; PUBLIC does not.
revoke all on function public.iq_storage_owner(text) from public;
grant execute on function public.iq_storage_owner(text) to anon, authenticated, service_role;
revoke all on function public.iq_is_private_object_name(text) from public;
grant execute on function public.iq_is_private_object_name(text) to anon, authenticated, service_role;
revoke all on function public.iq_can_read_file_as(text, text, text) from public, anon, authenticated;
grant execute on function public.iq_can_read_file_as(text, text, text) to service_role;

revoke all on function public.iq_can_read_file(text, text) from public;
grant execute on function public.iq_can_read_file(text, text) to anon, authenticated, service_role;
revoke all on function public.iq_owns_file(text, text) from public;
grant execute on function public.iq_owns_file(text, text) to anon, authenticated, service_role;

-- Identity/membership helpers are used by RLS; keep them callable by the
-- API roles but not by PUBLIC as an extra grant path.
revoke all on function public.iq_me() from public;
grant execute on function public.iq_me() to anon, authenticated, service_role;
revoke all on function public.iq_in_group(bigint) from public;
grant execute on function public.iq_in_group(bigint) to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Storage RLS: INSERT/SELECT/DELETE only. No client UPDATE policy.
-- ---------------------------------------------------------------------------
-- Supabase owns storage.objects/storage.buckets and RLS is already enabled;
-- ALTER TABLE ... ENABLE RLS fails in SQL Editor with must-be-owner.

drop policy if exists iq_delete_own_files on storage.objects;
drop policy if exists iq_select_own_files on storage.objects;
drop policy if exists iq_upload_logged_in on storage.objects;
drop policy if exists iq_media_insert on storage.objects;
drop policy if exists iq_media_select on storage.objects;
drop policy if exists iq_media_delete on storage.objects;
drop policy if exists iq_profiles_insert on storage.objects;
drop policy if exists iq_profiles_select on storage.objects;
drop policy if exists iq_profiles_delete on storage.objects;
-- Actual legacy production policy names verified 2026-12-28. Dropping them
-- is essential: closing public=false alone would leave permissive RLS.
drop policy if exists iq_files_delete on storage.objects;
drop policy if exists iq_files_insert on storage.objects;
drop policy if exists iq_files_read on storage.objects;
drop policy if exists iq_images_delete on storage.objects;
drop policy if exists iq_images_insert on storage.objects;
drop policy if exists iq_images_read on storage.objects;
drop policy if exists iq_voice_delete on storage.objects;
drop policy if exists iq_voice_insert on storage.objects;
drop policy if exists iq_voice_read on storage.objects;
-- Defensive fallbacks for names used by earlier drafts of this PR.
drop policy if exists iq_media_update on storage.objects;
drop policy if exists iq_profiles_update on storage.objects;

create policy iq_media_insert
on storage.objects
for insert
to anon, authenticated
with check (
  bucket_id = 'iq-media'
  and public.iq_me() is not null
  and public.iq_is_private_object_name(name)
  and public.iq_storage_owner(name) = public.iq_me()
);

create policy iq_media_select
on storage.objects
for select
to anon, authenticated
using (
  bucket_id = 'iq-media'
  and public.iq_can_read_file(bucket_id, name)
);

create policy iq_media_delete
on storage.objects
for delete
to anon, authenticated
using (
  bucket_id = 'iq-media'
  and public.iq_owns_file(bucket_id, name)
);

create policy iq_profiles_insert
on storage.objects
for insert
to anon, authenticated
with check (
  bucket_id = 'iq-profiles'
  and public.iq_me() is not null
  and public.iq_is_private_object_name(name)
  and public.iq_storage_owner(name) = public.iq_me()
);

create policy iq_profiles_select
on storage.objects
for select
to anon, authenticated
using (
  bucket_id = 'iq-profiles'
  and public.iq_can_read_file(bucket_id, name)
);

create policy iq_profiles_delete
on storage.objects
for delete
to anon, authenticated
using (
  bucket_id = 'iq-profiles'
  and public.iq_owns_file(bucket_id, name)
);

revoke update, truncate, references, trigger on storage.objects from anon, authenticated;
revoke insert, update, delete, truncate, references, trigger on storage.buckets from anon, authenticated;
grant select, insert, delete on storage.objects to anon, authenticated;
grant select on storage.buckets to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Message destination + attachment binding trigger.
-- RLS also checks sender=iq_me for API inserts. The trigger additionally
-- protects service-role/trusted inserts from creating cross-recipient or
-- foreign-attachment rows, while allowing system senders with no iq session.
-- ---------------------------------------------------------------------------
create or replace function public.iq_guard_message_destination()
returns trigger
language plpgsql
security definer
set search_path = public, storage, pg_temp
as $$
declare
  v_me text := public.iq_me();
  v_changed text[];
  v_allowed text[];
begin
  if tg_op = 'INSERT' then
    if v_me is not null and new.sender_number is distinct from v_me then
      -- Official system announcements are inserted by admin/server RPCs.
      -- Direct API inserts remain blocked by iq_msg_insert RLS
      -- (sender_number = iq_me()), so this is not a client spoofing path.
      if not (
        new.sender_number = '072000000001'
        and (
          new.receiver_number = v_me
          or public.iq_is_admin()
        )
      ) then
        raise exception 'sender_mismatch' using errcode = '42501';
      end if;
    end if;

    if (new.receiver_number is null) = (new.group_id is null) then
      raise exception 'message_destination_required' using errcode = '23514';
    end if;

    if not exists (
      select 1 from public.iq_profiles p
      where p.personal_number = new.sender_number
    ) and not (
      -- The official system sender may not have a normal profile row.
      -- Direct client spoofing is still blocked by iq_msg_insert RLS and
      -- the sender-mismatch check above.
      new.sender_number = '072000000001'
      and (v_me is null or new.receiver_number = v_me or public.iq_is_admin())
    ) then
      raise exception 'sender_not_found' using errcode = '23503';
    end if;

    if new.receiver_number is not null then
      if not exists (
        select 1 from public.iq_profiles p
        where p.personal_number = new.receiver_number
      ) then
        raise exception 'recipient_not_found' using errcode = '23503';
      end if;
    else
      if not exists (
        select 1
        from public.iq_groups g
        where g.id = new.group_id
          and (
            g.creator_number = new.sender_number
            or exists (
              select 1 from public.iq_group_members gm
              where gm.group_id = g.id
                and gm.member_number = new.sender_number
            )
          )
      ) and not (
        new.sender_number = '072000000001'
        and (v_me is null or public.iq_is_admin())
      ) then
        raise exception 'sender_not_group_member' using errcode = '42501';
      end if;
    end if;

    if new.message_type in ('image', 'audio', 'video', 'file') then
      if new.image_path is null or btrim(new.image_path) = '' then
        raise exception 'media_path_required' using errcode = '23514';
      end if;
    end if;

    if new.image_path is not null and btrim(new.image_path) <> '' then
      if new.message_type not in ('image', 'audio', 'video', 'file') then
        raise exception 'media_path_type_mismatch' using errcode = '23514';
      end if;
      if new.image_path !~ ('^iq-media/' || new.sender_number || '/[A-Za-z0-9_-]{22}\.[a-z0-9]{2,8}$') then
        raise exception 'media_not_owned_by_sender' using errcode = '42501';
      end if;
      if not exists (
        select 1
        from storage.objects o
        where o.bucket_id = 'iq-media'
          and o.name = substring(new.image_path from length('iq-media/') + 1)
      ) then
        raise exception 'media_object_not_found' using errcode = '23503';
      end if;
      -- One uploaded object belongs to one message/destination. Reusing it
      -- for another recipient/group is rejected even by its owner.
      if exists (
        select 1 from public.iq_messages m
        where m.image_path = new.image_path
      ) then
        raise exception 'media_already_bound' using errcode = '23505';
      end if;
    else
      new.image_path := null;
    end if;

    return new;
  end if;

  -- UPDATE: destination and attachment are immutable for everyone.
  if new.id is distinct from old.id
     or new.client_id is distinct from old.client_id
     or new.sender_number is distinct from old.sender_number
     or new.receiver_number is distinct from old.receiver_number
     or new.group_id is distinct from old.group_id
     or new.image_path is distinct from old.image_path
     or new.message_type is distinct from old.message_type
     or new.destination is distinct from old.destination
     or new.created_at is distinct from old.created_at then
    raise exception 'message_destination_immutable' using errcode = '42501';
  end if;

  select coalesce(array_agg(key order by key), array[]::text[])
  into v_changed
  from (
    select key
    from jsonb_each(to_jsonb(new))
    where to_jsonb(new) -> key is distinct from to_jsonb(old) -> key
  ) changed;

  if v_me is null then
    -- Trusted server path: still cannot change destination/attachment above.
    return new;
  end if;

  if old.sender_number = v_me then
    v_allowed := array[
      'content','edited_at','hidden_for_sender','is_read'
    ];
  elsif old.receiver_number = v_me then
    v_allowed := array['is_read'];
  elsif old.group_id is not null and (
    exists (
      select 1 from public.iq_group_members gm
      where gm.group_id = old.group_id
        and gm.member_number = v_me
    )
    or exists (
      select 1 from public.iq_groups g
      where g.id = old.group_id
        and g.creator_number = v_me
    )
  ) then
    v_allowed := array['is_read'];
  else
    raise exception 'message_update_not_participant' using errcode = '42501';
  end if;

  if exists (
    select 1 from unnest(v_changed) as c(key)
    where not (c.key = any(v_allowed))
  ) then
    raise exception 'message_update_field_not_allowed' using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke all on function public.iq_guard_message_destination() from public, anon, authenticated;

drop trigger if exists iq_guard_message_destination_trg on public.iq_messages;
create trigger iq_guard_message_destination_trg
before insert or update on public.iq_messages
for each row execute function public.iq_guard_message_destination();

-- Profile photo references must point at the owner's private object.
-- There is deliberately no group-photo guard: production iq_groups has
-- creator_number and no photo_name column.
create or replace function public.iq_guard_profile_photo()
returns trigger
language plpgsql
security definer
set search_path = public, storage, pg_temp
as $$
begin
  if new.photo_name is null or btrim(new.photo_name) = '' then
    new.photo_name := null;
    return new;
  end if;
  if tg_op = 'UPDATE' and new.photo_name is not distinct from old.photo_name then
    return new;
  end if;
  if new.photo_name !~ ('^iq-profiles/' || new.personal_number || '/[A-Za-z0-9_-]{22}\.[a-z0-9]{2,8}$') then
    raise exception 'profile_photo_not_owned' using errcode = '42501';
  end if;
  if not exists (
    select 1 from storage.objects o
    where o.bucket_id = 'iq-profiles'
      and o.name = substring(new.photo_name from length('iq-profiles/') + 1)
  ) then
    raise exception 'profile_photo_object_not_found' using errcode = '23503';
  end if;
  return new;
end;
$$;

revoke all on function public.iq_guard_profile_photo() from public, anon, authenticated;

drop trigger if exists iq_guard_profile_photo_trg on public.iq_profiles;
create trigger iq_guard_profile_photo_trg
before insert or update of photo_name, personal_number on public.iq_profiles
for each row execute function public.iq_guard_profile_photo();


-- ---------------------------------------------------------------------------
-- Message RLS/grants. Direct PATCH is limited to the four mutable columns
-- below; iq_guard_message_destination() further limits which participant may
-- change which field and keeps sender/recipient/group/attachment immutable.
-- ---------------------------------------------------------------------------
alter table public.iq_messages enable row level security;

drop policy if exists iq_msg_insert on public.iq_messages;
drop policy if exists iq_msg_select on public.iq_messages;
drop policy if exists iq_msg_delete on public.iq_messages;
drop policy if exists iq_msg_edit on public.iq_messages;
drop policy if exists iq_msg_update on public.iq_messages;
drop policy if exists iq_msg_update_limited on public.iq_messages;

create policy iq_msg_insert
on public.iq_messages
for insert
to anon, authenticated
with check (
  sender_number = public.iq_me()
  and (
    (receiver_number is not null and group_id is null)
    or (
      receiver_number is null
      and group_id is not null
      and public.iq_in_group(group_id)
    )
  )
);

create policy iq_msg_select
on public.iq_messages
for select
to anon, authenticated
using (
  public.iq_me() is not null
  and (
    sender_number = public.iq_me()
    or receiver_number = public.iq_me()
    or (group_id is not null and public.iq_in_group(group_id))
  )
  and (
    sender_number = public.iq_me()
    or not public.iq_is_blocked(sender_number)
  )
);

create policy iq_msg_delete
on public.iq_messages
for delete
to anon, authenticated
using (sender_number = public.iq_me());

-- Mark-read/edit/hide path used by the client. Row access is participant-only;
-- column grants plus the guard trigger prevent changing destination,
-- attachment, identity, timestamps, or another participant's fields.
create policy iq_msg_update_limited
on public.iq_messages
for update
to anon, authenticated
using (
  public.iq_me() is not null
  and (
    sender_number = public.iq_me()
    or receiver_number = public.iq_me()
    or (group_id is not null and public.iq_in_group(group_id))
  )
)
with check (
  public.iq_me() is not null
  and (
    sender_number = public.iq_me()
    or receiver_number = public.iq_me()
    or (group_id is not null and public.iq_in_group(group_id))
  )
);

revoke update, truncate, references, trigger on public.iq_messages from anon, authenticated;
grant select, insert, delete on public.iq_messages to anon, authenticated;
grant update (content, edited_at, hidden_for_sender, is_read)
  on public.iq_messages to anon, authenticated;

-- Constraints/indexes after preflight. client_id already had a unique index
-- in production; this is idempotent by name and harmless if equivalent.
create unique index if not exists iq_messages_client_id_phase1_uq
  on public.iq_messages (client_id)
  where client_id is not null;
create unique index if not exists iq_messages_image_path_phase1_uq
  on public.iq_messages (image_path)
  where image_path is not null;
create index if not exists iq_messages_image_path_idx
  on public.iq_messages (image_path)
  where image_path is not null;
create unique index if not exists iq_group_members_group_person_phase1_uq
  on public.iq_group_members (group_id, member_number);

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'iq_messages_exactly_one_destination'
      and conrelid = 'public.iq_messages'::regclass
  ) then
    alter table public.iq_messages
      add constraint iq_messages_exactly_one_destination
      check ((receiver_number is null) <> (group_id is null));
  end if;
end $$;

commit;
