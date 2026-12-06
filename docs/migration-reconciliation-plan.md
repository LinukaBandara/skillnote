# SkillNote Migration Reconciliation Plan

**Prepared:** 2026-12-06  
**Scope:** Read-only comparison of repository `main` migration filenames with the live Supabase migration ledger for project `driqyqvlqhxvscvpdtck`.

## Safety boundary

This document is an inventory and plan only. No migration was applied, reverted, renamed, repaired, or deleted. No production data or schema was changed. Do not run `supabase db push`, `supabase db reset`, `supabase migration repair`, or hand-edit the remote migration ledger based only on this comparison.

## Inventory

- Repository migration files on `main`: **22**.
- Remote Supabase migration ledger records: **63**.
- Local filenames whose suffix exactly matches a remote ledger name: **17**.
- Local version IDs that exactly match a remote version ID: **2**.
- Local files with no exact remote-name match: **5**.
- Remote records with no same-name local file: **46**.
- Duplicate local version prefix: **20260918130000** appears on two different files.

A matching name is not proof that the SQL content is identical. A matching version is stronger ledger alignment, but it still does not prove that the checked-in SQL is identical to what was applied. Content hashes or reviewed SQL diffs are needed.

## Local-to-remote filename matches

| Local file | Remote version | Remote name | Version ID exact? |
|---|---:|---|---|
| `20260917105213_phase3_examination_engine.sql` | `20260917105213` | `phase3_examination_engine` | Yes |
| `20260917121500_phase8_teacher_institute_platform_foundation.sql` | `20260917123621` | `phase8_teacher_institute_platform_foundation` | No |
| `20260917150000_phase1_academic_foundation.sql` | `20260917102503` | `phase1_academic_foundation` | No |
| `20260917173000_phase4_intelligence_foundation.sql` | `20260917105601` | `phase4_intelligence_foundation` | No |
| `20260917190000_phase5_multilingual_content_foundation.sql` | `20260917110329` | `phase5_multilingual_content_foundation` | No |
| `20260917190500_phase5_translation_security_hardening.sql` | `20260917110422` | `phase5_translation_security_hardening` | No |
| `20260917193000_phase5c_translation_workflow.sql` | `20260917115629` | `phase5c_translation_workflow` | No |
| `20260917194000_phase9_platform_admin_foundation.sql` | `20260917140714` | `phase9_platform_admin_foundation` | No |
| `20260918130000_batch3_scope_assignment_access.sql` | `20260918081811` | `batch3_scope_assignment_access` | No |
| `20260918130100_batch3_attempt_integrity_checks.sql` | `20260918081820` | `batch3_attempt_integrity_checks` | No |
| `20260920132000_phase_performance_foreign_key_indexes.sql` | `20260920074951` | `phase_performance_foreign_key_indexes` | No |
| `20260920132500_phase_performance_rls_auth_initplan.sql` | `20260920075031` | `phase_performance_rls_auth_initplan` | No |
| `20260920134000_phase_adaptive_practice_queue.sql` | `20260920075249` | `phase_adaptive_practice_queue` | No |
| `20260920150000_seed_gce_al_2017_bio_chem_physics_syllabus.sql` | `20260920075710` | `seed_gce_al_2017_bio_chem_physics_syllabus` | No |
| `20260920153000_add_subject_stream_many_to_many.sql` | `20260920080237` | `add_subject_stream_many_to_many` | No |
| `20260920154000_seed_biology_units_1_3_competencies_outcomes.sql` | `20260920080426` | `seed_biology_units_1_3_competencies_outcomes` | No |
| `20260920184118_phase_mock_readiness.sql` | `20260920184118` | `phase_mock_readiness` | Yes |

## Five local files without exact remote-name matches

| Local file | Content observed | Possible related remote entries (not proven) |
|---|---|---|
| `20260917170000_phase2_question_bank_foundation.sql` | Adds question provenance/review/licensing metadata, academic hierarchy links, constraints, indexes and review history | `question_bank_schema`, `seed_questions` — not a verified mapping |
| `20260917200000_phase10_assignment_storage_security.sql` | Assignment constraints/indexes, assignment-files bucket settings/policies, rate-limit table policy and anon function revokes | `phase10_assignment_storage_security_v2` — not a verified mapping |
| `20260917201000_phase10_rate_limit_foundation.sql` | Creates rate-limit events table/index and `check_rate_limit` function | `phase10_security_rate_limits`, `phase10_rate_limit_foundation_reproducible` — not a verified mapping |
| `20260917233000_phase10_function_execution_hardening.sql` | Revokes selected anon RPC execution and replaces `create_notification` | `harden_security_definer_rpc_auth`, `restrict_create_notification_to_authenticated` — not a verified mapping |
| `20260918130000_phase10_batch2_hardening.sql` | Multiple assignment/submission policies, question/mock-exam attempt controls, finalization function and constraints | Several remote hardening entries on 2026-09-18 — aggregate relationship only; not a verified one-to-one mapping |

The possible relationships above are research leads only. Do not rename these files to those remote versions or treat them as applied based on similar names.

## Duplicate local version

Two different SQL files use version prefix `20260918130000`:

1. `20260918130000_batch3_scope_assignment_access.sql`
2. `20260918130000_phase10_batch2_hardening.sql`

The first has a matching remote name at version `20260918081811`. The second has no exact remote-name match. A migration directory cannot safely use duplicate version identifiers as an ordered ledger. Do not resolve this by changing the timestamp until the full remote execution chronology and exact SQL correspondence are proven.

## Remote-only ledger records

There are 46 remote records with no same-name file in the current `main` migration directory. The ledger includes, among others:

- Initial schema/RLS/function setup and foundational data seeds from 2026-09-11 through 2026-09-16.
- Question-bank, mock-exam, study-plan, assignment, institute, notification and mastery migrations.
- Additional phase 4 adaptive recommendation and mastery function migrations.
- Additional phase 9 and phase 10 policy/function hardening migrations.
- Additional 2026-09-18 ownership, notification, enrollment, progress, assignment and mock-exam integrity hardening migrations.
- Additional 2026-09-20 Biology units 4–10 curriculum hierarchy seeds and science-subject/stream mapping corrections.

These are not necessarily missing from the live schema; the remote ledger says they were recorded as applied. Their original SQL is not represented by a same-name file in the current migration directory. Retrieve the original source from Git history, deployment artifacts, developer backups, or a trusted schema/migration archive before attempting a baseline.

## Safe reconciliation sequence

1. **Freeze migration mutations.** No pushes, resets, repair commands, renames or edits to the remote ledger.
2. **Acquire authoritative SQL.** Retrieve the exact SQL associated with all 63 remote ledger entries from the original deployment source, Git history, CI artifacts or trusted backups. If source cannot be recovered, label it unavailable rather than reconstructing it from current schema.
3. **Create a production schema snapshot.** Export schema-only definitions for tables, columns, constraints, indexes, policies, views, triggers, functions, grants, storage policies and extensions. Keep data out of the snapshot.
4. **Build a three-way matrix.** For every remote ledger entry, compare (a) exact remote version/name, (b) candidate source SQL and checksum, and (c) current live schema effect. Classify as exact, equivalent-but-renamed, superseded, data-only, unavailable or unknown.
5. **Resolve duplicate local version.** Establish the actual intended ordering and determine whether the file is already represented in one or several remote migrations. Only then prepare a reviewed source-control correction.
6. **Choose a baseline strategy.** A database baseline may be appropriate only after the full current schema and all migration effects are accounted for. The baseline must be tested against a disposable PostgreSQL 17 database and must not re-run already-applied data seeds.
7. **Validate on a production-shaped disposable database.** Apply the proposed baseline and subsequent migrations, then compare schema fingerprints and run RLS/application integration tests.
8. **Approve a separate rollout window.** Only after review and backups should a human approve any production migration operation.

## Current recommendation

**Do not deploy the new question-security migration yet.** The proposed security code and migration pass the disposable synthetic-schema CI, and its target columns/policy names were checked against production. But the repository/remote migration history is not sufficiently reconciled to safely choose a production migration command or staging baseline.

The safest next work is to recover and hash the original SQL for the 63 remote entries and obtain a schema-only snapshot. No destructive or billable action is needed for this planning stage.
