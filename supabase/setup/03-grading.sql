-- Guardrails: student clients must not be able to forge scores or submission state.
drop policy if exists "students update own in-progress attempts" on public.attempts;

create or replace function public.guard_attempt_insert()
returns trigger language plpgsql
as $$ begin
  if auth.uid() is not null then
    if new.student_id <> auth.uid() then
      raise exception 'An attempt can only be created for the signed-in student';
    end if;
    new.started_at := now();
    new.submitted_at := null;
    new.score := null;
    new.max_score := null;
    new.status := 'in_progress';
  end if;
  return new;
end $$;
create trigger attempts_guard_insert before insert on public.attempts
for each row execute function public.guard_attempt_insert();

create or replace function public.guard_institution_owner()
returns trigger language plpgsql
as $$ begin
  if new.owner_id <> old.owner_id then
    raise exception 'Institution ownership cannot be changed through this table';
  end if;
  return new;
end $$;
create trigger institutions_guard_owner before update on public.institutions
for each row execute function public.guard_institution_owner();

-- Answers are tied to questions belonging to the same exam as their attempt.
create or replace function public.guard_answer_question_exam()
returns trigger language plpgsql
as $$ declare attempt_exam uuid; question_exam uuid;
begin
  select exam_id into attempt_exam from public.attempts where id=new.attempt_id;
  select exam_id into question_exam from public.questions where id=new.question_id;
  if attempt_exam is null or question_exam is null or attempt_exam <> question_exam then
    raise exception 'Answer question must belong to the attempt exam';
  end if;
  return new;
end $$;
create trigger answers_guard_exam before insert or update on public.answers
for each row execute function public.guard_answer_question_exam();

-- Keep score writes on a trusted backend (Edge Function/service role), not in browser clients.


-- Atomic server-side grading. Call only from a trusted Edge Function using service_role.
create or replace function public.submit_exam_attempt(
  p_attempt_id uuid,
  p_student_id uuid,
  p_answers jsonb
) returns table (attempt_id uuid, score numeric, max_score numeric, percentage numeric)
language plpgsql security definer set search_path = public
as $$
declare
  v_exam_id uuid;
  v_started_at timestamptz;
  v_duration integer;
  v_status text;
  v_score numeric(9,2);
  v_max numeric(9,2);
begin
  if jsonb_typeof(p_answers) is distinct from 'array' then
    raise exception 'Answers must be a JSON array';
  end if;
  select a.exam_id,a.started_at,a.status,e.duration_minutes
    into v_exam_id,v_started_at,v_status,v_duration
  from public.attempts a join public.exams e on e.id=a.exam_id
  where a.id=p_attempt_id and a.student_id=p_student_id
  for update of a;
  if not found then raise exception 'Attempt not found'; end if;
  if v_status <> 'in_progress' then raise exception 'Attempt has already been submitted'; end if;
  if now() > v_started_at + make_interval(mins => v_duration) + interval '30 seconds' then
    raise exception 'Exam time has expired';
  end if;
  if exists (
    select 1 from jsonb_array_elements(p_answers) x
    where coalesce(x->>'question_id','') = '' or coalesce(x->>'selected_option','') not in ('A','B','C','D')
  ) then raise exception 'Invalid answer item'; end if;
  if exists (
    select 1 from jsonb_array_elements(p_answers) x
    left join public.questions q on q.id=(x->>'question_id')::uuid
    where q.id is null or q.exam_id <> v_exam_id
  ) then raise exception 'An answer references a question outside this exam'; end if;
  if (select count(*) from jsonb_array_elements(p_answers)) <>
     (select count(distinct x->>'question_id') from jsonb_array_elements(p_answers) x) then
    raise exception 'Duplicate question answers are not allowed';
  end if;
  delete from public.answers where public.answers.attempt_id=p_attempt_id;
  insert into public.answers(attempt_id,question_id,selected_option)
  select p_attempt_id,(x->>'question_id')::uuid,(x->>'selected_option')::char(1)
  from jsonb_array_elements(p_answers) x;
  select coalesce(sum(q.points) filter (where ak.correct_option=a.selected_option),0),
         coalesce(sum(q.points),0)
    into v_score,v_max
  from public.questions q
  left join public.answer_keys ak on ak.question_id=q.id
  left join public.answers a on a.question_id=q.id and a.attempt_id=p_attempt_id
  where q.exam_id=v_exam_id;
  update public.attempts set submitted_at=now(),score=v_score,max_score=v_max,status='graded'
  where id=p_attempt_id;
  return query select p_attempt_id,v_score,v_max,
    case when v_max=0 then 0 else round(v_score*100/v_max,2) end;
end;
$$;
revoke all on function public.submit_exam_attempt(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.submit_exam_attempt(uuid,uuid,jsonb) to service_role;
