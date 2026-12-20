-- TIMELESS PREP secure server-side marking upgrade
create or replace function public.submit_timeless_attempt(p_exam_id uuid, p_answers jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_attempt uuid;
  v_total integer;
  v_score integer := 0;
  v_item jsonb;
  v_qid uuid;
  v_selected smallint;
  v_correct smallint;
begin
  if v_user is null then
    raise exception 'You must be signed in to submit an exam.';
  end if;
  if not exists (select 1 from public.exams where id=p_exam_id and published=true) then
    raise exception 'This exam is not available.';
  end if;
  select count(*) into v_total from public.questions where exam_id=p_exam_id;
  if v_total = 0 then raise exception 'This exam has no questions yet.'; end if;
  insert into public.attempts(student_id, exam_id, total_questions)
  values (v_user, p_exam_id, v_total) returning id into v_attempt;

  for v_item in select value from jsonb_array_elements(coalesce(p_answers,'[]'::jsonb))
  loop
    v_qid := (v_item->>'question_id')::uuid;
    v_selected := nullif(v_item->>'selected_index','')::smallint;
    select correct_index into v_correct
    from public.questions where id=v_qid and exam_id=p_exam_id;
    if not found then raise exception 'An answer does not belong to this exam.'; end if;
    if v_selected is not null and v_selected=v_correct then v_score := v_score + 1; end if;
    insert into public.attempt_answers(attempt_id, question_id, selected_index, is_correct)
    values (v_attempt, v_qid, v_selected, v_selected is not null and v_selected=v_correct);
  end loop;

  update public.attempts
  set score=v_score, submitted_at=now()
  where id=v_attempt;
  return jsonb_build_object('attempt_id',v_attempt,'score',v_score,'total_questions',v_total);
end;
$$;
grant execute on function public.submit_timeless_attempt(uuid,jsonb) to authenticated;
