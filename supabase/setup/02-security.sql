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
