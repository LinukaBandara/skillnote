"use server";

import { createClient } from "@/lib/supabase/server";
import { enforceRateLimit } from "@/lib/security/rate-limit";
import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";

export async function submitQuestionAttempt(
  questionId: string,
  subjectId: string,
  selectedIndex: number
) {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) redirect("/login");
  await enforceRateLimit(supabase, user.id, "question_attempt", 120, 3600);

  if (!Number.isInteger(selectedIndex) || selectedIndex < 0) {
    throw new Error("Invalid answer selection.");
  }

  const { data: graded, error: gradingError } = await supabase.rpc("submit_practice_answer", {
    p_question_id: questionId,
    p_subject_id: subjectId,
    p_selected_index: selectedIndex,
  });

  const result = Array.isArray(graded) ? graded[0] : graded;
  if (gradingError || !result) {
    throw new Error(gradingError?.message || "Unable to grade this question.");
  }

  if (result.topic_id) {
    const { error } = await supabase.rpc("update_topic_mastery", { p_topic_id: result.topic_id });
    if (error) console.error("Topic mastery refresh failed", error);
  }

  if (result.learning_outcome_id) {
    const { error: masteryError } = await supabase.rpc("refresh_learning_outcome_mastery", {
      p_student_id: user.id,
      p_learning_outcome_id: result.learning_outcome_id,
    });
    if (masteryError) console.error("Learning outcome mastery refresh failed", masteryError);

    const { error: recommendationError } = await supabase.rpc("refresh_practice_recommendations", {
      p_student_id: user.id,
    });
    if (recommendationError) console.error("Practice recommendation refresh failed", recommendationError);
  }

  revalidatePath(`/subjects/${subjectId}/practice`);
  revalidatePath("/dashboard");
  revalidatePath("/study-plan");
  revalidatePath("/skill-insights");
  return { isCorrect: result.is_correct, correctIndex: result.correct_index, explanation: result.explanation };
}
