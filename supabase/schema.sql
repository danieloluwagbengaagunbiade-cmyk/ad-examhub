-- TIMELESS PREP shared CBT database
-- Run this whole file once in Supabase SQL Editor for the friend's project.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  registration_number text,
  role text not null default 'student' check (role in ('student','admin')),
  created_at timestamptz not null default now()
);

create table if not exists public.exams (
  id uuid primary key default gen_random_uuid(),
  board text not null check (board in ('JAMB','WAEC','NECO')),
  category text not null check (category in ('Science','Art','Commercial')),
  subject text not null,
  title text not null,
  duration_minutes integer not null default 30 check (duration_minutes between 1 and 240),
  published boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.questions (
  id uuid primary key default gen_random_uuid(),
  exam_id uuid not null references public.exams(id) on delete cascade,
  question_text text not null,
  options jsonb not null check (jsonb_typeof(options)='array' and jsonb_array_length(options)=4),
  correct_index smallint not null check (correct_index between 0 and 3),
  explanation text not null default '',
  position integer not null default 1,
  created_at timestamptz not null default now()
);

create table if not exists public.attempts (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  exam_id uuid not null references public.exams(id) on delete restrict,
  started_at timestamptz not null default now(),
  submitted_at timestamptz,
  score integer,
  total_questions integer,
  unique (id, student_id)
);

create table if not exists public.attempt_answers (
  id uuid primary key default gen_random_uuid(),
  attempt_id uuid not null references public.attempts(id) on delete cascade,
  question_id uuid not null references public.questions(id) on delete restrict,
  selected_index smallint check (selected_index between 0 and 3),
  is_correct boolean not null default false,
  unique (attempt_id, question_id)
);

create index if not exists exams_catalog_idx on public.exams(board, category, subject, published);
create index if not exists questions_exam_order_idx on public.questions(exam_id, position);
create index if not exists attempts_student_date_idx on public.attempts(student_id, started_at desc);

alter table public.profiles enable row level security;
alter table public.exams enable row level security;
alter table public.questions enable row level security;
alter table public.attempts enable row level security;
alter table public.attempt_answers enable row level security;

create or replace function public.is_timeless_admin()
returns boolean language sql stable security definer
set search_path = public
as $$ select exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin'); $$;

drop policy if exists "profile read own or admin" on public.profiles;
create policy "profile read own or admin" on public.profiles for select to authenticated
using (id = auth.uid() or public.is_timeless_admin());
drop policy if exists "profile update own non role" on public.profiles;
create policy "profile update own non role" on public.profiles for update to authenticated
using (id = auth.uid()) with check (id = auth.uid() and role = 'student');
drop policy if exists "admin manage profiles" on public.profiles;
create policy "admin manage profiles" on public.profiles for all to authenticated
using (public.is_timeless_admin()) with check (public.is_timeless_admin());

drop policy if exists "students see published exams" on public.exams;
create policy "students see published exams" on public.exams for select to authenticated
using (published = true or public.is_timeless_admin());
drop policy if exists "admins manage exams" on public.exams;
create policy "admins manage exams" on public.exams for all to authenticated
using (public.is_timeless_admin()) with check (public.is_timeless_admin());

drop policy if exists "admins manage questions" on public.questions;
create policy "admins manage questions" on public.questions for all to authenticated
using (public.is_timeless_admin()) with check (public.is_timeless_admin());

drop policy if exists "students read own attempts" on public.attempts;
create policy "students read own attempts" on public.attempts for select to authenticated
using (student_id = auth.uid() or public.is_timeless_admin());
drop policy if exists "students create own attempts" on public.attempts;
create policy "students create own attempts" on public.attempts for insert to authenticated
with check (student_id = auth.uid());
drop policy if exists "admins read attempts" on public.attempts;
create policy "admins read attempts" on public.attempts for all to authenticated
using (public.is_timeless_admin()) with check (public.is_timeless_admin());

drop policy if exists "students read own answers" on public.attempt_answers;
create policy "students read own answers" on public.attempt_answers for select to authenticated
using (exists (select 1 from public.attempts a where a.id = attempt_id and (a.student_id = auth.uid() or public.is_timeless_admin())));
drop policy if exists "admins manage answers" on public.attempt_answers;
create policy "admins manage answers" on public.attempt_answers for all to authenticated
using (public.is_timeless_admin()) with check (public.is_timeless_admin());

-- Safe student-facing question view: correct answers are never sent to the browser.
create or replace view public.student_questions
with (security_invoker = false) as
select q.id, q.exam_id, q.question_text, q.options, q.position
from public.questions q
join public.exams e on e.id = q.exam_id
where e.published = true;

-- Create a profile automatically whenever a student registers.
create or replace function public.handle_new_timeless_user()
returns trigger language plpgsql security definer
set search_path = public
as $$
begin
  insert into public.profiles(id, full_name, registration_number, role)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name',''),
    nullif(new.raw_user_meta_data->>'registration_number',''),
    'student'
  ) on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_timeless on auth.users;
create trigger on_auth_user_created_timeless
after insert on auth.users
for each row execute procedure public.handle_new_timeless_user();

-- The admin account must be promoted manually after that person registers.
-- Replace the email below with the friend's actual account email, then run:
-- update public.profiles p set role='admin'
-- from auth.users u where p.id=u.id and u.email='friend@example.com';
