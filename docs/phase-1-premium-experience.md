# Phase 1 — Premium Product Experience

Status: In progress  
Branch: `phase-1-premium-experience`  
Baseline: `main` at `d8c658b88905ab788186e18f86ee7ea2827afe85`

## Goal

Deliver a polished, trustworthy, mobile-first public-facing SkillNote experience for Sri Lankan G.C.E. Advanced Level students, while preserving the existing Next.js App Router, TypeScript, Supabase, authentication, RLS, and working product modules.

This phase is an additive product-experience pass. It is not a rebuild and does not authorize production database changes or production deployment.

## Existing implementation found

The current homepage already includes:
- A/L positioning and sign-up / subject discovery calls to action
- A dashboard-style product preview
- Syllabus tracking, practice, Skill Insights, mock readiness, and Study Plan sections
- Stream discovery for Science, Commerce, Arts, and Technology
- Student, teacher, and institute positioning
- English / Sinhala / Tamil positioning
- Privacy, terms, support links in the footer

The existing application also has dedicated routes for dashboard, subjects, study plan, Skill Insights, teacher, admin, authentication, certificates, and related learning features. Phase 1 should connect the public story to these existing destinations rather than duplicating them.

## Audit findings and risks

1. Several preview values are hard-coded (for example mastery, accuracy, revision counts, mock readiness, and sample topic progress). They must be clearly labelled as illustrative demo data or replaced with verified live data. They must never be presented as actual student outcomes.
2. The certificate preview includes a sample certificate number and course completion claim. It must be clearly marked as a non-verifiable visual example or removed from claims that imply a real issued credential.
3. The homepage references broad subject lists and feature availability. Subject coverage and functionality must be checked against actual platform data/routes before making definitive availability claims.
4. The homepage currently queries the subjects table for a count. This should retain a graceful fallback and must not leak or expose private data.
5. Navigation and footer visibility are path-dependent. Verify mobile navigation, signed-in/signed-out states, and route destinations before changing shared shell behavior.
6. Existing product areas are already substantial. Prefer visual, content, accessibility, and state improvements over rewriting business logic.

## Phase 1 workstreams

### 1. Trust and content accuracy
- Label static dashboard content as a product preview / illustrative sample.
- Remove fabricated user-result language, false social proof, and any sample identifier that could be mistaken for a real credential.
- Distinguish available features from planned or role-restricted features.
- Ensure calls to action lead to working routes.

### 2. Public experience and information architecture
- Refine the hero proposition for Sri Lankan A/L students.
- Keep the primary actions clear: create an account and explore subjects.
- Organise the page around the learning loop: syllabus → practice → insight → revision → mock readiness.
- Make student, teacher, and institute pathways clear without implying access a visitor does not have.

### 3. Visual system and responsive behavior
- Preserve the existing brand identity and design tokens unless a demonstrated issue requires a change.
- Improve consistency in spacing, type hierarchy, card density, borders, and interactive states.
- Verify mobile layouts, keyboard focus, touch target sizes, reduced motion, and horizontal overflow.

### 4. Product preview quality
- Make preview content visibly illustrative.
- Avoid presenting fictional metrics as platform-wide facts.
- Ensure preview links work and do not imply the visitor is already signed in.

### 5. Trust, accessibility, and completeness
- Review metadata, page titles/descriptions, footer links, and basic SEO semantics.
- Check contrast, heading hierarchy, meaningful link labels, and keyboard navigation.
- Add or refine empty/loading/error/success states only where existing routes need them; do not invent content to fill empty states.

## Guardrails

- No production database schema changes in Phase 1.
- No production data edits, migrations, or Supabase branches.
- Do not invent official syllabus content, question content, statistics, testimonials, student results, or credentials.
- Do not overwrite working features or change authentication/RLS behavior as part of a visual pass.
- Keep all changes on this feature branch and validate with lint/build before proposing a PR.
- Do not merge or deploy to production without explicit approval.

## Acceptance criteria

- Public homepage communicates the product clearly within the first screen.
- Every public CTA leads to a valid, appropriate route.
- All sample metrics and sample credential visuals are unmistakably illustrative, or removed.
- The learning loop and available product capabilities are explained accurately.
- Mobile layout works at narrow widths without horizontal overflow.
- Keyboard focus and reduced-motion behavior remain usable.
- Existing auth, dashboard, subject, study-plan, insights, teacher, and admin routes remain intact.
- Lint and production build pass.
- Changes are reviewed on a preview deployment before release.

## Progress log

### Started
- Inspected repository structure, current homepage, global styles, navigation, footer, and package scripts.
- Confirmed the app uses Next.js 16.3.4, React 19.2.8, TypeScript, Tailwind CSS 4, and Supabase SSR.
- Created isolated branch `phase-1-premium-experience` from current `main`.
- No production changes were made.

### First implementation pass
- Added an explicit “Illustrative preview · sample data” disclosure to the homepage dashboard preview.
- Renamed preview labels so mastery, practice accuracy, revision totals, focus tasks, syllabus progress, and mock readiness are not confused with live student analytics.
- Reworked the certificate panel to show an example layout and explicitly state that it is not an issued credential; removed the fake certificate identifier.
- Replaced hard-coded stream subject lists with copy that directs visitors to the live subject catalogue, which is sourced from the database.
- Improved the homepage subject-count fallback so a failed/unavailable count does not falsely report that zero subjects exist.
- Verified the edited homepage file contains the disclosure and example-credential label, and no longer contains the hard-coded subject lists.
- No database, authentication, RLS, or production changes were made.

### Accessibility pass
- Added a keyboard-visible “Skip to content” link in the public header.
- Added the matching `main-content` landmark target.
- Added accessible labels to the primary and footer navigation landmarks.


### Navigation shell consistency pass
- Audited the existing public header/footer visibility rules against the App Router pages.
- Found that `/teacher` and `/skill-insights` render the authenticated AppShell but were missing from the public NavBar and Footer exclusion lists.
- Added both route prefixes to the shared-shell exclusions so authenticated workspace pages do not render duplicate public navigation/footer chrome.
- Kept `/subjects` as a deliberate dual-purpose route: public navigation when logged out and AppShell navigation when signed in.
- Confirmed both updated component files contain the new route exclusions on the feature branch.
- No route behavior, permissions, authentication, database, or production settings were changed.


### Metadata and mobile navigation pass
- Updated the site description to match the existing syllabus tracking, question practice, mock exam, and performance insight capabilities; removed the inaccurate past-paper claim.
- Made the public Subjects link visible to logged-out visitors on narrow screens and reduced mobile navigation gaps/type sizing to protect the header layout.
- Kept Subjects hidden in the signed-in public header because authenticated users use the application shell for workspace navigation.
- Tightened horizontal header padding on mobile and prevented the brand/dashboard/sign-out labels from wrapping.
- Change committed as `a424cce73bebaf7a223b897bcec6da6dcd2480ff`; lint/build and the corresponding Vercel preview deployment are running for this latest commit.


### Authentication, onboarding, and mobile workspace accessibility pass
- Added browser autofill hints for name, email, current password, and new password fields; email fields also expose the email input mode on mobile keyboards.
- Made authentication error messages announce themselves to assistive technology.
- Added visible keyboard-focus rings to the visually styled radio and subject-selection controls in onboarding, without changing form names, values, or server-side validation.
- Added an accessible label to the mobile workspace navigation, exposed the active destination with `aria-current="page"`, and ensured each bottom-navigation item has a minimum touch height.
- Changes are isolated to presentation and semantics; authentication, onboarding actions, and database behavior were not changed.


### Student and staff empty-state pass
- Reworked the student dashboard's no-activity state into a clear explanation plus a direct link to the student's syllabus tracker.
- Added actionable first-use guidance to Skill Insights when mock readiness, recommendations, or outcome mastery have not yet been established. Each state links students to subject discovery rather than leaving them at a dead end.
- Added direct next-step links to the teacher workspace when no courses or institute classes are assigned.
- Kept all changes presentation-only; no query, role, permission, database, or authentication behavior was changed.
- Audited the App Router page tree to confirm the destinations used by these new empty-state links exist: `/subjects`, `/admin/courses`, and `/admin/institutes`.
- Latest feature-branch head before this documentation update: `424792974901e9e68561de19bc378e326e4f3d4c`. Vercel Preview Comments passed; GitHub quality workflow and Vercel deployment were still running at the time of this log update.
