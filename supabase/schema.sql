-- AD ExamHub initial Supabase/PostgreSQL schema
-- Apply in a NEW Supabase project only after reviewing the setup guide.
create extension if not exists pgcrypto;

create type public.member_role as enum ('owner','admin','examiner','student');
create type public.exam_status as enum ('draft','published','closed');

create table public.institutions (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 2 and 160),
  slug text not null unique check (slug ~ '^[a-z0-9-]{3,60}$'),
  owner_id uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);

create table public.memberships (
  institution_id uuid not null references public.institutions(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role public.member_role not null default 'student',
  created_at timestamptz not null default now(),
  primary key (institution_id,user_id)
);

create table public.exams (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions(id) on delete cascade,
  title text not null check (length(trim(title)) between 2 and 200),
  instructions text not null default '',
  duration_minutes integer not null check (duration_minutes between 1 and 300),
  status public.exam_status not null default 'draft',
  starts_at timestamptz,
  ends_at timestamptz,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at is null or starts_at is null or ends_at > starts_at)
);

create table public.questions (
  id uuid primary key default gen_random_uuid(),
  exam_id uuid not null references public.exams(id) on delete cascade,
  position integer not null check (position > 0),
  prompt text not null check (length(trim(prompt)) > 0),
  option_a text not null,
  option_b text not null,
  option_c text not null,
  option_d text not null,
  points numeric(7,2) not null default 1 check (points > 0),
  unique (exam_id,position)
);

-- Answer keys are stored separately so student question queries cannot expose them.
create table public.answer_keys (
  question_id uuid primary key references public.questions(id) on delete cascade,
  correct_option char(1) not null check (correct_option in ('A','B','C','D'))
);

create table public.attempts (
  id uuid primary key default gen_random_uuid(),
  exam_id uuid not null references public.exams(id) on delete cascade,
  student_id uuid not null references auth.users(id) on delete cascade,
  started_at timestamptz not null default now(),
  submitted_at timestamptz,
  score numeric(9,2),
  max_score numeric(9,2),
  status text not null default 'in_progress' check (status in ('in_progress','submitted','graded')),
  created_at timestamptz not null default now()
);

create table public.answers (
  attempt_id uuid not null references public.attempts(id) on delete cascade,
  question_id uuid not null references public.questions(id) on delete cascade,
  selected_option char(1) check (selected_option in ('A','B','C','D')),
  primary key (attempt_id,question_id)
);

create index exams_institution_status_idx on public.exams(institution_id,status);
create index questions_exam_position_idx on public.questions(exam_id,position);
create index attempts_student_idx on public.attempts(student_id,created_at desc);

create or replace function public.is_institution_member(target_institution uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select exists (select 1 from public.memberships m where m.institution_id=target_institution and m.user_id=auth.uid()) $$;

create or replace function public.has_institution_role(target_institution uuid, allowed public.member_role[])
returns boolean language sql stable security definer set search_path = public
as $$ select exists (select 1 from public.memberships m where m.institution_id=target_institution and m.user_id=auth.uid() and m.role=any(allowed)) $$;

-- Automatically add an institution creator as its owner.
create or replace function public.add_institution_owner()
returns trigger language plpgsql security definer set search_path = public
as $$ begin
  insert into public.memberships(institution_id,user_id,role) values(new.id,new.owner_id,'owner');
  return new;
end $$;
create trigger institution_owner_membership after insert on public.institutions
for each row execute function public.add_institution_owner();

alter table public.institutions enable row level security;
alter table public.memberships enable row level security;
alter table public.exams enable row level security;
alter table public.questions enable row level security;
alter table public.answer_keys enable row level security;
alter table public.attempts enable row level security;
alter table public.answers enable row level security;

create policy "members can view their institutions" on public.institutions
for select to authenticated using (public.is_institution_member(id));
create policy "signed-in users can create an institution" on public.institutions
for insert to authenticated with check (owner_id=auth.uid());
create policy "owners can update their institution" on public.institutions
for update to authenticated using (public.has_institution_role(id,array['owner']::public.member_role[]))
with check (public.has_institution_role(id,array['owner']::public.member_role[]));

create policy "members can view memberships" on public.memberships
for select to authenticated using (user_id=auth.uid() or public.has_institution_role(institution_id,array['owner','admin']::public.member_role[]));
create policy "owners and admins manage memberships" on public.memberships
for all to authenticated using (public.has_institution_role(institution_id,array['owner','admin']::public.member_role[]))
with check (public.has_institution_role(institution_id,array['owner','admin']::public.member_role[]));

create policy "members can view published exams and staff can view all" on public.exams
for select to authenticated using (
  public.has_institution_role(institution_id,array['owner','admin','examiner']::public.member_role[])
  or (status='published' and public.is_institution_member(institution_id))
);
create policy "staff can create exams" on public.exams
for insert to authenticated with check (created_by=auth.uid() and public.has_institution_role(institution_id,array['owner','admin','examiner']::public.member_role[]));
create policy "staff can update exams" on public.exams
for update to authenticated using (public.has_institution_role(institution_id,array['owner','admin','examiner']::public.member_role[]))
with check (public.has_institution_role(institution_id,array['owner','admin','examiner']::public.member_role[]));
create policy "admins can delete exams" on public.exams
for delete to authenticated using (public.has_institution_role(institution_id,array['owner','admin']::public.member_role[]));

create policy "students can read questions for published exams" on public.questions
for select to authenticated using (exists (
  select 1 from public.exams e where e.id=exam_id and
  (e.status='published' and public.is_institution_member(e.institution_id)
   or public.has_institution_role(e.institution_id,array['owner','admin','examiner']::public.member_role[]))
));
create policy "staff manage questions" on public.questions
for all to authenticated using (exists (select 1 from public.exams e where e.id=exam_id and public.has_institution_role(e.institution_id,array['owner','admin','examiner']::public.member_role[])))
with check (exists (select 1 from public.exams e where e.id=exam_id and public.has_institution_role(e.institution_id,array['owner','admin','examiner']::public.member_role[])));

create policy "staff only can view answer keys" on public.answer_keys
for select to authenticated using (exists (select 1 from public.questions q join public.exams e on e.id=q.exam_id where q.id=question_id and public.has_institution_role(e.institution_id,array['owner','admin','examiner']::public.member_role[])));
create policy "staff manage answer keys" on public.answer_keys
for all to authenticated using (exists (select 1 from public.questions q join public.exams e on e.id=q.exam_id where q.id=question_id and public.has_institution_role(e.institution_id,array['owner','admin','examiner']::public.member_role[])))
with check (exists (select 1 from public.questions q join public.exams e on e.id=q.exam_id where q.id=question_id and public.has_institution_role(e.institution_id,array['owner','admin','examiner']::public.member_role[])));

create policy "students view own attempts and staff view institution attempts" on public.attempts
for select to authenticated using (student_id=auth.uid() or exists (select 1 from public.exams e where e.id=exam_id and public.has_institution_role(e.institution_id,array['owner','admin','examiner']::public.member_role[])));
create policy "students create own attempts for published exams" on public.attempts
for insert to authenticated with check (student_id=auth.uid() and exists (select 1 from public.exams e where e.id=exam_id and e.status='published' and public.is_institution_member(e.institution_id)));
create policy "students update own in-progress attempts" on public.attempts
for update to authenticated using (student_id=auth.uid() and status='in_progress') with check (student_id=auth.uid());

create policy "students manage answers in own active attempts" on public.answers
for all to authenticated using (exists (select 1 from public.attempts a where a.id=attempt_id and a.student_id=auth.uid() and a.status='in_progress'))
with check (exists (select 1 from public.attempts a where a.id=attempt_id and a.student_id=auth.uid() and a.status='in_progress'));

-- IMPORTANT: production scoring/submission must be performed by a trusted server-side
-- function or Edge Function. Never send the Supabase service-role key to a browser.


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
