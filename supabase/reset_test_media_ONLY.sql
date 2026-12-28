-- Shlonkum Chat-IQ — reset TEST media references only
-- STATUS: REVIEW ONLY. This file was NOT applied to production by the PR.
--
-- أثير said current files are disposable because the app is unpublished and
-- still in testing. That is not, by itself, approval to run this file: the
-- exact production deletion step still needs its own explanation/approval.
--
-- IMPORTANT STORAGE LIMIT:
-- Deleting rows from storage.objects does not delete the underlying bytes
-- and can orphan them. Empty iq-images, iq-files, iq-media and iq-profiles
-- through the Supabase Storage API/dashboard first, in the approved step.
-- This SQL then refuses to run while object metadata remains, clears only
-- database references, and reports before/after counts. It does not delete
-- accounts, profiles, groups, contacts, or text messages.
--
-- Required session settings in the approved run, after recounting live data:
--   set iq.confirm_test_reset = 'DELETE_ALL_TEST_MEDIA';
--   set iq.storage_buckets_emptied = 'yes';
-- Run before media_security_phase1.sql. If phase-one triggers already exist,
-- this script stops instead of bypassing them.

begin;
set local lock_timeout = '10s';
set local statement_timeout = '120s';

do $$
declare
  v_objects bigint;
begin
  if coalesce(current_setting('iq.confirm_test_reset', true), '') <> 'DELETE_ALL_TEST_MEDIA' then
    raise exception 'reset blocked: iq.confirm_test_reset is not set to DELETE_ALL_TEST_MEDIA';
  end if;
  if coalesce(current_setting('iq.storage_buckets_emptied', true), '') <> 'yes' then
    raise exception 'reset blocked: empty storage buckets via Storage API/dashboard first';
  end if;
  if exists (
    select 1 from pg_trigger
    where tgname in (
      'iq_guard_message_destination_trg',
      'iq_guard_profile_photo_trg',
      'iq_guard_group_photo_trg'
    ) and not tgisinternal
  ) then
    raise exception 'reset blocked: phase-one triggers already exist; use a separately reviewed reset';
  end if;

  select count(*) into v_objects
  from storage.objects
  where bucket_id in ('iq-images', 'iq-files', 'iq-media', 'iq-profiles');
  if v_objects > 0 then
    raise exception 'reset blocked: % storage object rows remain; empty buckets via Storage API/dashboard, do not delete metadata directly', v_objects;
  end if;
end $$;

-- Before counts (visible in the SQL editor result).
select
  (select count(*) from public.iq_messages where image_path is not null) as media_messages_before,
  (select count(*) from public.iq_profiles where photo_name is not null and btrim(photo_name) <> '') as profile_photos_before,
  (select count(*) from public.iq_groups where photo_name is not null and btrim(photo_name) <> '') as group_photos_before,
  (select count(*) from storage.objects where bucket_id in ('iq-images','iq-files','iq-media','iq-profiles')) as storage_objects_before;

-- Exact scope:
-- 1) Delete messages that carry a test attachment reference.
-- 2) Clear profile/group photo references.
-- 3) Nothing else.
delete from public.iq_messages
where image_path is not null;

update public.iq_profiles
set photo_name = null
where photo_name is not null;

update public.iq_groups
set photo_name = null
where photo_name is not null;

-- After counts; all four must be zero before commit is accepted by operator.
select
  (select count(*) from public.iq_messages where image_path is not null) as media_messages_after,
  (select count(*) from public.iq_profiles where photo_name is not null and btrim(photo_name) <> '') as profile_photos_after,
  (select count(*) from public.iq_groups where photo_name is not null and btrim(photo_name) <> '') as group_photos_after,
  (select count(*) from storage.objects where bucket_id in ('iq-images','iq-files','iq-media','iq-profiles')) as storage_objects_after;

commit;
