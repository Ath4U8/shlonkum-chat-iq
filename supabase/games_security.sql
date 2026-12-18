-- ============================================================
-- شلونكم چات-IQ : حماية الالعاب الاونلاين على الخادم (نسخة مصححة)
-- ------------------------------------------------------------
-- يُنفَّذ كاملًا في Supabase SQL Editor. آمن للتنفيذ المتكرر
-- (create or replace / if not exists) ومتوافق مع التطبيق الحالي:
-- نفس أسماء الدوال ونفس المعاملات ونفس شكل الردود.
--
-- يعتمد على دالة iq_me() الجاهزة (تقرأ توكن x-iq-token من الهيدر
-- وترجع الرقم الشخصي أو null). معامل p_token يبقى للتوافق فقط
-- ولا يُوثق به أبدًا؛ الهوية تأتي من iq_me() حصرًا.
--
-- أهم الإصلاحات عن النسخة السابقة:
--  1) جدول أسرار المحيبس: تفعيل RLS + سحب كل صلاحيات anon/authenticated
--     (جدول بلا RLS مفعّل ليس محجوزًا تلقائيًا كما كان مكتوبًا).
--  2) قفل صف التحدي (for update) في كل دالة لمنع سباقات التزامن.
--  3) التحقق من game_type في كل دالة (لا يمكن استعمال دالة لعبة
--     على تحدّي لعبة أخرى).
--  4) X-O: تخزين رقم الفائز في winner_number بدل X/O
--     (التطبيق يقارنه بالرقم الشخصي، فكان الفائز يظهر خاسرًا).
--  5) الترافيا: ربط السؤال بالسؤال المخزن في التحدي بنفس الترتيب،
--     إجبار التسلسل، ومنع تكرار الإجابة، وتقييد نقاط السرعة
--     بزمن الخادم كلما توفر (انظر iq_trivia_question_start).
--  6) الدومينو: تحقق كامل من الانتقال (لعب/سحب/تمرير) وحفظ
--     القطع الـ28 واتصال السلسلة، والفائز يُحسب على الخادم
--     (يد فارغة أو الأقل نقاطًا بعد تمريرين).
--  7) الانسحاب: فقط لتحدٍّ بحالة accepted.
--  8) المحيبس: منع تغيير الخاتم بعد تخبئته، منع ضرب قبضة مفتوحة،
--     تنظيف النقاط، وحذف السر بعد انتهاء الجولة.
--  9) دوال دورة حياة جديدة (إنشاء/قبول/إلغاء/إنهاء ترافيا) حتى
--     يمكن لاحقًا إغلاق الكتابة المباشرة نهائيًا (القسم الأخير).
-- 10) السلم والثعبان: النرد والحركة والفائز على الخادم فقط عبر
--     iq_snakes_roll، مع seq وmove_id لمنع التكرار والسباقات.
-- 11) إنشاء التحدي يطبّع الحالة الابتدائية للسلم والثعبان وX-O
--     والمحيبس، ويتحقق من توزيع الدومينو وبنية أسئلة الترافيا.
-- 12) قبول/رفض الدعوة ينتهي بعد 120 ثانية + 15 ثانية هامش،
--     والرد/الإلغاء/الانسحاب آمنة عند إعادة الطلب نفسه.
--
-- ملاحظة باقية لا يحلها SQL وحده: التطبيق الحالي يجلب الأسئلة مع
-- إجاباتها الصحيحة ويخزنها في game_data، فمن يفحص حركة الشبكة
-- يرى الإجابات. الحل الكامل يحتاج جلب الأسئلة من الخادم دون
-- الإجابة الصحيحة، وهو تعديل في التطبيق لاحقًا.
-- ============================================================


-- ------------------------------------------------------------
-- 0) جداول محجوزة: أسرار المحيبس + بدايات أسئلة الترافيا
--    RLS مفعّل وبلا أي سياسة + سحب الصلاحيات = لا وصول مباشر.
--    الدوال security definer تعمل بصلاحية المالك فتتجاوز RLS.
--    (لا تستخدم force row level security هنا، وإلا انحجبت الدوال.)
-- ------------------------------------------------------------
create table if not exists public.iq_game_secrets (
  challenge_id bigint primary key,
  ring int not null,
  round int not null,
  updated_at timestamptz not null default now()
);
alter table public.iq_game_secrets enable row level security;
revoke all on table public.iq_game_secrets from public, anon, authenticated;

create table if not exists public.iq_game_trivia_starts (
  challenge_id bigint not null,
  player_number text not null,
  question_index int not null,
  started_at timestamptz not null default now(),
  primary key (challenge_id, player_number, question_index)
);
alter table public.iq_game_trivia_starts enable row level security;
revoke all on table public.iq_game_trivia_starts from public, anon, authenticated;

-- زمن تسجيل الحركة على الخادم (لتقييد نقاط سرعة الترافيا)
alter table public.iq_game_moves
  add column if not exists created_at timestamptz not null default now();


-- ------------------------------------------------------------
-- 1) ترافيا: الخادم يصحح الاجابة ويسجل النقاط بنفسه
-- ------------------------------------------------------------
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

-- تسجيل بداية سؤال الترافيا على الخادم (لنسخة التطبيق القادمة:
-- تُستدعى عند عرض كل سؤال، فتصبح نقاط السرعة محسوبة بالكامل
-- على الخادم حتى في السؤال الأول)
create or replace function public.iq_trivia_question_start(
  p_token text default '',
  p_challenge bigint default null,
  p_qi int default null
)
returns json
language plpgsql
security definer
set search_path = public
as $$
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
$$;


-- ------------------------------------------------------------
-- 2) اكس-او: الخادم يتحقق من الدور والخانة ويحسب الفائز بنفسه
--    winner_number = رقم الفائز أو 'draw' (كما يتوقع التطبيق)
-- ------------------------------------------------------------
create or replace function public.iq_xo_move(
  p_token text default '',
  p_challenge bigint default null,
  p_cell int default null
)
returns json
language plpgsql
security definer
set search_path = public
as $$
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
$$;


-- ------------------------------------------------------------
-- 3) دومينو: الخادم يتحقق من الانتقال نفسه، لا من الحالة فقط
--    القطع 28 (0..6) وكل قطعة مرة واحدة، والسلسلة متصلة،
--    والحركة واحدة من ثلاث: لعب قطعة من يدك على طرف مناسب،
--    أو سحب من الساحة عند عدم وجود قطعة مناسبة (ويبقى الدور
--    لك كما في التطبيق)، أو تمرير عند فراغ الساحة. الفائز
--    يُحسب هنا: يد فارغة، أو الأقل نقاطًا بعد تمريرين.
-- ------------------------------------------------------------
create or replace function public.iq_domino_push(
  p_token text default '',
  p_challenge bigint default null,
  p_state jsonb default null,
  p_turn text default null,
  p_winner text default ''
)
returns json
language plpgsql
security definer
set search_path = public
as $$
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
$$;


-- ------------------------------------------------------------
-- 4) انسحاب: فقط من تحدٍّ جارٍ، والفوز للخصم حصرًا
-- ------------------------------------------------------------
create or replace function public.iq_game_forfeit(
  p_token text default '',
  p_challenge bigint default null
)
returns json
language plpgsql
security definer
set search_path = public
as $$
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
$$;


-- ------------------------------------------------------------
-- 5) محيبس اونلاين: الخاتم مخفي على الخادم تمامًا
--    (جدول الأسرار محجوز في القسم 0)
-- ------------------------------------------------------------
create or replace function public.iq_mehibes_hide(
  p_token text default '',
  p_challenge bigint default null,
  p_ring int default null
)
returns json
language plpgsql
security definer
set search_path = public
as $$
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
$$;

-- بات أو ضرب: الخادم يقارن بمكان الخاتم السري ويحسب النقاط
create or replace function public.iq_mehibes_action(
  p_token text default '',
  p_challenge bigint default null,
  p_action text default null,
  p_fist int default null
)
returns json
language plpgsql
security definer
set search_path = public
as $$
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
$$;


-- ------------------------------------------------------------
-- 6) دوال دورة حياة التحدي (جديدة)
--    التطبيق الحالي ما زال ينشئ ويقبل ويلغي بكتابة مباشرة،
--    فهذه الدوال لا تكسر شيئًا الآن، لكنها شرط إغلاق الكتابة
--    المباشرة لاحقًا (القسم 8): حدّث التطبيق ليستدعيها
--    ويلغي طرق الرجوع القديمة، ثم نفّذ الإغلاق.
-- ------------------------------------------------------------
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

create or replace function public.iq_challenge_respond(
  p_token text default '',
  p_challenge bigint default null,
  p_accept boolean default null
)
returns json
language plpgsql
security definer
set search_path = public
as $$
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
$$;

create or replace function public.iq_challenge_cancel(
  p_token text default '',
  p_challenge bigint default null,
  p_action text default 'cancel'
)
returns json
language plpgsql
security definer
set search_path = public
as $$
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
$$;

-- إنهاء الترافيا: الفائز يُحسب من نقاط الحركات المسجلة على
-- الخادم، لا من رقم يرسله التطبيق (التطبيق الحالي يرسل الفائز
-- بكتابة مباشرة، وهذه الدالة بديله في النسخة القادمة)
create or replace function public.iq_trivia_finish(
  p_token text default '',
  p_challenge bigint default null
)
returns json
language plpgsql
security definer
set search_path = public
as $$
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
$$;


-- ------------------------------------------------------------
-- 6ب) السلم والثعبان: النرد والحركة على الخادم فقط
--     a = موضع المتحدي، b = موضع المتحدى عليه، seq رقم الحركة،
--     last آخر حركة معتمدة. الفوز عند 100 بالضبط، والتجاوز يبقى
--     في مكانه، ولا دور إضافي عند رمي 6 (كما في التطبيق الحالي).
-- ------------------------------------------------------------
create or replace function public.iq_snakes_roll(
  p_token text default '',
  p_challenge bigint default null,
  p_move_id text default null,
  p_expected_seq int default null
)
returns json
language plpgsql
security definer
set search_path = public
as $$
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
$$;

-- ------------------------------------------------------------
-- 7) صلاحيات التنفيذ: لا تنفيذ عام، والبوابة هي iq_me() داخل
--    كل دالة (anon بلا توكن صحيح يرجع unauthorized)
-- ------------------------------------------------------------
revoke execute on function public.iq_trivia_move(text, bigint, int, text, text, int) from public;
revoke execute on function public.iq_trivia_question_start(text, bigint, int) from public;
revoke execute on function public.iq_xo_move(text, bigint, int) from public;
revoke execute on function public.iq_domino_push(text, bigint, jsonb, text, text) from public;
revoke execute on function public.iq_game_forfeit(text, bigint) from public;
revoke execute on function public.iq_mehibes_hide(text, bigint, int) from public;
revoke execute on function public.iq_mehibes_action(text, bigint, text, int) from public;
revoke execute on function public.iq_challenge_create(text, text, text, jsonb) from public;
revoke execute on function public.iq_challenge_respond(text, bigint, boolean) from public;
revoke execute on function public.iq_challenge_cancel(text, bigint, text) from public;
revoke execute on function public.iq_trivia_finish(text, bigint) from public;
revoke execute on function public.iq_snakes_roll(text, bigint, text, int) from public;

grant execute on function public.iq_trivia_move(text, bigint, int, text, text, int) to anon, authenticated;
grant execute on function public.iq_trivia_question_start(text, bigint, int) to anon, authenticated;
grant execute on function public.iq_xo_move(text, bigint, int) to anon, authenticated;
grant execute on function public.iq_domino_push(text, bigint, jsonb, text, text) to anon, authenticated;
grant execute on function public.iq_game_forfeit(text, bigint) to anon, authenticated;
grant execute on function public.iq_mehibes_hide(text, bigint, int) to anon, authenticated;
grant execute on function public.iq_mehibes_action(text, bigint, text, int) to anon, authenticated;
grant execute on function public.iq_challenge_create(text, text, text, jsonb) to anon, authenticated;
grant execute on function public.iq_challenge_respond(text, bigint, boolean) to anon, authenticated;
grant execute on function public.iq_challenge_cancel(text, bigint, text) to anon, authenticated;
grant execute on function public.iq_trivia_finish(text, bigint) to anon, authenticated;
grant execute on function public.iq_snakes_roll(text, bigint, text, int) to anon, authenticated;


-- ============================================================
-- 8) الإغلاق الكامل للكتابة المباشرة (لاحقًا فقط — لا تنفّذه الآن)
-- ------------------------------------------------------------
-- ما دامت الكتابة المباشرة على iq_game_challenges وiq_game_moves
-- مسموحة، يستطيع مشارك متلاعب تجاوز الدوال كلها بكتابة مباشرة.
-- لكن نسخ التطبيق القديمة تعتمد عليها في إنشاء التحدي وقبوله/
-- رفضه/إلغائه/انتهائه وإنهاء الترافيا وطرق الرجوع عند فشل RPC.
-- إغلاقها قبل انتقال المستخدمين سيكسر تلك النسخ.
--
-- ترتيب الترحيل الآمن:
--  أ) نفّذ هذا الملف كاملًا أولًا؛ الدوال الجديدة متوافقة رجعيًا
--     ولا تغلق أي كتابة مباشرة في هذه الخطوة.
--  ب) انشر نسخة التطبيق التي تستعمل فقط:
--     iq_challenge_create/respond/cancel، iq_trivia_move،
--     iq_trivia_question_start، iq_trivia_finish، iq_xo_move،
--     iq_domino_push، iq_mehibes_hide/action، iq_snakes_roll،
--     وiq_game_forfeit، مع حذف كل insert/update/patch مباشر على
--     جدولي الألعاب وكل fallback عند فشل RPC.
--  ج) اختبر بحسابين كل لعبة: إنشاء، قبول، رفض، إلغاء، انتهاء،
--     حركة، انسحاب، وإعادة طلب بعد انقطاع الرد.
--  د) راقب الأخطاء وانتظر انتقال الغالبية الساحقة من المستخدمين
--     أو افرض حدًا أدنى لإصدار التطبيق.
--  هـ) عندها فقط احذف -- من بداية السطرين التاليين ونفّذهما:
--
-- revoke insert, update, delete on table public.iq_game_challenges from anon, authenticated;
-- revoke insert, update, delete on table public.iq_game_moves from anon, authenticated;
--
-- ملاحظات:
--  - تبقى القراءة (select) خاضعة لسياسات RLS الحالية؛ يجب أن تكون
--    مقيدة بالمشاركين فقط، فهذا الملف لا ينشئ سياسات قراءة جديدة.
--  - الدوال security definer ستستمر بالكتابة بعد الإغلاق.
--  - عند الحاجة للتراجع المؤقت بسبب نسخة قديمة، أعد منح الصلاحيات
--    صراحةً ثم أعد الإغلاق بعد إصلاح التطبيق، ولا تتركها مفتوحة.
-- ============================================================
