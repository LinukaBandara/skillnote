# SkillNote Phase 0 — Production Readiness & Security Audit

**Audit date:** 2026-12-06  
**Repository:** `LinukaBandara/skillnote`  
**Review branch:** `security/question-answer-key-isolation`  
**Supabase project:** `skillnote` (`driqyqvlqhxvscvpdtck`)

## Scope and safety boundary

This was a read-only audit of the restored production Supabase project plus review of the proposed GitHub security PR. No production SQL/DDL was applied, no production data was changed, no production deployment was triggered, and no Supabase branch was created. The work used the non-billable GitHub Actions PostgreSQL 17 service for disposable migration tests.

## Current project health

- Supabase status: `ACTIVE_HEALTHY`.
- PostgreSQL: 17.6.1.166.
- All 62 public tables inspected have Row Level Security enabled.
- Supabase security checks report no critical findings.
- Production data inventory relevant to question delivery:
  - 8 rows in `questions`; all 8 have `review_status = draft` and `licensing_status = unknown`.
  - 3 mock exams and 8 question attachments.
  - 0 course quiz questions and 0 quiz attempts.
  - 0 mock-exam attempts or answers.
- Do not publish the existing questions automatically. Each question needs editorial review and a documented rights/licensing decision before student delivery.

## Production schema and policy comparison

Read-only catalog inspection confirmed the production columns required by the proposed migration exist on the target tables, including question metadata, answer keys, review/licensing fields, attempt records, quiz structures, mock-exam structures, and syllabus-topic references.

The existing policy names targeted by the PR also exist in production. The current policy surface includes:

- `questions`: `Anyone can view questions` permits SELECT with `USING (true)`.
- `quiz_questions`: `View questions of visible quizzes` permits students to read published-course quiz rows, including the `correct_index` column.
- `question_attempts`: `Students create verified own attempts` checks correctness against the base question answer key, creating a correctness oracle.
- `quiz_attempts`: `Students create own attempts` allows student-supplied score, pass status, and answer JSON.
- `mock_exam_attempts`: `Students create verified own attempts` checks ownership and attachment count but does not check question publication or licensing eligibility.

The PR migration drops the exact vulnerable policy names found in production, replaces student question delivery with allow-listed views, moves practice/quiz grading into authenticated database functions, and adds publication/licensing checks to mock-exam attempt creation. The application routes reviewed consume the safe views and grading/review RPCs.

## Security implementation review

The proposed migration was checked against the actual production column names and policy names. Key controls in the branch:

- Student MCQ view projects prompt fields only and filters to published, distribution-cleared MCQ/true-false rows with valid option arrays and answer indexes.
- Student quiz view projects prompt/options only; answer keys remain on the base table.
- Direct student INSERT on question and quiz attempts is revoked.
- Practice grading validates the selected option and stores the result server-side.
- Course quiz grading checks published course, enrollment, question count, option configuration, and selected indexes.
- Mock-exam start checks the complete attached question set; the RLS insert policy independently checks readiness.
- Mock-exam review checks attempt ownership and submission before returning answer keys.
- The new mock-exam readiness helper returns only a boolean, uses a fixed `pg_catalog` search path and fully qualified table references, and requires a non-null authenticated user; it is not executable by `PUBLIC` or `anon`.

The views use an explicit safe-column projection and a security barrier. They intentionally remain owner-executed views because enabling invoker security without a separate column-level privilege/RLS design would make the base-table policy block student reads. The view definitions must remain tightly allow-listed; never add answer keys, explanations, model answers, or review metadata to the student views.

A read-only scan of existing public views found no view definitions referencing answer-key columns. The only existing public functions found referencing `correct_index` were the mock-exam finalizer (returns score/count/time only) and the adaptive-practice selector (returns question IDs and ranking scores only); neither returns an answer key. The new grading and review RPCs in the PR are the only newly introduced paths that return immediate feedback or post-submission review, and both validate the authenticated user and the relevant question/attempt state.

## CI validation

The PR's GitHub Actions checks for commit `3c3a5da3609c733907d4b17d3fc42bfdd36b9163` completed successfully:

- Database Security Migration Tests: success.
- Quality workflow: success.
- The disposable PostgreSQL 17 test applies the migration to a synthetic schema and exercises student/staff access boundaries, direct attempt-insert denial, server-side grading, mock-exam readiness, and post-submit review.

**Important limitation:** this is synthetic-schema validation, not execution against production or a production-shaped staging database. No real student, teacher, or platform-admin session tests have been run.

## Migration history reconciliation — blocker

The repository's `main` branch contains 22 tracked SQL migration files; the remote Supabase history contains 63 records.

- 17 of 22 local migration filenames have a matching remote migration name.
- Only 2 local version IDs match a remote version ID exactly.
- 5 local files have no same-name remote entry:
  - `20260917170000_phase2_question_bank_foundation.sql`
  - `20260917200000_phase10_assignment_storage_security.sql`
  - `20260917201000_phase10_rate_limit_foundation.sql`
  - `20260917233000_phase10_function_execution_hardening.sql`
  - `20260918130000_phase10_batch2_hardening.sql`
- 46 remote migration records have no same-name local file.
- Two local files share the same version prefix `20260918130000`, which must be resolved before relying on the local migration directory as a canonical ordered history.

This is not safe to fix by guessing migration versions, replaying old DDL, bulk `db push`, `db reset`, or editing remote migration history. Reconciliation requires a reviewed mapping from each remote record to its source SQL (or a verified schema snapshot), plus a deliberate baseline strategy. Do not deploy the PR migration until this work is complete.

## Remaining account/dashboard checks

- Supabase Auth leaked-password protection is disabled. It must be enabled in the Supabase Auth dashboard; the available project tools do not expose this Auth setting.
- The current production advisor reports eight authenticated-callable `SECURITY DEFINER` functions: `check_rate_limit`, `create_notification`, `current_institute_id`, `current_role_name`, `finalize_mock_exam_attempt`, `is_admin`, `is_teacher_or_above`, and `update_topic_mastery`. Their current authorization logic was inspected; do not blanket-revoke execution because application policies/RPC flows depend on some of them. The proposed migration adds four more authenticated-callable `SECURITY DEFINER` functions (`mock_exam_is_student_ready`, `submit_practice_answer`, `submit_course_quiz_attempt`, and `get_mock_exam_attempt_review`), so a post-migration advisor scan may report additional warnings. Each new function has an explicit authentication/ownership or limited-boolean check, but these warnings should be reviewed deliberately rather than dismissed. A separate targeted hardening pass should review caller needs and move internal-only functions out of the exposed API schema where practical.
- Multiple-permissive-policy and unused-index advisories remain unmodified. They require table-by-table analysis; no bulk policy removal or index deletion is justified by this audit.

## Phase 0 disposition

**Completed in this pass:** restored-project health check; production RLS coverage check; targeted production schema/policy/function inspection; production content-readiness inventory; PR source review; synthetic PostgreSQL migration CI; migration-history discrepancy report.

**Still blocked / external:** enable leaked-password protection in dashboard; real-account role tests; resolve migration history and duplicate local version; production-shaped staging validation; obtain an approved rollout window before applying the migration and deploying code.

**Release decision:** keep PR #2 open and draft. Do not merge, apply its migration to production, or promote its application code until the migration-history and staging/role-test blockers are resolved.
