import { createClient } from "@/lib/supabase/server";
import { getCurrentProfile } from "@/lib/supabase/get-profile";
import { notFound, redirect } from "next/navigation";
import Link from "next/link";

type MockExamReviewRow = {
  question_id: string;
  question_text: string;
  options: string[] | null;
  correct_index: number | null;
  topic_id: string | null;
  topic_title: string | null;
  selected_index: number | null;
  is_correct: boolean | null;
};

export default async function MockExamResultsPage({
  params,
}: {
  params: Promise<{ subjectId: string; examId: string; attemptId: string }>;
}) {
  const { subjectId, attemptId } = await params;
  const profile = await getCurrentProfile();
  if (!profile) redirect("/login");

  const supabase = await createClient();

  const { data: attempt } = await supabase
    .from("mock_exam_attempts")
    .select("*, mock_exams(title)")
    .eq("id", attemptId)
    .single();

  if (!attempt || attempt.student_id !== profile.id || !attempt.submitted_at) notFound();

  const { data: answers, error: reviewError } = await supabase.rpc(
    "get_mock_exam_attempt_review",
    { p_attempt_id: attemptId }
  );

  if (reviewError) throw new Error("Unable to load submitted exam review.");

  const reviewRows = (answers ?? []) as MockExamReviewRow[];
  const timeTaken = attempt.time_taken_seconds ?? 0;
  const mins = Math.floor(timeTaken / 60);
  const secs = timeTaken % 60;

  return (
    <div className="max-w-2xl mx-auto px-6 py-16">
      <Link href={`/subjects/${subjectId}/mock-exams`} className="text-sm text-ink-soft hover:text-ink">
        ← Mock exams
      </Link>

      <div className="clay p-8 text-center mt-6 mb-10">
        <p className="text-xs text-ink-faint mb-2">{attempt.mock_exams?.title}</p>
        <p className="text-[44px] font-bold tracking-[-0.035em] mb-2">{attempt.score}%</p>
        <p className="text-ink-soft text-sm">
          {attempt.correct_count} of {attempt.total_questions} correct · {mins}m {secs}s
        </p>
      </div>

      <h2 className="section-label mb-4">Question review</h2>
      <div className="space-y-4">
        {reviewRows.map((a, i) => {
          const q = a;
          return (
            <div key={i} className="clay p-5">
              <div className="flex items-start justify-between gap-4 mb-3">
                <p className="text-sm">{q.question_text}</p>
                <span className={`text-xs shrink-0 px-2 py-1 rounded-full ${a.is_correct ? "text-sage bg-sage/10" : "text-red-500 bg-red-50"}`}>
                  {a.is_correct ? "Correct" : "Incorrect"}
                </span>
              </div>
              <div className="space-y-1.5">
                {(q.options ?? []).map((opt, oi) => {
                  const isCorrect = oi === q.correct_index;
                  const isSelected = oi === a.selected_index;
                  let style = "text-ink-faint";
                  if (isCorrect) style = "text-sage font-medium";
                  else if (isSelected) style = "text-red-500";
                  return (
                    <p key={oi} className={`text-xs ${style}`}>
                      {isCorrect ? "✓" : isSelected ? "✗" : "·"} {opt}
                    </p>
                  );
                })}
              </div>
              {q.topic_title && (
                <p className="text-xs text-ink-faint mt-3">Topic: {q.topic_title}</p>
              )}
            </div>
          );
        })}
      </div>
    </div>
  );
}
