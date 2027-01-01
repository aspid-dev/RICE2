$ErrorActionPreference='Stop'
$root='C:\Users\Admin\Desktop\RICE\fotolab\src'
$p=Join-Path $root 'AdminCms.tsx'
$s=[IO.File]::ReadAllText($p)
$s=[regex]::Replace($s,"\r\n","\n")
if($s.Contains('beginPreviewRun(tasks.length, session.user.id, "admin_upload")')){'ADMIN_UPLOAD_JOURNAL=ALREADY_PATCHED';exit 0}
function ReplaceOnce([string]$source,[string]$before,[string]$after,[string]$label){
  $at=$source.IndexOf($before,[StringComparison]::Ordinal)
  if($at -lt 0){throw "ANCHOR_NOT_FOUND:$label"}
  if($source.IndexOf($before,$at+$before.Length,[StringComparison]::Ordinal) -ge 0){throw "ANCHOR_NOT_UNIQUE:$label"}
  return $source.Substring(0,$at)+$after+$source.Substring($at+$before.Length)
}
$imp='import PreviewGenerationJournal from "./PreviewGenerationJournal";'
if(!$s.Contains('import TigrisStorageManager from "./TigrisStorageManager";')){$s=ReplaceOnce $s $imp ($imp+[Environment]::NewLine+'import { beginPreviewRun, beginPreviewAttempt, updatePreviewAttempt, finishPreviewRun } from "./lib/preview-generation-tracker";') 'tracker-import'}
$before=@'
      let cursor = 0;
      let active = 0;
      const worker = async () => {
'@
$after=@'
      const previewJournalRun = await beginPreviewRun(tasks.length, session.user.id, "admin_upload");
      let journalAttempted = 0;
      let journalCreatedPairs = 0;
      let journalSkippedPairs = 0;
      let journalFailedFiles = 0;
      let journalPartialFiles = 0;
      let cursor = 0;
      let active = 0;
      const worker = async () => {
'@
$s=ReplaceOnce $s $before.TrimEnd() $after.TrimEnd() 'upload-run-start'
$before=@'
          const { file, path } = tasks[taskIndex];
          active++;
          try {
'@
$after=@'
          const { file, path } = tasks[taskIndex];
          active++;
          let journalAttemptId: number | null = null;
          let journalCreatedForFile = 0;
          let journalExistingForFile = 0;
          let journalWebpStarted = false;
          let journalWebpCreated = false;
          let journalErrorStage = "preview";
          let journalErrorMessage = "";
          try {
'@
$s=ReplaceOnce $s $before.TrimEnd() $after.TrimEnd() 'upload-attempt-state'
$s=ReplaceOnce $s '            const derivatives = [' @'
            journalAttemptId = await beginPreviewAttempt(previewJournalRun, path, file.size);
            if (journalAttemptId) journalAttempted++;
            const derivatives = [
'@ 'upload-attempt-start'
$before=@'
              if (derivative.keys.has(derivative.key)) {
                previewsExisting++;
                continue;
              }
              try {
                const webp = await makeWebp(file, derivative.maxSide, derivative.quality);
                const result = await upload(derivative.kind, path, webp);
                derivative.keys.add(derivative.key);
                if (result.created === false || result.exists) previewsExisting++;
                else previewsUploaded++;
              } catch (previewError) {
                previewsReady = false;
                failures.push(path + " (" + derivative.kind + "): " +
                  (previewError instanceof Error ? previewError.message : "preview upload failed."));
              }
'@
$after=@'
              if (derivative.keys.has(derivative.key)) {
                previewsExisting++;
                journalExistingForFile++;
                if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
                  derivative.kind === "thumb" ? { thumb_created: false, last_stage: "thumb_already_present" } : { hover_created: false, last_stage: "hover_already_present" });
                continue;
              }
              try {
                journalErrorStage = "webp";
                if (journalAttemptId && !journalWebpStarted) {
                  journalWebpStarted = true;
                  await updatePreviewAttempt(previewJournalRun, journalAttemptId,
                    { webp_started_at: new Date().toISOString(), last_stage: "webp_started" });
                }
                const webp = await makeWebp(file, derivative.maxSide, derivative.quality);
                if (journalAttemptId && !journalWebpCreated) {
                  journalWebpCreated = true;
                  await updatePreviewAttempt(previewJournalRun, journalAttemptId,
                    { webp_created_at: new Date().toISOString(), last_stage: "webp_created" });
                }
                journalErrorStage = derivative.kind + "_upload";
                const uploadStartedAt = new Date().toISOString();
                if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
                  derivative.kind === "thumb" ? { thumb_upload_started_at: uploadStartedAt, last_stage: "thumb_upload_started" } : { hover_upload_started_at: uploadStartedAt, last_stage: "hover_upload_started" });
                const result = await upload(derivative.kind, path, webp);
                derivative.keys.add(derivative.key);
                const wasCreated = result.created !== false && !result.exists;
                if (wasCreated) {
                  previewsUploaded++;
                  journalCreatedForFile++;
                } else {
                  previewsExisting++;
                  journalExistingForFile++;
                }
                if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
                  derivative.kind === "thumb"
                    ? { thumb_saved_at: wasCreated ? new Date().toISOString() : null, thumb_bytes: webp.size, thumb_created: wasCreated, last_stage: "thumb_saved" }
                    : { hover_saved_at: wasCreated ? new Date().toISOString() : null, hover_bytes: webp.size, hover_created: wasCreated, last_stage: "hover_saved" });
              } catch (previewError) {
                previewsReady = false;
                journalErrorMessage = previewError instanceof Error ? previewError.message : "preview upload failed.";
                failures.push(path + " (" + derivative.kind + "): " + journalErrorMessage);
              }
'@
$s=ReplaceOnce $s $before.TrimEnd() $after.TrimEnd() 'upload-preview-logging'
$before=@'
            if (!previewsReady) {
              failures.push(path + ": original was not uploaded because both previews must be saved first.");
              continue;
            }

            if (!originalReady) {
'@
$after=@'
            if (!previewsReady) {
              failures.push(path + ": original was not uploaded because both previews must be saved first.");
              if (journalAttemptId) {
                const partial = journalCreatedForFile + journalExistingForFile > 0;
                await updatePreviewAttempt(previewJournalRun, journalAttemptId, {
                  status: partial ? "partial" : "failed",
                  completed_at: new Date().toISOString(),
                  last_stage: "preview_failed",
                  error_stage: journalErrorStage,
                  error_message: journalErrorMessage || "One or more preview variants failed."
                });
                if (partial) journalPartialFiles++;
                else journalFailedFiles++;
              }
              continue;
            }

            if (journalAttemptId) {
              const skipped = journalCreatedForFile === 0 && journalExistingForFile >= 2;
              await updatePreviewAttempt(previewJournalRun, journalAttemptId, {
                status: skipped ? "skipped" : "completed",
                completed_at: new Date().toISOString(),
                last_stage: skipped ? "previews_already_present" : "previews_ready"
              });
              if (skipped) journalSkippedPairs++;
              else journalCreatedPairs++;
            }

            if (!originalReady) {
'@
$s=ReplaceOnce $s $before.TrimEnd() $after.TrimEnd() 'upload-preview-finish'
$before=@'
          } catch (fileError) {
            failures.push(path + ": " + (fileError instanceof Error ? fileError.message : "processing failed."));
          } finally {
'@
$after=@'
          } catch (fileError) {
            if (journalAttemptId) {
              const partial = journalCreatedForFile + journalExistingForFile > 0;
              await updatePreviewAttempt(previewJournalRun, journalAttemptId, {
                status: partial ? "partial" : "failed",
                completed_at: new Date().toISOString(),
                last_stage: "file_failed",
                error_stage: journalErrorStage,
                error_message: fileError instanceof Error ? fileError.message : "processing failed."
              });
              if (partial) journalPartialFiles++;
              else journalFailedFiles++;
            }
            failures.push(path + ": " + (fileError instanceof Error ? fileError.message : "processing failed."));
          } finally {
'@
$s=ReplaceOnce $s $before.TrimEnd() $after.TrimEnd() 'upload-preview-outer-fail'
$before=@'
      await Promise.all([worker(), worker()]);
      const report = [...conflicts, ...failures];
'@
$after=@'
      await Promise.all([worker(), worker()]);
      await finishPreviewRun(previewJournalRun, {
        attemptedFiles: journalAttempted,
        createdPairs: journalCreatedPairs,
        skippedPairs: journalSkippedPairs,
        failedFiles: journalFailedFiles,
        partialFiles: journalPartialFiles
      });
      const report = [...conflicts, ...failures];
'@
$s=ReplaceOnce $s $before.TrimEnd() $after.TrimEnd() 'upload-run-finish'
$stamp=Get-Date -Format 'yyyyMMddHHmmss'
Copy-Item $p ($p+'.pre-journal-writer-'+$stamp+'.bak')
[IO.File]::WriteAllText($p,$s,[Text.UTF8Encoding]::new($false))
'ADMIN_UPLOAD_JOURNAL=INSTRUMENTED'
'BACKUP='+$stamp
