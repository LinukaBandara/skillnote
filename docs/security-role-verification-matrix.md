# SkillNote Security PR — Real-Role Verification Matrix

**Purpose:** Manual/integration verification checklist for PR #2 after a disposable production-shaped database is available.  
**Current state:** Test plan only. No real student, teacher, institute-admin or platform-admin account has been used in this pass.

## Preconditions

- Use a disposable Supabase project/database or an approved non-production environment with schema and policy definitions matching production.
- Apply the question-security migration only to that disposable environment.
- Create distinct test users for:
  - Student enrolled in Course A.
  - Student not enrolled in Course A.
  - Teacher assigned to Course A.
  - Teacher not assigned to Course A.
  - Institute administrator for Institute A.
  - Institute administrator for Institute B.
  - Platform administrator.
- Seed test questions that cover:
  - Published + owned/licensed/public-domain MCQ with valid options and answer index.
  - Draft question.
  - Published but unknown/restricted/not-for-distribution question.
  - Published question with invalid options/answer index.
  - Non-MCQ question.
- Ensure all test content is synthetic and does not contain copied exam questions unless the environment has rights to use them.

## Student checks

| ID | Action | Expected result |
|---|---|---|
| S-01 | Direct SELECT from `public.questions` | No answer-key-bearing rows are exposed to student role |
| S-02 | Direct SELECT from `public.quiz_questions` | No answer-key-bearing rows are exposed to student role |
| S-03 | Read student-safe practice view | Only published, distribution-cleared supported question types; no answer key, explanation or review metadata |
| S-04 | Read student-safe quiz view | Only eligible published quiz prompts/options; no `correct_index` |
| S-05 | Submit valid practice answer through grading RPC | Server returns the permitted result and records the attempt |
| S-06 | Submit malformed/out-of-range answer | Rejected; no attempt or correctness oracle |
| S-07 | Attempt direct INSERT into `question_attempts` | Denied |
| S-08 | Attempt direct INSERT into `quiz_attempts` with fabricated score/passed/answers | Denied |
| S-09 | Submit quiz through server-side grading RPC | Server calculates score; client-supplied score is ignored/not accepted |
| S-10 | Student A reads Student B's attempts/reviews | No rows/data returned |
| S-11 | Start mock exam containing draft, unlicensed, invalid or unsupported question | Rejected |
| S-12 | Start mock exam containing only eligible questions | Accepted; attempt belongs to authenticated student |
| S-13 | Insert answer for a question not attached to the student's active mock exam | Denied |
| S-14 | Read answer review before submission | Denied |
| S-15 | Submit mock exam and read own review afterward | Allowed only for the owner after submission |
| S-16 | Call readiness helper without authenticated user | Returns false / no readiness leak |

## Staff and tenant-boundary checks

| ID | Action | Expected result |
|---|---|---|
| T-01 | Assigned teacher reads/creates/updates question content through intended authoring flow | Allowed by existing staff permissions |
| T-02 | Unassigned teacher attempts to access Course A authoring/attempt data | Denied |
| T-03 | Institute A administrator accesses Institute B course/student data | Denied |
| T-04 | Institute A administrator accesses Institute A scoped data | Allowed |
| T-05 | Platform administrator accesses platform-level authoring/review data | Allowed |
| T-06 | Teacher attempts to read another institute's private student attempt/review data | Denied |
| T-07 | Verify no staff role can use student grading RPCs to bypass intended authoring/review permissions | Denied or limited to documented intended behaviour |

## Regression and operational checks

- Existing login/session middleware still protects student and staff routes.
- Course enrolment checks continue to gate quiz participation.
- Mock exam timer, resume behaviour, finalization and score calculation still work.
- Duplicate submissions and repeated finalization are handled safely.
- Existing teacher question authoring and admin review workflows remain usable.
- No answer keys or explanations appear in student HTML, RSC payloads, network responses, logs, analytics events or client-side bundles.
- The Vercel preview uses the disposable test environment, never production credentials.
- Capture test evidence (role, action, expected/actual result, timestamp, build SHA) without recording passwords, service-role keys or student personal data.

## Exit criteria

Do not approve the PR for production rollout until:

1. Every applicable test above passes on a production-shaped disposable environment.
2. Student, teacher, institute-admin and platform-admin permissions are verified with separate real auth sessions.
3. The application build and PostgreSQL RLS tests pass on the final PR commit.
4. Migration history and the duplicate local migration version are reconciled using authoritative SQL/source evidence.
5. The production migration plan, backup/rollback strategy and rollout window are reviewed.

A failure must be recorded with the exact role, operation, expected result, actual result and sanitized evidence. Do not weaken RLS to make a failing test pass without reviewing the security model.
