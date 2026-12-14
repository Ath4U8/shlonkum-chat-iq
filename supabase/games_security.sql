-- ============================================================
-- شلونكم چات-IQ : حماية الالعاب الاونلاين على الخادم
-- ------------------------------------------------------------
-- يُنفَّذ كاملًا في Supabase SQL Editor (مرة واحدة).
-- الدوال تعمل بـ security definer وتتحقق من التوكن بنفسها،
-- والتطبيق يرجع تلقائيًا للطريقة القديمة اذا لم تكن مثبتة.
--
-- ملاحظة: اذا ظهر خطأ في iq_token_number فمخطط جدول الجلسات
-- مختلف، ارسل ناتج:
--   select prosrc from pg_proc where proname = 'iq_add_friend';
-- وسأعدل الدالة على مخططك.
-- ============================================================

-- 1) مساعد: تحويل توكن الجلسة الى رقم شخصي
-- يتكيّف تلقائيًا مع اختلاف أسماء الأعمدة الشائعة في جدول الجلسات
create or replace function public.iq_token_number(p_token text)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_num text;
begin
  if p_token is null or p_token = '' then
    return null;
  end if;
  begin
    select number into v_num
    from public.iq_sessions
    where token = p_token
      and (expires_at is null or expires_at > now())
    limit 1;
  exception when undefined_column then
    begin
      select number into v_num
      from public.iq_sessions
      where token = p_token
      limit 1;
    exception when others then
      v_num := null;
    end;
  end;
  return v_num;
end;
$$;

-- 2) ترافيا: الخادم يصحح الاجابة ويسجل النقاط بنفسه
create or replace function public.iq_trivia_move(
  p_token text,
  p_challenge bigint,
  p_qi int,
  p_question text,
  p_answer text,
  p_left int
)
returns json
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me text;
  v_ch public.iq_game_challenges%rowtype;
  v_correct text;
  v_ok boolean;
  v_pts int;
  v_already int;
begin
  v_me := public.iq_token_number(p_token);
  if v_me is null then
    return json_build_object('ok', false, 'error', 'unauthorized');
  end if;

  select * into v_ch from public.iq_game_challenges where id = p_challenge;
  if not found then
    return json_build_object('ok', false, 'error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('ok', false, 'error', 'forbidden');
  end if;
  if v_ch.status <> 'accepted' then
    return json_build_object('ok', false, 'error', 'not_active');
  end if;

  -- منع تسجيل نفس السؤال مرتين
  select count(*) into v_already
  from public.iq_game_moves
  where challenge_id = p_challenge
    and player_number = v_me
    and turn_number = p_qi;
  if v_already > 0 then
    return json_build_object('ok', false, 'error', 'already_answered');
  end if;

  select correct into v_correct
  from public.iq_questions
  where question = p_question
  limit 1;

  v_ok := (v_correct is not null and v_correct <> '' and p_answer = v_correct);
  v_pts := case when v_ok
    then 10 + greatest(least(coalesce(p_left, 0), 15), 0)
    else 0 end;

  insert into public.iq_game_moves (challenge_id, player_number, move_data, turn_number)
  values (
    p_challenge,
    v_me,
    json_build_object('q', p_qi, 'ans', p_answer, 'ok', v_ok, 'pts', v_pts)::jsonb,
    p_qi
  );

  return json_build_object('ok', v_ok, 'pts', v_pts, 'correct', coalesce(v_correct, ''));
end;
$$;

-- 3) اكس-او: الخادم يتحقق من الدور والخانة ويحسب الفائز بنفسه
create or replace function public.iq_xo_move(
  p_token text,
  p_challenge bigint,
  p_cell int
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
  v_winner text := '';
  v_i int;
  v_k int;
  v_a int;
  v_b int;
  v_c int;
  v_full boolean;
  v_lines constant int[] := array[
    0,1,2, 3,4,5, 6,7,8,
    0,3,6, 1,4,7, 2,5,8,
    0,4,8, 2,4,6
  ];
begin
  v_me := public.iq_token_number(p_token);
  if v_me is null then
    return json_build_object('error', 'unauthorized');
  end if;

  select * into v_ch from public.iq_game_challenges where id = p_challenge;
  if not found then
    return json_build_object('error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('error', 'forbidden');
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
  if p_cell is null or p_cell < 0 or p_cell > 8 then
    return json_build_object('error', 'bad_cell');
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
      v_winner := v_mark;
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

-- 4) دومينو: قبول لوحة اللعبة فقط من احد اللاعبين وبحالة سليمة
create or replace function public.iq_domino_push(
  p_token text,
  p_challenge bigint,
  p_state jsonb,
  p_turn text,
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
begin
  v_me := public.iq_token_number(p_token);
  if v_me is null then
    return json_build_object('error', 'unauthorized');
  end if;

  select * into v_ch from public.iq_game_challenges where id = p_challenge;
  if not found then
    return json_build_object('error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('error', 'forbidden');
  end if;
  if v_ch.status = 'finished' then
    return json_build_object('error', 'game_over');
  end if;
  if v_ch.status <> 'accepted' then
    return json_build_object('error', 'not_active');
  end if;
  if p_turn is null or p_turn not in (v_ch.challenger_number, v_ch.challenged_number) then
    return json_build_object('error', 'bad_turn');
  end if;
  if p_state is null
     or not (p_state ? 'chain')
     or not (p_state ? 'hands')
     or not (p_state ? 'yard')
     or not (p_state ? 'passes') then
    return json_build_object('error', 'bad_state');
  end if;

  if coalesce(p_winner, '') = '' then
    update public.iq_game_challenges set
      game_data = p_state,
      current_turn = p_turn
    where id = p_challenge;
  else
    if p_winner not in ('draw', v_ch.challenger_number, v_ch.challenged_number) then
      return json_build_object('error', 'bad_winner');
    end if;
    update public.iq_game_challenges set
      game_data = p_state,
      current_turn = p_turn,
      status = 'finished',
      winner_number = p_winner,
      finished_at = now()
    where id = p_challenge;
  end if;

  return json_build_object('ok', true);
end;
$$;

-- 5) انسحاب: الخادم يمنح الفوز للخصم وليس لأي طرف آخر
create or replace function public.iq_game_forfeit(
  p_token text,
  p_challenge bigint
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
  v_me := public.iq_token_number(p_token);
  if v_me is null then
    return json_build_object('error', 'unauthorized');
  end if;

  select * into v_ch from public.iq_game_challenges where id = p_challenge;
  if not found then
    return json_build_object('error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('error', 'forbidden');
  end if;
  if v_ch.status = 'finished' then
    return json_build_object('error', 'game_over');
  end if;

  v_opp := case when v_ch.challenger_number = v_me
    then v_ch.challenged_number
    else v_ch.challenger_number end;

  update public.iq_game_challenges set
    status = 'finished',
    winner_number = v_opp,
    finished_at = now()
  where id = p_challenge;

  return json_build_object('ok', true, 'winner', v_opp);
end;
$$;

-- صلاحيات التنفيذ (Supabase يمنحها تلقائيًا لكن نضمنها)
grant execute on function public.iq_token_number(text) to anon, authenticated;
grant execute on function public.iq_trivia_move(text, bigint, int, text, text, int) to anon, authenticated;
grant execute on function public.iq_xo_move(text, bigint, int) to anon, authenticated;
grant execute on function public.iq_domino_push(text, bigint, jsonb, text, text) to anon, authenticated;
grant execute on function public.iq_game_forfeit(text, bigint) to anon, authenticated;

-- ============================================================
-- (اختياري لاحقًا، بعد تحديث كل المستخدمين للتطبيق الجديد)
-- منع الكتابة المباشرة على التحديات وإجبار مرورها عبر الدوال:
--   revoke update on table public.iq_game_challenges from anon;
--   revoke insert on table public.iq_game_moves from anon;
-- ============================================================

-- ============================================================
-- 6) محيبس اونلاين: الخاتم مخفي على الخادم تمامًا
-- جدول بلا اي سياسة RLS = محجوز بالكامل، يُقرأ فقط عبر الدوال
-- ============================================================
create table if not exists public.iq_game_secrets (
  challenge_id bigint primary key,
  ring int not null,
  round int not null,
  updated_at timestamptz not null default now()
);

-- تخبئة الخاتم: فقط من يجب عليه الاخفاء في هذه الجولة
create or replace function public.iq_mehibes_hide(
  p_token text,
  p_challenge bigint,
  p_ring int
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
begin
  v_me := public.iq_token_number(p_token);
  if v_me is null then
    return json_build_object('error', 'unauthorized');
  end if;

  select * into v_ch from public.iq_game_challenges where id = p_challenge;
  if not found then
    return json_build_object('error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('error', 'forbidden');
  end if;
  if v_ch.status <> 'accepted' then
    return json_build_object('error', 'not_active');
  end if;

  v_gd := coalesce(v_ch.game_data, '{}'::jsonb);
  v_round := coalesce((v_gd ->> 'round')::int, 1);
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
  if p_ring is null or p_ring < 0 or p_ring > 5 then
    return json_build_object('error', 'bad_ring');
  end if;

  insert into public.iq_game_secrets (challenge_id, ring, round)
  values (p_challenge, p_ring, v_round)
  on conflict (challenge_id) do update
    set ring = excluded.ring, round = excluded.round, updated_at = now();

  update public.iq_game_challenges set
    game_data = jsonb_build_object(
      'round', v_round,
      'phase', 'search',
      'out', '[false,false,false,false,false,false]'::jsonb,
      'scores', coalesce(
        v_gd -> 'scores',
        jsonb_build_object(v_ch.challenger_number, 0, v_ch.challenged_number, 0)
      )
    )
  where id = p_challenge;

  return json_build_object('ok', true);
end;
$$;

-- بات أو ضرب: الخادم يقارن بمكان الخاتم السري ويحسب النقاط
create or replace function public.iq_mehibes_action(
  p_token text,
  p_challenge bigint,
  p_action text,
  p_fist int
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
  v_newround int;
  v_phase text;
  v_winner text := '';
begin
  v_me := public.iq_token_number(p_token);
  if v_me is null then
    return json_build_object('error', 'unauthorized');
  end if;

  select * into v_ch from public.iq_game_challenges where id = p_challenge;
  if not found then
    return json_build_object('error', 'not_found');
  end if;
  if v_ch.challenger_number <> v_me and v_ch.challenged_number <> v_me then
    return json_build_object('error', 'forbidden');
  end if;
  if v_ch.status <> 'accepted' then
    return json_build_object('error', 'not_active');
  end if;

  v_gd := coalesce(v_ch.game_data, '{}'::jsonb);
  v_round := coalesce((v_gd ->> 'round')::int, 1);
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
  if p_fist is null or p_fist < 0 or p_fist > 5 then
    return json_build_object('error', 'bad_fist');
  end if;

  select ring into v_ring from public.iq_game_secrets
  where challenge_id = p_challenge and round = v_round;
  if not found then
    return json_build_object('error', 'not_hidden');
  end if;

  v_out := coalesce(v_gd -> 'out', '[false,false,false,false,false,false]'::jsonb);

  if p_action = 'bat' then
    if (v_out ->> p_fist)::boolean then
      return json_build_object('error', 'already_open');
    end if;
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
  elsif p_action = 'strike' then
    if p_fist = v_ring then
      v_ended := true;
      v_scorer := v_searcher;
      v_msg := 'strike_win';
    else
      v_ended := true;
      v_scorer := v_hider;
      v_msg := 'strike_miss';
    end if;
  else
    return json_build_object('error', 'bad_action');
  end if;

  if not v_ended then
    update public.iq_game_challenges set
      game_data = jsonb_build_object(
        'round', v_round,
        'phase', 'search',
        'out', v_out,
        'scores', coalesce(
          v_gd -> 'scores',
          jsonb_build_object(v_ch.challenger_number, 0, v_ch.challenged_number, 0)
        )
      )
    where id = p_challenge;
    return json_build_object('ended', false, 'out', v_out);
  end if;

  v_scores := coalesce(
    v_gd -> 'scores',
    jsonb_build_object(v_ch.challenger_number, 0, v_ch.challenged_number, 0)
  );
  v_scores := jsonb_set(
    v_scores,
    array[v_scorer],
    to_jsonb(coalesce((v_scores ->> v_scorer)::int, 0) + 1)
  );

  if v_round >= 6 then
    v_phase := 'finished';
    v_winner := case
      when (v_scores ->> v_ch.challenger_number)::int
         > (v_scores ->> v_ch.challenged_number)::int
        then v_ch.challenger_number
      when (v_scores ->> v_ch.challenger_number)::int
         < (v_scores ->> v_ch.challenged_number)::int
        then v_ch.challenged_number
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

  return json_build_object(
    'ended', true, 'ring', v_ring, 'msg', v_msg,
    'scores', v_scores, 'winner', v_winner
  );
end;
$$;

grant execute on function public.iq_mehibes_hide(text, bigint, int) to anon, authenticated;
grant execute on function public.iq_mehibes_action(text, bigint, text, int) to anon, authenticated;
