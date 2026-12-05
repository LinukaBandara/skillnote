import { createClient } from "@/lib/supabase/server";
import { getCurrentProfile } from "@/lib/supabase/get-profile";
import { notFound, redirect } from "next/navigation";
import { startMockExam } from "../actions";
import { MockExamRunner } from "./MockExamRunner";

export default async function MockExamPage({
  params,
}: {
  params: Promise<{ subjectId: string; examId: string }>;
}) {
  const { subjectId, examId } = await params;
  const profile = await getCurrentProfile();
  if (!profile) redirect("/login");

  const supabase = await createClient();
  const { data: exam } = await supabase.from("mock_exams").select("*").eq("id", examId).single();
  if (!exam) notFound();

  const { data: examQuestionRows } = await supabase
    .from("mock_exam_questions")
    .select("question_id, position")
    .eq("mock_exam_id", examId)
    .order("position");

  const questionIds = (examQuestionRows ?? []).map((row) => row.question_id);
  const { data: safeQuestions } = questionIds.length
    ? await supabase
        .from("student_mcq_questions")
        .select("id, question_text, options")
        .in("id", questionIds)
    : { data: [] as never[] };

  const questionById = new Map((safeQuestions ?? []).map((question) => [question.id, question]));
  const questions = (examQuestionRows ?? [])
    .map((row) => questionById.get(row.question_id))
    .filter(Boolean) as { id: string; question_text: string; options: string[] }[];

  if (questions.length === 0 || questions.length !== questionIds.length) {
    return (
      <div className="max-w-2xl mx-auto px-6 py-16">
        <p className="text-ink-soft text-sm">
          {questions.length === 0
            ? "This mock exam has no student-ready questions yet."
            : "Some questions are still under review or not cleared for student use. Please check back later."}
        </p>
      </div>
    );
  }

  const attemptId = await startMockExam(examId);
  if (!attemptId) redirect(`/subjects/${subjectId}/mock-exams`);

  return (
    <div className="max-w-3xl mx-auto px-6 py-12">
      <h1 className="text-xl font-semibold mb-1">{exam.title}</h1>
      <p className="text-ink-faint text-xs mb-8">
        {questions.length} questions · {exam.duration_minutes} minutes · the timer starts now
      </p>
      <MockExamRunner
        questions={questions}
        attemptId={attemptId}
        subjectId={subjectId}
        durationMinutes={exam.duration_minutes}
      />
    </div>
  );
}
