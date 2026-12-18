-- =====================================================================
-- توسيع لعبة بنك المعلومات: 20 سؤالاً × 20 ثانية (كانت 10 × 15)
-- يعيد إنشاء دالتين فقط — آمن للتنفيذ على الخادم الحي
-- التغييرات:
--   1) iq_trivia_move: سقف نقاط السرعة 23.3 ثانية و20 نقطة (مطابقة للزمن الجديد)
--   2) iq_challenge_create: قبول 5 إلى 20 سؤالاً في تحدي الترافيا
-- =====================================================================

create or replace function public.iq_trivia_move(
  p_token text default '',
  p_challenge bigint default null,
  p_qi int default null,
  p_question text default null,
  p_answer text default null,
  p_left int default null
)
returns json
language plpgsql
security definer
set search_path = public
as $$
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
      v_cap := greatest(least(floor(23.3 - v_elapsed)::int, 20), 0);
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
$$;

create or replace function public.iq_challenge_create(
  p_token text default '',
  p_to text default null,
  p_type text default null,
  p_data jsonb default '{}'::jsonb
)
returns json
language plpgsql
security definer
set search_path = public
as $$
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
    -- بنية الأسئلة كما يستعملها التطبيق الحالي: 5 إلى 20 سؤالاً،
    -- لكل سؤال إجابة صحيحة وثلاث إجابات خاطئة مختلفة. تُحذف أي
    -- مفاتيح إضافية وتُقصّ النصوص. (بقاء الإجابة الصحيحة داخل
    -- game_data قيد معروف حتى ينتقل جلب الأسئلة للخادم.)
    if p_data is null
       or jsonb_typeof(p_data -> 'questions') <> 'array'
       or jsonb_array_length(p_data -> 'questions') < 5
       or jsonb_array_length(p_data -> 'questions') > 20 then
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
$$;
