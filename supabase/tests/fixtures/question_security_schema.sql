-- Minimal PostgreSQL fixture matching the production objects touched by
-- 20261205220000_secure_student_question_delivery.sql.
-- This is a disposable CI database only; it contains synthetic records.

create role anon nologin;
create role authenticated nologin;

create schema auth;
create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;
grant usage on schema auth to anon, authenticated;
grant execute on function auth.uid() to anon, authenticated;

create table public.profiles (
  id uuid primary key,
  role text not null
);

create or replace function public.is_teacher_or_above()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('teacher', 'institute_admin', 'platform_admin')
  );
$$;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'platform_admin'
  );
$$;
grant execute on function public.is_teacher_or_above() to anon, authenticated;
grant execute on function public.is_admin() to anon, authenticated;

create table public.questions (
  id uuid primary key,
  subject_id uuid not null,
  topic_id uuid,
  question_type text not null,
  question_text text not null,
  options jsonb,
  correct_index integer,
  explanation text,
  year integer,
  difficulty text not null default 'medium',
  medium text,
  marks integer not null default 1,
  source text,
  syllabus_version_id uuid,
  competency_id uuid,
  competency_level_id uuid,
  subtopic_id uuid,
  learning_outcome_id uuid,
  estimated_time_seconds integer,
  paper_number integer,
  section text,
  tags text[] not null default '{}',
  review_status text not null,
  licensing_status text not null
);

create table public.question_attempts (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null,
  question_id uuid not null,
  selected_index integer,
  is_correct boolean,
  attempted_at timestamptz not null default now(),
  time_taken_seconds integer
);

create table public.courses (
  id uuid primary key,
  published boolean not null default false
);
create table public.modules (
  id uuid primary key,
  course_id uuid not null references public.courses(id)
);
create table public.quizzes (
  id uuid primary key,
  module_id uuid not null references public.modules(id),
  passing_score integer not null default 70
);
create table public.quiz_questions (
  id uuid primary key,
  quiz_id uuid not null references public.quizzes(id),
  question text not null,
  options jsonb not null,
  correct_index integer not null,
  position integer not null default 0
);
create table public.quiz_attempts (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null,
  quiz_id uuid not null references public.quizzes(id),
  score integer not null,
  passed boolean not null,
  answers jsonb not null,
  attempted_at timestamptz not null default now()
);
create table public.enrollments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null,
  course_id uuid not null references public.courses(id)
);

create table public.mock_exams (
  id uuid primary key,
  subject_id uuid not null,
  duration_minutes integer not null default 30
);
create table public.mock_exam_questions (
  mock_exam_id uuid not null references public.mock_exams(id),
  question_id uuid not null references public.questions(id),
  position integer not null default 0,
  primary key (mock_exam_id, question_id)
);
create table public.mock_exam_attempts (
  id uuid primary key default gen_random_uuid(),
  mock_exam_id uuid not null references public.mock_exams(id),
  student_id uuid not null,
  started_at timestamptz not null default now(),
  submitted_at timestamptz,
  score integer,
  total_questions integer not null,
  correct_count integer,
  time_taken_seconds integer
);
create table public.mock_exam_answers (
  attempt_id uuid not null references public.mock_exam_attempts(id) on delete cascade,
  question_id uuid not null references public.questions(id) on delete cascade,
  selected_index integer,
  is_correct boolean,
  primary key (attempt_id, question_id)
);
create table public.syllabus_topics (
  id uuid primary key,
  title text not null
);

alter table public.questions enable row level security;
alter table public.question_attempts enable row level security;
alter table public.courses enable row level security;
alter table public.modules enable row level security;
alter table public.quizzes enable row level security;
alter table public.quiz_questions enable row level security;
alter table public.quiz_attempts enable row level security;
alter table public.enrollments enable row level security;
alter table public.mock_exams enable row level security;
alter table public.mock_exam_questions enable row level security;
alter table public.mock_exam_attempts enable row level security;
alter table public.mock_exam_answers enable row level security;

create policy "Anyone can view questions"
  on public.questions for select to public using (true);
create policy "Staff manage questions"
  on public.questions for all to public
  using (public.is_teacher_or_above())
  with check (public.is_teacher_or_above());

create policy "Admins manage questions"
  on public.quiz_questions for all to public
  using (public.is_admin())
  with check (public.is_admin());
create policy "View questions of visible quizzes"
  on public.quiz_questions for select to public
  using (
    exists (
      select 1
      from public.quizzes q
      join public.modules m on m.id = q.module_id
      join public.courses c on c.id = m.course_id
      where q.id = quiz_questions.quiz_id
        and (c.published = true or public.is_admin())
    )
  );

create policy "Students create verified own attempts"
  on public.question_attempts for insert to authenticated
  with check (
    student_id = auth.uid()
    and exists (
      select 1 from public.questions q
      where q.id = question_attempts.question_id
        and question_attempts.selected_index is not null
        and question_attempts.selected_index >= 0
        and question_attempts.is_correct =
          (question_attempts.selected_index = q.correct_index)
    )
  );
create policy "Students view own attempts"
  on public.question_attempts for select to public
  using (student_id = auth.uid() or public.is_teacher_or_above());

create policy "Students create own attempts"
  on public.quiz_attempts for insert to public
  with check (student_id = auth.uid());
create policy "Students view own quiz attempts"
  on public.quiz_attempts for select to public
  using (student_id = auth.uid() or public.is_admin());

create policy "Students create verified own attempts"
  on public.mock_exam_attempts for insert to authenticated
  with check (
    student_id = auth.uid()
    and exists (
      select 1 from public.mock_exams me
      where me.id = mock_exam_attempts.mock_exam_id
        and mock_exam_attempts.total_questions = (
          select count(*)::integer from public.mock_exam_questions meq
          where meq.mock_exam_id = me.id
        )
        and mock_exam_attempts.total_questions > 0
    )
  );
create policy "Students view own attempts"
  on public.mock_exam_attempts for select to public
  using (student_id = auth.uid() or public.is_teacher_or_above());

create policy "Students insert answers for own exam questions"
  on public.mock_exam_answers for insert to authenticated
  with check (
    exists (
      select 1
      from public.mock_exam_attempts a
      join public.mock_exam_questions meq
        on meq.mock_exam_id = a.mock_exam_id
       and meq.question_id = mock_exam_answers.question_id
      where a.id = mock_exam_answers.attempt_id
        and a.student_id = auth.uid()
        and a.submitted_at is null
    )
  );
create policy "Students view own answers"
  on public.mock_exam_answers for select to public
  using (
    exists (
      select 1 from public.mock_exam_attempts a
      where a.id = mock_exam_answers.attempt_id
        and (a.student_id = auth.uid() or public.is_teacher_or_above())
    )
  );

create policy "Anyone can view mock exam questions"
  on public.mock_exam_questions for select to public using (true);

grant usage on schema public to anon, authenticated;
grant select on public.questions, public.quiz_questions to public;
grant select on public.profiles, public.courses, public.modules, public.quizzes,
  public.enrollments, public.mock_exams, public.mock_exam_questions,
  public.mock_exam_attempts, public.mock_exam_answers, public.syllabus_topics
  to authenticated;
grant insert on public.question_attempts, public.quiz_attempts,
  public.mock_exam_attempts, public.mock_exam_answers to authenticated;

insert into public.profiles(id, role) values
  ('00000000-0000-0000-0000-000000000001', 'student'),
  ('00000000-0000-0000-0000-000000000002', 'teacher');

insert into public.questions(
  id, subject_id, topic_id, question_type, question_text, options,
  correct_index, explanation, difficulty, marks, review_status, licensing_status
) values
  ('10000000-0000-0000-0000-000000000001',
   '20000000-0000-0000-0000-000000000001',
   '30000000-0000-0000-0000-000000000001',
   'mcq', 'Published licensed question', '["A","B"]', 1,
   'Because B is correct.', 'medium', 1, 'published', 'owned'),
  ('10000000-0000-0000-0000-000000000002',
   '20000000-0000-0000-0000-000000000001',
   '30000000-0000-0000-0000-000000000001',
   'mcq', 'Draft question', '["A","B"]', 0,
   null, 'medium', 1, 'draft', 'unknown'),
  ('10000000-0000-0000-0000-000000000003',
   '20000000-0000-0000-0000-000000000001',
   '30000000-0000-0000-0000-000000000001',
   'mcq', 'Restricted question', '["A","B"]', 0,
   null, 'medium', 1, 'published', 'restricted');

insert into public.courses(id, published)
values ('40000000-0000-0000-0000-000000000001', true);
insert into public.modules(id, course_id)
values ('50000000-0000-0000-0000-000000000001',
        '40000000-0000-0000-0000-000000000001');
insert into public.quizzes(id, module_id, passing_score)
values ('60000000-0000-0000-0000-000000000001',
        '50000000-0000-0000-0000-000000000001', 70);
insert into public.quiz_questions(id, quiz_id, question, options, correct_index, position)
values ('70000000-0000-0000-0000-000000000001',
        '60000000-0000-0000-0000-000000000001',
        'Course quiz prompt', '["No","Yes"]', 1, 0);
insert into public.enrollments(student_id, course_id)
values ('00000000-0000-0000-0000-000000000001',
        '40000000-0000-0000-0000-000000000001');

insert into public.mock_exams(id, subject_id, duration_minutes) values
  ('80000000-0000-0000-0000-000000000001',
   '20000000-0000-0000-0000-000000000001', 30),
  ('80000000-0000-0000-0000-000000000002',
   '20000000-0000-0000-0000-000000000001', 30);
insert into public.mock_exam_questions(mock_exam_id, question_id, position) values
  ('80000000-0000-0000-0000-000000000001',
   '10000000-0000-0000-0000-000000000001', 0),
  ('80000000-0000-0000-0000-000000000002',
   '10000000-0000-0000-0000-000000000001', 0),
  ('80000000-0000-0000-0000-000000000002',
   '10000000-0000-0000-0000-000000000002', 1);

insert into public.syllabus_topics(id, title)
values ('30000000-0000-0000-0000-000000000001', 'Test topic');
