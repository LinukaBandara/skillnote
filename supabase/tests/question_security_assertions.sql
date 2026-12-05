\set ON_ERROR_STOP on

-- The migration must not leave answer keys on student-facing views.
do $$
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='student_mcq_questions'
      and column_name in ('correct_index','explanation','model_answer')
  ) then
    raise exception 'Student MCQ view exposes an answer-key field';
  end if;

  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='student_quiz_questions'
      and column_name='correct_index'
  ) then
    raise exception 'Student quiz view exposes correct_index';
  end if;

  if has_table_privilege('authenticated','public.question_attempts','INSERT') then
    raise exception 'Authenticated users can still insert question attempts directly';
  end if;

  if has_table_privilege('authenticated','public.quiz_attempts','INSERT') then
    raise exception 'Authenticated users can still insert quiz attempts directly';
  end if;

  if has_function_privilege('anon','public.submit_practice_answer(uuid,uuid,integer)','EXECUTE') then
    raise exception 'Anonymous users can execute practice grading';
  end if;
end;
$$;

-- Exercise the student-facing policies and the grading RPCs as a real
-- authenticated database role, with auth.uid() supplied through a JWT claim.
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);

do $$
declare
  v_practice record;
  v_quiz record;
  v_attempt_id uuid;
  v_review_was_blocked boolean := false;
begin
  if (select count(*) from public.questions) <> 0 then
    raise exception 'Student can read answer-key-bearing base questions';
  end if;

  if (select count(*) from public.student_mcq_questions) <> 1 then
    raise exception 'Student-safe MCQ view did not return exactly the eligible question';
  end if;

  if (select count(*) from public.quiz_questions) <> 0 then
    raise exception 'Student can read answer-key-bearing base quiz questions';
  end if;

  if (select count(*) from public.student_quiz_questions) <> 1 then
    raise exception 'Student-safe quiz view did not return the published quiz prompt';
  end if;

  begin
    insert into public.question_attempts(student_id,question_id,selected_index,is_correct)
    values (
      '00000000-0000-0000-0000-000000000001',
      '10000000-0000-0000-0000-000000000001',
      1,
      true
    );
    raise exception 'Direct question attempt insert unexpectedly succeeded';
  exception when insufficient_privilege then
    null;
  end;

  begin
    insert into public.quiz_attempts(student_id,quiz_id,score,passed,answers)
    values (
      '00000000-0000-0000-0000-000000000001',
      '60000000-0000-0000-0000-000000000001',
      100,
      true,
      '[1]'::jsonb
    );
    raise exception 'Direct quiz attempt insert unexpectedly succeeded';
  exception when insufficient_privilege then
    null;
  end;

  select * into v_practice
  from public.submit_practice_answer(
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    1
  );
  if not v_practice.is_correct or v_practice.correct_index <> 1 then
    raise exception 'Server-side practice grading returned an incorrect result';
  end if;

  select * into v_quiz
  from public.submit_course_quiz_attempt(
    '60000000-0000-0000-0000-000000000001',
    '40000000-0000-0000-0000-000000000001',
    '[1]'::jsonb
  );
  if v_quiz.score <> 100 or not v_quiz.passed then
    raise exception 'Server-side course quiz grading returned an incorrect result';
  end if;

  begin
    insert into public.mock_exam_attempts(mock_exam_id,student_id,total_questions)
    values (
      '80000000-0000-0000-0000-000000000002',
      '00000000-0000-0000-0000-000000000001',
      2
    );
    raise exception 'Mock exam with a draft question unexpectedly allowed';
  exception when insufficient_privilege then
    null;
  end;

  insert into public.mock_exam_attempts(mock_exam_id,student_id,total_questions)
  values (
    '80000000-0000-0000-0000-000000000001',
    '00000000-0000-0000-0000-000000000001',
    1
  )
  returning id into v_attempt_id;

  insert into public.mock_exam_answers(attempt_id,question_id,selected_index,is_correct)
  values (
    v_attempt_id,
    '10000000-0000-0000-0000-000000000001',
    1,
    false
  );

  begin
    perform * from public.get_mock_exam_attempt_review(v_attempt_id);
  exception when raise_exception then
    v_review_was_blocked := true;
  end;

  if not v_review_was_blocked then
    raise exception 'Unsubmitted mock exam review unexpectedly succeeded';
  end if;

  perform set_config('test.mock_exam_attempt_id',v_attempt_id::text,false);
end;
$$;

reset role;

-- Simulate the server-side finalizer having submitted the attempt. The review
-- RPC must then reveal the key to the owning student only.
update public.mock_exam_answers
set is_correct=true
where attempt_id=current_setting('test.mock_exam_attempt_id')::uuid;

update public.mock_exam_attempts
set submitted_at=now(), score=100, correct_count=1, time_taken_seconds=60
where id=current_setting('test.mock_exam_attempt_id')::uuid;

set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);

do $$
declare
  v_review record;
begin
  select * into v_review
  from public.get_mock_exam_attempt_review(
    current_setting('test.mock_exam_attempt_id')::uuid
  );

  if v_review.correct_index <> 1 or v_review.selected_index <> 1 or not v_review.is_correct then
    raise exception 'Submitted mock exam review returned an incorrect result';
  end if;
end;
$$;

-- Teachers retain access to the answer-key-bearing authoring tables.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
do $$
begin
  if (select count(*) from public.questions) <> 3 then
    raise exception 'Teacher lost access to the question authoring table';
  end if;
  if (select count(*) from public.quiz_questions) <> 1 then
    raise exception 'Teacher lost access to quiz answer keys';
  end if;
end;
$$;

reset role;
select 'question security migration tests passed' as result;
