$ErrorActionPreference='Stop'
$root='C:\Users\Admin\Desktop\RICE\fotolab\src'
$p=Join-Path $root 'StorageAudit.tsx'
$s=[IO.File]::ReadAllText($p)
$s=[regex]::Replace($s,"\r\n","\n")
if($s.Contains('beginPreviewRun(targets.length, session.user.id, "storage_audit")')){'STORAGE_AUDIT_JOURNAL=ALREADY_PATCHED';exit 0}
function ReplaceOnceText([string]$src,[string]$old,[string]$new,[string]$tag){
  $i=$src.IndexOf($old,[StringComparison]::Ordinal)
  if($i -lt 0){throw "ANCHOR_NOT_FOUND:$tag"}
  if($src.IndexOf($old,$i+$old.Length,[StringComparison]::Ordinal) -ge 0){throw "ANCHOR_NOT_UNIQUE:$tag"}
  return $src.Substring(0,$i)+$new+$src.Substring($i+$old.Length)
}
$imp='import { makeWebp } from "./lib/image-processing";'
if(!$s.Contains($imp)){throw 'IMPORT_ANCHOR_MISSING'}
$s=ReplaceOnceText $s $imp ($imp+[Environment]::NewLine+'import { beginPreviewRun, beginPreviewAttempt, updatePreviewAttempt, finishPreviewRun } from "./lib/preview-generation-tracker";') 'import'
$s=ReplaceOnceText $s '    const failures: string[] = [];' @'
    const failures: string[] = [];
    const previewJournalRun = await beginPreviewRun(targets.length, session.user.id, "storage_audit");
    let journalAttempted = 0;
    let journalCreatedPairs = 0;
    let journalSkippedPairs = 0;
    let journalFailedFiles = 0;
    let journalPartialFiles = 0;
'@ 'run-counters'
$s=ReplaceOnceText $s '        const row = targets[index];' @'
        const row = targets[index];
        const journalAttemptId = await beginPreviewAttempt(previewJournalRun, row.originalPath);
        if (journalAttemptId) journalAttempted++;
        let journalCreatedForFile = 0;
        let journalExistingForFile = 0;
        let journalErrorStage = "source";
        let journalErrorMessage = "";
        let webpStarted = false;
        let webpCreated = false;
'@ 'attempt-start'
$s=ReplaceOnceText $s '          const source = await fetch("/api/mega/admin/source?path="' @'
          if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
            { source_requested_at: new Date().toISOString(), last_stage: "source_requested" });
          const source = await fetch("/api/mega/admin/source?path="
'@ 'source-request'
$s=ReplaceOnceText $s '          const original = await source.blob();' @'
          const original = await source.blob();
          if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
            { source_downloaded_at: new Date().toISOString(), source_bytes: original.size, last_stage: "source_downloaded" });
'@ 'source-downloaded'
$s=ReplaceOnceText $s '            if (variant.exists) continue;' @'
            if (variant.exists) {
              journalExistingForFile++;
              if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
                variant.kind === "thumb" ? { thumb_created: false, last_stage: "thumb_already_present" } : { hover_created: false, last_stage: "hover_already_present" });
              continue;
            }
            journalErrorStage = "webp";
            if (journalAttemptId && !webpStarted) {
              webpStarted = true;
              await updatePreviewAttempt(previewJournalRun, journalAttemptId,
                { webp_started_at: new Date().toISOString(), last_stage: "webp_started" });
            }
'@ 'existing-and-webp-start'
$s=ReplaceOnceText $s '            const webp = await makeWebp(original, variant.maxSide, variant.quality);' @'
            const webp = await makeWebp(original, variant.maxSide, variant.quality);
            if (journalAttemptId && !webpCreated) {
              webpCreated = true;
              await updatePreviewAttempt(previewJournalRun, journalAttemptId,
                { webp_created_at: new Date().toISOString(), last_stage: "webp_created" });
            }
            journalErrorStage = variant.kind + "_upload";
            if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
              variant.kind === "thumb" ? { thumb_upload_started_at: new Date().toISOString(), last_stage: "thumb_upload_started" } : { hover_upload_started_at: new Date().toISOString(), last_stage: "hover_upload_started" });
'@ 'webp-created-and-upload-start'
$s=ReplaceOnceText $s @'
            if (result.created) created++;
            else alreadyPresent++;
'@ @'
            const wasCreated = result.created === true;
            if (wasCreated) {
              created++;
              journalCreatedForFile++;
            } else {
              alreadyPresent++;
              journalExistingForFile++;
            }
            if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
              variant.kind === "thumb"
                ? { thumb_saved_at: wasCreated ? new Date().toISOString() : null, thumb_bytes: webp.size, thumb_created: wasCreated, last_stage: "thumb_saved" }
                : { hover_saved_at: wasCreated ? new Date().toISOString() : null, hover_bytes: webp.size, hover_created: wasCreated, last_stage: "hover_saved" });
'@ 'save-result'
$s=ReplaceOnceText $s '        } catch (cause) {' @'
          const skipped = journalCreatedForFile === 0 && journalExistingForFile >= 2;
          if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId, {
            status: skipped ? "skipped" : "completed",
            completed_at: new Date().toISOString(),
            last_stage: skipped ? "previews_already_present" : "previews_ready"
          });
          if (skipped) journalSkippedPairs++;
          else journalCreatedPairs++;
        } catch (cause) {
'@ 'attempt-success'
# Add failure bookkeeping immediately before the existing failures.push.
$s=ReplaceOnceText $s '          failures.push(row.originalPath + ": "' @'
          journalErrorMessage = cause instanceof Error ? cause.message : "Preview repair failed.";
          const partial = journalCreatedForFile + journalExistingForFile > 0;
          if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId, {
            status: partial ? "partial" : "failed",
            completed_at: new Date().toISOString(),
            last_stage: "preview_failed",
            error_stage: journalErrorStage,
            error_message: journalErrorMessage
          });
          if (partial) journalPartialFiles++;
          else journalFailedFiles++;
          failures.push(row.originalPath + ": "
'@ 'attempt-failure'
$s=ReplaceOnceText $s '      await runPreviewCheck(true);' @'
      await finishPreviewRun(previewJournalRun, {
        attemptedFiles: journalAttempted,
        createdPairs: journalCreatedPairs,
        skippedPairs: journalSkippedPairs,
        failedFiles: journalFailedFiles,
        partialFiles: journalPartialFiles
      });
      await runPreviewCheck(true);
'@ 'run-finish'
$stamp=Get-Date -Format 'yyyyMMddHHmmss'
Copy-Item $p ($p+'.pre-journal-writer-'+$stamp+'.bak')
[IO.File]::WriteAllText($p,$s,[Text.UTF8Encoding]::new($false))
'STORAGE_AUDIT_JOURNAL=INSTRUMENTED'
'BACKUP='+$stamp
