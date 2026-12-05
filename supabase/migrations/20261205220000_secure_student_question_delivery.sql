-- Keep answer keys on the server. Student-facing views expose prompt content only;
-- grading and post-submission review happen through authenticated RPCs.

-- The base question tables remain available to authorized staff, but not students.
drop policy if exists "Anyone can view questions" on public.questions;
drop policy if exists "View questions of visible quizzes" on public.quiz_questions;
drop policy if exists "Students create verified own attempts" on public.question_attempts;
drop policy if exists "Students create own attempts" on public.quiz_attempts;

-- The policy needs to inspect question metadata even though student RLS
-- deliberately hides the base question table. This helper returns only a boolean.
create or replace function public.mock_exam_is_student_ready(p_mock_exam_id uuid)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog
as $function$
  select exists (
    select 1
    from public.mock_exams me
    where me.id = p_mock_exam_id
      and exists (
        select 1 from public.mock_exam_questions meq
        where meq.mock_exam_id = me.id
      )
      and not exists (
        select 1
        from public.mock_exam_questions meq
        join public.questions q on q.id = meq.question_id
        where meq.mock_exam_id = me.id
          and (
            q.review_status is distinct from 'published'
            or q.licensing_status not in ('owned', 'licensed', 'public_domain')
            or q.question_type not in ('mcq', 'true_false')
            or case
              when jsonb_typeof(q.options) = 'array' then
                q.correct_index is null
                or q.correct_index < 0
                or q.correct_index >= jsonb_array_length(q.options)
              else true
            end
          )
      )
  );
$function$;

revoke all on function public.mock_exam_is_student_ready(uuid) from public, anon;
grant execute on function public.mock_exam_is_student_ready(uuid) to authenticated;

-- A direct mock-exam attempt insert must enforce the same publication and
-- distribution checks as the server action; RLS cannot trust the client UI.
drop policy if exists "Students create verified own attempts" on public.mock_exam_attempts;
create policy "Students create verified own attempts"
  on public.mock_exam_attempts
  for insert
  to authenticated
  with check (
    student_id = (select auth.uid())
    and exists (
      select 1
      from public.mock_exams me
      where me.id = mock_exam_attempts.mock_exam_id
        and mock_exam_attempts.total_questions = (
          select count(*)::integer
          from public.mock_exam_questions meq
          where meq.mock_exam_id = me.id
        )
        and mock_exam_attempts.total_questions > 0
        and public.mock_exam_is_student_ready(me.id)
    )
  );

-- Attempts must be created by the grading RPCs. Otherwise a student could probe
-- the old RLS correctness predicate or submit fabricated quiz scores directly.
revoke insert on public.question_attempts from public, anon, authenticated;
revoke insert on public.quiz_attempts from public, anon, authenticated;

drop policy if exists "Staff can view quiz question answer keys" on public.quiz_questions;
create policy "Staff can view quiz question answer keys"
  on public.quiz_questions
  for select
  to authenticated
  using ((select public.is_teacher_or_above()));

revoke select on public.questions from public, anon;
grant select on public.questions to authenticated;

revoke select on public.quiz_questions from public, anon;
grant select on public.quiz_questions to authenticated;

-- A view is the only direct question-content surface available to students.
-- Do not add answer-key, model-answer, explanation, or review metadata here.
create or replace view public.student_mcq_questions
with (security_barrier = true)
as
select
  q.id,
  q.subject_id,
  q.topic_id,
  q.question_type,
  q.question_text,
  q.options,
  q.year,
  q.difficulty,
  q.medium,
  q.marks,
  q.source,
  q.syllabus_version_id,
  q.competency_id,
  q.competency_level_id,
  q.subtopic_id,
  q.learning_outcome_id,
  q.estimated_time_seconds,
  q.paper_number,
  q.section,
  q.tags
from public.questions q
where q.review_status = 'published'
  and q.licensing_status in ('owned', 'licensed', 'public_domain')
  and q.question_type in ('mcq', 'true_false')
  and case
    when jsonb_typeof(q.options) = 'array' then
      q.correct_index is not null
      and q.correct_index >= 0
      and q.correct_index < jsonb_array_length(q.options)
    else false
  end;

revoke all on public.student_mcq_questions from public, anon;
grant select on public.student_mcq_questions to authenticated;

create or replace view public.student_quiz_questions
with (security_barrier = true)
as
select
  qq.id,
  qq.quiz_id,
  qq.question,
  qq.options,
  qq.position
from public.quiz_questions qq
join public.quizzes q on q.id = qq.quiz_id
join public.modules m on m.id = q.module_id
join public.courses c on c.id = m.course_id
where c.published = true;

revoke all on public.student_quiz_questions from public, anon;
grant select on public.student_quiz_questions to authenticated;

-- Server-side practice grading. The caller receives feedback only after submitting
-- one answer; the answer key is never part of the student question payload.
create or replace function public.submit_practice_answer(
  p_question_id uuid,
  p_subject_id uuid,
  p_selected_index integer
)
returns table (
  is_correct boolean,
  correct_index integer,
  explanation text,
  topic_id uuid,
  learning_outcome_id uuid
)
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_user uuid := auth.uid();
  v_question public.questions%rowtype;
  v_recent_attempts integer;
begin
  if v_user is null then
    raise exception 'Not authenticated';
  end if;

  if p_question_id is null or p_subject_id is null
     or p_selected_index is null or p_selected_index < 0 then
    raise exception 'Invalid answer selection';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));

  select count(*)::integer
    into v_recent_attempts
  from public.question_attempts qa
  where qa.student_id = v_user
    and qa.attempted_at > now() - interval '1 hour';

  if v_recent_attempts >= 120 then
    raise exception 'Practice attempt limit reached. Try again later.';
  end if;

  select q.*
    into v_question
  from public.questions q
  where q.id = p_question_id
    and q.subject_id = p_subject_id
    and q.review_status = 'published'
    and q.licensing_status in ('owned', 'licensed', 'public_domain')
    and q.question_type in ('mcq', 'true_false');

  if not found then
    raise exception 'Question is not available for practice';
  end if;

  if jsonb_typeof(v_question.options) is distinct from 'array' then
    raise exception 'Question is not configured for practice';
  end if;

  if v_question.correct_index is null
     or v_question.correct_index < 0
     or v_question.correct_index >= jsonb_array_length(v_question.options)
     or p_selected_index >= jsonb_array_length(v_question.options) then
    raise exception 'Question is not configured for practice';
  end if;

  insert into public.question_attempts (
    student_id, question_id, selected_index, is_correct
  )
  values (
    v_user,
    v_question.id,
    p_selected_index,
    p_selected_index = v_question.correct_index
  );

  return query
  select
    p_selected_index = v_question.correct_index,
    v_question.correct_index,
    v_question.explanation,
    v_question.topic_id,
    v_question.learning_outcome_id;
end;
$$;

revoke all on function public.submit_practice_answer(uuid, uuid, integer) from public, anon;
grant execute on function public.submit_practice_answer(uuid, uuid, integer) to authenticated;

-- Course quiz grading stays server-side and validates the course enrollment,
-- quiz ownership, question count, and every selected option.
create or replace function public.submit_course_quiz_attempt(
  p_quiz_id uuid,
  p_course_id uuid,
  p_answers jsonb
)
returns table (score integer, passed boolean)
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_user uuid := auth.uid();
  v_passing_score integer;
  v_question_count integer;
  v_recent_attempts integer;
  v_index integer := 0;
  v_correct integer := 0;
  v_selected integer;
  v_value jsonb;
  v_question record;
  v_normalized jsonb := '[]'::jsonb;
  v_score integer;
begin
  if v_user is null then
    raise exception 'Not authenticated';
  end if;

  if p_quiz_id is null or p_course_id is null
     or p_answers is null
     or jsonb_typeof(p_answers) is distinct from 'array' then
    raise exception 'Invalid quiz submission';
  end if;

  if jsonb_array_length(p_answers) > 100 then
    raise exception 'Invalid quiz submission';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 1));

  select count(*)::integer
    into v_recent_attempts
  from public.quiz_attempts qa
  where qa.student_id = v_user
    and qa.attempted_at > now() - interval '1 hour';

  if v_recent_attempts >= 30 then
    raise exception 'Quiz attempt limit reached. Try again later.';
  end if;

  select q.passing_score
    into v_passing_score
  from public.quizzes q
  join public.modules m on m.id = q.module_id
  join public.courses c on c.id = m.course_id
  where q.id = p_quiz_id
    and c.id = p_course_id
    and c.published = true;

  if not found then
    raise exception 'Quiz not found';
  end if;

  if not exists (
    select 1 from public.enrollments e
    where e.course_id = p_course_id and e.student_id = v_user
  ) then
    raise exception 'Course enrollment required';
  end if;

  select count(*)::integer
    into v_question_count
  from public.quiz_questions qq
  where qq.quiz_id = p_quiz_id;

  if v_question_count = 0 or jsonb_array_length(p_answers) <> v_question_count then
    raise exception 'Answer count does not match quiz';
  end if;

  for v_question in
    select qq.id, qq.options, qq.correct_index
    from public.quiz_questions qq
    where qq.quiz_id = p_quiz_id
    order by qq.position, qq.id
  loop
    if jsonb_typeof(v_question.options) is distinct from 'array' then
      raise exception 'Quiz question is not configured for automatic grading';
    end if;

    if v_question.correct_index is null
       or v_question.correct_index < 0
       or v_question.correct_index >= jsonb_array_length(v_question.options) then
      raise exception 'Quiz question is not configured for automatic grading';
    end if;

    v_value := p_answers -> v_index;
    v_selected := null;

    if v_value is not null and jsonb_typeof(v_value) <> 'null' then
      if jsonb_typeof(v_value) <> 'number' then
        raise exception 'Invalid answer selection';
      end if;
      if (v_value #>> '{}')::numeric <> trunc((v_value #>> '{}')::numeric) then
        raise exception 'Invalid answer selection';
      end if;
      v_selected := (v_value #>> '{}')::integer;
      if v_selected < 0 or v_selected >= jsonb_array_length(v_question.options) then
        raise exception 'Invalid answer selection';
      end if;
      if v_selected = v_question.correct_index then
        v_correct := v_correct + 1;
      end if;
    end if;

    v_normalized := v_normalized || jsonb_build_array(v_selected);
    v_index := v_index + 1;
  end loop;

  v_score := round((v_correct::numeric / v_question_count::numeric) * 100)::integer;

  insert into public.quiz_attempts (
    student_id, quiz_id, score, passed, answers
  )
  values (
    v_user, p_quiz_id, v_score, v_score >= coalesce(v_passing_score, 70), v_normalized
  );

  return query select v_score, v_score >= coalesce(v_passing_score, 70);
end;
$$;

revoke all on function public.submit_course_quiz_attempt(uuid, uuid, jsonb) from public, anon;
grant execute on function public.submit_course_quiz_attempt(uuid, uuid, jsonb) to authenticated;

-- Mock-exam answer keys are returned only after the owning student has submitted.
create or replace function public.get_mock_exam_attempt_review(p_attempt_id uuid)
returns table (
  question_id uuid,
  question_text text,
  options jsonb,
  correct_index integer,
  topic_id uuid,
  topic_title text,
  selected_index integer,
  is_correct boolean
)
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then
    raise exception 'Not authenticated';
  end if;

  if not exists (
    select 1
    from public.mock_exam_attempts a
    where a.id = p_attempt_id
      and a.student_id = v_user
      and a.submitted_at is not null
  ) then
    raise exception 'Submitted mock exam attempt not found';
  end if;

  return query
  select
    q.id,
    q.question_text,
    q.options,
    q.correct_index,
    q.topic_id,
    st.title,
    a.selected_index,
    a.is_correct
  from public.mock_exam_answers a
  join public.mock_exam_attempts attempt on attempt.id = a.attempt_id
  join public.mock_exam_questions meq
    on meq.mock_exam_id = attempt.mock_exam_id
   and meq.question_id = a.question_id
  join public.questions q on q.id = a.question_id
  left join public.syllabus_topics st on st.id = q.topic_id
  where a.attempt_id = p_attempt_id
    and q.review_status = 'published'
    and q.licensing_status in ('owned', 'licensed', 'public_domain')
    and q.question_type in ('mcq', 'true_false')
    and case
      when jsonb_typeof(q.options) = 'array' then
        q.correct_index is not null
        and q.correct_index >= 0
        and q.correct_index < jsonb_array_length(q.options)
      else false
    end
  order by meq.position, meq.question_id;
end;
$$;

revoke all on function public.get_mock_exam_attempt_review(uuid) from public, anon;
grant execute on function public.get_mock_exam_attempt_review(uuid) to authenticated;

comment on view public.student_mcq_questions is
  'Student-safe, published MCQ content with cleared distribution rights. Never add answer keys or marking guidance.';
comment on view public.student_quiz_questions is
  'Student-safe quiz prompts and options. Correct answers remain private.';
