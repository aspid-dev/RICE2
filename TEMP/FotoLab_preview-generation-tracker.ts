import { supabase } from "./supabase";

export type PreviewRunHandle = { id: string; source: string };
export type PreviewRunMetrics = {
  attemptedFiles: number;
  createdPairs: number;
  skippedPairs: number;
  failedFiles: number;
  partialFiles: number;
};
export type PreviewAttemptPatch = {
  original_last_modified?: string | null;
  source_requested_at?: string | null;
  source_downloaded_at?: string | null;
  source_bytes?: number | null;
  webp_started_at?: string | null;
  webp_created_at?: string | null;
  thumb_upload_started_at?: string | null;
  thumb_saved_at?: string | null;
  thumb_bytes?: number | null;
  thumb_created?: boolean | null;
  hover_upload_started_at?: string | null;
  hover_saved_at?: string | null;
  hover_bytes?: number | null;
  hover_created?: boolean | null;
  completed_at?: string | null;
  status?: "in_progress" | "completed" | "skipped" | "partial" | "failed" | "interrupted";
  last_stage?: string;
  error_stage?: string | null;
  error_code?: string | null;
  error_message?: string | null;
  details?: Record<string, unknown>;
};

const now = () => new Date().toISOString();

export async function beginPreviewRun(
  totalFiles: number,
  createdBy: string,
  source: string
): Promise<PreviewRunHandle | null> {
  if (!supabase || !createdBy || totalFiles < 1) return null;
  try {
    const { data, error } = await supabase
      .from("fotolab_preview_generation_runs")
      .insert({
        total_files: totalFiles,
        created_by: createdBy,
        summary: { source, interface: "admin" }
      })
      .select("id")
      .single();
    if (error || !data?.id) throw error || new Error("Preview run id was not returned");
    return { id: String(data.id), source };
  } catch (error) {
    console.warn("FotoLab preview journal could not start a run", error);
    return null;
  }
}

export async function beginPreviewAttempt(
  run: PreviewRunHandle | null,
  originalPath: string,
  originalSize?: number | null
): Promise<number | null> {
  if (!supabase || !run || !originalPath) return null;
  try {
    const { data, error } = await supabase
      .from("fotolab_preview_generation_attempts")
      .insert({
        run_id: run.id,
        original_path: originalPath,
        original_size: originalSize ?? null,
        thumb_key: "thumb/" + originalPath + ".webp",
        hover_key: "hover/" + originalPath + ".webp",
        status: "in_progress",
        last_stage: "attempt_started",
        details: { source: run.source }
      })
      .select("id")
      .single();
    if (error || data?.id == null) throw error || new Error("Preview attempt id was not returned");
    return Number(data.id);
  } catch (error) {
    console.warn("FotoLab preview journal could not start an attempt", error);
    return null;
  }
}

export async function updatePreviewAttempt(
  run: PreviewRunHandle | null,
  attemptId: number | null,
  patch: PreviewAttemptPatch
): Promise<void> {
  if (!supabase || !run || !attemptId) return;
  const updatedAt = now();
  try {
    const { error } = await supabase
      .from("fotolab_preview_generation_attempts")
      .update({ ...patch, updated_at: updatedAt })
      .eq("id", attemptId)
      .eq("run_id", run.id);
    if (error) throw error;
    const { error: runError } = await supabase
      .from("fotolab_preview_generation_runs")
      .update({ last_progress_at: updatedAt })
      .eq("id", run.id)
      .eq("status", "running");
    if (runError) throw runError;
  } catch (error) {
    console.warn("FotoLab preview journal could not update an attempt", error);
  }
}

export async function finishPreviewRun(
  run: PreviewRunHandle | null,
  metrics: PreviewRunMetrics
): Promise<void> {
  if (!supabase || !run) return;
  const completedAt = now();
  const status = metrics.failedFiles > 0 || metrics.partialFiles > 0 ? "failed" : "completed";
  try {
    const { error } = await supabase
      .from("fotolab_preview_generation_runs")
      .update({
        status,
        completed_at: completedAt,
        last_progress_at: completedAt,
        attempted_files: metrics.attemptedFiles,
        created_pairs: metrics.createdPairs,
        skipped_pairs: metrics.skippedPairs,
        failed_files: metrics.failedFiles,
        partial_files: metrics.partialFiles,
        summary: { source: run.source, ...metrics }
      })
      .eq("id", run.id)
      .eq("status", "running");
    if (error) throw error;
  } catch (error) {
    console.warn("FotoLab preview journal could not finish a run", error);
  }
}
