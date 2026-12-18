-- =====================================================================
-- نسخة احتياطية كاملة لدوال خادم الإنتاج (Supabase Frankfurt)
-- المستخرجة بتاريخ 2026-12-18 من pg_get_functiondef — 59 دالة iq_*
-- التركيب عند الكوارث:
--   1) شغّل games_security.sql أولاً (الجداول + دوال الألعاب + المنح)
--   2) ثم شغّل هذا الملف (CREATE OR REPLACE لكل الدوال)
--   3) ثم أعِد الزناد والسياسات وفق PRODUCTION_NOTES.md
-- ملاحظة: زناد الرسائل iq_messages_guard غير مشمول بهذا الاستخراج —
--         تعريفه موثق في PRODUCTION_NOTES.md (القسم 2-ب)
-- =====================================================================

-- =============================================================
-- الدالة: iq_add_friend
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_add_friend(p_friend text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me text := iq_me();
begin
  if me is null then raise exception 'not_logged_in'; end if;
  if p_friend = me or not exists (select 1 from iq_profiles where personal_number = p_friend) then
    raise exception 'bad_friend';
  end if;
  if exists (select 1 from iq_blocks
             where (blocker = me and blocked = p_friend)
                or (blocker = p_friend and blocked = me)) then
    raise exception 'bad_friend';
  end if;
  insert into iq_contacts (owner_number, friend_number)
  select me, p_friend
  where not exists (select 1 from iq_contacts where owner_number = me and friend_number = p_friend);
  insert into iq_contacts (owner_number, friend_number)
  select p_friend, me
  where not exists (select 1 from iq_contacts where owner_number = p_friend and friend_number = me);
end $function$;

-- =============================================================
-- الدالة: iq_admin_broadcast
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_admin_broadcast(p_text text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare n integer;
begin
  if not iq_is_admin() then raise exception 'not_admin'; end if;
  if coalesce(trim(p_text), '') = '' then raise exception 'empty_text'; end if;
  insert into iq_contacts (owner_number, friend_number)
  select personal_number, '000000001' from iq_profiles where personal_number <> '000000001'
  on conflict do nothing;
  insert into iq_messages (sender_number, receiver_number, content, message_type, is_read)
  select '000000001', personal_number, trim(p_text), 'text', false
  from iq_profiles where personal_number <> '000000001';
  get diagnostics n = row_count;
  return n;
end $function$;

-- =============================================================
-- الدالة: iq_admin_list_groups
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_admin_list_groups()
 RETURNS TABLE(id bigint, name text, members bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not iq_is_admin() then raise exception 'not_admin'; end if;
  return query
    select g.id, g.name, (select count(*) from iq_group_members m where m.group_id = g.id)
    from iq_groups g order by g.id;
end $function$;

-- =============================================================
-- الدالة: iq_admin_list_signups
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_admin_list_signups(p_limit integer DEFAULT 100)
 RETURNS TABLE(name text, personal_number text, created_at timestamp with time zone, is_banned boolean, online boolean, last_seen timestamp with time zone, device_accounts integer, total_users bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not iq_is_admin() then
    raise exception 'not_admin';
  end if;
  return query
    select p.name, p.personal_number, p.created_at, coalesce(p.is_banned, false),
           (coalesce(p.is_online, false) and p.last_seen > now() - interval '10 seconds'),
           p.last_seen,
           coalesce((
             select count(*)::int
             from iq_device_accounts d
             join iq_profiles p2 on p2.personal_number = d.personal_number
             where d.device_hash = (select d0.device_hash from iq_device_accounts d0
                                    where d0.personal_number = p.personal_number)
           ), 0),
           (select count(*) from iq_profiles x
             where not coalesce(x.is_admin, false) and x.personal_number <> '000000001')
    from iq_profiles p
    where not coalesce(p.is_admin, false) and p.personal_number <> '000000001'
    order by p.created_at desc nulls last
    limit least(greatest(coalesce(p_limit, 100), 1), 500);
end $function$;

-- =============================================================
-- الدالة: iq_admin_send
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_admin_send(p_text text, p_number text DEFAULT NULL::text, p_group bigint DEFAULT NULL::bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not iq_is_admin() then raise exception 'not_admin'; end if;
  if coalesce(trim(p_text), '') = '' then raise exception 'empty_text'; end if;
  if (p_number is null) = (p_group is null) then raise exception 'bad_target'; end if;
  if p_number is not null then
    if p_number = '000000001' or not exists (select 1 from iq_profiles where personal_number = p_number) then
      raise exception 'user_not_found';
    end if;
    insert into iq_contacts (owner_number, friend_number) values (p_number, '000000001')
    on conflict do nothing;
    insert into iq_messages (sender_number, receiver_number, content, message_type, is_read)
    values ('000000001', p_number, trim(p_text), 'text', false);
  else
    if not exists (select 1 from iq_groups where id = p_group) then raise exception 'group_not_found'; end if;
    insert into iq_messages (sender_number, group_id, content, message_type, is_read)
    values ('000000001', p_group, trim(p_text), 'text', false);
  end if;
end $function$;

-- =============================================================
-- الدالة: iq_block
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_block(p_user text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me text := iq_me();
begin
  if me is null then raise exception 'not_logged_in'; end if;
  if p_user = me or not exists (select 1 from iq_profiles where personal_number = p_user) then
    raise exception 'bad_user';
  end if;
  insert into iq_blocks (blocker, blocked) values (me, p_user) on conflict do nothing;
  delete from iq_contacts
   where (owner_number = me and friend_number = p_user)
      or (owner_number = p_user and friend_number = me);
end $function$;

-- =============================================================
-- الدالة: iq_blocked_by
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_blocked_by(p_user text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select exists (select 1 from iq_blocks where blocker = p_user and blocked = iq_me())
$function$;

-- =============================================================
-- الدالة: iq_can_read_file
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_can_read_file(p_bucket text, p_name text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$ select iq_can_read_file_as(iq_me(), p_bucket, p_name) $function$;

-- =============================================================
-- الدالة: iq_can_read_file_as
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_can_read_file_as(p_me text, p_bucket text, p_name text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if p_me is null then return false; end if;

  -- المدير
  if exists (select 1 from iq_profiles where personal_number = p_me and is_admin) then
    return true;
  end if;

  -- صور الملفات الشخصية: لأي مستخدم مسجّل (لا تُعدّ محتوى محادثة)
  if exists (select 1 from iq_profiles where photo_name = p_name) then
    return true;
  end if;

  -- صور وفيديو المحادثات: المرسل أو المستلم أو عضو المجموعة
  return exists (
    select 1 from iq_messages m
    where m.image_path in (p_name, p_bucket || '/' || p_name)
      and (
        m.sender_number = p_me
        or m.receiver_number = p_me
        or (m.group_id is not null and (
              exists (select 1 from iq_group_members gm
                      where gm.group_id = m.group_id and gm.member_number = p_me)
              or exists (select 1 from iq_groups g
                         where g.id = m.group_id and g.creator_number = p_me)))
      )
  );
end $function$;

-- =============================================================
-- الدالة: iq_can_see
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_can_see(p_pn text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select p_pn is not null and public.iq_me() is not null and (
    p_pn = public.iq_me()
    or exists (select 1 from iq_contacts
               where (owner_number = public.iq_me() and friend_number = p_pn)
                  or (owner_number = p_pn and friend_number = public.iq_me()))
    or exists (select 1 from iq_group_members a join iq_group_members b on a.group_id = b.group_id
               where a.member_number = public.iq_me() and b.member_number = p_pn)
    or exists (select 1 from iq_groups g
               where (g.creator_number = public.iq_me() and exists
                        (select 1 from iq_group_members m where m.group_id = g.id and m.member_number = p_pn))
                  or (g.creator_number = p_pn and exists
                        (select 1 from iq_group_members m where m.group_id = g.id and m.member_number = public.iq_me())))
    or exists (select 1 from iq_game_challenges c
               where (c.challenger_number = public.iq_me() and c.challenged_number = p_pn)
                  or (c.challenged_number = public.iq_me() and c.challenger_number = p_pn))
    or exists (select 1 from iq_messages m
               where (m.sender_number = public.iq_me() and m.receiver_number = p_pn)
                  or (m.sender_number = p_pn and m.receiver_number = public.iq_me()))
  )
$function$;

-- =============================================================
-- الدالة: iq_challenge_cancel
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_challenge_cancel(p_token text DEFAULT ''::text, p_challenge bigint DEFAULT NULL::bigint, p_action text DEFAULT 'cancel'::text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
begin
  v_me := public.iq_me();
  if v_me is null then
    return json_build_object('ok', false, 'error', 'unauthorized');
  end if;
  if p_challenge is null or p_action is null
     or p_action not in ('cancel', 'expire') then
    return json_build_object('ok', false, 'error', 'bad_request');
  end if;

  select * into v_ch from public.iq_game_challenges
  where id = p_challenge for update;
  if not found then
    return json_build_object('ok', false, 'error', 'not_found');
  end if;

  if p_action = 'cancel' then
    -- الإلغاء من المتحدي فقط، وإعادته بعد نجاحه آمنة
    if v_ch.challenger_number <> v_me then
      return json_build_object('ok', false, 'error', 'forbidden');
    end if;
    if v_ch.status = 'cancelled' then
      return json_build_object('ok', true, 'status', 'cancelled',
                               'duplicate', true);
    end if;
    if v_ch.status <> 'pending' then
      return json_build_object('ok', false, 'error', 'not_pending',
                               'status', v_ch.status);
    end if;
    update public.iq_game_challenges set status = 'cancelled'
    where id = p_challenge;
    return json_build_object('ok', true, 'status', 'cancelled');
  else
    -- الانتهاء: أحد الطرفين، وبعد مهلة الدعوة بهامش بسيط حتى
    -- لا يُنهى تحدٍّ ما زال حيًا. إعادة الطلب بعد نجاحه آمنة.
    if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
      return json_build_object('ok', false, 'error', 'forbidden');
    end if;
    if v_ch.status = 'expired' then
      return json_build_object('ok', true, 'status', 'expired',
                               'duplicate', true);
    end if;
    if v_ch.status <> 'pending' then
      return json_build_object('ok', false, 'error', 'not_pending',
                               'status', v_ch.status);
    end if;
    if v_ch.created_at is not null
       and v_ch.created_at > now() - interval '110 seconds' then
      return json_build_object('ok', false, 'error', 'not_expired');
    end if;
    update public.iq_game_challenges set status = 'expired'
    where id = p_challenge;
    return json_build_object('ok', true, 'status', 'expired');
  end if;
end;
$function$;

-- =============================================================
-- الدالة: iq_challenge_create
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_challenge_create(p_token text DEFAULT ''::text, p_to text DEFAULT NULL::text, p_type text DEFAULT NULL::text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
  v_type text;
  v_data jsonb;
  v_item jsonb;
  v_wrong jsonb;
  v_questions jsonb;
  v_seen_questions text[];
  v_wrongs text[];
  v_q text;
  v_c text;
  v_w text;
  v_cat text;
  v_tile jsonb;
  v_keys text[];
  v_key text;
begin
  v_me := public.iq_me();
  if v_me is null then
    return json_build_object('ok', false, 'error', 'unauthorized');
  end if;
  if p_to is null or p_to = '' or p_to = v_me or length(p_to) > 32
     or p_type is null
     or p_type not in ('tictactoe', 'xo', 'trivia', 'domino', 'mehibes', 'snakes')
     or (p_data is not null and jsonb_typeof(p_data) <> 'object')
     or pg_column_size(coalesce(p_data, '{}'::jsonb)) > 262144 then
    return json_build_object('ok', false, 'error', 'bad_request');
  end if;

  v_type := case when p_type = 'xo' then 'tictactoe' else p_type end;

  if v_type = 'snakes' then
    -- لا نثق بأي مواضع/تسلسل يرسله العميل عند الإنشاء
    v_data := jsonb_build_object(
      'a', 1,
      'b', 1,
      'seq', 0,
      'last', null
    );
  elsif v_type = 'tictactoe' then
    v_data := jsonb_build_object(
      'board', '["","","","","","","","",""]'::jsonb,
      'line', '[]'::jsonb
    );
  elsif v_type = 'mehibes' then
    v_data := jsonb_build_object(
      'round', 1,
      'phase', 'hide',
      'out', '[false,false,false,false,false,false]'::jsonb,
      'scores', jsonb_build_object(v_me, 0, p_to, 0)
    );
  elsif v_type = 'domino' then
    -- التوزيع ما زال يأتي من العميل، لكن يجب أن يكون توزيعًا
    -- ابتدائيًا كاملًا: 7 + 7 في اليدين و14 في الساحة و28 قطعة
    -- فريدة، بلا سلسلة أو تمريرات أو مفاتيح إضافية مؤثرة.
    if p_data is null
       or jsonb_typeof(p_data -> 'chain') <> 'array'
       or jsonb_array_length(p_data -> 'chain') <> 0
       or jsonb_typeof(p_data -> 'hands') <> 'object'
       or (select count(*) from jsonb_object_keys(p_data -> 'hands')) <> 2
       or jsonb_typeof(p_data -> 'hands' -> v_me) <> 'array'
       or jsonb_array_length(p_data -> 'hands' -> v_me) <> 7
       or jsonb_typeof(p_data -> 'hands' -> p_to) <> 'array'
       or jsonb_array_length(p_data -> 'hands' -> p_to) <> 7
       or jsonb_typeof(p_data -> 'yard') <> 'array'
       or jsonb_array_length(p_data -> 'yard') <> 14
       or coalesce(p_data ->> 'passes', '') <> '0'
       or exists (select 1 from jsonb_object_keys(p_data -> 'hands') as k
                  where k not in (v_me, p_to)) then
      return json_build_object('ok', false, 'error', 'bad_initial_state');
    end if;

    v_keys := array[]::text[];
    for v_tile in
      select t from jsonb_array_elements(p_data -> 'hands' -> v_me) as t
      union all select t from jsonb_array_elements(p_data -> 'hands' -> p_to) as t
      union all select t from jsonb_array_elements(p_data -> 'yard') as t
    loop
      if jsonb_typeof(v_tile) <> 'array' or jsonb_array_length(v_tile) <> 2
         or (v_tile ->> 0) !~ '^[0-6]$' or (v_tile ->> 1) !~ '^[0-6]$' then
        return json_build_object('ok', false, 'error', 'bad_initial_state');
      end if;
      v_key := least((v_tile ->> 0)::int, (v_tile ->> 1)::int)::text
               || '-' ||
               greatest((v_tile ->> 0)::int, (v_tile ->> 1)::int)::text;
      if v_key = any (v_keys) then
        return json_build_object('ok', false, 'error', 'bad_initial_state');
      end if;
      v_keys := v_keys || v_key;
    end loop;

    v_data := jsonb_build_object(
      'chain', '[]'::jsonb,
      'hands', jsonb_build_object(
        v_me, p_data -> 'hands' -> v_me,
        p_to, p_data -> 'hands' -> p_to
      ),
      'yard', p_data -> 'yard',
      'passes', 0
    );
  elsif v_type = 'trivia' then
    -- بنية الأسئلة كما يستعملها التطبيق الحالي: 5 إلى 10 أسئلة،
    -- لكل سؤال إجابة صحيحة وثلاث إجابات خاطئة مختلفة. تُحذف أي
    -- مفاتيح إضافية وتُقصّ النصوص. (بقاء الإجابة الصحيحة داخل
    -- game_data قيد معروف حتى ينتقل جلب الأسئلة للخادم.)
    if p_data is null
       or jsonb_typeof(p_data -> 'questions') <> 'array'
       or jsonb_array_length(p_data -> 'questions') < 5
       or jsonb_array_length(p_data -> 'questions') > 10 then
      return json_build_object('ok', false, 'error', 'bad_initial_state');
    end if;

    v_questions := '[]'::jsonb;
    v_seen_questions := array[]::text[];
    for v_item in
      select value from jsonb_array_elements(p_data -> 'questions')
    loop
      if jsonb_typeof(v_item) <> 'object'
         or jsonb_typeof(v_item -> 'q') <> 'string'
         or jsonb_typeof(v_item -> 'c') <> 'string'
         or jsonb_typeof(v_item -> 'w') <> 'array'
         or jsonb_array_length(v_item -> 'w') <> 3
         or ((v_item ? 'cat') and jsonb_typeof(v_item -> 'cat') <> 'string') then
        return json_build_object('ok', false, 'error', 'bad_initial_state');
      end if;

      v_q := btrim(v_item ->> 'q');
      v_c := btrim(v_item ->> 'c');
      v_cat := btrim(coalesce(v_item ->> 'cat', ''));
      if v_q = '' or length(v_q) > 2000
         or v_c = '' or length(v_c) > 2000
         or length(v_cat) > 200
         or v_q = any (v_seen_questions) then
        return json_build_object('ok', false, 'error', 'bad_initial_state');
      end if;
      v_seen_questions := v_seen_questions || v_q;

      v_wrongs := array[]::text[];
      for v_wrong in
        select value from jsonb_array_elements(v_item -> 'w')
      loop
        if jsonb_typeof(v_wrong) <> 'string' then
          return json_build_object('ok', false, 'error', 'bad_initial_state');
        end if;
        v_w := btrim(v_wrong #>> '{}');
        if v_w = '' or length(v_w) > 2000 or v_w = v_c
           or v_w = any (v_wrongs) then
          return json_build_object('ok', false, 'error', 'bad_initial_state');
        end if;
        v_wrongs := v_wrongs || v_w;
      end loop;

      v_questions := v_questions || jsonb_build_array(jsonb_build_object(
        'q', v_q,
        'c', v_c,
        'w', to_jsonb(v_wrongs),
        'cat', v_cat
      ));
    end loop;

    v_data := jsonb_build_object('questions', v_questions);
  end if;

  insert into public.iq_game_challenges
    (challenger_number, challenged_number, game_type, status, game_data, current_turn)
  values
    (v_me, p_to, v_type, 'pending', v_data, v_me)
  returning * into v_ch;

  return json_build_object('ok', true, 'challenge', to_jsonb(v_ch));
end;
$function$;

-- =============================================================
-- الدالة: iq_challenge_respond
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_challenge_respond(p_token text DEFAULT ''::text, p_challenge bigint DEFAULT NULL::bigint, p_accept boolean DEFAULT NULL::boolean)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
  v_target text;
begin
  v_me := public.iq_me();
  if v_me is null then
    return json_build_object('ok', false, 'error', 'unauthorized');
  end if;
  if p_challenge is null or p_accept is null then
    return json_build_object('ok', false, 'error', 'bad_request');
  end if;

  select * into v_ch from public.iq_game_challenges
  where id = p_challenge for update;
  if not found then
    return json_build_object('ok', false, 'error', 'not_found');
  end if;
  -- فقط المتحدى عليه يقبل أو يرفض
  if v_ch.challenged_number <> v_me then
    return json_build_object('ok', false, 'error', 'forbidden');
  end if;

  v_target := case when p_accept then 'accepted' else 'declined' end;

  -- إعادة الطلب نفسه بعد نجاحه آمنة ولا تغيّر الحالة
  if v_ch.status = v_target then
    return json_build_object('ok', true, 'status', v_target, 'duplicate', true);
  end if;
  if v_ch.status <> 'pending' then
    return json_build_object('ok', false, 'error', 'not_pending',
                             'status', v_ch.status);
  end if;

  -- مهلة الدعوة في التطبيق 120 ثانية، مع 15 ثانية هامش شبكة/حوار
  if v_ch.created_at is not null
     and v_ch.created_at <= now() - interval '135 seconds' then
    update public.iq_game_challenges set status = 'expired'
    where id = p_challenge;
    return json_build_object('ok', false, 'error', 'expired',
                             'status', 'expired');
  end if;

  update public.iq_game_challenges set status = v_target
  where id = p_challenge;

  return json_build_object('ok', true, 'status', v_target);
end;
$function$;

-- =============================================================
-- الدالة: iq_check_password
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_check_password(p_pass text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me text := iq_me();
begin
  if me is null then raise exception 'not_logged_in'; end if;
  return exists (select 1 from iq_secrets
                 where personal_number = me
                   and password_hash = crypt(p_pass, password_hash));
end $function$;

-- =============================================================
-- الدالة: iq_delete_account
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_delete_account(p_pass text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me text := iq_me(); nm text;
begin
  if me is null then raise exception 'not_logged_in'; end if;
  if not exists (select 1 from iq_secrets
                 where personal_number = me
                   and password_hash = crypt(p_pass, password_hash)) then
    raise exception 'wrong_password';
  end if;
  select name into nm from iq_profiles where personal_number = me;

  -- المجموعات التي أنشأها: تُحذف بكل رسائلها
  delete from iq_messages where group_id in (select id from iq_groups where creator_number = me);
  delete from iq_group_members where group_id in (select id from iq_groups where creator_number = me);
  delete from iq_groups where creator_number = me;

  delete from iq_group_members where member_number = me;
  delete from iq_messages where sender_number = me;
  delete from iq_contacts where owner_number = me or friend_number = me;
  delete from iq_game_moves where player_number = me
     or challenge_id in (select id from iq_game_challenges
                         where challenger_number = me or challenged_number = me);
  delete from iq_game_challenges where challenger_number = me or challenged_number = me;
  delete from iq_blocks where blocker = me or blocked = me;
  delete from iq_devices where personal_number = me;
  delete from iq_device_tokens where personal_number = me;
  delete from iq_device_accounts where personal_number = me;
  delete from iq_typing where sender_number = me or receiver_number = me;
  delete from iq_login_fails where name = nm;
  delete from iq_secrets where personal_number = me;
  delete from iq_profiles where personal_number = me;
  delete from iq_sessions where personal_number = me;
end $function$;

-- =============================================================
-- الدالة: iq_delete_group
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_delete_group(p_gid bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if iq_me() is null then raise exception 'not_logged_in'; end if;
  if not exists (select 1 from iq_groups where id = p_gid and creator_number = iq_me()) then
    raise exception 'not_creator';
  end if;
  delete from iq_messages where group_id = p_gid;
  delete from iq_group_members where group_id = p_gid;
  delete from iq_groups where id = p_gid;
end $function$;

-- =============================================================
-- الدالة: iq_domino_push
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_domino_push(p_token text DEFAULT ''::text, p_challenge bigint DEFAULT NULL::bigint, p_state jsonb DEFAULT NULL::jsonb, p_turn text DEFAULT NULL::text, p_winner text DEFAULT ''::text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
  v_opp text;
  v_winner text := coalesce(p_winner, '');
  v_old jsonb;
  v_new jsonb := p_state;
  -- أطوال قبل/بعد
  o_chain int; n_chain int;
  o_mine int;  n_mine int;
  o_opp int;   n_opp int;
  o_yard int;  n_yard int;
  o_pass int;  n_pass int;
  v_keys text[];
  v_key text;
  v_tile jsonb;
  v_i int;
  v_left_end int;
  v_right_end int;
  v_has_move boolean;
  v_my_pips int;
  v_opp_pips int;
  v_expected_winner text;
  v_kind text := '';
begin
  v_me := public.iq_me();
  if v_me is null then
    return json_build_object('error', 'unauthorized');
  end if;
  if p_challenge is null or p_state is null
     or jsonb_typeof(p_state) <> 'object'
     or pg_column_size(p_state) > 65536 then
    return json_build_object('error', 'bad_request');
  end if;

  select * into v_ch from public.iq_game_challenges
  where id = p_challenge for update;
  if not found then
    return json_build_object('error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('error', 'forbidden');
  end if;
  if v_ch.game_type <> 'domino' then
    return json_build_object('error', 'wrong_game');
  end if;
  if v_ch.status = 'finished' then
    return json_build_object('error', 'game_over');
  end if;
  if v_ch.status <> 'accepted' then
    return json_build_object('error', 'not_active');
  end if;
  if v_ch.current_turn <> v_me then
    return json_build_object('error', 'not_your_turn');
  end if;

  v_opp := case when v_ch.challenger_number = v_me
    then v_ch.challenged_number
    else v_ch.challenger_number end;
  v_old := coalesce(v_ch.game_data, '{}'::jsonb);

  -- بنية الحالتين: chain/yard مصفوفتان، hands بأيدي اللاعبين فقط،
  -- passes رقم صحيح
  if jsonb_typeof(v_old -> 'chain') <> 'array'
     or jsonb_typeof(v_old -> 'yard') <> 'array'
     or jsonb_typeof(v_old -> 'hands') <> 'object'
     or jsonb_typeof(v_old -> 'hands' -> v_me) <> 'array'
     or jsonb_typeof(v_old -> 'hands' -> v_opp) <> 'array'
     or (v_old ->> 'passes') !~ '^[0-9]+$'
     or jsonb_typeof(v_new -> 'chain') <> 'array'
     or jsonb_typeof(v_new -> 'yard') <> 'array'
     or jsonb_typeof(v_new -> 'hands') <> 'object'
     or jsonb_typeof(v_new -> 'hands' -> v_me) <> 'array'
     or jsonb_typeof(v_new -> 'hands' -> v_opp) <> 'array'
     or (v_new ->> 'passes') !~ '^[0-9]+$'
     or exists (select 1 from jsonb_object_keys(v_new -> 'hands') as k
                where k not in (v_me, v_opp)) then
    return json_build_object('error', 'bad_state');
  end if;

  o_chain := jsonb_array_length(v_old -> 'chain');
  n_chain := jsonb_array_length(v_new -> 'chain');
  o_mine  := jsonb_array_length(v_old -> 'hands' -> v_me);
  n_mine  := jsonb_array_length(v_new -> 'hands' -> v_me);
  o_opp   := jsonb_array_length(v_old -> 'hands' -> v_opp);
  n_opp   := jsonb_array_length(v_new -> 'hands' -> v_opp);
  o_yard  := jsonb_array_length(v_old -> 'yard');
  n_yard  := jsonb_array_length(v_new -> 'yard');
  o_pass  := (v_old ->> 'passes')::int;
  n_pass  := (v_new ->> 'passes')::int;

  -- حفظ القطع: 28 قطعة فريدة 0..6 في الحالة الجديدة كلها
  -- (السلسلة + اليدان + الساحة)، فلا اختراع ولا إخفاء قطع
  if n_chain + n_mine + n_opp + n_yard <> 28 then
    return json_build_object('error', 'bad_state');
  end if;
  v_keys := array[]::text[];
  for v_tile in
    select t from jsonb_array_elements(v_new -> 'chain') as t
    union all select t from jsonb_array_elements(v_new -> 'hands' -> v_me) as t
    union all select t from jsonb_array_elements(v_new -> 'hands' -> v_opp) as t
    union all select t from jsonb_array_elements(v_new -> 'yard') as t
  loop
    if jsonb_typeof(v_tile) <> 'array' or jsonb_array_length(v_tile) <> 2
       or (v_tile ->> 0) !~ '^[0-6]$' or (v_tile ->> 1) !~ '^[0-6]$' then
      return json_build_object('error', 'bad_state');
    end if;
    v_key := least((v_tile ->> 0)::int, (v_tile ->> 1)::int)::text
             || '-' ||
             greatest((v_tile ->> 0)::int, (v_tile ->> 1)::int)::text;
    if v_key = any (v_keys) then
      return json_build_object('error', 'bad_state');
    end if;
    v_keys := v_keys || v_key;
  end loop;

  -- السلسلة متصلة: نهاية كل قطعة بداية التي بعدها
  for v_i in 0 .. greatest(n_chain - 2, -1) loop
    if (v_new -> 'chain' -> v_i ->> 1) <> (v_new -> 'chain' -> (v_i + 1) ->> 0) then
      return json_build_object('error', 'bad_state');
    end if;
  end loop;

  -- يد الخصم لا تتغير بحركتي أبدًا
  if (v_new -> 'hands' -> v_opp) <> (v_old -> 'hands' -> v_opp) then
    return json_build_object('error', 'bad_transition');
  end if;

  -- هل عندي قطعة مناسبة في الحالة القديمة؟
  v_has_move := false;
  if o_chain = 0 then
    v_has_move := o_mine > 0;
  else
    v_left_end  := (v_old -> 'chain' -> 0 ->> 0)::int;
    v_right_end := (v_old -> 'chain' -> (o_chain - 1) ->> 1)::int;
    for v_tile in select t from jsonb_array_elements(v_old -> 'hands' -> v_me) as t loop
      if (v_tile ->> 0)::int in (v_left_end, v_right_end)
         or (v_tile ->> 1)::int in (v_left_end, v_right_end) then
        v_has_move := true;
      end if;
    end loop;
  end if;

  -- تصنيف الحركة والتحقق منها
  if n_chain = o_chain + 1 and n_mine = o_mine - 1
     and (v_new -> 'yard') = (v_old -> 'yard') and n_pass = 0 then
    v_kind := 'play';
    -- القطعة أُضيفت على أحد الطرفين وبقية السلسلة كما هي
    if o_chain > 0 then
      if not (
        -- على اليمين: القديمة بادئة للجديدة والقطعة تلامس الطرف
        (select bool_and((v_new -> 'chain' -> i) = (v_old -> 'chain' -> i))
         from generate_series(0, o_chain - 1) as i)
        and (v_new -> 'chain' -> o_chain ->> 0)::int = v_right_end
        or
        -- على اليسار: القديمة لاحقة للجديدة والقطعة تلامس الطرف
        (select bool_and((v_new -> 'chain' -> (i + 1)) = (v_old -> 'chain' -> i))
         from generate_series(0, o_chain - 1) as i)
        and (v_new -> 'chain' -> 0 ->> 1)::int = v_left_end
      ) then
        return json_build_object('error', 'bad_transition');
      end if;
    end if;
  elsif n_chain = o_chain and (v_new -> 'chain') = (v_old -> 'chain')
     and n_mine = o_mine + 1 and n_yard = o_yard - 1 and n_pass = o_pass then
    v_kind := 'draw';
    -- السحب فقط عند عدم وجود قطعة مناسبة، والقطعة المسحوبة
    -- هي آخر قطعة في الساحة وأُضيفت لآخر يدي
    if v_has_move or o_yard = 0
       or (v_new -> 'hands' -> v_me -> o_mine) <> (v_old -> 'yard' -> (o_yard - 1))
       or exists (select 1 from generate_series(0, o_mine - 1) as i
                  where (v_new -> 'hands' -> v_me -> i)
                        <> (v_old -> 'hands' -> v_me -> i))
       or exists (select 1 from generate_series(0, n_yard - 1) as i
                  where (v_new -> 'yard' -> i) <> (v_old -> 'yard' -> i)) then
      return json_build_object('error', 'bad_transition');
    end if;
  elsif (v_new -> 'chain') = (v_old -> 'chain')
     and (v_new -> 'hands' -> v_me) = (v_old -> 'hands' -> v_me)
     and (v_new -> 'yard') = (v_old -> 'yard')
     and n_pass = o_pass + 1 then
    v_kind := 'pass';
    -- التمرير فقط بلا قطعة مناسبة وساحة فارغة
    if v_has_move or o_yard > 0 then
      return json_build_object('error', 'bad_transition');
    end if;
  else
    return json_build_object('error', 'bad_transition');
  end if;

  -- الفائز المتوقع بحسب القواعد، والدور التالي المتوقع
  v_expected_winner := '';
  if v_kind = 'play' and n_mine = 0 then
    v_expected_winner := v_me;
  elsif v_kind = 'pass' and n_pass >= 2 then
    select coalesce(sum((t ->> 0)::int + (t ->> 1)::int), 0) into v_my_pips
    from jsonb_array_elements(v_new -> 'hands' -> v_me) as t;
    select coalesce(sum((t ->> 0)::int + (t ->> 1)::int), 0) into v_opp_pips
    from jsonb_array_elements(v_new -> 'hands' -> v_opp) as t;
    v_expected_winner := case
      when v_my_pips < v_opp_pips then v_me
      when v_my_pips > v_opp_pips then v_opp
      else 'draw' end;
  end if;

  if v_winner <> v_expected_winner then
    return json_build_object('error', 'bad_winner');
  end if;
  -- بعد اللعب/التمرير الدور للخصم، وبعد السحب أو انتهاء
  -- اللعبة يبقى الدور عندي (كما يرسله التطبيق)
  if p_turn is null
     or (v_expected_winner = '' and v_kind in ('play', 'pass') and p_turn <> v_opp)
     or ((v_expected_winner <> '' or v_kind = 'draw') and p_turn <> v_me) then
    return json_build_object('error', 'bad_turn');
  end if;

  if v_expected_winner = '' then
    update public.iq_game_challenges set
      game_data = v_new,
      current_turn = p_turn
    where id = p_challenge;
  else
    update public.iq_game_challenges set
      game_data = v_new,
      current_turn = p_turn,
      status = 'finished',
      winner_number = v_expected_winner,
      finished_at = now()
    where id = p_challenge;
  end if;

  return json_build_object('ok', true, 'kind', v_kind, 'winner', v_expected_winner);
end;
$function$;

-- =============================================================
-- الدالة: iq_enter
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_enter(p_name text, p_pass text, p_device text DEFAULT NULL::text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare r record; n text; nm text := trim(p_name); fails int; signups int;
        dev text; dev_count int; rk text;
begin
  if nm = '' or length(p_pass) < 8 then
    raise exception 'bad_input';
  end if;
  if p_device is not null and length(p_device) > 128 then
    raise exception 'bad_input';
  end if;

  delete from iq_login_fails where at < now() - interval '1 day';
  select count(*) into fails from iq_login_fails
   where name = nm and at > now() - interval '10 minutes';
  if fails >= 8 then
    return json_build_object('error', 'too_many_attempts');
  end if;

  select p.personal_number, p.status, coalesce(p.is_banned,false) as banned into r
  from iq_profiles p
  join iq_secrets s on s.personal_number = p.personal_number
  where p.name = nm and s.password_hash = crypt(p_pass, s.password_hash)
  limit 1;
  if found then
    if r.banned then
      return json_build_object('error', 'account_banned');
    end if;
    delete from iq_login_fails where name = nm;
    return json_build_object('personal_number', r.personal_number,
      'status', coalesce(r.status,''), 'created', false,
      'token', iq_new_session(r.personal_number));
  end if;

  if exists (select 1 from iq_profiles where name = nm) then
    insert into iq_login_fails (name) values (nm);
    return json_build_object('error', 'wrong_password');
  end if;

  -- حد الحسابات لكل هاتف: 3 (يُطبَّق عند الانشاء فقط، لا عند الدخول)
  if coalesce(trim(p_device), '') <> '' then
    dev := encode(digest(trim(p_device), 'sha256'), 'hex');
    select count(*) into dev_count
    from iq_device_accounts d
    join iq_profiles p on p.personal_number = d.personal_number
    where d.device_hash = dev;
    if dev_count >= 3 then
      return json_build_object('error', 'device_limit');
    end if;
  end if;

  delete from iq_signup_log where at < now() - interval '1 day';
  select count(*) into signups from iq_signup_log
   where at > now() - interval '1 hour';
  if signups >= 300 then
    return json_build_object('error', 'too_many_signups');
  end if;
  insert into iq_signup_log default values;

  n := iq_gen_number();
  rk := iq_gen_recovery_key();
  insert into iq_profiles (name, personal_number, status, is_online, last_seen)
  values (nm, n, '', true, now());
  insert into iq_secrets (personal_number, password_hash, recovery_hash)
  values (n, crypt(p_pass, gen_salt('bf')), crypt(rk, gen_salt('bf')));
  if dev is not null then
    insert into iq_device_accounts (personal_number, device_hash) values (n, dev)
    on conflict (personal_number) do update set device_hash = excluded.device_hash, created_at = now();
  end if;
  return json_build_object('personal_number', n, 'status', '', 'created', true,
    'token', iq_new_session(n), 'recovery_key', iq_fmt_key(rk));
end $function$;

-- =============================================================
-- الدالة: iq_find_user
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_find_user(p_number text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me text := iq_me(); r record; n int;
begin
  if me is null then raise exception 'not_logged_in'; end if;
  delete from iq_find_log where at < now() - interval '1 day';
  select count(*) into n from iq_find_log
   where personal_number = me and at > now() - interval '10 minutes';
  if n >= 30 then raise exception 'too_many'; end if;
  insert into iq_find_log (personal_number) values (me);
  select name, personal_number, is_online, status into r
  from iq_profiles where personal_number = p_number limit 1;
  if not found then return null; end if;
  return json_build_object('name', r.name, 'personal_number', r.personal_number,
                           'is_online', r.is_online, 'status', r.status);
end $function$;

-- =============================================================
-- الدالة: iq_fmt_key
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_fmt_key(k text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select substr(k,1,4) || '-' || substr(k,5,4) || '-' || substr(k,9,4) || '-' || substr(k,13,4)
$function$;

-- =============================================================
-- الدالة: iq_game_forfeit
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_game_forfeit(p_token text DEFAULT ''::text, p_challenge bigint DEFAULT NULL::bigint)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
  v_opp text;
begin
  v_me := public.iq_me();
  if v_me is null then
    return json_build_object('error', 'unauthorized');
  end if;
  if p_challenge is null then
    return json_build_object('error', 'bad_request');
  end if;

  select * into v_ch from public.iq_game_challenges
  where id = p_challenge for update;
  if not found then
    return json_build_object('error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('error', 'forbidden');
  end if;
  v_opp := case when v_ch.challenger_number = v_me
    then v_ch.challenged_number
    else v_ch.challenger_number end;

  -- إعادة طلب الانسحاب بعد نجاحه (مثلًا ضاع الرد) لا تغيّر شيئًا
  if v_ch.status = 'finished' and v_ch.winner_number = v_opp then
    delete from public.iq_game_secrets where challenge_id = p_challenge;
    return json_build_object('ok', true, 'winner', v_opp, 'duplicate', true);
  end if;
  if v_ch.status = 'finished' then
    return json_build_object('error', 'game_over');
  end if;
  if v_ch.status <> 'accepted' then
    return json_build_object('error', 'not_active');
  end if;

  update public.iq_game_challenges set
    status = 'finished',
    winner_number = v_opp,
    finished_at = now()
  where id = p_challenge;

  delete from public.iq_game_secrets where challenge_id = p_challenge;

  return json_build_object('ok', true, 'winner', v_opp);
end;
$function$;

-- =============================================================
-- الدالة: iq_gen_number
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_gen_number()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare n text;
begin
  loop
    n := (100000000 + floor(random()*900000000))::bigint::text;
    exit when not exists
      (select 1 from public.iq_profiles where personal_number = n);
  end loop;
  return n;
end $function$;

-- =============================================================
-- الدالة: iq_gen_recovery_key
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_gen_recovery_key()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  b bytea := gen_random_bytes(16);
  s text := '';
  i int;
begin
  for i in 0..15 loop
    s := s || substr(alphabet, (get_byte(b, i) % 32) + 1, 1);
  end loop;
  return s;
end $function$;

-- =============================================================
-- الدالة: iq_guard_challenge
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_guard_challenge()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.id := old.id;
  new.challenger_number := old.challenger_number;
  new.challenged_number := old.challenged_number;
  new.game_type := old.game_type;
  new.created_at := old.created_at;
  if old.status = 'finished' then
    new.status := old.status;
    new.winner_number := old.winner_number;
    new.finished_at := old.finished_at;
    new.game_data := old.game_data;
  elsif new.winner_number is distinct from old.winner_number
        and coalesce(new.winner_number, '') not in ('', 'draw', old.challenger_number, old.challenged_number) then
    new.winner_number := old.winner_number;
  end if;
  return new;
end $function$;

-- =============================================================
-- الدالة: iq_in_challenge
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_in_challenge(p_cid bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select exists (select 1 from iq_game_challenges
                 where id = p_cid and (challenger_number = iq_me() or challenged_number = iq_me()))
$function$;

-- =============================================================
-- الدالة: iq_in_group
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_in_group(p_gid bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select exists (select 1 from iq_group_members where group_id = p_gid and member_number = iq_me())
      or exists (select 1 from iq_groups where id = p_gid and creator_number = iq_me())
$function$;

-- =============================================================
-- الدالة: iq_is_admin
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_is_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select coalesce(
    (select is_admin from public.iq_profiles where personal_number = iq_me()),
    false
  );
$function$;

-- =============================================================
-- الدالة: iq_is_blocked
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_is_blocked(p_user text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select exists (select 1 from iq_blocks where blocker = iq_me() and blocked = p_user)
$function$;

-- =============================================================
-- الدالة: iq_is_creator
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_is_creator(p_gid bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select exists (select 1 from iq_groups where id = p_gid and creator_number = iq_me())
$function$;

-- =============================================================
-- الدالة: iq_list_reports
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_list_reports(p_limit integer DEFAULT 50)
 RETURNS TABLE(id bigint, reporter text, reporter_name text, reported text, reported_name text, reason text, message_id bigint, message_content text, message_deleted boolean, warned_at timestamp with time zone, created_at timestamp with time zone, status text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not iq_is_admin() then
    raise exception 'not_admin';
  end if;
  return query
    select r.id, r.reporter,
           (select name from iq_profiles where personal_number = r.reporter),
           r.reported,
           (select name from iq_profiles where personal_number = r.reported),
           r.reason, r.message_id, r.message_content, r.message_deleted, r.warned_at,
           r.created_at, coalesce(r.status, 'new')
    from iq_reports r
    order by r.created_at desc
    limit least(p_limit, 200);
end $function$;

-- =============================================================
-- الدالة: iq_logout
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_logout()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  delete from iq_sessions
  where token_hash = encode(digest(coalesce(nullif(current_setting('request.headers', true), '')::json->>'x-iq-token', ''), 'sha256'), 'hex');
end $function$;

-- =============================================================
-- الدالة: iq_make_recovery_key
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_make_recovery_key(p_pass text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me text := iq_me(); nm text; fails int; rk text;
begin
  if me is null then raise exception 'not_logged_in'; end if;
  select name into nm from iq_profiles where personal_number = me;
  select count(*) into fails from iq_login_fails
   where name = nm and at > now() - interval '10 minutes';
  if fails >= 8 then raise exception 'too_many'; end if;
  if not exists (select 1 from iq_secrets
                 where personal_number = me
                   and password_hash = crypt(p_pass, password_hash)) then
    insert into iq_login_fails (name) values (nm);
    raise exception 'wrong_password';
  end if;
  rk := iq_gen_recovery_key();
  update iq_secrets set recovery_hash = crypt(rk, gen_salt('bf')) where personal_number = me;
  return iq_fmt_key(rk);
end $function$;

-- =============================================================
-- الدالة: iq_me
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_me()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select s.personal_number from iq_sessions s
  where s.token_hash = encode(digest(
      coalesce(nullif(current_setting('request.headers', true), '')::json->>'x-iq-token', ''),
      'sha256'), 'hex')
    and s.expires_at > now()
    and not exists (select 1 from iq_profiles p
                    where p.personal_number = s.personal_number and p.is_banned)
  limit 1
$function$;

-- =============================================================
-- الدالة: iq_mehibes_action
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_mehibes_action(p_token text DEFAULT ''::text, p_challenge bigint DEFAULT NULL::bigint, p_action text DEFAULT NULL::text, p_fist integer DEFAULT NULL::integer)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
  v_gd jsonb;
  v_round int;
  v_searcher text;
  v_hider text;
  v_ring int;
  v_out jsonb;
  v_i int;
  v_remaining int;
  v_ended boolean := false;
  v_scorer text := '';
  v_msg text := '';
  v_scores jsonb;
  v_score_ch int;
  v_score_cd int;
  v_newround int;
  v_phase text;
  v_winner text := '';
begin
  v_me := public.iq_me();
  if v_me is null then
    return json_build_object('error', 'unauthorized');
  end if;
  if p_challenge is null or p_fist is null or p_fist < 0 or p_fist > 5
     or p_action not in ('bat', 'strike') then
    return json_build_object('error', 'bad_request');
  end if;

  select * into v_ch from public.iq_game_challenges
  where id = p_challenge for update;
  if not found then
    return json_build_object('error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('error', 'forbidden');
  end if;
  if v_ch.game_type <> 'mehibes' then
    return json_build_object('error', 'wrong_game');
  end if;
  if v_ch.status <> 'accepted' then
    return json_build_object('error', 'not_active');
  end if;

  v_gd := coalesce(v_ch.game_data, '{}'::jsonb);
  v_round := case when (v_gd ->> 'round') ~ '^[0-9]+$'
                  then (v_gd ->> 'round')::int else 1 end;
  if v_round < 1 or v_round > 6 then
    return json_build_object('error', 'bad_round');
  end if;
  if coalesce(v_gd ->> 'phase', 'hide') <> 'search' then
    return json_build_object('error', 'not_searching');
  end if;
  v_searcher := case when v_round % 2 = 1
    then v_ch.challenger_number
    else v_ch.challenged_number end;
  v_hider := case when v_round % 2 = 1
    then v_ch.challenged_number
    else v_ch.challenger_number end;
  if v_me <> v_searcher then
    return json_build_object('error', 'not_searcher');
  end if;

  select ring into v_ring from public.iq_game_secrets
  where challenge_id = p_challenge and round = v_round;
  if not found then
    return json_build_object('error', 'not_hidden');
  end if;

  -- مصفوفة القبضات المفتوحة: 6 قيم منطقية حصرًا
  v_out := coalesce(v_gd -> 'out', '[false,false,false,false,false,false]'::jsonb);
  if jsonb_typeof(v_out) <> 'array' or jsonb_array_length(v_out) <> 6 then
    return json_build_object('error', 'bad_state');
  end if;
  for v_i in 0..5 loop
    if jsonb_typeof(v_out -> v_i) <> 'boolean' then
      return json_build_object('error', 'bad_state');
    end if;
  end loop;
  if (v_out ->> p_fist)::boolean then
    return json_build_object('error', 'already_open');
  end if;

  if p_action = 'bat' then
    if p_fist = v_ring then
      v_ended := true;
      v_scorer := v_hider;
      v_msg := 'bat_hit';
    else
      v_out := jsonb_set(v_out, array[p_fist::text], 'true'::jsonb);
      v_remaining := 0;
      for v_i in 0..5 loop
        if (v_out ->> v_i)::boolean is not true then
          v_remaining := v_remaining + 1;
        end if;
      end loop;
      if v_remaining = 1 then
        v_ended := true;
        v_scorer := v_searcher;
        v_msg := 'bat_win';
      end if;
    end if;
  else  -- strike
    v_ended := true;
    if p_fist = v_ring then
      v_scorer := v_searcher;
      v_msg := 'strike_win';
    else
      v_scorer := v_hider;
      v_msg := 'strike_miss';
    end if;
  end if;

  -- نقاط منظفة قبل أي حساب
  v_score_ch := case when (v_gd -> 'scores' ->> v_ch.challenger_number) ~ '^[0-9]+$'
                     then least((v_gd -> 'scores' ->> v_ch.challenger_number)::int, 6)
                     else 0 end;
  v_score_cd := case when (v_gd -> 'scores' ->> v_ch.challenged_number) ~ '^[0-9]+$'
                     then least((v_gd -> 'scores' ->> v_ch.challenged_number)::int, 6)
                     else 0 end;
  v_scores := jsonb_build_object(
    v_ch.challenger_number, v_score_ch,
    v_ch.challenged_number, v_score_cd
  );

  if not v_ended then
    update public.iq_game_challenges set
      game_data = jsonb_build_object(
        'round', v_round,
        'phase', 'search',
        'out', v_out,
        'scores', v_scores
      )
    where id = p_challenge;
    return json_build_object('ended', false, 'out', v_out);
  end if;

  if v_scorer = v_ch.challenger_number then
    v_score_ch := v_score_ch + 1;
  else
    v_score_cd := v_score_cd + 1;
  end if;
  v_scores := jsonb_build_object(
    v_ch.challenger_number, v_score_ch,
    v_ch.challenged_number, v_score_cd
  );

  if v_round >= 6 then
    v_phase := 'finished';
    v_winner := case
      when v_score_ch > v_score_cd then v_ch.challenger_number
      when v_score_ch < v_score_cd then v_ch.challenged_number
      else 'draw' end;
  else
    v_newround := v_round + 1;
    v_phase := 'hide';
  end if;

  update public.iq_game_challenges set
    game_data = jsonb_build_object(
      'round', coalesce(v_newround, v_round),
      'phase', v_phase,
      'out', v_out,
      'scores', v_scores,
      'reveal', v_ring,
      'msg', v_msg
    ),
    status = case when v_phase = 'finished' then 'finished' else status end,
    winner_number = case when v_phase = 'finished' then v_winner else winner_number end,
    finished_at = case when v_phase = 'finished' then now() else finished_at end
  where id = p_challenge;

  -- السر انتهى دوره بعد كشف الخاتم
  delete from public.iq_game_secrets where challenge_id = p_challenge;

  return json_build_object(
    'ended', true, 'ring', v_ring, 'msg', v_msg,
    'scores', v_scores, 'winner', v_winner
  );
end;
$function$;

-- =============================================================
-- الدالة: iq_mehibes_hide
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_mehibes_hide(p_token text DEFAULT ''::text, p_challenge bigint DEFAULT NULL::bigint, p_ring integer DEFAULT NULL::integer)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
  v_gd jsonb;
  v_round int;
  v_hider text;
  v_scores jsonb;
begin
  v_me := public.iq_me();
  if v_me is null then
    return json_build_object('error', 'unauthorized');
  end if;
  if p_challenge is null or p_ring is null or p_ring < 0 or p_ring > 5 then
    return json_build_object('error', 'bad_request');
  end if;

  select * into v_ch from public.iq_game_challenges
  where id = p_challenge for update;
  if not found then
    return json_build_object('error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('error', 'forbidden');
  end if;
  if v_ch.game_type <> 'mehibes' then
    return json_build_object('error', 'wrong_game');
  end if;
  if v_ch.status <> 'accepted' then
    return json_build_object('error', 'not_active');
  end if;

  v_gd := coalesce(v_ch.game_data, '{}'::jsonb);
  v_round := case when (v_gd ->> 'round') ~ '^[0-9]+$'
                  then (v_gd ->> 'round')::int else 1 end;
  if v_round < 1 or v_round > 6 then
    return json_build_object('error', 'bad_round');
  end if;
  if coalesce(v_gd ->> 'phase', 'hide') <> 'hide' then
    return json_build_object('error', 'not_hiding');
  end if;
  -- الجولة الفردية: المتحدي يبحث والمتحدى عليه يخبئ، والعكس بالزوجية
  v_hider := case when v_round % 2 = 1
    then v_ch.challenged_number
    else v_ch.challenger_number end;
  if v_me <> v_hider then
    return json_build_object('error', 'not_hider');
  end if;
  -- لا تغيير لمكان الخاتم بعد تخبئته في هذه الجولة
  if exists (
    select 1 from public.iq_game_secrets
    where challenge_id = p_challenge and round = v_round
  ) then
    return json_build_object('error', 'already_hidden');
  end if;

  -- نقاط منظفة: أرقام بين 0 و6 فقط، مهما كان في game_data
  v_scores := jsonb_build_object(
    v_ch.challenger_number,
      case when (v_gd -> 'scores' ->> v_ch.challenger_number) ~ '^[0-9]+$'
           then least((v_gd -> 'scores' ->> v_ch.challenger_number)::int, 6)
           else 0 end,
    v_ch.challenged_number,
      case when (v_gd -> 'scores' ->> v_ch.challenged_number) ~ '^[0-9]+$'
           then least((v_gd -> 'scores' ->> v_ch.challenged_number)::int, 6)
           else 0 end
  );

  insert into public.iq_game_secrets (challenge_id, ring, round)
  values (p_challenge, p_ring, v_round)
  on conflict (challenge_id) do update
    set ring = excluded.ring, round = excluded.round, updated_at = now();

  update public.iq_game_challenges set
    game_data = jsonb_build_object(
      'round', v_round,
      'phase', 'search',
      'out', '[false,false,false,false,false,false]'::jsonb,
      'scores', v_scores
    )
  where id = p_challenge;

  return json_build_object('ok', true);
end;
$function$;

-- =============================================================
-- الدالة: iq_my_blocks
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_my_blocks()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if iq_me() is null then raise exception 'not_logged_in'; end if;
  return (select coalesce(json_agg(json_build_object(
            'personal_number', b.blocked, 'name', coalesce(p.name, ''))), '[]'::json)
          from iq_blocks b
          left join iq_profiles p on p.personal_number = b.blocked
          where b.blocker = iq_me());
end $function$;

-- =============================================================
-- الدالة: iq_my_files
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_my_files()
 RETURNS TABLE(path text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me text := iq_me();
begin
  if me is null then raise exception 'not_logged_in'; end if;
  return query
    select m.image_path from iq_messages m
    where m.sender_number = me
      and m.image_path is not null and m.image_path <> '';
end $function$;

-- =============================================================
-- الدالة: iq_new_session
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_new_session(p_pn text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare t text := encode(gen_random_bytes(32), 'hex');
begin
  delete from iq_sessions where expires_at < now();
  insert into iq_sessions (token_hash, personal_number)
  values (encode(digest(t, 'sha256'), 'hex'), p_pn);
  return t;
end $function$;

-- =============================================================
-- الدالة: iq_notify_admin_on_report
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_notify_admin_on_report()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  begin
    insert into iq_contacts (owner_number, friend_number)
    select personal_number, '000000001' from iq_profiles where is_admin
    on conflict do nothing;
    insert into iq_messages (sender_number, receiver_number, content, message_type, is_read)
    select '000000001', personal_number,
           'بلاغ جديد على الرقم ' || new.reported || E'\nالسبب: ' || left(new.reason, 100) || E'\nراجع لوحة الإدارة.',
           'text', false
    from iq_profiles where is_admin;
  exception when others then
    raise warning 'report notice failed: %', sqlerrm;  -- لا نمنع حفظ البلاغ
  end;
  return new;
end $function$;

-- =============================================================
-- الدالة: iq_notify_admin_on_signup
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_notify_admin_on_signup()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  begin
    if coalesce(new.is_admin, false) or new.personal_number is null then
      return new;
    end if;
    insert into iq_contacts (owner_number, friend_number)
    select personal_number, '000000001' from iq_profiles where is_admin
    on conflict do nothing;
    insert into iq_messages (sender_number, receiver_number, content, message_type, is_read)
    select '000000001', personal_number,
           'مشترك جديد: ' || left(coalesce(new.name, ''), 60) || E'\nالرقم الشخصي: ' || new.personal_number,
           'text', false
    from iq_profiles where is_admin;
  exception when others then
    raise warning 'signup notice failed: %', sqlerrm;  -- لا نمنع التسجيل
  end;
  return new;
end
$function$;

-- =============================================================
-- الدالة: iq_owns_file
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_owns_file(p_bucket text, p_name text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me text := iq_me();
begin
  if me is null then return false; end if;
  if exists (select 1 from iq_messages m where m.sender_number is distinct from me
             and m.image_path in (p_name, p_bucket || '/' || p_name))
     or exists (select 1 from iq_profiles p where p.personal_number <> me and p.photo_name = p_name)
  then return false; end if;
  return exists (select 1 from iq_messages m where m.sender_number = me
                 and m.image_path in (p_name, p_bucket || '/' || p_name))
      or exists (select 1 from iq_profiles p where p.personal_number = me and p.photo_name = p_name);
end $function$;

-- =============================================================
-- الدالة: iq_peer_state
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_peer_state(p_peer text)
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me text := iq_me(); r record; t boolean := false;
begin
  if me is null then
    return null;
  end if;
  select p.is_online, p.last_seen into r
  from iq_profiles p
  where p.personal_number = p_peer and iq_can_see(p.personal_number);
  if not found then
    return null;
  end if;
  select exists (
    select 1 from iq_typing
    where sender_number = p_peer and receiver_number = me
      and at > now() - interval '6 seconds'
  ) into t;
  if t and iq_is_blocked(p_peer) then
    t := false;
  end if;
  return json_build_object(
    'is_online', r.is_online,
    'last_seen', r.last_seen,
    'typing', t
  );
end $function$;

-- =============================================================
-- الدالة: iq_push_notify
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_push_notify()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  begin
    perform net.http_post(
      url := 'https://iq-push.a00072288.workers.dev/',
      headers := '{"Content-Type":"application/json","X-Webhook-Secret":"5Lu0nY953JxtMpes4YRP8kJaM313-KlgtXVOc3flSDD551Ka"}'::jsonb,
      body := jsonb_build_object('type', 'INSERT', 'table', 'iq_messages', 'schema', 'public', 'record', to_jsonb(new)),
      timeout_milliseconds := 5000
    );
  exception when others then
    raise warning 'push notify failed: %', sqlerrm;  -- لا نمنع حفظ الرسالة
  end;
  return new;
end $function$;

-- =============================================================
-- الدالة: iq_recover
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_recover(p_name text, p_key text, p_new_pass text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare nm text := trim(p_name); k text; fails int; pn text; banned boolean; st text; rk text;
begin
  if nm = '' or length(coalesce(p_new_pass,'')) < 8 then
    raise exception 'bad_input';
  end if;
  k := upper(regexp_replace(coalesce(p_key, ''), '[^A-Za-z0-9]', '', 'g'));
  delete from iq_login_fails where at < now() - interval '1 day';
  select count(*) into fails from iq_login_fails
   where name = nm and at > now() - interval '10 minutes';
  if fails >= 8 then
    return json_build_object('error', 'too_many_attempts');
  end if;

  select p.personal_number, coalesce(p.is_banned, false), coalesce(p.status, '')
    into pn, banned, st
  from iq_profiles p
  join iq_secrets s on s.personal_number = p.personal_number
  where p.name = nm
    and s.recovery_hash is not null
    and length(k) = 16
    and s.recovery_hash = crypt(k, s.recovery_hash)
  limit 1;

  if pn is null then
    insert into iq_login_fails (name) values (nm);
    return json_build_object('error', 'wrong_key');
  end if;
  if banned then
    return json_build_object('error', 'account_banned');
  end if;

  rk := iq_gen_recovery_key();
  update iq_secrets
     set password_hash = crypt(p_new_pass, gen_salt('bf')),
         recovery_hash = crypt(rk, gen_salt('bf'))
   where personal_number = pn;
  delete from iq_sessions where personal_number = pn;
  delete from iq_login_fails where name = nm;
  return json_build_object('personal_number', pn, 'status', st,
    'token', iq_new_session(pn), 'recovery_key', iq_fmt_key(rk));
end $function$;

-- =============================================================
-- الدالة: iq_register_device
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_register_device(p_token text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me text := iq_me();
begin
  if me is null then raise exception 'not_logged_in'; end if;
  if coalesce(p_token, '') = '' then return; end if;
  update iq_devices set personal_number = me, updated_at = now() where token = p_token;
  if not found then
    insert into iq_devices (token, personal_number, updated_at) values (p_token, me, now());
  end if;
end $function$;

-- =============================================================
-- الدالة: iq_remove_contact
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_remove_contact(p_friend text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
begin
  v_me := (
    select personal_number::text
    from iq_sessions
    where token = current_setting('request.headers', true)::json->>'x-iq-token'
    limit 1
  );
  if v_me is null or v_me = '' then
    raise exception 'no_session';
  end if;
  delete from iq_contacts
   where owner_number::text = v_me and friend_number::text = p_friend;
  delete from iq_contacts
   where owner_number::text = p_friend and friend_number::text = v_me;
end;
$function$;

-- =============================================================
-- الدالة: iq_renew
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_renew()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare h text; pn text; banned boolean;
begin
  h := encode(digest(coalesce(nullif(current_setting('request.headers', true), '')::json->>'x-iq-token', ''), 'sha256'), 'hex');

  select p.is_banned into banned
  from iq_sessions s
  join iq_profiles p on p.personal_number = s.personal_number
  where s.token_hash = h and s.expires_at > now();

  if banned then
    delete from iq_sessions where token_hash = h;
    return null;
  end if;

  update iq_sessions set expires_at = now() + interval '60 days'
  where token_hash = h and expires_at > now()
  returning personal_number into pn;
  return pn;
end $function$;

-- =============================================================
-- الدالة: iq_report
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_report(p_reported text, p_reason text, p_message_id bigint DEFAULT NULL::bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me text := iq_me(); n int; c text;
begin
  if me is null then raise exception 'not_logged_in'; end if;
  if p_reported = me or coalesce(p_reason, '') = '' then raise exception 'bad_report'; end if;
  select count(*) into n from iq_reports
   where reporter = me and created_at > now() - interval '1 day';
  if n >= 10 then raise exception 'too_many'; end if;
  if p_message_id is not null then
    select content into c from iq_messages
     where id = p_message_id and sender_number = p_reported
       and (receiver_number = me or (group_id is not null and iq_in_group(group_id)));
  end if;
  insert into iq_reports (reporter, reported, reason, message_id, message_content)
  values (me, p_reported, left(p_reason, 100), p_message_id, left(c, 2000));
end $function$;

-- =============================================================
-- الدالة: iq_report_action
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_report_action(p_report_id bigint, p_action text, p_text text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare target text; mid bigint;
begin
  if not iq_is_admin() then raise exception 'not_admin'; end if;
  select reported, message_id into target, mid from iq_reports where id = p_report_id;
  if target is null then raise exception 'report_not_found'; end if;

  if p_action = 'ban' then
    update iq_profiles set is_banned = true where personal_number = target;
    update iq_reports set status = 'banned' where id = p_report_id;
  elsif p_action = 'unban' then
    update iq_profiles set is_banned = false where personal_number = target;
    update iq_reports set status = 'resolved' where reported = target and status = 'banned';
  elsif p_action = 'ignore' then
    update iq_reports set status = 'ignored' where id = p_report_id;
  elsif p_action = 'delete_message' then
    if mid is null then raise exception 'no_message'; end if;
    delete from iq_messages where id = mid and sender_number = target;
    update iq_reports set message_deleted = true where message_id = mid and reported = target;
  elsif p_action = 'warn' then
    perform iq_admin_send(p_text, target, null);
    update iq_reports set warned_at = now() where id = p_report_id;
  else
    raise exception 'bad_action';
  end if;
end $function$;

-- =============================================================
-- الدالة: iq_reserved_name
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_reserved_name()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare n text;
begin
  if new.personal_number = '000000001' then return new; end if;
  n := regexp_replace(
         replace(translate(lower(coalesce(new.name,'')), 'أإآةىچکی', 'اااهيجكي'), 'ـ', ''),
         '[^ء-يa-z0-9]', '', 'g');
  if (n ~ 'ادار' and n ~ '(شلونكم|iq)')
     or n in ('اداره','الاداره','ادارهالتطبيق','admin') then
    raise exception 'reserved_name';
  end if;
  return new;
end $function$;

-- =============================================================
-- الدالة: iq_set_typing
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_set_typing(p_to text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me text := iq_me();
begin
  if me is null or p_to is null or p_to = me then
    return;
  end if;
  insert into iq_typing (sender_number, receiver_number, at)
  values (me, p_to, now())
  on conflict (sender_number, receiver_number) do update set at = now();
  if random() < 0.02 then
    delete from iq_typing where at < now() - interval '1 hour';
  end if;
end $function$;

-- =============================================================
-- الدالة: iq_snakes_roll
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_snakes_roll(p_token text DEFAULT ''::text, p_challenge bigint DEFAULT NULL::bigint, p_move_id text DEFAULT NULL::text, p_expected_seq integer DEFAULT NULL::integer)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
  v_opp text;
  v_gd jsonb;
  v_last jsonb;
  v_a int;
  v_b int;
  v_seq int;
  v_from int;
  v_landed int;
  v_to int;
  v_dice int;
  v_roll bigint;
  v_bytes bytea;
  v_winner text := '';
  v_next text;
  v_via text;
  v_new_last jsonb;
begin
  v_me := public.iq_me();
  if v_me is null then
    return json_build_object('ok', false, 'error', 'unauthorized');
  end if;
  if p_challenge is null
     or p_move_id is null
     or p_move_id !~ '^[A-Za-z0-9_-]{16,128}$'
     or p_expected_seq is null or p_expected_seq < 0 then
    return json_build_object('ok', false, 'error', 'bad_request');
  end if;

  select * into v_ch from public.iq_game_challenges
  where id = p_challenge for update;
  if not found then
    return json_build_object('ok', false, 'error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('ok', false, 'error', 'forbidden');
  end if;
  if v_ch.game_type <> 'snakes' then
    return json_build_object('ok', false, 'error', 'wrong_game');
  end if;

  v_opp := case when v_ch.challenger_number = v_me
    then v_ch.challenged_number
    else v_ch.challenger_number end;
  v_gd := coalesce(v_ch.game_data, '{}'::jsonb);
  if jsonb_typeof(v_gd) <> 'object'
     or ((v_gd ? 'a') and (v_gd ->> 'a') !~ '^[0-9]{1,3}$')
     or ((v_gd ? 'b') and (v_gd ->> 'b') !~ '^[0-9]{1,3}$')
     or ((v_gd ? 'seq') and (v_gd ->> 'seq') !~ '^[0-9]{1,9}$') then
    return json_build_object('ok', false, 'error', 'bad_state');
  end if;
  v_a := coalesce((v_gd ->> 'a')::int, 1);
  v_b := coalesce((v_gd ->> 'b')::int, 1);
  v_seq := coalesce((v_gd ->> 'seq')::int, 0);
  if v_a < 1 or v_a > 100 or v_b < 1 or v_b > 100 then
    return json_build_object('ok', false, 'error', 'bad_state');
  end if;

  -- Idempotency: نفس move_id من اللاعب نفسه يعيد النتيجة المعتمدة
  -- حتى لو ضاع الرد الأول أو انتهت اللعبة بتلك الحركة.
  v_last := v_gd -> 'last';
  if jsonb_typeof(v_last) = 'object'
     and (v_last ->> 'move_id') = p_move_id then
    if (v_last ->> 'player') <> v_me then
      return json_build_object('ok', false, 'error', 'move_id_conflict');
    end if;
    return json_build_object(
      'ok', true,
      'duplicate', true,
      'seq', v_seq,
      'dice', case when (v_last ->> 'dice') ~ '^[1-6]$'
                   then (v_last ->> 'dice')::int end,
      'from', case when (v_last ->> 'from') ~ '^[0-9]{1,3}$'
                   then (v_last ->> 'from')::int end,
      'landed', case when (v_last ->> 'landed') ~ '^[0-9]{1,3}$'
                     then (v_last ->> 'landed')::int end,
      'to', case when (v_last ->> 'to') ~ '^[0-9]{1,3}$'
                 then (v_last ->> 'to')::int end,
      'a', v_a,
      'b', v_b,
      'current_turn', v_ch.current_turn,
      'status', v_ch.status,
      'winner', coalesce(v_ch.winner_number, ''),
      'last', v_last
    );
  end if;

  if v_ch.status = 'finished' then
    return json_build_object('ok', false, 'error', 'game_over',
                             'seq', v_seq, 'a', v_a, 'b', v_b,
                             'current_turn', v_ch.current_turn,
                             'status', v_ch.status,
                             'winner', coalesce(v_ch.winner_number, ''),
                             'last', v_last);
  end if;
  if v_ch.status <> 'accepted' then
    return json_build_object('ok', false, 'error', 'not_active',
                             'seq', v_seq, 'a', v_a, 'b', v_b,
                             'current_turn', v_ch.current_turn,
                             'status', v_ch.status, 'last', v_last);
  end if;
  if v_ch.current_turn <> v_me then
    return json_build_object('ok', false, 'error', 'not_your_turn',
                             'seq', v_seq, 'a', v_a, 'b', v_b,
                             'current_turn', v_ch.current_turn,
                             'status', v_ch.status, 'last', v_last);
  end if;
  if p_expected_seq <> v_seq then
    return json_build_object('ok', false, 'error', 'stale_state',
                             'seq', v_seq, 'a', v_a, 'b', v_b,
                             'current_turn', v_ch.current_turn,
                             'status', v_ch.status, 'last', v_last);
  end if;

  -- نرد خادمي غير منحاز: 32 بت عشوائية مع رفض القيم التي لا
  -- تقبل القسمة المتساوية على 6 (rejection sampling).
  loop
    v_bytes := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
    v_roll := get_byte(v_bytes, 0)::bigint * 16777216
            + get_byte(v_bytes, 1)::bigint * 65536
            + get_byte(v_bytes, 2)::bigint * 256
            + get_byte(v_bytes, 3)::bigint;
    exit when v_roll < 4294967292;
  end loop;
  v_dice := (v_roll % 6)::int + 1;

  v_from := case when v_ch.challenger_number = v_me then v_a else v_b end;
  if v_from + v_dice > 100 then
    v_landed := v_from;
    v_to := v_from;
    v_via := 'overshoot';
  else
    v_landed := v_from + v_dice;
    v_to := case v_landed
      when 4 then 25
      when 13 then 46
      when 33 then 49
      when 42 then 63
      when 50 then 69
      when 62 then 81
      when 74 then 92
      when 27 then 5
      when 40 then 3
      when 43 then 18
      when 54 then 31
      when 66 then 45
      when 76 then 58
      when 89 then 53
      when 99 then 41
      else v_landed
    end;
    v_via := case
      when v_landed = 100 then 'win'
      when v_landed in (4, 13, 33, 42, 50, 62, 74) then 'ladder'
      when v_landed in (27, 40, 43, 54, 66, 76, 89, 99) then 'snake'
      else 'move'
    end;
  end if;

  if v_to = 100 then
    v_winner := v_me;
  end if;
  v_next := case when v_winner <> '' then v_me else v_opp end;
  v_seq := v_seq + 1;

  if v_ch.challenger_number = v_me then
    v_a := v_to;
  else
    v_b := v_to;
  end if;

  v_new_last := jsonb_build_object(
    'move_id', p_move_id,
    'player', v_me,
    'seq', v_seq,
    'dice', v_dice,
    'from', v_from,
    'landed', v_landed,
    'to', v_to,
    'via', v_via,
    'winner', v_winner,
    'next_turn', v_next
  );

  update public.iq_game_challenges set
    game_data = jsonb_build_object(
      'a', v_a,
      'b', v_b,
      'seq', v_seq,
      'last', v_new_last
    ),
    current_turn = v_next,
    status = case when v_winner <> '' then 'finished' else status end,
    winner_number = case when v_winner <> '' then v_winner else winner_number end,
    finished_at = case when v_winner <> '' then now() else finished_at end
  where id = p_challenge;

  return json_build_object(
    'ok', true,
    'duplicate', false,
    'seq', v_seq,
    'dice', v_dice,
    'from', v_from,
    'landed', v_landed,
    'to', v_to,
    'a', v_a,
    'b', v_b,
    'current_turn', v_next,
    'status', case when v_winner <> '' then 'finished' else v_ch.status end,
    'winner', v_winner,
    'last', v_new_last
  );
end;
$function$;

-- =============================================================
-- الدالة: iq_touch_last_seen
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_touch_last_seen()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.last_seen := now();
  return new;
end;
$function$;

-- =============================================================
-- الدالة: iq_trivia_finish
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_trivia_finish(p_token text DEFAULT ''::text, p_challenge bigint DEFAULT NULL::bigint)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
  v_qcount int := 0;
  v_my_count int;
  v_opp_count int;
  v_my_score int;
  v_opp_score int;
  v_opp text;
  v_winner text;
begin
  v_me := public.iq_me();
  if v_me is null then
    return json_build_object('ok', false, 'error', 'unauthorized');
  end if;
  if p_challenge is null then
    return json_build_object('ok', false, 'error', 'bad_request');
  end if;

  select * into v_ch from public.iq_game_challenges
  where id = p_challenge for update;
  if not found then
    return json_build_object('ok', false, 'error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('ok', false, 'error', 'forbidden');
  end if;
  if v_ch.game_type <> 'trivia' then
    return json_build_object('ok', false, 'error', 'wrong_game');
  end if;
  if v_ch.status = 'finished' then
    return json_build_object('ok', true, 'winner', v_ch.winner_number,
                             'already_finished', true);
  end if;
  if v_ch.status <> 'accepted' then
    return json_build_object('ok', false, 'error', 'not_active');
  end if;

  if jsonb_typeof(v_ch.game_data -> 'questions') = 'array' then
    v_qcount := jsonb_array_length(v_ch.game_data -> 'questions');
  end if;
  v_opp := case when v_ch.challenger_number = v_me
                then v_ch.challenged_number
                else v_ch.challenger_number end;

  select count(*),
         coalesce(sum(case when (move_data ->> 'pts') ~ '^-?[0-9]+$'
                           then (move_data ->> 'pts')::int else 0 end), 0)
    into v_my_count, v_my_score
  from public.iq_game_moves
  where challenge_id = p_challenge and player_number = v_me;

  select count(*),
         coalesce(sum(case when (move_data ->> 'pts') ~ '^-?[0-9]+$'
                           then (move_data ->> 'pts')::int else 0 end), 0)
    into v_opp_count, v_opp_score
  from public.iq_game_moves
  where challenge_id = p_challenge and player_number = v_opp;

  -- لا إنهاء قبل أن يكمل أحد الطرفين أسئلته على الأقل
  if v_qcount > 0 and v_my_count < v_qcount and v_opp_count < v_qcount then
    return json_build_object('ok', false, 'error', 'not_finished');
  end if;

  v_winner := case
    when v_my_score > v_opp_score then v_me
    when v_my_score < v_opp_score then v_opp
    else 'draw' end;

  update public.iq_game_challenges set
    status = 'finished',
    winner_number = v_winner,
    finished_at = now()
  where id = p_challenge;

  return json_build_object('ok', true, 'winner', v_winner,
                           'my_score', v_my_score, 'opp_score', v_opp_score);
end;
$function$;

-- =============================================================
-- الدالة: iq_trivia_move
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_trivia_move(p_token text DEFAULT ''::text, p_challenge bigint DEFAULT NULL::bigint, p_qi integer DEFAULT NULL::integer, p_question text DEFAULT NULL::text, p_answer text DEFAULT NULL::text, p_left integer DEFAULT NULL::integer)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
  v_questions jsonb;
  v_qcount int := 0;
  v_stored_q text;
  v_correct text;
  v_ok boolean;
  v_pts int;
  v_left int;
  v_my_count int;
  v_existing jsonb;
  v_started timestamptz;
  v_prev_at timestamptz;
  v_elapsed numeric;
  v_cap int;
begin
  v_me := public.iq_me();
  if v_me is null then
    return json_build_object('ok', false, 'error', 'unauthorized');
  end if;
  if p_challenge is null or p_qi is null or p_qi < 0 or p_qi > 99
     or p_question is null or length(p_question) > 2000
     or length(coalesce(p_answer, '')) > 2000 then
    return json_build_object('ok', false, 'error', 'bad_request');
  end if;

  -- قفل الصف: يمنع إجابتين متزامنتين لنفس السؤال
  select * into v_ch from public.iq_game_challenges
  where id = p_challenge for update;
  if not found then
    return json_build_object('ok', false, 'error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('ok', false, 'error', 'forbidden');
  end if;
  if v_ch.game_type <> 'trivia' then
    return json_build_object('ok', false, 'error', 'wrong_game');
  end if;
  if v_ch.status <> 'accepted' then
    return json_build_object('ok', false, 'error', 'not_active');
  end if;

  -- السؤال يجب أن يكون سؤال هذا التحدي وبنفس الترتيب
  v_questions := v_ch.game_data -> 'questions';
  if jsonb_typeof(v_questions) = 'array' then
    v_qcount := jsonb_array_length(v_questions);
    if p_qi >= v_qcount then
      return json_build_object('ok', false, 'error', 'bad_question_index');
    end if;
    v_stored_q := v_questions -> p_qi ->> 'q';
    if v_stored_q is not null and v_stored_q <> p_question then
      return json_build_object('ok', false, 'error', 'question_mismatch');
    end if;
  end if;

  -- إجابة مكررة: نرجع النتيجة المسجلة بدل خطأ، حتى لا يرجع
  -- التطبيق للطريقة القديمة ويسجل الحركة مرة ثانية
  select move_data into v_existing
  from public.iq_game_moves
  where challenge_id = p_challenge
    and player_number = v_me
    and turn_number = p_qi
  limit 1;
  if found then
    return json_build_object(
      'ok', coalesce((v_existing ->> 'ok')::boolean, false),
      'pts', coalesce((v_existing ->> 'pts')::int, 0),
      'correct', coalesce(
        (select correct from public.iq_questions
         where question = p_question and active = true limit 1), ''),
      'duplicate', true
    );
  end if;

  -- الأسئلة بالتسلسل: لا قفز ولا إعادة ترتيب
  select count(*) into v_my_count
  from public.iq_game_moves
  where challenge_id = p_challenge and player_number = v_me;
  if p_qi <> v_my_count then
    return json_build_object('ok', false, 'error', 'out_of_order');
  end if;

  select correct into v_correct
  from public.iq_questions
  where question = p_question and active = true
  limit 1;
  if v_correct is null or v_correct = '' then
    return json_build_object('ok', false, 'error', 'question_not_found');
  end if;

  v_ok := (coalesce(p_answer, '') = v_correct);

  -- نقاط السرعة: ادعاء العميل مقيد بزمن الخادم كلما توفر
  v_left := greatest(least(coalesce(p_left, 0), 15), 0);
  select started_at into v_started
  from public.iq_game_trivia_starts
  where challenge_id = p_challenge
    and player_number = v_me
    and question_index = p_qi;
  if found then
    -- التطبيق الجديد يسجل بداية السؤال على الخادم
    v_elapsed := extract(epoch from (now() - v_started));
    v_cap := greatest(least(ceil(15 - v_elapsed)::int, 15), 0);
    v_left := least(v_left, v_cap);
  elsif p_qi > 0 then
    -- التطبيق الحالي: من زمن إجابتي السابقة على الخادم
    -- (15 ثانية للسؤال + 1.3 ثانية عرض النتيجة + هامش شبكة)
    select created_at into v_prev_at
    from public.iq_game_moves
    where challenge_id = p_challenge
      and player_number = v_me
      and turn_number = p_qi - 1
    limit 1;
    if found and v_prev_at is not null then
      v_elapsed := extract(epoch from (now() - v_prev_at));
      v_cap := greatest(least(floor(18.3 - v_elapsed)::int, 15), 0);
      v_left := least(v_left, v_cap);
    end if;
  end if;
  -- السؤال الأول بالتطبيق الحالي لا مرجع زمنيًا له على الخادم،
  -- فيبقى ادعاء العميل مقيدًا بالسقف 15 فقط.

  v_pts := case when v_ok then 10 + v_left else 0 end;

  insert into public.iq_game_moves (challenge_id, player_number, move_data, turn_number)
  values (
    p_challenge,
    v_me,
    json_build_object('q', p_qi, 'ans', coalesce(p_answer, ''),
                      'ok', v_ok, 'pts', v_pts)::jsonb,
    p_qi
  );

  return json_build_object('ok', v_ok, 'pts', v_pts, 'correct', v_correct);
end;
$function$;

-- =============================================================
-- الدالة: iq_trivia_question_start
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_trivia_question_start(p_token text DEFAULT ''::text, p_challenge bigint DEFAULT NULL::bigint, p_qi integer DEFAULT NULL::integer)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
begin
  v_me := public.iq_me();
  if v_me is null then
    return json_build_object('ok', false, 'error', 'unauthorized');
  end if;
  if p_challenge is null or p_qi is null or p_qi < 0 or p_qi > 99 then
    return json_build_object('ok', false, 'error', 'bad_request');
  end if;
  select * into v_ch from public.iq_game_challenges where id = p_challenge;
  if not found then
    return json_build_object('ok', false, 'error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('ok', false, 'error', 'forbidden');
  end if;
  if v_ch.game_type <> 'trivia' or v_ch.status <> 'accepted' then
    return json_build_object('ok', false, 'error', 'not_active');
  end if;
  insert into public.iq_game_trivia_starts (challenge_id, player_number, question_index)
  values (p_challenge, v_me, p_qi)
  on conflict (challenge_id, player_number, question_index) do nothing;
  return json_build_object('ok', true);
end;
$function$;

-- =============================================================
-- الدالة: iq_unblock
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_unblock(p_user text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if iq_me() is null then raise exception 'not_logged_in'; end if;
  delete from iq_blocks where blocker = iq_me() and blocked = p_user;
end $function$;

-- =============================================================
-- الدالة: iq_whoami
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_whoami()
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$ select public.iq_me() $function$;

-- =============================================================
-- الدالة: iq_xo_move
-- =============================================================
CREATE OR REPLACE FUNCTION public.iq_xo_move(p_token text DEFAULT ''::text, p_challenge bigint DEFAULT NULL::bigint, p_cell integer DEFAULT NULL::integer)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
  v_opp text;
  v_mark text;
  v_board jsonb;
  v_line jsonb := '[]'::jsonb;
  v_winner text := '';        -- رقم الفائز أو 'draw' أو ''
  v_i int;
  v_k int;
  v_a int;
  v_b int;
  v_c int;
  v_full boolean;
  v_x int := 0;
  v_o int := 0;
  v_lines constant int[] := array[
    0,1,2, 3,4,5, 6,7,8,
    0,3,6, 1,4,7, 2,5,8,
    0,4,8, 2,4,6
  ];
begin
  v_me := public.iq_me();
  if v_me is null then
    return json_build_object('error', 'unauthorized');
  end if;
  if p_challenge is null or p_cell is null or p_cell < 0 or p_cell > 8 then
    return json_build_object('error', 'bad_request');
  end if;

  select * into v_ch from public.iq_game_challenges
  where id = p_challenge for update;
  if not found then
    return json_build_object('error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('error', 'forbidden');
  end if;
  if v_ch.game_type not in ('tictactoe', 'xo') then
    return json_build_object('error', 'wrong_game');
  end if;
  if v_ch.status = 'finished' then
    return json_build_object('error', 'game_over');
  end if;
  if v_ch.status <> 'accepted' then
    return json_build_object('error', 'not_active');
  end if;
  if v_ch.current_turn <> v_me then
    return json_build_object('error', 'not_your_turn');
  end if;

  v_mark := case when v_ch.challenger_number = v_me then 'X' else 'O' end;
  v_board := coalesce(v_ch.game_data -> 'board', '["","","","","","","","",""]'::jsonb);
  if jsonb_typeof(v_board) <> 'array' or jsonb_array_length(v_board) <> 9 then
    return json_build_object('error', 'bad_board');
  end if;

  for v_i in 0..8 loop
    if (v_board -> v_i) not in ('""'::jsonb, '"X"'::jsonb, '"O"'::jsonb) then
      return json_build_object('error', 'bad_board');
    end if;
    if (v_board ->> v_i) = 'X' then v_x := v_x + 1; end if;
    if (v_board ->> v_i) = 'O' then v_o := v_o + 1; end if;
  end loop;

  -- سلامة اللوحة: X يبدأ، فعدد X يساوي O أو يزيد بواحد،
  -- وصاحب الدور يجب أن يكون دوره فعلًا بحسب العدد،
  -- ولا يجوز أن تكون اللوحة منتهية أصلًا
  if v_x <> v_o and v_x <> v_o + 1 then
    return json_build_object('error', 'bad_board');
  end if;
  if (v_mark = 'X' and v_x <> v_o) or (v_mark = 'O' and v_x <> v_o + 1) then
    return json_build_object('error', 'bad_board');
  end if;
  for v_k in 0..7 loop
    v_a := v_lines[v_k * 3 + 1];
    v_b := v_lines[v_k * 3 + 2];
    v_c := v_lines[v_k * 3 + 3];
    if (v_board ->> v_a) <> ''
       and (v_board ->> v_a) = (v_board ->> v_b)
       and (v_board ->> v_b) = (v_board ->> v_c) then
      return json_build_object('error', 'game_over');
    end if;
  end loop;

  if (v_board -> p_cell) <> '""'::jsonb then
    return json_build_object('error', 'cell_taken');
  end if;
  v_board := jsonb_set(v_board, array[p_cell::text], to_jsonb(v_mark::text));

  for v_k in 0..7 loop
    v_a := v_lines[v_k * 3 + 1];
    v_b := v_lines[v_k * 3 + 2];
    v_c := v_lines[v_k * 3 + 3];
    if (v_board ->> v_a) = v_mark
       and (v_board ->> v_b) = v_mark
       and (v_board ->> v_c) = v_mark then
      v_winner := v_me;
      v_line := to_jsonb(array[v_a, v_b, v_c]);
    end if;
  end loop;

  if v_winner = '' then
    v_full := true;
    for v_i in 0..8 loop
      if (v_board ->> v_i) = '' then
        v_full := false;
      end if;
    end loop;
    if v_full then
      v_winner := 'draw';
    end if;
  end if;

  v_opp := case when v_ch.challenger_number = v_me
    then v_ch.challenged_number
    else v_ch.challenger_number end;

  update public.iq_game_challenges set
    game_data = jsonb_build_object('board', v_board, 'line', v_line),
    current_turn = case when v_winner = '' then v_opp else current_turn end,
    status = case when v_winner = '' then status else 'finished' end,
    winner_number = case when v_winner = '' then winner_number else v_winner end,
    finished_at = case when v_winner = '' then finished_at else now() end
  where id = p_challenge;

  return json_build_object('board', v_board, 'line', v_line, 'winner', v_winner);
end;
$function$;

